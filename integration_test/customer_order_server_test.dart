import 'dart:io';

import 'package:client_merchandise_control/app/client_merchandise_control_app.dart';
import 'package:client_merchandise_control/app/router/app_router.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/backend/secure_supabase_auth_storage.dart';
import 'package:client_merchandise_control/core/backend/supabase_bootstrap.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/features/auth/application/auth_controller.dart';
import 'package:client_merchandise_control/features/auth/application/auth_providers.dart';
import 'package:client_merchandise_control/features/auth/data/supabase_auth_repository.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_state.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/checkout/data/supabase_checkout_repository.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../test/support/storefront_surface_fixtures.dart';
import 'support/order_journey.dart';

/// Solo per lo stack effimero locale. Nessun segreto compilato o URL da input.
void main() => registerOrderJourney(
  'Acquisto sul server isolato',
  'task054-input.json',
  (path, data) {
    final name = data['namespace'] as String;
    checkOrder(
      RegExp(
            r'^cmc054r-[0-9]{14}-(cut|timeout|before|delivery|double)-(android|ios)$',
          ).hasMatch(name) &&
          name.endsWith('-${data['case']}-${Platform.operatingSystem}') &&
          data['shop'] == '$name-s' &&
          data['stage'] == 'local' &&
          data['port'] == 58371,
      'manifest',
    );
    return _Run(path, data);
  },
);

final class _Transport extends http.BaseClient {
  final client = IOClient(HttpClient()..findProxy = (_) => 'DIRECT');
  bool offline = false;
  int blocked = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    checkOrder(
      request.url.host == InternetAddress.loopbackIPv4.address &&
          request.url.port == 58371,
      'origine',
    );
    request.followRedirects = false;
    if (offline) {
      blocked++;
      throw const SocketException('offline');
    }
    return client.send(request);
  }

  @override
  void close() => client.close();
}

final class _Run extends OrderJourney {
  _Run(super.path, super.data);

  @override
  late final PlatformCheckoutPort remote;
  late final SupabaseClient client;
  @override
  void validateSession() =>
      checkOrder(client.auth.currentUser?.id == data['owner'], 'sessione');

  @override
  Future<void> execute(WidgetTester tester) async {
    this.tester = tester;
    restart = await file('commit').exists();
    final transport = _Transport()..offline = restart;
    final storage = SecureSupabaseAuthStorage.standardInstance;
    final sb = await Supabase.initialize(
      url: Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: 58371,
      ).toString(),
      publishableKey: data['publishable'] as String,
      debug: false,
      httpClient: transport,
      authOptions: SupabaseBootstrap.buildAuthOptions(storage),
    );
    client = sb.client;
    Future<void> signIn({bool second = false}) async {
      await client.auth.signInWithPassword(
        email: data[second ? 'emailB' : 'email'] as String,
        password: data[second ? 'passwordB' : 'password'] as String,
      );
    }

    if (!restart) await signIn();
    checkOrder(client.auth.currentUser?.id == data['owner'], 'sessione');
    remote = PlatformCheckoutPort(client);
    await verifyRestart();
    final currentShop = StateProvider<String>((ref) => shop);
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(
          (ref) => AppConfig.authFlowTest(
            storefrontShopSlug: ref.watch(currentShop),
          ),
        ),
        backendReadinessRepositoryProvider.overrideWithValue(
          const Task054ReadyRepository(),
        ),
        authRepositoryFactoryProvider.overrideWithValue(
          (config) async => SupabaseAuthRepository(
            authPort: PlatformSupabaseAuthPort(client),
            secureStorage: SecureSupabaseAuthStorage.standardInstance,
            redirectUri: config.authRedirectUri!,
          ),
        ),
        storefrontRpcInvokerProvider.overrideWithValue(
          (name, params) async => client.rpc(name, params: params),
        ),
        checkoutRepositoryProvider.overrideWithValue(
          SupabaseCheckoutRepository(port: this),
        ),
      ],
    );
    await wait(
      'auth',
      () => container.read(authControllerProvider) is AuthAuthenticated,
    );
    container.read(appRouterProvider).go(AppRoutes.homeLocation);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ClientMerchandiseControlApp(locale: Locale('es', 'CL')),
      ),
    );

    await purchase(
      offlineBlocked: () => transport.blocked > 0,
      reconnect: () async {
        transport.offline = false;
        // L'account e il negozio cambiano davvero nel router. Nessuna
        // lettura di un journal altrui né nuova RPC di creazione automatica.
        if (scenario == 'cut') {
          Future<void> checkScope(
            String user,
            String current, {
            required bool pending,
          }) async {
            await wait(
              'identità',
              () =>
                  container.read(customerAccountIdentityProvider)?.subjectId ==
                  user,
            );
            container.read(appRouterProvider).go(AppRoutes.cartLocation);
            await tester.pumpAndSettle();
            await wait(
              'journal',
              () => container.read(checkoutRecoveryProvider).hasValue,
            );
            await tester.pumpAndSettle();
            checkOrder(
              container.read(appConfigProvider).storefrontShopSlug == current &&
                  (container.read(checkoutRecoveryProvider).asData?.value !=
                          null) ==
                      pending &&
                  findKey('cart-recover-order').evaluate().isNotEmpty ==
                      pending &&
                  attempts == 0,
              'isolamento',
            );
          }

          await signIn(second: true);
          await checkScope(data['ownerB'] as String, shop, pending: false);
          await signIn();
          await checkScope(data['owner'] as String, shop, pending: true);
          final secondShop = data['secondShop'] as String;
          container.read(currentShop.notifier).state = secondShop;
          await checkScope(data['owner'] as String, secondShop, pending: false);
          container.read(currentShop.notifier).state = shop;
          await checkScope(data['owner'] as String, shop, pending: true);
        }
      },
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    container.dispose();
    await client.auth.signOut(scope: SignOutScope.local);
    await storage.removePersistedSession();
    checkOrder(!await storage.hasAccessToken(), 'pulizia sessione');
  }
}
