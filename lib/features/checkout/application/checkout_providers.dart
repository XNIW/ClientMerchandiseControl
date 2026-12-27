import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../account/application/customer_account_controller.dart';
import '../../account/application/customer_account_providers.dart';
import '../../cart/application/cart_controller.dart';
import '../../cart/application/cart_state.dart';
import '../../delivery_context/application/delivery_context_controller.dart';
import '../data/shared_preferences_checkout_draft_store.dart';
import '../data/supabase_checkout_repository.dart';
import '../domain/checkout_models.dart';
import '../domain/checkout_repository.dart';

final checkoutCartStateProvider = Provider<CartState>((ref) {
  return ref.watch(cartControllerProvider);
});

final checkoutAccountStateProvider = Provider<CustomerAccountState>((ref) {
  return ref.watch(customerAccountControllerProvider);
});

final checkoutAccountRetryProvider = Provider<Future<void> Function()>((ref) {
  return ref.read(customerAccountControllerProvider.notifier).retry;
});

final checkoutCartRefreshProvider = Provider<Future<void> Function()>((ref) {
  return ref.read(cartControllerProvider.notifier).refresh;
});

final checkoutDeliveryContextStateProvider = Provider<DeliveryContextState>((
  ref,
) {
  return ref.watch(deliveryContextControllerProvider);
});

final checkoutRepositoryProvider = Provider<CheckoutRepository>((ref) {
  return SupabaseCheckoutRepository(
    port: PlatformCheckoutPort(Supabase.instance.client),
  );
});

final checkoutDraftStoreProvider = Provider<CheckoutDraftStore>((ref) {
  return SharedPreferencesCheckoutDraftStore();
});

final checkoutClockProvider = Provider<DateTime Function()>((ref) {
  return () => DateTime.now().toUtc();
});

/// Il carrello legge solo il journal locale. Il controller che riconcilia
/// l'ordine si avvia quando il cliente sceglie di verificarlo.
final checkoutRecoveryProvider =
    FutureProvider.autoDispose<CheckoutLocalDraft?>((ref) async {
      final owner = ref.watch(
        customerAccountIdentityProvider.select(
          (identity) => identity?.subjectId,
        ),
      );
      final shop = ref.watch(
        appConfigProvider.select((config) => config.storefrontShopSlug),
      );
      if (owner == null || shop == null) return null;
      final draft = await ref
          .watch(checkoutDraftStoreProvider)
          .read(ownerSubjectId: owner, shopSlug: shop);
      if (draft == null ||
          draft.shopSlug != shop ||
          draft.ownerSubjectId != owner) {
        return null;
      }
      if (draft.pendingOperation?.kind == CheckoutPendingOperationKind.order) {
        return draft;
      }
      return draft.orderId != null ? draft : null;
    });
