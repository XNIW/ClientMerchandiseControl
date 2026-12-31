import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../account/application/customer_account_controller.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_state.dart';
import '../domain/delivery_context_models.dart';
import '../domain/delivery_context_repository.dart';
import 'delivery_context_providers.dart';

enum DeliveryContextViewStatus { loading, ready, offline, failure }

final class DeliveryContextState {
  const DeliveryContextState({
    required this.status,
    required this.authenticated,
    this.context,
    this.failure,
    this.isMutating = false,
    this.isFromCache = false,
    this.pickupWindowChanged = false,
  });

  final DeliveryContextViewStatus status;
  final bool authenticated;
  final CustomerDeliveryContext? context;
  final DeliveryContextFailureKind? failure;
  final bool isMutating;
  final bool isFromCache;
  final bool pickupWindowChanged;

  bool get isWindowUnavailable =>
      pickupWindowChanged || context?.isEarliestSlotExpired == true;

  // Una rilettura della stessa selezione aggiorna l'ora del server, ma non
  // ricontrolla la capacità. Soltanto le opzioni possono riconfermarla.
  bool _keepWarningFor(
    CustomerDeliveryContext? other, {
    String? verifiedOwner,
  }) {
    final current = context;
    return pickupWindowChanged &&
        current != null &&
        other != null &&
        other.mode == CustomerDeliveryMode.pickup &&
        // La select omette il titolare. La read è già vincolata allo stesso
        // account da _matchesScope e al tentativo corrente da _current.
        (other.ownerUserId ?? verifiedOwner) ==
            (current.ownerUserId ?? verifiedOwner) &&
        other.shopSlug == current.shopSlug &&
        other.pickupPointId == current.pickupPointId &&
        other.version == current.version &&
        other.selectedAt == current.selectedAt &&
        other.earliestSlotStartsAt == current.earliestSlotStartsAt &&
        other.earliestSlotEndsAt == current.earliestSlotEndsAt;
  }

  DeliveryContextState copyWith({
    DeliveryContextViewStatus? status,
    CustomerDeliveryContext? context,
    bool clearContext = false,
    DeliveryContextFailureKind? failure,
    bool clearFailure = false,
    bool? isMutating,
    bool? isFromCache,
    bool? pickupWindowChanged,
  }) {
    return DeliveryContextState(
      status: status ?? this.status,
      authenticated: authenticated,
      context: clearContext ? null : context ?? this.context,
      failure: clearFailure ? null : failure ?? this.failure,
      isMutating: isMutating ?? this.isMutating,
      isFromCache: isFromCache ?? this.isFromCache,
      pickupWindowChanged:
          !clearContext &&
          (pickupWindowChanged ?? _keepWarningFor(context ?? this.context)),
    );
  }
}

final deliveryContextControllerProvider =
    NotifierProvider<DeliveryContextController, DeliveryContextState>(
      DeliveryContextController.new,
    );

class DeliveryContextController extends Notifier<DeliveryContextState> {
  String? _owner;
  String? _shopSlug;
  ({CustomerDeliveryMode mode, String? addressId, String? pickupPointId})?
  _pendingSelection;
  int? _pendingVersion;
  var _generation = 0;
  var _disposed = false;

