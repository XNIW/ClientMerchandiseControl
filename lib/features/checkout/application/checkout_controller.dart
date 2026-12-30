import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/observability/observability_event.dart';
import '../../../core/observability/observability_providers.dart';
import '../../../core/time/app_scheduler.dart';
import '../../account/application/customer_account_controller.dart';
import '../../account/application/customer_account_providers.dart';
import '../../account/domain/customer_account_models.dart';
import '../../cart/application/cart_state.dart';
import '../../cart/domain/cart_models.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_state.dart';
import '../../delivery_context/application/delivery_context_controller.dart';
import '../../delivery_context/domain/delivery_context_models.dart';
import '../../orders/application/customer_order_controller.dart';
import '../domain/checkout_failure.dart';
import '../domain/checkout_models.dart';
import 'checkout_providers.dart';
import 'checkout_state.dart';

final checkoutControllerProvider =
    NotifierProvider<CheckoutController, CheckoutState>(CheckoutController.new);

final class CheckoutController extends Notifier<CheckoutState> {
  CheckoutState? _lastState;
  String? _contextKey;
  String? _ownerSubjectId;
  String? _shopSlug;
  Future<void>? _operation;
  var _preparingCheckout = false;
  var _generation = 0;
  int? _settlingOrderGeneration;
  var _disposed = false;

  @override
  CheckoutState build() {
    _disposed = false;
    ref.onDispose(() {
      // Riverpod esegue onDispose anche al rebuild di uno snapshot
      // equivalente. Solo un cambio di contesto invalida il salvataggio.
      _disposed = true;
    });
    ref.listen(authControllerProvider, (previous, next) {
      String? owner(AuthState? value) => switch (value) {
        AuthAuthenticated(:final customer) => customer.subjectId,
        _ => null,
      };
      if (owner(previous) != owner(next)) {
        // Ogni confine Auth invalida anche A-B-A prima del rebuild successivo.
        ++_generation;
        _ownerSubjectId = null;
        _shopSlug = null;
        _contextKey = null;
        _lastState = null;
        state = CheckoutState.loading();
        ref.invalidateSelf();
      }
    });
    ref.listen(
      appConfigProvider.select((config) => config.storefrontShopSlug),
      (previous, next) {
        if (previous == next) return;
        ++_generation;
        _ownerSubjectId = null;
        _shopSlug = null;
        _contextKey = null;
        _lastState = null;
        state = CheckoutState.loading();
        ref.invalidateSelf();
      },
    );
    final config = ref.watch(appConfigProvider);
    final subjectId = ref.watch(
      customerAccountIdentityProvider.select((identity) => identity?.subjectId),
    );
    final identity = subjectId == null
        ? null
        : ref.read(customerAccountIdentityProvider);
    final nextOwner = identity?.subjectId;
    final nextShop = config.storefrontShopSlug;
    if (_ownerSubjectId != nextOwner || _shopSlug != nextShop) {
      // Anche i rami loading/guest/config invalida devono chiudere lo scope.
      ++_generation;
      _ownerSubjectId = nextOwner;
      _shopSlug = nextShop;
      _contextKey = null;
      _lastState = null;
    }
    final cartState = ref.watch(checkoutCartStateProvider);
    final accountState = ref.watch(checkoutAccountStateProvider);
    final deliveryContextState = ref.watch(
      checkoutDeliveryContextStateProvider,
    );
    final deliveryContext = deliveryContextState.context;
    final shopSlug = config.storefrontShopSlug;
    final cart = cartState.snapshot;
    final remembered = _lastState;
    final rememberedOrder = remembered?.order;
    final sameOwnerShop =
        identity != null &&
        shopSlug != null &&
        _ownerSubjectId == identity.subjectId &&
        _shopSlug == shopSlug &&
        (_contextKey?.startsWith('$shopSlug|${identity.subjectId}|') ?? false);
    if (sameOwnerShop &&
        rememberedOrder != null &&
        rememberedOrder.shopSlug == shopSlug) {
      // La receipt resta definitiva finché l'utente avvia una nuova spesa.
      return remembered!;
    }

    // L'ACK appartiene all'account e al negozio. Durante la persistenza
    // e la rilettura per ID, il carrello può essere già stato svuotato.
    if (sameOwnerShop &&
        remembered != null &&
        _settlingOrderGeneration == _generation) {
      return remembered;
    }
    final rememberedPending = remembered?.pendingOperation;
    if (sameOwnerShop &&
        rememberedPending?.kind == CheckoutPendingOperationKind.order) {
      // Un cambio del nuovo cart non avvia un replay parallelo dell'intent.
      ++_generation;
      final active = _operation;
      final recovery = remembered!.copyWith(
        cart: cart?.shopSlug == shopSlug && cart?.source == CartSource.account
            ? cart
            : remembered.cart,
        isBusy: active != null,
        failureKind:
            active == null &&
                remembered.failureKind != CheckoutFailureKind.conflict
            ? CheckoutFailureKind.timeout
            : remembered.failureKind,
      );
      _lastState = recovery;
      final recoveryContext = _captureContext();
      if (active != null && recoveryContext != null) {
        _finishOrderTransport(
          active,
          recoveryContext,
          rememberedPending!.idempotencyKey,
        );
      }
      return recovery;
    }

    if (shopSlug == null) {
      return _remember(
        CheckoutState.failure(
          failureKind: CheckoutFailureKind.invalidInput,
          cart: cart,
        ),
      );
    }
    if (identity != null &&
        (cart == null ||
            cart.shopSlug != shopSlug ||
            cart.source != CartSource.account)) {
      // Il journal ordine è owner/shop scoped e non richiede un nuovo cart.
      // Uno snapshot guest non diventa il cart account dell'intent precedente.
      final nextContext =
          '$shopSlug|${identity.subjectId}|journal|'
          '${cartState.status.name}|${cartState.failureKind?.name}|'
          '${cart?.shopSlug}|${cart?.source.name}|${cart?.version}';
      if (_contextKey == nextContext && _lastState != null) {
        return _lastState!;
      }
      _contextKey = nextContext;
      final loading = CheckoutState.loading();
      _lastState = loading;
      final generation = ++_generation;
      scheduleMicrotask(
        () => _loadReceipt(generation, cart: null, preflightOnly: true),
      );
      return loading;
    }
    if (cart == null || cart.shopSlug != shopSlug) {
      return _remember(CheckoutState.loading());
    }
    if (cart.isEmpty && identity == null) {
      return _remember(
        CheckoutState.failure(
          failureKind: CheckoutFailureKind.cartUnavailable,
          cart: cart,
        ),
      );
    }
    if (identity == null) {
      _ownerSubjectId = null;
      _shopSlug = shopSlug;
      _contextKey = '$shopSlug|guest|${cart.version}';
      return _remember(CheckoutState.authRequired(cart));
    }
    if (cart.source != CartSource.account) {
      return _remember(CheckoutState.loading(cart: cart));
    }
    _ownerSubjectId = identity.subjectId;
    _shopSlug = shopSlug;
    if (cart.isEmpty || cart.unavailableItemCount > 0) {
      final rememberedOrder = _lastState?.order;
      if (rememberedOrder != null &&
          rememberedOrder.shopSlug == shopSlug &&
          (_contextKey?.startsWith('$shopSlug|${identity.subjectId}|') ??
              false)) {
        return _lastState!;
      }
      final nextContext =
          '$shopSlug|${identity.subjectId}|receipt|${cart.version}';
      if (_contextKey == nextContext && _lastState != null) {
        return _lastState!;
      }
      _contextKey = nextContext;
      final loading = CheckoutState.loading(cart: cart);
      _lastState = loading;
      final generation = ++_generation;
      scheduleMicrotask(() => _loadReceipt(generation, cart: cart));
      return loading;
    }
    final accountSnapshot = accountState.snapshot;
    final checkoutContextReady =
        accountSnapshot != null &&
        !(deliveryContextState.status == DeliveryContextViewStatus.loading &&
            deliveryContext == null);
    final addresses = accountSnapshot?.addresses ?? const <CustomerAddress>[];
    final addressRevision = [
      for (final address in addresses) '${address.id}:${address.updatedAt}',
    ].join('|');
    final deliveryRevision = deliveryContext == null
        ? 'none'
        : '${deliveryContext.mode.name}:${deliveryContext.addressId}:'
              '${deliveryContext.pickupPointId}:${deliveryContext.version}:'
              '${deliveryContext.serviceabilityStatus.name}:'
              '${deliveryContext.selectedAt.microsecondsSinceEpoch}';
    final nextContext =
        '$shopSlug|${identity.subjectId}|${cart.version}|$addressRevision|'
        '$deliveryRevision|$checkoutContextReady|'
        '${accountSnapshot == null ? accountState.status.name : 'loaded'}';
    if (_contextKey == nextContext && _lastState != null) {
      return _lastState!;
    }
    _contextKey = nextContext;
    final loading = CheckoutState.loading(
      cart: cart,
    ).copyWith(addresses: addresses, deliveryContext: deliveryContext);
    _lastState = loading;
    final generation = ++_generation;
    scheduleMicrotask(
      () => _load(
        generation,
        cart: cart,
        addresses: addresses,
        deliveryContext: deliveryContext,
        restoreNotice: true,
        checkoutContextReady: checkoutContextReady,
      ),
    );
    return loading;
  }

