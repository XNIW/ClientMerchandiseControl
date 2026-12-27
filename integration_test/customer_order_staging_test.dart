import 'dart:io';

import 'package:client_merchandise_control/app/client_merchandise_control_app.dart';
import 'package:client_merchandise_control/app/router/app_router.dart';
import 'package:client_merchandise_control/bootstrap.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_state.dart';
import 'package:client_merchandise_control/core/backend/secure_supabase_auth_storage.dart';
import 'package:client_merchandise_control/core/backend/supabase_bootstrap.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/config/app_environment.dart';
import 'package:client_merchandise_control/core/config/release_config_attestation.dart';
import 'package:client_merchandise_control/features/auth/application/auth_controller.dart';
import 'package:client_merchandise_control/features/auth/data/supabase_auth_repository.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_state.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/cart/data/supabase_customer_cart_repository.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_models.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/checkout/data/supabase_checkout_repository.dart';
import 'package:client_merchandise_control/features/delivery_context/data/supabase_delivery_context_repository.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'support/order_journey.dart';
import 'support/staging_cart_port.dart';
import 'support/staging_order_manifest.dart';
import 'support/staging_session.dart';
import 'support/store_readiness.dart';

/// Solo sul Client di prova dedicato. Il browser e il consenso restano umani.
void main() => registerOrderJourney(
  'Acquisto sul progetto TEST con OAuth',
  'task054-staging.json',
  (path, data) {
    final config = AppConfig.fromEnvironment();
    checkOrder(
      config.environment == AppEnvironment.staging &&
          config.testConfigSha256 != null &&
          config.googleAuthEnabled &&
          config.supabaseUrl == TestReleaseConfigAttestation.backendOrigin,
      'attestazione TEST',
    );
    return _Staging(path, data, config)..validateInput();
  },
);

final class _OfflineStart extends HttpOverrides {
  bool offline = true;
  int blocked = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (url) {
      if (offline) {
        if (url.origin == TestReleaseConfigAttestation.backendOrigin &&
            url.path == '/rest/v1/rpc/customer_cart_read_v1') {
          blocked++;
        }
        throw const SocketException('Avvio offline');
      }
      return HttpClient.findProxyFromEnvironment(url);
    };
    return client;
  }
}

final class _Staging extends OrderJourney {
  _Staging(super.path, super.data, this.config);
  final AppConfig config;
  late final ProviderContainer container;
  final network = _OfflineStart();
  int? _contextVersion;
  String? _verifiedOwner;
  String? _revocationNonce;
  String? _quoteId;
  Map<String, Object?>? _firstRequest;
  late final cartPort = StagingCartPort(
    remote: PlatformCustomerCartPort(client),
    shop: shop,
    publication: data['publication'] as String,
    validateOwner: ({required bool writing}) {
      if (!writing &&
          scenario == 'cut' &&
          restart &&
          client.auth.currentUser?.id == data['ownerB']) {
        validateInput();
        return;
      }
      validateSession();
    },
  );
  SupabaseClient get client => Supabase.instance.client;

  @override
  CheckoutPort get remote => PlatformCheckoutPort(client);

  @override
  Future<Object?> invoke(
    String function,
    Map<String, Object?> parameters,
  ) async {
    if (function.startsWith('customer_checkout_quote_create_')) {
      checkOrder(
        !restart &&
            cartPort.complete &&
            _contextVersion != null &&
            function == 'customer_checkout_quote_create_v2' &&
            parameters['p_shop_slug'] == shop &&
            parameters['p_fulfillment_mode'] == data['mode'] &&
            parameters['p_address_id'] == data['address'] &&
            parameters['p_pickup_point_id'] == data['pickup'] &&
            parameters['p_slot_id'] == data['slot'] &&
            parameters['p_expected_context_version'] == _contextVersion,
        'contesto preventivo',
      );
      final response = await super.invoke(function, parameters) as Map;
      _quoteId = response['quoteId'] as String?;
      return response;
    }
    if (function == 'customer_checkout_quote_confirm_v1' ||
        (!restart && function == 'customer_order_create_v2')) {
      checkOrder(
        _quoteId != null && parameters['p_quote_id'] == _quoteId,
        'identità preventivo',
      );
    }
    if (function == 'customer_order_create_v2' && scenario == 'double') {
      _firstRequest ??= Map.unmodifiable(parameters);
    }
    return super.invoke(function, parameters);
  }

