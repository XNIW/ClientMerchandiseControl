import 'package:client_merchandise_control/features/home/presentation/storefront_product_card.dart';
import 'package:client_merchandise_control/app/design_system/widgets/storefront_status_banner.dart';
import 'package:client_merchandise_control/bootstrap.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_state.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/config/app_environment.dart';
import 'package:client_merchandise_control/features/home/application/home_controller.dart';
import 'package:client_merchandise_control/features/home/presentation/home_screen.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/features/storefront/data/storefront_catalog_dto.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/product_image_assertions.dart';
import 'support/store_readiness.dart';

void main() => registerHomeSmoke(requirePromotion: true);

void registerHomeSmoke({required bool requirePromotion}) {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    requirePromotion
        ? 'Home guest carica il contratto Storefront v1 reale con offerta'
        : 'Home guest mostra immagini verificate e prodotti in evidenza',
    (tester) async {
      final config = AppConfig.fromEnvironment();
      expect(config.environment, AppEnvironment.staging);
      expect(config.isStorefrontConfigured, isTrue);

      await bootstrap();
      await tester.pump();

      expect(find.byType(HomeScreen), findsOneWidget);
      final context = tester.element(find.byType(HomeScreen));
      final container = ProviderScope.containerOf(context);
      await _waitForHomeData(tester, container);

      final state = container.read(homeControllerProvider);
      expect(state.status, HomeLoadStatus.data);
      final data = state.data!;
      expect(data.settings.currency, 'CLP');
      expect(data.categories, isNotEmpty);
      expect(data.featured, isNotEmpty);
      if (requirePromotion) {
        expect(
          data.offers,
          isNotEmpty,
          reason: 'La fixture TEST richiede una promozione attiva.',
        );
      }
      final products = [...data.featured, ...data.offers];
      expect(
        products,
        everyElement(
          isA<StorefrontProductSummary>().having(
            (item) => item.catalogVersion,
            'catalogVersion',
            data.catalogVersion,
          ),
        ),
      );
      final imageBacked = products
          .where((item) => item.images != null)
          .toList();
      expect(imageBacked, isNotEmpty);
      expect(
        imageBacked,
        everyElement(
          isA<StorefrontProductSummary>()
              .having(
                (item) => item.images!.card.scheme,
                'public card image scheme',
                'https',
              )
              .having(
                (item) => item.images!.detail.scheme,
                'public detail image scheme',
                'https',
              ),
        ),
      );
      expect(find.byType(StorefrontStatusBanner), findsNothing);
      Finder section(List<StorefrontProductSummary> list) =>
          find.byWidgetPredicate(
            (widget) =>
                widget is StorefrontProductCollection &&
                identical(widget.products, list),
          );
      final visible = requirePromotion ? data.offers : data.featured;
      final renderedProduct = requirePromotion
          ? visible.firstWhere(
              (p) => p.promotion != null && p.images != null && p.hasDiscount,
              orElse: () =>
                  fail('Serve una promozione con immagine e prezzo ridotto.'),
            )
          : visible.first;
      if (requirePromotion) {
        final shop = config.storefrontShopSlug!;
        final rpc = container.read(storefrontRpcInvokerProvider);
        final offers = StorefrontCatalogDto.decodeCatalog(
          await rpc('storefront_offers_v1', {
            'p_shop_slug': shop,
            'p_limit': data.settings.maximumPageSize,
          }),
        );
        final detail = await container
            .read(storefrontRepositoryProvider)
            .fetchProductDetail(
              shopSlug: shop,
              publicationId: renderedProduct.id,
              cancellation: StorefrontRequestCancellation(),
            );
        final fulfillment =
            await rpc('storefront_fulfillment_options_v1', {
                  'p_shop_slug': shop,
                })
                as Map;
        final now = DateTime.parse(fulfillment['serverTime'] as String);
        final offer = offers.items.singleWhere(
          (p) => p.id == renderedProduct.id,
        );
        expect(sameActivePromotion(renderedProduct, offer, now), isTrue);
        expect(sameActivePromotion(renderedProduct, detail, now), isTrue);
      }
      final card = find.descendant(
        of: section(visible),
        matching: find.byKey(ValueKey('home-product-${renderedProduct.id}')),
      );
      if (card.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          card,
          220,
          scrollable: find
              .descendant(
                of: section(visible),
                matching: find.byType(Scrollable),
              )
              .first,
          maxScrolls: 60,
        );
      }
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.text(renderedProduct.name)),
        findsWidgets,
      );
      final withImage = visible.any((item) => item.images != null)
          ? visible
          : data.featured.any((item) => item.images != null)
          ? data.featured
          : data.offers;
      final photo = requirePromotion
          ? renderedProduct
          : withImage.firstWhere((item) => item.images != null);
      final rail = section(withImage);
      await expectDecodedProductImage(
        tester,
        find.descendant(
          of: rail,
          matching: find.byKey(ValueKey('home-product-${photo.id}')),
        ),
        find.descendant(of: rail, matching: find.byType(Scrollable)).first,
      );
      expect(tester.takeException(), isNull);

      binding.reportData = <String, Object?>{
        'apiVersion': 'storefront.v1',
        'catalogVersion': data.catalogVersion,
        'categories': data.categories.length,
        'featured': data.featured.length,
        'offers': data.offers.length,
        'publicImages': imageBacked.length,
        'productsWithoutImages': products.length - imageBacked.length,
        'customerSession': 'absent',
        'internalDataAccess': 'denied-by-contract',
        'result': 'PASS',
      };
    },
  );
}

Future<void> _waitForHomeData(
  WidgetTester tester,
  ProviderContainer container,
) async {
  for (var attempt = 0; attempt < 160; attempt += 1) {
    final readiness = container.read(backendReadinessControllerProvider);
    final home = container.read(homeControllerProvider);
    if (readiness == BackendReadinessState.ready &&
        home.status == HomeLoadStatus.data) {
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      return;
    }
    if (readiness != BackendReadinessState.initializing &&
        readiness != BackendReadinessState.ready) {
      fail('Readiness staging terminata in ${readiness.name}.');
    }
    if (home.status != HomeLoadStatus.loading &&
        home.status != HomeLoadStatus.data) {
      final failure = home.failure;
      final failureSummary = failure == null
          ? 'none'
          : '${failure.kind.name}/${failure.code}';
      fail(
        'Home staging terminata in ${home.status.name}; '
        'readiness=${readiness.name}; failure=$failureSummary.',
      );
    }
    final exception = tester.takeException();
    if (exception != null) fail('Eccezione Home staging: $exception');
    await tester.pump(const Duration(milliseconds: 250));
  }
  final readiness = container.read(backendReadinessControllerProvider);
  final home = container.read(homeControllerProvider);
  final failure = home.failure;
  final failureSummary = failure == null
      ? 'none'
      : '${failure.kind.name}/${failure.code}';
  fail(
    'Home staging senza dati o immagini verificate entro 40 secondi; '
    'readiness=${readiness.name}; home=${home.status.name}; '
    'failure=$failureSummary.',
  );
}
