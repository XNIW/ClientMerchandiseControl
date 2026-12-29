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

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Search, filtri e sort usano il contratto staging reale', (
    tester,
  ) async {
    final config = AppConfig.fromEnvironment();
    expect(config.environment, AppEnvironment.staging);
    expect(config.isStorefrontConfigured, isTrue);

    await bootstrap();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('nav-catalog')));
    await tester.pump();

    expect(find.byType(CatalogScreen), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CatalogScreen)),
    );
    await waitForLiveCatalog(
      tester,
      container,
      criteria: (state) => !state.isSearchActive,
    );

    final controller = container.read(catalogControllerProvider.notifier);
    await controller.submitSearch('cafe');
    await waitForLiveCatalog(
      tester,
      container,
      criteria: (state) => state.searchQuery == 'cafe',
    );

    var state = container.read(catalogControllerProvider);
    expect(state.items, isNotEmpty);
    expect(
      state.items.map((item) => item.name.toLowerCase()),
      everyElement(anyOf(contains('café'), contains('cafe'))),
    );
    expect(state.hasCatalogFilters, isFalse);
    final searchItemCount = state.items.length;

    await controller.clearSearch();
    await waitForLiveCatalog(
      tester,
      container,
      criteria: (s) => !s.isSearchActive && !s.hasCatalogFilters,
    );
    await controller.selectAvailability(StorefrontAvailability.available);
    await waitForLiveCatalog(
      tester,
      container,
      criteria: (s) => s.availabilityFilter == StorefrontAvailability.available,
    );
    await controller.setDiscountedOnly(true);
    await waitForLiveCatalog(
      tester,
      container,
      criteria: (s) =>
          s.discountedOnly &&
          s.availabilityFilter == StorefrontAvailability.available,
    );
    await controller.selectSort(StorefrontCatalogSort.priceAscending);
    await waitForLiveCatalog(
      tester,
      container,
      criteria: (candidate) =>
          !candidate.isSearchActive &&
          candidate.availabilityFilter == StorefrontAvailability.available &&
          candidate.discountedOnly &&
          candidate.sort == StorefrontCatalogSort.priceAscending,
    );

    state = container.read(catalogControllerProvider);
    expect(state.items, isNotEmpty);
    expect(
      state.items,
      everyElement(
        isA<StorefrontProductSummary>()
            .having(
              (item) => item.availability,
              'availability',
              StorefrontAvailability.available,
            )
            .having((item) => item.discountBps, 'discount', isNotNull),
      ),
    );
    final prices = state.items.map((item) => item.priceClp).toList();
    expect(prices, orderedEquals([...prices]..sort()));
    expect(tester.takeException(), isNull);

    binding.reportData = <String, Object?>{
      'apiVersion': 'storefront.v1',
      'catalogVersion': state.catalogVersion,
      'search': 'cafe',
      'searchItems': searchItemCount,
      'availability': 'available',
      'discounted': true,
      'sort': 'price_asc',
      'pagination': 'keyset-contract',
      'customerSession': 'absent',
      'internalDataAccess': 'denied-by-contract',
      'result': 'PASS',
    };
  });
}
