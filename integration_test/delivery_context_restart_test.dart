import 'dart:io';
import 'package:client_merchandise_control/app/router/app_router.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_controller.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/customer_notifications/application/customer_notification_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_controller.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/data/shared_preferences_delivery_context_cache.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_cache.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_models.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_repository.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/features/cart/cart_mutation_fixture.dart';
import '../test/features/checkout/checkout_test_support.dart';
import '../test/support/commerce_surface_fixtures.dart';
import '../test/support/customer_session_route_fixture.dart';
import '../test/support/storefront_surface_fixtures.dart';

const _shop = 'storefront-test';
const _run = String.fromEnvironment('CMC_DELIVERY_RUN_ID');
const _phase = String.fromEnvironment('CMC_DELIVERY_PHASE');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('R03/R25 revoca, rimozione fallita e riavvio • $_phase', (
    tester,
  ) async {
    expect(_run, matches(RegExp(r'^[a-f0-9]{32}$')));
    expect(_phase, isIn(['seed', 'recover']));
    const seed = _phase == 'seed';
    final cache = _Disk();
    final prefs = SharedPreferencesAsync();
    const marker = 'task054.delivery.$_run';
    if (seed) {
      expect(await prefs.getInt(marker), isNull);
      expect(await cache.previous(), isNull);
    } else {
      final previousPid = await prefs.getInt(marker);
      expect(previousPid, isNotNull);
      expect(previousPid, isNot(pid));
      expect((await cache.previous())?.pickupPointId, checkoutTestPoint);
    }
    final fixture = Task054VisualFixtures();
    final delivery = _Service()
      ..failure = seed ? null : DeliveryContextFailureKind.offline;
    final rpc = Task054StorefrontRpcFixture(Task054StorefrontState.empty);
    final session = await openCustomerSessionRoute(
      tester,
      location: AppRoutes.homeLocation,
      locale: const Locale('es', 'CL'),
      overrides: [
        backendReadinessRepositoryProvider.overrideWithValue(
          const Task054ReadyRepository(),
        ),
        storefrontRpcInvokerProvider.overrideWithValue(rpc.call),
        customerNotificationRepositoryProvider.overrideWithValue(fixture.inbox),
        customerNotificationCacheProvider.overrideWithValue(
          fixture.notificationCache,
        ),
        customerCartRepositoryProvider.overrideWithValue(
          Remote([])..current = snapshot(quantity: 1),
        ),
        guestCartStoreProvider.overrideWithValue(Guest()),
        checkoutDraftStoreProvider.overrideWithValue(
          MemoryCheckoutDraftStore(),
        ),
        checkoutRepositoryProvider.overrideWithValue(fixture.checkout),
        checkoutClockProvider.overrideWithValue(() => checkoutTestNow),
        deliveryContextRepositoryProvider.overrideWithValue(delivery),
        deliveryContextCacheProvider.overrideWithValue(cache),
      ],
    );
    final c = session.container;
    final controller = c.read(deliveryContextControllerProvider.notifier);
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('home-store-context'));
    final l10n = AppLocalizations.of(tester.element(card));
    void absent() {
      expect(find.textContaining('Tienda Centro'), findsNothing);
      expect(c.read(cartDeliveryContextStateProvider).context, isNull);
      expect(c.read(checkoutDeliveryContextStateProvider).context, isNull);
    }

    if (seed) {
      expect(find.text('Tienda Centro'), findsOneWidget);
      expect(cache.writes, 1);
      expect(cache.writeFailure, isNull);
      expect(cache.scoped, isTrue);
      expect((await cache.previous())?.pickupPointId, checkoutTestPoint);
      delivery.failure = DeliveryContextFailureKind.offline;
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Tienda Centro'), findsOneWidget);
      expect(c.read(deliveryContextControllerProvider).isFromCache, isTrue);
      delivery.failure = DeliveryContextFailureKind.unauthorized;
      await controller.refresh();
      await tester.pumpAndSettle();
      expect(cache.failed, greaterThan(0));
      expect((await cache.previous())?.pickupPointId, checkoutTestPoint);
      absent();
      expect(await prefs.getInt(marker), isNull);
      await prefs.setInt(marker, pid);
      return;
    }
    absent();
    expect(
      c.read(deliveryContextControllerProvider).failure,
      DeliveryContextFailureKind.offline,
    );
    await tester.tap(find.byKey(const ValueKey('nav-cart')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.cartChooseDelivery), findsOneWidget);
    absent();
    final router = c.read(appRouterProvider);
    router.go(AppRoutes.checkoutLocation);
    await tester.pumpAndSettle();
    absent();
    final checkout = c.read(checkoutControllerProvider);
    expect(checkout.selection.pickupPointId, isNull);
    expect(checkout.deliveryContext, isNull);
    router.go(AppRoutes.homeLocation);
    await tester.pumpAndSettle();
    absent();
    delivery.failure = null;
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.deliveryContextRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.deliveryContextCurrent), findsOneWidget);
    expect(
      c.read(cartDeliveryContextStateProvider).context?.pickupPointId,
      checkoutTestPoint,
    );
    expect(
      c.read(checkoutDeliveryContextStateProvider).context?.pickupPointId,
      checkoutTestPoint,
    );
    await cache.disk.remove(ownerSubjectId: cache.owner, shopSlug: _shop);
    await prefs.remove(marker);
    expect(await cache.previous(), isNull);
    expect(await prefs.getInt(marker), isNull);
  });
}

final class _Disk implements DeliveryContextCacheStore {
  final disk = SharedPreferencesDeliveryContextCache();
  final owner = 'task054-$_run';
  int failed = 0;
  int writes = 0;
  Object? writeFailure;
  bool scoped = false;
  Future<CustomerDeliveryContext?> previous() =>
      disk.read(ownerSubjectId: owner, shopSlug: _shop);
  @override
  Future<CustomerDeliveryContext?> read({
    required String ownerSubjectId,
    required String shopSlug,
  }) async {
    scoped = ownerSubjectId == routeFixtureOwnerA;
    if (shopSlug != _shop) throw StateError("negozio");
    final stored = await previous();
    return stored == null
        ? null
        : checkoutTestPickupContext(owner: ownerSubjectId);
  }

  @override
  Future<void> write({
    required String ownerSubjectId,
    required CustomerDeliveryContext context,
  }) async {
    writes++;
    try {
      scoped = ownerSubjectId == routeFixtureOwnerA;
      await disk.write(ownerSubjectId: owner, context: context);
    } catch (error) {
      writeFailure = error;
      rethrow;
    }
  }

  @override
  Future<void> remove({
    required String ownerSubjectId,
    required String shopSlug,
  }) async {
    failed++;
    throw StateError('guasto locale di prova');
  }
}

final class _Service implements DeliveryContextRepository {
  DeliveryContextFailureKind? failure;
  @override
  Future<CustomerDeliveryContext?> read({required String shopSlug}) async {
    if (failure case final error?) {
      throw DeliveryContextRepositoryException(error);
    }
    return checkoutTestPickupContext(owner: routeFixtureOwnerA);
  }

  @override
  Future<CustomerDeliveryContext> preview({
    required String shopSlug,
    required CustomerDeliveryMode mode,
    String? addressId,
    String? pickupPointId,
    String? commune,
  }) => throw StateError('anteprima non prevista');
  @override
  Future<CustomerDeliveryContext> select({
    required String shopSlug,
    required CustomerDeliveryMode mode,
    required int expectedVersion,
    String? addressId,
    String? pickupPointId,
  }) => throw StateError('selezione non prevista');
}
