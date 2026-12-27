import 'dart:async';
import 'dart:convert';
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
import 'package:client_merchandise_control/features/checkout/data/shared_preferences_checkout_draft_store.dart';
import 'package:client_merchandise_control/features/checkout/data/supabase_checkout_repository.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// Come nel gate nativo del carrello, intercetta anche errori dopo il test.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:test_api/src/backend/invoker.dart' show Invoker;
import '../test/support/storefront_surface_fixtures.dart';

void _check(bool ok, String step) {
  if (!ok) throw StateError(step);
}

/// Solo per lo stack effimero locale. Nessun segreto compilato o URL da input.
void main() {
  late final _OrderBinding binding;
  _Run? candidate;
  // Registrato prima del binding, eseguito dopo il teardown SDK (LIFO).
  tearDownAll(() async {
    final run = candidate;
    if (run == null) return;
    final success = await binding.allTestsPassed.future;
    await Future<void>.delayed(Duration.zero);
    if (!success ||
        !binding.completed ||
        binding.failureMethodsDetails.isNotEmpty ||
        Invoker.current?.liveTest.state.result.isFailing != false) {
      await run.mark('fail', {'type': 'test', 'phase': 'teardown'});
    }
    _check(
      success &&
          binding.completed &&
          binding.failureMethodsDetails.isEmpty &&
          Invoker.current?.liveTest.state.result.isFailing == false &&
          !await run.file('extra').exists(),
      'chiusura',
    );
    await run.mark('pass');
  });
  binding = _OrderBinding();
  // Su iOS al cold start la richiesta nativa di accessibilità può arrivare
  // durante il test. Attivare l'albero prima della misura del tester, attendere
  // il primo frame e rilasciare il nostro handle al termine della suite.
  if (Platform.isIOS) {
    setUpAll(() async {
      final semantics = binding.ensureSemantics();
      addTearDown(semantics.dispose);
      final policy = binding.framePolicy;
      try {
        binding.framePolicy =
            LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
        runApp(const SizedBox.shrink());
        await binding.waitUntilFirstFrameRasterized.timeout(
          const Duration(seconds: 8),
        );
      } finally {
        binding.framePolicy = policy;
      }
    });
  }
  testWidgets('Acquisto sul server isolato', (tester) async {
    _check(kDebugMode, 'debug');
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/task054-input.json');
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final name = data['namespace'] as String;
    _check(
      RegExp(
            r'^cmc054r-[0-9]{14}-(cut|timeout|before|delivery|double)-(android|ios)$',
          ).hasMatch(name) &&
          name.endsWith('-${data['case']}-${Platform.operatingSystem}') &&
          data['shop'] == '$name-s' &&
          data['stage'] == 'local' &&
          data['port'] == 58371,
      'manifest',
    );
    final run = _Run(dir.path, data);
    try {
      await run.execute(tester);
      _check(tester.takeException() == null, 'eccezione Flutter');
      candidate = run;
    } catch (error) {
      await run.mark('fail', {
        'type': error.runtimeType.toString(),
        'phase': run.phase,
      });
      rethrow;
    }
  });
}

final class _OrderBinding extends IntegrationTestWidgetsFlutterBinding {
  bool completed = false;
  @override
  void postTest() {
    final success = Invoker.current?.liveTest.state.result.isFailing == false;
    super.postTest();
    completed = success;
  }
}

