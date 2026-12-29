import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_state.dart';
import 'package:client_merchandise_control/features/catalog/application/catalog_controller.dart';
import 'package:client_merchandise_control/features/home/application/home_controller.dart';
import 'package:client_merchandise_control/features/product_detail/application/product_detail_controller.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Una cache valida può mostrare dati prima che termini la richiesta live.
bool _confirmed({
  required Enum status,
  required Enum expected,
  required Enum loading,
  required bool isRefreshing,
  required bool isFromCache,
  required bool isStale,
  required StorefrontFailure? failure,
}) {
  if (status == loading || isRefreshing) return false;
  if (status != expected || isFromCache || isStale || failure != null) {
    fail(
      'Storefront atteso $expected, ottenuto $status, cache=$isFromCache, '
      'obsoleto=$isStale, errore=${failure?.kind.name}/${failure?.code}.',
    );
  }
  return true;
}

Future<void> _wait(
  WidgetTester tester,
  ProviderContainer container,
  bool Function() confirmed,
  String screen, {
  int attempts = 160,
}) async {
  bool ready() {
    final backend = container.read(backendReadinessControllerProvider);
    return switch (backend) {
      BackendReadinessState.initializing => false,
      BackendReadinessState.ready => confirmed(),
      _ => fail('Backend staging in ${backend.name} su $screen.'),
    };
  }

  for (var attempt = 0; attempt < attempts; attempt++) {
    expect(tester.takeException(), isNull);
    if (ready()) {
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      if (ready()) return;
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  fail('Nessuna risposta live confermata su $screen.');
}

Future<void> waitForLiveHome(
  WidgetTester tester,
  ProviderContainer container,
) => _wait(tester, container, () {
  final state = container.read(homeControllerProvider);
  return _confirmed(
    status: state.status,
    expected: HomeLoadStatus.data,
    loading: HomeLoadStatus.loading,
    isRefreshing: state.isRefreshing,
    isFromCache: state.isFromCache,
    isStale: state.isStale,
    failure: state.failure,
  );
}, 'Home');

Future<void> waitForLiveCatalog(
  WidgetTester tester,
  ProviderContainer container, {
  bool Function(CatalogState state)? criteria,
  int attempts = 160,
}) => _wait(
  tester,
  container,
  () {
    final state = container.read(catalogControllerProvider);
    return _confirmed(
          status: state.status,
          expected: CatalogLoadStatus.data,
          loading: CatalogLoadStatus.loading,
          isRefreshing: state.isRefreshing,
          isFromCache: state.isFromCache,
          isStale: state.isStale,
          failure: state.failure,
        ) &&
        (criteria?.call(state) ?? true);
  },
  'catalogo',
  attempts: attempts,
);

Future<void> waitForLiveDetail(
  WidgetTester tester,
  ProviderContainer container,
  String publicationId,
  ProductDetailLoadStatus expected,
) => _wait(tester, container, () {
  final state = container.read(productDetailControllerProvider(publicationId));
  return _confirmed(
    status: state.status,
    expected: expected,
    loading: ProductDetailLoadStatus.loading,
    isRefreshing: state.isRefreshing,
    isFromCache: state.isFromCache,
    isStale: state.isStale,
    failure: state.failure,
  );
}, 'dettaglio');
