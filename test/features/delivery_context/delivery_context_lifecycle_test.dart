import 'dart:async';

import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_controller.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/data/shared_preferences_delivery_context_cache.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_cache.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_models.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../checkout/checkout_test_support.dart';

void main() {
  late ProviderContainer container;
  late _Repository repository;
  late _Cache cache;
  final identity = StateProvider<AuthenticatedCustomer?>(
    (ref) => AuthenticatedCustomer.fromUntrustedIdentity(
      subjectId: checkoutTestOwner,
      email: null,
      metadata: const {},
    ),
  );

  Future<ProviderContainer> start(
    DeliveryContextCacheStore store,
    _Repository source, {
    String shop = 'storefront-test',
  }) async {
    final scope = ProviderContainer(
      overrides: [
        customerAccountIdentityProvider.overrideWith(
          (ref) => ref.watch(identity),
        ),
        deliveryContextShopSlugProvider.overrideWithValue(shop),
        deliveryContextRepositoryProvider.overrideWithValue(source),
        deliveryContextCacheProvider.overrideWithValue(store),
      ],
    );
    addTearDown(scope.dispose);
    scope.listen(deliveryContextControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    return scope;
  }

  setUp(() async {
    repository = _Repository();
    cache = _Cache();
    container = await start(cache, repository);
  });

  test('cache illeggibile non blocca il caricamento dal server', () async {
    final unreadable = _Cache()..failRead = true;
    final first = await start(unreadable, repository);
    final state = first.read(deliveryContextControllerProvider);
    expect(state.status, DeliveryContextViewStatus.ready);
    expect(state.context?.addressId, checkoutTestAddress);
    expect(state.isFromCache, isFalse);
    expect(unreadable.writes, 1);
  });

  test(
    'cache non scrivibile non annulla lettura o selezione confermata',
    () async {
      final unavailable = _Cache()..failWrite = true;
      final first = await start(unavailable, repository);
      final controller = first.read(deliveryContextControllerProvider.notifier);
      expect(
        first.read(deliveryContextControllerProvider).status,
        DeliveryContextViewStatus.ready,
      );
      expect(
        await controller.selectPickup(pickupPointId: checkoutTestPoint),
        isTrue,
      );
      final state = first.read(deliveryContextControllerProvider);
      expect(state.context?.pickupPointId, checkoutTestPoint);
      expect(state.isMutating, isFalse);
      expect(state.status, DeliveryContextViewStatus.ready);
      expect(unavailable.writes, 2);
      expect(repository.selectCalls, 1);
    },
  );

  test(
    'cache piena dopo ACK di B non lascia il selettore disabilitato',
    () async {
      cache.failWrite = true;
      final controller = container.read(
        deliveryContextControllerProvider.notifier,
      );
      expect(
        await controller.selectPickup(pickupPointId: checkoutTestPoint),
        isTrue,
      );
      final state = container.read(deliveryContextControllerProvider);
      expect(state.context?.pickupPointId, checkoutTestPoint);
      expect(state.isMutating, isFalse);
      expect(state.status, DeliveryContextViewStatus.ready);
      expect(cache.value, isNull);
      expect(repository.selectCalls, 1);
    },
  );

  for (final silent in [false, true]) {
    test(
      'rimozione cache A non riuscita blocca RPC per B e consente retry, silent=$silent',
      () async {
        cache.failRemove = !silent;
        cache.ignoreRemove = silent;
        final controller = container.read(
          deliveryContextControllerProvider.notifier,
        );
        expect(
          await controller.selectPickup(pickupPointId: checkoutTestPoint),
          isFalse,
        );
        expect(repository.selectCalls, 0);
        final blocked = container.read(deliveryContextControllerProvider);
        expect(blocked.context, isNull);
        expect(blocked.isMutating, isFalse);
        expect(blocked.status, DeliveryContextViewStatus.failure);
        cache.failRemove = false;
        cache.ignoreRemove = false;
        expect(
          await controller.selectPickup(pickupPointId: checkoutTestPoint),
          isTrue,
        );
        expect(repository.selectCalls, 1);
        expect(cache.value?.pickupPointId, checkoutTestPoint);
      },
    );
  }

  test('riavvio offline con RPC di B in volo non ripristina A', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SharedPreferencesDeliveryContextCache();
    final first = await start(store, repository);
    final controller = first.read(deliveryContextControllerProvider.notifier);
    const otherOwner = '11000000-0000-4000-8000-000000000033';
    await store.write(
      ownerSubjectId: otherOwner,
      context: checkoutTestDeliveryContext(),
    );
    expect(
      (await store.read(
        ownerSubjectId: checkoutTestOwner,
        shopSlug: 'storefront-test',
      ))?.addressId,
      checkoutTestAddress,
    );
    final response = Completer<CustomerDeliveryContext>();
    repository.pendingSelect = response.future;
    final attempt = controller.selectPickup(pickupPointId: checkoutTestPoint);
    await repository.selectStarted.future;
    first.dispose();
    await (await SharedPreferences.getInstance()).reload();
    final offline = _Repository()
      ..readFailure = const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.offline,
      );
    final restarted = await start(
      SharedPreferencesDeliveryContextCache(),
      offline,
    );
    final state = restarted.read(deliveryContextControllerProvider);
    response.complete(checkoutTestPickupContext());
    expect(await attempt, isFalse);
    expect(state.context, isNull);
    expect(state.status, DeliveryContextViewStatus.failure);
    expect(state.failure, DeliveryContextFailureKind.offline);
    expect(
      (await store.read(
        ownerSubjectId: otherOwner,
        shopSlug: 'storefront-test',
      ))?.addressId,
      checkoutTestAddress,
    );
  });

  for (final wrongOwner in [true, false]) {
    test(
      'lettura remota di altro scope non pubblica o salva dati, wrongOwner=$wrongOwner',
      () async {
        final store = _Cache();
        if (wrongOwner) {
          repository.pendingRead = Future.value(
            checkoutTestPickupContext(
              owner: '11000000-0000-4000-8000-000000000033',
            ),
          );
        }
        final scope = await start(
          store,
          repository,
          shop: wrongOwner ? 'storefront-test' : 'different-shop',
        );
        final state = scope.read(deliveryContextControllerProvider);
        expect(state.status, DeliveryContextViewStatus.failure);
        expect(state.context, isNull);
        expect(store.writes, 0);
        expect(store.value, isNull);
      },
    );
  }

  test(
    'risposta senza owner esplicito mantiene il contratto di lettura',
    () async {
      final remote = CustomerDeliveryContext(
        ownerUserId: null,
        shopSlug: 'storefront-test',
        mode: CustomerDeliveryMode.pickup,
        addressId: null,
        pickupPointId: checkoutTestPoint,
        pickupPointName: 'Centro',
        serviceabilityStatus: DeliveryServiceabilityStatus.serviceable,
        deliveryZoneId: null,
        deliveryZoneName: null,
        estimatedFeeClp: 0,
        earliestSlotStartsAt: checkoutTestNow.add(const Duration(hours: 1)),
        earliestSlotEndsAt: checkoutTestNow.add(const Duration(hours: 2)),
        version: 2,
        selectedAt: checkoutTestNow,
        serverTime: checkoutTestNow,
      );
      repository.pendingRead = Future.value(remote);
      await container
          .read(deliveryContextControllerProvider.notifier)
          .refresh();
      expect(
        container.read(deliveryContextControllerProvider).context,
        same(remote),
      );
      expect(cache.value, same(remote));
    },
  );

  test('riavvio offline dopo revoca e purge fallito non ripropone A', () async {
    cache.failRemove = true;
    repository.readFailure = const DeliveryContextRepositoryException(
      DeliveryContextFailureKind.unauthorized,
    );
    await container.read(deliveryContextControllerProvider.notifier).refresh();
    expect(cache.value?.addressId, checkoutTestAddress);
    container.dispose();

    final response = Completer<CustomerDeliveryContext?>();
    final restarted = await start(
      cache,
      _Repository()..pendingRead = response.future,
    );
    final loading = restarted.read(deliveryContextControllerProvider);
    response.completeError(
      const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.offline,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final failed = restarted.read(deliveryContextControllerProvider);
    expect(loading.context, isNull);
    expect(failed.context, isNull);
    expect(failed.failure, DeliveryContextFailureKind.offline);
    expect(failed.isFromCache, isFalse);
  });

  for (final readBetween in [true, false]) {
    test(
      'A-B-A scarta cache e risposta tardiva, lettura intermedia=$readBetween',
      () async {
        final a = container.read(identity)!;
        final b = AuthenticatedCustomer.fromUntrustedIdentity(
          subjectId: '11000000-0000-4000-8000-000000000033',
          email: null,
          metadata: const {},
        );
        final store = _Cache()..failRemove = true;
        final source = _Repository();
        List<Override> overrides(AuthenticatedCustomer customer) => [
          customerAccountIdentityProvider.overrideWithValue(customer),
          deliveryContextShopSlugProvider.overrideWithValue('storefront-test'),
          deliveryContextRepositoryProvider.overrideWithValue(source),
          deliveryContextCacheProvider.overrideWithValue(store),
        ];
        final scope = ProviderContainer(overrides: overrides(a));
        addTearDown(scope.dispose);
        scope.listen(deliveryContextControllerProvider, (_, _) {});
        await Future<void>.delayed(Duration.zero);
        expect(store.writes, 1);
        final old = Completer<CustomerDeliveryContext?>();
        source.pendingRead = old.future;
        final controller = scope.read(
          deliveryContextControllerProvider.notifier,
        );
        final refresh = controller.refresh();
        await Future<void>.delayed(Duration.zero);
        source.readFailure = const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.unauthorized,
        );
        await controller.refresh();
        expect(scope.read(deliveryContextControllerProvider).context, isNull);
        expect(store.value?.addressId, checkoutTestAddress);
        final next = Completer<CustomerDeliveryContext?>();
        source.readFailure = null;
        source.pendingRead = next.future;
        final observed = <CustomerDeliveryContext>[];
        scope.listen(deliveryContextControllerProvider, (_, value) {
          if (value.context case final context?) observed.add(context);
        });
        scope.updateOverrides(overrides(b));
        if (readBetween) scope.read(deliveryContextControllerProvider);
        scope.updateOverrides(overrides(a));
        scope.read(deliveryContextControllerProvider);
        await Future<void>.delayed(Duration.zero);
        old.complete(checkoutTestDeliveryContext());
        await refresh;
        expect(
          scope.read(deliveryContextControllerProvider).status,
          DeliveryContextViewStatus.loading,
        );
        next.completeError(
          const DeliveryContextRepositoryException(
            DeliveryContextFailureKind.timeout,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(observed, isEmpty);
        expect(store.writes, 1);
        expect(
          scope.read(deliveryContextControllerProvider).failure,
          DeliveryContextFailureKind.timeout,
        );
        source.pendingRead = Future.value(checkoutTestPickupContext());
        await controller.refresh();
        expect(observed.single.pickupPointId, checkoutTestPoint);
        expect(store.writes, 2);
      },
    );
  }

  test('cache di altro owner non viene proposta in modalità offline', () async {
    final store = _Cache()
      ..value = checkoutTestPickupContext(
        owner: '11000000-0000-4000-8000-000000000033',
      );
    repository.readFailure = const DeliveryContextRepositoryException(
      DeliveryContextFailureKind.offline,
    );
    final first = await start(store, repository);
    final state = first.read(deliveryContextControllerProvider);
    expect(state.status, DeliveryContextViewStatus.failure);
    expect(state.context, isNull);
    expect(state.isFromCache, isFalse);
  });

  for (final purgeFails in [false, true]) {
    test(
      'selezione ambigua sospende A fino a rilettura di B, purgeFails=$purgeFails',
      () async {
        final controller = container.read(
          deliveryContextControllerProvider.notifier,
        );
        final response = Completer<CustomerDeliveryContext>();
        repository.pendingSelect = response.future;
        final pending = controller.selectPickup(
          pickupPointId: checkoutTestPoint,
        );
        final inFlight = container.read(deliveryContextControllerProvider);
        await repository.selectStarted.future;
        cache.failRemove = purgeFails;
        response.completeError(
          const DeliveryContextRepositoryException(
            DeliveryContextFailureKind.timeout,
          ),
        );
        expect(await pending, isFalse);
        expect(inFlight.isMutating, isTrue);
        expect(inFlight.context, isNull);
        expect(
          container.read(deliveryContextControllerProvider).context,
          isNull,
        );
        if (!purgeFails) expect(cache.value, isNull);
        repository.readFailure = const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.offline,
        );
        await controller.refresh();
        expect(
          container.read(deliveryContextControllerProvider).context,
          isNull,
        );
        repository.readFailure = null;
        await controller.refresh();
        expect(
          container.read(deliveryContextControllerProvider).context,
          isNull,
        );
        repository.pendingRead = Future.value(checkoutTestPickupContext());
        await controller.refresh();
        final state = container.read(deliveryContextControllerProvider);
        expect(state.context?.pickupPointId, checkoutTestPoint);
        expect(state.failure, isNull);
        expect(state.status, DeliveryContextViewStatus.ready);
        expect(cache.value?.pickupPointId, checkoutTestPoint);
      },
    );
  }

  test('risposta relativa ad A non conferma la selezione di B', () async {
    final controller = container.read(
      deliveryContextControllerProvider.notifier,
    );
    repository.pendingSelect = Future.value(checkoutTestDeliveryContext());
    expect(
      await controller.selectPickup(pickupPointId: checkoutTestPoint),
      isFalse,
    );
    final state = container.read(deliveryContextControllerProvider);
    expect(state.context, isNull);
    expect(state.isMutating, isFalse);
    expect(state.failure, DeliveryContextFailureKind.unexpected);
    expect(cache.value, isNull);
  });

  test(
    'conflitto versione recupera B già confermato senza nuova selezione',
    () async {
      final controller = container.read(
        deliveryContextControllerProvider.notifier,
      );
      final response = Completer<CustomerDeliveryContext>();
      repository.pendingSelect = response.future;
      repository.pendingRead = Future.value(checkoutTestPickupContext());
      final attempt = controller.selectPickup(pickupPointId: checkoutTestPoint);
      await repository.selectStarted.future;
      response.completeError(
        const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.conflict,
        ),
      );
      expect(await attempt, isFalse);
      // Il refresh automatico è accodato al completamento della select.
      await Future<void>.delayed(Duration.zero);
      final state = container.read(deliveryContextControllerProvider);
      expect(state.context?.pickupPointId, checkoutTestPoint);
      expect(state.failure, isNull);
      expect(cache.value?.pickupPointId, checkoutTestPoint);
    },
  );

  test(
    'timeout anteprima e refresh offline conservano la selezione confermata',
    () async {
      final controller = container.read(
        deliveryContextControllerProvider.notifier,
      );
      final original = cache.value;
      expect(original?.addressId, checkoutTestAddress);
      repository.pendingPreview = Future.error(
        const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.timeout,
        ),
      );
      expect(await controller.previewPickup(checkoutTestPoint), isNull);
      expect(
        container.read(deliveryContextControllerProvider).context,
        same(original),
      );
      repository.readFailure = const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.offline,
      );
      await controller.refresh();
      final offline = container.read(deliveryContextControllerProvider);
      expect(offline.status, DeliveryContextViewStatus.offline);
      expect(offline.context, same(original));
      expect(offline.isFromCache, isTrue);
    },
  );

  for (final preview in [false, true]) {
    for (final purgeFails in [false, true]) {
      test(
        'diniego contesto invalida read pendente preview=$preview purgeFails=$purgeFails',
        () async {
          final response = Completer<CustomerDeliveryContext>();
          final read = Completer<CustomerDeliveryContext?>();
          repository.pendingRead = read.future;
          final controller = container.read(
            deliveryContextControllerProvider.notifier,
          );
          final refresh = controller.refresh();
          await Future<void>.delayed(Duration.zero);
          final Future<Object?> operation;
          if (preview) {
            repository.pendingPreview = response.future;
            operation = controller.previewAddress(
              addressId: checkoutTestAddress,
            );
          } else {
            repository.pendingSelect = response.future;
            operation = controller.selectPickup(
              pickupPointId: checkoutTestPoint,
            );
            await repository.selectStarted.future;
          }
          cache.failRemove = purgeFails;
          response.completeError(
            const DeliveryContextRepositoryException(
              DeliveryContextFailureKind.unauthorized,
            ),
          );
          await operation;
          final writes = cache.writes;
          expect(
            container.read(deliveryContextControllerProvider).context,
            isNull,
          );
          read.complete(checkoutTestPickupContext());
          await refresh;
          final state = container.read(deliveryContextControllerProvider);
          expect(state.context, isNull);
          expect(state.failure, DeliveryContextFailureKind.unauthorized);
          expect(cache.writes, writes);
          if (!purgeFails) expect(cache.value, isNull);
        },
      );
    }
  }

  test(
    'preview completata dopo logout non pubblica il contesto owner al guest',
    () async {
      final request = Completer<CustomerDeliveryContext>();
      repository.pendingPreview = request.future;
      final operation = container
          .read(deliveryContextControllerProvider.notifier)
          .previewAddress(addressId: checkoutTestAddress);
      container.read(identity.notifier).state = null;
      expect(
        container.read(deliveryContextControllerProvider).authenticated,
        isFalse,
      );
      request.complete(checkoutTestDeliveryContext());
      expect(await operation, isNull);
      expect(container.read(deliveryContextControllerProvider).context, isNull);
    },
  );

  test(
    'risposta dopo switch A-B-A non sovrascrive una sessione nuova',
    () async {
      final original = container.read(identity);
      final request = Completer<CustomerDeliveryContext>();
      repository.pendingSelect = request.future;
      final operation = container
          .read(deliveryContextControllerProvider.notifier)
          .selectPickup(pickupPointId: checkoutTestPoint);
      await repository.selectStarted.future;
      container.read(identity.notifier).state = null;
      container.read(deliveryContextControllerProvider);
      container.read(identity.notifier).state = original;
      container.read(deliveryContextControllerProvider);
      await Future<void>.delayed(Duration.zero);
      request.complete(checkoutTestPickupContext());
      expect(await operation, isFalse);
      expect(
        container.read(deliveryContextControllerProvider).context?.mode,
        CustomerDeliveryMode.delivery,
      );
    },
  );

  test(
    'refresh con autorizzazione revocata elimina il contesto in cache e UI',
    () async {
      repository.readFailure = const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.unauthorized,
      );
      await container
          .read(deliveryContextControllerProvider.notifier)
          .refresh();
      final state = container.read(deliveryContextControllerProvider);
      expect(state.status, DeliveryContextViewStatus.failure);
      expect(state.context, isNull);
      expect(cache.value, isNull);
    },
  );

  for (final readFirst in [false, true]) {
    test(
      'preview non annulla lettura iniziale, readFirst=$readFirst',
      () async {
        final read = Completer<CustomerDeliveryContext?>();
        final preview = Completer<CustomerDeliveryContext>();
        repository.pendingRead = read.future;
        repository.pendingPreview = preview.future;
        final controller = container.read(
          deliveryContextControllerProvider.notifier,
        );
        final refresh = controller.refresh();
        await Future<void>.delayed(Duration.zero);
        final operation = controller.previewAddress(
          addressId: checkoutTestAddress,
        );
        if (readFirst) {
          read.complete(checkoutTestDeliveryContext());
          await refresh;
          expect(
            container.read(deliveryContextControllerProvider).isMutating,
            isTrue,
          );
        }
        preview.complete(checkoutTestDeliveryContext());
        expect(await operation, isNotNull);
        if (!readFirst) {
          read.complete(checkoutTestDeliveryContext());
          await refresh;
        }
        expect(
          container.read(deliveryContextControllerProvider).status,
          DeliveryContextViewStatus.ready,
        );
        expect(
          container.read(deliveryContextControllerProvider).isMutating,
          isFalse,
        );
      },
    );
  }

  test(
    'revoca resta visibile anche se il purge della cache fallisce',
    () async {
      cache.failRemove = true;
      repository.readFailure = const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.unauthorized,
      );
      await container
          .read(deliveryContextControllerProvider.notifier)
          .refresh();
      final state = container.read(deliveryContextControllerProvider);
      expect(state.context, isNull);
      expect(state.failure, DeliveryContextFailureKind.unauthorized);
      repository.readFailure = const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.offline,
      );
      final controller = container.read(
        deliveryContextControllerProvider.notifier,
      );
      for (var i = 0; i < 2; i++) {
        await controller.refresh();
        expect(
          container.read(deliveryContextControllerProvider).context,
          isNull,
        );
        expect(cache.value?.addressId, checkoutTestAddress);
      }
      repository.readFailure = null;
      repository.pendingRead = Future.value(checkoutTestPickupContext());
      await controller.refresh();
      expect(
        container
            .read(deliveryContextControllerProvider)
            .context
            ?.pickupPointId,
        checkoutTestPoint,
      );
      repository.readFailure = const DeliveryContextRepositoryException(
        DeliveryContextFailureKind.offline,
      );
      await controller.refresh();
      final restored = container.read(deliveryContextControllerProvider);
      expect(restored.status, DeliveryContextViewStatus.offline);
      expect(restored.context?.pickupPointId, checkoutTestPoint);
    },
  );

  test(
    'preview risolta dopo dispose non accede a ref o stato distrutti',
    () async {
      final request = Completer<CustomerDeliveryContext>();
      repository.pendingPreview = request.future;
      final operation = container
          .read(deliveryContextControllerProvider.notifier)
          .previewAddress(addressId: checkoutTestAddress);
      container.dispose();
      request.complete(checkoutTestDeliveryContext());
      expect(await operation, isNull);
    },
  );
}