  /// Soltanto il gesto sul journal visualizzato autorizza il replay.
  /// Una normale apertura della route ricostruisce solo lo stato pendente.
  Future<void> verifyFromCart(CheckoutLocalDraft shown) {
    final expected = shown.pendingOperation;
    if (shown.orderId != null ||
        expected == null ||
        expected.kind != CheckoutPendingOperationKind.order ||
        shown.ownerSubjectId != _ownerSubjectId ||
        shown.shopSlug != _shopSlug) {
      return Future.value();
    }
    if (state.status == CheckoutViewStatus.failure &&
        state.failureKind == CheckoutFailureKind.conflict &&
        _sameOrderAttempt(state.pendingOperation, expected)) {
      return Future.value();
    }
    return _serialize(() async {
      final generation = ++_generation;
      // Al rientro online può terminare la lettura del carrello vuoto.
      // La verifica esplicita usa il carrello del journal fino all'ACK.
      _settlingOrderGeneration = generation;
      try {
        await _loadReceipt(generation, cart: state.cart);
        if (!_isCurrent(generation)) return;
        final context = _captureContext();
        final pending = state.pendingOperation;
        if (context == null ||
            !_isCurrentContext(context) ||
            pending == null ||
            !_sameOrderAttempt(pending, expected)) {
          return;
        }
        await _executeOrder(pending, context);
      } finally {
        if (_settlingOrderGeneration == generation) {
          _settlingOrderGeneration = null;
        }
      }
    });
  }

  bool _sameOrderAttempt(
    CheckoutPendingOperation? current,
    CheckoutPendingOperation expected,
  ) =>
      current != null &&
      current.kind == expected.kind &&
      current.idempotencyKey == expected.idempotencyKey &&
      current.quoteId == expected.quoteId &&
      current.expectedQuoteVersion == expected.expectedQuoteVersion &&
      current.cartVersion == expected.cartVersion &&
      current.paymentMethod == expected.paymentMethod;

  Future<void> retry() {
    final context = _captureContext();
    if (context == null) return Future<void>.value();
    return _serialize(() async {
      if (!_isCurrentContext(context)) return;
      final pending = state.pendingOperation;
      if (pending != null) {
        switch (pending.kind) {
          case CheckoutPendingOperationKind.create:
            await _executeCreate(pending, context);
          case CheckoutPendingOperationKind.confirm:
            await _executeConfirm(pending, context);
          case CheckoutPendingOperationKind.order:
            if (state.status == CheckoutViewStatus.failure &&
                state.failureKind == CheckoutFailureKind.conflict) {
              return;
            }
            // Il journal può aver già ricevuto l'ID durante una transizione.
            CheckoutLocalDraft? draft;
            try {
              draft = await ref
                  .read(checkoutDraftStoreProvider)
                  .read(
                    ownerSubjectId: context.ownerSubjectId,
                    shopSlug: context.shopSlug,
                  );
            } on Object {
              if (_isCurrentContext(context)) {
                _publish(
                  state.copyWith(
                    failureKind: CheckoutFailureKind.unexpected,
                    isBusy: false,
                  ),
                );
              }
              return;
            }
            if (!_isCurrentContext(context)) return;
            if (draft?.orderId != null ||
                !_sameOrderAttempt(draft?.pendingOperation, pending)) {
              await _loadReceipt(context.generation, cart: state.cart);
              return;
            }
            await _executeOrder(pending, context);
        }
        return;
      }
      if (state.failureKind == CheckoutFailureKind.staleCart ||
          state.failureKind == CheckoutFailureKind.cartUnavailable) {
        await ref.read(checkoutCartRefreshProvider)();
        if (!_isCurrentContext(context)) return;
        final refreshed = ref.read(checkoutCartStateProvider);
        if (refreshed.status == CartViewStatus.ready &&
            refreshed.snapshot?.isEmpty == false &&
            refreshed.snapshot?.unavailableItemCount == 0) {
          _contextKey = null;
          ref.invalidateSelf();
        }
        return;
      }
      final account = ref.read(checkoutAccountStateProvider);
      if (account.snapshot == null &&
          (account.status == CustomerAccountStatus.failure ||
              account.status == CustomerAccountStatus.offline) &&
          state.cart?.isEmpty == false) {
        await ref.read(checkoutAccountRetryProvider)();
        return;
      }
      final cart = state.cart;
      if (cart == null) {
        await _loadReceipt(++_generation, cart: null, preflightOnly: true);
        return;
      }
      // Lo stato di errore non contiene indirizzi. Ripartire dai provider
      // osservati per questa sessione evita di azzerare il draft al retry.
      final delivery = ref.read(checkoutDeliveryContextStateProvider);
      await _load(
        ++_generation,
        cart: cart,
        addresses: account.snapshot?.addresses ?? const [],
        deliveryContext: delivery.context,
        restoreNotice: false,
        checkoutContextReady:
            account.snapshot != null &&
            !(delivery.status == DeliveryContextViewStatus.loading &&
                delivery.context == null),
      );
    });
  }

  bool get _hasPendingOrder =>
      state.pendingOperation?.kind == CheckoutPendingOperationKind.order;

  /// La disponibilità può cambiare senza che il cliente cambi destinazione.
  /// Rilegge le opzioni e il draft, senza ripetere una mutazione pendente.
  Future<void> refreshSlots() {
    final cart = state.cart;
    if (cart == null ||
        state.step != CheckoutStep.slot ||
        state.selectableSlots.isNotEmpty ||
        state.isBusy ||
        state.hasPendingRetry ||
        state.hasOrder) {
      return Future<void>.value();
    }
    return _serialize(
      () => _load(
        ++_generation,
        cart: cart,
        addresses: state.addresses,
        deliveryContext: state.deliveryContext,
        restoreNotice: false,
      ),
    );
  }

  Future<void> selectMode(CheckoutFulfillmentMode mode) async {
    final options = state.options;
    if (state.isBusy || options == null || !options.isEnabled(mode)) return;
    await _replaceDraftState(
      state.copyWith(
        selection: _selectionForMode(mode, state.deliveryContext),
        quote: null,
        pendingOperation: null,
        failureKind: null,
        notice: null,
      ),
    );
  }

  Future<void> selectPickupPoint(String pointId) async {
    if (_hasPendingOrder) return;
    final options = state.options;
    final mode = state.selection.mode;
    if (state.isBusy ||
        options?.pickupPoint(pointId) == null ||
        (mode != CheckoutFulfillmentMode.pickup &&
            mode != CheckoutFulfillmentMode.reservation)) {
      return;
    }
    if (mode == CheckoutFulfillmentMode.reservation) {
      await _replaceDraftState(
        state.copyWith(
          selection: CheckoutSelection(mode: mode, pickupPointId: pointId),
          quote: null,
          pendingOperation: null,
          failureKind: null,
          notice: null,
        ),
      );
      return;
    }
    if (state.deliveryContext?.mode == CustomerDeliveryMode.pickup &&
        state.deliveryContext?.pickupPointId == pointId &&
        state.selection.pickupPointId == pointId) {
      return;
    }
    await ref
        .read(deliveryContextControllerProvider.notifier)
        .selectPickup(pickupPointId: pointId);
  }

  Future<void> selectAddress(String addressId) async {
    if (_hasPendingOrder) return;
    if (state.isBusy ||
        state.selection.mode != CheckoutFulfillmentMode.delivery ||
        !state.addresses.any((address) => address.id == addressId)) {
      return;
    }
    if (state.deliveryContext?.mode == CustomerDeliveryMode.delivery &&
        state.deliveryContext?.addressId == addressId &&
        state.selection.addressId == addressId) {
      return;
    }
    await ref
        .read(deliveryContextControllerProvider.notifier)
        .selectAddress(addressId: addressId);
  }

