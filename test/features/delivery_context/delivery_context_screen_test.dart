import 'dart:async';

import 'package:client_merchandise_control/app/theme/app_theme.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/account/domain/customer_account_failure.dart';
import 'package:client_merchandise_control/features/account/domain/customer_account_models.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/cart/application/cart_state.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_controller.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_failure.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_controller.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_address_ports.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_models.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_repository.dart';
import 'package:client_merchandise_control/features/delivery_context/presentation/delivery_context_screen.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:client_merchandise_control/features/delivery_context/data/photon_address_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../checkout/checkout_test_support.dart';
import '../account/customer_account_test_support.dart';
import '../../support/commerce_surface_fixtures.dart';

void registerDeliveryChoiceTests() {
  testWidgets(
    'un errore di lettura non equivale a zero indirizzi e si può riprovare',
    (tester) async {
      final fixture = Task054VisualFixtures();
      fixture.account.addresses = [testCustomerAddress()];
      fixture.account.loadError = const CustomerAccountRepositoryException(
        CustomerAccountFailureKind.unavailable,
      );
      await _pumpAddressApp(tester, fixture);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DeliveryContextScreen)),
      );
      expect(find.text(l10n.customerAddressesEmptyMessage), findsNothing);
      final retry = find.descendant(
        of: find.byKey(const ValueKey('delivery-account-failure')),
        matching: find.text(l10n.deliveryContextRetry),
      );
      final reads = fixture.account.loadCalls;
      fixture.account.loadError = null;
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(fixture.account.loadCalls, reads + 1);
      expect(
        find.byKey(const ValueKey('delivery-account-failure')),
        findsNothing,
      );
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(fixture.account.addressCreates, isEmpty);
      expect(fixture.account.addressUpdates, isEmpty);
    },
  );

  for (final scenario in ['normale', 'lettura fallita', 'risposta persa']) {
    testWidgets(
      'dopo la scelta modifica con la versione aggiornata, $scenario',
      (tester) async {
        final fixture = Task054VisualFixtures();
        fixture.account.addresses = [testCustomerAddress(version: 7)];
        final delivery = _RecordedDelivery(fixture.delivery)
          ..loseResponse = scenario == 'risposta persa'
          ..onAddressSelected = () {
            if (scenario == 'lettura fallita') {
              fixture.account.loadError =
                  const CustomerAccountRepositoryException(
                    CustomerAccountFailureKind.unavailable,
                  );
            }
            // Il trigger di last_selected_at modifica anche la versione.
            fixture.account.addresses = [testCustomerAddress(version: 8)];
          };
        await _pumpAddressApp(
          tester,
          fixture,
          overrides: [
            deliveryContextRepositoryProvider.overrideWithValue(delivery),
          ],
        );
        final card = find.ancestor(
          of: find.byIcon(Icons.edit_outlined),
          matching: find.byType(Card),
        );
        final choose = find.descendant(
          of: card,
          matching: find.byType(FilledButton),
        );
        await Scrollable.ensureVisible(tester.element(choose), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(choose);
        await tester.pumpAndSettle();
        expect(delivery.selectCalls, 1);
        if (scenario != 'normale') {
          final l10n = AppLocalizations.of(
            tester.element(find.byType(DeliveryContextScreen)),
          );
          if (scenario == 'lettura fallita') {
            expect(find.byIcon(Icons.edit_outlined), findsNothing);
            expect(find.text(l10n.customerAddressesEmptyMessage), findsNothing);
            fixture.account.loadError = null;
          }
          final retry = find.text(l10n.deliveryContextRetry);
          await Scrollable.ensureVisible(tester.element(retry), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(fixture.account.addressUpdates, isEmpty);
        }
        await _openDeliveryAddress(tester, 'edit');
        await _fillDeliveryDraft(tester, 'edit');
        await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
        await tester.pumpAndSettle();
        expect(fixture.account.addressUpdates.single.expectedVersion, 8);
        expect(fixture.account.addresses.single.version, 9);
        expect(delivery.selectCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'alla riapertura una destinazione in cache richiede conferma del servizio',
    (tester) async {
      final fixture = Task054VisualFixtures();
      fixture.deliveryCache.value = checkoutTestPickupContext(
        owner: testCustomerSubject,
      );
      final decision = Completer<DeliveryContextFailureKind>();
      final delivery = _RecordedDelivery(fixture.delivery)
        ..firstReadFailure = decision.future;
      await _pumpAddressApp(
        tester,
        fixture,
        overrides: [
          deliveryContextRepositoryProvider.overrideWithValue(delivery),
        ],
      );
      final context = tester.element(find.byType(DeliveryContextScreen));
      final l10n = AppLocalizations.of(context);
      final container = ProviderScope.containerOf(context);
      void expectUnconfirmed() {
        expect(find.text(l10n.deliveryContextCurrent), findsNothing);
        expect(
          container.read(cartDeliveryContextStateProvider).context,
          isNull,
        );
        expect(
          container.read(checkoutDeliveryContextStateProvider).context,
          isNull,
        );
      }

      expectUnconfirmed();
      expect(delivery.readCalls, 1);
      decision.complete(DeliveryContextFailureKind.offline);
      await tester.pumpAndSettle();
      expectUnconfirmed();
      expect(find.text(l10n.deliveryContextSelectionFailed), findsOneWidget);
      expect(
        container.read(deliveryContextControllerProvider).failure,
        DeliveryContextFailureKind.offline,
      );
      fixture.delivery.selected = await fixture.delivery.preview(
        shopSlug: 'storefront-test',
        mode: CustomerDeliveryMode.delivery,
        addressId: testAddressId,
      );
      await tester.tap(find.text(l10n.deliveryContextRetry));
      await tester.pumpAndSettle();
      expect(delivery.readCalls, 2);
      expect(find.text(l10n.deliveryContextCurrent), findsOneWidget);
      expect(
        container.read(cartDeliveryContextStateProvider).context?.addressId,
        testAddressId,
      );
      expect(
        container.read(checkoutDeliveryContextStateProvider).context?.addressId,
        testAddressId,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'timeout selezione B dopo salvataggio non lascia ordinare con A',
    (tester) async {
      final fixture = Task054VisualFixtures();
      final delivery = _RecordedDelivery(fixture.delivery);
      await _pumpAddressApp(
        tester,
        fixture,
        overrides: [
          deliveryContextRepositoryProvider.overrideWithValue(delivery),
          checkoutCartStateProvider.overrideWithValue(
            CartState(
              status: CartViewStatus.ready,
              isAuthenticated: true,
              snapshot: checkoutTestCart(),
            ),
          ),
          checkoutDraftStoreProvider.overrideWithValue(
            MemoryCheckoutDraftStore(),
          ),
          checkoutClockProvider.overrideWithValue(() => checkoutTestNow),
        ],
      );
      final context = tester.element(find.byType(DeliveryContextScreen));
      final l10n = AppLocalizations.of(context);
      final container = ProviderScope.containerOf(context);
      Future<void> tap(Finder finder) async {
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text(l10n.deliveryContextSelect));
      expect(
        container.read(cartDeliveryContextStateProvider).context?.addressId,
        testAddressId,
      );
      final checkout = container.listen(
        checkoutControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(checkout.close);
      await tester.pumpAndSettle();
      expect(
        container.read(checkoutControllerProvider).hasValidDeliveryContext,
        isTrue,
      );
      final controller = container.read(checkoutControllerProvider.notifier);
      await controller.selectSlot(checkoutTestDeliverySlot);
      expect(checkout.read().selectedSlot?.id, checkoutTestDeliverySlot);
      delivery.selectFailure = DeliveryContextFailureKind.timeout;
      await _openDeliveryAddress(tester, 'create');
      await _fillDeliveryDraft(tester, 'create');
      await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
      await tester.pumpAndSettle();
      expect(fixture.account.addressCreates, hasLength(1));
      expect(fixture.delivery.selected?.addressId, testAddressId);
      expect(container.read(cartDeliveryContextStateProvider).context, isNull);
      expect(
        container.read(checkoutControllerProvider).hasValidDeliveryContext,
        isFalse,
      );
      expect(find.text(l10n.deliveryContextSelectionFailed), findsOneWidget);
      expect(find.text(l10n.deliveryContextSelected), findsNothing);
      final reads = delivery.readCalls;
      await tap(find.text(l10n.deliveryContextRetry));
      expect(delivery.readCalls, reads + 1);
      expect(delivery.selectCalls, 2);
      expect(container.read(cartDeliveryContextStateProvider).context, isNull);
      expect(
        container.read(checkoutControllerProvider).selectedAddress,
        isNull,
      );
      expect(find.text(l10n.deliveryContextSelectionFailed), findsOneWidget);
      expect(checkout.read().selectedSlot, isNull);
      await controller.createQuote();
      await controller.confirmQuote();
      await controller.createOrder();
      expect(fixture.checkout.createRequests, isEmpty);
      expect(fixture.checkout.confirmRequests, isEmpty);
      expect(fixture.checkout.orderRequests, isEmpty);
      delivery.selectFailure = null;
      await tap(find.text(l10n.deliveryContextSelect).last);
      final created = fixture.account.addresses.last;
      expect(created.id, isNot(testAddressId));
      expect(
        container.read(cartDeliveryContextStateProvider).context?.addressId,
        created.id,
      );
      expect(
        container.read(checkoutControllerProvider).selectedAddress?.id,
        created.id,
      );
      expect(find.text(l10n.deliveryContextSelectionFailed), findsNothing);
      expect(fixture.account.addressCreates, hasLength(1));
      expect(delivery.versions, [0, 1, 1]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ritiro senza punti si aggiorna senza lasciare la schermata', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures(authenticated: false);
    final regular = fixture.checkout.options;
    fixture.checkout.options = StorefrontFulfillmentOptions(
      status: regular.status,
      shopSlug: regular.shopSlug,
      currencyCode: regular.currencyCode,
      timeZone: regular.timeZone,
      modes: [
        for (final option in regular.modes)
          CheckoutModeOption(mode: option.mode, enabled: false),
      ],
      pickupPoints: const [],
      deliveryZones: const [],
      slots: const [],
      serverTime: regular.serverTime,
    );
    await _pumpAddressApp(tester, fixture);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeliveryContextScreen)),
    );
    await tester.tap(find.text(l10n.deliveryContextPickup));
    await tester.pumpAndSettle();
    expect(
      find.text(l10n.deliveryContextTemporarilyUnavailable),
      findsOneWidget,
    );
    expect(find.text(l10n.deliveryContextPickupLoadFailed), findsNothing);
    expect(find.text(l10n.deliveryContextSelect), findsNothing);
    fixture.checkout.options = regular;
    await tester.tap(find.text(l10n.checkoutRefreshSlots));
    await tester.pumpAndSettle();
    expect(find.text(l10n.deliveryContextSelect), findsOneWidget);
    expect(fixture.checkout.loadOptionsCalls, 2);
    expect(fixture.delivery.selected, isNull);
  });

  testWidgets('ritiro verifica le fasce arrivate prima del contesto', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures();
    fixture.delivery.state = Task054VisualState.loading;
    fixture.checkout.options = checkoutRescheduledPickupOptions();
    await _pumpAddressApp(tester, fixture);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeliveryContextScreen)),
    );
    await tester.tap(find.text(l10n.deliveryContextPickup));
    await tester.pumpAndSettle();
    expect(fixture.checkout.loadOptionsCalls, 1);
    expect(find.text(l10n.deliveryContextSelect), findsOneWidget);
    fixture.delivery.pending.complete(
      checkoutTestPickupContext(owner: testCustomerSubject),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.checkoutSlotUnavailableError), findsOneWidget);
    expect(find.text(l10n.deliveryContextSelected), findsNothing);
    expect(fixture.checkout.loadOptionsCalls, 1);
  });

  testWidgets('ritiro salvato non promette una fascia sostituita', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures();
    final selected = checkoutTestPickupContext(owner: testCustomerSubject);
    fixture.delivery.selected = selected;
    fixture.checkout.options = checkoutRescheduledPickupOptions();
    await _pumpAddressApp(tester, fixture);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeliveryContextScreen)),
    );
    expect(find.text(l10n.checkoutSlotUnavailableError), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    expect(find.text(l10n.deliveryContextSelected), findsNothing);
    expect(find.text(l10n.deliveryContextSelect), findsOneWidget);
    fixture.checkout.optionsError = const CheckoutRepositoryException(
      CheckoutFailureKind.offline,
    );
    final refresh = find.text(l10n.checkoutRefreshSlots);
    await tester.ensureVisible(refresh);
    await tester.pumpAndSettle();
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(find.text(l10n.deliveryContextPickupLoadFailed), findsOneWidget);
    expect(find.text(l10n.checkoutSlotUnavailableError), findsOneWidget);
    expect(fixture.delivery.selected, same(selected));
  });

  testWidgets('ritiro da riconfermare quando ritorna disponibile', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures();
    fixture.delivery.selected = CustomerDeliveryContext(
      ownerUserId: testCustomerSubject,
      shopSlug: 'storefront-test',
      mode: CustomerDeliveryMode.pickup,
      addressId: null,
      pickupPointId: checkoutTestPoint,
      pickupPointName: 'Tienda Centro',
      serviceabilityStatus: DeliveryServiceabilityStatus.temporarilyUnavailable,
      deliveryZoneId: null,
      deliveryZoneName: null,
      estimatedFeeClp: 0,
      earliestSlotStartsAt: null,
      earliestSlotEndsAt: null,
      version: 3,
      selectedAt: checkoutTestNow,
      serverTime: checkoutTestNow,
    );
    await _pumpAddressApp(tester, fixture);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeliveryContextScreen)),
    );
    expect(find.text(l10n.deliveryContextSelect), findsOneWidget);
    expect(find.text(l10n.deliveryContextSelected), findsNothing);
  });

  testWidgets('ritiro conserva il punto valido finché torna capienza', (
    tester,
  ) async {
    const other = CheckoutPickupPoint(
      id: '51000000-0000-4000-8000-000000000002',
      name: 'Tienda Norte',
      addressLine1: 'Avenida Dos 12',
      addressLine2: null,
      commune: 'Santiago',
      region: 'Metropolitana',
      instructions: null,
    );
    final fixture = Task054VisualFixtures();
    final regular = checkoutTestOptions(withReservationSlot: true);
    // Centro ha soltanto una prenotazione. Norte ha un ritiro già in corso.
    fixture.checkout.options = StorefrontFulfillmentOptions(
      status: regular.status,
      shopSlug: regular.shopSlug,
      currencyCode: regular.currencyCode,
      timeZone: regular.timeZone,
      modes: regular.modes,
      pickupPoints: [...regular.pickupPoints, other],
      deliveryZones: regular.deliveryZones,
      serverTime: regular.serverTime,
      slots: [
        ...regular.slots.where(
          (slot) => slot.mode != CheckoutFulfillmentMode.pickup,
        ),
        CheckoutFulfillmentSlot(
          id: checkoutTestPickupSlot,
          mode: CheckoutFulfillmentMode.pickup,
          pickupPointId: other.id,
          deliveryZoneId: null,
          label: 'Norte',
          startsAt: checkoutTestNow.subtract(const Duration(minutes: 10)),
          endsAt: checkoutTestNow.add(const Duration(hours: 1)),
        ),
      ],
    );
    await _pumpAddressApp(tester, fixture);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DeliveryContextScreen)),
    );
    await tester.tap(find.text(l10n.deliveryContextPickup));
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Finder inCard(String name, String label) => find.descendant(
      of: find.ancestor(of: find.text(name), matching: find.byType(Card)),
      matching: find.text(label),
    );
    await tap(inCard(other.name, l10n.deliveryContextSelect));
    final selected = fixture.delivery.selected;
    expect(selected?.pickupPointId, other.id);
    expect(inCard('Tienda Centro', l10n.deliveryContextSelect), findsNothing);
    expect(
      inCard('Tienda Centro', l10n.deliveryContextTemporarilyUnavailable),
      findsOneWidget,
    );
    fixture.checkout.options = StorefrontFulfillmentOptions(
      status: regular.status,
      shopSlug: regular.shopSlug,
      currencyCode: regular.currencyCode,
      timeZone: regular.timeZone,
      modes: regular.modes,
      pickupPoints: [...regular.pickupPoints, other],
      deliveryZones: regular.deliveryZones,
      serverTime: task054VisualNow.add(const Duration(seconds: 1)),
      slots: [
        CheckoutFulfillmentSlot(
          id: checkoutTestPickupSlot,
          mode: CheckoutFulfillmentMode.pickup,
          pickupPointId: checkoutTestPoint,
          deliveryZoneId: null,
          label: 'Centro',
          startsAt: task054VisualNow.add(const Duration(hours: 1)),
          endsAt: task054VisualNow.add(const Duration(hours: 2)),
        ),
      ],
    );
    await tap(find.text(l10n.checkoutRefreshSlots));
    expect(find.text(l10n.checkoutSlotUnavailableError), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    expect(
      inCard(other.name, l10n.deliveryContextTemporarilyUnavailable),
      findsOneWidget,
    );
    expect(fixture.checkout.loadOptionsCalls, 2);
    expect(fixture.delivery.selected, same(selected));
    await tap(inCard('Tienda Centro', l10n.deliveryContextSelect));
    expect(fixture.delivery.selected?.pickupPointId, checkoutTestPoint);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'punti ritiro offline sono riprovabili e non bloccano la consegna',
    (tester) async {
      final fixture = Task054VisualFixtures();
      fixture.checkout.optionsError = const CheckoutRepositoryException(
        CheckoutFailureKind.offline,
      );
      await _pumpAddressApp(tester, fixture);
      final context = tester.element(find.byType(DeliveryContextScreen));
      final l10n = AppLocalizations.of(context);
      expect(fixture.checkout.loadOptionsCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(l10n.deliveryContextPickup));
      await tester.pumpAndSettle();
      expect(fixture.checkout.loadOptionsCalls, 1);
      expect(find.text(l10n.deliveryContextPickupLoadFailed), findsOneWidget);
      expect(
        find.text(l10n.deliveryContextTemporarilyUnavailable),
        findsNothing,
      );
      fixture.checkout.optionsError = null;
      await tester.tap(find.text(l10n.deliveryContextRetry));
      await tester.pumpAndSettle();
      expect(fixture.checkout.loadOptionsCalls, 2);
      expect(find.text(l10n.deliveryContextPickupLoadFailed), findsNothing);
      expect(find.text('Tienda Centro'), findsOneWidget);
      await tester.tap(find.text(l10n.deliveryContextSelect));
      await tester.pumpAndSettle();
      expect(fixture.delivery.selected?.pickupPointId, checkoutTestPoint);
      expect(fixture.checkout.loadOptionsCalls, 2);
      expect(tester.takeException(), isNull);
    },
  );
}

