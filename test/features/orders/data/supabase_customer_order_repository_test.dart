import 'dart:async';
import 'dart:io';

import 'package:client_merchandise_control/features/orders/data/supabase_customer_order_repository.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_failure.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../customer_order_test_support.dart';

void main() {
  late FakeCustomerOrderPort port;
  late SupabaseCustomerOrderRepository repository;

  setUp(() {
    port = FakeCustomerOrderPort()..response = orderTestListPayload();
    repository = SupabaseCustomerOrderRepository(port: port);
  });

  test('lista usa slug e keyset pubblico con limite bounded', () async {
    final cursor = CustomerOrderCursor(
      beforePlacedAt: orderTestNow.subtract(const Duration(hours: 1)),
      beforeOrderId: orderTestOlderOrder,
    );

    final page = await repository.listOrders(
      shopSlug: orderTestShop,
      cursor: cursor,
      limit: 20,
    );

    expect(page.orders.single.id, orderTestOrder);
    expect(page.orders.single.primaryItemName, 'Café público');
    expect(page.orders.single.timeZone, 'America/Santiago');
    expect(port.function, 'customer_order_list_v1');
    expect(port.parameters, {
      'p_shop_slug': orderTestShop,
      'p_limit': 20,
      'p_before_placed_at': cursor.beforePlacedAt.toIso8601String(),
      'p_before_order_id': orderTestOlderOrder,
    });
    expect(
      port.parameters!.keys,
      isNot(contains(anyOf('shopId', 'ownerUserId', 'email', 'totalClp'))),
    );
  });

  test(
    'timezone atomica è validata e aggiornata tra lista e dettaglio',
    () async {
      final page = await repository.listOrders(shopSlug: orderTestShop);
      port.response = {...orderTestDetailPayload(), 'timeZone': 'UTC'};
      final detail = await repository.loadOrder(
        shopSlug: orderTestShop,
        orderId: orderTestOrder,
      );

      expect(page.orders.single.timeZone, 'America/Santiago');
      expect(detail.timeZone, 'UTC');
      expect(port.calls, 2);

      final invalidPort = FakeCustomerOrderPort()
        ..response = {...orderTestListPayload(), 'timeZone': 'Mars/Olympus'};
      await expectLater(
        SupabaseCustomerOrderRepository(
          port: invalidPort,
        ).listOrders(shopSlug: orderTestShop),
        throwsA(_failure(CustomerOrderFailureKind.unexpected)),
      );
    },
  );

  test(
    'letture concorrenti mantengono timezone del proprio snapshot',
    () async {
      final firstResponse = Completer<Object?>();
      final secondResponse = Completer<Object?>();
      port.responseSequence.addAll([
        firstResponse.future,
        secondResponse.future,
      ]);

      final first = repository.listOrders(shopSlug: orderTestShop);
      final second = repository.listOrders(shopSlug: orderTestShop);
      await Future<void>.delayed(Duration.zero);
      expect(port.calls, 2);
      secondResponse.complete({...orderTestListPayload(), 'timeZone': 'UTC'});
      firstResponse.complete(orderTestListPayload());

      final pages = await Future.wait([first, second]);
      expect(pages.map((page) => page.orders.single.timeZone), [
        'America/Santiago',
        'UTC',
      ]);
      expect(port.calls, 2);
    },
  );

  test(
    'paginazione verifica ordine deterministico e identità cursor',
    () async {
      final newer = orderTestCardPayload();
      final older = orderTestCardPayload(
        id: orderTestOlderOrder,
        code: 'MC-1123456789ABCDEF0123',
        placedAt: orderTestNow.subtract(const Duration(hours: 1)),
      );
      port.response = orderTestListPayload(
        orders: [newer, older],
        hasMore: true,
      );

      final page = await repository.listOrders(shopSlug: orderTestShop);
      expect(page.orders.map((order) => order.id), [
        orderTestOrder,
        orderTestOlderOrder,
      ]);
      expect(page.nextCursor?.beforeOrderId, orderTestOlderOrder);

      port.response = {
        ...orderTestListPayload(orders: [newer, older], hasMore: true),
        'nextCursor': {
          'beforePlacedAt': newer['placedAt'],
          'beforeOrderId': orderTestOrder,
        },
      };
      await expectLater(
        repository.listOrders(shopSlug: orderTestShop),
        throwsA(_failure(CustomerOrderFailureKind.unexpected)),
      );
    },
  );

  test('detail valida snapshot, timeline e fulfillment pubblici', () async {
    port.response = orderTestDetailPayload();

    final detail = await repository.loadOrder(
      shopSlug: orderTestShop,
      orderId: orderTestOrder,
    );

    expect(port.function, 'customer_order_detail_v1');
    expect(port.parameters, {
      'p_shop_slug': orderTestShop,
      'p_order_id': orderTestOrder,
    });
    expect(detail.code, orderTestCode);
    expect(detail.totalClp, 2400);
    expect(detail.items.single.publicName, 'Café público');
    expect(detail.timeline.single.status, CustomerOrderStatus.confirmed);
    expect(detail.fulfillment.destinationTitle, 'Tienda Centro');
  });

  test('detail delivery legge lo snapshot storico senza metadata V3', () async {
    port.response = _deliveryDetailWirePayload();

    final detail = await repository.loadOrder(
      shopSlug: orderTestShop,
      orderId: orderTestOrder,
    );

    expect(detail.status, CustomerOrderStatus.outForDelivery);
    expect(detail.timeline, hasLength(5));
    expect(detail.totalClp, 1700);
    expect(detail.fulfillment.destinationTitle, 'Cliente sintetico');
  });

  test('detail delivery accetta addressVersion del checkout V2', () async {
    port.response = _deliveryDetailWirePayload(
      addressMetadata: {'addressVersion': 2},
    );

    final detail = await repository.loadOrder(
      shopSlug: orderTestShop,
      orderId: orderTestOrder,
    );

    expect(detail.status, CustomerOrderStatus.outForDelivery);
    expect(detail.timeline, hasLength(5));
    expect(detail.totalClp, 1700);
    expect(detail.fulfillment.destinationTitle, 'Cliente sintetico');
  });

  test(
    'detail delivery accetta il telefono dello snapshot senza esporlo',
    () async {
      port.response = _deliveryDetailWirePayload(
        addressMetadata: {
          'addressVersion': 2,
          'recipientPhoneE164': '+56900000000',
        },
      );

      final detail = await repository.loadOrder(
        shopSlug: orderTestShop,
        orderId: orderTestOrder,
      );

      expect(detail.fulfillment.destinationTitle, 'Cliente sintetico');
      expect(detail.fulfillment.destinationLines, [
        'Calle sintética 123',
        'Santiago, Metropolitana',
      ]);
      expect(detail.totalClp, 1700);
    },
  );

  test(
    'detail delivery rifiuta metadata indirizzo invalidi o inattesi',
    () async {
      for (final fields in <Map<String, Object?>>[
        {'addressVersion': 0},
        {'addressVersion': -1},
        {'addressVersion': '2'},
        {'addressVersion': 1.5},
        {'addressVersion': true},
        {'recipientPhoneE164': '123'},
        {'recipientPhoneE164': '+0123456789'},
        {'recipientPhoneE164': '+5690000000000000'},
        {'recipientPhoneE164': 56900000000},
        {'addressVersion': 2, 'ownerUserId': orderTestOwner},
      ]) {
        port.response = _deliveryDetailWirePayload(addressMetadata: fields);
        await expectLater(
          repository.loadOrder(
            shopSlug: orderTestShop,
            orderId: orderTestOrder,
          ),
          throwsA(_failure(CustomerOrderFailureKind.unexpected)),
        );
      }
    },
  );

  test(
    'cancel invia versione e chiave idempotente senza totale client',
    () async {
      port.response = orderTestDetailPayload(
        status: 'cancelled',
        version: 2,
        cancellationAllowed: false,
        idempotent: true,
      );

      final detail = await repository.cancelOrder(
        shopSlug: orderTestShop,
        orderId: orderTestOrder,
        expectedStatusVersion: 1,
        idempotencyKey: orderTestKey,
      );

      expect(detail.status, CustomerOrderStatus.cancelled);
      expect(detail.idempotent, isTrue);
      expect(port.function, 'customer_order_cancel_v1');
      expect(port.parameters, {
        'p_shop_slug': orderTestShop,
        'p_order_id': orderTestOrder,
        'p_expected_status_version': 1,
        'p_idempotency_key': orderTestKey,
      });
      expect(
        port.parameters!.keys,
        isNot(contains(anyOf('priceClp', 'discountClp', 'totalClp', 'shopId'))),
      );
    },
  );

  test('stati remoti minimali mappano i failure di dominio', () async {
    for (final entry in const {
      'not_found': CustomerOrderFailureKind.notFound,
      'not_cancellable': CustomerOrderFailureKind.notCancellable,
      'version_conflict': CustomerOrderFailureKind.versionConflict,
      'idempotency_conflict': CustomerOrderFailureKind.idempotencyConflict,
      'unavailable': CustomerOrderFailureKind.unavailable,
    }.entries) {
      port.response = {
        'apiVersion': 'customer-order-detail.v1',
        'status': entry.key,
        'idempotent': false,
        'orderId': orderTestOrder,
        'serverTime': orderTestNow.toIso8601String(),
      };
      await expectLater(
        repository.loadOrder(shopSlug: orderTestShop, orderId: orderTestOrder),
        throwsA(_failure(entry.value)),
        reason: entry.key,
      );
    }
  });

  test(
    'payload con dato interno o identità cross-shop fallisce chiuso',
    () async {
      for (final payload in [
        {...orderTestDetailPayload(), 'sourceProductId': orderTestPublication},
        {...orderTestDetailPayload(), 'shopSlug': 'other-shop'},
        {
          ...orderTestDetailPayload(),
          'items': [
            {
              ...(orderTestDetailPayload()['items']! as List).single
                  as Map<String, Object?>,
              'supplier': 'internal',
            },
          ],
        },
        {...orderTestDetailPayload(), 'totalClp': 1},
      ]) {
        port.response = payload;
        await expectLater(
          repository.loadOrder(
            shopSlug: orderTestShop,
            orderId: orderTestOrder,
          ),
          throwsA(_failure(CustomerOrderFailureKind.unexpected)),
        );
      }
    },
  );

  test('input invalido non raggiunge la porta', () async {
    await expectLater(
      repository.loadOrder(shopSlug: '../internal', orderId: orderTestOrder),
      throwsA(_failure(CustomerOrderFailureKind.invalid)),
    );
    await expectLater(
      repository.cancelOrder(
        shopSlug: orderTestShop,
        orderId: orderTestOrder,
        expectedStatusVersion: 0,
        idempotencyKey: orderTestKey,
      ),
      throwsA(_failure(CustomerOrderFailureKind.invalid)),
    );
    await expectLater(
      repository.listOrders(shopSlug: orderTestShop, limit: 51),
      throwsA(_failure(CustomerOrderFailureKind.invalid)),
    );
    expect(port.calls, 0);
  });

  test(
    'reorder usa prezzo e disponibilità correnti senza copiare lo storico',
    () async {
      port.response = _reorderPreviewPayload();

      final preview = await repository.previewReorder(orderTestOrder);

      expect(preview.items.first.currentPriceClp, 1500);
      expect(preview.items.first.historicalPriceClp, 1200);
      expect(
        preview.items.last.availability,
        CustomerReorderAvailability.unavailable,
      );
      expect(preview.items.last.allowedQuantity, 0);
      expect(port.function, 'customer_order_reorder_preview_v1');
    },
  );

  test('reorder apply riporta aggiunti e scartati ed è idempotente', () async {
    port.response = {
      'apiVersion': 'customer-reorder.v1',
      'status': 'ok',
      'idempotent': true,
      'orderId': orderTestOrder,
      'cartId': 'a1000000-0000-4000-8000-000000000001',
      'cartVersion': 8,
      'added': [
        {
          'orderItemId': 'a2000000-0000-4000-8000-000000000001',
          'publicationId': orderTestPublication,
          'name': 'Café público',
          'quantity': 2,
          'currentPriceClp': 1500,
          'reason': null,
        },
      ],
      'skipped': [
        {
          'orderItemId': 'a2000000-0000-4000-8000-000000000002',
          'publicationId': '50000000-0000-4000-8000-000000028102',
          'name': 'Producto oculto',
          'reason': 'hidden',
        },
      ],
      'serverTime': orderTestNow.toIso8601String(),
    };

    final result = await repository.applyReorder(
      orderId: orderTestOrder,
      idempotencyKey: orderTestKey,
    );

    expect(result.idempotent, isTrue);
    expect(result.added, hasLength(1));
    expect(result.skipped.single.reason, 'hidden');
    expect(port.parameters, {
      'p_order_id': orderTestOrder,
      'p_idempotency_key': orderTestKey,
    });
  });

  test('offline e timeout vengono classificati senza crash', () async {
    port.error = const SocketException('offline');
    await expectLater(
      repository.listOrders(shopSlug: orderTestShop),
      throwsA(_failure(CustomerOrderFailureKind.offline)),
    );

    final never = Completer<Object?>();
    final slowPort = _CompleterPort(never.future);
    final fastTimeout = SupabaseCustomerOrderRepository(
      port: slowPort,
      requestTimeout: const Duration(milliseconds: 1),
    );
    await expectLater(
      fastTimeout.listOrders(shopSlug: orderTestShop),
      throwsA(_failure(CustomerOrderFailureKind.timeout)),
    );
  });
}