  Future<void> selectSlot(String slotId) async {
    if (state.isBusy ||
        !state.selectableSlots.any((slot) => slot.id == slotId)) {
      return;
    }
    await _replaceDraftState(
      state.copyWith(
        selection: state.selection.copyWith(slotId: slotId),
        quote: null,
        pendingOperation: null,
        failureKind: null,
        notice: null,
      ),
    );
  }

  Future<void> selectPaymentMethod(CheckoutPaymentMethod method) async {
    final mode = state.selection.mode;
    if (state.isBusy ||
        state.pendingOperation != null ||
        mode == null ||
        !(state.paymentOptions?.isEnabled(method, mode) ?? false)) {
      return;
    }
    await _replaceDraftState(
      state.copyWith(
        selection: state.selection.copyWith(paymentMethod: method),
        order: null,
        failureKind: null,
        notice: null,
      ),
    );
  }

  Future<void> nextStep() async {
    if (state.isBusy) return;
    final next = switch (state.step) {
      CheckoutStep.mode when state.selection.mode != null =>
        CheckoutStep.destination,
      CheckoutStep.destination when _hasDestination(state) => CheckoutStep.slot,
      CheckoutStep.slot when state.selection.slotId != null =>
        CheckoutStep.review,
      _ => null,
    };
    if (next == null) return;
    await _replaceDraftState(
      state.copyWith(step: next, failureKind: null, notice: null),
    );
  }

  Future<void> previousStep() async {
    if (state.isBusy || state.hasOrder || state.options == null) return;
    final previous = switch (state.step) {
      CheckoutStep.mode => null,
      CheckoutStep.destination => CheckoutStep.mode,
      CheckoutStep.slot => CheckoutStep.destination,
      CheckoutStep.review => CheckoutStep.slot,
      CheckoutStep.confirmation => CheckoutStep.review,
    };
    if (previous == null) return;
    await _replaceDraftState(
      state.copyWith(step: previous, failureKind: null, notice: null),
    );
  }

  Future<void> createQuote() {
    final context = _captureContext();
    if (context == null) return Future<void>.value();
    return _serialize(() async {
      if (!_isCurrentContext(context)) return;
      if (_hasPendingOrder || state.hasOrder) return;
      final cart = state.cart;
      if (cart == null || !_selectionComplete(state)) return;
      final existing = state.pendingOperation;
      final pending =
          existing?.kind == CheckoutPendingOperationKind.create &&
              existing?.cartVersion == cart.version
          ? existing!
          : CheckoutPendingOperation(
              kind: CheckoutPendingOperationKind.create,
              idempotencyKey: ref.read(customerIdempotencyKeyFactoryProvider)(),
              cartVersion: cart.version,
            );
      final pendingState = state.copyWith(
        pendingOperation: pending,
        failureKind: null,
        notice: null,
      );
      _publish(state.copyWith(isBusy: true));
      if (!await _persist(pendingState, context: context)) return;
      _publish(pendingState);
      await _executeCreate(pending, context);
    });
  }

  Future<void> confirmQuote() {
    final context = _captureContext();
    if (context == null) return Future<void>.value();
    return _serialize(() async {
      if (!_isCurrentContext(context)) return;
      if (_hasPendingOrder || state.hasOrder) return;
      final quote = state.quote;
      final cart = state.cart;
      if (quote == null || cart == null || quote.isExpired) return;
      final existing = state.pendingOperation;
      final pending =
          existing?.kind == CheckoutPendingOperationKind.confirm &&
              existing?.quoteId == quote.id &&
              existing?.expectedQuoteVersion == quote.quoteVersion
          ? existing!
          : CheckoutPendingOperation(
              kind: CheckoutPendingOperationKind.confirm,
              idempotencyKey: ref.read(customerIdempotencyKeyFactoryProvider)(),
              cartVersion: cart.version,
              quoteId: quote.id,
              expectedQuoteVersion: quote.quoteVersion,
            );
      final pendingState = state.copyWith(
        pendingOperation: pending,
        failureKind: null,
        notice: null,
      );
      _publish(state.copyWith(isBusy: true));
      if (!await _persist(pendingState, context: context)) return;
      _publish(pendingState);
      await _executeConfirm(pending, context);
    });
  }

  Future<void> createOrder() {
    final context = _captureContext();
    if (context == null) return Future<void>.value();
    return _serialize(() async {
      if (!_isCurrentContext(context)) return;
      final quote = state.quote;
      final cart = state.cart;
      if (quote == null ||
          cart == null ||
          !quote.isConfirmed ||
          !state.hasValidPaymentSelection ||
          state.hasOrder) {
        return;
      }
      // Un secondo tap può arrivare dopo un errore immediato e prima
      // del rebuild. Solo l'azione esplicita di retry riusa il journal.
      if (state.pendingOperation != null) return;
      final pending = CheckoutPendingOperation(
        kind: CheckoutPendingOperationKind.order,
        idempotencyKey: ref.read(customerIdempotencyKeyFactoryProvider)(),
        cartVersion: cart.version,
        quoteId: quote.id,
        expectedQuoteVersion: quote.quoteVersion,
        paymentMethod: state.selection.paymentMethod,
      );
      final pendingState = state.copyWith(
        pendingOperation: pending,
        failureKind: null,
        notice: null,
      );
      _publish(state.copyWith(isBusy: true));
      if (!await _persist(pendingState, context: context)) return;
      _publish(pendingState);
      await _executeOrder(pending, context);
    });
  }

  /// Prepara un ingresso dal carrello senza cancellarne le righe.
  /// Un ordine in attesa conserva il draft e apre il percorso di recupero.
  /// Una receipt locale viene chiusa soltanto dopo il clear scoped riuscito.
  Future<bool> prepareCheckoutFromCart({bool continueShopping = false}) async {
    if (_disposed || _preparingCheckout) {
      return false;
    }
    final context = _captureContext();
    if (context == null) {
      return state.status == CheckoutViewStatus.authRequired &&
          ref.read(customerAccountIdentityProvider) == null &&
          ref.read(appConfigProvider).storefrontShopSlug ==
              state.cart?.shopSlug;
    }
    bool currentScope() {
      if (_disposed) {
        return false;
      }
      final owner = ref.read(customerAccountIdentityProvider)?.subjectId;
      final shop = ref.read(appConfigProvider).storefrontShopSlug;
      return _isCurrentContext(context) &&
          owner == context.ownerSubjectId &&
          shop == context.shopSlug;
    }

    bool usableCart(CartState cart) =>
        cart.status == CartViewStatus.ready &&
        !cart.isBusy &&
        !cart.hasPendingRetry &&
        cart.snapshot?.source == CartSource.account &&
        cart.snapshot?.shopSlug == context.shopSlug;

    if (!currentScope()) {
      return false;
    }
    if (_hasPendingOrder) {
      return true;
    }
    // Se il refresh post-ordine è fallito, l'utente può comunque tornare al
    // catalogo. Il carrello successivo potrà chiudere la ricevuta solo dopo
    // una lettura valida e un clear riuscito nello stesso scope.
    if (continueShopping &&
        state.hasOrder &&
        !usableCart(ref.read(checkoutCartStateProvider))) {
      return true;
    }
    // Non interferisce con una richiesta corrente; Checkout ne mostra l'esito.
    if (_operation != null) {
      return !state.hasOrder;
    }
    _preparingCheckout = true;
    var prepared = false;
    try {
      await _serialize(() async {
        if (!currentScope()) {
          return;
        }
        try {
          // Legge anche il draft durabile: la receipt potrebbe non essere ancora
          // ripristinata nel controller al primo ingresso dal carrello.
          final draft = await ref
              .read(checkoutDraftStoreProvider)
              .read(
                ownerSubjectId: context.ownerSubjectId,
                shopSlug: context.shopSlug,
              );
          if (!currentScope()) {
            return;
          }
          if (_hasPendingOrder ||
              draft?.pendingOperation?.kind ==
                  CheckoutPendingOperationKind.order) {
            prepared = true;
            return;
          }
          if (!state.hasOrder && draft?.orderId == null) {
            prepared = true;
            return;
          }
          if (!usableCart(ref.read(checkoutCartStateProvider))) {
            return;
          }
          await ref
              .read(checkoutDraftStoreProvider)
              .clear(
                ownerSubjectId: context.ownerSubjectId,
                shopSlug: context.shopSlug,
              );
          if (!currentScope()) {
            return;
          }
          ref.invalidate(checkoutRecoveryProvider);
          final cart = ref.read(checkoutCartStateProvider);
          final addresses =
              ref.read(checkoutAccountStateProvider).snapshot?.addresses ??
              const <CustomerAddress>[];
          final deliveryContext = ref
              .read(checkoutDeliveryContextStateProvider)
              .context;
          if (!currentScope() || !usableCart(cart)) {
            return;
          }
          _contextKey = null;
          _publish(
            CheckoutState.loading(
              cart: cart.snapshot,
            ).copyWith(addresses: addresses, deliveryContext: deliveryContext),
          );
          // Un nuovo build rivalida opzioni e selezione con il cart corrente.
          ref.invalidateSelf();
          prepared = true;
        } on Object {
          if (!currentScope()) {
            return;
          }
          _publish(
            state.copyWith(
              failureKind: CheckoutFailureKind.unexpected,
              isBusy: false,
            ),
          );
        }
      });
      return prepared;
    } finally {
      _preparingCheckout = false;
    }
  }

