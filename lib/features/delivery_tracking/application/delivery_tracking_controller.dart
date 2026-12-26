import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/observability/observability_event.dart';
import '../../../core/observability/observability_providers.dart';
import '../../../core/time/app_scheduler.dart';
import '../data/secure_delivery_tracking_cache.dart';
import '../data/supabase_delivery_tracking_repository.dart';
import '../domain/delivery_tracking_failure.dart';
import '../domain/delivery_tracking_models.dart';
import '../domain/delivery_tracking_repository.dart';
import 'delivery_tracking_providers.dart';

const _deliveryTrackingUnset = Object();

enum DeliveryTrackingStatus {
  signedOut,
  idle,
  loading,
  ready,
  offline,
  failure,
}

final class DeliveryTrackingViewState {
  const DeliveryTrackingViewState({
    required this.status,
    this.orderId,
    this.snapshot,
    this.failure,
    this.isRefreshing = false,
    this.isPollingFallback = false,
    this.isForeground = true,
    this.cacheCleanupFailed = false,
  });

  const DeliveryTrackingViewState.signedOut()
    : this(status: DeliveryTrackingStatus.signedOut);

  const DeliveryTrackingViewState.idle()
    : this(status: DeliveryTrackingStatus.idle);

  final DeliveryTrackingStatus status;
  final String? orderId;
  final DeliveryTrackingSnapshot? snapshot;
  final DeliveryTrackingFailureKind? failure;
  final bool isRefreshing;
  final bool isPollingFallback;
  final bool isForeground;
  final bool cacheCleanupFailed;

  DeliveryTrackingViewState copyWith({
    DeliveryTrackingStatus? status,
    Object? orderId = _deliveryTrackingUnset,
    Object? snapshot = _deliveryTrackingUnset,
    Object? failure = _deliveryTrackingUnset,
    bool? isRefreshing,
    bool? isPollingFallback,
    bool? isForeground,
    bool? cacheCleanupFailed,
  }) {
    return DeliveryTrackingViewState(
      status: status ?? this.status,
      orderId: identical(orderId, _deliveryTrackingUnset)
          ? this.orderId
          : orderId as String?,
      snapshot: identical(snapshot, _deliveryTrackingUnset)
          ? this.snapshot
          : snapshot as DeliveryTrackingSnapshot?,
      failure: identical(failure, _deliveryTrackingUnset)
          ? this.failure
          : failure as DeliveryTrackingFailureKind?,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isPollingFallback: isPollingFallback ?? this.isPollingFallback,
      isForeground: isForeground ?? this.isForeground,
      cacheCleanupFailed: cacheCleanupFailed ?? this.cacheCleanupFailed,
    );
  }
}

final deliveryTrackingControllerProvider =
    NotifierProvider<DeliveryTrackingController, DeliveryTrackingViewState>(
      DeliveryTrackingController.new,
    );

final class _JoinReconciliation {
  bool reading = false;
  bool receivedNewerEvent = false;
}

