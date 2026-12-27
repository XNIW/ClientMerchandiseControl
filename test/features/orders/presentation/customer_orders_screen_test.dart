import 'dart:io';

import 'package:client_merchandise_control/app/design_system/tokens/app_sizes.dart';
import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/app/theme/app_theme.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/delivery_tracking/application/delivery_tracking_providers.dart';
import 'package:client_merchandise_control/features/delivery_tracking/application/delivery_map_adapter.dart';
import 'package:client_merchandise_control/features/delivery_tracking/data/supabase_delivery_tracking_repository.dart';
import 'package:client_merchandise_control/features/delivery_tracking/domain/delivery_tracking_failure.dart';
import 'package:client_merchandise_control/features/delivery_tracking/domain/delivery_tracking_models.dart';
import 'package:client_merchandise_control/features/delivery_tracking/presentation/delivery_live_map.dart';
import 'package:client_merchandise_control/features/orders/application/customer_order_controller.dart';
import 'package:client_merchandise_control/features/orders/application/customer_order_providers.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_failure.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_models.dart';
import 'package:client_merchandise_control/features/orders/presentation/order_detail_screen.dart';
import 'package:client_merchandise_control/features/orders/presentation/orders_screen.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../customer_order_test_support.dart';
import '../../delivery_tracking/delivery_tracking_test_support.dart';

void main() {
  testWidgets(
    'il refresh manuale conserva la versione terminale attesa e blocca annullamento fino al dettaglio aggiornato',
    (tester) async {
      const delivery = CustomerOrderFulfillmentMode.delivery;
      final previous = orderTestDetail(fulfillmentMode: delivery);
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.addAll([
          previous,
          previous,
          previous,
          orderTestDetail(
            status: CustomerOrderStatus.completed,
            version: 2,
            fulfillmentMode: delivery,
            cancellationAllowed: false,
          ),
        ]);
      final tracking = FakeDeliveryTrackingRepository()
        ..snapshot = _trackingWithoutLiveMap(
          mode: DeliveryTrackingMode.statusOnly,
          orderStatus: 'completed',
        );
      final harness = _Harness(
        repository: repository,
        trackingRepository: tracking,
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(tracking.stream.close);
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      final refresh = find.byKey(const ValueKey('order-detail-refresh'));
      final error = find.byKey(const ValueKey('order-detail-error'));
      expect(error, findsOneWidget);
      await tester.tap(refresh.hitTestable());
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      expect(find.byKey(const ValueKey('order-cancel-button')), findsNothing);
      await harness.container
          .read(customerOrderControllerProvider.notifier)
          .cancelSelectedOrder();
      expect(repository.cancelRequests, isEmpty);
      await tester.tap(refresh.hitTestable());
      await tester.pumpAndSettle();
      expect(error, findsNothing);
      expect(find.text('Completado'), findsNWidgets(2));
      expect(repository.detailRequests, hasLength(4));
    },
  );

  testWidgets(
    'un errore di sessione nel dettaglio non lascia il caricamento infinito',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(320, 568));
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.add(
          const CustomerOrderRepositoryException(
            CustomerOrderFailureKind.unauthorized,
          ),
        );
      final harness = _Harness(
        repository: repository,
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      await tester.pumpWidget(
        harness.app(textScaler: const TextScaler.linear(2)),
      );
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('order-detail-retry')),
      );
      expect(
        harness.container.read(customerOrderControllerProvider).failure,
        CustomerOrderFailureKind.unauthorized,
      );
      expect(find.byKey(const ValueKey('order-detail-loading')), findsNothing);
      expect(find.textContaining('Inicia sesión nuevamente'), findsOneWidget);
      final retry = find.byKey(const ValueKey('order-detail-retry'));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry.hitTestable());
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('order-detail-timeline')),
        findsOneWidget,
      );
      expect(repository.detailRequests, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  registerOrderTrackingTests();
  _registerOrderScreenTests();
}