  Future<void> restart() {
    final context = _captureContext();
    if (context == null) return Future<void>.value();
    return _serialize(() async {
      if (!_isCurrentContext(context)) return;
      if (_hasPendingOrder || state.options == null) return;
      try {
        await ref
            .read(checkoutDraftStoreProvider)
            .clear(
              ownerSubjectId: context.ownerSubjectId,
              shopSlug: context.shopSlug,
            );
        if (!_isCurrentContext(context)) return;
        ref.invalidate(checkoutRecoveryProvider);
        _publish(
          state.copyWith(
            step: CheckoutStep.mode,
            selection: const CheckoutSelection(),
            quote: null,
            order: null,
            pendingOperation: null,
            failureKind: null,
            notice: null,
          ),
        );
      } on Object {
        if (!_isCurrentContext(context)) return;
        _publish(
          state.copyWith(
            failureKind: CheckoutFailureKind.unexpected,
            isBusy: false,
          ),
        );
      }
    });
  }

  void clearNotice() {
    _publish(state.copyWith(notice: null));
  }

  Future<void> _load(
    int generation, {
    required CustomerCartSnapshot cart,
    required List<CustomerAddress> addresses,
    required CustomerDeliveryContext? deliveryContext,
    required bool restoreNotice,
    bool checkoutContextReady = true,
    bool slotRejected = false,
  }) async {
    final owner = _ownerSubjectId;
    final shop = _shopSlug;
    if (owner == null || shop == null) return;
    final context = _CheckoutContext(
      ownerSubjectId: owner,
      shopSlug: shop,
      generation: generation,
    );
    if (!_isCurrentContext(context)) return;
    _publish(
      CheckoutState.loading(
        cart: cart,
      ).copyWith(addresses: addresses, deliveryContext: deliveryContext),
    );
    try {
      final draft = await ref
          .read(checkoutDraftStoreProvider)
          .read(ownerSubjectId: owner, shopSlug: shop);
      if (!_isCurrentContext(context)) return;
      if (_restorePendingOrder(
        draft,
        context: context,
        cart: cart,
        addresses: addresses,
        options: null,
        paymentOptions: null,
        deliveryContext: deliveryContext,
      )) {
        return;
      }
      if (await _restoreConfirmedOrder(
        draft,
        context: context,
        cart: cart,
        addresses: addresses,
        deliveryContext: deliveryContext,
        restoreNotice: restoreNotice,
      )) {
        return;
      }
      if (!_isCurrentContext(context)) return;
      if (!checkoutContextReady) {
        final account = ref.read(checkoutAccountStateProvider);
        if (account.snapshot == null &&
            (account.status == CustomerAccountStatus.failure ||
                account.status == CustomerAccountStatus.offline)) {
          _publish(
            CheckoutState.failure(
              failureKind: account.status == CustomerAccountStatus.offline
                  ? CheckoutFailureKind.offline
                  : CheckoutFailureKind.unavailable,
              cart: cart,
            ),
          );
          return;
        }
        _publish(
          CheckoutState.loading(
            cart: cart,
          ).copyWith(addresses: addresses, deliveryContext: deliveryContext),
        );
        return;
      }
      final results = await Future.wait<Object?>([
        ref.read(checkoutRepositoryProvider).loadOptions(shopSlug: shop),
        ref.read(checkoutRepositoryProvider).loadPaymentOptions(shopSlug: shop),
      ]);
      if (!_isCurrentContext(context)) return;
      final options = results[0]! as StorefrontFulfillmentOptions;
      final paymentOptions = results[1]! as StorefrontPaymentOptions;
      if (options.status != FulfillmentOptionsStatus.ok ||
          !options.modes.any((mode) => mode.enabled) ||
          paymentOptions.status != PaymentOptionsStatus.ok ||
          !paymentOptions.methods.any((method) => method.enabled)) {
        _publish(
          CheckoutState.failure(
            failureKind: CheckoutFailureKind.unavailable,
            cart: cart,
          ),
        );
        return;
      }
      // La versione riparte da 1 quando si elimina l'indirizzo. Solo
      // selectedAt cambia a ogni nuova selezione, anche dopo la ricreazione
      // del contesto. serverTime cambia anche a una semplice rilettura.
      final rejected = draft?.rejectedDeliverySelectedAt;
      final blocked =
          rejected != null &&
          (deliveryContext == null ||
              !deliveryContext.selectedAt.isAfter(rejected));
      final currentDelivery = blocked ? null : deliveryContext;
      final selection = _sanitizeSelection(
        draft?.selection ?? const CheckoutSelection(),
        options,
        paymentOptions,
        addresses,
        currentDelivery,
      );
      final previous = draft?.selection;
      final sameDestination =
          previous == null ||
          (previous.mode == selection.mode &&
              previous.pickupPointId == selection.pickupPointId &&
              previous.addressId == selection.addressId &&
              previous.slotId == selection.slotId &&
              (previous.deliveryContextVersion == null ||
                  previous.deliveryContextVersion ==
                      selection.deliveryContextVersion));
      CheckoutQuote? quote;
      CheckoutFailureKind? restoreFailure;
      if (draft?.quoteId != null) {
        try {
          final response = await ref
              .read(checkoutRepositoryProvider)
              .readQuote(
                shopSlug: shop,
                cartVersion: cart.version,
                quoteId: draft!.quoteId!,
              );
          if (!_isCurrentContext(context)) return;
          quote = response.quote;
          if (quote == null) {
            restoreFailure = _failureFor(response.status);
          } else if (quote.status == CheckoutQuoteStatus.consumed ||
              quote.status == CheckoutQuoteStatus.invalidated ||
              quote.cartVersion != cart.version ||
              !sameDestination ||
              quote.fulfillmentMode != selection.mode ||
              quote.addressId != selection.addressId ||
              quote.pickupPointId != selection.pickupPointId ||
              quote.slotId != selection.slotId ||
              (selection.mode == CheckoutFulfillmentMode.delivery &&
                  quote.deliveryZoneId != deliveryContext?.deliveryZoneId)) {
            quote = null;
            restoreFailure = CheckoutFailureKind.staleCart;
          } else if (quote.isExpired) {
            restoreFailure = CheckoutFailureKind.expired;
          }
        } on CheckoutRepositoryException catch (error) {
          restoreFailure = error.kind;
        }
      }
      final step = _sanitizeStep(
        draft?.step ?? CheckoutStep.mode,
        selection,
        quote,
      );
      final pendingOperation = _sanitizePendingOperation(
        sameDestination ? draft?.pendingOperation : null,
        cartVersion: cart.version,
        selection: selection,
        quote: quote,
      );
      final ready = CheckoutState(
        status: CheckoutViewStatus.ready,
        step: step,
        selection: selection,
        addresses: addresses,
        cart: cart,
        options: options,
        paymentOptions: paymentOptions,
        deliveryContext: currentDelivery,
        rejectedDeliverySelectedAt: blocked ? rejected : null,
        quote: quote,
        pendingOperation: pendingOperation,
        failureKind:
            restoreFailure ??
            (slotRejected ? CheckoutFailureKind.slotUnavailable : null),
        notice: restoreNotice && draft != null
            ? CheckoutNoticeKind.restored
            : null,
      );
      if (!await _persist(ready, context: context)) return;
      _publish(ready);
    } on CheckoutRepositoryException catch (error) {
      if (_isCurrentContext(context)) {
        _publish(CheckoutState.failure(failureKind: error.kind, cart: cart));
      }
    } on Object {
      if (_isCurrentContext(context)) {
        _publish(
          CheckoutState.failure(
            failureKind: CheckoutFailureKind.unexpected,
            cart: cart,
          ),
        );
      }
    }
  }

