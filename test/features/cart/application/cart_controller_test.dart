import 'dart:async';
import 'dart:io';
import 'package:client_merchandise_control/features/cart/presentation/add_to_cart_button.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:client_merchandise_control/features/cart/data/drift_guest_cart_store.dart';
import 'package:client_merchandise_control/features/storefront/cache/storefront_cache_database.dart';
import 'package:drift/native.dart';

import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/observability/observability_event.dart';
import 'package:client_merchandise_control/core/observability/observability_port.dart';
import 'package:client_merchandise_control/core/observability/observability_providers.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/cart/application/cart_controller.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/cart/application/cart_state.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_action_result.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_failure.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_models.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_repository.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/reservations/application/reservation_hold_providers.dart';
import 'package:client_merchandise_control/features/reservations/domain/reservation_hold_models.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../reservations/reservation_hold_test_support.dart';
import '../../../support/collecting_observability.dart';

const _publicationId = '50000000-0000-4000-8000-000000000001';
const _rejectedId = '50000000-0000-4000-8000-000000000002';

final _identityProvider = StateProvider<AuthenticatedCustomer?>((ref) => null);
final _cartShopProvider = StateProvider<String>((ref) => 'storefront-test');

void main() {
  const shop = 'storefront-test';
  const clientB = '10000000-0000-4000-8000-000000000002';
  const key1 = '60000000-0000-4000-8000-000000000001';
  const key2 = '60000000-0000-4000-8000-000000000002';
  final a = _identity().subjectId;
  testWidgets('R08 99 unità rifiutate non bloccano il nuovo acquisto', (
    tester,
  ) async {
    final first = await tester.runAsync(() async {
      final db = StorefrontCacheDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = DriftGuestCartStore(db);
      await store.setProduct(shopSlug: shop, product: _product(), quantity: 99);
      await store.beginMerge(
        owner: a,
        shopSlug: shop,
        expectedVersion: 4,
        newKey: () => key1,
      );
      await store.finishMerge(
        owner: a,
        shopSlug: shop,
        key: key1,
        rejected: {_publicationId},
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
      );
      final cont = _container(
        guest: store,
        remote: remote,
        identity: _identity(),
        keyFactory: () => key2,
      );
      addTearDown(cont.dispose);
      final aa = await _waitFor(
        cont,
        (st) => st.status == CartViewStatus.ready,
      );
      expect(aa.snapshot!.unavailableItemCount, 1);
      return cont;
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: first!,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AddToCartButton(product: _product())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final btn = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(btn.onPressed, isNotNull);
  });
  test('R08 i rifiuti di sessioni diverse non bloccano il replay', () async {
    final db = StorefrontCacheDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftGuestCartStore(db);
    final ids = <String>{};
    for (var i = 1; i <= customerCartMaximumLines; i++) {
      final id = '30000000-0000-4000-8000-${i.toString().padLeft(12, "0")}';
      ids.add(id);
      await store.setProduct(
        shopSlug: shop,
        product: _product(publicationId: id),
        quantity: 1,
      );
    }
    await store.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 4,
      newKey: () => key1,
    );
    await store.finishMerge(owner: a, shopSlug: shop, key: key1, rejected: ids);
    await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
    await store.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 5,
      newKey: () => key2,
    );
    final shown = await store.finishMerge(
      owner: a,
      shopSlug: shop,
      key: key2,
      rejected: {_publicationId},
    );
    expect(shown.items, hasLength(customerCartMaximumLines));
    final more = await store.retainedItems(
      owner: a,
      shopSlug: shop,
      remove: {shown.items.first.publicationId},
    );
    expect(more, hasLength(customerCartMaximumLines));
    expect(more.map((row) => row.publicationId), contains(_publicationId));
    final still = await store.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 6,
      newKey: () => key1,
    );
    expect(still, isNull);
  });
  test(
    'R08 login offline non trasforma il carrello ospite in righe account',
    () async {
      final guest = _FakeGuestStore(
        snapshot: _snapshot(
          source: CartSource.guest,
          items: [_line(_publicationId, isGuest: true).copyWith(quantity: 2)],
        ),
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        readOutcomes: [const CartRepositoryException(CartFailureKind.offline)],
        mergeOutcomes: [
          CartRemoteResponse(
            status: CartRemoteStatus.merged,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId).copyWith(quantity: 2)],
            ),
          ),
        ],
      );
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      final failed = await _waitFor(
        container,
        (state) => state.failureKind == CartFailureKind.offline,
      );
      expect(failed.snapshot, isNull);
      expect(guest.snapshot.totalQuantity, 2);
      expect(remote.mergeCalls, 0);
      await container.read(cartControllerProvider.notifier).retry();
      expect(remote.mergeCalls, 1);
      expect(remote.mutationRequests, isEmpty);
      expect(
        container
            .read(cartControllerProvider)
            .snapshot!
            .orderedQuantity(_publicationId),
        2,
      );
      expect(guest.snapshot.isEmpty, isTrue);
    },
  );

  test('R08 la riaggiunta usa la quantità account', () async {
    final db = StorefrontCacheDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftGuestCartStore(db);
    await store.setProduct(shopSlug: shop, product: _product(), quantity: 3);
    await store.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 4,
      newKey: () => key1,
    );
    await store.finishMerge(
      owner: a,
      shopSlug: shop,
      key: key1,
      rejected: {_publicationId},
    );
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      ),
      mutationOutcomes: [
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [_line(_publicationId)],
          ),
        ),
      ],
    );
    final first = _container(
      guest: store,
      remote: remote,
      identity: _identity(),
      keyFactory: () => key2,
    );
    addTearDown(first.dispose);
    final aa = await _waitFor(first, (st) => st.status == CartViewStatus.ready);
    expect(aa.snapshot!.unavailableItemCount, 1);
    final controller = first.read(cartControllerProvider.notifier);
    await controller.adjustQuantity(_publicationId, -1);
    expect(remote.mutationRequests, isEmpty);
    await controller.setQuantity(_publicationId, 2);
    expect(remote.mutationRequests, isEmpty);
    await controller.addProduct(_product());
    expect(remote.mutationRequests.single.quantity, 1);
  });
  for (final clear in [true, false]) {
    test('R08 rimozione definitiva del rifiuto con clear=$clear', () async {
      final db = StorefrontCacheDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = DriftGuestCartStore(db);
      await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
      await store.setProduct(
        shopSlug: shop,
        product: _product(publicationId: _rejectedId),
        quantity: 3,
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mergeOutcomes: [
          CartRemoteResponse(
            status: CartRemoteStatus.partial,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId)],
            ),
            rejectedPublicationIds: [_rejectedId],
          ),
          CartRemoteResponse(
            status: CartRemoteStatus.merged,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 7,
              items: [if (!clear) _line(_publicationId), _line(_rejectedId)],
            ),
          ),
        ],
      );
      final first = _container(
        guest: store,
        remote: remote,
        identity: _identity(),
      );
      addTearDown(first.dispose);
      final aa = await _waitFor(
        first,
        (st) => st.notice == CartNoticeKind.partialMerge,
      );
      expect(aa.snapshot!.items.length, 2);

      final remaining = clear ? <CartLine>[] : [_line(_publicationId)];
      remote.mutationOutcomes.add(
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 6,
            items: remaining,
          ),
        ),
      );
      if (clear) {
        await first.read(cartControllerProvider.notifier).clear();
      } else {
        await first.read(cartControllerProvider.notifier).remove(_rejectedId);
      }
      final after = first.read(cartControllerProvider);
      expect(
        after.snapshot!.items.where((x) => x.publicationId == _rejectedId),
        isEmpty,
      );
      await first.read(cartControllerProvider.notifier).refresh();
      final count = first
          .read(cartControllerProvider)
          .snapshot!
          .items
          .where((x) => x.publicationId == _rejectedId)
          .length;
      expect(count, 0);
      expect(remote.mutationRequests, hasLength(clear ? 1 : 0));
      expect(remote.mergeCalls, 1);
    });
  }
  test('R08 migrazione 4 → 5 conserva carrello, journal e conflitto', () async {
    final dir = await Directory.systemTemp.createTemp('guest-ack-');
    addTearDown(() => dir.delete(recursive: true));
    StorefrontCacheDatabase open() =>
        StorefrontCacheDatabase(NativeDatabase(File('${dir.path}/cart.db')));
    final db = open();
    final store = DriftGuestCartStore(db);
    await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
    await db.customStatement('DROP TABLE guest_merge_journal');
    await db.customStatement('PRAGMA user_version=4');
    await db.close();
    final next = open();
    addTearDown(next.close);
    final disk = DriftGuestCartStore(next);
    expect((await disk.read(shopSlug: shop)).totalQuantity, 2);
    final begin = await disk.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 4,
      newKey: () => key1,
    );
    expect(begin!.items.single.quantity, 2);
    final retry = await disk.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 5,
      newKey: () => key2,
      replaceConflict: key1,
    );
    expect(retry!.expectedVersion, 5);
    expect(retry.idempotencyKey, key2);
    await expectLater(
      disk.finishMerge(owner: a, shopSlug: shop, key: key1, rejected: {}),
      throwsA(isA<CartRepositoryException>()),
    );
    await disk.finishMerge(owner: a, shopSlug: shop, key: key2, rejected: {});
    expect(
      await disk.beginMerge(
        owner: a,
        shopSlug: shop,
        expectedVersion: 6,
        newKey: () => key1,
      ),
      isNull,
    );
  });
  test('R08 journal corrotto preservato e isolato da B', () async {
    final db = StorefrontCacheDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftGuestCartStore(db);
    await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
    await store.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 4,
      newKey: () => key1,
    );
    await db.customStatement("update guest_merge_journal set items='['");
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      ),
    );
    final first = _container(
      guest: store,
      remote: remote,
      identity: _identity(),
    );
    addTearDown(first.dispose);
    final aa = await _waitFor(
      first,
      (st) => st.status != CartViewStatus.loading,
    );
    expect(aa.status, CartViewStatus.failure);
    final second = _container(
      guest: store,
      remote: remote,
      identity: _identity(subjectId: clientB),
      keyFactory: () => key2,
    );
    addTearDown(second.dispose);
    final bb = await _waitFor(
      second,
      (st) => st.status == CartViewStatus.ready,
    );
    expect(remote.mergeCalls, 0);
    expect(bb.snapshot!.items, isEmpty);
    expect(
      (await db.customSelect('select * from guest_merge_journal').get()).length,
      1,
    );
  });
  test(
    'R08 merge concorrenti, un solo destinatario, rifiuto estraneo senza effetti',
    () async {
      final db = StorefrontCacheDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = DriftGuestCartStore(db);
      await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
      final attempts = await Future.wait([
        store.beginMerge(
          owner: a,
          shopSlug: shop,
          expectedVersion: 4,
          newKey: () => key1,
        ),
        store.beginMerge(
          owner: clientB,
          shopSlug: shop,
          expectedVersion: 4,
          newKey: () => key2,
        ),
      ]);
      expect(attempts.first, isNotNull);
      expect(attempts.last, isNull);
      await expectLater(
        store.finishMerge(
          owner: a,
          shopSlug: shop,
          key: key1,
          rejected: {_rejectedId},
        ),
        throwsA(isA<CartRepositoryException>()),
      );
      expect(
        (await store.beginMerge(
          owner: a,
          shopSlug: shop,
          expectedVersion: 5,
          newKey: () => key2,
        ))!.idempotencyKey,
        key1,
      );
      expect(
        await store.beginMerge(
          owner: clientB,
          shopSlug: shop,
          expectedVersion: 5,
          newKey: () => key2,
        ),
        isNull,
      );
    },
  );
  test('R08 riga rifiutata di A non trasferita a B', () async {
    final db = StorefrontCacheDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftGuestCartStore(db);
    await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
    await store.setProduct(
      shopSlug: shop,
      product: _product(publicationId: _rejectedId),
      quantity: 3,
    );
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      ),
      mergeOutcomes: [
        CartRemoteResponse(
          status: CartRemoteStatus.partial,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [_line(_publicationId)],
          ),
          rejectedPublicationIds: [_rejectedId],
        ),
        CartRemoteResponse(
          status: CartRemoteStatus.merged,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [_line(_rejectedId)],
          ),
        ),
      ],
    );
    final first = _container(
      guest: store,
      remote: remote,
      identity: _identity(),
    );
    addTearDown(first.dispose);
    final aa = await _waitFor(
      first,
      (st) => st.notice == CartNoticeKind.partialMerge,
    );
    expect(aa.snapshot!.items.length, 2);
    final second = _container(
      guest: store,
      remote: remote,
      identity: _identity(subjectId: clientB),
      keyFactory: () => key2,
    );
    addTearDown(second.dispose);
    final bb = await _waitFor(
      second,
      (st) => st.status == CartViewStatus.ready,
    );
    expect(remote.mergeCalls, 1);
    expect(bb.snapshot!.items, isEmpty);
  });
  test('R08 recupero A elabora separatamente le nuove righe ospite', () async {
    final db = StorefrontCacheDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftGuestCartStore(db);
    await store.setProduct(shopSlug: shop, product: _product(), quantity: 2);
    await store.beginMerge(
      owner: a,
      shopSlug: shop,
      expectedVersion: 4,
      newKey: () => key1,
    );
    await store.setProduct(
      shopSlug: shop,
      product: _product(publicationId: _rejectedId),
      quantity: 3,
    );
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 5,
          items: [_line(_publicationId)],
        ),
      ),
      mergeOutcomes: [
        CartRemoteResponse(
          status: CartRemoteStatus.merged,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            idempotent: true,
            items: [_line(_publicationId)],
          ),
        ),
        CartRemoteResponse(
          status: CartRemoteStatus.merged,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 6,
            items: [_line(_publicationId), _line(_rejectedId)],
          ),
        ),
      ],
    );
    final first = _container(
      guest: store,
      remote: remote,
      identity: _identity(),
      keyFactory: () => key2,
    );
    addTearDown(first.dispose);
    final aa = await _waitFor(first, (st) => st.status == CartViewStatus.ready);
    expect(aa.snapshot!.unavailableItemCount, 0);
    expect(remote.mergeCalls, 2);
  });

  test(
    'R08 riavvio dopo ACK perso isola B e conserva la chiave e la versione di A',
    () async {
      final dir = await Directory.systemTemp.createTemp('guest-ack-');
      addTearDown(() => dir.delete(recursive: true));
      StorefrontCacheDatabase open() =>
          StorefrontCacheDatabase(NativeDatabase(File('${dir.path}/cart.db')));
      final db = open();
      final store = DriftGuestCartStore(db);
      await store.setProduct(
        shopSlug: 'storefront-test',
        product: _product(),
        quantity: 2,
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mergeOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          CartRemoteResponse(
            status: CartRemoteStatus.merged,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              idempotent: true,
              items: [_line(_publicationId)],
            ),
          ),
        ],
      );
      final first = _container(
        guest: store,
        remote: remote,
        identity: _identity(),
      );
      await _waitFor(
        first,
        (state) => state.failureKind == CartFailureKind.timeout,
      );
      first.dispose();
      await db.close();
      final reopened = open();
      addTearDown(reopened.close);
      final disk = DriftGuestCartStore(reopened);
      final second = _container(
        guest: disk,
        remote: remote,
        identity: _identity(subjectId: '10000000-0000-4000-8000-000000000002'),
      );
      addTearDown(second.dispose);
      await _waitFor(second, (state) => state.status != CartViewStatus.loading);
      expect(remote.mergeCalls, 1);
      expect(second.read(cartControllerProvider).snapshot!.items, isEmpty);
      remote.readResponse = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 6),
      );
      final third = _container(
        guest: disk,
        remote: remote,
        identity: _identity(),
        keyFactory: () => '60000000-0000-4000-8000-000000000002',
      );
      addTearDown(third.dispose);
      final recovered = await _waitFor(
        third,
        (state) => state.status != CartViewStatus.loading,
      );
      expect(recovered.snapshot!.items, isEmpty);
      expect(recovered.snapshot!.version, 6);
      expect(remote.mergeVersions, [4, 4]);
      expect(remote.mergeKeys.toSet(), hasLength(1));
      await third.read(cartControllerProvider.notifier).refresh();
      expect(remote.mergeCalls, 2);
    },
  );

  test('refresh checkout conserva add diverso ammesso nella coda', () async {
    final firstAck = Completer<CartRemoteResponse>();
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      ),
      mutationOutcomes: [
        firstAck.future,
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 6,
            items: [_line(_publicationId), _line(_rejectedId)],
          ),
        ),
      ],
    );
    var nextKey = 1;
    final container = _container(
      guest: _FakeGuestStore(),
      remote: remote,
      identity: _identity(),
      keyFactory: () =>
          '60000000-0000-4000-8000-${(nextKey++).toString().padLeft(12, '0')}',
    );
    final operations = <Future<void>>[];
    _registerQueueCleanup(container, operations, [firstAck]);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);
    final controller = container.read(cartControllerProvider.notifier);
    final first = controller.addProduct(_product());
    operations.add(first.then<void>((_) {}));
    await _flushUntil(() => remote.mutationRequests.length == 1);
    final refresh = container.read(checkoutCartRefreshProvider)();
    operations.add(refresh);
    final second = controller.addProduct(_product(publicationId: _rejectedId));
    operations.add(second.then<void>((_) {}));
    firstAck.complete(
      CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 5,
          items: [_line(_publicationId)],
        ),
      ),
    );
    await first;
    await refresh;
    final result = await second;

    expect(result.outcome, CartActionOutcome.accountConfirmed);
    expect(controller.isCurrentActionResult(result), isTrue);
    expect(remote.mutationRequests, hasLength(2));
    expect(remote.mutationRequests.last.publicationId, _rejectedId);
    expect(remote.mutationRequests.last.expectedVersion, 5);
    expect(remote.mutationRequests.last.quantity, 1);
    expect(
      remote.mutationRequests.map((request) => request.idempotencyKey).toSet(),
      hasLength(2),
    );
    expect(container.read(cartControllerProvider).snapshot?.version, 6);
    expect(container.read(cartControllerProvider).snapshot?.totalQuantity, 2);
  });

  for (final remove in [false, true]) {
    test(
      'refresh conserva ${remove ? 'remove' : 'quantity'} ammesso in coda',
      () async {
        final firstAck = Completer<CartRemoteResponse>();
        final remote = _FakeRemoteRepository(
          readResponse: CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 4,
              items: [_line(_rejectedId)],
            ),
          ),
          mutationOutcomes: [
            firstAck.future,
            CartRemoteResponse(
              status: CartRemoteStatus.ok,
              snapshot: _snapshot(
                source: CartSource.account,
                version: 6,
                items: [
                  _line(_publicationId),
                  if (!remove) _line(_rejectedId).copyWith(quantity: 3),
                ],
              ),
            ),
          ],
        );
        final container = _container(
          guest: _FakeGuestStore(),
          remote: remote,
          identity: _identity(),
        );
        final operations = <Future<void>>[];
        _registerQueueCleanup(container, operations, [firstAck]);
        await _waitFor(
          container,
          (state) => state.status == CartViewStatus.ready,
        );
        final controller = container.read(cartControllerProvider.notifier);
        final first = controller.addProduct(_product());
        operations.add(first.then<void>((_) {}));
        await _flushUntil(() => remote.mutationRequests.length == 1);
        final refresh = container.read(checkoutCartRefreshProvider)();
        operations.add(refresh);
        final queued = remove
            ? controller.remove(_rejectedId)
            : controller.setQuantity(_rejectedId, 3);
        operations.add(queued);
        firstAck.complete(
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId), _line(_rejectedId)],
            ),
          ),
        );
        await first;
        await refresh;
        await queued;

        expect(remote.mutationRequests, hasLength(2));
        expect(remote.mutationRequests.last.publicationId, _rejectedId);
        expect(remote.mutationRequests.last.expectedVersion, 5);
        expect(
          remote.mutationRequests.last.operation,
          remove ? CartMutationOperation.remove : CartMutationOperation.set,
        );
        expect(remote.mutationRequests.last.quantity, remove ? isNull : 3);
        final snapshot = container.read(cartControllerProvider).snapshot!;
        expect(snapshot.version, 6);
        final remaining = snapshot.items.where(
          (item) => item.publicationId == _rejectedId,
        );
        if (remove) {
          expect(remaining, isEmpty);
        } else {
          expect(remaining.single.quantity, 3);
        }
      },
    );
  }

  test('refresh non riapre il doppio tap di un add ancora accodato', () async {
    final firstAck = Completer<CartRemoteResponse>();
    final refreshRead = Completer<CartRemoteResponse>();
    final initial = CartRemoteResponse(
      status: CartRemoteStatus.ok,
      snapshot: _snapshot(source: CartSource.account, version: 4),
    );
    final afterFirst = CartRemoteResponse(
      status: CartRemoteStatus.ok,
      snapshot: _snapshot(
        source: CartSource.account,
        version: 5,
        items: [_line(_publicationId)],
      ),
    );
    final remote = _FakeRemoteRepository(
      readResponse: initial,
      readOutcomes: [initial, refreshRead.future],
      mutationOutcomes: [
        firstAck.future,
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 6,
            items: [_line(_publicationId), _line(_rejectedId)],
          ),
        ),
      ],
    );
    final container = _container(
      guest: _FakeGuestStore(),
      remote: remote,
      identity: _identity(),
    );
    final operations = <Future<void>>[];
    _registerQueueCleanup(container, operations, [firstAck, refreshRead]);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);
    final controller = container.read(cartControllerProvider.notifier);
    final first = controller.addProduct(_product());
    operations.add(first.then<void>((_) {}));
    await _flushUntil(() => remote.mutationRequests.length == 1);
    final refresh = container.read(checkoutCartRefreshProvider)();
    operations.add(refresh);
    final queued = controller.addProduct(_product(publicationId: _rejectedId));
    operations.add(queued.then<void>((_) {}));
    firstAck.complete(afterFirst);
    await _flushUntil(() => remote.readCalls == 2);
    final duplicate = controller.addProduct(
      _product(publicationId: _rejectedId),
    );
    operations.add(duplicate.then<void>((_) {}));
    refreshRead.complete(afterFirst);
    await first;
    await refresh;
    final result = await queued;
    final duplicateResult = await duplicate;

    expect(result.outcome, CartActionOutcome.accountConfirmed);
    expect(controller.isCurrentActionResult(result), isTrue);
    expect(duplicateResult.outcome, CartActionOutcome.ignored);
    expect(remote.mutationRequests, hasLength(2));
    expect(remote.mutationRequests.last.publicationId, _rejectedId);
    expect(remote.mutationRequests.last.quantity, 1);
  });

  for (final changeShop in [false, true]) {
    test(
      'add in coda non attraversa ${changeShop ? 'shop' : 'owner'} A-B-A',
      () async {
        final firstAck = Completer<CartRemoteResponse>();
        final remote = _FakeRemoteRepository(
          readResponse: CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(source: CartSource.account, version: 4),
          ),
          mutationOutcomes: [firstAck.future],
        );
        final container = _container(
          guest: _FakeGuestStore(),
          remote: remote,
          identity: _identity(),
        );
        final operations = <Future<void>>[];
        _registerQueueCleanup(container, operations, [firstAck]);
        await _waitFor(
          container,
          (state) => state.status == CartViewStatus.ready,
        );
        final controller = container.read(cartControllerProvider.notifier);
        final first = controller.addProduct(_product());
        operations.add(first.then<void>((_) {}));
        await _flushUntil(() => remote.mutationRequests.length == 1);
        final queued = controller.addProduct(
          _product(publicationId: _rejectedId),
        );
        operations.add(queued.then<void>((_) {}));
        if (changeShop) {
          container.read(_cartShopProvider.notifier).state = 'storefront-other';
        } else {
          container.read(_identityProvider.notifier).state = _identity(
            subjectId: '10000000-0000-4000-8000-000000000002',
          );
        }
        container.read(cartControllerProvider);
        if (changeShop) {
          container.read(_cartShopProvider.notifier).state = 'storefront-test';
        } else {
          container.read(_identityProvider.notifier).state = _identity();
        }
        container.read(cartControllerProvider);
        firstAck.complete(
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId)],
            ),
          ),
        );
        await first;
        expect((await queued).outcome, CartActionOutcome.contextChanged);
        expect(remote.mutationRequests, hasLength(1));
      },
    );
  }

  test('telemetry add-to-cart non espone prodotto o publication id', () async {
    final observability = CollectingObservabilityPort();
    final container = _container(
      guest: _FakeGuestStore(),
      observability: observability,
    );
    addTearDown(container.dispose);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);

    await container
        .read(cartControllerProvider.notifier)
        .addProduct(_product());

    final event = observability.events.singleWhere(
      (candidate) => candidate.name == ObservabilityEventName.addToCartOutcome,
    );
    expect(event.attributes, {
      'outcome': ObservabilityOutcome.success.name,
      'quantity': QuantityBucket.one.name,
    });
    final payload = event.toSafeMap(environment: 'staging').toString();
    expect(payload, isNot(contains(_publicationId)));
    expect(payload, isNot(contains(_product().name)));
  });

  test(
    'dispose durante add non espone ref né propaga errori telemetry',
    () async {
      final barrier = Completer<CustomerCartSnapshot>();
      final guest = _FakeGuestStore(setProductBarrier: barrier);
      final container = _container(
        guest: guest,
        observability: ThrowingObservabilityPort(),
      );
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );

      final operation = container
          .read(cartControllerProvider.notifier)
          .addProduct(_product());
      await Future<void>.delayed(Duration.zero);
      expect(guest.setProductCalls, 1);
      container.dispose();
      barrier.complete(
        _snapshot(
          source: CartSource.guest,
          items: [_line(_publicationId, isGuest: true)],
        ),
      );

      await expectLater(operation, completes);
    },
  );

  test('guest add persiste localmente e sopravvive al lifecycle', () async {
    final guest = _FakeGuestStore();
    var container = _container(guest: guest);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);

    await container
        .read(cartControllerProvider.notifier)
        .addProduct(_product());
    expect(container.read(cartControllerProvider).snapshot?.totalQuantity, 1);
    expect(guest.setProductCalls, 1);
    container.dispose();

    container = _container(guest: guest);
    addTearDown(container.dispose);
    await _waitFor(container, (state) => state.snapshot?.totalQuantity == 1);
    expect(
      container.read(cartControllerProvider).snapshot?.source,
      CartSource.guest,
    );
  });

  test('login merge elimina solo gli item accettati dopo ack', () async {
    final guest = _FakeGuestStore(
      snapshot: _snapshot(
        source: CartSource.guest,
        items: [
          _line(_publicationId, isGuest: true),
          _line(_rejectedId, isGuest: true),
        ],
      ),
    );
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      ),
      mergeOutcomes: [
        CartRemoteResponse(
          status: CartRemoteStatus.partial,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [_line(_publicationId)],
          ),
          rejectedPublicationIds: const [_rejectedId],
        ),
      ],
    );
    final container = _container(
      guest: guest,
      remote: remote,
      identity: _identity(),
    );
    addTearDown(container.dispose);

    await _waitFor(
      container,
      (state) => state.notice == CartNoticeKind.partialMerge,
    );

    expect(guest.retainedIds, {_rejectedId});
    expect(guest.snapshot.items.map((item) => item.publicationId), [
      _rejectedId,
    ]);
    final visible = container.read(cartControllerProvider).snapshot!.items;
    expect(visible, hasLength(2));
    expect(
      visible
          .singleWhere((item) => item.publicationId == _rejectedId)
          .isAvailable,
      isFalse,
    );
  });

  test(
    'timeout merge mantiene guest e riusa la stessa idempotency key',
    () async {
      final guest = _FakeGuestStore(
        snapshot: _snapshot(
          source: CartSource.guest,
          items: [_line(_publicationId, isGuest: true)],
        ),
      );
      final merged = CartRemoteResponse(
        status: CartRemoteStatus.merged,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 5,
          items: [_line(_publicationId)],
        ),
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mergeOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          merged,
        ],
      );
      final keys = <String>[
        '60000000-0000-4000-8000-000000000001',
        '60000000-0000-4000-8000-000000000002',
      ];
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
        keyFactory: () => keys.removeAt(0),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.failureKind == CartFailureKind.timeout,
      );
      expect(guest.snapshot.items, isNotEmpty);

      await container.read(cartControllerProvider.notifier).retry();

      expect(remote.mergeKeys, hasLength(2));
      expect(remote.mergeKeys.toSet(), hasLength(1));
      expect(guest.snapshot.items, isEmpty);
      expect(
        container.read(cartControllerProvider).status,
        CartViewStatus.ready,
      );
    },
  );

  test(
    'ACK merge perso blocca add, retry preserva guest e successivo add incrementa',
    () async {
      final guest = _FakeGuestStore(
        snapshot: _snapshot(
          source: CartSource.guest,
          items: [_line(_publicationId, isGuest: true).copyWith(quantity: 5)],
        ),
      );
      final merged = _snapshot(
        source: CartSource.account,
        version: 5,
        items: [_line(_publicationId).copyWith(quantity: 5)],
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 4,
            items: [_line(_publicationId)],
          ),
        ),
        mergeOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          CartRemoteResponse(status: CartRemoteStatus.merged, snapshot: merged),
        ],
        mutationOutcomes: [
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 6,
              items: [_line(_publicationId).copyWith(quantity: 6)],
            ),
          ),
        ],
      );
      final keys = <String>[
        '60000000-0000-4000-8000-000000000001',
        '60000000-0000-4000-8000-000000000002',
      ];
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
        keyFactory: () => keys.removeAt(0),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.failureKind == CartFailureKind.timeout,
      );
      final controller = container.read(cartControllerProvider.notifier);

      final blocked = await controller.addProduct(_product());

      expect(remote.mutationRequests, isEmpty);
      expect(blocked.outcome, CartActionOutcome.pendingConfirmation);
      expect(guest.snapshot.items.single.quantity, 5);
      expect(guest.retainedIds, isNull);
      expect(container.read(cartControllerProvider).hasPendingRetry, isTrue);

      // Il server ha accettato max(account1, guest5); l'ACK perso viene ripreso
      // con la stessa chiave/versione. Il nuovo add si calcola solo dopo questo ACK.
      remote.readResponse = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: merged,
      );
      await controller.retry();

      expect(remote.mergeKeys, hasLength(2));
      expect(remote.mergeKeys.toSet(), hasLength(1));
      expect(remote.mergeVersions, [4, 4]);
      expect(guest.snapshot.items, isEmpty);
      expect(container.read(cartControllerProvider).snapshot!.totalQuantity, 5);
      expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);

      final added = await controller.addProduct(_product());

      expect(added.outcome, CartActionOutcome.accountConfirmed);
      expect(remote.mutationRequests, hasLength(1));
      expect(remote.mutationRequests.single.quantity, 6);
      expect(remote.mutationRequests.single.expectedVersion, 5);
      expect(
        remote.mutationRequests.single.idempotencyKey,
        '60000000-0000-4000-8000-000000000002',
      );
      expect(container.read(cartControllerProvider).snapshot!.totalQuantity, 6);
    },
  );

  test(
    'version conflict effettua un solo retry con nuova chiave/versione',
    () async {
      final guest = _FakeGuestStore(
        snapshot: _snapshot(
          source: CartSource.guest,
          items: [_line(_publicationId, isGuest: true)],
        ),
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mergeOutcomes: [
          CartRemoteResponse(
            status: CartRemoteStatus.versionConflict,
            snapshot: _snapshot(source: CartSource.account, version: 7),
          ),
          CartRemoteResponse(
            status: CartRemoteStatus.merged,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 8,
              items: [_line(_publicationId)],
            ),
          ),
        ],
      );
      final keys = <String>[
        '60000000-0000-4000-8000-000000000001',
        '60000000-0000-4000-8000-000000000002',
      ];
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
        keyFactory: () => keys.removeAt(0),
      );
      addTearDown(container.dispose);

      await _waitFor(
        container,
        (state) => state.notice == CartNoticeKind.merged,
      );

      expect(remote.mergeVersions, [4, 7]);
      expect(remote.mergeKeys.toSet(), hasLength(2));
      expect(remote.mergeCalls, 2);
    },
  );

  test(
    'add incrementale dopo conflict preserva la nuova quantità server',
    () async {
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 4,
            items: [_line(_publicationId).copyWith(quantity: 2)],
          ),
        ),
        mutationOutcomes: [
          CartRemoteResponse(
            status: CartRemoteStatus.versionConflict,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId).copyWith(quantity: 5)],
            ),
          ),
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 6,
              items: [_line(_publicationId).copyWith(quantity: 6)],
            ),
          ),
        ],
      );
      final keys = [
        '60000000-0000-4000-8000-000000000001',
        '60000000-0000-4000-8000-000000000002',
      ];
      final container = _container(
        guest: _FakeGuestStore(),
        remote: remote,
        identity: _identity(),
        keyFactory: () => keys.removeAt(0),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );

      final result = await container
          .read(cartControllerProvider.notifier)
          .addProduct(_product());

      expect(remote.mutationRequests.map((request) => request.quantity), [
        3,
        6,
      ]);
      expect(
        remote.mutationRequests.map((request) => request.expectedVersion),
        [4, 5],
      );
      expect(
        remote.mutationRequests
            .map((request) => request.idempotencyKey)
            .toSet(),
        hasLength(2),
      );
      expect(result.outcome, CartActionOutcome.accountConfirmed);
      expect(container.read(cartControllerProvider).snapshot!.totalQuantity, 6);
      expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
    },
  );

  test(
    'add oltre limite dopo conflict conserva quantità server e non riscrive',
    () async {
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 4,
            items: [_line(_publicationId).copyWith(quantity: 2)],
          ),
        ),
        mutationOutcomes: [
          CartRemoteResponse(
            status: CartRemoteStatus.versionConflict,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [
                _line(
                  _publicationId,
                ).copyWith(quantity: customerCartMaximumQuantity),
              ],
            ),
          ),
        ],
      );
      final container = _container(
        guest: _FakeGuestStore(),
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );

      final result = await container
          .read(cartControllerProvider.notifier)
          .addProduct(_product());
      expect(remote.mutationRequests, hasLength(1));
      expect(result.outcome, CartActionOutcome.rejected);
      expect(result.failureKind, CartFailureKind.limitReached);
      expect(container.read(cartControllerProvider).snapshot!.version, 5);
      expect(
        container.read(cartControllerProvider).snapshot!.totalQuantity,
        customerCartMaximumQuantity,
      );
      expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
    },
  );

  test('setQuantity esplicita resta assoluta dopo conflict', () async {
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 4,
          items: [_line(_publicationId).copyWith(quantity: 2)],
        ),
      ),
      mutationOutcomes: [
        CartRemoteResponse(
          status: CartRemoteStatus.versionConflict,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [_line(_publicationId).copyWith(quantity: 5)],
          ),
        ),
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 6,
            items: [_line(_publicationId).copyWith(quantity: 3)],
          ),
        ),
      ],
    );
    final keys = [
      '60000000-0000-4000-8000-000000000001',
      '60000000-0000-4000-8000-000000000002',
    ];
    final container = _container(
      guest: _FakeGuestStore(),
      remote: remote,
      identity: _identity(),
      keyFactory: () => keys.removeAt(0),
    );
    addTearDown(container.dispose);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);

    await container
        .read(cartControllerProvider.notifier)
        .setQuantity(_publicationId, 3);

    expect(remote.mutationRequests.map((request) => request.quantity), [3, 3]);
    expect(remote.mutationRequests.map((request) => request.expectedVersion), [
      4,
      5,
    ]);
    expect(
      remote.mutationRequests.map((request) => request.idempotencyKey).toSet(),
      hasLength(2),
    );
    expect(container.read(cartControllerProvider).snapshot!.totalQuantity, 3);
    expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
  });

  test(
    'timeout mutation preserva intent e riusa chiave/versione al retry',
    () async {
      final guest = _FakeGuestStore();
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mutationOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId)],
            ),
          ),
        ],
      );
      const key = '60000000-0000-4000-8000-000000000001';
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
        keyFactory: () => key,
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );

      await container
          .read(cartControllerProvider.notifier)
          .addProduct(_product());

      expect(
        container.read(cartControllerProvider).failureKind,
        CartFailureKind.timeout,
      );
      expect(container.read(cartControllerProvider).hasPendingRetry, isTrue);
      expect(container.read(cartControllerProvider).snapshot?.version, 4);

      await container.read(cartControllerProvider.notifier).retry();

      expect(remote.mutationRequests, hasLength(2));
      expect(remote.mutationRequests.map((request) => request.idempotencyKey), [
        key,
        key,
      ]);
      expect(
        remote.mutationRequests.map((request) => request.expectedVersion),
        [4, 4],
      );
      expect(container.read(cartControllerProvider).snapshot?.version, 5);
      expect(container.read(cartControllerProvider).snapshot?.totalQuantity, 1);
      expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
    },
  );

  test(
    'replay ACK storico esegue readback senza perdere modifiche successive',
    () async {
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mutationOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 5,
              items: [_line(_publicationId)],
            ),
          ),
        ],
      );
      final container = _container(
        guest: _FakeGuestStore(),
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );
      await container
          .read(cartControllerProvider.notifier)
          .addProduct(_product());
      remote.readResponse = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 6,
          items: [_line(_publicationId).copyWith(quantity: 9)],
        ),
      );
      await container.read(cartControllerProvider.notifier).retry();
      expect(
        remote.mutationRequests
            .map((request) => request.idempotencyKey)
            .toSet(),
        hasLength(1),
      );
      expect(container.read(cartControllerProvider).snapshot!.version, 6);
      expect(container.read(cartControllerProvider).snapshot!.totalQuantity, 9);
    },
  );

  test('doppio tap account produce una sola mutation autorevole', () async {
    final barrier = Completer<CartRemoteResponse>();
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      ),
      mutationOutcomes: [barrier.future],
    );
    final container = _container(
      guest: _FakeGuestStore(),
      remote: remote,
      identity: _identity(),
    );
    addTearDown(container.dispose);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);
    final controller = container.read(cartControllerProvider.notifier);

    final first = controller.addProduct(_product());
    final duplicate = controller.addProduct(_product());
    await _flushUntil(() => remote.mutationRequests.isNotEmpty);

    expect(remote.mutationRequests, hasLength(1));
    barrier.complete(
      CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 5,
          items: [_line(_publicationId)],
        ),
      ),
    );
    await Future.wait([first, duplicate]);

    expect(remote.mutationRequests, hasLength(1));
    expect(container.read(cartControllerProvider).snapshot?.version, 5);
  });

  test(
    'account switch ricostruisce lo stato senza copiare account in guest',
    () async {
      final guest = _FakeGuestStore();
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 2,
            items: [_line(_publicationId)],
          ),
        ),
      );
      final container = _container(guest: guest, remote: remote);
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );

      container.read(_identityProvider.notifier).state = _identity();
      await _waitFor(
        container,
        (state) => state.isAuthenticated && state.snapshot?.version == 2,
      );
      container.read(_identityProvider.notifier).state = null;
      await _waitFor(
        container,
        (state) =>
            !state.isAuthenticated && state.status == CartViewStatus.ready,
      );

      expect(container.read(cartControllerProvider).snapshot?.items, isEmpty);
      expect(guest.setProductCalls, 0);
    },
  );

  for (final changeShop in [false, true]) {
    test('read vecchia non invia merge guest dopo cambio '
        '${changeShop ? 'shop' : 'owner'}', () async {
      final staleRead = Completer<CartRemoteResponse>();
      final guestBefore = _snapshot(
        source: CartSource.guest,
        items: [_line(_publicationId, isGuest: true)],
      );
      final guest = _FakeGuestStore(
        snapshot: guestBefore,
        readOutcomes: [
          guestBefore,
          _snapshot(
            source: CartSource.guest,
            shopSlug: changeShop ? 'storefront-other' : 'storefront-test',
          ),
        ],
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account),
        ),
        readOutcomes: [
          staleRead.future,
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 9,
              shopSlug: changeShop ? 'storefront-other' : 'storefront-test',
            ),
          ),
        ],
      );
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      container.read(cartControllerProvider);
      await _flushUntil(() => remote.readCalls == 1);
      if (changeShop) {
        container.read(_cartShopProvider.notifier).state = 'storefront-other';
      } else {
        container.read(_identityProvider.notifier).state = _identity(
          subjectId: '10000000-0000-4000-8000-000000000002',
        );
      }
      await _waitFor(container, (state) => state.snapshot?.version == 9);
      staleRead.complete(
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
      );
      await staleRead.future;
      await Future<void>.delayed(Duration.zero);
      expect(remote.mergeCalls, 0);
      expect(guest.retainedIds, isNull);
      expect(guest.snapshot.items.single.publicationId, _publicationId);
      expect(container.read(cartControllerProvider).snapshot?.version, 9);
      expect(remote.readCalls, 2);
    });
  }

  test('mutation account rilascia la reservation hold correlata', () async {
    final guest = _FakeGuestStore();
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 4,
          items: [_line(_publicationId)],
        ),
      ),
      mutationOutcomes: [
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [
              CartLine(
                publicationId: _publicationId,
                publicName: 'Café público',
                quantity: 2,
                priceClp: 1200,
                snapshotPriceClp: 1200,
                availability: StorefrontAvailability.available,
                status: CartLineStatus.available,
                changeType: CartLineChangeType.none,
                isGuest: false,
              ),
            ],
          ),
        ),
      ],
    );
    final reservationStore = MemoryReservationHoldStore();
    await reservationStore.saveEntry(
      reservationEntry(hold: reservationSnapshot(quantity: 1)),
    );
    final reservationRepository = FakeReservationHoldRepository();
    reservationRepository.releaseOutcomes.add(
      reservationResponse(
        status: ReservationHoldRemoteStatus.terminal,
        hold: reservationSnapshot(
          quantity: 1,
          status: ReservationHoldServerStatus.released,
        ),
      ),
    );
    final container = _container(
      guest: guest,
      remote: remote,
      identity: _identity(),
      reservationStore: reservationStore,
      reservationRepository: reservationRepository,
    );
    addTearDown(container.dispose);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);

    await container
        .read(cartControllerProvider.notifier)
        .setQuantity(_publicationId, 2);

    expect(reservationRepository.releaseCalls, hasLength(1));
    expect(remote.mutationRequests.single.quantity, 2);
    final released = await reservationStore.readEntry(
      ownerSubjectId: reservationTestOwner,
      shopSlug: reservationTestShop,
      publicationId: reservationTestPublication,
    );
    expect(released?.hold?.status, ReservationHoldServerStatus.released);
  });

  test(
    'mutation A completata dopo login B non modifica il carrello B',
    () async {
      final barrier = Completer<CartRemoteResponse>();
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mutationOutcomes: [barrier.future],
      );
      final container = _container(
        guest: _FakeGuestStore(),
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );

      final operation = container
          .read(cartControllerProvider.notifier)
          .addProduct(_product());
      while (remote.mutationRequests.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      container.read(_identityProvider.notifier).state = _identity(
        subjectId: '10000000-0000-4000-8000-000000000002',
      );
      await _waitFor(
        container,
        (state) => state.isAuthenticated && state.snapshot?.version == 4,
      );

      barrier.complete(
        CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(
            source: CartSource.account,
            version: 5,
            items: [_line(_publicationId)],
          ),
        ),
      );
      await operation;

      final state = container.read(cartControllerProvider);
      expect(state.snapshot?.version, 4);
      expect(state.snapshot?.items, isEmpty);
      expect(remote.mutationRequests, hasLength(1));
    },
  );
  test(
    'merge ACK storico non sovrascrive il cart remoto corrente dopo retry',
    () async {
      final guest = _FakeGuestStore(
        snapshot: _snapshot(
          source: CartSource.guest,
          items: [_line(_publicationId, isGuest: true)],
        ),
      );
      final replay = _snapshot(
        source: CartSource.account,
        version: 5,
        idempotent: true,
        items: [_line(_publicationId)],
      );
      final remote = _FakeRemoteRepository(
        readResponse: CartRemoteResponse(
          status: CartRemoteStatus.ok,
          snapshot: _snapshot(source: CartSource.account, version: 4),
        ),
        mergeOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          CartRemoteResponse(status: CartRemoteStatus.merged, snapshot: replay),
        ],
      );
      final container = _container(
        guest: guest,
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.failureKind == CartFailureKind.timeout,
      );
      final controller = container.read(cartControllerProvider.notifier);
      expect(
        (await controller.addProduct(_product())).outcome,
        CartActionOutcome.pendingConfirmation,
      );
      expect(remote.mutationRequests, isEmpty);
      expect(guest.snapshot.items, isNotEmpty);

      // Il ledger conserva l'ACK v5, ma un edit successivo sul server è già v6.
      remote.readResponse = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 6,
          items: [_line(_publicationId).copyWith(quantity: 9)],
        ),
      );
      await controller.retry();

      expect(remote.mergeKeys, hasLength(2));
      expect(remote.mergeKeys.toSet(), hasLength(1));
      expect(remote.mergeVersions, [4, 4]);
      expect(guest.snapshot.items, isEmpty);
      expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
      expect(container.read(cartControllerProvider).snapshot!.version, 6);
      expect(
        container.read(cartControllerProvider).snapshot!.items.single.quantity,
        9,
      );
      expect(remote.mutationRequests, isEmpty);
    },
  );

  test('revalidation ACK storico rilegge cart corrente dopo retry', () async {
    final replay = _snapshot(
      source: CartSource.account,
      version: 5,
      idempotent: true,
      items: [_line(_publicationId)],
    );
    final remote = _FakeRemoteRepository(
      readResponse: CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 4,
          items: [_line(_publicationId)],
        ),
      ),
      revalidationOutcomes: [
        const CartRepositoryException(CartFailureKind.timeout),
        CartRemoteResponse(
          status: CartRemoteStatus.revalidated,
          snapshot: replay,
        ),
      ],
    );
    final container = _container(
      guest: _FakeGuestStore(),
      remote: remote,
      identity: _identity(),
    );
    addTearDown(container.dispose);
    await _waitFor(container, (state) => state.status == CartViewStatus.ready);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.revalidate();
    expect(container.read(cartControllerProvider).hasPendingRetry, isTrue);
    expect(
      (await controller.addProduct(_product())).outcome,
      CartActionOutcome.pendingConfirmation,
    );
    expect(remote.mutationRequests, isEmpty);

    remote.readResponse = CartRemoteResponse(
      status: CartRemoteStatus.ok,
      snapshot: _snapshot(
        source: CartSource.account,
        version: 6,
        items: [_line(_publicationId).copyWith(quantity: 9)],
      ),
    );
    await controller.retry();

    expect(remote.revalidationKeys, hasLength(2));
    expect(remote.revalidationKeys.toSet(), hasLength(1));
    expect(remote.revalidationVersions, [4, 4]);
    expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
    expect(container.read(cartControllerProvider).snapshot!.version, 6);
    expect(
      container.read(cartControllerProvider).snapshot!.items.single.quantity,
      9,
    );
    expect(remote.mutationRequests, isEmpty);
  });

  test(
    'readback fallito del replay mantiene pending e blocca add storico',
    () async {
      final initial = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(source: CartSource.account, version: 4),
      );
      final historical = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 5,
          idempotent: true,
          items: [_line(_publicationId)],
        ),
      );
      final current = CartRemoteResponse(
        status: CartRemoteStatus.ok,
        snapshot: _snapshot(
          source: CartSource.account,
          version: 6,
          items: [_line(_publicationId).copyWith(quantity: 9)],
        ),
      );
      final remote = _FakeRemoteRepository(
        readResponse: current,
        readOutcomes: [
          initial,
          const CartRepositoryException(CartFailureKind.offline),
          current,
        ],
        mutationOutcomes: [
          const CartRepositoryException(CartFailureKind.timeout),
          historical,
          historical,
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(
              source: CartSource.account,
              version: 7,
              items: [_line(_publicationId).copyWith(quantity: 10)],
            ),
          ),
        ],
      );
      final container = _container(
        guest: _FakeGuestStore(),
        remote: remote,
        identity: _identity(),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CartViewStatus.ready,
      );
      final controller = container.read(cartControllerProvider.notifier);
      await controller.addProduct(_product());
      await controller.retry();

      final failedReadback = container.read(cartControllerProvider);
      expect(failedReadback.failureKind, CartFailureKind.offline);
      expect(failedReadback.hasPendingRetry, isTrue);
      // Nessuna pubblicazione dell'ACK storico v5 durante il readback fallito.
      expect(failedReadback.snapshot!.version, 4);
      final blocked = await controller.addProduct(_product());
      expect(blocked.outcome, CartActionOutcome.pendingConfirmation);
      expect(remote.mutationRequests, hasLength(2));

      await controller.retry();
      expect(container.read(cartControllerProvider).snapshot!.version, 6);
      expect(container.read(cartControllerProvider).snapshot!.totalQuantity, 9);
      expect(container.read(cartControllerProvider).hasPendingRetry, isFalse);
      expect(
        remote.mutationRequests
            .take(3)
            .map((request) => request.idempotencyKey)
            .toSet(),
        hasLength(1),
      );
      final added = await controller.addProduct(_product());
      expect(added.outcome, CartActionOutcome.accountConfirmed);
      expect(remote.mutationRequests, hasLength(4));
      expect(remote.mutationRequests.last.expectedVersion, 6);
      expect(remote.mutationRequests.last.quantity, 10);
      expect(
        container.read(cartControllerProvider).snapshot!.totalQuantity,
        10,
      );
    },
  );
}