/// Le stesse asserzioni su cronologia e dettaglio girano anche sui dispositivi.
void registerOrderTrackingTests() {
  testWidgets(
    'aggiornamento manuale senza chiavi e feed vecchio non fanno retrocedere lo stato',
    (tester) async {
      const delivery = CustomerOrderFulfillmentMode.delivery;
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.addAll([
          orderTestDetail(fulfillmentMode: delivery),
          orderTestDetail(
            status: CustomerOrderStatus.outForDelivery,
            version: 2,
            fulfillmentMode: delivery,
            cancellationAllowed: false,
          ),
        ]);
      final tracking = FakeDeliveryTrackingRepository()
        ..snapshot = _trackingWithoutLiveMap(
          mode: DeliveryTrackingMode.statusOnly,
          orderStatus: 'confirmed',
          orderStatusVersion: 1,
        );
      final harness = _Harness(
        repository: repository,
        trackingRepository: tracking,
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(tracking.stream.close);
      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();
      final stale = tracking.snapshot;
      tracking.snapshot = trackingLiveSnapshot(
        orderId: orderTestOrder,
        orderStatusVersion: 2,
      );
      final refresh = find.byKey(const ValueKey('delivery-tracking-retry'));
      expect(find.text('Actualizaciones de estado'), findsOneWidget);
      expect(refresh, findsOneWidget);
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      await tester.tap(refresh.hitTestable());
      await tester.pumpAndSettle();
      expect(tracking.loadCalls, 2);
      expect(find.textContaining('El mapa no está disponible'), findsOneWidget);
      expect(find.textContaining('Entrega estimada'), findsOneWidget);
      expect(find.byKey(const ValueKey('delivery-live-map')), findsNothing);
      tracking.stream.add(stale);
      tracking.stream.add(
        trackingLiveSnapshot(
          orderId: orderTestOrder,
          version: 5,
          orderStatusVersion: 2,
          freshness: 'stale',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('La ubicación no se está actualizando'), findsOneWidget);
      expect(find.text('En reparto'), findsNWidgets(2));
      expect(repository.detailRequests, hasLength(2));
      expect(find.textContaining('-33.446'), findsNothing);
      expect(tracking.stream.hasListener, isTrue);
    },
  );

  for (final onResume in [false, true]) {
    testWidgets(
      'consegna senza chiavi aggiorna cronologia e lista dopo ${onResume ? "resume" : "join"}',
      (tester) async {
        const delivery = CustomerOrderFulfillmentMode.delivery;
        final repository = FakeCustomerOrderRepository()
          ..listOutcomes.add(
            orderTestPage(orders: [orderTestCard(fulfillmentMode: delivery)]),
          )
          ..detailOutcomes.addAll([
            orderTestDetail(fulfillmentMode: delivery),
            orderTestDetail(
              status: CustomerOrderStatus.completed,
              version: 2,
              fulfillmentMode: delivery,
              cancellationAllowed: false,
            ),
          ]);
        final tracking = FakeDeliveryTrackingRepository()
          ..snapshot = _trackingWithoutLiveMap(
            mode: DeliveryTrackingMode.statusOnly,
            orderStatus: 'confirmed',
            orderStatusVersion: 1,
          );
        final harness = _Harness(
          repository: repository,
          trackingRepository: tracking,
          initialLocation: AppRoutes.orderLocation(orderTestOrder),
        );
        addTearDown(harness.dispose);
        addTearDown(tracking.stream.close);
        await tester.pumpWidget(harness.app());
        await tester.pumpAndSettle();
        expect(repository.detailRequests, hasLength(1));
        expect(find.byKey(const ValueKey('delivery-live-map')), findsNothing);
        expect(find.textContaining('Entrega estimada'), findsOneWidget);
        expect(find.text('Confirmado'), findsWidgets);
        final stale = tracking.snapshot;
        if (onResume) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          await tester.idle();
          expect(tracking.stream.hasListener, isFalse);
        }
        tracking.snapshot = _trackingWithoutLiveMap(
          mode: DeliveryTrackingMode.statusOnly,
          orderStatus: 'completed',
        );
        if (onResume) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        } else {
          tracking.subscriptionCallbacks.single!();
        }
        await tester.pumpAndSettle();
        expect(repository.detailRequests, hasLength(2));
        expect(tracking.stream.hasListener, isFalse);
        tracking.stream.add(stale);
        await tester.pumpAndSettle();
        for (final key in ['order-detail-header', 'order-detail-timeline']) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.text('Completado'),
            ),
            findsOneWidget,
          );
        }
        expect(
          find.byKey(const ValueKey('delivery-tracking-card')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('order-cancel-button')), findsNothing);
        final back = find.byKey(const ValueKey('order-back-to-list'));
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back.hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(OrderDetailScreen), findsNothing);
        expect(
          find.byKey(const ValueKey('order-card-$orderTestOrder')),
          findsOneWidget,
        );
        expect(find.text('Completado'), findsWidgets);
        expect(repository.detailRequests, hasLength(2));
      },
    );
  }
}