  Future<void> _loadReceipt(
    int generation, {
    required CustomerCartSnapshot? cart,
    bool preflightOnly = false,
  }) async {
    final owner = _ownerSubjectId;
    final shop = _shopSlug;
    if (owner == null || shop == null) return;
    final context = _CheckoutContext(
      ownerSubjectId: owner,
      shopSlug: shop,
      generation: generation,
    );
    if (!_isCurrentContext(context)) return;
    try {
      final draft = await ref
          .read(checkoutDraftStoreProvider)
          .read(ownerSubjectId: owner, shopSlug: shop);
      if (!_isCurrentContext(context)) return;
      if (_restorePendingOrder(
        draft,
        context: context,
        cart: cart,
        addresses: const [],
        options: null,
        paymentOptions: null,
        deliveryContext: null,
      )) {
        return;
      }
      if (await _restoreConfirmedOrder(
        draft,
        context: context,
        cart: cart,
        addresses: const [],
        deliveryContext: null,
        restoreNotice: true,
      )) {
        return;
      }
      if (!_isCurrentContext(context)) return;
      if (preflightOnly) {
        final currentCart = ref.read(checkoutCartStateProvider);
        if (!_isCurrentContext(context)) return;
        _publish(
          currentCart.status == CartViewStatus.failure
              ? CheckoutState.failure(
                  failureKind: CheckoutFailureKind.cartUnavailable,
                  cart: cart,
                )
              : CheckoutState.loading(cart: cart),
        );
        return;
      }
      _publish(
        CheckoutState.failure(
          failureKind: CheckoutFailureKind.cartUnavailable,
          cart: cart,
        ),
      );
    } on CheckoutRepositoryException catch (error) {
      if (_isCurrentContext(context)) {
        _publish(CheckoutState.failure(failureKind: error.kind, cart: cart));
      }
    } on Object {
      if (_isCurrentContext(context)) {
        _publish(
          CheckoutState.failure(
            failureKind: CheckoutFailureKind.unexpected,
            cart: cart,
          ),
        );
      }
    }
  }

  void _finishOrderTransport(
    Future<void> active,
    _CheckoutContext context,
    String pendingKey,
  ) {
    void finish() {
      if (!_isCurrentContext(context) ||
          state.pendingOperation?.kind != CheckoutPendingOperationKind.order ||
          state.pendingOperation?.idempotencyKey != pendingKey ||
          state.hasOrder) {
        return;
      }
      // Il trasporto precedente è terminale. Un suo ACK invalidato non è
      // una receipt: l'intent resta disponibile per Retry con la stessa key.
      _publish(
        state.copyWith(isBusy: false, failureKind: CheckoutFailureKind.timeout),
      );
    }

    unawaited(
      active.then<void>(
        (_) => finish(),
        onError: (Object error, StackTrace stackTrace) => finish(),
      ),
    );
  }

  Future<bool> _restoreConfirmedOrder(
    CheckoutLocalDraft? draft, {
    required _CheckoutContext context,
    required CustomerCartSnapshot? cart,
    required List<CustomerAddress> addresses,
    required CustomerDeliveryContext? deliveryContext,
    required bool restoreNotice,
  }) async {
    if (!_isCurrentContext(context)) return true;
    final orderId = draft?.orderId;
    if (orderId == null) return false;
    final response = await ref
        .read(checkoutRepositoryProvider)
        .readOrder(shopSlug: context.shopSlug, orderId: orderId);
    if (!_isCurrentContext(context)) return true;
    final order = response.order;
    if (response.status != CheckoutOrderRemoteStatus.ok ||
        order == null ||
        order.id != orderId ||
        order.shopSlug != context.shopSlug) {
      _publish(
        CheckoutState.failure(
          failureKind: _failureForOrder(response.status),
          cart: cart,
        ),
      );
      return true;
    }
    // La receipt contiene fulfillment e pagamento server-authoritative;
    // non dipende dal discovery delle opzioni per un prossimo acquisto.
    final receipt = CheckoutState(
      status: CheckoutViewStatus.ready,
      step: CheckoutStep.confirmation,
      selection: draft!.selection,
      addresses: addresses,
      cart: cart,
      deliveryContext: deliveryContext,
      order: order,
      notice: restoreNotice ? CheckoutNoticeKind.restored : null,
    );
    if (await _persist(receipt, context: context)) {
      _publish(receipt);
    }
    return true;
  }

  bool _restorePendingOrder(
    CheckoutLocalDraft? draft, {
    required _CheckoutContext context,
    required CustomerCartSnapshot? cart,
    required List<CustomerAddress> addresses,
    required StorefrontFulfillmentOptions? options,
    required StorefrontPaymentOptions? paymentOptions,
    required CustomerDeliveryContext? deliveryContext,
  }) {
    if (!_isCurrentContext(context) || draft?.orderId != null) return false;
    final pending = draft?.pendingOperation;
    if (pending?.kind != CheckoutPendingOperationKind.order ||
        pending?.paymentMethod == null ||
        pending?.paymentMethod != draft?.selection.paymentMethod) {
      return false;
    }
    _publish(
      CheckoutState(
        status: CheckoutViewStatus.ready,
        step: CheckoutStep.confirmation,
        selection: draft!.selection,
        addresses: addresses,
        cart: cart,
        options: options,
        paymentOptions: paymentOptions,
        deliveryContext: deliveryContext,
        pendingOperation: pending,
        failureKind: CheckoutFailureKind.timeout,
        notice: CheckoutNoticeKind.restored,
      ),
    );
    return true;
  }

  Future<void> _executeCreate(
    CheckoutPendingOperation pending,
    _CheckoutContext context,
  ) async {
    if (!_isCurrentContext(context)) return;
    final shop = context.shopSlug;
    _publish(state.copyWith(isBusy: true, failureKind: null, notice: null));
    try {
      final response = await ref
          .read(checkoutRepositoryProvider)
          .createQuote(
            CheckoutQuoteCreateRequest(
              shopSlug: shop,
              cartVersion: pending.cartVersion,
              selection: state.selection,
              idempotencyKey: pending.idempotencyKey,
            ),
          );
      if (!_isCurrentContext(context)) return;
      final quote = response.quote;
      if (quote != null &&
          const {
            CheckoutRemoteStatus.quoted,
            CheckoutRemoteStatus.requiresReview,
            CheckoutRemoteStatus.confirmed,
          }.contains(response.status)) {
        final ready = state.copyWith(
          status: CheckoutViewStatus.ready,
          step: CheckoutStep.confirmation,
          quote: quote,
          pendingOperation: null,
          failureKind: null,
          notice: quote.requiresCustomerReview
              ? CheckoutNoticeKind.quoteChanged
              : null,
          isBusy: false,
        );
        await _persistAndPublish(ready, context);
        return;
      }
      await _publishDeterministicFailure(
        response,
        context: context,
        quote: quote,
      );
    } on CheckoutRepositoryException catch (error) {
      if (!_isCurrentContext(context)) return;
      _publish(
        state.copyWith(
          failureKind: error.kind,
          isBusy: false,
          pendingOperation:
              error.kind == CheckoutFailureKind.timeout ||
                  error.kind == CheckoutFailureKind.offline
              ? pending
              : null,
        ),
      );
    }
  }

  Future<void> _executeConfirm(
    CheckoutPendingOperation pending,
    _CheckoutContext context,
  ) async {
    if (!_isCurrentContext(context)) return;
    final quoteId = pending.quoteId;
    final expectedVersion = pending.expectedQuoteVersion;
    if (quoteId == null || expectedVersion == null) return;
    _publish(state.copyWith(isBusy: true, failureKind: null, notice: null));
    try {
      final response = await ref
          .read(checkoutRepositoryProvider)
          .confirmQuote(
            shopSlug: context.shopSlug,
            cartVersion: pending.cartVersion,
            quoteId: quoteId,
            expectedQuoteVersion: expectedVersion,
            idempotencyKey: pending.idempotencyKey,
          );
      if (!_isCurrentContext(context)) return;
      final quote = response.quote;
      if (response.status == CheckoutRemoteStatus.confirmed && quote != null) {
        final confirmed = state.copyWith(
          quote: quote,
          pendingOperation: null,
          failureKind: null,
          notice: CheckoutNoticeKind.confirmed,
          isBusy: false,
        );
        await _persistAndPublish(confirmed, context);
        return;
      }
      if (response.status == CheckoutRemoteStatus.requiresReview &&
          quote != null) {
        final changed = state.copyWith(
          quote: quote,
          pendingOperation: null,
          failureKind: null,
          notice: CheckoutNoticeKind.quoteChanged,
          isBusy: false,
        );
        await _persistAndPublish(changed, context);
        return;
      }
      await _publishDeterministicFailure(
        response,
        context: context,
        quote: quote,
      );
    } on CheckoutRepositoryException catch (error) {
      if (!_isCurrentContext(context)) return;
      _publish(
        state.copyWith(
          failureKind: error.kind,
          isBusy: false,
          pendingOperation:
              error.kind == CheckoutFailureKind.timeout ||
                  error.kind == CheckoutFailureKind.offline
              ? pending
              : null,
        ),
      );
    }
  }

