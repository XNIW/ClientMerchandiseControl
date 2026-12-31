import 'dart:async';

import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_failure.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_models.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_failure.dart';
import 'package:client_merchandise_control/features/catalog/application/search_assist_controller.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_repository.dart';
import 'package:client_merchandise_control/features/customer_notifications/application/customer_notification_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_controller.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_models.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_repository.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_models.dart';
import 'package:client_merchandise_control/features/reservations/application/reservation_hold_providers.dart';
import 'package:client_merchandise_control/features/reviews/application/customer_review_providers.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/client_host_visual_fonts.dart';
import '../../support/commerce_surface_fixtures.dart';
import '../../support/customer_session_route_fixture.dart';
import '../../support/storefront_surface_fixtures.dart';
import '../cart/cart_mutation_fixture.dart';
import '../orders/customer_order_test_support.dart';
import '../reservations/reservation_hold_test_support.dart';
import 'checkout_test_support.dart';

enum _Scenario {
  conferma,
  carrelloOfflineDopoConferma,
  offlinePrimaInvio,
  rispostaPersa,
  verificaInPagamento,
  rigaOspiteRifiutata,
  preventivoScaduto,
  scadutoAlRecupero,
  recuperoSenzaContesto,
  erroreCarrello,
  cambioAccount,
}

void main() => registerPurchaseTests();

/// Le due invocazioni native condividono solo le preferenze isolate della prova.
/// La seconda confronta il journal con la richiesta osservata dalla prima.
abstract interface class PurchaseRestart {
  CheckoutDraftStore get store;
  Future<String?> previousRequest();
  Future<void> beforeReply(String request);
  Future<void> recordRequest(String request);
  Future<void> clear();
}