void _registerQueueCleanup(
  ProviderContainer container,
  List<Future<void>> operations,
  List<Completer<CartRemoteResponse>> barriers,
) {
  addTearDown(() async {
    for (final barrier in barriers) {
      if (!barrier.isCompleted) {
        barrier.complete(
          CartRemoteResponse(
            status: CartRemoteStatus.ok,
            snapshot: _snapshot(source: CartSource.account, version: 5),
          ),
        );
      }
    }
    try {
      await Future.wait(operations);
    } finally {
      container.dispose();
    }
  });
}

ProviderContainer _container({
  required GuestCartStore guest,
  _FakeRemoteRepository? remote,
  AuthenticatedCustomer? identity,
  String Function()? keyFactory,
  MemoryReservationHoldStore? reservationStore,
  FakeReservationHoldRepository? reservationRepository,
  ObservabilityPort? observability,
}) {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWith(
        (ref) => _config(shopSlug: ref.watch(_cartShopProvider)),
      ),
      guestCartStoreProvider.overrideWithValue(guest),
      customerCartRepositoryProvider.overrideWithValue(
        remote ??
            _FakeRemoteRepository(
              readResponse: CartRemoteResponse(
                status: CartRemoteStatus.ok,
                snapshot: _snapshot(source: CartSource.account),
              ),
            ),
      ),
      customerAccountIdentityProvider.overrideWith(
        (ref) => ref.watch(_identityProvider),
      ),
      customerIdempotencyKeyFactoryProvider.overrideWithValue(
        keyFactory ?? () => '60000000-0000-4000-8000-000000000001',
      ),
      reservationHoldLocalStoreProvider.overrideWithValue(
        reservationStore ?? MemoryReservationHoldStore(),
      ),
      reservationHoldRepositoryProvider.overrideWithValue(
        reservationRepository ?? FakeReservationHoldRepository(),
      ),
      if (observability != null)
        observabilityProvider.overrideWithValue(observability),
    ],
  );
  if (identity != null) {
    container.read(_identityProvider.notifier).state = identity;
  }
  return container;
}

