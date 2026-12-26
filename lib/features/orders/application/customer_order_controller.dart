import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/observability/observability_event.dart';
import '../../../core/observability/observability_providers.dart';
import '../domain/customer_order_failure.dart';
import '../domain/customer_order_models.dart';
import 'customer_order_providers.dart';

const _customerOrdersUnset = Object();

enum CustomerOrdersStatus { signedOut, loading, ready, offline, failure }

enum CustomerOrdersNotice { cancelled, cancellationFailed }

final class CustomerOrdersState {
  const CustomerOrdersState({
    required this.status,
    this.orders = const [],
    this.nextCursor,
    this.cachedAt,
    this.selectedOrderId,
    this.selectedOrder,
    this.minimumDetailVersion = 0,
    this.failure,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isDetailLoading = false,
    this.isCancelling = false,
    this.notice,
    this.noticeRevision = 0,
  });

  const CustomerOrdersState.signedOut()
    : this(status: CustomerOrdersStatus.signedOut);

  const CustomerOrdersState.loading()
    : this(status: CustomerOrdersStatus.loading, isRefreshing: true);

  final CustomerOrdersStatus status;
  final List<CustomerOrderCard> orders;
  final CustomerOrderCursor? nextCursor;
  final DateTime? cachedAt;
  final String? selectedOrderId;
  final CustomerOrderDetail? selectedOrder;
  final int minimumDetailVersion;
  final CustomerOrderFailureKind? failure;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isDetailLoading;
  final bool isCancelling;
  final CustomerOrdersNotice? notice;
  final int noticeRevision;

  bool get hasMore => nextCursor != null;
  bool get hasCachedData => orders.isNotEmpty || selectedOrder != null;
  bool get isDetailStale =>
      selectedOrder != null && selectedOrder!.version < minimumDetailVersion;

  CustomerOrdersState copyWith({
    CustomerOrdersStatus? status,
    List<CustomerOrderCard>? orders,
    Object? nextCursor = _customerOrdersUnset,
    Object? cachedAt = _customerOrdersUnset,
    Object? selectedOrderId = _customerOrdersUnset,
    Object? selectedOrder = _customerOrdersUnset,
    int? minimumDetailVersion,
    Object? failure = _customerOrdersUnset,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isDetailLoading,
    bool? isCancelling,
    Object? notice = _customerOrdersUnset,
    int? noticeRevision,
  }) {
    return CustomerOrdersState(
      status: status ?? this.status,
      orders: List.unmodifiable(orders ?? this.orders),
      nextCursor: identical(nextCursor, _customerOrdersUnset)
          ? this.nextCursor
          : nextCursor as CustomerOrderCursor?,
      cachedAt: identical(cachedAt, _customerOrdersUnset)
          ? this.cachedAt
          : cachedAt as DateTime?,
      selectedOrderId: identical(selectedOrderId, _customerOrdersUnset)
          ? this.selectedOrderId
          : selectedOrderId as String?,
      selectedOrder: identical(selectedOrder, _customerOrdersUnset)
          ? this.selectedOrder
          : selectedOrder as CustomerOrderDetail?,
      minimumDetailVersion: minimumDetailVersion ?? this.minimumDetailVersion,
      failure: identical(failure, _customerOrdersUnset)
          ? this.failure
          : failure as CustomerOrderFailureKind?,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isDetailLoading: isDetailLoading ?? this.isDetailLoading,
      isCancelling: isCancelling ?? this.isCancelling,
      notice: identical(notice, _customerOrdersUnset)
          ? this.notice
          : notice as CustomerOrdersNotice?,
      noticeRevision: noticeRevision ?? this.noticeRevision,
    );
  }
}

final customerOrderControllerProvider =
    NotifierProvider<CustomerOrderController, CustomerOrdersState>(
      CustomerOrderController.new,
    );

