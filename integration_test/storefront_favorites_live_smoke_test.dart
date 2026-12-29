import 'package:client_merchandise_control/app/client_merchandise_control_app.dart';
import 'package:client_merchandise_control/app/router/app_router.dart';
import 'package:client_merchandise_control/bootstrap.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/config/app_environment.dart';
import 'package:client_merchandise_control/features/favorites/application/favorites_controller.dart';
import 'package:client_merchandise_control/features/favorites/presentation/favorites_screen.dart';
import 'package:client_merchandise_control/features/home/application/home_controller.dart';
import 'package:client_merchandise_control/features/home/presentation/home_screen.dart';
import 'package:client_merchandise_control/features/product_detail/application/product_detail_controller.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/features/storefront/cache/storefront_cache_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/favorite_fixture.dart';
import 'support/live_storefront.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('favorite guest live sopravvive a dispose/reopen app', (
    tester,
  ) async {
    final config = AppConfig.fromEnvironment();
    expect(config.environment, AppEnvironment.staging);
    expect(config.googleAuthEnabled, isFalse);
    late String publicationId;

    Future<ProviderContainer> mount(StorefrontCacheDatabase database) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(config),
            storefrontCacheDatabaseProvider.overrideWithValue(database),
            signOutCleanupOverride,
          ],
          child: const ClientMerchandiseControlApp(locale: Locale('es', 'CL')),
        ),
      );
      await tester.pump();
      return ProviderScope.containerOf(
        tester.element(find.byType(ClientMerchandiseControlApp)),
      );
    }

    Future<void> expectListed(ProviderContainer container) async {
      container.read(appRouterProvider).go(AppRoutes.favoritesLocation);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.byType(FavoritesScreen), findsOneWidget);
      expect(
        find.byKey(ValueKey('favorite-entry-$publicationId')),
        findsOneWidget,
      );
    }

    await withFavoriteDatabase(
      (database) async {
        try {
          final container = await mount(database);
          expect(find.byType(HomeScreen), findsOneWidget);
          await waitForLiveHome(tester, container);
          publicationId = container
              .read(homeControllerProvider)
              .data!
              .featured
              .first
              .id;
          expect(
            await container.read(favoritesControllerProvider.future),
            isEmpty,
          );
          container
              .read(appRouterProvider)
              .push(AppRoutes.productLocation(publicationId));
          await tester.pump();
          await waitForLiveDetail(
            tester,
            container,
            publicationId,
            ProductDetailLoadStatus.data,
          );
          final button = find.byKey(
            ValueKey('favorite-product-$publicationId'),
          );
          expect(button, findsOneWidget);
          await tester.tap(button);
          await waitForSavedFavorite(
            tester,
            () => container
                .read(favoritesControllerProvider)
                .requireValue
                .any((entry) => entry.publicationId == publicationId),
          );
          await expectListed(container);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
      (database) async {
        try {
          final container = await mount(database);
          final restored = await container.read(
            favoritesControllerProvider.future,
          );
          expect(restored.single.publicationId, publicationId);
          await expectListed(container);
          expect(
            await container
                .read(favoritesControllerProvider.notifier)
                .toggle(publicationId),
            isFalse,
          );
          expect(
            container.read(favoritesControllerProvider).requireValue,
            isEmpty,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
    expect(tester.takeException(), isNull);

    binding.reportData = <String, Object?>{
      'favoriteGuest': 'PASS',
      'publicationId': publicationId,
      'storage': 'isolated-sqlite',
      'detailToggle': 'PASS',
      'favoritesList': 'PASS',
      'appDisposeReopen': 'PASS',
      'customerSessionRequired': false,
      'serverWrite': false,
      'cleanup': 'PASS',
      'result': 'PASS',
    };
  });
}