Future<CartState> _waitFor(
  ProviderContainer container,
  bool Function(CartState state) predicate,
) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    final state = container.read(cartControllerProvider);
    if (predicate(state)) return state;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  throw TestFailure(
    'Cart state non raggiunto: ${container.read(cartControllerProvider).status}',
  );
}

Future<void> _flushUntil(bool Function() predicate) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (predicate()) return;
    await Future<void>.delayed(Duration.zero);
  }
  throw TestFailure('Condizione async non raggiunta');
}

AppConfig _config({String shopSlug = 'storefront-test'}) =>
    AppConfig.fromValues(
      appEnvironment: 'staging',
      supabaseUrl: 'https://staging.example.invalid',
      supabasePublishableKey: 'sb_publishable_staging',
      authRedirectUri: AppConfig.allowedAuthRedirectUri,
      googleAuthEnabled: 'false',
      storefrontShopSlug: shopSlug,
    );

AuthenticatedCustomer _identity({
  String subjectId = '10000000-0000-4000-8000-000000000001',
}) => AuthenticatedCustomer.fromUntrustedIdentity(
  subjectId: subjectId,
  email: 'customer@example.invalid',
  metadata: const {'name': 'Cliente'},
);

CustomerCartSnapshot _snapshot({
  required CartSource source,
  int version = 0,
  String shopSlug = 'storefront-test',
  bool idempotent = false,
  List<CartLine> items = const [],
}) => CustomerCartSnapshot(
  shopSlug: shopSlug,
  version: version,
  items: items,
  source: source,
  quoteStatus: CartQuoteStatus.indicative,
  requiresCustomerReview: false,
  subtotalClp: items.fold(0, (total, item) => total + item.lineSubtotalClp),
  idempotent: idempotent,
);

