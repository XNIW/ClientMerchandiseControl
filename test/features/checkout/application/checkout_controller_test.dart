import 'dart:async';

import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/observability/observability_event.dart';
import 'package:client_merchandise_control/core/observability/observability_port.dart';
import 'package:client_merchandise_control/core/observability/observability_providers.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_controller.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/account/domain/customer_account_models.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/cart/application/cart_state.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_models.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_failure.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_controller.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_state.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_failure.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_controller.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../checkout_test_support.dart';
import '../../../support/collecting_observability.dart';

void main() {
  for (final phase in ['verifica', 'lettura', 'salvataggio', 'conflitto']) {
    test(
      'R13 refresh carrello durante $phase non ripete la creazione',
      () async {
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
            pendingOperation: const CheckoutPendingOperation(
              kind: CheckoutPendingOperationKind.order,
              idempotencyKey: checkoutTestKey,
              cartVersion: 7,
              quoteId: checkoutTestQuote,
              expectedQuoteVersion: 2,
              paymentMethod: CheckoutPaymentMethod.payAtPickup,
            ),
            updatedAt: checkoutTestNow,
          );
        final read = Completer<CheckoutOrderRemoteResponse>();
        final save = Completer<void>();
        final ok = checkoutTestOrderResponse(
          order: checkoutTestOrderSnapshot(idempotent: true),
          idempotent: true,
        );
        final repository = FakeCheckoutRepository()
          ..orderOutcomes.add(
            phase == 'conflitto'
                ? checkoutTestOrderResponse(
                    status: CheckoutOrderRemoteStatus.idempotencyConflict,
                  )
                : phase == 'verifica'
                ? read.future
                : ok,
          );
        if (phase == 'lettura') repository.readOrderOutcome = read.future;
        final cart = StateProvider<CartState>(
          (ref) => CartState(
            status: CartViewStatus.ready,
            isAuthenticated: true,
            snapshot: checkoutTestCart(),
          ),
        );
        final container = _container(
          repository: repository,
          store: store,
          cartStateProvider: cart,
        );
        addTearDown(container.dispose);
        await _waitFor(
          container,
          (st) => st.pendingOperation != null && !st.isBusy,
        );
        if (phase == 'salvataggio') store.saveBarrier = save;
        final ctrl = container.read(checkoutControllerProvider.notifier);
        final retry = phase == 'verifica'
            ? ctrl.verifyFromCart(store.draft!)
            : ctrl.retry();
        switch (phase) {
          case 'verifica':
            await _waitFor(
              container,
              (_) => repository.orderRequests.isNotEmpty,
            );
          case 'lettura':
            await _waitFor(
              container,
              (_) => repository.readOrderIds.isNotEmpty,
            );
            expect(store.draft!.orderId, checkoutTestOrder);
          case 'salvataggio':
            await _waitFor(container, (_) => store.saveCalls != 0);
          default:
            await retry;
        }
        container.read(cart.notifier).state = CartState(
          status: CartViewStatus.ready,
          isAuthenticated: true,
          snapshot: _accountCartAtVersion(9),
        );
        container.read(checkoutControllerProvider);
        read.complete(ok);
        save.complete();
        await retry;
        final after = container.read(checkoutControllerProvider);
        if (phase == 'conflitto') {
          expect(after.failureKind, CheckoutFailureKind.conflict);
          await container.read(checkoutControllerProvider.notifier).retry();
          repository.orderOutcomes.add(
            checkoutTestOrderResponse(
              status: CheckoutOrderRemoteStatus.idempotencyConflict,
            ),
          );
          await container
              .read(checkoutControllerProvider.notifier)
              .verifyFromCart(store.draft!);
          expect(
            container.read(checkoutControllerProvider).failureKind,
            CheckoutFailureKind.conflict,
          );
        } else {
          expect(after.order?.id, checkoutTestOrder);
          expect(after.pendingOperation, isNull);
        }
        expect(repository.orderRequests, hasLength(1));
      },
    );
  }

  test('telemetry checkout espone solo step e outcome enumerati', () async {
    final observability = CollectingObservabilityPort();
    final container = _container(
      repository: FakeCheckoutRepository(),
      observability: observability,
    );
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );

    await _reachReview(container);

    final events = observability.events
        .where((event) => event.name == ObservabilityEventName.checkoutStep)
        .toList();
    expect(events, isNotEmpty);
    expect(events.last.attributes['step'], CheckoutTelemetryStep.review.name);
    final payload = events
        .map((event) => event.toSafeMap(environment: 'staging'))
        .toList()
        .toString();
    expect(payload, isNot(contains('Cliente Uno')));
    expect(payload, isNot(contains('Avenida Uno 123')));
    expect(payload, isNot(contains(checkoutTestPoint)));
    expect(payload, isNot(contains(checkoutTestPickupSlot)));
    expect(payload, isNot(contains(checkoutTestPublication)));
  });

  test(
    'percorre i cinque step e conserva una selezione server-validabile',
    () async {
      final repository = FakeCheckoutRepository();
      final store = MemoryCheckoutDraftStore();
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);

      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachReview(container);

      final state = container.read(checkoutControllerProvider);
      expect(state.step, CheckoutStep.review);
      expect(state.selection.mode, CheckoutFulfillmentMode.pickup);
      expect(state.selection.pickupPointId, checkoutTestPoint);
      expect(state.selection.slotId, checkoutTestPickupSlot);
      expect(state.selection.paymentMethod, CheckoutPaymentMethod.payAtPickup);
      expect(store.draft?.step, CheckoutStep.review);
    },
  );

  test('timeout ambiguo riusa chiave e versione al retry', () async {
    final repository = FakeCheckoutRepository()
      ..createOutcomes.addAll([
        const CheckoutRepositoryException(CheckoutFailureKind.timeout),
        checkoutTestResponse(quote: checkoutTestQuoteSnapshot()),
      ]);
    final store = MemoryCheckoutDraftStore();
    final container = _container(repository: repository, store: store);
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    await _reachReview(container);

    await container.read(checkoutControllerProvider.notifier).createQuote();
    var state = container.read(checkoutControllerProvider);
    expect(state.failureKind, CheckoutFailureKind.timeout);
    expect(state.hasPendingRetry, isTrue);
    expect(store.draft?.pendingOperation?.idempotencyKey, checkoutTestKey);

    await container.read(checkoutControllerProvider.notifier).retry();
    state = container.read(checkoutControllerProvider);
    expect(state.step, CheckoutStep.confirmation);
    expect(state.quote?.id, checkoutTestQuote);
    expect(state.hasPendingRetry, isFalse);
    expect(repository.createRequests, hasLength(2));
    expect(
      repository.createRequests
          .map((request) => request.idempotencyKey)
          .toSet(),
      {checkoutTestKey},
    );
    expect(
      repository.createRequests.map((request) => request.cartVersion),
      everyElement(7),
    );
  });

  test('doppio tap con richiesta attiva esegue una sola create', () async {
    final barrier = Completer<CheckoutRemoteResponse>();
    final repository = FakeCheckoutRepository()
      ..createOutcomes.add(barrier.future);
    final container = _container(repository: repository);
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    await _reachReview(container);

    final controller = container.read(checkoutControllerProvider.notifier);
    final first = controller.createQuote();
    final second = controller.createQuote();
    await Future<void>.delayed(Duration.zero);

    expect(repository.createRequests, hasLength(1));
    expect(container.read(checkoutControllerProvider).isBusy, isTrue);
    barrier.complete(checkoutTestResponse(quote: checkoutTestQuoteSnapshot()));
    await Future.wait([first, second]);
    expect(repository.createRequests, hasLength(1));
    expect(container.read(checkoutControllerProvider).isBusy, isFalse);
  });

  for (final status in [
    CustomerAccountStatus.failure,
    CustomerAccountStatus.offline,
  ]) {
    test(
      'profilo ${status.name} termina il caricamento e riprova il profilo',
      () async {
        final profile = StateProvider<CustomerAccountState>(
          (ref) => const CustomerAccountState.loading(),
        );
        var retries = 0;
        late ProviderContainer container;
        container = _container(
          repository: FakeCheckoutRepository(),
          accountProvider: profile,
          onAccountRetry: () async {
            retries++;
            container.read(profile.notifier).state = CustomerAccountState(
              status: CustomerAccountStatus.ready,
              snapshot: CustomerAccountSnapshot(
                profile: null,
                addresses: [checkoutTestCustomerAddress()],
                deletionRequest: null,
                loadedAt: checkoutTestNow,
              ),
            );
          },
        );
        addTearDown(container.dispose);
        expect(
          container.read(checkoutControllerProvider).status,
          CheckoutViewStatus.loading,
        );
        await container.pump();
        container.read(profile.notifier).state = CustomerAccountState(
          status: status,
        );
        await _waitFor(
          container,
          (state) => state.status == CheckoutViewStatus.failure,
        );
        await container.read(checkoutControllerProvider.notifier).retry();
        await _waitFor(
          container,
          (state) => state.status == CheckoutViewStatus.ready,
        );
        expect(retries, 1);
      },
    );
  }

  for (final kind in [
    CheckoutFailureKind.conflict,
    CheckoutFailureKind.unauthorized,
    CheckoutFailureKind.unexpected,
    CheckoutFailureKind.offline,
    CheckoutFailureKind.timeout,
  ]) {
    test(
      'ordine ${kind.name} e metodo cambiato durante il salvataggio conservano una sola chiave',
      () async {
        final store = MemoryCheckoutDraftStore();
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
          ..orderOutcomes.addAll([
            CheckoutRepositoryException(kind),
            const CheckoutRepositoryException(CheckoutFailureKind.unauthorized),
            checkoutTestOrderResponse(
              order: checkoutTestOrderSnapshot(idempotent: true),
              idempotent: true,
            ),
          ]);
        final cart = StateProvider<CartState>(
          (ref) => CartState(
            status: CartViewStatus.ready,
            isAuthenticated: true,
            snapshot: checkoutTestCart(),
          ),
        );
        final container = _container(
          repository: repository,
          store: store,
          cartStateProvider: cart,
        );
        addTearDown(container.dispose);
        await _waitFor(
          container,
          (state) => state.status == CheckoutViewStatus.ready,
        );
        await _reachConfirmedQuote(container);
        final controller = container.read(checkoutControllerProvider.notifier);
        store.saveBarrier = Completer<void>();
        final first = controller.createOrder();
        final duplicate = controller.createOrder();
        final edit = controller.selectPaymentMethod(
          CheckoutPaymentMethod.payAtPickup,
        );
        expect(repository.orderRequests, isEmpty);
        if (kind == CheckoutFailureKind.timeout) {
          container.read(cart.notifier).state = CartState(
            status: CartViewStatus.ready,
            isAuthenticated: true,
            snapshot: checkoutTestCart(),
          );
          expect(container.read(checkoutControllerProvider).isBusy, isTrue);
        }
        store.saveBarrier!.complete();
        await Future.wait([first, duplicate, edit]);
        expect(repository.orderRequests, hasLength(1));
        final pending = container
            .read(checkoutControllerProvider)
            .pendingOperation;
        expect(pending?.idempotencyKey, checkoutTestKey);
        expect(store.draft!.pendingOperation, same(pending));
        await controller.retry();
        expect(repository.orderRequests, hasLength(2));
        expect(
          container.read(checkoutControllerProvider).pendingOperation,
          same(pending),
        );
        await controller.createOrder();
        expect(repository.orderRequests, hasLength(2));
        await controller.retry();
        expect(repository.orderRequests, hasLength(3));
        expect(
          repository.orderRequests,
          everyElement(repository.orderRequests.first),
        );
        expect(store.draft!.orderId, checkoutTestOrder);
      },
    );
  }

  test(
    'scadenza durante la creazione ordine richiede nuovo preventivo',
    () async {
      final store = MemoryCheckoutDraftStore();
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
          checkoutTestOrderResponse(status: CheckoutOrderRemoteStatus.expired),
        );
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);
      final controller = container.read(checkoutControllerProvider.notifier);
      await controller.createOrder();
      expect(
        container.read(checkoutControllerProvider).failureKind,
        CheckoutFailureKind.expired,
      );
      expect(container.read(checkoutControllerProvider).quote, isNull);
      expect(store.draft!.quoteId, isNull);
      await controller.createOrder();
      expect(repository.orderRequests, hasLength(1));
    },
  );

  test(
    'un preventivo del contesto precedente non autorizza la nuova destinazione',
    () async {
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
            deliveryContextVersion: 1,
          ),
          quoteId: checkoutTestQuote,
          updatedAt: checkoutTestNow,
        );
      final repository = FakeCheckoutRepository()
        ..readOutcome = checkoutTestResponse(
          status: CheckoutRemoteStatus.confirmed,
          quote: checkoutTestQuoteSnapshot(
            status: CheckoutQuoteStatus.confirmed,
          ),
        );
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);
      final restored = await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      expect(restored.selection.deliveryContextVersion, 2);
      expect(restored.quote, isNull);
      expect(restored.failureKind, CheckoutFailureKind.staleCart);
      expect(store.draft!.quoteId, isNull);
      await container.read(checkoutControllerProvider.notifier).createOrder();
      expect(repository.orderRequests, isEmpty);
    },
  );

  test('preventivo scaduto sul server non può generare un ordine', () async {
    final quote = checkoutTestQuoteSnapshot();
    final repository = FakeCheckoutRepository()
      ..createOutcomes.add(checkoutTestResponse(quote: quote))
      ..confirmOutcomes.add(
        CheckoutRemoteResponse(
          status: CheckoutRemoteStatus.expired,
          idempotent: false,
          serverTime: quote.expiresAt,
        ),
      );
    final store = MemoryCheckoutDraftStore();
    final container = _container(repository: repository, store: store);
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    await _reachReview(container);
    final controller = container.read(checkoutControllerProvider.notifier);

    await controller.createQuote();
    expect(container.read(checkoutControllerProvider).quote?.id, quote.id);
    expect(store.draft?.quoteId, quote.id);
    await controller.confirmQuote();

    final expired = container.read(checkoutControllerProvider);
    expect(repository.confirmRequests.single.quoteId, quote.id);
    expect(expired.failureKind, CheckoutFailureKind.expired);
    expect(expired.quote, isNull);
    expect(expired.pendingOperation, isNull);
    expect(store.draft, isNotNull);
    expect(store.draft?.quoteId, isNull);
    expect(store.draft?.pendingOperation, isNull);
    await controller.createOrder();
    expect(repository.orderRequests, isEmpty);
    expect(container.read(checkoutControllerProvider).order, isNull);
  });

  test(
    'variazione prezzo richiede conferma esplicita e conferma idempotente',
    () async {
      const change = CheckoutQuoteChange(
        publicationId: checkoutTestPublication,
        type: CheckoutChangeType.priceChanged,
        previousPriceClp: 1300,
        currentPriceClp: 1200,
      );
      final changedQuote = checkoutTestQuoteSnapshot(
        status: CheckoutQuoteStatus.requiresReview,
        requiresReview: true,
        changes: const [change],
      );
      final confirmedQuote = checkoutTestQuoteSnapshot(
        status: CheckoutQuoteStatus.confirmed,
      );
      final repository = FakeCheckoutRepository()
        ..createOutcomes.add(
          checkoutTestResponse(
            status: CheckoutRemoteStatus.requiresReview,
            quote: changedQuote,
          ),
        )
        ..confirmOutcomes.add(
          checkoutTestResponse(
            status: CheckoutRemoteStatus.confirmed,
            quote: confirmedQuote,
          ),
        );
      final container = _container(repository: repository);
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachReview(container);

      await container.read(checkoutControllerProvider.notifier).createQuote();
      var state = container.read(checkoutControllerProvider);
      expect(state.quote?.requiresCustomerReview, isTrue);
      expect(state.notice, CheckoutNoticeKind.quoteChanged);

      await container.read(checkoutControllerProvider.notifier).confirmQuote();
      state = container.read(checkoutControllerProvider);
      expect(state.isConfirmed, isTrue);
      expect(state.notice, CheckoutNoticeKind.confirmed);
      expect(repository.confirmRequests.single.quoteId, checkoutTestQuote);
      expect(repository.confirmRequests.single.version, 2);
      expect(repository.confirmRequests.single.key, checkoutTestKey);
    },
  );

  test(
    'ordine autorevole salva receipt e aggiorna il carrello solo dopo success',
    () async {
      var refreshCalls = 0;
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
      final store = MemoryCheckoutDraftStore();
      final container = _container(
        repository: repository,
        store: store,
        onCartRefresh: () async => refreshCalls++,
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);

      expect(refreshCalls, 0);
      await container.read(checkoutControllerProvider.notifier).createOrder();

      final state = container.read(checkoutControllerProvider);
      expect(state.order?.id, checkoutTestOrder);
      expect(state.order?.code, checkoutTestOrderCode);
      expect(state.notice, CheckoutNoticeKind.orderConfirmed);
      expect(state.pendingOperation, isNull);
      expect(store.draft?.orderId, checkoutTestOrder);
      expect(refreshCalls, 1);
      expect(repository.orderRequests.single.quoteId, checkoutTestQuote);
      expect(repository.orderRequests.single.version, 2);
      expect(
        repository.orderRequests.single.paymentMethod,
        CheckoutPaymentMethod.payAtPickup,
      );
      expect(repository.orderRequests.single.key, checkoutTestKey);
    },
  );

  test(
    'throw telemetry dopo ordine non altera receipt o refresh carrello',
    () async {
      var refreshCalls = 0;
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
      final store = MemoryCheckoutDraftStore();
      final container = _container(
        repository: repository,
        store: store,
        onCartRefresh: () async => refreshCalls++,
        observability: ThrowingObservabilityPort(
          onlyFor: ObservabilityEventName.orderCreated,
        ),
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);

      await expectLater(
        container.read(checkoutControllerProvider.notifier).createOrder(),
        completes,
      );

      expect(
        container.read(checkoutControllerProvider).order?.id,
        checkoutTestOrder,
      );
      expect(store.draft?.orderId, checkoutTestOrder);
      expect(refreshCalls, 1);
      expect(repository.orderRequests, hasLength(1));
    },
  );

  test(
    'timeout ordine conserva intent e retrya stessa key senza svuotare prima',
    () async {
      var refreshCalls = 0;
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
        ..orderOutcomes.addAll([
          const CheckoutRepositoryException(CheckoutFailureKind.timeout),
          checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(idempotent: true),
            idempotent: true,
          ),
        ]);
      final store = MemoryCheckoutDraftStore();
      final container = _container(
        repository: repository,
        store: store,
        onCartRefresh: () async => refreshCalls++,
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);

      await container.read(checkoutControllerProvider.notifier).createOrder();
      var state = container.read(checkoutControllerProvider);
      expect(state.failureKind, CheckoutFailureKind.timeout);
      expect(state.pendingOperation?.kind, CheckoutPendingOperationKind.order);
      expect(store.draft?.pendingOperation?.idempotencyKey, checkoutTestKey);
      expect(refreshCalls, 0);

      await container.read(checkoutControllerProvider.notifier).retry();
      state = container.read(checkoutControllerProvider);
      expect(state.order?.id, checkoutTestOrder);
      expect(refreshCalls, 1);
      expect(repository.orderRequests, hasLength(2));
      expect(repository.orderRequests.map((request) => request.key).toSet(), {
        checkoutTestKey,
      });
      expect(
        repository.orderRequests
            .map((request) => request.paymentMethod)
            .toSet(),
        {CheckoutPaymentMethod.payAtPickup},
      );
    },
  );

  test(
    'ordine ambiguo non viene sostituito da Back, selezioni, quote o restart',
    () async {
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
        ..orderOutcomes.addAll([
          const CheckoutRepositoryException(CheckoutFailureKind.timeout),
          checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(idempotent: true),
            idempotent: true,
          ),
        ]);
      final store = MemoryCheckoutDraftStore();
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);
      final controller = container.read(checkoutControllerProvider.notifier);
      await controller.createOrder();
      final pending = store.draft!.pendingOperation!;
      await controller.previousStep();
      await controller.selectMode(CheckoutFulfillmentMode.delivery);
      await controller.selectSlot(checkoutTestPickupSlot);
      await controller.createQuote();
      await controller.confirmQuote();
      await controller.restart();
      expect(store.draft!.pendingOperation, same(pending));
      expect(
        container.read(checkoutControllerProvider).pendingOperation,
        same(pending),
      );
      expect(
        container.read(checkoutControllerProvider).step,
        CheckoutStep.confirmation,
      );
      expect(repository.createRequests, hasLength(1));
      expect(repository.confirmRequests, hasLength(1));
      expect(repository.orderRequests, hasLength(1));
      await controller.retry();
      expect(repository.orderRequests, hasLength(2));
      expect(repository.orderRequests.map((request) => request.key).toSet(), {
        pending.idempotencyKey,
      });
      expect(store.draft!.orderId, checkoutTestOrder);
    },
  );

  for (final cartKind in [
    'nonempty',
    'empty',
    'unavailable',
    'accountLoading',
    'deliveryLoading',
    'noSnapshot',
    'loadingGuest',
  ]) {
    test('recreate container dopo ACK ordine perso senza discovery riconcilia '
        '$cartKind con stessa key e versione originale', () async {
      final incompleteCart =
          cartKind == 'noSnapshot' || cartKind == 'loadingGuest';
      final store = MemoryCheckoutDraftStore();
      final committedKeys = <String>{};
      var serverCommits = 0;
      void serverCommit(String key) {
        if (committedKeys.add(key)) serverCommits++;
      }

      final firstRepository = FakeCheckoutRepository()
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
          const CheckoutRepositoryException(CheckoutFailureKind.timeout),
        );
      firstRepository.beforeOrderResponse = () async {
        serverCommit(firstRepository.orderRequests.single.key);
      };
      final first = _container(repository: firstRepository, store: store);
      try {
        await _waitFor(
          first,
          (state) => state.status == CheckoutViewStatus.ready,
        );
        await _reachConfirmedQuote(first);
        await first.read(checkoutControllerProvider.notifier).createOrder();
        expect(
          store.draft?.pendingOperation?.kind,
          CheckoutPendingOperationKind.order,
        );
        expect(store.draft?.pendingOperation?.idempotencyKey, checkoutTestKey);
      } finally {
        first.dispose();
      }

      final originalIntent = store.draft!.pendingOperation!;
      expect(originalIntent.cartVersion, 7);
      expect(firstRepository.orderCartVersions, [7]);
      expect(serverCommits, 1);
      var cartRefreshes = 0;
      final replay = FakeCheckoutRepository()
        ..orderOutcomes.addAll([
          if (incompleteCart)
            const CheckoutRepositoryException(CheckoutFailureKind.timeout),
          checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(idempotent: true),
            idempotent: true,
          ),
        ]);
      replay.beforeOrderResponse = () async {
        serverCommit(replay.orderRequests.last.key);
      };
      // La quote consumata e i gate del prossimo acquisto non devono impedire
      // il recupero dell'intent precedente. L'authority deduplica la key.
      final nextCart = switch (cartKind) {
        'empty' => _emptyAccountCart(),
        'unavailable' => _unavailableAccountCart(),
        _ => _accountCartAtVersion(9),
      };
      final cartState = switch (cartKind) {
        'noSnapshot' => CartState.failure(
          isAuthenticated: true,
          failureKind: CartFailureKind.offline,
        ),
        'loadingGuest' => CartState.loading(
          isAuthenticated: true,
          previous: _initialGuestCart(),
        ),
        _ => CartState(
          status: CartViewStatus.ready,
          isAuthenticated: true,
          snapshot: nextCart,
        ),
      };
      final cartProvider = StateProvider<CartState>((ref) => cartState);
      final restored = _container(
        repository: replay,
        store: store,
        cart: nextCart,
        cartStateProvider: cartProvider,
        accountState: cartKind == 'accountLoading'
            ? const CustomerAccountState.loading()
            : null,
        deliveryContextState: cartKind == 'deliveryLoading'
            ? const DeliveryContextState(
                status: DeliveryContextViewStatus.loading,
                authenticated: true,
              )
            : null,
        onCartRefresh: () async => cartRefreshes++,
      );
      addTearDown(restored.dispose);
      await _waitFor(
        restored,
        (state) => state.pendingOperation != null && !state.isBusy,
      );
      expect(
        replay.orderRequests,
        isEmpty,
        reason: 'Aprire il checkout non autorizza un ordine',
      );
      await restored.read(checkoutControllerProvider.notifier).retry();
      if (incompleteCart) {
        final retryable = await _waitFor(
          restored,
          (state) => state.status == CheckoutViewStatus.ready && !state.isBusy,
        );
        expect(retryable.order, isNull);
        expect(retryable.cart, isNull);
        expect(retryable.failureKind, CheckoutFailureKind.timeout);
        expect(retryable.pendingOperation, same(originalIntent));
        expect(store.draft!.pendingOperation, same(originalIntent));
        expect(replay.orderRequests, hasLength(1));
        expect(replay.orderCartVersions, [7]);
        expect(restored.read(checkoutCartStateProvider), same(cartState));
        expect(cartRefreshes, 0);
        await restored
            .read(checkoutControllerProvider.notifier)
            .retry()
            .timeout(const Duration(seconds: 1));
      }
      final state = await _waitFor(
        restored,
        (state) => state.status == CheckoutViewStatus.ready && !state.isBusy,
      );
      expect(state.order?.id, checkoutTestOrder);
      expect(replay.loadOptionsCalls, 0);
      expect(replay.loadPaymentOptionsCalls, 0);
      expect(replay.orderRequests, hasLength(incompleteCart ? 2 : 1));
      expect(
        replay.orderCartVersions,
        List.filled(incompleteCart ? 2 : 1, originalIntent.cartVersion),
      );
      expect(serverCommits, 1);
      expect(state.cart, incompleteCart ? isNull : same(nextCart));
      expect(restored.read(checkoutCartStateProvider), same(cartState));
      expect(restored.read(cartProvider), same(cartState));
      if (cartKind == 'unavailable') {
        expect(state.cart!.version, 9);
        expect(state.cart!.unavailableItemCount, 1);
        expect(
          state.cart!.items.single.publicationId,
          _nextUnavailablePublication,
        );
        expect(state.cart!.items.single.quantity, 1);
      }
      expect(replay.orderRequests.last.quoteId, checkoutTestQuote);
      expect(replay.orderRequests.last.version, 2);
      expect(
        replay.orderRequests.last.paymentMethod,
        CheckoutPaymentMethod.payAtPickup,
      );
      expect(replay.orderRequests.last.key, checkoutTestKey);
      if (incompleteCart) {
        expect(replay.orderRequests.first, replay.orderRequests.last);
      }
      expect(replay.createRequests, isEmpty);
      expect(replay.readCalls, 0);
      expect(replay.readOrderIds, [checkoutTestOrder]);
      expect(store.draft?.orderId, checkoutTestOrder);
      expect(store.draft?.pendingOperation, isNull);
      expect(cartRefreshes, 1);
    });
  }

  for (final noSnapshot in [false, true]) {
    test(
      'Retry dopo errore read journal senza self-await, noSnapshot=$noSnapshot',
      () async {
        final store = MemoryCheckoutDraftStore()
          ..readError = StateError('synthetic local journal read failure')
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
            pendingOperation: const CheckoutPendingOperation(
              kind: CheckoutPendingOperationKind.order,
              idempotencyKey: checkoutTestKey,
              cartVersion: 7,
              quoteId: checkoutTestQuote,
              expectedQuoteVersion: 2,
              paymentMethod: CheckoutPaymentMethod.payAtPickup,
            ),
            updatedAt: checkoutTestNow,
          );
        final repository = FakeCheckoutRepository()
          ..orderOutcomes.add(
            checkoutTestOrderResponse(
              order: checkoutTestOrderSnapshot(idempotent: true),
              idempotent: true,
            ),
          );
        final cartState = noSnapshot
            ? CartState.failure(
                isAuthenticated: true,
                failureKind: CartFailureKind.offline,
              )
            : CartState(
                status: CartViewStatus.ready,
                isAuthenticated: true,
                snapshot: _accountCartAtVersion(9),
              );
        final cartProvider = StateProvider<CartState>((ref) => cartState);
        final container = _container(
          repository: repository,
          store: store,
          cartStateProvider: cartProvider,
        );
        addTearDown(container.dispose);
        await _waitFor(
          container,
          (state) => state.status == CheckoutViewStatus.failure,
        );
        expect(repository.orderRequests, isEmpty);
        store.readError = null;
        await container
            .read(checkoutControllerProvider.notifier)
            .retry()
            .timeout(const Duration(seconds: 1));
        expect(repository.orderRequests, isEmpty);
        await container.read(checkoutControllerProvider.notifier).retry();
        expect(
          container.read(checkoutControllerProvider).order?.id,
          checkoutTestOrder,
        );
        expect(repository.orderRequests.single.key, checkoutTestKey);
        expect(repository.orderCartVersions, [7]);
        expect(repository.loadOptionsCalls, 0);
        expect(container.read(checkoutCartStateProvider), same(cartState));
      },
    );
  }

  for (final loadingGuest in [false, true]) {
    test(
      'preflight senza journal preserva Cart incompleto, loadingGuest=$loadingGuest',
      () async {
        final cartState = loadingGuest
            ? CartState.loading(
                isAuthenticated: true,
                previous: _initialGuestCart(),
              )
            : CartState.failure(
                isAuthenticated: true,
                failureKind: CartFailureKind.offline,
              );
        final cartProvider = StateProvider<CartState>((ref) => cartState);
        final repository = FakeCheckoutRepository();
        final container = _container(
          repository: repository,
          cartStateProvider: cartProvider,
        );
        addTearDown(container.dispose);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        final state = container.read(checkoutControllerProvider);
        await Future<void>.delayed(Duration.zero);
        final settled = container.read(checkoutControllerProvider);
        expect(
          settled.status,
          loadingGuest
              ? CheckoutViewStatus.loading
              : CheckoutViewStatus.failure,
        );
        expect(settled.cart, isNull);
        expect(settled.pendingOperation, isNull);
        expect(settled.order, isNull);
        expect(repository.loadOptionsCalls, 0);
        expect(repository.loadPaymentOptionsCalls, 0);
        expect(repository.createRequests, isEmpty);
        expect(repository.orderRequests, isEmpty);
        expect(container.read(checkoutCartStateProvider), same(cartState));
        expect(state.cart, isNull);
      },
    );
  }

  test(
    'cart unavailable senza journal resta bloccato e conserva nuove righe',
    () async {
      final nextCart = _unavailableAccountCart();
      final repository = FakeCheckoutRepository();
      final container = _container(repository: repository, cart: nextCart);
      addTearDown(container.dispose);
      final failure = await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.failure,
      );
      expect(failure.failureKind, CheckoutFailureKind.cartUnavailable);
      expect(failure.cart, same(nextCart));
      expect(repository.loadOptionsCalls, 0);
      expect(repository.loadPaymentOptionsCalls, 0);
      expect(repository.orderRequests, isEmpty);
    },
  );

  test(
    'cart cambia durante trasporto ordine: niente replay parallelo, Retry dopo terminale',
    () async {
      final cart = StateProvider<CartState>(
        (ref) => CartState(
          status: CartViewStatus.ready,
          isAuthenticated: true,
          snapshot: checkoutTestCart(),
        ),
      );
      final ack = Completer<CheckoutOrderRemoteResponse>();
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
        ..orderOutcomes.addAll([
          ack.future,
          checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(idempotent: true),
            idempotent: true,
          ),
        ]);
      final store = MemoryCheckoutDraftStore();
      final container = _container(
        repository: repository,
        store: store,
        cartStateProvider: cart,
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);
      final optionsBeforeOrder = repository.loadOptionsCalls;
      final operation = container
          .read(checkoutControllerProvider.notifier)
          .createOrder();
      await _waitFor(
        container,
        (state) => state.isBusy && repository.orderRequests.length == 1,
      );
      final originalIntent = store.draft!.pendingOperation!;
      final nextCart = _unavailableAccountCart();
      container.read(cart.notifier).state = CartState(
        status: CartViewStatus.ready,
        isAuthenticated: true,
        snapshot: nextCart,
      );
      await Future<void>.delayed(Duration.zero);
      final inFlight = container.read(checkoutControllerProvider);
      expect(inFlight.isBusy, isTrue);
      expect(inFlight.pendingOperation, same(originalIntent));
      expect(repository.orderRequests, hasLength(1));
      expect(repository.loadOptionsCalls, optionsBeforeOrder);
      ack.complete(
        checkoutTestOrderResponse(
          order: checkoutTestOrderSnapshot(idempotent: true),
        ),
      );
      await operation;
      final retryable = await _waitFor(
        container,
        (state) =>
            !state.isBusy &&
            state.pendingOperation?.kind == CheckoutPendingOperationKind.order,
      );
      expect(retryable.order, isNull);
      expect(retryable.pendingOperation, same(originalIntent));
      expect(retryable.failureKind, CheckoutFailureKind.timeout);
      expect(repository.orderRequests, hasLength(1));
      await container.read(checkoutControllerProvider.notifier).retry();
      expect(
        container.read(checkoutControllerProvider).order?.id,
        checkoutTestOrder,
      );
      expect(repository.orderRequests, hasLength(2));
      expect(repository.orderRequests.first, repository.orderRequests.last);
      expect(repository.orderCartVersions, [7, 7]);
      expect(
        container.read(checkoutCartStateProvider).snapshot,
        same(nextCart),
      );
      expect(nextCart.items.single.publicationId, _nextUnavailablePublication);
    },
  );

  test(
    'replay ordine con cart nuovo mantiene intent se secondo ACK va perso',
    () async {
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
          pendingOperation: const CheckoutPendingOperation(
            kind: CheckoutPendingOperationKind.order,
            idempotencyKey: checkoutTestKey,
            cartVersion: 7,
            quoteId: checkoutTestQuote,
            expectedQuoteVersion: 2,
            paymentMethod: CheckoutPaymentMethod.payAtPickup,
          ),
          updatedAt: checkoutTestNow,
        );
      final repository = FakeCheckoutRepository()
        ..orderOutcomes.addAll([
          const CheckoutRepositoryException(CheckoutFailureKind.timeout),
          checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(idempotent: true),
            idempotent: true,
          ),
        ]);
      final container = _container(
        repository: repository,
        store: store,
        cart: _accountCartAtVersion(9),
      );
      addTearDown(container.dispose);
      final recovery = await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready && !state.isBusy,
      );
      expect(recovery.failureKind, CheckoutFailureKind.timeout);
      expect(recovery.pendingOperation?.idempotencyKey, checkoutTestKey);
      expect(store.draft?.pendingOperation?.idempotencyKey, checkoutTestKey);
      expect(repository.readCalls, 0);
      expect(repository.orderRequests, isEmpty);
      await container.read(checkoutControllerProvider.notifier).retry();
      expect(repository.orderRequests, hasLength(1));
      expect(store.draft!.pendingOperation?.idempotencyKey, checkoutTestKey);
      await container.read(checkoutControllerProvider.notifier).retry();
      expect(
        container.read(checkoutControllerProvider).order?.id,
        checkoutTestOrder,
      );
      expect(repository.orderRequests, hasLength(2));
      expect(
        repository.orderRequests.map((request) => request.key),
        everyElement(checkoutTestKey),
      );
      expect(repository.createRequests, isEmpty);
    },
  );

  test(
    'replay confermato storico, riapertura offline e annullamento autorevole',
    () async {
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
          pendingOperation: const CheckoutPendingOperation(
            kind: CheckoutPendingOperationKind.order,
            idempotencyKey: checkoutTestKey,
            cartVersion: 7,
            quoteId: checkoutTestQuote,
            expectedQuoteVersion: 2,
            paymentMethod: CheckoutPaymentMethod.payAtPickup,
          ),
          updatedAt: checkoutTestNow,
        );
      final repo = FakeCheckoutRepository()
        ..orderOutcomes.add(
          checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(idempotent: true),
            idempotent: true,
          ),
        )
        ..readOrderOutcome = const CheckoutRepositoryException(
          CheckoutFailureKind.offline,
        );
      final c = _container(
        repository: repo,
        store: store,
        cart: _emptyAccountCart(),
      );
      addTearDown(c.dispose);
      await _waitFor(
        c,
        (state) => state.pendingOperation != null && !state.isBusy,
      );
      expect(repo.orderRequests, isEmpty);
      await c.read(checkoutControllerProvider.notifier).retry();
      expect(repo.readOrderIds, [checkoutTestOrder]);
      expect(c.read(checkoutControllerProvider).order, isNull);
      expect(store.draft!.orderId, checkoutTestOrder);
      expect(store.draft!.pendingOperation, isNull);
      repo.readOrderOutcome = checkoutTestOrderResponse(
        order: checkoutTestOrderSnapshot(status: CheckoutOrderStatus.cancelled),
      );
      await c.read(checkoutControllerProvider.notifier).retry();
      expect(
        c.read(checkoutControllerProvider).order?.status,
        CheckoutOrderStatus.cancelled,
      );
      expect(repo.orderRequests, hasLength(1));
      expect(repo.readOrderIds, [checkoutTestOrder, checkoutTestOrder]);
    },
  );
  for (final receiptCart in <CustomerCartSnapshot?>[
    _emptyAccountCart(),
    _unavailableAccountCart(),
    _accountCartAtVersion(9),
    null,
  ]) {
    test(
      'receipt cold owner-scoped precede discovery con cart ${receiptCart == null
          ? 'noSnapshot'
          : receiptCart.isEmpty
          ? 'vuoto'
          : receiptCart.unavailableItemCount > 0
          ? 'unavailable'
          : 'disponibile'}',
      () async {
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
            orderId: checkoutTestOrder,
            updatedAt: checkoutTestNow,
          );
        final repository = FakeCheckoutRepository()
          ..optionsError = const CheckoutRepositoryException(
            CheckoutFailureKind.offline,
          )
          ..readOrderOutcome = checkoutTestOrderResponse(
            order: checkoutTestOrderSnapshot(
              idempotent: true,
              fulfillment: CheckoutOrderFulfillment(
                destinationTitle: 'Tienda Centro confirmada',
                addressLine1: 'Avenida Uno 123',
                commune: 'Santiago',
                recipientName: null,
                recipientPhoneMasked: null,
                deliveryInstructions: null,
                slotLabel: 'Retiro confirmado',
                slotStartsAt: checkoutTestNow.add(const Duration(days: 1)),
                slotEndsAt: checkoutTestNow.add(
                  const Duration(days: 1, hours: 2),
                ),
              ),
            ),
            idempotent: true,
          );
        final cartState = receiptCart == null
            ? CartState.failure(
                isAuthenticated: true,
                failureKind: CartFailureKind.offline,
              )
            : CartState(
                status: CartViewStatus.ready,
                isAuthenticated: true,
                snapshot: receiptCart,
              );
        final cartProvider = StateProvider<CartState>((ref) => cartState);
        final container = _container(
          repository: repository,
          store: store,
          cart: receiptCart,
          cartStateProvider: cartProvider,
          accountState: const CustomerAccountState.loading(),
          deliveryContextState: const DeliveryContextState(
            status: DeliveryContextViewStatus.loading,
            authenticated: true,
          ),
        );
        addTearDown(container.dispose);

        final restored = await _waitFor(
          container,
          (state) => state.status == CheckoutViewStatus.ready && state.hasOrder,
        );
        expect(restored.order?.code, checkoutTestOrderCode);
        expect(restored.notice, CheckoutNoticeKind.restored);
        expect(repository.readOrderCalls, 1);
        expect(repository.loadOptionsCalls, 0);
        expect(repository.loadPaymentOptionsCalls, 0);
        expect(repository.orderRequests, isEmpty);
        expect(restored.options, isNull);
        expect(restored.paymentOptions, isNull);
        expect(
          restored.order!.fulfillment!.destinationTitle,
          'Tienda Centro confirmada',
        );
        expect(restored.order!.fulfillment!.slotLabel, 'Retiro confirmado');
        expect(restored.cart, receiptCart == null ? isNull : same(receiptCart));
        expect(container.read(checkoutCartStateProvider), same(cartState));
        expect(store.draft!.orderId, checkoutTestOrder);
      },
    );
  }

  test(
    'riavvio ripristina intent pending e retry non duplica identità',
    () async {
      final store = MemoryCheckoutDraftStore()
        ..draft = CheckoutLocalDraft(
          ownerSubjectId: checkoutTestOwner,
          shopSlug: 'storefront-test',
          step: CheckoutStep.review,
          selection: const CheckoutSelection(
            mode: CheckoutFulfillmentMode.pickup,
            pickupPointId: checkoutTestPoint,
            slotId: checkoutTestPickupSlot,
            paymentMethod: CheckoutPaymentMethod.payAtPickup,
          ),
          pendingOperation: const CheckoutPendingOperation(
            kind: CheckoutPendingOperationKind.create,
            idempotencyKey: checkoutTestKey,
            cartVersion: 7,
          ),
          updatedAt: checkoutTestNow,
        );
      final repository = FakeCheckoutRepository()
        ..createOutcomes.add(
          checkoutTestResponse(quote: checkoutTestQuoteSnapshot()),
        );
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);

      final restored = await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      expect(restored.step, CheckoutStep.review);
      expect(restored.notice, CheckoutNoticeKind.restored);
      expect(restored.pendingOperation?.idempotencyKey, checkoutTestKey);

      await container.read(checkoutControllerProvider.notifier).retry();
      expect(repository.createRequests.single.idempotencyKey, checkoutTestKey);
      expect(
        container.read(checkoutControllerProvider).quote?.id,
        checkoutTestQuote,
      );
    },
  );

  test(
    'restore not-found rimuove confirm stale e mostra errore reale',
    () async {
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
          pendingOperation: const CheckoutPendingOperation(
            kind: CheckoutPendingOperationKind.confirm,
            idempotencyKey: checkoutTestKey,
            cartVersion: 7,
            quoteId: checkoutTestQuote,
            expectedQuoteVersion: 2,
          ),
          updatedAt: checkoutTestNow,
        );
      final repository = FakeCheckoutRepository()
        ..readOutcome = checkoutTestResponse(
          status: CheckoutRemoteStatus.notFound,
        );
      final container = _container(repository: repository, store: store);
      addTearDown(container.dispose);

      final restored = await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      expect(restored.failureKind, CheckoutFailureKind.notFound);
      expect(restored.step, CheckoutStep.review);
      expect(restored.quote, isNull);
      expect(restored.pendingOperation, isNull);
      expect(store.draft?.pendingOperation, isNull);
    },
  );

  test(
    'version conflict libera pending e richiede refresh del carrello',
    () async {
      var refreshCalls = 0;
      final repository = FakeCheckoutRepository()
        ..createOutcomes.add(
          checkoutTestResponse(
            status: CheckoutRemoteStatus.cartVersionConflict,
          ),
        );
      final container = _container(
        repository: repository,
        onCartRefresh: () async => refreshCalls++,
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachReview(container);

      await container.read(checkoutControllerProvider.notifier).createQuote();
      final state = container.read(checkoutControllerProvider);
      expect(state.failureKind, CheckoutFailureKind.staleCart);
      expect(state.pendingOperation, isNull);
      expect(refreshCalls, 1);
    },
  );

  test(
    'metodo pagamento è vincolato alla modalità e online resta disabilitato',
    () async {
      final repository = FakeCheckoutRepository();
      final container = _container(repository: repository);
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      final controller = container.read(checkoutControllerProvider.notifier);
      await controller.selectMode(CheckoutFulfillmentMode.delivery);
      await controller.nextStep();
      await controller.selectAddress(checkoutTestAddress);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await controller.nextStep();
      await controller.selectSlot(checkoutTestDeliverySlot);
      await controller.nextStep();

      await controller.selectPaymentMethod(CheckoutPaymentMethod.payAtPickup);
      await controller.selectPaymentMethod(CheckoutPaymentMethod.onlinePayment);
      expect(
        container.read(checkoutControllerProvider).selection.paymentMethod,
        isNull,
      );

      await controller.selectPaymentMethod(
        CheckoutPaymentMethod.cashOnDelivery,
      );
      expect(
        container.read(checkoutControllerProvider).selection.paymentMethod,
        CheckoutPaymentMethod.cashOnDelivery,
      );
    },
  );

  test(
    'errore server metodo pagamento libera intent senza creare ordine',
    () async {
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
          checkoutTestOrderResponse(
            status: CheckoutOrderRemoteStatus.paymentMethodUnavailable,
          ),
        );
      final container = _container(repository: repository);
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachConfirmedQuote(container);

      await container.read(checkoutControllerProvider.notifier).createOrder();

      final state = container.read(checkoutControllerProvider);
      expect(state.failureKind, CheckoutFailureKind.paymentUnavailable);
      expect(state.pendingOperation, isNull);
      expect(state.order, isNull);
    },
  );

  test('fallimento persistenza impedisce ogni chiamata remota', () async {
    final repository = FakeCheckoutRepository();
    final store = MemoryCheckoutDraftStore();
    final container = _container(repository: repository, store: store);
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    store.saveError = StateError('disk unavailable');

    await container
        .read(checkoutControllerProvider.notifier)
        .selectMode(CheckoutFulfillmentMode.pickup);

    expect(
      container.read(checkoutControllerProvider).failureKind,
      CheckoutFailureKind.unexpected,
    );
    expect(repository.createRequests, isEmpty);
  });

  test(
    'logout durante create scarta risposta e non persiste la quote',
    () async {
      final identity = StateProvider<AuthenticatedCustomer?>(
        (ref) => _identity(),
      );
      final response = Completer<CheckoutRemoteResponse>();
      final repository = FakeCheckoutRepository()
        ..createOutcomes.add(response.future);
      final store = MemoryCheckoutDraftStore();
      final container = _container(
        repository: repository,
        store: store,
        identityProvider: identity,
      );
      addTearDown(container.dispose);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachReview(container);

      final operation = container
          .read(checkoutControllerProvider.notifier)
          .createQuote();
      await _waitFor(container, (_) => repository.createRequests.isNotEmpty);
      container.read(identity.notifier).state = null;
      await Future<void>.delayed(Duration.zero);
      final savesBeforeCompletion = store.saveCalls;

      response.complete(
        checkoutTestResponse(quote: checkoutTestQuoteSnapshot()),
      );
      await operation;

      expect(container.read(checkoutControllerProvider).quote, isNull);
      expect(store.saveCalls, savesBeforeCompletion);
      expect(store.draft?.quoteId, isNull);
    },
  );

  test('login B durante create non riceve stato o draft di A', () async {
    final identity = StateProvider<AuthenticatedCustomer?>(
      (ref) => _identity(),
    );
    final response = Completer<CheckoutRemoteResponse>();
    final repository = FakeCheckoutRepository()
      ..createOutcomes.add(response.future);
    final store = MemoryCheckoutDraftStore();
    final container = _container(
      repository: repository,
      store: store,
      identityProvider: identity,
    );
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    await _reachReview(container);

    final operation = container
        .read(checkoutControllerProvider.notifier)
        .createQuote();
    await _waitFor(container, (_) => repository.createRequests.isNotEmpty);
    container.read(identity.notifier).state = _identity(
      subjectId: '10000000-0000-4000-8000-000000000002',
    );
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    final savesBeforeCompletion = store.saveCalls;

    response.complete(checkoutTestResponse(quote: checkoutTestQuoteSnapshot()));
    await operation;

    expect(container.read(checkoutControllerProvider).quote, isNull);
    expect(store.saveCalls, savesBeforeCompletion);
    expect(store.draft?.ownerSubjectId, '10000000-0000-4000-8000-000000000002');
    expect(store.draft?.quoteId, isNull);
  });

  test('cambio account durante save blocca RPC e publish stale', () async {
    final identity = StateProvider<AuthenticatedCustomer?>(
      (ref) => _identity(),
    );
    final repository = FakeCheckoutRepository();
    final store = MemoryCheckoutDraftStore();
    final container = _container(
      repository: repository,
      store: store,
      identityProvider: identity,
    );
    addTearDown(container.dispose);
    await _waitFor(
      container,
      (state) => state.status == CheckoutViewStatus.ready,
    );
    await _reachReview(container);
    store.saveBarrier = Completer<void>();

    final operation = container
        .read(checkoutControllerProvider.notifier)
        .createQuote();
    await Future<void>.delayed(Duration.zero);
    container.read(identity.notifier).state = null;
    await Future<void>.delayed(Duration.zero);
    store.saveBarrier!.complete();
    await operation;

    expect(repository.createRequests, isEmpty);
    expect(container.read(checkoutControllerProvider).quote, isNull);
  });

  test(
    'dispose durante create impedisce completion e side effect tardivi',
    () async {
      final response = Completer<CheckoutRemoteResponse>();
      final repository = FakeCheckoutRepository()
        ..createOutcomes.add(response.future);
      final store = MemoryCheckoutDraftStore();
      final container = _container(repository: repository, store: store);
      await _waitFor(
        container,
        (state) => state.status == CheckoutViewStatus.ready,
      );
      await _reachReview(container);

      final operation = container
          .read(checkoutControllerProvider.notifier)
          .createQuote();
      await _waitFor(container, (_) => repository.createRequests.isNotEmpty);
      final savesBeforeCompletion = store.saveCalls;
      container.dispose();
      response.complete(
        checkoutTestResponse(quote: checkoutTestQuoteSnapshot()),
      );
      await operation;

      expect(store.saveCalls, savesBeforeCompletion);
    },
  );
}