void main() {
  registerDeliveryChoiceTests();

  for (final entrypoint in ['create', 'edit', 'resolved']) {
    testWidgets(
      'delivery $entrypoint conserva bozza dopo errore e salva prima di chiudere',
      (tester) async {
        final fixture = Task054VisualFixtures();
        await _pumpAddressApp(tester, fixture);
        await _openDeliveryAddress(tester, entrypoint);
        await _fillDeliveryDraft(tester, entrypoint);
        fixture.account.mutationError =
            const CustomerAccountRepositoryException(
              CustomerAccountFailureKind.unavailable,
            );
        await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('customer-address-dialog')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(const ValueKey('customer-address-field-label')),
              )
              .controller!
              .text,
          'Bozza sintetica conservata',
        );
        expect(
          find.byKey(const ValueKey('customer-address-save-failure')),
          findsOneWidget,
        );
        expect(fixture.delivery.selected, isNull);
        fixture.account.mutationError = null;
        await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('customer-address-dialog')),
          findsNothing,
        );
        if (entrypoint == 'edit') {
          expect(fixture.account.addressUpdates, hasLength(2));
          expect(
            fixture.account.addressUpdates.every(
              (input) =>
                  input.addressId == testAddressId &&
                  input.expectedVersion == 1,
            ),
            isTrue,
          );
          expect(fixture.delivery.selected, isNull);
        } else {
          expect(fixture.account.createAddressCalls, 1);
          expect(fixture.account.addressCreates, hasLength(2));
          expect(
            fixture.delivery.selected?.addressId,
            fixture.account.addresses.last.id,
          );
          if (entrypoint == 'resolved') {
            expect(
              fixture.account.addressCreates.every(
                (draft) =>
                    draft.latitude == -33.45 &&
                    draft.longitude == -70.66 &&
                    draft.locationSource ==
                        CustomerAddressLocationSource.search &&
                    draft.locationAccuracyMeters == 12,
              ),
              isTrue,
            );
          }
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final entrypoint in ['create', 'resolved']) {
    testWidgets(
      'delivery $entrypoint ACK e reload fallito chiude senza duplicare create',
      (tester) async {
        final fixture = Task054VisualFixtures();
        final delivery = _RecordedDelivery(fixture.delivery);
        await _pumpAddressApp(
          tester,
          fixture,
          overrides: [
            deliveryContextRepositoryProvider.overrideWithValue(delivery),
          ],
        );
        await _openDeliveryAddress(tester, entrypoint);
        await _fillDeliveryDraft(tester, entrypoint);
        fixture.account.loadError = const CustomerAccountRepositoryException(
          CustomerAccountFailureKind.unavailable,
        );
        await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('customer-address-dialog')),
          findsNothing,
        );
        expect(fixture.account.addressCreates, hasLength(1));
        expect(delivery.selectCalls, 1);
        expect(
          fixture.delivery.selected?.addressId,
          fixture.account.addresses.last.id,
        );
        await tester.drag(find.byType(ListView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('delivery-account-failure')),
          findsOneWidget,
        );
        expect(
          find.text(
            AppLocalizations.of(
              tester.element(find.byType(DeliveryContextScreen)),
            ).customerAccountUnavailable,
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 1));
        expect(fixture.account.addressCreates, hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'delivery selected edit ACK7 a8 e reload fallito chiude e rilegge contesto una volta',
    (tester) async {
      final fixture = Task054VisualFixtures();
      fixture.account.addresses = [testCustomerAddress(version: 7)];
      final delivery = _RecordedDelivery(fixture.delivery);
      await _pumpAddressApp(
        tester,
        fixture,
        overrides: [
          deliveryContextRepositoryProvider.overrideWithValue(delivery),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DeliveryContextScreen)),
      );
      expect(
        await container
            .read(deliveryContextControllerProvider.notifier)
            .selectAddress(addressId: testAddressId),
        isTrue,
      );
      await tester.pumpAndSettle();
      await _openDeliveryAddress(tester, 'edit');
      await _fillDeliveryDraft(tester, 'edit');
      fixture.account.loadError = const CustomerAccountRepositoryException(
        CustomerAccountFailureKind.unavailable,
      );
      final reads = delivery.readCalls;
      await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('customer-address-dialog')),
        findsNothing,
      );
      expect(fixture.account.addressUpdates, hasLength(1));
      expect(fixture.account.addressUpdates.single.expectedVersion, 7);
      expect(fixture.account.addresses.single.version, 8);
      expect(delivery.readCalls, reads + 1);
      expect(delivery.selectCalls, 1);
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('delivery-account-failure')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(fixture.account.addressUpdates, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'delivery create ACK con select fallita non riapre il retry della create',
    (tester) async {
      final fixture = Task054VisualFixtures();
      final delivery = _RecordedDelivery(fixture.delivery)
        ..selectFailure = DeliveryContextFailureKind.unavailable;
      await _pumpAddressApp(
        tester,
        fixture,
        overrides: [
          deliveryContextRepositoryProvider.overrideWithValue(delivery),
        ],
      );
      await _openDeliveryAddress(tester, 'create');
      await _fillDeliveryDraft(tester, 'create');
      await tester.tap(find.byKey(const ValueKey('customer-address-submit')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('customer-address-dialog')),
        findsNothing,
      );
      expect(fixture.account.addressCreates, hasLength(1));
      expect(delivery.selectCalls, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DeliveryContextScreen)),
      );
      expect(
        container.read(deliveryContextControllerProvider).failure,
        DeliveryContextFailureKind.unavailable,
      );
      expect(fixture.delivery.selected, isNull);
      expect(
        find.text(
          AppLocalizations.of(
            tester.element(find.byType(DeliveryContextScreen)),
          ).deliveryContextSelectionFailed,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final change in ['shop', 'owner', 'cancel', 'dispose']) {
    testWidgets(
      'delivery pending create dopo $change non seleziona o rilegge nello scope successivo',
      (tester) async {
        final identity = StateProvider<AuthenticatedCustomer?>(
          (ref) => _addressIdentity(),
        );
        final shop = StateProvider<String?>((ref) => 'storefront-test');
        final fixture = Task054VisualFixtures();
        final delivery = _RecordedDelivery(fixture.delivery);
        await _pumpAddressApp(
          tester,
          fixture,
          overrides: [
            customerAccountIdentityProvider.overrideWith(
              (ref) => ref.watch(identity),
            ),
            deliveryContextShopSlugProvider.overrideWith(
              (ref) => ref.watch(shop),
            ),
            deliveryContextRepositoryProvider.overrideWithValue(delivery),
          ],
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(DeliveryContextScreen)),
        );
        await _openDeliveryAddress(tester, 'create');
        await _fillDeliveryDraft(tester, 'create');
        final barrier = Completer<void>();
        fixture.account.addressMutationBarrier = barrier;
        final save = find.byKey(const ValueKey('customer-address-submit'));
        await tester.tap(save);
        await tester.pump();
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.tap(save);
        await tester.pump();
        expect(fixture.account.addressCreates, hasLength(1));
        if (change == 'shop') {
          container.read(shop.notifier).state = 'other-test';
          await tester.pump();
          container.read(shop.notifier).state = 'storefront-test';
          await tester.pump();
        } else if (change == 'owner') {
          container.read(identity.notifier).state = _addressIdentity(
            subjectId: '10000000-0000-4000-8000-000000000999',
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            find.byKey(const ValueKey('customer-address-dialog')),
            findsNothing,
          );
          container.read(identity.notifier).state = _addressIdentity();
          await tester.pump();
        } else if (change == 'cancel') {
          await tester.tap(
            find.byKey(const ValueKey('customer-address-cancel')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        } else {
          await tester.pumpWidget(const SizedBox.shrink());
        }
        final reads = delivery.readCalls;
        barrier.complete();
        await tester.pumpAndSettle();
        expect(delivery.selectCalls, 0);
        if (change != 'owner') expect(delivery.readCalls, reads);
        expect(fixture.delivery.selected, isNull);
        expect(
          find.byKey(const ValueKey('customer-address-dialog')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  Future<void> pump(WidgetTester tester, {AddressSearchPort? search}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerAccountIdentityProvider.overrideWithValue(null),
          deliveryContextShopSlugProvider.overrideWithValue('storefront-test'),
          deliveryContextControllerProvider.overrideWith(_Delivery.new),
          checkoutRepositoryProvider.overrideWithValue(
            FakeCheckoutRepository(),
          ),
          if (search != null)
            addressSearchPortProvider.overrideWithValue(search),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DeliveryContextScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('contesto delivery salvato non annulla la scelta pickup', (
    tester,
  ) async {
    await pump(tester);
    final selector = find.byType(SegmentedButton<CustomerDeliveryMode>);
    tester
        .widget<SegmentedButton<CustomerDeliveryMode>>(selector)
        .onSelectionChanged!({CustomerDeliveryMode.pickup});
    await tester.pumpAndSettle();
    expect(
      tester.widget<SegmentedButton<CustomerDeliveryMode>>(selector).selected,
      {CustomerDeliveryMode.pickup},
    );
  });

  for (final action in ['svuota', 'esci']) {
    testWidgets('la richiesta sospesa non parte dopo $action', (tester) async {
      final headers = Completer<http.StreamedResponse>();
      var calls = 0;
      final search = PhotonAddressProvider(
        configuration: AddressProviderConfiguration.fromValues(
          enabled: 'true',
          approved: 'true',
          endpoint: 'https://geo.example.org',
        ),
        timeout: const Duration(seconds: 1),
        client: MockClient.streaming((_, _) async {
          if (++calls == 1) return headers.future;
          return http.StreamedResponse(const Stream.empty(), 503);
        }),
      );
      addTearDown(search.dispose);
      await pump(tester, search: search);
      final field = find.byKey(const ValueKey('delivery-address-search'));
      await tester.enterText(field, 'prima via');
      await tester.pump(const Duration(milliseconds: 301));
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(field, 'seconda via');
      await tester.pump(const Duration(milliseconds: 301));
      await tester.pump();
      expect(calls, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      if (action == 'esci') {
        await tester.pumpWidget(const SizedBox.shrink());
      } else {
        await tester.enterText(field, '');
      }
      await tester.pump();
      headers.complete(http.StreamedResponse(const Stream.empty(), 200));
      await tester.pumpAndSettle();
      expect(calls, 1);
    });
  }

  testWidgets('cancellare una query pendente arresta il feedback di ricerca', (
    tester,
  ) async {
    final search = _Search();
    final pending = Completer<List<AddressSearchSuggestion>>();
    search.responses.add(pending.future);
    await pump(tester, search: search);
    final field = find.byKey(const ValueKey('delivery-address-search'));
    await tester.enterText(field, 'calle');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.enterText(field, '');
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    pending.complete(const []);
    await tester.pumpAndSettle();
  });

  testWidgets('errore vecchio non elimina suggerimenti della query nuova', (
    tester,
  ) async {
    final search = _Search();
    final old = Completer<List<AddressSearchSuggestion>>();
    search.responses.addAll([
      old.future,
      Future.value(const [
        AddressSearchSuggestion(
          providerPlaceId: 'fixture-new',
          displayText: 'Risultato sintetico corrente',
        ),
      ]),
    ]);
    await pump(tester, search: search);
    final field = find.byKey(const ValueKey('delivery-address-search'));
    await tester.enterText(field, 'prima');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.enterText(field, 'seconda');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.pump();
    expect(find.text('Risultato sintetico corrente'), findsOneWidget);
    old.completeError(StateError('provider unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Risultato sintetico corrente'), findsOneWidget);
  });
}

Future<void> _pumpAddressApp(
  WidgetTester tester,
  Task054VisualFixtures fixture, {
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(
    fixture.wrap(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const DeliveryContextScreen(),
      ),
      additionalOverrides: [
        addressSearchPortProvider.overrideWithValue(const _ResolvedSearch()),
        ...overrides,
      ],
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openDeliveryAddress(
  WidgetTester tester,
  String entrypoint,
) async {
  final Finder action;
  if (entrypoint == 'resolved') {
    final field = find.byKey(const ValueKey('delivery-address-search'));
    await tester.ensureVisible(field);
    await tester.enterText(field, 'calle');
    await tester.pump(const Duration(milliseconds: 301));
    await tester.pumpAndSettle();
    action = find.text('Dirección resuelta sintética');
  } else {
    action = entrypoint == 'edit'
        ? find.widgetWithIcon(IconButton, Icons.edit_outlined)
        : find.byKey(const ValueKey('delivery-address-add'));
  }
  await tester.ensureVisible(action);
  await Scrollable.ensureVisible(tester.element(action), alignment: 0.5);
  await tester.pumpAndSettle();
  expect(action.hitTestable(), findsOneWidget);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

Future<void> _fillDeliveryDraft(WidgetTester tester, String entrypoint) async {
  final fields = {
    'label': 'Bozza sintetica conservata',
    'recipient': 'Cliente Sintético',
    if (entrypoint == 'create') ...{
      'line1': 'Calle manual sintética 456',
      'commune': 'Santiago',
      'region': 'Metropolitana',
    },
  };
  for (final entry in fields.entries) {
    final field = find.byKey(ValueKey('customer-address-field-${entry.key}'));
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
  }
}

class _ResolvedSearch implements AddressSearchPort {
  const _ResolvedSearch();
  @override
  bool get configured => true;
  @override
  Future<List<AddressSearchSuggestion>> search(
    String query, {
    bool Function()? stillCurrent,
  }) async => const [
    AddressSearchSuggestion(
      displayText: 'Dirección resuelta sintética',
      providerPlaceId: 'fixture-place',
    ),
  ];
  @override
  Future<ReverseGeocodedAddress?> resolve(
    AddressSearchSuggestion suggestion,
  ) async => const ReverseGeocodedAddress(
    addressLine1: 'Calle resuelta sintética 789',
    commune: 'Santiago',
    region: 'Metropolitana',
    postalCode: '8320000',
    countryCode: 'CL',
    coordinate: DeliveryCoordinate(
      latitude: -33.45,
      longitude: -70.66,
      accuracyMeters: 12,
    ),
  );
}

AuthenticatedCustomer _addressIdentity({
  String subjectId = testCustomerSubject,
}) => AuthenticatedCustomer.fromUntrustedIdentity(
  subjectId: subjectId,
  email: null,
  metadata: const {},
);

class _RecordedDelivery implements DeliveryContextRepository {
  _RecordedDelivery(this.delegate);
  VoidCallback? onAddressSelected;
  bool loseResponse = false;
  final Task054DeliveryRepository delegate;
  int readCalls = 0;
  Future<DeliveryContextFailureKind>? firstReadFailure;
  int selectCalls = 0;
  final versions = <int>[];
  DeliveryContextFailureKind? selectFailure;
  @override
  Future<CustomerDeliveryContext?> read({required String shopSlug}) async {
    readCalls++;
    final failure = firstReadFailure;
    if (readCalls == 1 && failure != null) {
      throw DeliveryContextRepositoryException(await failure);
    }
    if (loseResponse && selectCalls > 0) {
      // Il commit diventa visibile soltanto alla riconciliazione.
      onAddressSelected?.call();
      onAddressSelected = null;
    }
    return delegate.read(shopSlug: shopSlug);
  }

  @override
  Future<CustomerDeliveryContext> preview({
    required String shopSlug,
    required CustomerDeliveryMode mode,
    String? addressId,
    String? pickupPointId,
    String? commune,
  }) => delegate.preview(
    shopSlug: shopSlug,
    mode: mode,
    addressId: addressId,
    pickupPointId: pickupPointId,
    commune: commune,
  );
  @override
  Future<CustomerDeliveryContext> select({
    required String shopSlug,
    required CustomerDeliveryMode mode,
    required int expectedVersion,
    String? addressId,
    String? pickupPointId,
  }) async {
    selectCalls++;
    versions.add(expectedVersion);
    if (selectFailure case final failure?) {
      throw DeliveryContextRepositoryException(failure);
    }
    if (addressId != null && !loseResponse) onAddressSelected?.call();
    final value = await delegate.select(
      shopSlug: shopSlug,
      mode: mode,
      expectedVersion: expectedVersion,
      addressId: addressId,
      pickupPointId: pickupPointId,
    );
    if (loseResponse) {
      throw const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.timeout,
      );
    }
    return value;
  }
}

class _Search implements AddressSearchPort {
  final responses = <Future<List<AddressSearchSuggestion>>>[];
  @override
  bool get configured => true;
  @override
  Future<List<AddressSearchSuggestion>> search(
    String query, {
    bool Function()? stillCurrent,
  }) => responses.removeAt(0);
  @override
  Future<ReverseGeocodedAddress?> resolve(
    AddressSearchSuggestion suggestion,
  ) async => null;
}

class _Delivery extends DeliveryContextController {
  @override
  DeliveryContextState build() => DeliveryContextState(
    status: DeliveryContextViewStatus.ready,
    authenticated: true,
    context: checkoutTestDeliveryContext(),
  );
}