  Future<void> _executeOrder(
    CheckoutPendingOperation pending,
    _CheckoutContext context,
  ) async {
    if (!_isCurrentContext(context)) return;
    final quoteId = pending.quoteId;
    final expectedVersion = pending.expectedQuoteVersion;
    final paymentMethod = pending.paymentMethod;
    if (quoteId == null || expectedVersion == null || paymentMethod == null) {
      _publish(
        state.copyWith(
          pendingOperation: null,
          failureKind: CheckoutFailureKind.paymentUnavailable,
          isBusy: false,
        ),
      );
      return;
    }
    _publish(state.copyWith(isBusy: true, failureKind: null, notice: null));
    try {
      final response = await ref
          .read(checkoutRepositoryProvider)
          .createOrder(
            shopSlug: context.shopSlug,
            cartVersion: pending.cartVersion,
            quoteId: quoteId,
            expectedQuoteVersion: expectedVersion,
            paymentMethod: paymentMethod,
            idempotencyKey: pending.idempotencyKey,
          );
      if (!_isCurrentContext(context)) return;
      final order = response.order;
      if (response.status == CheckoutOrderRemoteStatus.ok && order != null) {
        final receipt = state.copyWith(
          status: CheckoutViewStatus.ready,
          step: CheckoutStep.confirmation,
          order: order,
          pendingOperation: null,
          failureKind: null,
          notice: CheckoutNoticeKind.orderConfirmed,
          isBusy: false,
        );
        _settlingOrderGeneration = context.generation;
        try {
          if (response.idempotent || order.idempotent) {
            // Il replay restituisce il payload del primo commit, che può
            // precedere un annullamento. Fissare prima l'ID e poi rileggerlo.
            if (!await _persist(
              receipt,
              context: context,
              hideOrderOnFailure: true,
            )) {
              return;
            }
            _publish(CheckoutState.loading(cart: state.cart));
            await _loadReceipt(context.generation, cart: state.cart);
          } else {
            await _persistAndPublish(receipt, context);
          }
        } finally {
          if (_settlingOrderGeneration == context.generation) {
            _settlingOrderGeneration = null;
          }
        }
        if (!_isCurrentContext(context)) return;
        // La Home può aver già caricato la cronologia prima di questo ordine.
        // La sua rilettura è indipendente dalla conferma e dal carrello.
        if (ref.exists(customerOrderControllerProvider)) {
          unawaited(
            ref.read(customerOrderControllerProvider.notifier).refresh(),
          );
        }
        await ref.read(checkoutCartRefreshProvider)();
        return;
      }
      if (response.status == CheckoutOrderRemoteStatus.requiresReview) {
        final quoteResponse = await ref
            .read(checkoutRepositoryProvider)
            .readQuote(
              shopSlug: context.shopSlug,
              cartVersion: pending.cartVersion,
              quoteId: quoteId,
            );
        if (!_isCurrentContext(context)) return;
        final quote = quoteResponse.quote;
        final changed = state.copyWith(
          status: state.options == null
              ? CheckoutViewStatus.failure
              : CheckoutViewStatus.ready,
          quote: quote,
          order: null,
          pendingOperation: null,
          failureKind: quote == null
              ? CheckoutFailureKind.staleCart
              : state.options == null
              ? CheckoutFailureKind.conflict
              : null,
          notice: quote == null ? null : CheckoutNoticeKind.quoteChanged,
          isBusy: false,
        );
        await _persistAndPublish(changed, context);
        return;
      }
      await _publishOrderDeterministicFailure(response, context);
    } on CheckoutRepositoryException catch (error) {
      if (!_isCurrentContext(context)) return;
      _publish(
        state.copyWith(
          failureKind: error.kind,
          isBusy: false,
          // Una risposta non interpretabile o una sessione scaduta al retry
          // non escludono un commit precedente. Solo un esito tipizzato
          // può chiudere il journal di questa richiesta.
          pendingOperation: pending,
        ),
      );
    }
  }

  Future<void> _publishOrderDeterministicFailure(
    CheckoutOrderRemoteResponse response,
    _CheckoutContext context,
  ) async {
    if (!_isCurrentContext(context)) return;
    if (response.status == CheckoutOrderRemoteStatus.idempotencyConflict ||
        response.status == CheckoutOrderRemoteStatus.paymentMethodConflict) {
      // Una chiave in conflitto non identifica con certezza questo acquisto.
      _publish(
        state.copyWith(
          status: CheckoutViewStatus.failure,
          failureKind: CheckoutFailureKind.conflict,
          isBusy: false,
        ),
      );
      return;
    }
    final failure = _failureForOrder(response.status);
    if (failure == CheckoutFailureKind.slotUnavailable) {
      return _handleUnavailableSlot(context);
    }
    // Il replay precede il caricamento delle opzioni. In caso di rifiuto
    // il cliente può ricaricare il flusso o tornare al catalogo.
    final next = state.copyWith(
      status: state.options == null
          ? CheckoutViewStatus.failure
          : CheckoutViewStatus.ready,
      quote: switch (failure) {
        CheckoutFailureKind.expired ||
        CheckoutFailureKind.staleCart ||
        CheckoutFailureKind.cartUnavailable ||
        CheckoutFailureKind.invalidAddress ||
        CheckoutFailureKind.unsupportedZone ||
        CheckoutFailureKind.notFound => null,
        _ => state.quote,
      },
      order: null,
      pendingOperation: null,
      failureKind: failure,
      isBusy: false,
    );
    await _persistAndPublish(next, context);
    if (!_isCurrentContext(context)) return;
    if (failure == CheckoutFailureKind.staleCart ||
        failure == CheckoutFailureKind.cartUnavailable) {
      await ref.read(checkoutCartRefreshProvider)();
    }
  }

  Future<void> _publishDeterministicFailure(
    CheckoutRemoteResponse response, {
    required _CheckoutContext context,
    CheckoutQuote? quote,
  }) async {
    if (!_isCurrentContext(context)) return;
    final failure = _failureFor(response.status);
    if (failure == CheckoutFailureKind.slotUnavailable) {
      return _handleUnavailableSlot(context);
    }
    final changeAddress =
        failure == CheckoutFailureKind.unsupportedZone &&
        state.selection.mode == CheckoutFulfillmentMode.delivery;
    final next = state.copyWith(
      step: changeAddress ? CheckoutStep.destination : state.step,
      rejectedDeliverySelectedAt: changeAddress
          ? state.deliveryContext?.selectedAt
          : null,
      deliveryContext: changeAddress ? null : state.deliveryContext,
      selection: changeAddress
          ? const CheckoutSelection(mode: CheckoutFulfillmentMode.delivery)
          : state.selection,
      quote: changeAddress ? null : quote,
      pendingOperation: null,
      failureKind: failure,
      isBusy: false,
    );
    await _persistAndPublish(next, context);
    if (!_isCurrentContext(context)) return;
    if (failure == CheckoutFailureKind.staleCart) {
      await ref.read(checkoutCartRefreshProvider)();
    } else if (response.status == CheckoutRemoteStatus.staleContext) {
      await ref.read(deliveryContextControllerProvider.notifier).refresh();
    }
  }