Map<String, Object?> _deliveryDetailWirePayload({
  Map<String, Object?> addressMetadata = const {},
}) {
  // Wire shape from customer_order_detail_v1 after the real checkout V2
  // and five order status events, with deterministic synthetic identifiers.
  final payload = orderTestDetailPayload(
    status: 'out_for_delivery',
    version: 5,
    cancellationAllowed: false,
    idempotent: true,
  );
  final original = payload['fulfillment']! as Map<String, Object?>;
  final placed = DateTime.parse(payload['placedAt']! as String);
  const statuses = [
    'confirmed',
    'accepted',
    'preparing',
    'ready',
    'out_for_delivery',
  ];
  return {
    ...payload,
    'fulfillmentMode': 'delivery',
    'fulfillment': {
      'mode': 'delivery',
      'slot': original['slot'],
      'address': {
        'addressId': 'a3000000-0000-4000-8000-000000000001',
        'recipientName': 'Cliente sintetico',
        'addressLine1': 'Calle sintética 123',
        'commune': 'Santiago',
        'region': 'Metropolitana',
        'countryCode': 'CL',
        ...addressMetadata,
      },
      'deliveryZone': {
        'id': 'a4000000-0000-4000-8000-000000000001',
        'name': 'Zona sintética',
        'region': 'Metropolitana',
        'feeClp': 500,
      },
    },
    'subtotalClp': 1200,
    'deliveryFeeClp': 500,
    'totalClp': 1700,
    'items': [
      {
        'publicationId': orderTestPublication,
        'publicName': 'Café público',
        'quantity': 1,
        'unitPriceClp': 1200,
        'compareAtPriceClp': 1500,
        'lineTotalClp': 1200,
      },
    ],
    'timeline': [
      for (final (index, status) in statuses.indexed)
        {
          'eventVersion': index + 1,
          'status': status,
          'actorKind': index == 0 ? 'system' : 'admin',
          'createdAt': placed.add(Duration(seconds: index)).toIso8601String(),
        },
    ],
    'cancellation': {
      'enabled': false,
      'allowed': false,
      'deadline': orderTestNow
          .add(const Duration(minutes: 10))
          .toIso8601String(),
    },
  };
}