CartLine _line(String id, {bool isGuest = false}) => CartLine(
  publicationId: id,
  publicName: id == _publicationId ? 'Café público' : 'Té no disponible',
  quantity: 1,
  priceClp: 1200,
  snapshotPriceClp: 1200,
  availability: StorefrontAvailability.available,
  status: CartLineStatus.available,
  changeType: CartLineChangeType.none,
  isGuest: isGuest,
);

StorefrontProductSummary _product({String publicationId = _publicationId}) =>
    StorefrontProductSummary(
      id: publicationId,
      category: const StorefrontCategory(
        id: '40000000-0000-4000-8000-000000000001',
        slug: 'bebidas',
        name: 'Bebidas',
        sortRank: 1,
      ),
      name: 'Café público',
      priceClp: 1200,
      featured: false,
      sortRank: 1,
      availability: StorefrontAvailability.available,
      fulfillment: const StorefrontFulfillment(
        pickup: true,
        delivery: true,
        reservation: false,
      ),
      catalogVersion: 7,
      publishedAt: DateTime.utc(2026, 8, 1),
      updatedAt: DateTime.utc(2026, 8, 1),
    );

final class _FakeGuestStore implements GuestCartStore {
  _FakeGuestStore({
    CustomerCartSnapshot? snapshot,
    this.setProductBarrier,
    List<Object> readOutcomes = const [],
  }) : snapshot = snapshot ?? _snapshot(source: CartSource.guest),
       readOutcomes = [...readOutcomes];