void _registerOrderScreenTests() {
  testWidgets('lista vuota offre il catalogo a testo 200% su schermo piccolo', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 568));
    final repository = FakeCustomerOrderRepository()
      ..listOutcomes.add(orderTestPage(orders: []));
    final harness = _Harness(repository: repository);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      harness.app(textScaler: const TextScaler.linear(2)),
    );
    await tester.pumpAndSettle();
    final explore = find.byKey(const ValueKey('orders-explore-catalog'));
    await tester.ensureVisible(explore);
    await tester.pumpAndSettle();
    await tester.tap(explore.hitTestable());
    await tester.pumpAndSettle();
    expect(
      harness.router.routeInformationProvider.value.uri.path,
      AppRoutes.catalogLocation,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('lista accessibile apre il dettaglio owner-scoped', (
    tester,
  ) async {
    final repository = FakeCustomerOrderRepository();
    final harness = _Harness(repository: repository);
    addTearDown(harness.dispose);
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('order-card-$orderTestOrder'));
    expect(card, findsOneWidget);
    expect(
      tester.getSize(card).height,
      greaterThanOrEqualTo(AppSizes.minimumTouchTarget),
    );
    final semanticsData = tester.getSemantics(card).getSemanticsData();
    expect(semanticsData.flagsCollection.isButton, isTrue);
    expect(semanticsData.label, contains(orderTestCode));
    semantics.dispose();
    expect(find.text(r'$2.400'), findsOneWidget);
    expect(find.textContaining(orderTestPublication), findsNothing);

    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(
      harness.router.state.uri.path,
      AppRoutes.orderLocation(orderTestOrder),
    );
    expect(find.byKey(const ValueKey('order-detail-header')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-detail-items')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-detail-timeline')), findsOneWidget);
    expect(repository.detailRequests.single.orderId, orderTestOrder);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Orders indica la consegna e apre il dettaglio senza coordinate',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final repository = FakeCustomerOrderRepository()
        ..listOutcomes.add(
          orderTestPage(
            orders: [
              orderTestCard(
                status: CustomerOrderStatus.outForDelivery,
                fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
              ),
            ],
          ),
        );
      final harness = _Harness(repository: repository);
      addTearDown(harness.dispose);

      await tester.pumpWidget(harness.app());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('order-follow-delivery-$orderTestOrder')),
        findsOneWidget,
      );
      final deliveryCard = find.byKey(
        const ValueKey('order-card-$orderTestOrder'),
      );
      final deliverySemantics = tester.getSemantics(deliveryCard).label;
      expect(deliverySemantics, contains('En reparto'));
      expect(deliverySemantics, contains('Seguir entrega'));
      expect(find.text('Entrega en curso'), findsOneWidget);
      expect(find.text('Seguir entrega'), findsOneWidget);
      expect(find.textContaining('-33.'), findsNothing);
      expect(find.textContaining('-70.'), findsNothing);
      semantics.dispose();

      await tester.tap(
        find.byKey(const ValueKey('order-card-$orderTestOrder')),
      );
      await tester.pumpAndSettle();
      expect(
        harness.router.state.uri.path,
        AppRoutes.orderLocation(orderTestOrder),
      );
    },
  );

  testWidgets('cancellazione richiede conferma e aggiorna timeline una volta', (
    tester,
  ) async {
    final repository = FakeCustomerOrderRepository()
      ..cancelOutcomes.add(orderTestCancelledDetail());
    final harness = _Harness(
      repository: repository,
      initialLocation: AppRoutes.orderLocation(orderTestOrder),
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app());
    await _pumpUntil(tester, find.byKey(const ValueKey('order-cancel-button')));
    final cancel = find.byKey(const ValueKey('order-cancel-button'));
    await tester.drag(
      find.byKey(const ValueKey('order-detail-scroll')),
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(repository.cancelRequests, isEmpty);

    await tester.tap(find.byKey(const ValueKey('order-cancel-confirm')));
    await _pumpUntil(
      tester,
      find.byKey(const ValueKey('order-cancellation-card')),
      absent: true,
    );
    expect(repository.cancelRequests, hasLength(1));
    expect(repository.cancelRequests.single.idempotencyKey, orderTestKey);
    expect(find.byKey(const ValueKey('order-cancellation-card')), findsNothing);
    expect(
      harness.container
          .read(customerOrderControllerProvider)
          .selectedOrder
          ?.version,
      2,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('cache offline mostra banner e resta navigabile read-only', (
    tester,
  ) async {
    final repository = FakeCustomerOrderRepository()
      ..listOutcomes.add(customerOrderOffline)
      ..detailOutcomes.add(customerOrderOffline);
    final harness = _Harness(
      repository: repository,
      cache: MemoryCustomerOrderCacheStore()..snapshot = orderTestCache(),
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('orders-offline-banner')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('order-card-$orderTestOrder')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('order-detail-offline')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-detail-header')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dettaglio delivery mostra stato testuale live e stale senza coordinate',
    (tester) async {
      final orderRepository = FakeCustomerOrderRepository()
        ..detailOutcomes.add(
          orderTestDetail(
            status: CustomerOrderStatus.outForDelivery,
            version: 2,
            fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
          ),
        );
      final trackingRepository = FakeDeliveryTrackingRepository()
        ..snapshot = trackingLiveSnapshot(
          orderId: orderTestOrder,
          orderStatusVersion: 2,
        );
      final mapAdapter = FakeDeliveryMapAdapter();
      final harness = _Harness(
        repository: orderRepository,
        trackingRepository: trackingRepository,
        mapConfiguration: const DeliveryMapConfiguration(
          enabled: true,
          nativeConfigurationPresent: true,
        ),
        mapAdapterFactory: () => mapAdapter,
        mapSurfaceBuilder:
            ({
              required adapter,
              required scene,
              required labels,
              required brightness,
            }) => const ColoredBox(
              key: ValueKey('order-detail-fake-map'),
              color: Colors.transparent,
            ),
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(trackingRepository.stream.close);

      await tester.pumpWidget(harness.app());
      await _pumpUntil(tester, find.text('La ubicación se está actualizando'));
      await _pumpUntil(tester, find.byKey(const ValueKey('delivery-live-map')));
      expect(find.text('Seguimiento de la entrega'), findsOneWidget);
      expect(find.text('La ubicación se está actualizando'), findsOneWidget);
      expect(find.byKey(const ValueKey('delivery-live-map')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order-detail-fake-map')),
        findsOneWidget,
      );
      expect(mapAdapter.scenes, hasLength(1));
      expect(find.textContaining('-33.446'), findsNothing);
      expect(find.textContaining('-70.655'), findsNothing);

      trackingRepository.stream.add(
        trackingLiveSnapshot(
          orderId: orderTestOrder,
          orderStatusVersion: 2,
          version: 5,
          freshness: 'stale',
        ),
      );
      await _pumpUntil(
        tester,
        find.text('La ubicación no se está actualizando'),
      );
      expect(find.text('Repartidor en vivo'), findsNothing);
      expect(find.byIcon(Icons.location_off_outlined), findsOneWidget);
      expect(find.byKey(const ValueKey('delivery-live-map')), findsNothing);
      expect(
        find.byKey(const ValueKey('order-detail-timeline')),
        findsOneWidget,
      );
      expect(mapAdapter.disposeCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in const [
    Locale('es', 'CL'),
    Locale('it'),
    Locale('en'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  ]) {
    testWidgets('tracking 200% scade senza eventi e riprende in $locale', (
      tester,
    ) async {
      var now = trackingTestNow;
      final tracking = FakeDeliveryTrackingRepository()
        ..snapshot = trackingLiveSnapshot(
          orderId: orderTestOrder,
          orderStatusVersion: 2,
        );
      final harness = _Harness(
        repository: FakeCustomerOrderRepository()
          ..detailOutcomes.add(
            orderTestDetail(
              status: CustomerOrderStatus.outForDelivery,
              version: 2,
              fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
            ),
          ),
        trackingRepository: tracking,
        trackingClock: () => now,
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(tracking.stream.close);
      await tester.pumpWidget(
        harness.app(locale: locale, textScaler: const TextScaler.linear(2)),
      );
      final card = find.byKey(const ValueKey('delivery-tracking-card'));
      await _pumpUntil(tester, card);
      final l = AppLocalizations.of(tester.element(card));
      final live = find.text(l.deliveryTrackingModeLiveCourier);
      String? label() => tester.widget<Semantics>(card).properties.label;
      await _pumpUntil(tester, live);
      expect(label(), contains(l.deliveryTrackingModeLiveCourier));
      now = now.add(const Duration(seconds: 120));
      await tester.pump(const Duration(seconds: 120));
      await _pumpUntil(tester, find.text(l.deliveryTrackingStale));
      expect(live, findsNothing);
      expect(label(), isNot(contains(l.deliveryTrackingModeLiveCourier)));
      expect(label(), contains(l.deliveryTrackingStale));
      expect(
        find.byKey(const ValueKey('delivery-tracking-retry')),
        findsOneWidget,
      );
      final next = trackingLivePayload(
        orderId: orderTestOrder,
        orderStatusVersion: 2,
        version: 5,
      );
      for (final field in ['serverTime', 'receivedAt', 'observedAt']) {
        next[field] = now.toIso8601String();
      }
      tracking.stream.add(parseDeliveryTrackingSnapshot(next));
      await _pumpUntil(tester, live);
      tracking.stream.add(tracking.snapshot.withoutPreciseLocation());
      await tester.pump();
      await tester.pump();
      expect(live, findsOneWidget);
      expect(label(), contains(l.deliveryTrackingModeLiveCourier));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'statusOnly, externalCarrier e stato pre-delivery non creano la mappa',
    (tester) async {
      final cases = <({DeliveryTrackingSnapshot snapshot, String label})>[
        (
          snapshot: _trackingWithoutLiveMap(
            mode: DeliveryTrackingMode.statusOnly,
          ),
          label: 'Actualizaciones de estado',
        ),
        (
          snapshot: _trackingWithoutLiveMap(
            mode: DeliveryTrackingMode.externalCarrier,
          ),
          label: 'Empresa de transporte externa',
        ),
        (
          snapshot: trackingLiveSnapshot(
            orderId: orderTestOrder,
            orderStatusVersion: 2,
            orderStatus: 'ready',
          ),
          label: 'Actualizaciones de estado',
        ),
      ];

      for (final testCase in cases) {
        var mapFactoryCalls = 0;
        final orderRepository = FakeCustomerOrderRepository()
          ..detailOutcomes.add(
            orderTestDetail(
              status: CustomerOrderStatus.ready,
              version: 2,
              fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
            ),
          );
        final trackingRepository = FakeDeliveryTrackingRepository()
          ..snapshot = testCase.snapshot;
        final harness = _Harness(
          repository: orderRepository,
          trackingRepository: trackingRepository,
          mapConfiguration: const DeliveryMapConfiguration(
            enabled: true,
            nativeConfigurationPresent: true,
          ),
          mapAdapterFactory: () {
            mapFactoryCalls++;
            return FakeDeliveryMapAdapter();
          },
          initialLocation: AppRoutes.orderLocation(orderTestOrder),
        );

        await tester.pumpWidget(harness.app());
        await _pumpUntil(tester, find.text(testCase.label));
        expect(find.byKey(const ValueKey('delivery-live-map')), findsNothing);
        expect(
          find.byKey(const ValueKey('order-detail-timeline')),
          findsOneWidget,
        );
        if (testCase.snapshot.trackingMode ==
            DeliveryTrackingMode.liveCourier) {
          expect(
            find.text(
              'La ubicación en vivo aparecerá cuando el repartidor inicie la entrega.',
            ),
            findsOneWidget,
          );
        }
        expect(mapFactoryCalls, 0);
        harness.dispose();
        await trackingRepository.stream.close();
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    },
  );

  testWidgets(
    'location update ricostruisce solo la sezione tracking, non order detail',
    (tester) async {
      final orderRepository = FakeCustomerOrderRepository()
        ..detailOutcomes.add(
          orderTestDetail(
            status: CustomerOrderStatus.outForDelivery,
            version: 2,
            fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
          ),
        );
      final trackingRepository = FakeDeliveryTrackingRepository()
        ..snapshot = trackingLiveSnapshot(
          orderId: orderTestOrder,
          orderStatusVersion: 2,
        );
      final harness = _Harness(
        repository: orderRepository,
        trackingRepository: trackingRepository,
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(trackingRepository.stream.close);

      await tester.pumpWidget(harness.app());
      await _pumpUntil(tester, find.text('La ubicación se está actualizando'));
      final detailState = tester.state(find.byType(OrderDetailScreen));
      final bodyElement = tester.element(
        find.byKey(const ValueKey('order-detail-scroll')),
      );
      final headerElement = tester.element(
        find.byKey(const ValueKey('order-detail-header')),
      );
      final itemsElement = tester.element(
        find.byKey(const ValueKey('order-detail-items')),
      );
      final timelineElement = tester.element(
        find.byKey(const ValueKey('order-detail-timeline')),
      );
      final rebuiltTypes = <String>[];
      final previousRebuildCallback = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, _) {
        rebuiltTypes.add(element.widget.runtimeType.toString());
      };
      addTearDown(() => debugOnRebuildDirtyWidget = previousRebuildCallback);

      trackingRepository.stream.add(
        trackingLiveSnapshot(
          orderId: orderTestOrder,
          version: 5,
          orderStatusVersion: 2,
        ),
      );
      await tester.pump();

      expect(rebuiltTypes, contains('_DeliveryTrackingSection'));
      expect(rebuiltTypes, isNot(contains('OrderDetailScreen')));
      expect(rebuiltTypes, isNot(contains('_OrderDetailBody')));
      expect(rebuiltTypes, isNot(contains('_OrderHeader')));
      expect(rebuiltTypes, isNot(contains('_OrderItems')));
      expect(rebuiltTypes, isNot(contains('_TimelineCard')));
      expect(tester.state(find.byType(OrderDetailScreen)), same(detailState));
      expect(
        tester.element(find.byKey(const ValueKey('order-detail-scroll'))),
        same(bodyElement),
      );
      expect(
        tester.element(find.byKey(const ValueKey('order-detail-header'))),
        same(headerElement),
      );
      expect(
        tester.element(find.byKey(const ValueKey('order-detail-items'))),
        same(itemsElement),
      );
      expect(
        tester.element(find.byKey(const ValueKey('order-detail-timeline'))),
        same(timelineElement),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ordine terminale prevale sulla cache live e rimuove il tracking preciso',
    (tester) async {
      final orderRepository = FakeCustomerOrderRepository()
        ..detailOutcomes.add(
          orderTestDetail(
            status: CustomerOrderStatus.completed,
            version: 7,
            fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
          ),
        );
      final trackingRepository = FakeDeliveryTrackingRepository()
        ..loadError = const DeliveryTrackingRepositoryException(
          DeliveryTrackingFailureKind.offline,
        );
      final trackingCache = MemoryDeliveryTrackingCache()
        ..snapshot = trackingLiveSnapshot(
          orderId: orderTestOrder,
          orderStatusVersion: 2,
        );
      final harness = _Harness(
        repository: orderRepository,
        trackingRepository: trackingRepository,
        trackingCache: trackingCache,
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(trackingRepository.stream.close);

      await tester.pumpWidget(harness.app());
      await _pumpUntil(
        tester,
        find.byKey(const ValueKey('order-detail-header')),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('delivery-tracking-card')),
        findsNothing,
      );
      expect(find.textContaining('Repartidor MC'), findsNothing);
      expect(trackingRepository.watchCalls, 0);
      expect(trackingCache.snapshot, isNull);
    },
  );

  testWidgets('320x568 dark e testo 200% non causano overflow', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 568));
    final harness = _Harness(repository: FakeCustomerOrderRepository());
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      harness.app(
        themeMode: ThemeMode.dark,
        textScaler: const TextScaler.linear(2),
      ),
    );
    await tester.pumpAndSettle();
    final refresh = find.byKey(const ValueKey('orders-refresh'));
    expect(
      tester.getSize(refresh).height,
      greaterThanOrEqualTo(AppSizes.minimumTouchTarget),
    );
    expect(find.byKey(const ValueKey('orders-list')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'golden dettaglio consegna live 390x844 es-CL light',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final orderRepository = FakeCustomerOrderRepository()
        ..detailOutcomes.add(
          orderTestDetail(
            status: CustomerOrderStatus.outForDelivery,
            version: 2,
            fulfillmentMode: CustomerOrderFulfillmentMode.delivery,
          ),
        );
      final trackingRepository = FakeDeliveryTrackingRepository()
        ..snapshot = trackingLiveSnapshot(
          orderId: orderTestOrder,
          orderStatusVersion: 2,
        );
      final harness = _Harness(
        repository: orderRepository,
        trackingRepository: trackingRepository,
        mapConfiguration: const DeliveryMapConfiguration(
          enabled: true,
          nativeConfigurationPresent: true,
        ),
        mapAdapterFactory: FakeDeliveryMapAdapter.new,
        mapSurfaceBuilder:
            ({
              required adapter,
              required scene,
              required labels,
              required brightness,
            }) => const _GoldenMapSurface(),
        initialLocation: AppRoutes.orderLocation(orderTestOrder),
      );
      addTearDown(harness.dispose);
      addTearDown(trackingRepository.stream.close);

      await tester.pumpWidget(harness.app());
      final map = find.byKey(const ValueKey('delivery-live-map'));
      await _pumpUntil(tester, map);
      await tester.ensureVisible(map);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(OrderDetailScreen),
        matchesGoldenFile(
          Platform.operatingSystemVersion.startsWith('Version 27.')
              ? 'goldens/order_delivery_live_es_cl_macos27.png'
              : 'goldens/order_delivery_live_es_cl.png',
        ),
      );
      expect(tester.takeException(), isNull);
    },
    skip: !Platform
        .isMacOS, // Confronto richiesto nel job iOS/macOS26; Linux non è un PASS.
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'locale es-CL, it, en e zh-Hans rendono lista senza fallback rotto',
    (tester) async {
      for (final locale in const [
        Locale('es', 'CL'),
        Locale('it'),
        Locale('en'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
      ]) {
        final harness = _Harness(repository: FakeCustomerOrderRepository());
        await tester.pumpWidget(harness.app(locale: locale));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('order-card-$orderTestOrder')),
          findsOneWidget,
          reason: locale.toLanguageTag(),
        );
        expect(tester.takeException(), isNull, reason: locale.toLanguageTag());
        harness.dispose();
      }
    },
  );
}

class _GoldenMapSurface extends StatelessWidget {
  const _GoldenMapSurface();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerLow,
      child: ExcludeSemantics(
        child: Stack(
          children: [
            Align(
              alignment: const Alignment(-0.72, -0.46),
              child: Icon(Icons.storefront_outlined, color: colors.primary),
            ),
            Align(
              alignment: const Alignment(0.62, 0.48),
              child: Icon(Icons.home_outlined, color: colors.tertiary),
            ),
            Align(
              alignment: const Alignment(-0.08, 0.02),
              child: Icon(
                Icons.delivery_dining_outlined,
                color: colors.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _Harness {
  _Harness({
    required FakeCustomerOrderRepository repository,
    MemoryCustomerOrderCacheStore? cache,
    FakeDeliveryTrackingRepository? trackingRepository,
    MemoryDeliveryTrackingCache? trackingCache,
    DeliveryMapConfiguration? mapConfiguration,
    DeliveryMapAdapterFactory? mapAdapterFactory,
    DeliveryMapSurfaceBuilder? mapSurfaceBuilder,
    DateTime Function()? trackingClock,
    String initialLocation = AppRoutes.ordersLocation,
  }) : container = ProviderContainer(
         overrides: [
           customerOrderIdentityProvider.overrideWithValue(_identity()),
           customerOrderShopSlugProvider.overrideWithValue(orderTestShop),
           customerOrderRepositoryProvider.overrideWithValue(repository),
           customerOrderCacheStoreProvider.overrideWithValue(
             cache ?? MemoryCustomerOrderCacheStore(),
           ),
           customerOrderClockProvider.overrideWithValue(() => orderTestNow),
           customerOrderIdempotencyKeyFactoryProvider.overrideWithValue(
             () => orderTestKey,
           ),
           deliveryTrackingRepositoryProvider.overrideWithValue(
             trackingRepository ?? FakeDeliveryTrackingRepository(),
           ),
           deliveryTrackingCacheProvider.overrideWithValue(
             trackingCache ?? MemoryDeliveryTrackingCache(),
           ),
           deliveryTrackingClockProvider.overrideWithValue(
             trackingClock ?? () => trackingTestNow,
           ),
           deliveryTrackingPollIntervalProvider.overrideWithValue(
             const Duration(hours: 1),
           ),
           if (mapConfiguration != null)
             deliveryMapConfigurationProvider.overrideWithValue(
               mapConfiguration,
             ),
           if (mapConfiguration != null)
             deliveryMapNativeConfigurationProbeProvider.overrideWithValue(
               () async => mapConfiguration.nativeConfigurationPresent,
             ),
           if (mapAdapterFactory != null)
             deliveryMapAdapterFactoryProvider.overrideWithValue(
               mapAdapterFactory,
             ),
           if (mapSurfaceBuilder != null)
             deliveryMapSurfaceBuilderProvider.overrideWithValue(
               mapSurfaceBuilder,
             ),
         ],
       ),
       router = GoRouter(
         initialLocation: initialLocation,
         routes: [
           GoRoute(
             path: AppRoutes.catalogLocation,
             builder: (context, state) => const Scaffold(),
           ),
           GoRoute(
             path: AppRoutes.accountLocation,
             builder: (context, state) => const Scaffold(body: Text('account')),
           ),
           GoRoute(
             path: AppRoutes.ordersLocation,
             builder: (context, state) => const OrdersScreen(),
           ),
           GoRoute(
             path: AppRoutes.orderPattern,
             builder: (context, state) => OrderDetailScreen(
               orderId: state.pathParameters['orderId'] ?? '',
             ),
           ),
         ],
       );

  final ProviderContainer container;
  final GoRouter router;

  Widget app({
    Locale locale = const Locale('es', 'CL'),
    ThemeMode themeMode = ThemeMode.light,
    TextScaler textScaler = TextScaler.noScaling,
  }) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      routerConfig: router,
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
    ),
  );

  void dispose() {
    router.dispose();
    container.dispose();
  }
}

DeliveryTrackingSnapshot _trackingWithoutLiveMap({
  required DeliveryTrackingMode mode,
  String orderStatus = 'ready',
  int orderStatusVersion = 2,
}) => DeliveryTrackingSnapshot(
  orderId: orderTestOrder,
  orderStatus: orderStatus,
  orderStatusVersion: orderStatusVersion,
  fulfillmentMode: 'delivery',
  trackingMode: mode,
  trackingState: DeliveryTrackingState.awaitingAssignment,
  freshness: DeliveryTrackingFreshness.unavailable,
  contactCapability: DeliveryContactCapability.none,
  serverTime: trackingTestNow,
  version: 1,
  etaStartsAt: trackingTestNow.add(const Duration(minutes: 30)),
  etaEndsAt: trackingTestNow.add(const Duration(minutes: 60)),
  externalCarrier: mode == DeliveryTrackingMode.externalCarrier
      ? 'Transportes Chile'
      : null,
  externalTrackingCodeMasked: mode == DeliveryTrackingMode.externalCarrier
      ? '****1234'
      : null,
  externalTrackingUrl: mode == DeliveryTrackingMode.externalCarrier
      ? Uri.https('carrier.example', '/track/1234')
      : null,
);

AuthenticatedCustomer _identity() =>
    AuthenticatedCustomer.fromUntrustedIdentity(
      subjectId: orderTestOwner,
      email: 'customer@example.invalid',
      metadata: const {'name': 'Cliente Uno'},
    );

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  bool absent = false,
}) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.pump(const Duration(milliseconds: 10));
    final matches = finder.evaluate().isNotEmpty;
    if (matches != absent) return;
  }
  throw TestFailure(
    absent ? 'Widget ancora presente: $finder' : 'Widget non trovato: $finder',
  );
}
