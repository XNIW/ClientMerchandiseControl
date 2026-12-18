import 'delivery_tracking_models.dart';

abstract interface class DeliveryTrackingRepository {
  Future<DeliveryTrackingSnapshot> load({
    required String shopSlug,
    required String orderId,
  });

  /// [onSubscribed] runs after the transport confirms a successful subscription,
  /// including a successful rejoin. It is not a tracking snapshot.
  Stream<DeliveryTrackingSnapshot> watch({
    required String orderId,
    void Function()? onSubscribed,
  });
}

abstract interface class DeliveryTrackingCacheStore {
  Future<DeliveryTrackingSnapshot?> read({
    required String ownerSubjectId,
    required String shopSlug,
    required String orderId,
  });

  Future<void> save({
    required String ownerSubjectId,
    required String shopSlug,
    required DeliveryTrackingSnapshot snapshot,
  });

  Future<void> clear({required String ownerSubjectId});
}
