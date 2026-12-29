import 'package:client_merchandise_control/bootstrap.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/config/app_environment.dart';
import 'package:client_merchandise_control/features/catalog/application/catalog_controller.dart';
import 'package:client_merchandise_control/features/catalog/presentation/catalog_screen.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/live_storefront.dart';
import 'support/product_image_assertions.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Catalogo guest carica categorie e prodotti Storefront v1 reali',
    (tester) async {
      final config = AppConfig.fromEnvironment();
      expect(config.environment, AppEnvironment.staging);
      expect(config.isStorefrontConfigured, isTrue);

      await bootstrap();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('nav-catalog')));
      await tester.pump();

      expect(find.byType(CatalogScreen), findsOneWidget);
      final context = tester.element(find.byType(CatalogScreen));
      final container = ProviderScope.containerOf(context);
      await waitForLiveCatalog(tester, container);

      var state = container.read(catalogControllerProvider);
      expect(state.status, CatalogLoadStatus.data);
      expect(state.categories, isNotEmpty);
      expect(state.items, isNotEmpty);
      expect(state.catalogVersion, greaterThan(0));
      expect(
        state.items,
        everyElement(
          isA<StorefrontProductSummary>().having(
            (item) => item.catalogVersion,
            'catalogVersion',
            state.catalogVersion,
          ),
        ),
      );
      final imageBacked = state.items.where((item) => item.images != null);
      expect(imageBacked, isNotEmpty);
      expect(
        imageBacked,
        everyElement(
          isA<StorefrontProductSummary>().having(
            (item) => item.images!.card.scheme,
            'public card image scheme',
            'https',
          ),
        ),
      );
      expect(find.byKey(const ValueKey('catalog-grid')), findsOneWidget);
      final grid = find.byKey(const ValueKey('catalog-grid'));
      final photo = find.descendant(
        of: grid,
        matching: find.byKey(
          ValueKey('catalog-product-${imageBacked.first.id}'),
        ),
      );
      await expectDecodedProductImage(
        tester,
        photo,
        find.ancestor(of: grid, matching: find.byType(Scrollable)).first,
      );
      final selectedSlug = state.categories.first.slug;
      final category = find.byKey(ValueKey('catalog-category-$selectedSlug'));
      // La ricerca della prima foto può aver smontato l'intestazione.
      if (category.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          category,
          -220,
          scrollable: find
              .descendant(
                of: find.byKey(const PageStorageKey<String>('catalog-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
          maxScrolls: 60,
        );
      }
      await tester.ensureVisible(category);
      await tester.pumpAndSettle();
      await tester.tap(category);
      await tester.pump();
      await waitForLiveCatalog(
        tester,
        container,
        criteria: (state) => state.selectedCategorySlug == selectedSlug,
        attempts: 80,
      );

      state = container.read(catalogControllerProvider);
      expect(state.items, isNotEmpty);
      expect(
        state.items,
        everyElement(
          isA<StorefrontProductSummary>().having(
            (item) => item.category.slug,
            'category slug',
            selectedSlug,
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      binding.reportData = <String, Object?>{
        'apiVersion': 'storefront.v1',
        'catalogVersion': state.catalogVersion,
        'categories': state.categories.length,
        'selectedCategory': selectedSlug,
        'selectedItems': state.items.length,
        'publicImages': state.items.where((item) => item.images != null).length,
        'customerSession': 'absent',
        'pagination': 'keyset-contract',
        'internalDataAccess': 'denied-by-contract',
        'result': 'PASS',
      };
    },
  );
}
