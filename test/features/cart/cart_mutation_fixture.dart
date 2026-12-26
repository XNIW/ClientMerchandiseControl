import 'package:client_merchandise_control/features/cart/domain/cart_failure.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_models.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_repository.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';

const publication = '50000000-0000-4000-8000-000000000001';

CustomerCartSnapshot snapshot({
  int quantity = 0,
  int version = 4,
  String slug = 'storefront-test',
}) => CustomerCartSnapshot(
  shopSlug: slug,
  version: version,
  source: CartSource.account,
  quoteStatus: CartQuoteStatus.indicative,
  requiresCustomerReview: false,
  subtotalClp: quantity * 1200,
  idempotent: false,
  items: [
    if (quantity > 0)
      CartLine(
        publicationId: publication,
        publicName: 'Café público',
        quantity: quantity,
        priceClp: 1200,
        snapshotPriceClp: 1200,
        availability: StorefrontAvailability.available,
        status: CartLineStatus.available,
        changeType: CartLineChangeType.none,
        isGuest: false,
      ),
  ],
);

StorefrontProductSummary product() => StorefrontProductSummary(
  id: publication,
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

final class Remote implements CustomerCartRepository {
  Remote(this.outcomes);
  final List<Object> outcomes;
  final List<CartMutationRequest> requests = [];
  CustomerCartSnapshot? current;
  CartFailureKind? readFailure;
  @override
  Future<CartRemoteResponse> read({required String shopSlug}) async {
    if (readFailure case final failure?) throw CartRepositoryException(failure);
    return CartRemoteResponse(
      status: CartRemoteStatus.ok,
      snapshot: current?.shopSlug == shopSlug
          ? current
          : snapshot(slug: shopSlug),
    );
  }

  @override
  Future<CartRemoteResponse> mutate(CartMutationRequest request) async {
    requests.add(request);
    final outcome = outcomes.removeAt(0);
    if (outcome is CartRepositoryException) throw outcome;
    if (outcome is Future<CartRemoteResponse>) return outcome;
    final response = outcome as CartRemoteResponse;
    if (response.status == CartRemoteStatus.ok) current = response.snapshot;
    return response;
  }

  @override
  Future<CartRemoteResponse> mergeGuest({
    required String shopSlug,
    required List<CartLine> guestItems,
    required int expectedVersion,
    required String idempotencyKey,
  }) async => throw UnimplementedError();
  @override
  Future<CartRemoteResponse> revalidate({
    required String shopSlug,
    required int expectedVersion,
    required String idempotencyKey,
  }) async => throw UnimplementedError();
}

final class Guest implements GuestCartStore {
  CustomerCartSnapshot? saved;
  @override
  Future<CustomerCartSnapshot> read({required String shopSlug}) async =>
      saved ??
      CustomerCartSnapshot.empty(shopSlug: shopSlug, source: CartSource.guest);
  @override
  Future<CustomerCartSnapshot> setProduct({
    required String shopSlug,
    required StorefrontProductSummary product,
    required int quantity,
  }) async {
    final account = snapshot(quantity: quantity, version: 0, slug: shopSlug);
    saved = CustomerCartSnapshot(
      shopSlug: shopSlug,
      version: 0,
      source: CartSource.guest,
      quoteStatus: CartQuoteStatus.indicative,
      requiresCustomerReview: false,
      subtotalClp: account.subtotalClp,
      idempotent: true,
      items: account.items.map((line) => line.copyWith(isGuest: true)).toList(),
    );
    return saved!;
  }

  @override
  Future<CustomerCartSnapshot> setQuantity({
    required String shopSlug,
    required String publicationId,
    required int quantity,
  }) async => throw UnimplementedError();
  @override
  Future<CustomerCartSnapshot> remove({
    required String shopSlug,
    required String publicationId,
  }) async => throw UnimplementedError();
  @override
  Future<CustomerCartSnapshot> clear({required String shopSlug}) async =>
      throw UnimplementedError();
  @override
  Future<CustomerCartSnapshot> retainOnly({
    required String shopSlug,
    required Set<String> publicationIds,
  }) async => throw UnimplementedError();
}
