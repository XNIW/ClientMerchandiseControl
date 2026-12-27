import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';

/// Una risposta v1 valida può contenere tre modalità tutte disabilitate.
bool hasPurchaseSlots(StorefrontFulfillmentOptions options) {
  if (options.status != FulfillmentOptionsStatus.ok ||
      options.currencyCode != 'CLP') {
    return false;
  }
  return [
    CheckoutFulfillmentMode.pickup,
    CheckoutFulfillmentMode.delivery,
  ].every(
    (mode) =>
        options.isEnabled(mode) &&
        options.slots.any(
          (slot) =>
              slot.mode == mode &&
              slot.startsAt.isAfter(options.serverTime) &&
              slot.endsAt.isAfter(slot.startsAt) &&
              (mode == CheckoutFulfillmentMode.pickup
                  ? options.pickupPoint(slot.pickupPointId) != null &&
                        slot.deliveryZoneId == null
                  : options
                                .deliveryZone(slot.deliveryZoneId)
                                ?.communes
                                .isNotEmpty ==
                            true &&
                        slot.pickupPointId == null),
        ),
  );
}

bool hasOfflinePayments(StorefrontPaymentOptions payments, String shop) =>
    payments.status == PaymentOptionsStatus.ok &&
    payments.shopSlug == shop &&
    payments.currencyCode == 'CLP' &&
    payments.isEnabled(
      CheckoutPaymentMethod.payAtPickup,
      CheckoutFulfillmentMode.pickup,
    ) &&
    payments.isEnabled(
      CheckoutPaymentMethod.cashOnDelivery,
      CheckoutFulfillmentMode.delivery,
    ) &&
    payments.onlineConfiguration == OnlinePaymentConfiguration.notConfigured &&
    payments.option(CheckoutPaymentMethod.onlinePayment)?.enabled == false;

bool sameActivePromotion(
  StorefrontProductSummary home,
  StorefrontProductSummary other,
  DateTime serverTime,
) {
  final promo = home.promotion;
  return promo != null &&
      home.hasDiscount &&
      home.images != null &&
      !serverTime.isBefore(promo.startsAt) &&
      serverTime.isBefore(promo.endsAt) &&
      home.id == other.id &&
      home.catalogVersion == other.catalogVersion &&
      home.images!.version == other.images?.version &&
      home.images!.sha256 == other.images?.sha256 &&
      home.priceClp == other.priceClp &&
      home.compareAtPriceClp == other.compareAtPriceClp &&
      promo.id == other.promotion?.id &&
      promo.startsAt == other.promotion?.startsAt &&
      promo.endsAt == other.promotion?.endsAt;
}