  CustomerCartSnapshot snapshot;
  final List<Object> readOutcomes;
  final Completer<CustomerCartSnapshot>? setProductBarrier;
  int setProductCalls = 0;
  Set<String>? retainedIds;

  @override
  Future<CustomerCartSnapshot> read({required String shopSlug}) async {
    if (readOutcomes.isEmpty) return snapshot;
    final outcome = readOutcomes.removeAt(0);
    if (outcome is CustomerCartSnapshot) return outcome;
    if (outcome is Future<CustomerCartSnapshot>) return outcome;
    throw outcome;
  }

  @override
  Future<CustomerCartSnapshot> setProduct({
    required String shopSlug,
    required StorefrontProductSummary product,
    required int quantity,
  }) async {
    setProductCalls++;
    final barrier = setProductBarrier;
    if (barrier != null) return barrier.future;
    final existing = snapshot.items.where(
      (item) => item.publicationId != product.id,
    );
    snapshot = _snapshot(
      source: CartSource.guest,
      items: [
        ...existing,
        CartLine(
          publicationId: product.id,
          publicName: product.name,
          quantity: quantity,
          priceClp: product.priceClp,
          snapshotPriceClp: product.priceClp,
          availability: product.availability,
          status: CartLineStatus.available,
          changeType: CartLineChangeType.none,
          isGuest: true,
        ),
      ],
    );
    return snapshot;
  }

