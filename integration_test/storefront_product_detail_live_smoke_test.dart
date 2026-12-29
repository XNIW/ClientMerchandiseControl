import 'package:client_merchandise_control/app/router/app_router.dart';
import 'package:client_merchandise_control/bootstrap.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/config/app_environment.dart';
import 'package:client_merchandise_control/features/home/application/home_controller.dart';
import 'package:client_merchandise_control/features/home/presentation/home_screen.dart';
import 'package:client_merchandise_control/features/product_detail/application/product_detail_controller.dart';
import 'package:client_merchandise_control/features/product_detail/presentation/product_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/live_storefront.dart';

const _unpublishedId = 'ffffffff-ffff-4fff-8fff-ffffffffffff';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Dettaglio published/unpublished usa Storefront v1 reale', (
    tester,
  ) async {
    final config = AppConfig.fromEnvironment();
    expect(config.environment, AppEnvironment.staging);
    expect(config.isStorefrontConfigured, isTrue);

    await bootstrap();
    await tester.pump();

    expect(find.byType(HomeScreen), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    await waitForLiveHome(tester, container);

    final home = container.read(homeControllerProvider).data!;
    final published = [...home.featured, ...home.offers].firstWhere(
      (item) => item.images != null,
      orElse: () => home.featured.first,
    );
    final publishedId = published.id;
    final router = container.read(appRouterProvider);
    router.push(AppRoutes.productLocation(publishedId));
    await tester.pump();
    await waitForLiveDetail(
      tester,
      container,
      publishedId,
      ProductDetailLoadStatus.data,
    );

    var state = container.read(productDetailControllerProvider(publishedId));
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(state.product?.id, publishedId);
    expect(state.product?.name, published.name);
    if (published.images != null) {
      expect(state.product?.images?.detail.scheme, 'https');
      expect(
        find.byKey(ValueKey('storefront-detail-image-$publishedId')),
        findsOneWidget,
      );
    }
    expect(
      find.byKey(const ValueKey('product-detail-availability')),
      findsOneWidget,
    );

    router.push(AppRoutes.productLocation(_unpublishedId));
    await tester.pump();
    await waitForLiveDetail(
      tester,
      container,
      _unpublishedId,
      ProductDetailLoadStatus.unavailable,
    );

    state = container.read(productDetailControllerProvider(_unpublishedId));
    expect(state.product, isNull);
    expect(
      find.byKey(const ValueKey('product-detail-unavailable')),
      findsOneWidget,
    );
    expect(find.textContaining(_unpublishedId), findsNothing);
    expect(tester.takeException(), isNull);

    binding.reportData = <String, Object?>{
      'apiVersion': 'storefront.v1',
      'publishedProduct': 'visible',
      'publishedProductId': publishedId,
      'publishedImage': published.images == null
          ? 'optional-absent'
          : 'detail-public',
      'availability': 'commercial-only',
      'unpublishedProduct': 'unavailable-without-enumeration',
      'customerSession': 'absent',
      'internalDataAccess': 'denied-by-contract',
      'result': 'PASS',
    };
  });
}
