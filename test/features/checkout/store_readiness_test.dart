import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:client_merchandise_control/features/storefront/data/storefront_home_dto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../integration_test/support/store_readiness.dart';
import '../storefront/storefront_test_fixture.dart';
import 'checkout_test_support.dart';

void main() {
  test(
    'tre modalità non dimostrano che ritiro e consegna siano disponibili',
    () {
      final fixture = checkoutTestOptions();
      StorefrontFulfillmentOptions options({
        bool zone = true,
        bool slots = true,
        bool modes = true,
        DateTime? now,
      }) => StorefrontFulfillmentOptions(
        status: fixture.status,
        shopSlug: fixture.shopSlug,
        currencyCode: fixture.currencyCode,
        timeZone: fixture.timeZone,
        modes: modes
            ? fixture.modes
            : fixture.modes
                  .map(
                    (item) =>
                        CheckoutModeOption(mode: item.mode, enabled: false),
                  )
                  .toList(),
        pickupPoints: fixture.pickupPoints,
        deliveryZones: zone ? fixture.deliveryZones : [],
        slots: slots ? fixture.slots : [],
        serverTime: now ?? fixture.serverTime,
      );
      expect(hasPurchaseSlots(options()), isTrue);
      expect(hasPurchaseSlots(options(slots: false)), isFalse);
      expect(hasPurchaseSlots(options(modes: false)), isFalse);
      expect(hasPurchaseSlots(options(zone: false)), isFalse);
      expect(
        hasPurchaseSlots(options(now: fixture.slots.first.startsAt)),
        isFalse,
      );
    },
  );

  test('pagamento alla consegna e al ritiro richiedono entrambi i metodi', () {
    const shop = 'storefront-test';
    expect(hasOfflinePayments(checkoutTestPaymentOptions(), shop), isTrue);
    expect(
      hasOfflinePayments(
        checkoutTestPaymentOptions(cashOnDeliveryEnabled: false),
        shop,
      ),
      isFalse,
    );
    expect(
      hasOfflinePayments(
        checkoutTestPaymentOptions(payAtPickupEnabled: false),
        shop,
      ),
      isFalse,
    );
    expect(
      hasOfflinePayments(checkoutTestPaymentOptions(), 'altro-negozio'),
      isFalse,
    );
  });

  test('il prezzo di confronto da solo non prova una promozione attiva', () {
    final payload = validStorefrontHomePayload();
    final product = StorefrontHomeDto.decode(payload).offers.first;
    final start = product.promotion!.startsAt;
    expect(sameActivePromotion(product, product, start), isTrue);
    expect(
      sameActivePromotion(product, product, product.promotion!.endsAt),
      isFalse,
    );
    final raw = (payload['offers'] as List).first as Map;
    (raw['promotion'] as Map)['id'] = '70000000-0000-4000-8000-000000000002';
    expect(
      sameActivePromotion(
        product,
        StorefrontHomeDto.decode(payload).offers.first,
        start,
      ),
      isFalse,
    );
    raw.remove('promotion');
    expect(
      sameActivePromotion(
        product,
        StorefrontHomeDto.decode(payload).offers.first,
        start,
      ),
      isFalse,
    );
  });
}