ProviderContainer _container({
  required FakeCheckoutRepository repository,
  MemoryCheckoutDraftStore? store,
  Future<void> Function()? onCartRefresh,
  CustomerCartSnapshot? cart,
  StateProvider<CartState>? cartStateProvider,
  CustomerAccountState? accountState,
  StateProvider<CustomerAccountState>? accountProvider,
  Future<void> Function()? onAccountRetry,
  DeliveryContextState? deliveryContextState,
  StateProvider<AuthenticatedCustomer?>? identityProvider,
  ObservabilityPort? observability,
}) {
  final currentCart = cart ?? checkoutTestCart();
  final address = checkoutTestCustomerAddress();
  return ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(_config()),
      customerAccountIdentityProvider.overrideWith((ref) {
        final provider = identityProvider;
        return provider == null ? _identity() : ref.watch(provider);
      }),
      checkoutCartStateProvider.overrideWith(
        (ref) => cartStateProvider == null
            ? CartState(
                status: CartViewStatus.ready,
                isAuthenticated: true,
                snapshot: currentCart,
              )
            : ref.watch(cartStateProvider),
      ),
      if (onAccountRetry != null)
        checkoutAccountRetryProvider.overrideWithValue(onAccountRetry),
      checkoutAccountStateProvider.overrideWith(
        (ref) => accountProvider != null
            ? ref.watch(accountProvider)
            : accountState ??
                  CustomerAccountState(
                    status: CustomerAccountStatus.ready,
                    snapshot: CustomerAccountSnapshot(
                      profile: null,
                      addresses: [address],
                      deletionRequest: null,
                      loadedAt: checkoutTestNow,
                    ),
                  ),
      ),
      deliveryContextControllerProvider.overrideWith(
        TestDeliveryContextController.new,
      ),
      if (deliveryContextState != null)
        checkoutDeliveryContextStateProvider.overrideWithValue(
          deliveryContextState,
        ),
      checkoutCartRefreshProvider.overrideWithValue(
        onCartRefresh ?? () async {},
      ),
      checkoutRepositoryProvider.overrideWithValue(repository),
      checkoutDraftStoreProvider.overrideWithValue(
        store ?? MemoryCheckoutDraftStore(),
      ),
      checkoutClockProvider.overrideWithValue(() => checkoutTestNow),
      customerIdempotencyKeyFactoryProvider.overrideWithValue(
        () => checkoutTestKey,
      ),
      if (observability != null)
        observabilityProvider.overrideWithValue(observability),
    ],
  );
}