final class DeliveryTrackingController
    extends Notifier<DeliveryTrackingViewState> {
  StreamSubscription<DeliveryTrackingSnapshot>? _subscription;
  AppScheduledTask? _pollTimer;
  AppScheduledTask? _reconnectTimer;
  AppScheduledTask? _freshnessTimer;
  String? _subjectId;
  String? _shopSlug;
  String? _orderId;
  var _generation = 0;
  var _subscriptionEpoch = 0;
  _JoinReconciliation? _pendingReconciliation;
  var _reconnectAttempt = 0;
  var _disposed = false;
  var _foreground = true;
  var _routeVisible = true;
  Future<void> _snapshotCommitTail = Future<void>.value();
  final Set<String> _pendingCacheClearSubjects = {};
  var _cacheContextOnly = false;

  @override
  DeliveryTrackingViewState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      unawaited(_stopRuntime());
    });
    ref.listen(deliveryTrackingIdentityProvider, (_, identity) {
      unawaited(
        _transitionIdentity(
          identity?.subjectId,
          ref.read(deliveryTrackingShopSlugProvider),
        ),
      );
    });
    ref.listen(deliveryTrackingShopSlugProvider, (_, shopSlug) {
      unawaited(
        _transitionIdentity(
          ref.read(deliveryTrackingIdentityProvider)?.subjectId,
          shopSlug,
        ),
      );
    });
    final subjectId = ref.read(deliveryTrackingIdentityProvider)?.subjectId;
    final shopSlug = ref.read(deliveryTrackingShopSlugProvider);
    _subjectId = subjectId;
    _shopSlug = subjectId == null ? null : shopSlug;
    return subjectId == null || shopSlug == null
        ? const DeliveryTrackingViewState.signedOut()
        : const DeliveryTrackingViewState.idle();
  }

  Future<void> _transitionIdentity(String? subjectId, String? shopSlug) async {
    if (_disposed) return;
    final effectiveShopSlug = subjectId == null ? null : shopSlug;
    if (_subjectId == subjectId && _shopSlug == effectiveShopSlug) return;
    final previousSubject = _subjectId;
    final cache = previousSubject != null && previousSubject != subjectId
        ? ref.read(deliveryTrackingCacheProvider)
        : null;
    _subjectId = subjectId;
    _shopSlug = effectiveShopSlug;
    _orderId = null;
    _cacheContextOnly = false;
    _generation++;
    _publish(
      subjectId == null || effectiveShopSlug == null
          ? const DeliveryTrackingViewState.signedOut()
          : const DeliveryTrackingViewState.idle(),
    );
    final stopRuntime = _stopRuntime();
    final purgeCache = previousSubject != null && cache != null
        ? _clearCacheAfterSnapshots(previousSubject, cache)
        : Future<void>.value();
    await Future.wait([stopRuntime, purgeCache]);
  }

  Future<void> open(String orderId, {bool forceRefresh = false}) async {
    final subjectId = _subjectId;
    final shopSlug = _shopSlug;
    if (subjectId == null || shopSlug == null) return;
    final generation = ++_generation;
    _orderId = orderId;
    _cacheContextOnly = false;
    await _stopRuntime();
    if (!_isCurrent(generation, orderId)) return;
    _publish(
      DeliveryTrackingViewState(
        status: DeliveryTrackingStatus.loading,
        orderId: orderId,
        isRefreshing: true,
        isForeground: _foreground,
        cacheCleanupFailed: _pendingCacheClearSubjects.contains(subjectId),
      ),
    );
    if (_pendingCacheClearSubjects.contains(subjectId)) {
      await _clearCacheAfterSnapshots(
        subjectId,
        ref.read(deliveryTrackingCacheProvider),
      );
      if (!_isCurrent(generation, orderId)) return;
    }

    if (!forceRefresh) {
      DeliveryTrackingSnapshot? cached;
      try {
        cached = await ref
            .read(deliveryTrackingCacheProvider)
            .read(
              ownerSubjectId: subjectId,
              shopSlug: shopSlug,
              orderId: orderId,
            );
      } on DeliveryTrackingCacheCleanupException {
        _pendingCacheClearSubjects.add(subjectId);
        if (_isCurrent(generation, orderId)) {
          _publish(state.copyWith(cacheCleanupFailed: true));
        }
      } on Object {
        // La cache fallibile non impedisce la lettura autorevole.
      }
      if (!_isCurrent(generation, orderId)) return;
      if (cached != null) {
        _cacheContextOnly = true;
        _publish(
          state.copyWith(
            status: DeliveryTrackingStatus.offline,
            snapshot: _freshnessAdjusted(cached),
            isRefreshing: true,
          ),
        );
      }
    }
    await _load(generation, orderId);
    if (_isCurrent(generation, orderId) &&
        _runtimeAllowed &&
        state.snapshot?.isTerminal != true) {
      _startRuntime(generation, orderId);
    }
  }

  Future<void> refresh() async {
    final orderId = _orderId;
    if (orderId == null) return;
    final generation = _generation;
    _publish(state.copyWith(isRefreshing: true, failure: null));
    final subjectId = _subjectId;
    if (subjectId != null && _pendingCacheClearSubjects.contains(subjectId)) {
      await _clearCacheAfterSnapshots(
        subjectId,
        ref.read(deliveryTrackingCacheProvider),
      );
      if (!_isCurrent(generation, orderId)) return;
    }
    await _load(generation, orderId);
    if (_isCurrent(generation, orderId) &&
        _runtimeAllowed &&
        _subscription == null &&
        state.status == DeliveryTrackingStatus.ready &&
        state.snapshot?.isTerminal == false) {
      _startRuntime(generation, orderId);
    }
  }

  Future<void> close({bool clearCache = false}) async {
    final subjectId = _subjectId;
    final cache = clearCache && subjectId != null
        ? ref.read(deliveryTrackingCacheProvider)
        : null;
    _generation++;
    _orderId = null;
    _cacheContextOnly = false;
    await Future<void>.microtask(() {});
    if (!_disposed) {
      _publish(
        _subjectId == null
            ? const DeliveryTrackingViewState.signedOut()
            : const DeliveryTrackingViewState.idle(),
      );
    }
    final stopRuntime = _stopRuntime();
    final purgeCache = subjectId != null && cache != null
        ? _clearCacheAfterSnapshots(subjectId, cache)
        : Future<void>.value();
    await Future.wait([stopRuntime, purgeCache]);
  }

  Future<void> setForeground(bool foreground) async {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!_disposed) _publish(state.copyWith(isForeground: foreground));
    final orderId = _orderId;
    if (!foreground || orderId == null) {
      await _stopRuntime();
      return;
    }
    final generation = _generation;
    await _load(generation, orderId);
    if (_isCurrent(generation, orderId) &&
        _runtimeAllowed &&
        state.snapshot?.isTerminal != true) {
      _startRuntime(generation, orderId);
    }
  }

  Future<void> setRouteVisible(bool visible) async {
    if (_routeVisible == visible) return;
    _routeVisible = visible;
    final orderId = _orderId;
    if (!visible || orderId == null) {
      await _stopRuntime();
      return;
    }
    if (!_foreground) return;
    final generation = _generation;
    await _load(generation, orderId);
    if (_isCurrent(generation, orderId) &&
        _runtimeAllowed &&
        state.snapshot?.isTerminal != true) {
      _startRuntime(generation, orderId);
    }
  }

  Future<void> _load(
    int generation,
    String orderId, {
    _JoinReconciliation? reconciliation,
  }) async {
    if (reconciliation?.reading == true ||
        !_isCurrent(generation, orderId, reconciliation: reconciliation)) {
      return;
    }
    _expireCurrentFreshness();
    final subjectId = _subjectId;
    final shopSlug = _shopSlug;
    if (subjectId == null || shopSlug == null) return;
    final cache = ref.read(deliveryTrackingCacheProvider);
    reconciliation?.reading = true;
    try {
      final snapshot = await ref
          .read(deliveryTrackingRepositoryProvider)
          .load(shopSlug: shopSlug, orderId: orderId);
      if (!_isCurrent(generation, orderId, reconciliation: reconciliation)) {
        return;
      }
      if (snapshot.orderId != orderId) {
        throw const DeliveryTrackingRepositoryException(
          DeliveryTrackingFailureKind.invalid,
        );
      }
      await _commitSnapshot(
        generation,
        orderId,
        snapshot,
        subjectId: subjectId,
        shopSlug: shopSlug,
        authoritative: true,
        reconciliation: reconciliation,
      );
      if (reconciliation != null &&
          _isCurrent(generation, orderId, reconciliation: reconciliation)) {
        _markRealtimeHealthy();
      }
    } on Object catch (error) {
      if (!_isCurrent(generation, orderId, reconciliation: reconciliation)) {
        return;
      }
      final failure = _failure(error);
      if (failure == DeliveryTrackingFailureKind.unauthorized) {
        _cacheContextOnly = false;
        _generation++;
        _orderId = null;
        if (!_disposed && _subjectId == subjectId && _shopSlug == shopSlug) {
          _publish(
            DeliveryTrackingViewState(
              status: DeliveryTrackingStatus.failure,
              failure: DeliveryTrackingFailureKind.unauthorized,
              isForeground: _foreground,
            ),
          );
        }
        final stopRuntime = _stopRuntime();
        final purgeCache = _clearCacheAfterSnapshots(subjectId, cache);
        await Future.wait([stopRuntime, purgeCache]);
        return;
      }
      if (failure == DeliveryTrackingFailureKind.notFound) {
        // Invalida i callback precedenti, conservando l ordine per il retry.
        _cacheContextOnly = false;
        _generation++;
        _publish(
          DeliveryTrackingViewState(
            status: DeliveryTrackingStatus.failure,
            orderId: orderId,
            failure: DeliveryTrackingFailureKind.notFound,
            isForeground: _foreground,
          ),
        );
        final stopRuntime = _stopRuntime();
        final purgeCache = _clearCacheAfterSnapshots(subjectId, cache);
        await Future.wait([stopRuntime, purgeCache]);
        return;
      }
      final retryable =
          failure == DeliveryTrackingFailureKind.offline ||
          failure == DeliveryTrackingFailureKind.timeout ||
          failure == DeliveryTrackingFailureKind.unavailable;
      if (retryable && reconciliation?.receivedNewerEvent == true) {
        _markRealtimeHealthy();
        return;
      }
      final hasSnapshot = state.snapshot != null;
      _publish(
        state.copyWith(
          status:
              hasSnapshot &&
                  (failure == DeliveryTrackingFailureKind.offline ||
                      failure == DeliveryTrackingFailureKind.timeout)
              ? DeliveryTrackingStatus.offline
              : DeliveryTrackingStatus.failure,
          failure: failure,
          isRefreshing: false,
          isPollingFallback: state.isPollingFallback,
        ),
      );
      if (reconciliation != null && retryable) {
        // The channel is joined, but the authoritative read did not close the
        // gap. Retry on the existing fallback cadence, without another
        // immediate request. A successful read or newer feed stops this timer.
        _startPollingFallback(generation, orderId, immediate: false);
      }
    } finally {
      reconciliation?.reading = false;
    }
  }

  void _startRuntime(int generation, String orderId) {
    if (!_isCurrent(generation, orderId) ||
        !_runtimeAllowed ||
        _subscription != null) {
      return;
    }
    _subscribe(generation, orderId);
    if (_pendingReconciliation == null &&
        (state.failure == DeliveryTrackingFailureKind.offline ||
            state.failure == DeliveryTrackingFailureKind.timeout ||
            state.failure == DeliveryTrackingFailureKind.unavailable)) {
      _startPollingFallback(generation, orderId);
    }
  }

  void _subscribe(int generation, String orderId) {
    final subscriptionEpoch = ++_subscriptionEpoch;
    _pendingReconciliation = null;
    unawaited(_subscription?.cancel());
    bool isCurrentSubscription() =>
        _isCurrent(generation, orderId, subscriptionEpoch: subscriptionEpoch);
    _subscription = ref
        .read(deliveryTrackingRepositoryProvider)
        .watch(
          orderId: orderId,
          onSubscribed: () {
            if (!isCurrentSubscription()) return;
            _markRealtimeHealthy();
            // REST before the acknowledged join cannot see updates committed in
            // the interval before the channel began receiving them. A rejoin
            // on the same watch also opens a new gap with its own token.
            final reconciliation = _JoinReconciliation();
            _pendingReconciliation = reconciliation;
            unawaited(
              _load(generation, orderId, reconciliation: reconciliation),
            );
          },
        )
        .listen(
          (snapshot) async {
            if (!isCurrentSubscription()) return;
            if (snapshot.orderId != orderId) return;
            final reconciliation = _pendingReconciliation;
            if (reconciliation == null) _markRealtimeHealthy();
            final subjectId = _subjectId;
            final shopSlug = _shopSlug;
            if (subjectId == null || shopSlug == null) return;
            final accepted = await _commitSnapshot(
              generation,
              orderId,
              snapshot,
              subjectId: subjectId,
              shopSlug: shopSlug,
              realtimeHealthy: reconciliation == null,
            );
            if (accepted &&
                reconciliation != null &&
                isCurrentSubscription() &&
                identical(_pendingReconciliation, reconciliation)) {
              // Un evento intermedio non sostituisce la risposta in volo.
              // Potrebbe ancora arrivare uno stato terminale o una revoca.
              if (reconciliation.reading) {
                reconciliation.receivedNewerEvent = true;
              } else {
                _markRealtimeHealthy();
              }
            }
          },
          onError: (Object _) {
            if (!isCurrentSubscription()) return;
            _pendingReconciliation = null;
            _startPollingFallback(generation, orderId);
            _scheduleReconnect(generation, orderId);
          },
          onDone: () {
            if (!isCurrentSubscription()) return;
            _pendingReconciliation = null;
            _startPollingFallback(generation, orderId);
            _scheduleReconnect(generation, orderId);
          },
        );
  }

  void _startPollingFallback(
    int generation,
    String orderId, {
    bool immediate = true,
  }) {
    if (!_isCurrent(generation, orderId) || !_runtimeAllowed) return;
    if (!state.isPollingFallback) {
      _publish(state.copyWith(isPollingFallback: true));
    }
    if (_pollTimer != null) return;
    if (immediate) unawaited(_load(generation, orderId));
    _pollTimer = ref
        .read(appSchedulerProvider)
        .periodic(
          ref.read(deliveryTrackingPollIntervalProvider),
          () => unawaited(
            _load(generation, orderId, reconciliation: _pendingReconciliation),
          ),
        );
  }

  void _markRealtimeHealthy() {
    _pendingReconciliation = null;
    _reconnectAttempt = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (state.isPollingFallback) {
      _publish(state.copyWith(isPollingFallback: false));
    }
  }

  void _scheduleReconnect(int generation, String orderId) {
    _reconnectTimer?.cancel();
    _recordTrackingSignal(TrackingSignalTelemetry.reconnecting);
    final base = ref.read(deliveryTrackingReconnectBaseProvider);
    final exponent = _reconnectAttempt.clamp(0, 4);
    final factor = 1 << exponent;
    _reconnectAttempt++;
    final milliseconds = (base.inMilliseconds * factor).clamp(1, 30000);
    _reconnectTimer = ref.read(appSchedulerProvider).schedule(
      Duration(milliseconds: milliseconds),
      () {
        if (_isCurrent(generation, orderId) && _runtimeAllowed) {
          _subscribe(generation, orderId);
        }
      },
    );
  }

  Future<void> _accept(
    DeliveryTrackingSnapshot snapshot, {
    required String subjectId,
    required String shopSlug,
  }) async {
    try {
      await ref
          .read(deliveryTrackingCacheProvider)
          .save(
            ownerSubjectId: subjectId,
            shopSlug: shopSlug,
            snapshot: snapshot,
          );
    } on Object {
      // Il cache failure non deve interrompere lo snapshot server-authoritative.
    }
  }

  Future<bool> _commitSnapshot(
    int generation,
    String orderId,
    DeliveryTrackingSnapshot snapshot, {
    required String subjectId,
    required String shopSlug,
    bool realtimeHealthy = false,
    bool authoritative = false,
    _JoinReconciliation? reconciliation,
  }) async {
    final previous = _snapshotCommitTail;
    final turn = Completer<void>();
    _snapshotCommitTail = turn.future;
    await previous;
    try {
      if (!_isCurrent(generation, orderId, reconciliation: reconciliation)) {
        return false;
      }
      final current = state.snapshot;
      final rehydrateCachedContext =
          authoritative &&
          _cacheContextOnly &&
          current != null &&
          current.courierCoordinate == null &&
          snapshot.hasFreshLiveLocation &&
          current.orderStatusVersion == snapshot.orderStatusVersion &&
          current.trackingSessionId == snapshot.trackingSessionId &&
          current.version == snapshot.version &&
          current.observedAt == snapshot.observedAt &&
          current.receivedAt == snapshot.receivedAt &&
          !snapshot.serverTime.isBefore(current.serverTime);
      if (current != null &&
          !isNewerDeliveryTrackingSnapshot(current, snapshot) &&
          !rehydrateCachedContext) {
        final adjustedCurrent = _freshnessAdjusted(current);
        _publish(
          state.copyWith(
            status: DeliveryTrackingStatus.ready,
            snapshot: adjustedCurrent,
            isRefreshing: false,
            failure: null,
            isPollingFallback: realtimeHealthy || adjustedCurrent.isTerminal
                ? false
                : state.isPollingFallback,
          ),
        );
        _recordTrackingSignal(
          current.version == snapshot.version &&
                  current.orderStatusVersion == snapshot.orderStatusVersion &&
                  current.trackingSessionId == snapshot.trackingSessionId
              ? TrackingSignalTelemetry.duplicate
              : TrackingSignalTelemetry.outOfOrder,
        );
        _scheduleFreshnessExpiry(generation, orderId, adjustedCurrent);
        return false;
      }
      await _accept(snapshot, subjectId: subjectId, shopSlug: shopSlug);
      if (!_isCurrent(generation, orderId, reconciliation: reconciliation)) {
        return false;
      }
      _cacheContextOnly = false;
      _publish(
        state.copyWith(
          status: DeliveryTrackingStatus.ready,
          snapshot: _freshnessAdjusted(snapshot),
          failure: null,
          isRefreshing: false,
          isPollingFallback: realtimeHealthy || snapshot.isTerminal
              ? false
              : state.isPollingFallback,
        ),
      );
      _scheduleFreshnessExpiry(generation, orderId, state.snapshot!);
      if (snapshot.isTerminal) await _stopRuntime();
      return true;
    } finally {
      turn.complete();
    }
  }

  Future<void> _clearCacheAfterSnapshots(
    String subjectId,
    DeliveryTrackingCacheStore cache,
  ) async {
    final previous = _snapshotCommitTail;
    final turn = Completer<void>();
    _snapshotCommitTail = turn.future;
    await previous;
    try {
      await cache.clear(ownerSubjectId: subjectId);
      _pendingCacheClearSubjects.remove(subjectId);
      if (!_disposed && _subjectId == subjectId && state.cacheCleanupFailed) {
        _publish(state.copyWith(cacheCleanupFailed: false));
      }
    } on Object {
      _pendingCacheClearSubjects.add(subjectId);
      if (!_disposed && _subjectId == subjectId) {
        _publish(state.copyWith(cacheCleanupFailed: true));
      }
    } finally {
      turn.complete();
    }
  }

  DeliveryTrackingSnapshot _freshnessAdjusted(
    DeliveryTrackingSnapshot snapshot,
  ) {
    final receivedAt = snapshot.receivedAt;
    if (snapshot.freshness == DeliveryTrackingFreshness.fresh &&
        receivedAt != null &&
        ref.read(deliveryTrackingClockProvider)().difference(receivedAt) >=
            ref.read(deliveryTrackingFreshnessThresholdProvider)) {
      return snapshot.copyWith(freshness: DeliveryTrackingFreshness.stale);
    }
    return snapshot;
  }

  void _expireCurrentFreshness() {
    final current = state.snapshot;
    if (current == null) return;
    final adjusted = _freshnessAdjusted(current);
    if (adjusted.freshness != current.freshness) {
      _publish(state.copyWith(snapshot: adjusted));
    }
  }

  void _scheduleFreshnessExpiry(
    int generation,
    String orderId,
    DeliveryTrackingSnapshot snapshot,
  ) {
    _freshnessTimer?.cancel();
    _freshnessTimer = null;
    if (!_runtimeAllowed) return;
    final receivedAt = snapshot.receivedAt;
    if (snapshot.freshness != DeliveryTrackingFreshness.fresh ||
        receivedAt == null) {
      return;
    }
    final deadline = receivedAt.add(
      ref.read(deliveryTrackingFreshnessThresholdProvider),
    );
    final delay = deadline.difference(
      ref.read(deliveryTrackingClockProvider)(),
    );
    if (delay <= Duration.zero) {
      _expireCurrentFreshness();
      return;
    }
    _freshnessTimer = ref.read(appSchedulerProvider).schedule(delay, () {
      if (!_isCurrent(generation, orderId)) return;
      _expireCurrentFreshness();
    });
  }

  Future<void> _stopRuntime() async {
    _subscriptionEpoch++;
    _pendingReconciliation = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _freshnessTimer?.cancel();
    _freshnessTimer = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) await subscription.cancel();
  }

  void _publish(DeliveryTrackingViewState next) {
    if (_disposed) return;
    final previous = state;
    state = next;
    withObservabilityFromRefBestEffort(ref, (observability) {
      final occurredAt = ref.read(deliveryTrackingClockProvider)();
      if (!previous.isPollingFallback && next.isPollingFallback) {
        observability.record(
          ObservabilityEvent.trackingSignal(
            occurredAt: occurredAt,
            signal: TrackingSignalTelemetry.disconnected,
            outcome: ObservabilityOutcome.pending,
          ),
        );
      } else if (previous.isPollingFallback && !next.isPollingFallback) {
        observability.record(
          ObservabilityEvent.trackingSignal(
            occurredAt: occurredAt,
            signal: TrackingSignalTelemetry.reconnected,
            outcome: ObservabilityOutcome.success,
          ),
        );
      }
      final previousSnapshot = previous.snapshot;
      final nextSnapshot = next.snapshot;
      if (next.failure != previous.failure ||
          nextSnapshot?.trackingMode != previousSnapshot?.trackingMode ||
          nextSnapshot?.freshness != previousSnapshot?.freshness) {
        observability.record(
          ObservabilityEvent.trackingAvailability(
            occurredAt: occurredAt,
            mode: _trackingMode(nextSnapshot?.trackingMode),
            availability: next.failure != null
                ? TrackingAvailabilityTelemetry.failed
                : nextSnapshot?.freshness == DeliveryTrackingFreshness.stale
                ? TrackingAvailabilityTelemetry.stale
                : nextSnapshot == null ||
                      nextSnapshot.freshness ==
                          DeliveryTrackingFreshness.unavailable
                ? TrackingAvailabilityTelemetry.disabled
                : TrackingAvailabilityTelemetry.available,
          ),
        );
      }
      if (next.failure != null && next.failure != previous.failure) {
        final failure = _trackingFailureCategory(next.failure!);
        observability.record(
          ObservabilityEvent.backendFailure(
            occurredAt: occurredAt,
            component: ObservabilityComponent.tracking,
            category: failure,
            retryable: const {
              BackendFailureCategory.offline,
              BackendFailureCategory.timeout,
              BackendFailureCategory.unavailable,
            }.contains(failure),
          ),
        );
      }
    });
  }

  void _recordTrackingSignal(TrackingSignalTelemetry signal) {
    recordObservabilityFromRefBestEffort(
      ref,
      () => ObservabilityEvent.trackingSignal(
        occurredAt: ref.read(deliveryTrackingClockProvider)(),
        signal: signal,
        outcome:
            signal == TrackingSignalTelemetry.duplicate ||
                signal == TrackingSignalTelemetry.outOfOrder
            ? ObservabilityOutcome.ignored
            : ObservabilityOutcome.pending,
      ),
    );
  }

  bool _isCurrent(
    int generation,
    String orderId, {
    int? subscriptionEpoch,
    _JoinReconciliation? reconciliation,
  }) =>
      !_disposed &&
      generation == _generation &&
      orderId == _orderId &&
      _subjectId != null &&
      _shopSlug != null &&
      (subscriptionEpoch == null ||
          (subscriptionEpoch == _subscriptionEpoch && _runtimeAllowed)) &&
      (reconciliation == null ||
          (identical(reconciliation, _pendingReconciliation) &&
              _runtimeAllowed));

  bool get _runtimeAllowed => _foreground && _routeVisible;

  DeliveryTrackingFailureKind _failure(Object error) => switch (error) {
    DeliveryTrackingRepositoryException(:final kind) => kind,
    DeliveryTrackingRealtimeException() =>
      DeliveryTrackingFailureKind.unavailable,
    _ => DeliveryTrackingFailureKind.unexpected,
  };
}

TrackingModeTelemetry _trackingMode(DeliveryTrackingMode? mode) =>
    switch (mode) {
      DeliveryTrackingMode.statusOnly => TrackingModeTelemetry.statusOnly,
      DeliveryTrackingMode.externalCarrier =>
        TrackingModeTelemetry.externalCarrier,
      DeliveryTrackingMode.liveCourier => TrackingModeTelemetry.liveCourier,
      null => TrackingModeTelemetry.unavailable,
    };

BackendFailureCategory _trackingFailureCategory(
  DeliveryTrackingFailureKind kind,
) => switch (kind) {
  DeliveryTrackingFailureKind.offline => BackendFailureCategory.offline,
  DeliveryTrackingFailureKind.timeout => BackendFailureCategory.timeout,
  DeliveryTrackingFailureKind.unauthorized =>
    BackendFailureCategory.unauthorized,
  DeliveryTrackingFailureKind.invalid ||
  DeliveryTrackingFailureKind.notFound => BackendFailureCategory.invalidInput,
  DeliveryTrackingFailureKind.unavailable => BackendFailureCategory.unavailable,
  DeliveryTrackingFailureKind.unexpected => BackendFailureCategory.unexpected,
};