final class _Transport extends http.BaseClient {
  final client = IOClient(HttpClient()..findProxy = (_) => 'DIRECT');
  bool offline = false;
  int blocked = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    _check(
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

final class _Run implements CheckoutPort {
  _Run(this.path, this.data);
  final String path;
  final Map<String, dynamic> data;
  final draft = SharedPreferencesCheckoutDraftStore();
  late final String scenario = data['case'] as String;
  late final String shop = data['shop'] as String;
  late final bool delivery = scenario == 'delivery';
  late final bool restart;
  late final PlatformCheckoutPort remote;
  String phase = 'boot';
  String? orderId;
  String? orderCode;
  int? version;
  int attempts = 0;
  bool allowSend = false;
  bool canRetry = false;
  int reads = 0;
  File file(String key) => File('$path/${data['namespace']}.$key');
  Future<void> mark(String key, [Map<String, Object?> other = const {}]) async {
    final tmp = file('$key.tmp');
    await tmp.writeAsString(jsonEncode({'pid': pid, ...other}), flush: true);
    await tmp.rename(file(key).path);
  }

  Future<void> barrier(String key) async {
    final until = DateTime.now().add(const Duration(seconds: 9));
    while (!await file('allow-$key').exists()) {
      _check(DateTime.now().isBefore(until), 'barriera $key');
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  Future<CheckoutLocalDraft?> read() =>
      draft.read(ownerSubjectId: data['owner'] as String, shopSlug: shop);

  @override
  Future<Object?> invoke(
    String function,
    Map<String, Object?> parameters,
  ) async {
    if (function.startsWith('customer_checkout_quote_create_')) {
      version = parameters['p_cart_version'] as int;
    }
    if (function == 'customer_order_read_v2') {
      _check(parameters['p_order_id'] == orderId, 'lettura ordine');
      reads++;
    }
    if (function != 'customer_order_create_v2') {
      return remote.invoke(function, parameters);
    }
    final elapsed = Stopwatch()..start();
    if (!allowSend) {
      file('extra').writeAsStringSync('invio inatteso', flush: true);
      throw StateError('invio inatteso');
    }
    allowSend = false;
    attempts++;
    final op = (await read())!.pendingOperation!;
    final method = delivery ? 'cash_on_delivery' : 'pay_at_pickup';
    _check(
      op.kind == CheckoutPendingOperationKind.order &&
          op.cartVersion == version &&
          op.quoteId == parameters['p_quote_id'] &&
          op.expectedQuoteVersion == parameters['p_expected_quote_version'] &&
          op.idempotencyKey == parameters['p_idempotency_key'] &&
          op.paymentMethod ==
              (delivery
                  ? CheckoutPaymentMethod.cashOnDelivery
                  : CheckoutPaymentMethod.payAtPickup) &&
          method == parameters['p_payment_method'],
      'journal',
    );
    if (!restart && attempts == 1) {
      await mark('before', {'params': parameters, 'version': version});
      await barrier('before');
      if (scenario == 'before') {
        canRetry = true;
        throw const SocketException('prima della trasmissione');
      }
    } else {
      final prior =
          jsonDecode(await file('before').readAsString())
              as Map<String, dynamic>;
      _check(
        jsonEncode(parameters) == jsonEncode(prior['params']) &&
            version == prior['version'],
        'replay',
      );
    }
    final result = await remote.invoke(function, parameters) as Map;
    final replay = restart || attempts == 2 && scenario == 'timeout';
    _check(
      result['status'] == 'ok' &&
          result['idempotent'] == replay &&
          result['currencyCode'] == 'CLP' &&
          result['totalClp'] == data['expectedTotal'] &&
          (orderId == null || orderId == result['orderId']),
      'ricevuta',
    );
    orderId = result['orderId'] as String;
    orderCode = result['orderCode'] as String;
    if (!replay) {
      await mark('commit', {
        'id': orderId,
        'elapsedMs': elapsed.elapsedMilliseconds,
        'attempts': attempts,
      });
      if (scenario == 'cut' || delivery) {
        // Il primo processo non deve ricevere alcuna risposta, nemmeno
        // un timeout. Il controllore esterno verifica il termine del PID.
        await Completer<void>().future;
      }
      await barrier('commit');
      canRetry = scenario == 'timeout';
      if (scenario == 'timeout') throw TimeoutException('risposta persa');
    }
    return result;
  }

  Future<void> execute(WidgetTester tester) async {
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
    final client = sb.client;
    Future<void> signIn({bool second = false}) async {
      await client.auth.signInWithPassword(
        email: data[second ? 'emailB' : 'email'] as String,
        password: data[second ? 'passwordB' : 'password'] as String,
      );
    }

    if (!restart) await signIn();
    _check(client.auth.currentUser?.id == data['owner'], 'sessione');
    remote = PlatformCheckoutPort(client);
    if (restart) {
      final committed = jsonDecode(await file('commit').readAsString()) as Map;
      final killed = jsonDecode(await file('killed').readAsString()) as Map;
      _check(
        committed['pid'] != pid &&
            killed['pid'] == committed['pid'] &&
            (killed['upperBoundMs'] as int) < 10000 &&
            committed['attempts'] == 1 &&
            !await file('extra').exists() &&
            !await file('fail').exists(),
        'nuovo processo',
      );
      orderId = committed['id'] as String;
      version =
          (jsonDecode(await file('before').readAsString()) as Map)['version']
              as int;
    }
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
    Future<void> wait(String step, bool Function() ready) async {
      phase = step;
      final until = DateTime.now().add(const Duration(seconds: 18));
      while (!ready()) {
        _check(DateTime.now().isBefore(until), 'attesa $step');
        await tester.pump(const Duration(milliseconds: 70));
      }
    }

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
    Finder findKey(String key) => find.byKey(ValueKey(key));
    Future<Finder> show(String key) async {
      final target = findKey(key);
      await wait(key, () => target.evaluate().isNotEmpty);
      await tester.ensureVisible(target);
      await wait(key, () {
        if (target.hitTestable().evaluate().isEmpty) return false;
        final widget = tester.widget(target);
        return widget is! ButtonStyleButton || widget.enabled;
      });
      return target;
    }

    Future<void> tap(String key) async {
      await tester.tap(await show(key));
      await tester.pumpAndSettle();
    }

    final amount = delivery ? r'$6.970' : r'$3.980';
    if (restart) {
      await tap('nav-cart');
      await show('cart-recover-order');
      _check(
        attempts == 0 &&
            transport.blocked > 0 &&
            find.text('Verificar mi pedido').evaluate().isNotEmpty,
        'ripresa offline',
      );
      await mark('offline');
      await barrier('offline');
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
          _check(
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
      final retry = await show('cart-recover-order');
      allowSend = true;
      await tester.tap(retry);
      await tester.pumpAndSettle();
    } else {
      final item = data['publication'] as String;
      await tap('nav-catalog');
      await tester.enterText(await show('catalog-search'), 'Café');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tap('open-product-$item');
      await show('product-detail-content');
      await tap('add-to-cart-$item');
      await tester.tap(
        find.byTooltip(
          MaterialLocalizations.of(
            tester.element(findKey('product-detail-content')),
          ).backButtonTooltip,
        ),
      );
      await tester.pumpAndSettle();
      await tap('nav-cart');
      await tap('cart-increase-$item');
      await wait(
        'totale carrello',
        () => find.text(r'$3.980').evaluate().isNotEmpty,
      );
      await tap('cart-checkout');
      await tap('checkout-mode-${data['mode']}');
      await tap('checkout-next-mode');
      await tap('checkout-next-destination');
      await tap('checkout-slot-${data['slot']}');
      await tap('checkout-next-slot');
      await tap(
        delivery
            ? 'checkout-payment-cashOnDelivery'
            : 'checkout-payment-payAtPickup',
      );
      await tap('checkout-create-quote');
      await show('checkout-authoritative-total');
      _check(
        find
            .descendant(
              of: findKey('checkout-authoritative-total'),
              matching: find.text(amount),
            )
            .evaluate()
            .isNotEmpty,
        'preventivo',
      );
      await tap('checkout-confirm-quote');
      await tap('checkout-open-payment');
      _check(
        tester.widget<Text>(await show('payment-authoritative-total')).data ==
            amount,
        'pagamento',
      );
      final button = await show('payment-confirm-order');
      allowSend = true;
      await tester.tap(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      if (scenario == 'before' || scenario == 'timeout') {
        await wait(
          'incertezza',
          () => find
              .textContaining('No sabemos si la tienda recibió tu pedido')
              .evaluate()
              .isNotEmpty,
        );
        _check(attempts == 1 && canRetry, 'doppio tap e barriera');
        final retry = await show('storefront-status-action');
        allowSend = true;
        await tester.tap(retry);
        await tester.pumpAndSettle();
      }
    }
    await show('checkout-order-authoritative-total');
    _check(
      attempts ==
              (!restart && (scenario == 'before' || scenario == 'timeout')
                  ? 2
                  : 1) &&
          (!restart && scenario != 'timeout' || reads == 1) &&
          orderId != null &&
          (await read())?.orderId == orderId &&
          find
              .descendant(
                of: findKey('checkout-order-authoritative-total'),
                matching: find.text(amount),
              )
              .evaluate()
              .isNotEmpty &&
          find.text(orderCode!).evaluate().isNotEmpty,
      'conferma',
    );
    await tap('checkout-order-continue');
    await tap('nav-orders');
    await tap('order-card-$orderId');
    await show('order-detail-header');
    _check(
      find.text(orderCode!).evaluate().isNotEmpty &&
          find.text(amount).evaluate().isNotEmpty,
      'dettaglio',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    container.dispose();
    await client.auth.signOut(scope: SignOutScope.local);
    await storage.removePersistedSession();
    _check(!await storage.hasAccessToken(), 'pulizia sessione');
  }
}