Future<void> _reachReview(ProviderContainer container) async {
  final controller = container.read(checkoutControllerProvider.notifier);
  await controller.selectMode(CheckoutFulfillmentMode.pickup);
  await controller.nextStep();
  await controller.selectPickupPoint(checkoutTestPoint);
  await controller.nextStep();
  await controller.selectSlot(checkoutTestPickupSlot);
  await controller.nextStep();
  await controller.selectPaymentMethod(CheckoutPaymentMethod.payAtPickup);
}

Future<void> _reachConfirmedQuote(ProviderContainer container) async {
  await _reachReview(container);
  final controller = container.read(checkoutControllerProvider.notifier);
  await controller.createQuote();
  await controller.confirmQuote();
}

CustomerCartSnapshot _initialGuestCart() {
  final original = checkoutTestCart();
  return CustomerCartSnapshot(
    shopSlug: original.shopSlug,
    version: 1,
    items: [for (final line in original.items) line.copyWith(isGuest: true)],
    source: CartSource.guest,
    quoteStatus: original.quoteStatus,
    requiresCustomerReview: original.requiresCustomerReview,
    subtotalClp: original.subtotalClp,
    idempotent: false,
  );
}

CustomerCartSnapshot _accountCartAtVersion(int version) {
  final original = checkoutTestCart();
  return CustomerCartSnapshot(
    shopSlug: original.shopSlug,
    version: version,
    items: original.items,
    source: CartSource.account,
    quoteStatus: original.quoteStatus,
    requiresCustomerReview: original.requiresCustomerReview,
    subtotalClp: original.subtotalClp,
    idempotent: original.idempotent,
  );
}