final class CustomerOrderController extends Notifier<CustomerOrdersState> {
  CustomerOrdersState? _lastState;
  CustomerOrderCacheSnapshot? _cache;
  Future<void> _tail = Future<void>.value();
  String? _subjectId;
  String? _shopSlug;
  var _generation = 0;
  var _disposed = false;

  @override
  CustomerOrdersState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    final identity = ref.watch(customerOrderIdentityProvider);
    final shopSlug = ref.watch(customerOrderShopSlugProvider);
    if (identity == null || shopSlug == null) {
      _subjectId = null;
      _shopSlug = null;
      _cache = null;
      const signedOut = CustomerOrdersState.signedOut();
      _lastState = signedOut;
      return signedOut;
    }
    if (_subjectId == identity.subjectId &&
        _shopSlug == shopSlug &&
        _lastState != null) {
      return _lastState!;
    }
    _subjectId = identity.subjectId;
    _shopSlug = shopSlug;
    _cache = null;
    const loading = CustomerOrdersState.loading();
    _lastState = loading;
    final generation = ++_generation;
    scheduleMicrotask(() => _loadContext(generation));
    return loading;
  }

  Future<void> retry() => refresh();

  Future<void> refresh() {
    final generation = ++_generation;
    return _serialized(() => _refreshList(generation));
  }

  Future<void> loadMore() {
    final generation = _generation;
    return _serialized(() async {
      final subjectId = _subjectId;
      final shopSlug = _shopSlug;
      final cursor = _lastState?.nextCursor;
      if (subjectId == null ||
          shopSlug == null ||
          cursor == null ||
          _lastState?.isLoadingMore == true) {
        return;
      }
      _publish(
        (_lastState ?? const CustomerOrdersState.loading()).copyWith(
          isLoadingMore: true,
          failure: null,
        ),
      );
      try {
        final page = await ref
            .read(customerOrderRepositoryProvider)
            .listOrders(shopSlug: shopSlug, cursor: cursor);
        if (!_isCurrent(subjectId, shopSlug, generation)) return;
        final merged = <String, CustomerOrderCard>{
          for (final order in _lastState?.orders ?? const <CustomerOrderCard>[])
            order.id: order,
          for (final order in _newestCards(page.orders)) order.id: order,
        }.values.toList(growable: false);
        final cachedOrders = merged
            .take(customerOrderMaximumCachedCards)
            .toList(growable: false);
        final cachedCursor = merged.length <= customerOrderMaximumCachedCards
            ? page.nextCursor
            : null;
        _cache = _currentCache(subjectId, shopSlug).copyWith(
          orders: cachedOrders,
          nextCursor: cachedCursor,
          clearNextCursor: cachedCursor == null,
          cachedAt: ref.read(customerOrderClockProvider)(),
        );
        if (!await _saveCache(
          generation: generation,
          subjectId: subjectId,
          shopSlug: shopSlug,
          required: false,
        )) {
          return;
        }
        _publish(
          _lastState!.copyWith(
            status: CustomerOrdersStatus.ready,
            orders: merged,
            nextCursor: page.nextCursor,
            failure: null,
            isLoadingMore: false,
            cachedAt: _cache!.cachedAt,
          ),
        );
      } on Object catch (error) {
        if (!_isCurrent(subjectId, shopSlug, generation)) return;
        if (await _purgeIfUnauthorized(
          error,
          subjectId,
          shopSlug,
          generation,
        )) {
          return;
        }
        _publishLoadFailure(error, isLoadingMore: true);
      }
    });
  }

  Future<void> openOrder(
    String orderId, {
    bool forceRefresh = false,
    int? trackingStatusVersion,
  }) {
    final generation = _generation;
    return _serialized(() async {
      final subjectId = _subjectId;
      final shopSlug = _shopSlug;
      if (subjectId == null || shopSlug == null) return;
      // Un evento in coda non deve riaprire un ordine lasciato dal cliente.
      // Una lettura già conclusa può aver coperto anche le versioni successive.
      final selected = _lastState?.selectedOrder;
      if (trackingStatusVersion != null &&
          (selected == null ||
              selected.id != orderId ||
              selected.version >= trackingStatusVersion ||
              selected.fulfillment.mode !=
                  CustomerOrderFulfillmentMode.delivery)) {
        return;
      }
      final cached = _cache?.details[orderId];
      // Se il dettaglio tarda, un refresh manuale non può dimenticare una
      // versione già nota della consegna e riabilitare azioni ormai scadute.
      var minimumVersion = _lastState?.selectedOrderId == orderId
          ? _lastState!.minimumDetailVersion
          : 0;
      if (trackingStatusVersion != null &&
          trackingStatusVersion > minimumVersion) {
        minimumVersion = trackingStatusVersion;
      }
      for (final card in _lastState?.orders ?? const <CustomerOrderCard>[]) {
        if (card.id == orderId && card.version > minimumVersion) {
          minimumVersion = card.version;
        }
      }
      _publish(
        (_lastState ?? const CustomerOrdersState.loading()).copyWith(
          selectedOrderId: orderId,
          selectedOrder: cached,
          minimumDetailVersion: minimumVersion,
          isDetailLoading: forceRefresh || cached == null,
          failure: null,
        ),
      );
      if (cached != null && !forceRefresh) {
        _publish(_lastState!.copyWith(isDetailLoading: false));
      }
      try {
        final detail = await ref
            .read(customerOrderRepositoryProvider)
            .loadOrder(shopSlug: shopSlug, orderId: orderId);
        if (!_isCurrent(subjectId, shopSlug, generation) ||
            _lastState?.selectedOrderId != orderId) {
          return;
        }
        if (detail.version < (cached?.version ?? 0) ||
            detail.version < minimumVersion) {
          throw const CustomerOrderRepositoryException(
            CustomerOrderFailureKind.versionConflict,
          );
        }
        _rememberDetail(detail, subjectId: subjectId, shopSlug: shopSlug);
        if (!await _saveCache(
          generation: generation,
          subjectId: subjectId,
          shopSlug: shopSlug,
          required: false,
        )) {
          return;
        }
        _publish(
          _lastState!.copyWith(
            status: CustomerOrdersStatus.ready,
            selectedOrder: detail,
            orders: _replaceCard(_lastState!.orders, detail),
            isDetailLoading: false,
            failure: null,
            cachedAt: _cache!.cachedAt,
          ),
        );
      } on Object catch (error) {
        if (!_isCurrent(subjectId, shopSlug, generation) ||
            _lastState?.selectedOrderId != orderId) {
          return;
        }
        if (await _purgeIfUnauthorized(
          error,
          subjectId,
          shopSlug,
          generation,
        )) {
          return;
        }
        final failure = _failure(error);
        _publish(
          _lastState!.copyWith(
            status:
                cached != null &&
                    (failure == CustomerOrderFailureKind.offline ||
                        failure == CustomerOrderFailureKind.timeout)
                ? CustomerOrdersStatus.offline
                : CustomerOrdersStatus.failure,
            isDetailLoading: false,
            failure: failure,
          ),
        );
      }
    });
  }

  Future<void> cancelSelectedOrder() {
    final generation = _generation;
    return _serialized(() async {
      final subjectId = _subjectId;
      final shopSlug = _shopSlug;
      final detail = _lastState?.selectedOrder;
      if (subjectId == null ||
          shopSlug == null ||
          detail == null ||
          _lastState?.isDetailStale == true ||
          _lastState?.isCancelling == true ||
          !detail.cancellation.allowed) {
        return;
      }
      var pending = _cache?.pendingCancellation;
      if (pending == null ||
          pending.orderId != detail.id ||
          pending.expectedStatusVersion != detail.version) {
        pending = CustomerOrderPendingCancellation(
          orderId: detail.id,
          expectedStatusVersion: detail.version,
          idempotencyKey: ref.read(
            customerOrderIdempotencyKeyFactoryProvider,
          )(),
          createdAt: ref.read(customerOrderClockProvider)(),
        );
        _cache = _currentCache(
          subjectId,
          shopSlug,
        ).copyWith(pendingCancellation: pending);
        try {
          if (!await _saveCache(
            generation: generation,
            subjectId: subjectId,
            shopSlug: shopSlug,
            required: true,
          )) {
            return;
          }
        } on Object {
          if (!_isCurrent(subjectId, shopSlug, generation)) return;
          _publishCancellationFailure(CustomerOrderFailureKind.unexpected);
          return;
        }
      }
      _publish(
        _lastState!.copyWith(isCancelling: true, failure: null, notice: null),
      );
      try {
        final updated = await ref
            .read(customerOrderRepositoryProvider)
            .cancelOrder(
              shopSlug: shopSlug,
              orderId: detail.id,
              expectedStatusVersion: pending.expectedStatusVersion,
              idempotencyKey: pending.idempotencyKey,
            );
        if (!_isCurrent(subjectId, shopSlug, generation) ||
            _lastState?.selectedOrderId != detail.id) {
          return;
        }
        _rememberDetail(updated, subjectId: subjectId, shopSlug: shopSlug);
        _cache = _cache!.copyWith(clearPendingCancellation: true);
        if (!await _saveCache(
          generation: generation,
          subjectId: subjectId,
          shopSlug: shopSlug,
          required: false,
        )) {
          return;
        }
        _publish(
          _lastState!.copyWith(
            status: CustomerOrdersStatus.ready,
            selectedOrder: updated,
            orders: _replaceCard(_lastState!.orders, updated),
            isCancelling: false,
            failure: null,
            notice: CustomerOrdersNotice.cancelled,
            noticeRevision: _lastState!.noticeRevision + 1,
            cachedAt: _cache!.cachedAt,
          ),
        );
      } on Object catch (error) {
        if (!_isCurrent(subjectId, shopSlug, generation)) return;
        if (await _purgeIfUnauthorized(
          error,
          subjectId,
          shopSlug,
          generation,
        )) {
          return;
        }
        final failure = _failure(error);
        final isAmbiguous =
            failure == CustomerOrderFailureKind.offline ||
            failure == CustomerOrderFailureKind.timeout;
        if (!isAmbiguous) {
          _cache = _cache?.copyWith(clearPendingCancellation: true);
          if (!await _saveCache(
            generation: generation,
            subjectId: subjectId,
            shopSlug: shopSlug,
            required: false,
          )) {
            return;
          }
          try {
            final latest = await ref
                .read(customerOrderRepositoryProvider)
                .loadOrder(shopSlug: shopSlug, orderId: detail.id);
            if (_isCurrent(subjectId, shopSlug, generation) &&
                _lastState?.selectedOrderId == detail.id &&
                latest.version >= detail.version) {
              _rememberDetail(latest, subjectId: subjectId, shopSlug: shopSlug);
              if (!await _saveCache(
                generation: generation,
                subjectId: subjectId,
                shopSlug: shopSlug,
                required: false,
              )) {
                return;
              }
              _publish(
                _lastState!.copyWith(
                  selectedOrder: latest,
                  orders: _replaceCard(_lastState!.orders, latest),
                  cachedAt: _cache!.cachedAt,
                ),
              );
            }
          } on Object {
            // The cancellation result remains authoritative. A later explicit
            // refresh can recover when this best-effort reconciliation fails.
          }
        }
        if (_isCurrent(subjectId, shopSlug, generation)) {
          _publishCancellationFailure(failure);
        }
      }
    });
  }

  void clearSelection() {
    final current = _lastState;
    if (current == null) return;
    _publish(
      current.copyWith(
        selectedOrderId: null,
        selectedOrder: null,
        minimumDetailVersion: 0,
        isDetailLoading: false,
        isCancelling: false,
        failure: null,
        notice: null,
      ),
    );
  }

  void clearNotice() {
    final current = _lastState;
    if (current != null && current.notice != null) {
      _publish(current.copyWith(notice: null));
    }
  }

  Future<void> _loadContext(int generation) {
    return _serialized(() async {
      final subjectId = _subjectId;
      final shopSlug = _shopSlug;
      if (subjectId == null || shopSlug == null || generation != _generation) {
        return;
      }
      try {
        final cached = await ref
            .read(customerOrderCacheStoreProvider)
            .read(ownerSubjectId: subjectId, shopSlug: shopSlug);
        if (!_isCurrent(subjectId, shopSlug, generation) ||
            generation != _generation) {
          return;
        }
        _cache = cached;
        if (cached != null) {
          final current = _lastState;
          final selectedOrderId = current?.selectedOrderId;
          _publish(
            CustomerOrdersState(
              status: CustomerOrdersStatus.loading,
              orders: cached.orders,
              nextCursor: cached.nextCursor,
              cachedAt: cached.cachedAt,
              selectedOrderId: selectedOrderId,
              minimumDetailVersion: current?.minimumDetailVersion ?? 0,
              selectedOrder:
                  current?.selectedOrder ??
                  (selectedOrderId == null
                      ? null
                      : cached.details[selectedOrderId]),
              isDetailLoading: current?.isDetailLoading ?? false,
              isRefreshing: true,
            ),
          );
        }
      } on Object {
        if (!_isCurrent(subjectId, shopSlug, generation)) return;
        _cache = null;
      }
      await _refreshList(generation);
    });
  }

  Future<void> _refreshList(int generation) async {
    final subjectId = _subjectId;
    final shopSlug = _shopSlug;
    if (subjectId == null || shopSlug == null || generation != _generation) {
      return;
    }
    _publish(
      (_lastState ?? const CustomerOrdersState.loading()).copyWith(
        isRefreshing: true,
        isLoadingMore: false,
        isDetailLoading: false,
        isCancelling: false,
        failure: null,
      ),
    );
    try {
      final page = await ref
          .read(customerOrderRepositoryProvider)
          .listOrders(shopSlug: shopSlug);
      if (!_isCurrent(subjectId, shopSlug, generation) ||
          generation != _generation) {
        return;
      }
      final previous = _currentCache(subjectId, shopSlug);
      final orders = _newestCards(page.orders);
      final visibleIds = orders.map((order) => order.id).toSet();
      final retainedDetails = <String, CustomerOrderDetail>{
        for (final entry in previous.details.entries)
          if (visibleIds.contains(entry.key) ||
              entry.key == _lastState?.selectedOrderId)
            entry.key: entry.value,
      };
      _cache = CustomerOrderCacheSnapshot(
        ownerSubjectId: subjectId,
        shopSlug: shopSlug,
        orders: orders,
        details: retainedDetails,
        nextCursor: page.nextCursor,
        pendingCancellation: previous.pendingCancellation,
        cachedAt: ref.read(customerOrderClockProvider)(),
      );
      if (!await _saveCache(
        generation: generation,
        subjectId: subjectId,
        shopSlug: shopSlug,
        required: false,
      )) {
        return;
      }
      final selectedId = _lastState?.selectedOrderId;
      _publish(
        (_lastState ?? const CustomerOrdersState.loading()).copyWith(
          status: CustomerOrdersStatus.ready,
          orders: orders,
          nextCursor: page.nextCursor,
          cachedAt: _cache!.cachedAt,
          selectedOrder: selectedId == null
              ? null
              : retainedDetails[selectedId],
          isRefreshing: false,
          failure: null,
        ),
      );
    } on Object catch (error) {
      if (!_isCurrent(subjectId, shopSlug, generation) ||
          generation != _generation) {
        return;
      }
      if (await _purgeIfUnauthorized(error, subjectId, shopSlug, generation)) {
        return;
      }
      _publishLoadFailure(error);
    }
  }

  void _publishLoadFailure(Object error, {bool isLoadingMore = false}) {
    final current = _lastState ?? const CustomerOrdersState.loading();
    final failure = _failure(error);
    final cached = current.hasCachedData;
    final offline =
        failure == CustomerOrderFailureKind.offline ||
        failure == CustomerOrderFailureKind.timeout;
    _publish(
      current.copyWith(
        status: cached && offline
            ? CustomerOrdersStatus.offline
            : CustomerOrdersStatus.failure,
        failure: failure,
        isRefreshing: false,
        isLoadingMore: isLoadingMore ? false : current.isLoadingMore,
      ),
    );
  }

  void _publishCancellationFailure(CustomerOrderFailureKind failure) {
    final current = _lastState;
    if (current == null) return;
    final offline =
        failure == CustomerOrderFailureKind.offline ||
        failure == CustomerOrderFailureKind.timeout;
    _publish(
      current.copyWith(
        status: offline ? CustomerOrdersStatus.offline : current.status,
        isCancelling: false,
        failure: failure,
        notice: CustomerOrdersNotice.cancellationFailed,
        noticeRevision: current.noticeRevision + 1,
      ),
    );
  }

  void _rememberDetail(
    CustomerOrderDetail detail, {
    required String subjectId,
    required String shopSlug,
  }) {
    final cache = _currentCache(subjectId, shopSlug);
    final details = <String, CustomerOrderDetail>{...cache.details};
    details.remove(detail.id);
    details[detail.id] = detail;
    while (details.length > customerOrderMaximumCachedDetails) {
      details.remove(details.keys.first);
    }
    _cache = cache.copyWith(
      details: details,
      orders: _replaceCard(cache.orders, detail),
      cachedAt: ref.read(customerOrderClockProvider)(),
    );
  }

  List<CustomerOrderCard> _newestCards(List<CustomerOrderCard> page) {
    final visible = {
      for (final order in _lastState?.orders ?? const <CustomerOrderCard>[])
        order.id: order,
    };
    return page
        .map((order) {
          final current = visible[order.id];
          final best = current != null && current.version > order.version
              ? current
              : order;
          final detail = _cache?.details[order.id];
          return detail != null && detail.version > best.version
              ? CustomerOrderCard.fromDetail(detail)
              : best;
        })
        .toList(growable: false);
  }

  List<CustomerOrderCard> _replaceCard(
    List<CustomerOrderCard> orders,
    CustomerOrderDetail detail,
  ) {
    if (!orders.any((order) => order.id == detail.id)) return orders;
    return orders
        .map(
          (order) => order.id == detail.id && order.version <= detail.version
              ? CustomerOrderCard.fromDetail(detail)
              : order,
        )
        .toList(growable: false);
  }

  CustomerOrderCacheSnapshot _currentCache(String subjectId, String shopSlug) {
    return _cache ??
        CustomerOrderCacheSnapshot(
          ownerSubjectId: subjectId,
          shopSlug: shopSlug,
          orders: const [],
          details: const {},
          nextCursor: null,
          pendingCancellation: null,
          cachedAt: ref.read(customerOrderClockProvider)(),
        );
  }

  Future<bool> _saveCache({
    required int generation,
    required String subjectId,
    required String shopSlug,
    required bool required,
  }) async {
    if (!_isCurrent(subjectId, shopSlug, generation)) return false;
    final cache = _cache;
    if (cache == null ||
        cache.ownerSubjectId != subjectId ||
        cache.shopSlug != shopSlug) {
      return false;
    }
    try {
      await ref.read(customerOrderCacheStoreProvider).save(cache);
      return _isCurrent(subjectId, shopSlug, generation);
    } on Object {
      if (required) rethrow;
      return _isCurrent(subjectId, shopSlug, generation);
    }
  }

  Future<bool> _purgeIfUnauthorized(
    Object error,
    String subjectId,
    String shopSlug,
    int generation,
  ) async {
    if (_failure(error) != CustomerOrderFailureKind.unauthorized) return false;
    try {
      await ref
          .read(customerOrderCacheStoreProvider)
          .clear(ownerSubjectId: subjectId, shopSlug: shopSlug);
    } on Object {
      // La UI viene comunque azzerata; il cleanup Auth ritenterà la rimozione.
    }
    if (!_isCurrent(subjectId, shopSlug, generation)) return true;
    _cache = null;
    _publish(
      const CustomerOrdersState(
        status: CustomerOrdersStatus.failure,
        failure: CustomerOrderFailureKind.unauthorized,
      ),
    );
    return true;
  }

  CustomerOrderFailureKind _failure(Object error) {
    if (error is CustomerOrderRepositoryException) return error.kind;
    return CustomerOrderFailureKind.unexpected;
  }

  bool _isCurrent(String subjectId, String shopSlug, int generation) {
    return !_disposed &&
        _subjectId == subjectId &&
        _shopSlug == shopSlug &&
        generation == _generation;
  }

  Future<void> _serialized(Future<void> Function() operation) {
    final generation = _generation;
    final next = _tail.then((_) async {
      if (!_disposed && generation == _generation) await operation();
    });
    _tail = next.then<void>((_) {}, onError: (_, _) {});
    return next;
  }

  void _publish(CustomerOrdersState next) {
    if (_disposed) return;
    final previous = _lastState;
    _lastState = next;
    state = next;
    withObservabilityFromRefBestEffort(ref, (observability) {
      final occurredAt = ref.read(customerOrderClockProvider)();
      final previousStatus = previous?.selectedOrder?.status;
      final nextStatus = next.selectedOrder?.status;
      if (nextStatus != null && nextStatus != previousStatus) {
        observability.record(
          ObservabilityEvent.orderStatus(
            occurredAt: occurredAt,
            status: _orderStatusGroup(nextStatus),
            source: previousStatus == null
                ? OrderStatusSource.initialLoad
                : OrderStatusSource.refresh,
          ),
        );
      }
      if (next.failure != null && next.failure != previous?.failure) {
        final failure = _orderFailureCategory(next.failure!);
        observability.record(
          ObservabilityEvent.backendFailure(
            occurredAt: occurredAt,
            component: ObservabilityComponent.orders,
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
}

OrderStatusGroup _orderStatusGroup(CustomerOrderStatus status) =>
    switch (status) {
      CustomerOrderStatus.confirmed => OrderStatusGroup.open,
      CustomerOrderStatus.accepted ||
      CustomerOrderStatus.preparing ||
      CustomerOrderStatus.ready ||
      CustomerOrderStatus.outForDelivery => OrderStatusGroup.processing,
      CustomerOrderStatus.completed => OrderStatusGroup.fulfilled,
      CustomerOrderStatus.rejected ||
      CustomerOrderStatus.cancelled => OrderStatusGroup.cancelled,
    };

BackendFailureCategory _orderFailureCategory(
  CustomerOrderFailureKind kind,
) => switch (kind) {
  CustomerOrderFailureKind.offline => BackendFailureCategory.offline,
  CustomerOrderFailureKind.timeout => BackendFailureCategory.timeout,
  CustomerOrderFailureKind.unauthorized => BackendFailureCategory.unauthorized,
  CustomerOrderFailureKind.invalid ||
  CustomerOrderFailureKind.notFound ||
  CustomerOrderFailureKind.notCancellable =>
    BackendFailureCategory.invalidInput,
  CustomerOrderFailureKind.versionConflict ||
  CustomerOrderFailureKind.idempotencyConflict =>
    BackendFailureCategory.conflict,
  CustomerOrderFailureKind.unavailable => BackendFailureCategory.unavailable,
  CustomerOrderFailureKind.unexpected => BackendFailureCategory.unexpected,
};