  void validateInput() => validateStagingOrder(
    data,
    digest: const String.fromEnvironment('TASK054_CASE_SHA256'),
    shop: config.storefrontShopSlug!,
    platform: Platform.operatingSystem,
    now: DateTime.now().toUtc(),
  );

  @override
  void validateSession() {
    validateInput();
    final session = client.auth.currentSession;
    final auth = container.read(authControllerProvider);
    checkOrder(
      auth is AuthAuthenticated &&
          auth.customer.subjectId == data['owner'] &&
          session != null &&
          !session.isExpired &&
          session.user.id == data['owner'] &&
          !session.user.isAnonymous,
      'identità TEST',
    );
  }

  @override
  Future<void> execute(WidgetTester tester) async {
    this.tester = tester;
    if (await file('fail').exists()) {
      await _retryRevocations();
      return;
    }
    restart = await file('commit').exists();
    checkOrder(
      restart
          ? (scenario == 'cut' || delivery)
          : !await file('before').exists(),
      'riuso run',
    );
    await verifyRestart();
    checkOrder(
      await SecureSupabaseAuthStorage.standardInstance.hasAccessToken() ==
          restart,
      'installazione dedicata',
    );
    network.offline = restart;
    try {
      await HttpOverrides.runWithHttpOverrides(_exercise, network);
    } finally {
      try {
        try {
          await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          container.dispose();
        }
      } finally {
        final storage = SecureSupabaseAuthStorage.standardInstance;
        await storage.clearPendingOAuth();
        // Il marker logoutRequested è intenzionale fino al login successivo.
        // Una revoca cifrata ancora in coda, invece, richiede recupero.
        checkOrder(
          !await storage.hasAccessToken() &&
              await storage.pendingLogoutSession() == null &&
              (await storage.pendingRemoteRevocations()).isEmpty &&
              await storage.getItem(
                    key: SecureSupabaseAuthStorage.sdkPkceStorageKey,
                  ) ==
                  null,
          'pulizia sessione e revoca',
        );
      }
    }
  }

  // Il recupero del logout non cambia il risultato dell'acquisto. Mantiene
  // anche il draft e il primo errore per la riconciliazione indipendente.
  @override
  String get unexpectedSendMarker => _revocationNonce == null
      ? super.unexpectedSendMarker
      : 'revocation-extra-$_revocationNonce';

  @override
  Future<void> mark(String key, [Map<String, Object?> other = const {}]) async {
    final nonce = _revocationNonce;
    if (nonce != null) {
      await super.mark('revocation-$key-$nonce', other);
      return;
    }
    if (key == 'fail' && await file('fail').exists()) return;
    await super.mark(key, other);
  }

  Future<void> _retryRevocations() async {
    phase = 'revocation';
    validateInput();
    final request = file('retry-revocations');
    final nonce = await request.readAsString();
    checkOrder(
      RegExp(r'^[a-f0-9]{32}$').hasMatch(nonce) &&
          !await file('pass').exists() &&
          !await file('used-$nonce').exists(),
      'richiesta di revoca',
    );
    _revocationNonce = nonce;
    await request.rename(file('used-$nonce').path);
    checkOrder(
      await SharedPreferencesAuthInstallationMarkerStore()
          .isCurrentInstallMarked(),
      'installazione originale',
    );
    final storage = SecureSupabaseAuthStorage.standardInstance;
    await storage.initialize();
    checkOrder(
      storage.logoutRequested &&
          !await storage.hasAccessToken() &&
          await storage.getItem(
                key: SecureSupabaseAuthStorage.sdkPkceStorageKey,
              ) ==
              null,
      'logout in sospeso',
    );
    final pending = [
      if (await storage.pendingLogoutSession() case final String value) value,
      for (final item in await storage.pendingRemoteRevocations()) item.session,
    ];
    await SupabaseBootstrap.initialize(config);
    checkOrder(client.auth.currentSession == null, 'sessione attiva');
    await verifyRevocationOwners(
      pending,
      owners: {
        data['owner'] as String,
        if (scenario == 'cut' && await file('verified-b').exists())
          data['ownerB'] as String,
      },
      verify: (token) async => (await client.auth.getUser(token)).user?.id,
    );
    validateInput();
    await SupabaseAuthRepository(
      authPort: PlatformSupabaseAuthPort(client),
      secureStorage: storage,
      redirectUri: config.authRedirectUri!,
    ).retryPendingRemoteRevocations();
    checkOrder(
      client.auth.currentSession == null &&
          !await storage.hasAccessToken() &&
          await storage.pendingLogoutSession() == null &&
          (await storage.pendingRemoteRevocations()).isEmpty &&
          await storage.getItem(
                key: SecureSupabaseAuthStorage.sdkPkceStorageKey,
              ) ==
              null,
      'revoca ancora in sospeso',
    );
  }