  @override
  Future<CustomerCartSnapshot> setQuantity({
    required String shopSlug,
    required String publicationId,
    required int quantity,
  }) async {
    snapshot = _snapshot(
      source: CartSource.guest,
      items: snapshot.items
          .map(
            (item) => item.publicationId == publicationId
                ? item.copyWith(quantity: quantity)
                : item,
          )
          .toList(),
    );
    return snapshot;
  }

  @override
  Future<CustomerCartSnapshot> remove({
    required String shopSlug,
    required String publicationId,
  }) async {
    snapshot = _snapshot(
      source: CartSource.guest,
      items: snapshot.items
          .where((item) => item.publicationId != publicationId)
          .toList(),
    );
    return snapshot;
  }

  @override
  Future<CustomerCartSnapshot> clear({required String shopSlug}) async {
    snapshot = _snapshot(source: CartSource.guest);
    return snapshot;
  }

  @override
  Future<CustomerCartSnapshot> retainOnly({
    required String shopSlug,
    required Set<String> publicationIds,
  }) async {
    retainedIds = publicationIds;
    snapshot = _snapshot(
      source: CartSource.guest,
      items: snapshot.items
          .where((item) => publicationIds.contains(item.publicationId))
          .toList(),
    );
    return snapshot;
  }
}

