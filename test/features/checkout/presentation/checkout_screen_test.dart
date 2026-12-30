import 'dart:io' show Platform;

import 'package:client_merchandise_control/app/design_system/tokens/app_sizes.dart';
import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/app/theme/app_theme.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/formatting/shop_date_time_formatter.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_controller.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/account/domain/customer_account_models.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/cart/application/cart_state.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_failure.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_controller.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_state.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_failure.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_controller.dart';
import 'package:client_merchandise_control/features/checkout/presentation/checkout_screen.dart';
import 'package:client_merchandise_control/features/checkout/presentation/checkout_payment_screen.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../checkout_test_support.dart';

void main() {
  late GoRouter router;

  Widget buildApp({
    required FakeCheckoutRepository repository,
    bool authenticated = true,
    bool initialDelivery = false,
    int deliveryVersion = 1,
    DateTime? deliverySelectedAt,
    Locale locale = const Locale('es', 'CL'),
    ThemeMode themeMode = ThemeMode.light,
    TextScaler textScaler = TextScaler.noScaling,
    MemoryCheckoutDraftStore? draftStore,
    CartState? cartState,
  }) {
    router = GoRouter(
      initialLocation: AppRoutes.checkoutLocation,
      routes: [
        GoRoute(
          path: AppRoutes.checkoutLocation,
          builder: (context, state) => const CheckoutScreen(),
        ),
        GoRoute(
          path: AppRoutes.checkoutPaymentLocation,
          builder: (context, state) => const CheckoutPaymentScreen(),
        ),
        GoRoute(
          path: AppRoutes.cartLocation,
          builder: (context, state) =>
              const Scaffold(body: Text('cart-destination')),
        ),
        GoRoute(
          path: AppRoutes.catalogLocation,
          builder: (context, state) =>
              const Scaffold(body: Text('catalog-destination')),
        ),
        GoRoute(
          path: AppRoutes.accountLocation,
          builder: (context, state) =>
              const Scaffold(body: Text('account-destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    final cart = checkoutTestCart();
    final identity = authenticated ? _identity() : null;
    return ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(_config()),
        customerAccountIdentityProvider.overrideWithValue(identity),
        checkoutCartStateProvider.overrideWithValue(
          cartState ??
              CartState(
                status: CartViewStatus.ready,
                isAuthenticated: authenticated,
                snapshot: cart,
              ),
        ),
        checkoutAccountStateProvider.overrideWithValue(
          authenticated
              ? CustomerAccountState(
                  status: CustomerAccountStatus.ready,
                  snapshot: CustomerAccountSnapshot(
                    profile: null,
                    addresses: [checkoutTestCustomerAddress()],
                    deletionRequest: null,
                    loadedAt: checkoutTestNow,
                  ),
                )
              : const CustomerAccountState.signedOut(),
        ),
        deliveryContextControllerProvider.overrideWith(
          () => TestDeliveryContextController(
            authenticated: authenticated,
            initialDelivery: initialDelivery,
            deliveryVersion: deliveryVersion,
            deliverySelectedAt: deliverySelectedAt,
          ),
        ),
        checkoutCartRefreshProvider.overrideWithValue(() async {}),
        checkoutRepositoryProvider.overrideWithValue(repository),
        checkoutDraftStoreProvider.overrideWithValue(
          draftStore ?? MemoryCheckoutDraftStore(),
        ),
        checkoutClockProvider.overrideWithValue(() => checkoutTestNow),
        customerIdempotencyKeyFactoryProvider.overrideWithValue(
          () => checkoutTestKey,
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        routerConfig: router,
      ),
    );
  }

  testWidgets('fasce esaurite, aggiorna sul posto senza inviare il carrello', (
    tester,
  ) async {
    final repository = FakeCheckoutRepository();
    await tester.pumpWidget(
      buildApp(repository: repository, textScaler: const TextScaler.linear(2)),
    );
    await tester.pumpAndSettle();
    for (final key in [
      'checkout-mode-reservation',
      'checkout-next-mode',
      'checkout-pickup-$checkoutTestPoint',
      'checkout-next-destination',
    ]) {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(
      find.text('Ya no hay horarios disponibles para esta selección.'),
      findsOneWidget,
    );
    final refresh = find.text('Actualizar horarios');
    expect(refresh, findsOneWidget);
    await tester.ensureVisible(refresh);
    await tester.pumpAndSettle();
    repository.options = checkoutTestOptions(withReservationSlot: true);
    final initial = repository.loadOptionsCalls;
    await tester.tap(refresh);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(repository.loadOptionsCalls, initial + 1);
    expect(
      find.byKey(
        const ValueKey('checkout-slot-53000000-0000-4000-8000-000000000033'),
      ),
      findsOneWidget,
    );
    expect(repository.createRequests, isEmpty);
    expect(repository.orderRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final offline in [false, true]) {
    for (final stage in ['preventivo', 'conferma', 'ordine']) {
      testWidgets(
        'fascia rifiutata in $stage, offline=$offline, torna alla scelta e conserva il ritiro',
        (tester) async {
          final repository = FakeCheckoutRepository()
            ..createOutcomes.add(
              stage == 'preventivo'
                  ? checkoutTestResponse(
                      status: CheckoutRemoteStatus.slotUnavailable,
                    )
                  : checkoutTestResponse(quote: checkoutTestQuoteSnapshot()),
            )
            ..confirmOutcomes.add(
              stage == 'conferma'
                  ? checkoutTestResponse(
                      status: CheckoutRemoteStatus.slotUnavailable,
                    )
                  : checkoutTestResponse(
                      status: CheckoutRemoteStatus.confirmed,
                      quote: checkoutTestQuoteSnapshot(
                        status: CheckoutQuoteStatus.confirmed,
                      ),
                    ),
            )
            ..orderOutcomes.add(
              checkoutTestOrderResponse(
                status: CheckoutOrderRemoteStatus.slotUnavailable,
              ),
            );
          final draft = MemoryCheckoutDraftStore();
          await tester.pumpWidget(
            buildApp(repository: repository, draftStore: draft),
          );
          await tester.pumpAndSettle();
          Future<void> tap(String key) async {
            final target = find.byKey(ValueKey(key));
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          for (final key in [
            'checkout-mode-pickup',
            'checkout-next-mode',
            'checkout-next-destination',
            'checkout-slot-$checkoutTestPickupSlot',
            'checkout-next-slot',
            'checkout-payment-payAtPickup',
          ]) {
            await tap(key);
          }
          final first = repository.options;
          repository.options = StorefrontFulfillmentOptions(
            status: first.status,
            shopSlug: first.shopSlug,
            currencyCode: first.currencyCode,
            timeZone: first.timeZone,
            modes: first.modes,
            pickupPoints: first.pickupPoints,
            deliveryZones: first.deliveryZones,
            slots: [],
            serverTime: first.serverTime,
          );
          if (offline) {
            repository.optionsError = const CheckoutRepositoryException(
              CheckoutFailureKind.offline,
            );
          }
          await tap('checkout-create-quote');
          if (stage != 'preventivo') await tap('checkout-confirm-quote');
          if (stage == 'ordine') {
            await tap('checkout-open-payment');
            await tap('payment-confirm-order');
          }
          if (offline) {
            repository.optionsError = null;
            await tap('checkout-failure-action');
          }
          final saved = await draft.read(
            ownerSubjectId: checkoutTestOwner,
            shopSlug: 'storefront-test',
          );
          expect(saved!.step, CheckoutStep.slot);
          expect(saved.selection.slotId, isNull);
          expect(saved.selection.pickupPointId, checkoutTestPoint);
          expect(saved.pendingOperation, isNull);
          expect(saved.quoteId, isNull);
          expect(
            find.byKey(const ValueKey('checkout-slot-$checkoutTestPickupSlot')),
            findsNothing,
          );
          final refresh = find.text('Actualizar horarios');
          expect(refresh, findsOneWidget);
          repository.options = first;
          await tester.ensureVisible(refresh);
          await tester.pumpAndSettle();
          if (offline) {
            repository.optionsError = const CheckoutRepositoryException(
              CheckoutFailureKind.offline,
            );
          }
          await tester.tap(refresh);
          await tester.pumpAndSettle();
          if (offline) {
            repository.optionsError = null;
            await tap('checkout-failure-action');
          }
          expect(
            find.byKey(const ValueKey('checkout-slot-$checkoutTestPickupSlot')),
            findsOneWidget,
          );
          expect(repository.createRequests, hasLength(1));
          expect(
            repository.orderRequests,
            hasLength(stage == 'ordine' ? 1 : 0),
          );
        },
      );
    }
  }
  for (final version in [1, 8]) {
    testWidgets(
      'zona ritirata, cambio modalità e nuova selezione v$version dopo v7',
      (tester) async {
        final repository = FakeCheckoutRepository()
          ..createOutcomes.add(
            checkoutTestResponse(status: CheckoutRemoteStatus.unsupportedZone),
          );
        final draft = MemoryCheckoutDraftStore();
        await tester.pumpWidget(
          buildApp(
            repository: repository,
            initialDelivery: true,
            deliveryVersion: 7,
            draftStore: draft,
          ),
        );
        await tester.pumpAndSettle();
        for (final key in [
          'checkout-mode-delivery',
          'checkout-next-mode',
          'checkout-next-destination',
          'checkout-slot-$checkoutTestDeliverySlot',
          'checkout-next-slot',
          'checkout-payment-cashOnDelivery',
          'checkout-create-quote',
        ]) {
          final target = find.byKey(ValueKey(key));
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        expect(
          find.text(
            'La dirección quedó fuera de la zona de entrega seleccionada.',
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('checkout-manage-addresses')),
          findsOneWidget,
        );
        final next = find.byKey(const ValueKey('checkout-next-destination'));
        void blocked() {
          expect(tester.widget<FilledButton>(next).onPressed, isNull);
          expect(
            find.byKey(
              const ValueKey('checkout-slot-$checkoutTestDeliverySlot'),
            ),
            findsNothing,
          );
        }

        blocked();
        for (final key in [
          'checkout-back-step',
          'checkout-mode-pickup',
          'checkout-mode-delivery',
          'checkout-next-mode',
        ]) {
          final target = find.byKey(ValueKey(key));
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        blocked();
        Future<void> reopen(int v, DateTime selectedAt) async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await tester.pumpWidget(
            buildApp(
              repository: repository,
              initialDelivery: true,
              deliveryVersion: v,
              deliverySelectedAt: selectedAt,
              draftStore: draft,
            ),
          );
          await tester.pumpAndSettle();
        }

        await reopen(7, checkoutTestNow);
        blocked();
        final saved = await draft.read(
          ownerSubjectId: checkoutTestOwner,
          shopSlug: 'storefront-test',
        );
        expect(saved!.step, CheckoutStep.destination);
        expect(saved.selection.slotId, isNull);
        expect(saved.pendingOperation, isNull);
        expect(saved.quoteId, isNull);
        expect(saved.selection.addressId, isNull);
        await reopen(version, checkoutTestNow.add(const Duration(seconds: 1)));
        expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('checkout-slot-$checkoutTestDeliverySlot')),
          findsOneWidget,
        );
        expect(repository.createRequests, hasLength(1));
        expect(repository.orderRequests, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('la prenotazione non eredita il costo della consegna', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(
        repository: FakeCheckoutRepository(
          options: checkoutTestOptions(withReservationSlot: true),
        ),
        initialDelivery: true,
      ),
    );
    await tester.pumpAndSettle();
    for (final key in [
      'checkout-mode-reservation',
      'checkout-next-mode',
      'checkout-pickup-$checkoutTestPoint',
      'checkout-next-destination',
      'checkout-slot-53000000-0000-4000-8000-000000000033',
      'checkout-next-slot',
    ]) {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('checkout-create-quote')), findsOneWidget);
    expect(find.text(r'$4.900'), findsNothing);
    expect(find.text(r'$0'), findsWidgets);
  });

  for (final failureSource in [
    'journalRead',
    'readOrder',
    'readOrderUnavailable',
    'noJournal',
  ]) {
    testWidgets(
      'failure CTA senza cart distingue recovery da assenza journal: $failureSource',
      (tester) async {
        final pending = failureSource == 'journalRead';
        final noJournal = failureSource == 'noJournal';
        final readOrderUnavailable = failureSource == 'readOrderUnavailable';
        final order = checkoutTestOrderSnapshot(
          idempotent: true,
          fulfillment: CheckoutOrderFulfillment(
            destinationTitle: 'Receipt recuperata',
            addressLine1: 'Avenida Uno 123',
            commune: 'Santiago',
            recipientName: null,
            recipientPhoneMasked: null,
            deliveryInstructions: null,
            slotLabel: 'Retiro confirmado',
            slotStartsAt: checkoutTestNow.add(const Duration(days: 1)),
            slotEndsAt: checkoutTestNow.add(const Duration(days: 1, hours: 2)),
          ),
        );
        final store = MemoryCheckoutDraftStore();
        if (!noJournal) {
          store.draft = CheckoutLocalDraft(
            ownerSubjectId: checkoutTestOwner,
            shopSlug: 'storefront-test',
            step: CheckoutStep.confirmation,
            selection: const CheckoutSelection(
              mode: CheckoutFulfillmentMode.pickup,
              pickupPointId: checkoutTestPoint,
              slotId: checkoutTestPickupSlot,
              paymentMethod: CheckoutPaymentMethod.payAtPickup,
            ),
            quoteId: checkoutTestQuote,
            orderId: pending ? null : checkoutTestOrder,
            pendingOperation: pending
                ? const CheckoutPendingOperation(
                    kind: CheckoutPendingOperationKind.order,
                    idempotencyKey: checkoutTestKey,
                    cartVersion: 7,
                    quoteId: checkoutTestQuote,
                    expectedQuoteVersion: 2,
                    paymentMethod: CheckoutPaymentMethod.payAtPickup,
                  )
                : null,
            updatedAt: checkoutTestNow,
          );
        }
        final originalIntent = store.draft?.pendingOperation;
        final repository = FakeCheckoutRepository()
          ..optionsError = const CheckoutRepositoryException(
            CheckoutFailureKind.offline,
          );
        if (pending) {
          store.readError = StateError('synthetic journal read failure');
          repository.orderOutcomes.add(
            checkoutTestOrderResponse(order: order, idempotent: true),
          );
        } else if (!noJournal) {
          repository.readOrderOutcome = readOrderUnavailable
              ? checkoutTestOrderResponse(
                  status: CheckoutOrderRemoteStatus.unavailable,
                )
              : const CheckoutRepositoryException(CheckoutFailureKind.offline);
        }
        final cartState = CartState.failure(
          isAuthenticated: true,
          failureKind: CartFailureKind.offline,
        );
        await tester.pumpWidget(
          buildApp(
            repository: repository,
            draftStore: store,
            cartState: cartState,
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(CheckoutScreen)),
        );
        final failure = container.read(checkoutControllerProvider);
        expect(failure.status, CheckoutViewStatus.failure);
        expect(failure.cart, isNull);
        expect(
          failure.failureKind,
          pending
              ? CheckoutFailureKind.unexpected
              : noJournal
              ? CheckoutFailureKind.cartUnavailable
              : readOrderUnavailable
              ? CheckoutFailureKind.unavailable
              : CheckoutFailureKind.offline,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(CheckoutScreen)),
        );
        final action = find.byKey(const ValueKey('checkout-failure-action'));
        expect(action, findsOneWidget);
        expect(
          find.descendant(
            of: action,
            matching: find.text(
              noJournal ? l10n.cartExploreCatalog : l10n.checkoutRetryAction,
            ),
          ),
          findsOneWidget,
        );
        expect(repository.orderRequests, isEmpty);
        expect(store.draft?.pendingOperation, same(originalIntent));
        expect(container.read(checkoutCartStateProvider), same(cartState));
        store.readError = null;
        repository.readOrderOutcome = checkoutTestOrderResponse(
          order: order,
          idempotent: true,
        );
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        if (noJournal) {
          expect(router.state.uri.path, AppRoutes.catalogLocation);
          expect(find.text('catalog-destination'), findsOneWidget);
          expect(repository.readOrderCalls, 0);
          expect(repository.orderRequests, isEmpty);
          expect(store.draft, isNull);
        } else {
          expect(router.state.uri.path, AppRoutes.checkoutLocation);
          if (pending) {
            expect(repository.orderRequests, isEmpty);
            final verify = find.byKey(const ValueKey('checkout-order-retry'));
            await tester.ensureVisible(verify);
            await tester.tap(verify);
            await tester.pumpAndSettle();
          }
          expect(
            find.byKey(const ValueKey('checkout-order-receipt')),
            findsOneWidget,
          );
          expect(find.text(checkoutTestOrderCode), findsOneWidget);
          expect(container.read(checkoutControllerProvider).order, same(order));
          expect(store.draft!.orderId, checkoutTestOrder);
          expect(store.draft!.pendingOperation, isNull);
          if (pending) {
            expect(
              repository.orderRequests.single.key,
              originalIntent!.idempotencyKey,
            );
            expect(repository.orderRequests.single.quoteId, checkoutTestQuote);
            expect(repository.orderRequests.single.version, 2);
            expect(
              repository.orderRequests.single.paymentMethod,
              CheckoutPaymentMethod.payAtPickup,
            );
            expect(repository.orderCartVersions, [7]);
          } else {
            expect(repository.readOrderCalls, 2);
            expect(repository.readOrderIds, [
              checkoutTestOrder,
              checkoutTestOrder,
            ]);
            expect(repository.orderRequests, isEmpty);
          }
        }
        expect(repository.loadOptionsCalls, 0);
        expect(repository.loadPaymentOptionsCalls, 0);
        expect(repository.createRequests, isEmpty);
        expect(container.read(checkoutCartStateProvider), same(cartState));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('guest vede gate Google senza perdere il carrello', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildApp(repository: FakeCheckoutRepository(), authenticated: false),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('checkout-google-sign-in')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('checkout-google-sign-in')))
          .height,
      greaterThanOrEqualTo(AppSizes.minimumTouchTarget),
    );
    expect(find.textContaining(checkoutTestPublication), findsNothing);
    await tester.tap(find.byKey(const ValueKey('checkout-continue-browsing')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, AppRoutes.cartLocation);
  });

  for (final pending in [false, true]) {
    testWidgets(
      'receipt ripristinata senza cart/opzioni usa UTC, pending=$pending',
      (tester) async {
        final order = checkoutTestOrderSnapshot(
          idempotent: true,
          fulfillment: CheckoutOrderFulfillment(
            destinationTitle: 'Tienda confirmada en receipt',
            addressLine1: 'Avenida Uno 123',
            commune: 'Santiago',
            recipientName: null,
            recipientPhoneMasked: null,
            deliveryInstructions: null,
            slotLabel: 'Retiro confirmado',
            slotStartsAt: checkoutTestNow.add(const Duration(days: 1)),
            slotEndsAt: checkoutTestNow.add(const Duration(days: 1, hours: 2)),
          ),
        );
        final store = MemoryCheckoutDraftStore()
          ..draft = CheckoutLocalDraft(
            ownerSubjectId: checkoutTestOwner,
            shopSlug: 'storefront-test',
            step: CheckoutStep.confirmation,
            selection: const CheckoutSelection(
              mode: CheckoutFulfillmentMode.pickup,
              pickupPointId: checkoutTestPoint,
              slotId: checkoutTestPickupSlot,
              paymentMethod: CheckoutPaymentMethod.payAtPickup,
            ),
            quoteId: checkoutTestQuote,
            orderId: pending ? null : checkoutTestOrder,
            pendingOperation: pending
                ? const CheckoutPendingOperation(
                    kind: CheckoutPendingOperationKind.order,
                    idempotencyKey: checkoutTestKey,
                    cartVersion: 7,
                    quoteId: checkoutTestQuote,
                    expectedQuoteVersion: 2,
                    paymentMethod: CheckoutPaymentMethod.payAtPickup,
                  )
                : null,
            updatedAt: checkoutTestNow,
          );
        final repository = FakeCheckoutRepository()
          ..optionsError = const CheckoutRepositoryException(
            CheckoutFailureKind.offline,
          )
          ..readOrderOutcome = checkoutTestOrderResponse(
            order: order,
            idempotent: true,
          );
        if (pending) {
          repository.orderOutcomes.addAll([
            const CheckoutRepositoryException(CheckoutFailureKind.timeout),
            checkoutTestOrderResponse(order: order, idempotent: true),
          ]);
        }
        final cartState = CartState.failure(
          isAuthenticated: true,
          failureKind: CartFailureKind.offline,
        );
        await tester.pumpWidget(
          buildApp(
            repository: repository,
            draftStore: store,
            cartState: cartState,
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(CheckoutScreen)),
        );
        if (pending) {
          final restored = container.read(checkoutControllerProvider);
          expect(restored.options, isNull);
          expect(restored.cart, isNull);
          expect(restored.pendingOperation!.idempotencyKey, checkoutTestKey);
          expect(repository.orderRequests, isEmpty);
          final verify = find.byKey(const ValueKey('checkout-order-retry'));
          await tester.ensureVisible(verify);
          await tester.tap(verify);
          await tester.pumpAndSettle();
          expect(repository.orderRequests, hasLength(1));
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          final retry = find.byKey(const ValueKey('checkout-order-retry'));
          expect(retry, findsOneWidget);
          await tester.ensureVisible(retry);
          await tester.tap(retry);
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
        final restored = container.read(checkoutControllerProvider);
        expect(restored.order, same(order));
        expect(restored.options, isNull);
        expect(restored.paymentOptions, isNull);
        expect(restored.cart, isNull);
        expect(
          find.byKey(const ValueKey('checkout-order-receipt')),
          findsOneWidget,
        );
        expect(find.text(checkoutTestOrderCode), findsOneWidget);
        expect(find.text(order.fulfillment!.destinationTitle), findsOneWidget);
        expect(find.text(order.fulfillment!.slotLabel), findsOneWidget);
        final expectedUtc = ShopDateTimeFormatter.format(
          tester.element(find.byType(CheckoutScreen)),
          order.placedAt,
          timeZone: 'UTC',
        );
        expect(find.textContaining(expectedUtc), findsOneWidget);
        expect(find.textContaining(' · UTC'), findsNWidgets(2));
        expect(find.text('4 ago 2026 19:00–21:00 · UTC'), findsOneWidget);
        expect(repository.loadOptionsCalls, 0);
        expect(repository.loadPaymentOptionsCalls, 0);
        expect(container.read(checkoutCartStateProvider), same(cartState));
        expect(store.draft!.orderId, checkoutTestOrder);
        expect(store.draft!.pendingOperation, isNull);
        if (pending) {
          expect(repository.orderRequests, hasLength(2));
          expect(repository.orderRequests.first, repository.orderRequests.last);
          expect(repository.orderCartVersions, [7, 7]);
        } else {
          expect(repository.orderRequests, isEmpty);
          expect(repository.readOrderCalls, 1);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('pickup crea ordine server-side e mostra receipt accessibile', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repository = FakeCheckoutRepository()
      ..createOutcomes.add(
        checkoutTestResponse(quote: checkoutTestQuoteSnapshot()),
      )
      ..confirmOutcomes.add(
        checkoutTestResponse(
          status: CheckoutRemoteStatus.confirmed,
          quote: checkoutTestQuoteSnapshot(
            status: CheckoutQuoteStatus.confirmed,
          ),
        ),
      )
      ..orderOutcomes.add(
        checkoutTestOrderResponse(order: checkoutTestOrderSnapshot()),
      );
    await tester.pumpWidget(buildApp(repository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('checkout-mode-pickup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-next-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-next-destination')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('checkout-slot-$checkoutTestPickupSlot')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-next-slot')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('checkout-payment-payAtPickup')),
      findsOneWidget,
    );
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('checkout-payment-selector')))
          .label,
      contains('Método de pago'),
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('checkout-payment-payAtPickup')))
          .height,
      greaterThanOrEqualTo(AppSizes.minimumTouchTarget),
    );
    final paymentMethod = find.byKey(
      const ValueKey('checkout-payment-payAtPickup'),
    );
    await tester.ensureVisible(paymentMethod);
    await tester.tap(paymentMethod);
    await tester.pumpAndSettle();

    expect(find.text('Total estimado'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('checkout-create-quote')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('checkout-authoritative-total')),
      findsOneWidget,
    );
    expect(find.text(r'$2.400'), findsWidgets);
    expect(find.textContaining('source_product_id'), findsNothing);
    expect(find.textContaining(checkoutTestPublication), findsNothing);

    await tester.tap(find.byKey(const ValueKey('checkout-confirm-quote')));
    await tester.pumpAndSettle();
    expect(find.text('Resumen confirmado por la tienda.'), findsWidgets);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final openPayment = find.byKey(const ValueKey('checkout-open-payment'));
    await tester.ensureVisible(openPayment);
    await tester.tap(openPayment);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('payment-method-payAtPickup')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('payment-confirm-order')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('checkout-order-receipt')),
      findsOneWidget,
    );
    expect(find.text(checkoutTestOrderCode), findsOneWidget);
    expect(
      find.byKey(const ValueKey('checkout-order-authoritative-total')),
      findsOneWidget,
    );
    expect(find.textContaining('Pagar al retirar'), findsOneWidget);
    expect(
      find.textContaining('Pendiente al momento de la entrega o retiro'),
      findsOneWidget,
    );
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('checkout-order-receipt')))
          .label,
      contains(checkoutTestOrderCode),
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('checkout-order-continue')))
          .height,
      greaterThanOrEqualTo(AppSizes.minimumTouchTarget),
    );
    expect(repository.createRequests, hasLength(1));
    expect(repository.confirmRequests, hasLength(1));
    expect(repository.orderRequests, hasLength(1));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics descrive progressione e target primario >= 48', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(buildApp(repository: FakeCheckoutRepository()));
      await tester.pumpAndSettle();

      final next = find.byKey(const ValueKey('checkout-next-mode'));
      expect(
        tester.getSize(next).height,
        greaterThanOrEqualTo(AppSizes.minimumTouchTarget),
      );
      final data = tester
          .getSemantics(find.byType(LinearProgressIndicator))
          .getSemanticsData();
      expect(data.label, contains('Paso 1 de 5'));
      expect(data.hasAction(SemanticsAction.tap), isFalse);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('320x568 dark e testo 200% non fanno overflow', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 568));
    await tester.pumpWidget(
      buildApp(
        repository: FakeCheckoutRepository(),
        themeMode: ThemeMode.dark,
        textScaler: const TextScaler.linear(2),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('checkout-next-mode')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'la fascia usa i due giorni del negozio anche con etichetta errata',
    (tester) async {
      final options = checkoutTestOptions(
        pickupSlot: CheckoutFulfillmentSlot(
          id: checkoutTestPickupSlot,
          mode: CheckoutFulfillmentMode.pickup,
          pickupPointId: checkoutTestPoint,
          deliveryZoneId: null,
          label: 'Hoy 16:00–18:00',
          startsAt: DateTime.utc(2026, 8, 4, 3),
          endsAt: DateTime.utc(2026, 8, 4, 5),
        ),
      );
      await tester.pumpWidget(
        buildApp(repository: FakeCheckoutRepository(options: options)),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String key) async {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      for (final key in [
        'checkout-mode-pickup',
        'checkout-next-mode',
        'checkout-next-destination',
      ]) {
        await tap(key);
      }
      final window = find.textContaining(
        RegExp(r'3 .*23:00.*4 .*01:00.*America/Santiago'),
      );
      expect(window, findsOneWidget);
      await tap('checkout-slot-$checkoutTestPickupSlot');
      await tap('checkout-next-slot');
      expect(window, findsOneWidget);
      expect(find.text('Hoy 16:00–18:00'), findsNothing);
    },
  );

  testWidgets(
    'golden checkout review 390x844 es-CL light',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(buildApp(repository: FakeCheckoutRepository()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-mode-pickup')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-next-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-next-destination')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('checkout-slot-$checkoutTestPickupSlot')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-next-slot')));
      await tester.pumpAndSettle();
      final paymentMethod = find.byKey(
        const ValueKey('checkout-payment-payAtPickup'),
      );
      await tester.ensureVisible(paymentMethod);
      await tester.tap(paymentMethod);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(CheckoutScreen),
        matchesGoldenFile(
          Platform.isLinux
              ? 'goldens/checkout_review_es_cl_linux.png'
              : Platform.operatingSystemVersion.startsWith('Version 27.')
              ? 'goldens/checkout_review_es_cl_macos27.png'
              : 'goldens/checkout_review_es_cl.png',
        ),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('es-CL, it, en e zh-Hans renderizzano senza fallback rotto', (
    tester,
  ) async {
    for (final locale in const [
      Locale('es', 'CL'),
      Locale('it'),
      Locale('en'),
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    ]) {
      await tester.pumpWidget(
        buildApp(repository: FakeCheckoutRepository(), locale: locale),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-mode-pickup')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-next-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-next-destination')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('checkout-slot-$checkoutTestPickupSlot')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-next-slot')));
      await tester.pumpAndSettle();

      final selector = find.byKey(const ValueKey('checkout-payment-selector'));
      final l10n = AppLocalizations.of(tester.element(selector));
      expect(selector, findsOneWidget);
      expect(find.text(l10n.checkoutPaymentTitle), findsOneWidget);
      expect(find.text(l10n.checkoutPaymentPayAtPickup), findsOneWidget);
      expect(
        find.byKey(const ValueKey('checkout-payment-online-disabled')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: locale.toLanguageTag());
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });
}

AppConfig _config() => AppConfig.fromValues(
  appEnvironment: 'staging',
  supabaseUrl: 'https://staging.example.invalid',
  supabasePublishableKey: 'sb_publishable_staging',
  authRedirectUri: AppConfig.allowedAuthRedirectUri,
  googleAuthEnabled: 'false',
  storefrontShopSlug: 'storefront-test',
);

AuthenticatedCustomer _identity() =>
    AuthenticatedCustomer.fromUntrustedIdentity(
      subjectId: checkoutTestOwner,
      email: 'customer@example.invalid',
      metadata: const {'name': 'Cliente Uno'},
    );
