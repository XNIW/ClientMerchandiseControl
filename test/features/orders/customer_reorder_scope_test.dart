import 'dart:async';

import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_models.dart';
import 'package:client_merchandise_control/features/orders/domain/customer_order_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/customer_session_route_fixture.dart';
import 'customer_order_test_support.dart';

const _privatePreview = 'Riga privata riordino owner A';

void main() {
  const apply = ValueKey('customer-order-reorder-apply');
  for (final withdrawn in [false, true]) {
    testWidgets('riordino cambiato prima del consenso, ritirato=$withdrawn', (
      tester,
    ) async {
      final repository = _ReorderRepository();
      await openCustomerSessionRoute(
        tester,
        locale: const Locale('es', 'CL'),
        location: AppRoutes.orderLocation(orderTestOrder),
        orderRepository: repository,
      );
      await _openPreview(tester);
      if (!withdrawn) {
        // Conservare la densità reale, altrimenti anche gli inset fisici
        // dell'isola e dell'indicatore Home diventano pixel logici.
        tester.view.physicalSize =
            const Size(320, 568) * tester.view.devicePixelRatio;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _paint(tester);
      }
      repository.price = withdrawn ? null : 2490;
      await tester.tap(find.byKey(apply));
      if (withdrawn) {
        await tester.idle();
        await tester.tap(find.byKey(apply));
      }
      await _paint(tester);
      expect(repository.applyCalls, 0);
      expect(find.textContaining('Revisa los cambios'), findsOneWidget);
      if (withdrawn) {
        expect(
          tester.widget<FilledButton>(find.byKey(apply)).onPressed,
          isNull,
        );
      } else {
        expect(
          MediaQuery.sizeOf(tester.element(find.byKey(apply))),
          const Size(320, 568),
        );
        final newPrice = find.textContaining('2.490');
        await tester.ensureVisible(newPrice);
        await _paint(tester);
        expect(newPrice.hitTestable(), findsOneWidget);
        final historical = find.textContaining('Precio del pedido');
        await tester.ensureVisible(historical);
        await _paint(tester);
        expect(historical.hitTestable(), findsOneWidget);
        expect(find.byKey(apply).hitTestable(), findsOneWidget);
        await tester.tap(find.byKey(apply));
        await _paint(tester);
        expect(repository.applyCalls, 1);
        expect(find.textContaining('2.490'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('customer-order-reorder-open-cart')),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'revoca durante il controllo finale del riordino blocca la scrittura',
    (tester) async {
      final repository = _ReorderRepository();
      final rig = await openCustomerSessionRoute(
        tester,
        location: AppRoutes.orderLocation(orderTestOrder),
        orderRepository: repository,
      );
      await _openPreview(tester);
      repository.check = Completer<void>();
      await tester.tap(find.byKey(apply));
      await tester.tap(find.byKey(apply));
      await tester.pump();
      expect(repository.previewCalls, 2);
      rig.auth.expire();
      await tester.pump();
      repository.check!.complete();
      await _paint(tester);
      expect(repository.applyCalls, 0);
      expect(find.text(_privatePreview), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('stesso owner conserva preview e conferma riordino', (
    tester,
  ) async {
    final repository = _ReorderRepository();
    final rig = await openCustomerSessionRoute(
      tester,
      location: AppRoutes.orderLocation(orderTestOrder),
      orderRepository: repository,
    );
    await _openPreview(tester);
    rig.auth.signIn(routeFixtureOwnerA);
    await _paint(tester);
    expect(find.text(_privatePreview), findsOneWidget);
    expect(
      find.byKey(const ValueKey('customer-order-reorder-apply')).hitTestable(),
      findsOneWidget,
    );
    expect(repository.applyCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la revoca chiude la preview riordino già aperta', (
    tester,
  ) async {
    final repository = _ReorderRepository();
    final rig = await openCustomerSessionRoute(
      tester,
      location: AppRoutes.orderLocation(orderTestOrder),
      orderRepository: repository,
    );
    await _openPreview(tester);
    expect(find.text(_privatePreview), findsOneWidget);

    rig.auth.expire();
    await _paint(tester);

    expect(find.text(_privatePreview), findsNothing);
    expect(
      find.byKey(const ValueKey('customer-order-reorder-apply')),
      findsNothing,
    );
    expect(repository.applyCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('apply riordino tardivo A non pubblica la ricevuta per B', (
    tester,
  ) async {
    final repository = _ReorderRepository()..deferApply = true;
    final rig = await openCustomerSessionRoute(
      tester,
      location: AppRoutes.orderLocation(orderTestOrder),
      orderRepository: repository,
    );
    await _openPreview(tester);
    await tester.tap(
      find.byKey(const ValueKey('customer-order-reorder-apply')),
    );
    await tester.pump();
    expect(repository.applyCalls, 1);

    rig.auth.signIn(routeFixtureOwnerB);
    await tester.pump();
    repository.pendingApply.complete(_result());
    await _paint(tester);

    expect(find.text(_privatePreview), findsNothing);
    expect(
      find.byKey(const ValueKey('customer-order-reorder-open-cart')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening riordino A-B-A viene invalidato prima del primo paint', (
    tester,
  ) async {
    final repository = _ReorderRepository();
    final rig = await openCustomerSessionRoute(
      tester,
      location: AppRoutes.orderLocation(orderTestOrder),
      orderRepository: repository,
    );
    final action = find.byKey(const ValueKey('customer-order-reorder'));
    await tester.scrollUntilVisible(action, 300);
    await tester.ensureVisible(action);
    await _paint(tester);
    expect(action.hitTestable(), findsOneWidget);
    await tester.tap(action);
    await tester.idle();
    rig.auth.signIn(routeFixtureOwnerB);
    rig.auth.signIn(routeFixtureOwnerA);
    await tester.idle();
    await _paint(tester);

    expect(find.text(_privatePreview), findsNothing);
    expect(repository.applyCalls, 0);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openPreview(WidgetTester tester) async {
  final action = find.byKey(const ValueKey('customer-order-reorder'));
  await tester.scrollUntilVisible(action, 300);
  await tester.ensureVisible(action);
  await _paint(tester);
  expect(action.hitTestable(), findsOneWidget);
  await tester.tap(action);
  await _paint(tester);
}

CustomerReorderResult _result({int price = 1200}) => CustomerReorderResult(
  orderId: orderTestOrder,
  cartId: '86000000-0000-4000-8000-000000000001',
  cartVersion: 2,
  added: [
    CustomerReorderAppliedLine(
      orderItemId: '85000000-0000-4000-8000-000000000001',
      publicationId: orderTestPublication,
      name: _privatePreview,
      quantity: 1,
      currentPriceClp: price,
      reason: null,
    ),
  ],
  skipped: const [],
  idempotent: false,
  serverTime: orderTestNow,
);

final class _ReorderRepository implements CustomerOrderRepository {
  final _delegate = FakeCustomerOrderRepository();
  final pendingApply = Completer<CustomerReorderResult>();
  var deferApply = false;
  var applyCalls = 0;
  var previewCalls = 0;
  int? price = 1200;
  Completer<void>? check;

  @override
  Future<CustomerOrderPage> listOrders({
    required String shopSlug,
    CustomerOrderCursor? cursor,
    int limit = 20,
  }) => _delegate.listOrders(shopSlug: shopSlug, cursor: cursor, limit: limit);
  @override
  Future<CustomerOrderDetail> loadOrder({
    required String shopSlug,
    required String orderId,
  }) async => orderTestDetail(
    status: CustomerOrderStatus.cancelled,
    cancellationAllowed: false,
  );
  @override
  Future<CustomerOrderDetail> cancelOrder({
    required String shopSlug,
    required String orderId,
    required int expectedStatusVersion,
    required String idempotencyKey,
  }) => _delegate.cancelOrder(
    shopSlug: shopSlug,
    orderId: orderId,
    expectedStatusVersion: expectedStatusVersion,
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<CustomerReorderPreview> previewReorder(String orderId) async {
    previewCalls++;
    if (check != null) await check!.future;
    return CustomerReorderPreview(
      orderId: orderId,
      shopId: '20000000-0000-4000-8000-000000000001',
      items: [
        CustomerReorderItem(
          orderItemId: '85000000-0000-4000-8000-000000000001',
          publicationId: orderTestPublication,
          name: _privatePreview,
          requestedQuantity: 1,
          allowedQuantity: price == null ? 0 : 1,
          availability: price == null
              ? CustomerReorderAvailability.unavailable
              : CustomerReorderAvailability.available,
          historicalPriceClp: 1100,
          currentPriceClp: price,
          currentCompareAtPriceClp: null,
          currentPromotionName: null,
          priceDifferenceClp: price == null ? null : price! - 1100,
        ),
      ],
      serverTime: orderTestNow.add(Duration(seconds: previewCalls)),
    );
  }

  @override
  Future<CustomerReorderResult> applyReorder({
    required String orderId,
    required String idempotencyKey,
  }) async {
    applyCalls++;
    return deferApply ? pendingApply.future : _result(price: price!);
  }
}

Future<void> _paint(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump();
}