final class _FakeRemoteRepository implements CustomerCartRepository {
  _FakeRemoteRepository({
    required this.readResponse,
    List<Object> readOutcomes = const [],
    List<Object> mergeOutcomes = const [],
    List<Object> mutationOutcomes = const [],
    List<Object> revalidationOutcomes = const [],
  }) : readOutcomes = [...readOutcomes],
       mergeOutcomes = [...mergeOutcomes],
       mutationOutcomes = [...mutationOutcomes],
       revalidationOutcomes = [...revalidationOutcomes];

  CartRemoteResponse readResponse;
  final List<Object> readOutcomes;
  int readCalls = 0;
  final List<Object> mergeOutcomes;
  final List<Object> mutationOutcomes;
  final List<Object> revalidationOutcomes;
  final List<String> mergeKeys = [];
  final List<int> mergeVersions = [];
  final List<String> revalidationKeys = [];
  final List<int> revalidationVersions = [];
  final List<CartMutationRequest> mutationRequests = [];
  int mergeCalls = 0;

  @override
  Future<CartRemoteResponse> read({required String shopSlug}) async {
    readCalls++;
    return readOutcomes.isEmpty ? readResponse : _outcome(readOutcomes);
  }

  @override
  Future<CartRemoteResponse> mergeGuest({
    required String shopSlug,
    required List<CartLine> guestItems,
    required int expectedVersion,
    required String idempotencyKey,
  }) async {
    mergeCalls++;
    mergeKeys.add(idempotencyKey);
    mergeVersions.add(expectedVersion);
    return _outcome(mergeOutcomes);
  }

  @override
  Future<CartRemoteResponse> mutate(CartMutationRequest request) async {
    mutationRequests.add(request);
    final response = await _outcome(mutationOutcomes);
    if (response.status == CartRemoteStatus.ok &&
        (response.snapshot?.version ?? -1) >=
            (readResponse.snapshot?.version ?? -1)) {
      readResponse = response;
    }
    return response;
  }

  @override
  Future<CartRemoteResponse> revalidate({
    required String shopSlug,
    required int expectedVersion,
    required String idempotencyKey,
  }) async {
    revalidationKeys.add(idempotencyKey);
    revalidationVersions.add(expectedVersion);
    return _outcome(revalidationOutcomes);
  }

  Future<CartRemoteResponse> _outcome(List<Object> outcomes) async {
    if (outcomes.isEmpty) throw StateError('missing fake outcome');
    final outcome = outcomes.removeAt(0);
    if (outcome is CartRepositoryException) throw outcome;
    if (outcome is Future<CartRemoteResponse>) return outcome;
    return outcome as CartRemoteResponse;
  }
}