  // Solo un rifiuto esplicito del server chiude il tentativo. Il draft deve
  // perdere fascia e preventivo anche se la rilettura successiva fallisce.
  Future<void> _handleUnavailableSlot(_CheckoutContext context) async {
    final cart = state.cart;
    final reload = cart != null && state.options != null;
    final cleared = state.copyWith(
      status: reload ? CheckoutViewStatus.loading : CheckoutViewStatus.failure,
      step: CheckoutStep.slot,
      selection: state.selection.copyWith(clearSlot: true),
      quote: null,
      order: null,
      pendingOperation: null,
      failureKind: CheckoutFailureKind.slotUnavailable,
      isBusy: false,
    );
    if (!await _persist(cleared, context: context, hideOrderOnFailure: true)) {
      return;
    }
    if (!_isCurrentContext(context)) return;
    if (!reload) {
      _publish(cleared);
      return;
    }
    await _load(
      ++_generation,
      cart: cart,
      addresses: cleared.addresses,
      deliveryContext: cleared.deliveryContext,
      restoreNotice: false,
      slotRejected: true,
    );
  }

  Future<void> _replaceDraftState(CheckoutState next) async {
    if (_hasPendingOrder || state.isBusy) return;
    final context = _captureContext();
    if (context == null) return;
    await _serialize(() async {
      _publish(state.copyWith(isBusy: true));
      await _persistAndPublish(next, context);
    });
  }

  Future<void> _persistAndPublish(
    CheckoutState next,
    _CheckoutContext context,
  ) async {
    if (await _persist(next, context: context)) _publish(next);
  }

  Future<bool> _persist(
    CheckoutState value, {
    required _CheckoutContext context,
    bool hideOrderOnFailure = false,
  }) async {
    if (!_isCurrentContext(context)) return false;
    try {
      await ref
          .read(checkoutDraftStoreProvider)
          .save(
            CheckoutLocalDraft(
              ownerSubjectId: context.ownerSubjectId,
              shopSlug: context.shopSlug,
              step: value.step,
              selection: value.selection,
              rejectedDeliverySelectedAt: value.rejectedDeliverySelectedAt,
              quoteId: value.quote?.id,
              orderId: value.order?.id,
              pendingOperation: value.pendingOperation,
              updatedAt: ref.read(checkoutClockProvider)(),
            ),
          );
      if (!_isCurrentContext(context)) return false;
      ref.invalidate(checkoutRecoveryProvider);
      return true;
    } on Object {
      if (!_isCurrentContext(context)) return false;
      _publish(
        hideOrderOnFailure
            ? state.copyWith(
                isBusy: false,
                failureKind: CheckoutFailureKind.unexpected,
              )
            : value.copyWith(
                pendingOperation: null,
                failureKind: CheckoutFailureKind.unexpected,
                isBusy: false,
              ),
      );
      return false;
    }
  }

  Future<void> _serialize(Future<void> Function() action) {
    final active = _operation;
    if (active != null) return active;
    late final Future<void> operation;
    operation = action().whenComplete(() {
      if (identical(_operation, operation)) _operation = null;
    });
    _operation = operation;
    return operation;
  }

  CheckoutState _remember(CheckoutState value) {
    _lastState = value;
    return value;
  }

  void _publish(CheckoutState value) {
    if (_disposed) return;
    final previous = _lastState;
    _lastState = value;
    state = value;
    final failure = value.failureKind;
    final previousSignature = (
      previous?.step,
      previous?.isBusy,
      previous?.failureKind,
      previous?.order != null,
    );
    final nextSignature = (
      value.step,
      value.isBusy,
      value.failureKind,
      value.order != null,
    );
    if (previousSignature != nextSignature) {
      final clock = ref.read(appClockProvider);
      recordObservabilityFromRefBestEffort(
        ref,
        () => ObservabilityEvent.checkoutStep(
          occurredAt: clock(),
          step: _checkoutTelemetryStep(value),
          outcome: failure != null
              ? ObservabilityOutcome.failure
              : value.isBusy
              ? ObservabilityOutcome.pending
              : ObservabilityOutcome.success,
          failure: failure == null ? null : _checkoutFailureCategory(failure),
        ),
      );
      if (previous?.order == null && value.order != null) {
        recordObservabilityFromRefBestEffort(
          ref,
          () => ObservabilityEvent.orderCreated(
            occurredAt: clock(),
            outcome: ObservabilityOutcome.success,
          ),
        );
      } else if (failure != null &&
          previous?.pendingOperation?.kind ==
              CheckoutPendingOperationKind.order) {
        recordObservabilityFromRefBestEffort(
          ref,
          () => ObservabilityEvent.orderCreated(
            occurredAt: clock(),
            outcome: ObservabilityOutcome.failure,
            failure: _checkoutFailureCategory(failure),
          ),
        );
      }
    }
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  _CheckoutContext? _captureContext() {
    final owner = _ownerSubjectId;
    final shop = _shopSlug;
    if (owner == null || shop == null) return null;
    return _CheckoutContext(
      ownerSubjectId: owner,
      shopSlug: shop,
      generation: _generation,
    );
  }

  bool _isCurrentContext(_CheckoutContext context) {
    // Un ACK può precedere il frame che applica le dipendenze invalidate.
    // La lettura dello stato riallinea il notifier prima di usare ref.read.
    if (_disposed || state.status == CheckoutViewStatus.authRequired) {
      return false;
    }
    return _isCurrent(context.generation) &&
        _ownerSubjectId == context.ownerSubjectId &&
        _shopSlug == context.shopSlug &&
        ref.read(customerAccountIdentityProvider)?.subjectId ==
            context.ownerSubjectId &&
        ref.read(appConfigProvider).storefrontShopSlug == context.shopSlug;
  }
}

final class _CheckoutContext {
  const _CheckoutContext({
    required this.ownerSubjectId,
    required this.shopSlug,
    required this.generation,
  });

