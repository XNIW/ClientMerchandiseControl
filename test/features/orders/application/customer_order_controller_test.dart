import 'dart:async';

import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/core/observability/observability_event.dart';
import 'package:client_merchandise_control/core/observability/observability_port.dart';
import 'package:client_merchandise_control/core/observability/observability_providers.dart';
import 'package:client_merchandise_control/features/orders/application/customer_order_controller.dart';
import 'package:client_merchandise_control/features/orders/application/customer_order_providers.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_failure.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../customer_order_test_support.dart';
import '../../../support/collecting_observability.dart';

void main() {
  test(
    'tracking in coda rilegge una sola volta e non riapre un altro ordine',
    () async {
      const delivery = CustomerOrderFulfillmentMode.delivery;
      final response = Completer<CustomerOrderDetail>();
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.addAll([
          orderTestDetail(fulfillmentMode: delivery),
          response.future,
          orderTestDetail(id: orderTestOlderOrder),
        ]);
      final container = _container(repository: repository);
      addTearDown(container.dispose);
      await _readyAndOpen(container);
      final controller = container.read(
        customerOrderControllerProvider.notifier,
      );
      Future<void> sync(int version) => controller.openOrder(
        orderTestOrder,
        forceRefresh: true,
        trackingStatusVersion: version,
      );
      final first = sync(2);
      await _waitFor(container, (state) => state.isDetailLoading);
      final duplicate = sync(2);
      final other = controller.openOrder(orderTestOlderOrder);
      final late = sync(3);
      response.complete(
        orderTestDetail(
          status: CustomerOrderStatus.ready,
          version: 2,
          fulfillmentMode: delivery,
        ),
      );
      await Future.wait([first, duplicate, other, late]);
      expect(repository.detailRequests.map((request) => request.orderId), [
        orderTestOrder,
        orderTestOrder,
        orderTestOlderOrder,
      ]);
      final state = container.read(customerOrderControllerProvider);
      expect(state.selectedOrderId, orderTestOlderOrder);
      expect(state.orders.single.status, CustomerOrderStatus.ready);
    },
  );

  test(
    'un dettaglio anteriore alla versione del tracking segnala il conflitto senza inventare la timeline',
    () async {
      const delivery = CustomerOrderFulfillmentMode.delivery;
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.addAll([
          orderTestDetail(fulfillmentMode: delivery),
          orderTestDetail(fulfillmentMode: delivery),
        ]);
      final container = _container(repository: repository);
      addTearDown(container.dispose);
      await _readyAndOpen(container);
      await container
          .read(customerOrderControllerProvider.notifier)
          .openOrder(
            orderTestOrder,
            forceRefresh: true,
            trackingStatusVersion: 2,
          );
      final state = container.read(customerOrderControllerProvider);
      expect(state.failure, CustomerOrderFailureKind.versionConflict);
      expect(
        state.selectedOrder?.timeline.single.status,
        CustomerOrderStatus.confirmed,
      );
      expect(state.orders.single.version, 1);
    },
  );

  test(
    'il dettaglio aggiorna la lista e nessuna risposta più vecchia la fa retrocedere',
    () async {
      final cursor = CustomerOrderCursor(
        beforePlacedAt: orderTestNow,
        beforeOrderId: orderTestOrder,
      );
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.addAll([
          orderTestDetail(status: CustomerOrderStatus.completed, version: 2),
          orderTestDetail(),
        ])
        ..listOutcomes.addAll([
          orderTestPage(nextCursor: cursor),
          orderTestPage(),
          orderTestPage(),
        ]);
      final store = MemoryCustomerOrderCacheStore();
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);
      final controller = container.read(
        customerOrderControllerProvider.notifier,
      );
      await _readyAndOpen(container);
      void verifyCurrent() {
        final current = container.read(customerOrderControllerProvider);
        expect(current.orders.single.status, CustomerOrderStatus.completed);
        expect(
          current.selectedOrder?.timeline.last.status,
          CustomerOrderStatus.completed,
        );
        expect(current.isDetailLoading, isFalse);
        expect(store.snapshot?.orders.single.version, 2);
        expect(store.snapshot?.details[orderTestOrder]?.version, 2);
      }

      verifyCurrent();
      await controller.loadMore();
      verifyCurrent();
      await controller.openOrder(orderTestOrder, forceRefresh: true);
      verifyCurrent();
      await controller.refresh();
      verifyCurrent();
    },
  );

  test('telemetry stato ordine usa gruppo e non order id o codice', () async {
    final observability = CollectingObservabilityPort();
    final container = _container(
      repository: FakeCustomerOrderRepository(),
      observability: observability,
    );
    addTearDown(container.dispose);

    await _readyAndOpen(container);

    final event = observability.events.singleWhere(
      (candidate) => candidate.name == ObservabilityEventName.orderStatus,
    );
    expect(event.attributes.keys, {'status', 'source'});
    final payload = event.toSafeMap(environment: 'staging').toString();
    expect(payload, isNot(contains(orderTestOrder)));
    expect(payload, isNot(contains('MC-')));
  });

  test(
    'deep link cold conserva la selezione durante il bootstrap cache/lista',
    () async {
      final repository = FakeCustomerOrderRepository();
      final container = _container(repository: repository);
      addTearDown(container.dispose);

      container.read(customerOrderControllerProvider);
      final open = container
          .read(customerOrderControllerProvider.notifier)
          .openOrder(orderTestOrder);
      await open;
      final state = await _waitFor(
        container,
        (state) =>
            state.status == CustomerOrdersStatus.ready &&
            state.selectedOrder?.id == orderTestOrder,
      );

      expect(state.selectedOrderId, orderTestOrder);
      expect(state.selectedOrder?.cancellation.allowed, isTrue);
      expect(repository.detailRequests, hasLength(1));
    },
  );

  test('cache-first resta leggibile offline per lista e dettaglio', () async {
    final repository = FakeCustomerOrderRepository()
      ..listOutcomes.add(customerOrderOffline)
      ..detailOutcomes.add(customerOrderOffline);
    final store = MemoryCustomerOrderCacheStore()..snapshot = orderTestCache();
    final container = _container(repository: repository, store: store);
    addTearDown(container.dispose);

    var state = await _waitFor(
      container,
      (state) => state.status == CustomerOrdersStatus.offline,
    );
    expect(state.orders.single.id, orderTestOrder);
    expect(state.failure, CustomerOrderFailureKind.offline);

    await container
        .read(customerOrderControllerProvider.notifier)
        .openOrder(orderTestOrder);
    state = container.read(customerOrderControllerProvider);
    expect(state.status, CustomerOrdersStatus.offline);
    expect(state.selectedOrder?.id, orderTestOrder);
    expect(state.selectedOrder?.totalClp, 2400);
  });

  test(
    'refresh online sostituisce cache e conserva solo detail visibili',
    () async {
      final repository = FakeCustomerOrderRepository();
      final store = MemoryCustomerOrderCacheStore()
        ..snapshot = orderTestCache(
          orders: [
            orderTestCard(
              id: orderTestOlderOrder,
              code: 'MC-1123456789ABCDEF0123',
              placedAt: orderTestNow.subtract(const Duration(hours: 1)),
            ),
          ],
          details: {
            orderTestOlderOrder: orderTestDetail(
              id: orderTestOlderOrder,
              code: 'MC-1123456789ABCDEF0123',
            ),
          },
        );
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);

      final state = await _waitFor(
        container,
        (state) => state.status == CustomerOrdersStatus.ready,
      );
      expect(state.orders.single.id, orderTestOrder);
      expect(store.snapshot?.orders.single.id, orderTestOrder);
      expect(store.snapshot?.details, isEmpty);
    },
  );

  test('load more deduplica il confine e mantiene ordine stabile', () async {
    final cursor = CustomerOrderCursor(
      beforePlacedAt: orderTestNow.subtract(const Duration(minutes: 2)),
      beforeOrderId: orderTestOrder,
    );
    final repository = FakeCustomerOrderRepository()
      ..listOutcomes.add(orderTestPage(nextCursor: cursor))
      ..listOutcomes.add(
        orderTestPage(
          orders: [
            orderTestCard(),
            orderTestCard(
              id: orderTestOlderOrder,
              code: 'MC-1123456789ABCDEF0123',
              placedAt: orderTestNow.subtract(const Duration(hours: 1)),
            ),
          ],
        ),
      );
    final container = _container(repository: repository);
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CustomerOrdersStatus.ready,
    );

    await container.read(customerOrderControllerProvider.notifier).loadMore();
    final state = container.read(customerOrderControllerProvider);
    expect(state.orders.map((order) => order.id), [
      orderTestOrder,
      orderTestOlderOrder,
    ]);
    expect(state.hasMore, isFalse);
    expect(repository.listRequests, hasLength(2));
    expect(repository.listRequests.last.cursor?.beforeOrderId, orderTestOrder);
  });

  test(
    'pagina A-B-A non entra nello stato o cache della nuova sessione',
    () async {
      final identity = StateProvider<AuthenticatedCustomer?>(
        (ref) => _identity(),
      );
      final barrier = Completer<CustomerOrderPage>();
      final repository = FakeCustomerOrderRepository()
        ..listOutcomes.add(
          orderTestPage(
            nextCursor: CustomerOrderCursor(
              beforePlacedAt: orderTestNow,
              beforeOrderId: orderTestOrder,
            ),
          ),
        )
        ..listOutcomes.add(barrier.future);
      final store = MemoryCustomerOrderCacheStore();
      final container = _container(
        repository: repository,
        store: store,
        identityProvider: identity,
      );
      addTearDown(container.dispose);
      final seen = <String>[];
      container.listen(
        customerOrderControllerProvider,
        (_, next) => seen.addAll(next.orders.map((o) => o.id)),
      );
      await _waitFor(container, (s) => s.status == CustomerOrdersStatus.ready);
      final pending = container
          .read(customerOrderControllerProvider.notifier)
          .loadMore();
      await Future<void>.delayed(Duration.zero);
      container.read(identity.notifier).state = _identity(
        subjectId: '00000000-0000-4000-8000-000000021002',
      );
      container.read(customerOrderControllerProvider);
      container.read(identity.notifier).state = _identity();
      container.read(customerOrderControllerProvider);
      seen.clear();
      barrier.complete(
        orderTestPage(orders: [orderTestCard(id: orderTestOlderOrder)]),
      );
      await pending;
      await _waitFor(container, (s) => s.status == CustomerOrdersStatus.ready);
      expect(seen, isNot(contains(orderTestOlderOrder)));
      expect(
        store.snapshot?.orders.map((o) => o.id),
        isNot(contains(orderTestOlderOrder)),
      );
    },
  );

  test('timeout cancel conserva e riusa la stessa chiave al retry', () async {
    final repository = FakeCustomerOrderRepository()
      ..cancelOutcomes.addAll([
        customerOrderTimeout,
        orderTestCancelledDetail(idempotent: true),
      ]);
    final store = MemoryCustomerOrderCacheStore();
    final container = _container(repository: repository, store: store);
    addTearDown(container.dispose);
    await _readyAndOpen(container);

    final controller = container.read(customerOrderControllerProvider.notifier);
    await controller.cancelSelectedOrder();
    var state = container.read(customerOrderControllerProvider);
    expect(state.failure, CustomerOrderFailureKind.timeout);
    expect(state.notice, CustomerOrdersNotice.cancellationFailed);
    expect(store.snapshot?.pendingCancellation?.idempotencyKey, orderTestKey);

    controller.clearNotice();
    await controller.cancelSelectedOrder();
    state = container.read(customerOrderControllerProvider);
    expect(state.selectedOrder?.status, CustomerOrderStatus.cancelled);
    expect(state.notice, CustomerOrdersNotice.cancelled);
    expect(store.snapshot?.pendingCancellation, isNull);
    expect(repository.cancelRequests, hasLength(2));
    expect(
      repository.cancelRequests
          .map((request) => request.idempotencyKey)
          .toSet(),
      {orderTestKey},
    );
    expect(
      repository.cancelRequests.map((request) => request.expectedStatusVersion),
      everyElement(1),
    );
  });

  test('doppio tap serializzato crea una sola cancellazione', () async {
    final barrier = Completer<CustomerOrderDetail>();
    final repository = FakeCustomerOrderRepository()
      ..cancelOutcomes.add(barrier.future);
    final container = _container(repository: repository);
    addTearDown(container.dispose);
    await _readyAndOpen(container);

    final controller = container.read(customerOrderControllerProvider.notifier);
    final first = controller.cancelSelectedOrder();
    final second = controller.cancelSelectedOrder();
    await Future<void>.delayed(Duration.zero);
    expect(repository.cancelRequests, hasLength(1));
    expect(
      container.read(customerOrderControllerProvider).isCancelling,
      isTrue,
    );

    barrier.complete(orderTestCancelledDetail());
    await Future.wait([first, second]);
    expect(repository.cancelRequests, hasLength(1));
    expect(
      container.read(customerOrderControllerProvider).selectedOrder?.status,
      CustomerOrderStatus.cancelled,
    );
  });

  test(
    'conflitto deterministico riconcilia dettaglio e disabilita CTA stale',
    () async {
      final repository = FakeCustomerOrderRepository()
        ..detailOutcomes.addAll([orderTestDetail(), orderTestCancelledDetail()])
        ..cancelOutcomes.add(
          const CustomerOrderRepositoryException(
            CustomerOrderFailureKind.versionConflict,
          ),
        );
      final store = MemoryCustomerOrderCacheStore();
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);
      await _readyAndOpen(container);

      await container
          .read(customerOrderControllerProvider.notifier)
          .cancelSelectedOrder();
      final state = container.read(customerOrderControllerProvider);
      expect(state.failure, CustomerOrderFailureKind.versionConflict);
      expect(state.selectedOrder?.status, CustomerOrderStatus.cancelled);
      expect(state.selectedOrder?.cancellation.allowed, isFalse);
      expect(store.snapshot?.pendingCancellation, isNull);
      expect(repository.detailRequests, hasLength(2));
    },
  );

  test('errore persistenza prima del mutating RPC fallisce chiuso', () async {
    final repository = FakeCustomerOrderRepository();
    final store = MemoryCustomerOrderCacheStore()
      ..saveError = StateError('disk');
    final container = _container(repository: repository, store: store);
    addTearDown(container.dispose);
    await _readyAndOpen(container);

    await container
        .read(customerOrderControllerProvider.notifier)
        .cancelSelectedOrder();
    final state = container.read(customerOrderControllerProvider);
    expect(state.failure, CustomerOrderFailureKind.unexpected);
    expect(state.notice, CustomerOrdersNotice.cancellationFailed);
    expect(repository.cancelRequests, isEmpty);
  });

  test(
    'unauthorized remoto elimina lista, dettaglio e cache privata',
    () async {
      final repository = FakeCustomerOrderRepository()
        ..listOutcomes.add(
          const CustomerOrderRepositoryException(
            CustomerOrderFailureKind.unauthorized,
          ),
        );
      final store = MemoryCustomerOrderCacheStore()
        ..snapshot = orderTestCache();
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);

      final state = await _waitFor(
        container,
        (state) => state.failure == CustomerOrderFailureKind.unauthorized,
      );

      expect(state.orders, isEmpty);
      expect(state.selectedOrder, isNull);
      expect(store.snapshot, isNull);
      expect(store.clearCalls, 1);
    },
  );

  test(
    'cambio account durante save non pubblica né fonde cache di A',
    () async {
      final identity = StateProvider<AuthenticatedCustomer?>(
        (ref) => _identity(),
      );
      final store = MemoryCustomerOrderCacheStore()
        ..saveBarrier = Completer<void>();
      final repository = FakeCustomerOrderRepository()
        ..listOutcomes.add(
          orderTestPage(
            orders: [
              orderTestCard(
                id: orderTestOlderOrder,
                code: 'MC-1123456789ABCDEF0123',
              ),
            ],
          ),
        );
      final container = _container(
        repository: repository,
        store: store,
        identityProvider: identity,
      );
      addTearDown(container.dispose);
      container.read(customerOrderControllerProvider);
      while (store.saveCalls == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }

      container.read(identity.notifier).state = _identity(
        subjectId: '10000000-0000-4000-8000-000000028002',
      );
      store.saveBarrier!.complete();
      store.saveBarrier = null;

      final state = await _waitFor(
        container,
        (state) =>
            state.status == CustomerOrdersStatus.ready &&
            repository.listRequests.length == 2,
      );
      expect(state.orders.map((order) => order.id), [orderTestOrder]);
      expect(
        store.snapshot?.ownerSubjectId,
        '10000000-0000-4000-8000-000000028002',
      );
      expect(store.snapshot?.orders.map((order) => order.id), [orderTestOrder]);
    },
  );
}