void registerPurchaseTests({PurchaseRestart? restart}) {
  if (TestWidgetsFlutterBinding.ensureInitialized()
      is AutomatedTestWidgetsFlutterBinding) {
    setUpAll(loadClientHostVisualFonts);
  }
  if (restart == null) {
    Future<({ProviderContainer container, RouteFixtureAuthRepository auth})>
    openHome(WidgetTester tester, Task054VisualFixtures fixture) {
      final transport = Task054StorefrontRpcFixture(
        Task054StorefrontState.empty,
      );
      return openCustomerSessionRoute(
        tester,
        location: AppRoutes.homeLocation,
        locale: const Locale('es', 'CL'),
        overrides: [
          backendReadinessRepositoryProvider.overrideWithValue(
            const Task054ReadyRepository(),
          ),
          storefrontRpcInvokerProvider.overrideWithValue(transport.call),
          customerNotificationRepositoryProvider.overrideWithValue(
            fixture.inbox,
          ),
          customerNotificationCacheProvider.overrideWithValue(
            fixture.notificationCache,
          ),
          customerCartRepositoryProvider.overrideWithValue(Remote([])),
          guestCartStoreProvider.overrideWithValue(Guest()),
          checkoutDraftStoreProvider.overrideWithValue(
            MemoryCheckoutDraftStore(),
          ),
          checkoutRepositoryProvider.overrideWithValue(fixture.checkout),
          deliveryContextRepositoryProvider.overrideWithValue(fixture.delivery),
          deliveryContextCacheProvider.overrideWithValue(fixture.deliveryCache),
        ],
      );
    }

    testWidgets(
      'Home espone il rifiuto della destinazione senza promettere consegna',
      (tester) async {
        final fixture = Task054VisualFixtures();
        final session = await openHome(tester, fixture);
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('home-store-context'));
        final l10n = AppLocalizations.of(tester.element(card));
        for (final entry in {
          DeliveryServiceabilityStatus.temporarilyUnavailable:
              l10n.deliveryContextTemporarilyUnavailable,
          DeliveryServiceabilityStatus.unsupported:
              l10n.deliveryContextUnsupported,
          DeliveryServiceabilityStatus.invalid: l10n.deliveryContextInvalid,
        }.entries) {
          final pickup =
              entry.key == DeliveryServiceabilityStatus.temporarilyUnavailable;
          fixture.delivery.selected = CustomerDeliveryContext(
            ownerUserId: routeFixtureOwnerA,
            shopSlug: 'storefront-test',
            mode: pickup
                ? CustomerDeliveryMode.pickup
                : CustomerDeliveryMode.delivery,
            addressId: pickup ? null : checkoutTestAddress,
            pickupPointId: pickup ? checkoutTestPoint : null,
            pickupPointName: null,
            serviceabilityStatus: entry.key,
            deliveryZoneId: null,
            deliveryZoneName: null,
            estimatedFeeClp: pickup ? 0 : null,
            earliestSlotStartsAt: null,
            earliestSlotEndsAt: null,
            version: entry.key.index + 1,
            selectedAt: checkoutTestNow,
            serverTime: checkoutTestNow,
          );
          await session.container
              .read(deliveryContextControllerProvider.notifier)
              .refresh();
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: card, matching: find.text(entry.value)),
            findsOneWidget,
          );
          final label = tester.getSemantics(card).label;
          expect(label, contains(entry.value));
          expect(label, isNot(contains(l10n.homeStoreContextFallback)));
        }
        // Una rilettura può aggiornare serverTime lasciando la vecchia fascia.
        fixture.delivery.selected = CustomerDeliveryContext(
          ownerUserId: routeFixtureOwnerA,
          shopSlug: 'storefront-test',
          mode: CustomerDeliveryMode.pickup,
          addressId: null,
          pickupPointId: checkoutTestPoint,
          pickupPointName: 'Tienda Centro',
          serviceabilityStatus: DeliveryServiceabilityStatus.serviceable,
          deliveryZoneId: null,
          deliveryZoneName: null,
          estimatedFeeClp: 0,
          earliestSlotStartsAt: checkoutTestNow.subtract(
            const Duration(hours: 1),
          ),
          earliestSlotEndsAt: checkoutTestNow,
          version: 5,
          selectedAt: checkoutTestNow.subtract(const Duration(days: 1)),
          serverTime: checkoutTestNow,
        );
        await session.container
            .read(deliveryContextControllerProvider.notifier)
            .refresh();
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(card).label,
          contains(l10n.checkoutSlotUnavailableError),
        );
      },
    );
    testWidgets('Home ricorda la fascia smentita al ritorno dal ritiro', (
      tester,
    ) async {
      final fixture = Task054VisualFixtures(state: Task054VisualState.loaded);
      final selected = checkoutTestPickupContext(owner: routeFixtureOwnerA);
      // La select restituisce la scelta, la read aggiunge anche il titolare.
      fixture.delivery.selected = checkoutTestPickupContext(owner: null);
      fixture.checkout.options = checkoutRescheduledPickupOptions();
      final session = await openHome(tester, fixture);
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('home-store-context'));
      final l10n = AppLocalizations.of(tester.element(card));
      final warning = l10n.checkoutSlotUnavailableError;
      expect(fixture.checkout.loadOptionsCalls, 0);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text(warning), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getSemantics(card).label, contains(warning));
      fixture.delivery.selected = selected;
      await session.container
          .read(deliveryContextControllerProvider.notifier)
          .refresh();
      await tester.pumpAndSettle();
      expect(tester.getSemantics(card).label, contains(warning));
      expect(fixture.checkout.loadOptionsCalls, 1);
      fixture.checkout.options = checkoutTestOptions();
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text(warning), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getSemantics(card).label, isNot(contains(warning)));
      expect(fixture.checkout.loadOptionsCalls, 2);
      expect(fixture.delivery.selected, same(selected));
    });

    testWidgets(
      'Home non ripropone ritiro o indirizzo predefinito dopo A-B-A',
      (tester) async {
        final fixture = Task054VisualFixtures(state: Task054VisualState.loaded);
        fixture.delivery.selected = checkoutTestPickupContext(
          owner: routeFixtureOwnerA,
        );
        final session = await openHome(tester, fixture);
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('home-store-context'));
        final l10n = AppLocalizations.of(tester.element(card));
        expect(find.text('Tienda Centro'), findsOneWidget);
        fixture.delivery.state = Task054VisualState.loading;
        session.auth.signIn(routeFixtureOwnerA);
        await tester.pumpAndSettle();
        expect(find.text('Tienda Centro'), findsOneWidget);
        session.auth.signIn(routeFixtureOwnerB);
        session.auth.signIn(routeFixtureOwnerA);
        await tester.pumpAndSettle();
        expect(find.text('Tienda Centro'), findsNothing);
        expect(find.text('Casa · Santiago'), findsNothing);
        expect(find.text(l10n.deliveryContextTitle), findsOneWidget);
        fixture.delivery.pending.completeError(
          const DeliveryContextRepositoryException(
            DeliveryContextFailureKind.offline,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Casa · Santiago'), findsNothing);
        expect(find.text(l10n.deliveryContextTitle), findsOneWidget);
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.text(l10n.deliveryContextSelectionFailed), findsOneWidget);
        fixture.delivery.state = Task054VisualState.loaded;
        await tester.tap(find.text(l10n.deliveryContextRetry));
        await tester.pumpAndSettle();
        expect(find.text(l10n.deliveryContextCurrent), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final scenario in _Scenario.values) {
    if (restart != null && scenario != _Scenario.rispostaPersa) continue;
    testWidgets(
      'Home → ricerca → acquisto → cronologia e dettaglio • ${scenario.name}',
      (tester) async {
        if (tester.binding is AutomatedTestWidgetsFlutterBinding) {
          await tester.binding.setSurfaceSize(const Size(390, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
        }
        final transport = Task054StorefrontRpcFixture(
          Task054StorefrontState.loaded,
        );
        final assist = Task054SearchFixture(Task054StorefrontState.loaded);
        final cart = Remote([
          for (var qty = 1; qty <= 2; qty++)
            CartRemoteResponse(
              status: CartRemoteStatus.ok,
              snapshot: snapshot(quantity: qty, version: 5 + qty),
            ),
        ]);
        final slot = checkoutTestOptions().slot(checkoutTestPickupSlot)!;
        final fulfillment = CheckoutOrderFulfillment(
          destinationTitle: 'Tienda Centro',
          addressLine1: 'Avenida Uno 123',
          commune: 'Santiago',
          recipientName: null,
          recipientPhoneMasked: null,
          deliveryInstructions: null,
          slotLabel: slot.label,
          slotStartsAt: slot.startsAt,
          slotEndsAt: slot.endsAt,
        );
        final placedAt = checkoutTestNow.add(const Duration(seconds: 30));
        final orders = FakeCustomerOrderRepository()
          ..detailOutcomes.add(
            orderTestDetail(
              id: checkoutTestOrder,
              publicationId: publication,
              placedAt: placedAt,
              serverTime: placedAt,
              fulfillment: CustomerOrderFulfillment(
                mode: CustomerOrderFulfillmentMode.pickup,
                destinationTitle: fulfillment.destinationTitle,
                destinationLines: [
                  fulfillment.addressLine1,
                  fulfillment.commune,
                ],
                slotLabel: slot.label,
                slotStartsAt: slot.startsAt,
                slotEndsAt: slot.endsAt,
              ),
            ),
          );
        final draftStore = restart?.store ?? MemoryCheckoutDraftStore();
        Future<CheckoutLocalDraft?> readDraft() => draftStore.read(
          ownerSubjectId: routeFixtureOwnerA,
          shopSlug: orderTestShop,
        );
        final previousRequest = await restart?.previousRequest();
        if (restart != null && previousRequest == null) {
          expect(await readDraft(), isNull);
        }
        if (previousRequest != null) {
          expect(
            (await readDraft())?.pendingOperation?.kind,
            CheckoutPendingOperationKind.order,
          );
          cart.current = snapshot(version: 8);
        }
        final committed = <String>{};
        final inPayment = scenario == _Scenario.verificaInPagamento;
        final lost = scenario == _Scenario.rispostaPersa || inPayment;
        final expiredOnReplay = scenario == _Scenario.scadutoAlRecupero;
        final noContext = scenario == _Scenario.recuperoSenzaContesto;
        final offline =
            scenario == _Scenario.offlinePrimaInvio ||
            expiredOnReplay ||
            noContext;
        final expired = scenario == _Scenario.preventivoScaduto;
        if (scenario == _Scenario.erroreCarrello) {
          cart.readFailure = CartFailureKind.offline;
        }
        if (scenario == _Scenario.cambioAccount) {
          cart.current = snapshot(quantity: 1);
        }
        if (scenario == _Scenario.rigaOspiteRifiutata) {
          cart.current = snapshot().withGuestRetained([
            snapshot(quantity: 99).items.single.copyWith(isGuest: true),
          ]);
        }
        final checkout = FakeCheckoutRepository()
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
          ..orderOutcomes.addAll([
            if (lost && previousRequest == null)
              const CheckoutRepositoryException(CheckoutFailureKind.unexpected),
            if (offline)
              const CheckoutRepositoryException(CheckoutFailureKind.offline),
            if (expired || expiredOnReplay)
              checkoutTestOrderResponse(
                status: CheckoutOrderRemoteStatus.expired,
              )
            else
              checkoutTestOrderResponse(
                order: checkoutTestOrderSnapshot(
                  idempotent: lost,
                  fulfillment: fulfillment,
                ),
                idempotent: lost,
              ),
          ]);
        String requestSignature() {
          final request = checkout.orderRequests.single;
          return [
            request.key,
            request.quoteId,
            request.version,
            request.paymentMethod.name,
            checkout.orderCartVersions.single,
          ].join('|');
        }

        checkout.beforeOrderResponse = () async {
          if (expired ||
              expiredOnReplay ||
              (offline && checkout.orderRequests.length == 1)) {
            return;
          }
          committed.add(checkout.orderRequests.last.key);
          if (restart != null && previousRequest == null) {
            expect(
              (await readDraft())?.pendingOperation?.idempotencyKey,
              checkout.orderRequests.single.key,
            );
            await restart.beforeReply(requestSignature());
          }
          cart.current = snapshot(version: 8);
          if (scenario == _Scenario.carrelloOfflineDopoConferma) {
            cart.readFailure = CartFailureKind.offline;
          }
          orders.listOutcomes.add(
            orderTestPage(
              orders: [
                orderTestCard(id: checkoutTestOrder, placedAt: placedAt),
              ],
            ),
          );
        };
        var key = 0;
        Future<({ProviderContainer container, RouteFixtureAuthRepository auth})>
        open() {
          orders.listOutcomes.add(
            orderTestPage(
              orders: committed.isEmpty
                  ? []
                  : [orderTestCard(id: checkoutTestOrder, placedAt: placedAt)],
            ),
          );
          return openCustomerSessionRoute(
            tester,
            location: AppRoutes.homeLocation,
            locale: const Locale('es', 'CL'),
            orderRepository: orders,
            overrides: [
              backendReadinessRepositoryProvider.overrideWithValue(
                const Task054ReadyRepository(),
              ),
              storefrontRpcInvokerProvider.overrideWithValue((
                name,
                parameters,
              ) async {
                final data = await transport.call(name, parameters);
                void adjust(Object? product) {
                  if (product is Map && product['id'] == publication) {
                    product['priceClp'] = 1200;
                    product['name'] = 'Café público';
                  }
                }

                if (data is Map) {
                  for (final item
                      in (data['items'] ?? data['featured'] ?? []) as List) {
                    adjust(item);
                  }
                  adjust(data['item']);
                }
                return data;
              }),
              searchAssistRepositoryProvider.overrideWithValue(assist),
              searchHistoryStoreProvider.overrideWithValue(assist),
              customerNotificationRepositoryProvider.overrideWithValue(
                Task054InboxRepository(Task054VisualState.empty),
              ),
              customerNotificationCacheProvider.overrideWithValue(
                Task054NotificationCache(),
              ),
              customerReviewRepositoryProvider.overrideWithValue(
                Task054ReviewRepository(Task054VisualState.empty),
              ),
              customerCartRepositoryProvider.overrideWithValue(cart),
              guestCartStoreProvider.overrideWithValue(Guest()),
              reservationHoldLocalStoreProvider.overrideWithValue(
                MemoryReservationHoldStore(),
              ),
              reservationHoldRepositoryProvider.overrideWithValue(
                FakeReservationHoldRepository(),
              ),
              deliveryContextControllerProvider.overrideWith(
                () => TestDeliveryContextController(
                  owner: routeFixtureOwnerA,
                  withoutContext:
                      noContext && checkout.orderRequests.isNotEmpty,
                ),
              ),
              checkoutRepositoryProvider.overrideWithValue(checkout),
              checkoutDraftStoreProvider.overrideWithValue(draftStore),
              checkoutClockProvider.overrideWithValue(() => checkoutTestNow),
              customerIdempotencyKeyFactoryProvider.overrideWithValue(
                () =>
                    '60000000-0000-4000-8000-${(++key).toString().padLeft(12, '0')}',
              ),
            ],
          );
        }

        final session = await open();
        Finder byKey(String value) => find.byKey(ValueKey(value));
        Future<void> tap(String value) async {
          expect(byKey(value), findsWidgets, reason: value);
          final target = byKey(value).first;

          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget, reason: value);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> verifyReceipt() async {
          expect(committed, hasLength(1));
          expect(
            find.descendant(
              of: byKey('checkout-order-authoritative-total'),
              matching: find.text(r'$2.400'),
            ),
            findsOneWidget,
          );
          expect(find.text(checkoutTestOrderCode), findsWidgets);
          expect(find.textContaining('Tienda Centro'), findsWidgets);
          expect((await readDraft())?.orderId, checkoutTestOrder);
          await tap('checkout-order-continue');
          expect(byKey('catalog-search'), findsOneWidget);
          if (scenario == _Scenario.carrelloOfflineDopoConferma) {
            expect((await readDraft())?.orderId, checkoutTestOrder);
          }
          await tap('nav-orders');
          await tap('order-card-$checkoutTestOrder');
          expect(orders.detailRequests.single.orderId, checkoutTestOrder);
          expect(byKey('order-detail-header'), findsOneWidget);
          expect(find.text(checkoutTestOrderCode), findsWidgets);
          expect(find.textContaining('Tienda Centro'), findsWidgets);
          expect(find.text(r'$2.400'), findsWidgets);
        }

        await tester.pumpAndSettle();
        expect(transport.calls, contains('storefront_home_v1'));
        if (previousRequest != null) {
          session.auth.signIn(routeFixtureOwnerB);
          await tester.pumpAndSettle();
          await tap('nav-cart');
          expect(byKey('cart-recover-order'), findsNothing);
          expect(checkout.orderRequests, isEmpty);
          session.auth.signIn(routeFixtureOwnerA);
          await tester.pumpAndSettle();
          expect(checkout.orderRequests, isEmpty);
          await tap('cart-recover-order');
          expect(requestSignature(), previousRequest);
          expect(checkout.createRequests, isEmpty);
          expect(checkout.confirmRequests, isEmpty);
          await verifyReceipt();
          expect(await readDraft(), isNull);
          await restart!.clear();
          return;
        }
        if (scenario == _Scenario.erroreCarrello) {
          await tap('nav-cart');
          expect(find.text('Tu carrito está vacío'), findsNothing);
          cart.readFailure = null;
          await tap('cart-retry');
          expect(find.text('Tu carrito está vacío'), findsOneWidget);
          return;
        }
        if (scenario == _Scenario.cambioAccount) {
          await tap('nav-cart');
          await tap('cart-clear');
          session.auth.signIn(routeFixtureOwnerB);
          await tester.pumpAndSettle();
          await tap('cart-clear-confirm');
          expect(cart.requests, isEmpty);
          expect(byKey('cart-line-$publication'), findsOneWidget);
          return;
        }
        if (scenario == _Scenario.rigaOspiteRifiutata) {
          await tap('nav-cart');
          final card = byKey('cart-line-$publication');
          expect(
            find.descendant(
              of: card,
              matching: find.textContaining('No se agregó a tu cuenta'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(of: card, matching: find.text('Disponible')),
            findsNothing,
          );
          for (final button in ['decrease', 'increase']) {
            final action = byKey('cart-$button-$publication');
            expect(
              tester
                  .widget<IconButton>(
                    find.descendant(
                      of: action,
                      matching: find.byType(IconButton),
                    ),
                  )
                  .onPressed,
              isNull,
            );
          }
          expect(
            tester
                .widget<TextButton>(byKey('cart-remove-$publication'))
                .onPressed,
            isNotNull,
          );
          expect(cart.requests, isEmpty);
          return;
        }
        await tap('nav-catalog');
        await tester.enterText(byKey('catalog-search'), 'Café');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(transport.calls, contains('storefront_search_v1'));
        await tap('open-product-$publication');
        expect(byKey('product-detail-content'), findsOneWidget);
        await tap('add-to-cart-$publication');
        await tester.tap(
          find.byTooltip(
            MaterialLocalizations.of(
              tester.element(byKey('product-detail-content')),
            ).backButtonTooltip,
          ),
        );
        await tester.pumpAndSettle();
        await tap('nav-cart');
        await tap('cart-increase-$publication');
        expect(cart.requests.map((request) => request.quantity), [1, 2]);
        expect(find.text(r'$2.400'), findsWidgets);
        await tap('cart-checkout');
        await tap('checkout-mode-pickup');
        await tap('checkout-next-mode');
        await tap('checkout-next-destination');
        await tap('checkout-slot-$checkoutTestPickupSlot');
        await tap('checkout-next-slot');
        await tap('checkout-payment-payAtPickup');
        await tap('checkout-create-quote');
        expect(
          find.descendant(
            of: byKey('checkout-authoritative-total'),
            matching: find.text(r'$2.400'),
          ),
          findsOneWidget,
        );
        await tap('checkout-confirm-quote');
        await tap('checkout-open-payment');
        expect(
          tester.widget<Text>(byKey('payment-authoritative-total')).data,
          r'$2.400',
        );
        final pay = byKey('payment-confirm-order');
        expect(pay.hitTestable(), findsOneWidget);
        await tester.tap(pay);
        if (offline || lost) await tester.tap(pay);
        await tester.pumpAndSettle();
        expect(checkout.orderRequests, hasLength(1));
        if (expired) {
          expect(pay, findsNothing);
          expect(
            find.text('El resumen venció y debe validarse nuevamente.'),
            findsOneWidget,
          );
          expect((await readDraft())!.quoteId, isNull);
          return;
        }
        if (offline || lost) {
          expect(committed, hasLength(lost ? 1 : 0));
          expect(tester.widget<FilledButton>(pay).onPressed, isNull);
          expect(
            (await readDraft())!.pendingOperation!.idempotencyKey,
            checkout.orderRequests.single.key,
          );
          expect(
            find.textContaining('No sabemos si la tienda recibió tu pedido'),
            findsOneWidget,
          );
          if (restart != null) {
            await restart.recordRequest(requestSignature());
            return;
          }
          if (inPayment) {
            final reading = Completer<CheckoutOrderRemoteResponse>();
            checkout.readOrderOutcome = reading.future;
            await tester.tap(byKey('storefront-status-action'));
            final deadline = tester.binding.clock.fromNowBy(
              const Duration(seconds: 5),
            );
            while (checkout.readOrderCalls == 0 &&
                tester.binding.clock.now().isBefore(deadline)) {
              await tester.pump(const Duration(milliseconds: 16));
            }
            await tester.pump();
            expect(checkout.readOrderIds, [checkoutTestOrder]);
            expect((await readDraft())!.orderId, checkoutTestOrder);
            expect(checkout.orderRequests, hasLength(2));
            expect(find.text('Checkout no disponible'), findsNothing);
            expect(find.text('Cargando tus pedidos…'), findsOneWidget);
            expect(pay, findsNothing);
            reading.complete(
              checkoutTestOrderResponse(
                order: checkoutTestOrderSnapshot(fulfillment: fulfillment),
              ),
            );
            await tester.pumpAndSettle();
          } else if (lost || expiredOnReplay || noContext) {
            if (expiredOnReplay) cart.current = snapshot(version: 8);
            // Ricostruzione dell'app e dei provider. Il processo rimane lo stesso.
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
            session.container.dispose();
            await open();
            await tester.pumpAndSettle();
            await tap('nav-cart');
            expect(checkout.orderRequests, hasLength(1));
            await tap('cart-recover-order');
          } else {
            await tap('storefront-status-action');
          }
          expect(checkout.orderRequests, hasLength(2));
          expect(checkout.orderRequests.first, checkout.orderRequests.last);
          if (expiredOnReplay) {
            expect(committed, isEmpty);
            expect((await readDraft())!.pendingOperation, isNull);
            expect(
              find.text('El resumen venció y debe validarse nuevamente.'),
              findsOneWidget,
            );
            await tap('checkout-failure-action');
            expect(byKey('catalog-search'), findsOneWidget);
            return;
          }
        }
        await verifyReceipt();
      },
    );
  }
}