CustomerCartSnapshot _emptyAccountCart() => CustomerCartSnapshot(
  shopSlug: 'storefront-test',
  version: 8,
  items: const [],
  source: CartSource.account,
  quoteStatus: CartQuoteStatus.indicative,
  requiresCustomerReview: false,
  subtotalClp: 0,
  idempotent: true,
);

const _nextUnavailablePublication = '50000000-0000-4000-8000-000000000002';

CustomerCartSnapshot _unavailableAccountCart() => CustomerCartSnapshot(
  shopSlug: 'storefront-test',
  version: 9,
  items: const [
    CartLine(
      publicationId: _nextUnavailablePublication,
      publicName: 'Prossimo articolo non disponibile',
      quantity: 1,
      priceClp: 900,
      snapshotPriceClp: 900,
      availability: StorefrontAvailability.unavailable,
      status: CartLineStatus.unavailable,
      changeType: CartLineChangeType.unavailable,
      isGuest: false,
    ),
  ],
  source: CartSource.account,
  quoteStatus: CartQuoteStatus.indicative,
  requiresCustomerReview: true,
  subtotalClp: 0,
  idempotent: true,
);

Future<CheckoutState> _waitFor(
  ProviderContainer container,
  bool Function(CheckoutState state) predicate,
) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    final state = container.read(checkoutControllerProvider);
    if (predicate(state)) return state;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  throw TestFailure(
    'Checkout state non raggiunto: '
    '${container.read(checkoutControllerProvider).status}',
  );
}

AppConfig _config() => AppConfig.fromValues(
  appEnvironment: 'staging',
  supabaseUrl: 'https://staging.example.invalid',
  supabasePublishableKey: 'sb_publishable_staging',
  authRedirectUri: AppConfig.allowedAuthRedirectUri,
  googleAuthEnabled: 'false',
  storefrontShopSlug: 'storefront-test',
);

AuthenticatedCustomer _identity({String subjectId = checkoutTestOwner}) =>
    AuthenticatedCustomer.fromUntrustedIdentity(
      subjectId: subjectId,
      email: 'customer@example.invalid',
      metadata: const {'name': 'Cliente Uno'},
    );