ProviderContainer _container({
  required FakeCustomerOrderRepository repository,
  MemoryCustomerOrderCacheStore? store,
  StateProvider<AuthenticatedCustomer?>? identityProvider,
  ObservabilityPort? observability,
}) => ProviderContainer(
  overrides: [
    customerOrderIdentityProvider.overrideWith((ref) {
      final provider = identityProvider;
      return provider == null ? _identity() : ref.watch(provider);
    }),
    customerOrderShopSlugProvider.overrideWithValue(orderTestShop),
    customerOrderRepositoryProvider.overrideWithValue(repository),
    customerOrderCacheStoreProvider.overrideWithValue(
      store ?? MemoryCustomerOrderCacheStore(),
    ),
    customerOrderClockProvider.overrideWithValue(() => orderTestNow),
    customerOrderIdempotencyKeyFactoryProvider.overrideWithValue(
      () => orderTestKey,
    ),
    if (observability != null)
      observabilityProvider.overrideWithValue(observability),
  ],
);

Future<void> _readyAndOpen(ProviderContainer container) async {
  await _waitFor(
    container,
    (state) => state.status == CustomerOrdersStatus.ready,
  );
  await container
      .read(customerOrderControllerProvider.notifier)
      .openOrder(orderTestOrder);
}

Future<CustomerOrdersState> _waitFor(
  ProviderContainer container,
  bool Function(CustomerOrdersState state) predicate,
) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    final state = container.read(customerOrderControllerProvider);
    if (predicate(state)) return state;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  throw TestFailure(
    'Customer order state non raggiunto: '
    '${container.read(customerOrderControllerProvider).status}',
  );
}

AuthenticatedCustomer _identity({String subjectId = orderTestOwner}) =>
    AuthenticatedCustomer.fromUntrustedIdentity(
      subjectId: subjectId,
      email: 'customer@example.invalid',
      metadata: const {'name': 'Cliente Uno'},
    );