Map<String, Object?> _reorderPreviewPayload() => {
  'apiVersion': 'customer-reorder.v1',
  'status': 'ok',
  'orderId': orderTestOrder,
  'shopId': 'a0000000-0000-4000-8000-000000000001',
  'items': [
    {
      'orderItemId': 'a2000000-0000-4000-8000-000000000001',
      'publicationId': orderTestPublication,
      'name': 'Café público',
      'requestedQuantity': 2,
      'allowedQuantity': 2,
      'availability': 'available',
      'historicalPriceClp': 1200,
      'currentPriceClp': 1500,
      'currentCompareAtPriceClp': null,
      'currentPromotionName': null,
      'priceDifferenceClp': 300,
    },
    {
      'orderItemId': 'a2000000-0000-4000-8000-000000000002',
      'publicationId': '50000000-0000-4000-8000-000000028102',
      'name': 'Producto oculto',
      'requestedQuantity': 1,
      'allowedQuantity': 0,
      'availability': 'unavailable',
      'historicalPriceClp': 900,
      'currentPriceClp': null,
      'currentCompareAtPriceClp': null,
      'currentPromotionName': null,
      'priceDifferenceClp': null,
    },
  ],
  'serverTime': orderTestNow.toIso8601String(),
};

Matcher _failure(CustomerOrderFailureKind kind) =>
    isA<CustomerOrderRepositoryException>().having(
      (error) => error.kind,
      'kind',
      kind,
    );

final class _CompleterPort implements CustomerOrderPort {
  const _CompleterPort(this.result);

  final Future<Object?> result;

  @override
  Future<Object?> invoke(String function, Map<String, Object?> parameters) =>
      result;
}