  @override
  DeliveryContextState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    final owner = ref.watch(
      deliveryContextIdentityProvider.select((identity) => identity?.subjectId),
    );
    final shopSlug = ref.watch(deliveryContextShopSlugProvider);
    // I provider derivati possono vedere soltanto A dopo A → B → A fra
    // due frame. Invalida subito anche le risposte ancora in volo.
    if (ref.exists(authControllerProvider)) {
      ref.listen(
        authControllerProvider.select(
          (auth) => switch (auth) {
            AuthAuthenticated(:final customer) => customer.subjectId,
            _ => null,
          },
        ),
        (_, _) => ref.invalidateSelf(),
      );
    }
    if (ref.exists(appConfigProvider)) {
      ref.listen(
        appConfigProvider.select((config) => config.storefrontShopSlug),
        (_, _) => ref.invalidateSelf(),
      );
    }
    _owner = owner;
    _shopSlug = shopSlug;
    _pendingSelection = null;
    _pendingVersion = null;
    final generation = ++_generation;
    final authenticated = owner != null;
    if (!authenticated || shopSlug == null) {
      return DeliveryContextState(
        status: DeliveryContextViewStatus.ready,
        authenticated: authenticated,
      );
    }
    scheduleMicrotask(() => _load(generation));
    return const DeliveryContextState(
      status: DeliveryContextViewStatus.loading,
      authenticated: true,
    );
  }

  void notePickupWindow(
    CustomerDeliveryContext selected, {
    required bool changed,
  }) {
    if (!identical(selected, state.context) ||
        state.pickupWindowChanged == changed) {
      return;
    }
    state = state.copyWith(pickupWindowChanged: changed);
  }

  Future<void> refresh() {
    if (_disposed) return Future.value();
    state = state.copyWith(isMutating: false);
    return _load(++_generation);
  }

  Future<CustomerDeliveryContext?> previewAddress({
    String? addressId,
    String? commune,
  }) => _preview(
    mode: CustomerDeliveryMode.delivery,
    addressId: addressId,
    commune: commune,
  );

  Future<CustomerDeliveryContext?> previewPickup(String pickupPointId) =>
      _preview(mode: CustomerDeliveryMode.pickup, pickupPointId: pickupPointId);

  Future<bool> selectAddress({required String addressId}) =>
      _select(mode: CustomerDeliveryMode.delivery, addressId: addressId);

  Future<bool> selectGuestCommune({required String commune}) async {
    if (_owner != null) return false;
    final preview = await _preview(
      mode: CustomerDeliveryMode.delivery,
      commune: commune,
    );
    return preview != null;
  }

  Future<bool> selectPickup({required String pickupPointId}) =>
      _select(mode: CustomerDeliveryMode.pickup, pickupPointId: pickupPointId);

  bool _matchesScope(CustomerDeliveryContext value) =>
      value.shopSlug == _shopSlug &&
      (value.ownerUserId == null || value.ownerUserId == _owner);

  Future<bool> _clearCache(
    String owner,
    String shop, {
    bool verify = false,
  }) async {
    final cache = ref.read(deliveryContextCacheProvider);
    try {
      await cache.remove(ownerSubjectId: owner, shopSlug: shop);
      if (!verify) return true;
      return await cache.read(ownerSubjectId: owner, shopSlug: shop) == null;
    } on Object {
      // Un errore in lettura non conferma la rimozione prima della select.
      return false;
    }
  }

  Future<void> _cacheConfirmed(
    String owner,
    CustomerDeliveryContext value,
    int generation,
  ) async {
    try {
      await ref
          .read(deliveryContextCacheProvider)
          .write(ownerSubjectId: owner, context: value);
    } on Object {
      // Il server ha già confermato il valore. Non ripetere la mutazione o
      // lasciare la schermata occupata se non si riesce a salvarlo in locale.
      if (_current(owner, value.shopSlug, generation)) {
        await _clearCache(owner, value.shopSlug);
      }
    }
  }

  Future<void> _refreshSelectedAddress(String owner) async {
    if (_pendingSelection?.addressId == null ||
        !ref.exists(customerAccountControllerProvider)) {
      return;
    }
    await ref
        .read(customerAccountControllerProvider.notifier)
        .refreshAfterAddressSelection(owner);
  }

  Future<void> _load(int generation) async {
    final owner = _owner;
    final shopSlug = _shopSlug;
    if (owner == null ||
        shopSlug == null ||
        !_current(owner, shopSlug, generation)) {
      return;
    }
    try {
      // Una revoca può non essere riuscita a eliminare il dato su disco.
      // Solo un contesto confermato in questa sessione è riusabile offline.
      final remote = await ref
          .read(deliveryContextRepositoryProvider)
          .read(shopSlug: shopSlug);
      if (!_current(owner, shopSlug, generation)) return;
      if (remote != null && !_matchesScope(remote)) {
        throw const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.unauthorized,
        );
      }
      if (_pendingSelection != null && !_matchesSelection(remote)) {
        _pendingVersion = remote?.version ?? 0;
        throw const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.conflict,
        );
      }
      if (remote == null) {
        await _clearCache(owner, shopSlug);
      } else {
        await _cacheConfirmed(owner, remote, generation);
      }
      if (!_current(owner, shopSlug, generation)) return;
      // Anche una select rimasta senza risposta può avere aggiornato
      // last_selected_at. A questo punto il server ne conferma l'esito.
      if (_pendingSelection?.addressId != null) {
        await _refreshSelectedAddress(owner);
        if (!_current(owner, shopSlug, generation)) return;
      }
      _pendingSelection = null;
      _pendingVersion = null;
      state = DeliveryContextState(
        status: DeliveryContextViewStatus.ready,
        authenticated: true,
        context: remote,
        pickupWindowChanged: state._keepWarningFor(
          remote,
          verifiedOwner: owner,
        ),
        isMutating: state.isMutating,
      );
    } on DeliveryContextRepositoryException catch (error) {
      if (!_current(owner, shopSlug, generation)) return;
      final mayUseCache =
          error.kind == DeliveryContextFailureKind.offline ||
          error.kind == DeliveryContextFailureKind.timeout;
      final cached = mayUseCache ? state.context : null;
      if (!mayUseCache) _generation++;
      state = DeliveryContextState(
        status: cached != null && mayUseCache
            ? DeliveryContextViewStatus.offline
            : DeliveryContextViewStatus.failure,
        authenticated: true,
        context: cached,
        pickupWindowChanged: state._keepWarningFor(cached),
        failure: error.kind,
        isFromCache: cached != null,
        isMutating: mayUseCache && state.isMutating,
      );
      if (!mayUseCache) await _clearCache(owner, shopSlug);
    }
  }

  Future<CustomerDeliveryContext?> _preview({
    required CustomerDeliveryMode mode,
    String? addressId,
    String? pickupPointId,
    String? commune,
  }) async {
    final shopSlug = _shopSlug;
    final owner = _owner;
    if (_disposed || shopSlug == null || state.isMutating) return null;
    final generation = _generation;
    state = state.copyWith(
      isMutating: true,
      clearFailure: true,
      clearContext: owner == null,
    );
    try {
      final result = await ref
          .read(deliveryContextRepositoryProvider)
          .preview(
            shopSlug: shopSlug,
            mode: mode,
            addressId: addressId,
            pickupPointId: pickupPointId,
            commune: commune,
          );
      if (!_current(owner, shopSlug, generation)) return null;
      if (owner == null) {
        state = DeliveryContextState(
          status: DeliveryContextViewStatus.ready,
          authenticated: false,
          context: result,
        );
      } else {
        state = state.copyWith(isMutating: false, clearFailure: true);
      }
      return result;
    } on DeliveryContextRepositoryException catch (error) {
      await _recordMutationFailure(error, owner, shopSlug, generation);
      return null;
    }
  }

  Future<bool> _select({
    required CustomerDeliveryMode mode,
    String? addressId,
    String? pickupPointId,
  }) async {
    final shopSlug = _shopSlug;
    final owner = _owner;
    if (_disposed || shopSlug == null || state.isMutating) return false;
    if (owner == null) {
      final preview = await _preview(
        mode: mode,
        addressId: addressId,
        pickupPointId: pickupPointId,
      );
      return preview != null;
    }
    final generation = ++_generation;
    // Prima di inviare B, ritira A anche dai provider di carrello e checkout.
    // Mantieni la versione per la concorrenza ottimistica di un nuovo tap.
    final expectedVersion = state.context?.version ?? _pendingVersion ?? 0;
    _pendingVersion = expectedVersion;
    _pendingSelection = (
      mode: mode,
      addressId: addressId,
      pickupPointId: pickupPointId,
    );
    final changingDestination = !_matchesSelection(state.context);
    var sent = false;
    state = const DeliveryContextState(
      status: DeliveryContextViewStatus.loading,
      authenticated: true,
      isMutating: true,
    );
    try {
      if (changingDestination) {
        // Se il processo si chiude mentre il server applica B, un riavvio
        // offline non deve poter riproporre A come destinazione confermata.
        final removed = await _clearCache(owner, shopSlug, verify: true);
        if (!_current(owner, shopSlug, generation)) return false;
        if (!removed) {
          throw const DeliveryContextRepositoryException(
            DeliveryContextFailureKind.unavailable,
          );
        }
      }
      sent = true;
      final selected = await ref
          .read(deliveryContextRepositoryProvider)
          .select(
            shopSlug: shopSlug,
            mode: mode,
            addressId: addressId,
            pickupPointId: pickupPointId,
            expectedVersion: expectedVersion,
          );
      if (!_current(owner, shopSlug, generation)) return false;
      if (!_matchesSelection(selected)) {
        throw const DeliveryContextRepositoryException(
          DeliveryContextFailureKind.unexpected,
        );
      }
      await _cacheConfirmed(owner, selected, generation);
      if (!_current(owner, shopSlug, generation)) return false;
      if (addressId != null) {
        await _refreshSelectedAddress(owner);
        if (!_current(owner, shopSlug, generation)) return false;
      }
      _pendingSelection = null;
      _pendingVersion = null;
      state = DeliveryContextState(
        status: DeliveryContextViewStatus.ready,
        authenticated: true,
        context: selected,
      );
      return true;
    } on DeliveryContextRepositoryException catch (error) {
      if (sent && addressId != null && _current(owner, shopSlug, generation)) {
        // Prima della riconciliazione non riaprire un editor sulla versione
        // precedente, nemmeno se il trasporto ha perso la risposta.
        await _refreshSelectedAddress(owner);
      }
      final current = await _recordMutationFailure(
        error,
        owner,
        shopSlug,
        generation,
      );
      if (current && error.kind == DeliveryContextFailureKind.conflict) {
        unawaited(refresh());
      }
      return false;
    }
  }

  bool _matchesSelection(CustomerDeliveryContext? value) =>
      value != null &&
      _matchesScope(value) &&
      value.mode == _pendingSelection?.mode &&
      value.addressId == _pendingSelection?.addressId &&
      value.pickupPointId == _pendingSelection?.pickupPointId;

  Future<bool> _recordMutationFailure(
    DeliveryContextRepositoryException error,
    String? owner,
    String shopSlug,
    int generation,
  ) async {
    if (!_current(owner, shopSlug, generation)) return false;
    final keepContext =
        _pendingSelection == null &&
        (error.kind == DeliveryContextFailureKind.offline ||
            error.kind == DeliveryContextFailureKind.timeout);
    final failureGeneration = keepContext ? generation : ++_generation;
    state = state.copyWith(
      status: DeliveryContextViewStatus.failure,
      clearContext: !keepContext,
      isFromCache: keepContext ? null : false,
      failure: error.kind,
      isMutating: false,
    );
    if (!keepContext && owner != null) await _clearCache(owner, shopSlug);
    return _current(owner, shopSlug, failureGeneration);
  }

  bool _current(String? owner, String shopSlug, int generation) =>
      !_disposed &&
      _owner == owner &&
      _shopSlug == shopSlug &&
      generation == _generation;
}