  void route(String location) => container.read(appRouterProvider).go(location);

  Future<void> _exercise() async {
    container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        signOutCleanupOverride,
        customerCartRepositoryProvider.overrideWith(
          (_) => SupabaseCustomerCartRepository(port: cartPort),
        ),
        checkoutRepositoryProvider.overrideWithValue(
          SupabaseCheckoutRepository(port: this),
        ),
      ],
    );
    await withStagingSessionCleanup(
      container,
      verifiedOwner: () => _verifiedOwner,
      sdkOwner: () => client.auth.currentUser?.id,
      exercise: _purchase,
    );
  }

  Future<void> _purchase() async {
    final authOrigins = <(AuthSessionOrigin, String)>[];
    container.listen(authControllerProvider, (_, next) {
      if (next is AuthAuthenticated) {
        authOrigins.add((next.origin, next.customer.subjectId));
      }
    }, fireImmediately: true);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const ClientMerchandiseControlApp(locale: Locale('es', 'CL')),
      ),
    );
    Future<void> login(String owner) async {
      _verifiedOwner = null;
      authOrigins.clear();
      await tap('nav-account');
      await tester.tap(await show('account-google-button'));
      await tester.pump();
      phase = 'OAuth';
      final timeout = DateTime.now().add(const Duration(minutes: 4));
      while (!authOrigins.any(
        (item) => item.$1 == AuthSessionOrigin.callback,
      )) {
        final state = container.read(authControllerProvider);
        checkOrder(
          DateTime.now().isBefore(timeout) &&
              (state is AuthAuthenticating || state is AuthAuthenticated),
          'callback TEST',
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
      checkOrder(
        authOrigins
                    .where((item) => item.$1 == AuthSessionOrigin.callback)
                    .single
                    .$2 ==
                owner &&
            (await client.auth.getUser()).user?.id == owner,
        'identità server',
      );
      _verifiedOwner = owner;
      if (scenario == 'cut' && owner == data['ownerB']) {
        await mark('verified-b');
      }
    }

    Future<void> ready() async {
      await container.read(backendReadinessControllerProvider.notifier).retry();
      checkOrder(
        container.read(backendReadinessControllerProvider) ==
            BackendReadinessState.ready,
        'readiness',
      );
    }

    if (restart) {
      await wait(
        'sessione ripristinata',
        () => authOrigins.contains((
          AuthSessionOrigin.restored,
          data['owner'] as String,
        )),
      );
      _verifiedOwner = data['owner'] as String;
    } else {
      await ready();
      await login(data['owner'] as String);
      await _verifyFixture();
      checkOrder(!cartPort.rejected, 'carrello iniziale');
      cartPort.enabled = true;
    }
    validateSession();
    route(AppRoutes.homeLocation);
    await tester.pumpAndSettle();
    await purchase(
      offlineBlocked: () => network.blocked > 0,
      reconnect: () async {
        network.offline = false;
        await ready();
        if (scenario == 'cut') {
          for (final key in ['ownerB', 'owner']) {
            await tap('nav-account');
            await tap('account-logout-button');
            await wait(
              'uscita',
              () => container.read(authControllerProvider) is AuthGuest,
            );
            await login(data[key] as String);
            await tap('nav-cart');
            await wait(
              'journal',
              () => container.read(checkoutRecoveryProvider).hasValue,
            );
            await tester.pumpAndSettle();
            checkOrder(
              (findKey('cart-recover-order').evaluate().isNotEmpty) ==
                      (key == 'owner') &&
                  attempts == 0,
              'isolamento account',
            );
            if (key == 'ownerB') {
              final denied =
                  await remote.invoke('customer_order_read_v2', {
                        'p_order_id': orderId,
                      })
                      as Map;
              checkOrder(
                denied['status'] == 'not_found' &&
                    !denied.toString().contains(orderId!),
                'isolamento B',
              );
            }
          }
        }
        validateSession();
        checkOrder(
          (await client.auth.getUser()).user?.id == data['owner'] &&
              await draft.read(
                    ownerSubjectId: data['owner'] as String,
                    shopSlug: data['secondShop'] as String,
                  ) ==
                  null &&
              attempts == 0,
          'ripresa scope',
        );
      },
    );
    checkOrder(
      restart ? !cartPort.rejected : cartPort.complete,
      'scritture carrello',
    );
    validateSession();
    final receipt = await SupabaseCheckoutRepository(
      port: remote,
    ).readOrder(shopSlug: shop, orderId: orderId!);
    final order = receipt.order;
    checkOrder(
      order != null &&
          order.id == orderId &&
          order.code == orderCode &&
          order.subtotalClp == data['subtotal'] &&
          order.totalClp == data['expectedTotal'] &&
          order.fulfillment != null &&
          order.items.single.quantity == 2,
      'rilettura indipendente ordine',
    );
    final other =
        await remote.invoke('customer_order_detail_v1', {
              'p_shop_slug': data['secondShop'],
              'p_order_id': orderId,
            })
            as Map;
    checkOrder(
      other['status'] == 'not_found' && !other.toString().contains(orderId!),
      'isolamento T',
    );
    if (scenario == 'double') {
      // Solo sul caso isolato, dopo la verifica della ricevuta. La barriera
      // host controlla nuovamente tutti i conteggi al termine della prova.
      validateSession();
      final conflict =
          await remote.invoke('customer_order_create_v2', {
                ..._firstRequest!,
                'p_payment_method': 'cash_on_delivery',
              })
              as Map;
      checkOrder(conflict['status'] == 'idempotency_conflict', 'conflitto');
    }
    route(AppRoutes.homeLocation);
    await tester.pumpAndSettle();
    await tap('nav-account');
    await tap('account-logout-button');
    await wait(
      'logout',
      () => container.read(authControllerProvider) is AuthGuest,
    );
    checkOrder(
      !await SecureSupabaseAuthStorage.standardInstance.hasAccessToken(),
      'sessione residua',
    );
  }

  Future<void> _verifyFixture() async {
    phase = 'fixture';
    validateSession();
    final repository = container.read(checkoutRepositoryProvider);
    final options = await repository.loadOptions(shopSlug: shop);
    final payments = await repository.loadPaymentOptions(shopSlug: shop);
    final slot = options.slot(data['slot'] as String);
    final context = await SupabaseDeliveryContextRepository(
      port: PlatformDeliveryContextPort(client),
    ).read(shopSlug: shop);
    _contextVersion = context?.version;
    checkOrder(
      hasPurchaseSlots(options) &&
          hasOfflinePayments(payments, shop) &&
          context != null &&
          context.isCheckoutReady &&
          context.ownerUserId == data['owner'] &&
          context.mode.name == data['mode'] &&
          context.addressId == data['address'] &&
          context.estimatedFeeClp == data['expectedTotal'] - data['subtotal'] &&
          slot != null &&
          slot.mode.name == data['mode'] &&
          slot.startsAt.isAfter(options.serverTime) &&
          slot.deliveryZoneId == data['zone'] &&
          slot.deliveryZoneId == context.deliveryZoneId &&
          slot.pickupPointId == data['pickup'] &&
          slot.pickupPointId == context.pickupPointId,
      'modalità, contesto, fascia o pagamento',
    );
    final store = container.read(storefrontRepositoryProvider);
    final product = await store.fetchProductDetail(
      shopSlug: shop,
      publicationId: data['publication'] as String,
      cancellation: StorefrontRequestCancellation(),
    );
    final home = await store.fetchHome(
      shopSlug: shop,
      cancellation: StorefrontRequestCancellation(),
    );
    final offer = home.offers.singleWhere((p) => p.id == product.id);
    checkOrder(
      product.catalogVersion == data['catalogVersion'] &&
          product.promotion?.id == data['promotion'] &&
          product.priceClp == data['unitPrice'] &&
          sameActivePromotion(offer, product, options.serverTime),
      'prodotto o promozione',
    );
    final cart = await container
        .read(customerCartRepositoryProvider)
        .read(shopSlug: shop);
    checkOrder(
      cart.status == CartRemoteStatus.ok &&
          cart.snapshot?.items.isEmpty == true &&
          await read() == null,
      'carrello iniziale',
    );
  }
}