  final String ownerSubjectId;
  final String shopSlug;
  final int generation;
}

CheckoutTelemetryStep _checkoutTelemetryStep(CheckoutState state) =>
    switch (state.step) {
      CheckoutStep.mode => CheckoutTelemetryStep.mode,
      CheckoutStep.destination => CheckoutTelemetryStep.destination,
      CheckoutStep.slot => CheckoutTelemetryStep.slot,
      CheckoutStep.review => CheckoutTelemetryStep.review,
      CheckoutStep.confirmation =>
        state.order == null
            ? CheckoutTelemetryStep.payment
            : CheckoutTelemetryStep.order,
    };

BackendFailureCategory _checkoutFailureCategory(CheckoutFailureKind kind) =>
    switch (kind) {
      CheckoutFailureKind.offline => BackendFailureCategory.offline,
      CheckoutFailureKind.timeout => BackendFailureCategory.timeout,
      CheckoutFailureKind.unauthorized => BackendFailureCategory.unauthorized,
      CheckoutFailureKind.conflict ||
      CheckoutFailureKind.staleCart ||
      CheckoutFailureKind.slotUnavailable ||
      CheckoutFailureKind.expired => BackendFailureCategory.conflict,
      CheckoutFailureKind.invalidInput ||
      CheckoutFailureKind.invalidAddress ||
      CheckoutFailureKind.unsupportedZone ||
      CheckoutFailureKind.cartUnavailable =>
        BackendFailureCategory.invalidInput,
      CheckoutFailureKind.unavailable ||
      CheckoutFailureKind.paymentUnavailable ||
      CheckoutFailureKind.notFound => BackendFailureCategory.unavailable,
      CheckoutFailureKind.unexpected => BackendFailureCategory.unexpected,
    };

CheckoutSelection _sanitizeSelection(
  CheckoutSelection selection,
  StorefrontFulfillmentOptions options,
  StorefrontPaymentOptions paymentOptions,
  List<CustomerAddress> addresses,
  CustomerDeliveryContext? deliveryContext,
) {
  final contextMode = switch (deliveryContext?.mode) {
    CustomerDeliveryMode.delivery => CheckoutFulfillmentMode.delivery,
    CustomerDeliveryMode.pickup => CheckoutFulfillmentMode.pickup,
    null => null,
  };
  final mode = selection.mode ?? contextMode;
  if (mode == null || !options.isEnabled(mode)) {
    return const CheckoutSelection();
  }
  final paymentMethod = _sanitizedPaymentMethod(
    selection.paymentMethod,
    mode,
    paymentOptions,
  );
  if (mode == CheckoutFulfillmentMode.reservation) {
    final point = options.pickupPoint(selection.pickupPointId);
    if (point == null) return CheckoutSelection(mode: mode);
    final slot = options.slot(selection.slotId);
    return CheckoutSelection(
      mode: mode,
      pickupPointId: point.id,
      slotId: slot?.mode == mode && slot?.pickupPointId == point.id
          ? slot?.id
          : null,
      paymentMethod: paymentMethod,
    );
  }
  if (deliveryContext == null ||
      !deliveryContext.isCheckoutReady ||
      deliveryContext.version < 1 ||
      contextMode != mode) {
    return CheckoutSelection(mode: mode);
  }
  if (mode == CheckoutFulfillmentMode.delivery) {
    final address = addresses
        .where((candidate) => candidate.id == deliveryContext.addressId)
        .firstOrNull;
    if (address == null) return CheckoutSelection(mode: mode);
    final slot = options.slot(selection.slotId);
    return CheckoutSelection(
      mode: mode,
      addressId: address.id,
      slotId:
          slot?.mode == mode &&
              slot?.deliveryZoneId == deliveryContext.deliveryZoneId
          ? slot?.id
          : null,
      paymentMethod: paymentMethod,
      deliveryContextVersion: deliveryContext.version,
    );
  }
  final point = options.pickupPoint(deliveryContext.pickupPointId);
  if (point == null) return CheckoutSelection(mode: mode);
  final slot = options.slot(selection.slotId);
  return CheckoutSelection(
    mode: mode,
    pickupPointId: point.id,
    slotId: slot?.mode == mode && slot?.pickupPointId == point.id
        ? slot?.id
        : null,
    paymentMethod: paymentMethod,
    deliveryContextVersion: deliveryContext.version,
  );
}

CheckoutSelection _selectionForMode(
  CheckoutFulfillmentMode mode,
  CustomerDeliveryContext? deliveryContext,
) {
  if (mode == CheckoutFulfillmentMode.reservation) {
    return CheckoutSelection(mode: mode);
  }
  final matches =
      (mode == CheckoutFulfillmentMode.delivery &&
          deliveryContext?.mode == CustomerDeliveryMode.delivery) ||
      (mode == CheckoutFulfillmentMode.pickup &&
          deliveryContext?.mode == CustomerDeliveryMode.pickup);
  if (!matches || deliveryContext == null) {
    return CheckoutSelection(mode: mode);
  }
  return CheckoutSelection(
    mode: mode,
    addressId: deliveryContext.addressId,
    pickupPointId: deliveryContext.pickupPointId,
    deliveryContextVersion: deliveryContext.version,
  );
}

CheckoutPaymentMethod? _sanitizedPaymentMethod(
  CheckoutPaymentMethod? method,
  CheckoutFulfillmentMode mode,
  StorefrontPaymentOptions options,
) => method != null && options.isEnabled(method, mode) ? method : null;

CheckoutStep _sanitizeStep(
  CheckoutStep requested,
  CheckoutSelection selection,
  CheckoutQuote? quote,
) {
  if (quote != null) return CheckoutStep.confirmation;
  if (selection.mode == null) return CheckoutStep.mode;
  final hasDestination = selection.mode == CheckoutFulfillmentMode.delivery
      ? selection.addressId != null
      : selection.pickupPointId != null;
  if (!hasDestination) {
    return requested.index > CheckoutStep.destination.index
        ? CheckoutStep.destination
        : requested;
  }
  if (selection.slotId == null) {
    return requested.index > CheckoutStep.slot.index
        ? CheckoutStep.slot
        : requested;
  }
  return requested.index > CheckoutStep.review.index
      ? CheckoutStep.review
      : requested;
}

CheckoutPendingOperation? _sanitizePendingOperation(
  CheckoutPendingOperation? pending, {
  required int cartVersion,
  required CheckoutSelection selection,
  required CheckoutQuote? quote,
}) {
  if (pending == null || pending.cartVersion != cartVersion) return null;
  return switch (pending.kind) {
    CheckoutPendingOperationKind.create
        when quote == null &&
            selection.mode != null &&
            selection.slotId != null &&
            (selection.mode == CheckoutFulfillmentMode.delivery
                ? selection.addressId != null
                : selection.pickupPointId != null) =>
      pending,
    CheckoutPendingOperationKind.confirm
        when quote != null &&
            !quote.isExpired &&
            !quote.isConfirmed &&
            pending.quoteId == quote.id &&
            pending.expectedQuoteVersion == quote.quoteVersion =>
      pending,
    CheckoutPendingOperationKind.order
        when quote != null &&
            quote.isConfirmed &&
            pending.paymentMethod != null &&
            pending.paymentMethod == selection.paymentMethod &&
            pending.quoteId == quote.id &&
            pending.expectedQuoteVersion == quote.quoteVersion =>
      pending,
    _ => null,
  };
}

bool _hasDestination(CheckoutState state) =>
    state.selection.mode == CheckoutFulfillmentMode.reservation
    ? state.selection.pickupPointId != null
    : state.hasValidDeliveryContext;

bool _selectionComplete(CheckoutState state) =>
    _hasDestination(state) &&
    state.selection.slotId != null &&
    state.selectableSlots.any((slot) => slot.id == state.selection.slotId);

CheckoutFailureKind _failureFor(
  CheckoutRemoteStatus status,
) => switch (status) {
  CheckoutRemoteStatus.cartVersionConflict ||
  CheckoutRemoteStatus.quoteVersionConflict => CheckoutFailureKind.staleCart,
  CheckoutRemoteStatus.staleContext => CheckoutFailureKind.conflict,
  CheckoutRemoteStatus.invalidAddress => CheckoutFailureKind.invalidAddress,
  CheckoutRemoteStatus.unsupportedZone => CheckoutFailureKind.unsupportedZone,
  CheckoutRemoteStatus.slotUnavailable ||
  CheckoutRemoteStatus.pickupUnavailable ||
  CheckoutRemoteStatus.deliveryUnavailable ||
  CheckoutRemoteStatus.modeUnavailable => CheckoutFailureKind.slotUnavailable,
  CheckoutRemoteStatus.cartEmpty ||
  CheckoutRemoteStatus.cartUnavailable => CheckoutFailureKind.cartUnavailable,
  CheckoutRemoteStatus.expired => CheckoutFailureKind.expired,
  CheckoutRemoteStatus.idempotencyConflict => CheckoutFailureKind.conflict,
  CheckoutRemoteStatus.notFound => CheckoutFailureKind.notFound,
  CheckoutRemoteStatus.invalid ||
  CheckoutRemoteStatus.invalidSelection => CheckoutFailureKind.invalidInput,
  CheckoutRemoteStatus.unavailable => CheckoutFailureKind.unavailable,
  _ => CheckoutFailureKind.unexpected,
};

CheckoutFailureKind _failureForOrder(CheckoutOrderRemoteStatus status) =>
    switch (status) {
      CheckoutOrderRemoteStatus.quoteVersionConflict ||
      CheckoutOrderRemoteStatus.cartVersionConflict ||
      CheckoutOrderRemoteStatus.requiresReview ||
      CheckoutOrderRemoteStatus.invalidated => CheckoutFailureKind.staleCart,
      CheckoutOrderRemoteStatus.invalidAddress =>
        CheckoutFailureKind.invalidAddress,
      CheckoutOrderRemoteStatus.unsupportedZone =>
        CheckoutFailureKind.unsupportedZone,
      CheckoutOrderRemoteStatus.slotUnavailable ||
      CheckoutOrderRemoteStatus.pickupUnavailable ||
      CheckoutOrderRemoteStatus.deliveryUnavailable ||
      CheckoutOrderRemoteStatus.modeUnavailable =>
        CheckoutFailureKind.slotUnavailable,
      CheckoutOrderRemoteStatus.cartEmpty ||
      CheckoutOrderRemoteStatus.cartUnavailable =>
        CheckoutFailureKind.cartUnavailable,
      CheckoutOrderRemoteStatus.expired => CheckoutFailureKind.expired,
      CheckoutOrderRemoteStatus.idempotencyConflict =>
        CheckoutFailureKind.conflict,
      CheckoutOrderRemoteStatus.paymentMethodUnavailable ||
      CheckoutOrderRemoteStatus.paymentMethodConflict ||
      CheckoutOrderRemoteStatus.onlinePaymentUnavailable =>
        CheckoutFailureKind.paymentUnavailable,
      CheckoutOrderRemoteStatus.notFound => CheckoutFailureKind.notFound,
      CheckoutOrderRemoteStatus.invalid ||
      CheckoutOrderRemoteStatus.invalidSelection ||
      CheckoutOrderRemoteStatus.quoteNotConfirmed =>
        CheckoutFailureKind.invalidInput,
      CheckoutOrderRemoteStatus.unavailable => CheckoutFailureKind.unavailable,
      CheckoutOrderRemoteStatus.invariantError ||
      CheckoutOrderRemoteStatus.ok => CheckoutFailureKind.unexpected,
    };