class _Cache implements DeliveryContextCacheStore {
  CustomerDeliveryContext? value;
  bool failRemove = false;
  bool ignoreRemove = false;
  bool failRead = false;
  bool failWrite = false;
  int writes = 0;
  @override
  Future<CustomerDeliveryContext?> read({
    required String ownerSubjectId,
    required String shopSlug,
  }) async {
    if (failRead) throw StateError('cache read failed');
    return value;
  }

  @override
  Future<void> write({
    required String ownerSubjectId,
    required CustomerDeliveryContext context,
  }) async {
    writes++;
    if (failWrite) throw StateError('cache write failed');
    value = context;
  }

  @override
  Future<void> remove({
    required String ownerSubjectId,
    required String shopSlug,
  }) async {
    if (failRemove) throw StateError("cache write failed");
    if (ignoreRemove) return;
    value = null;
  }
}

class _Repository implements DeliveryContextRepository {
  final selectStarted = Completer<void>();
  int selectCalls = 0;
  Future<CustomerDeliveryContext?>? pendingRead;
  Future<CustomerDeliveryContext>? pendingPreview;
  Future<CustomerDeliveryContext>? pendingSelect;
  DeliveryContextRepositoryException? readFailure;
  @override
  Future<CustomerDeliveryContext?> read({required String shopSlug}) async {
    if (readFailure != null) throw readFailure!;
    return pendingRead ?? checkoutTestDeliveryContext();
  }

  @override
  Future<CustomerDeliveryContext> preview({
    required String shopSlug,
    required CustomerDeliveryMode mode,
    String? addressId,
    String? pickupPointId,
    String? commune,
  }) async => pendingPreview ?? checkoutTestDeliveryContext();
  @override
  Future<CustomerDeliveryContext> select({
    required String shopSlug,
    required CustomerDeliveryMode mode,
    required int expectedVersion,
    String? addressId,
    String? pickupPointId,
  }) async {
    selectCalls++;
    if (!selectStarted.isCompleted) selectStarted.complete();
    return pendingSelect ?? checkoutTestPickupContext();
  }
}
