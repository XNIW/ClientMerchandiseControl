import 'dart:async';

import 'package:client_merchandise_control/core/backend/backend_health_service.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_repository.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_state.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/core/observability/observability_event.dart';
import 'package:client_merchandise_control/core/observability/observability_port.dart';
import 'package:client_merchandise_control/core/observability/observability_providers.dart';
import 'package:client_merchandise_control/core/time/app_scheduler.dart';
import 'package:client_merchandise_control/features/catalog/application/catalog_controller.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/features/storefront/cache/storefront_cache_repository.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_failure.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/manual_app_scheduler.dart';
import '../../../support/collecting_observability.dart';

void main() {
  for (final failure in const [
    StorefrontFailure(
      StorefrontFailureKind.unauthorized,
      code: 'public_contract_unauthorized',
    ),
    StorefrontFailure(
      StorefrontFailureKind.unavailable,
      code: 'public_contract_unavailable',
    ),
  ]) {
    test('errore RPC ${failure.kind.name} consente di riprovare', () async {
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: [() async => throw failure],
      );

      final container = _container(repository);
      addTearDown(container.dispose);
      container.read(catalogControllerProvider);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(catalogControllerProvider).status,
        CatalogLoadStatus.failure,
      );
    });
  }

  test(
    'storefront_search_v1 restituisce la query senza accenti e in minuscolo',
    () async {
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: [() async => _catalogPage([])],
        searchResponses: [
          () async => _searchPage([_product('1', 'Café')], query: 'cafe'),
          () async => _searchPage([_product('2', 'Leche')], query: 'leche'),
        ],
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      final controller = container.read(catalogControllerProvider.notifier);
      await _flush();
      await controller.submitSearch('Café');
      expect(
        container.read(catalogControllerProvider).items.single.name,
        'Café',
      );
      expect(container.read(catalogControllerProvider).searchQuery, 'Café');
      await controller.submitSearch('Té');
      expect(
        container.read(catalogControllerProvider).status,
        CatalogLoadStatus.failure,
      );
      expect(container.read(catalogControllerProvider).items, isEmpty);
    },
  );

  test(
    'la stessa ricerca nel nuovo negozio non riusa i risultati precedenti',
    () async {
      final repository = _CatalogRepository(
        categoryResponses: [
          () async => _categoriesPage(),
          () async => _categoriesPage(),
        ],
        catalogResponses: [
          () async => _catalogPage([]),
          () async => _catalogPage([]),
        ],
        searchResponses: [
          () async => _searchPage([_product('1', 'Café A')], query: 'cafe'),
          () async => _searchPage([_product('2', 'Café B')], query: 'cafe'),
        ],
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      final controller = container.read(catalogControllerProvider.notifier);
      await _flush();
      await controller.submitSearch('cafe');
      expect(
        container.read(catalogControllerProvider).items.single.name,
        'Café A',
      );
      container.read(_shop.notifier).state = 'storefront-other';
      expect(container.read(catalogControllerProvider).items, isEmpty);
      await _flush();
      await controller.submitSearch('cafe');
      expect(
        container.read(catalogControllerProvider).items.single.name,
        'Café B',
      );
      expect(repository.searchCalls, hasLength(2));
    },
  );

  test(
    'telemetry catalogo usa solo bucket e mai query o publication id',
    () async {
      final observability = CollectingObservabilityPort();
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: [
          () async => _catalogPage([_product('1', 'Café Privato')]),
        ],
        searchResponses: [
          () async => _searchPage([
            _product('2', 'Risultato Privato'),
          ], query: 'ricerca sensibile cliente@example.invalid'),
        ],
      );
      final container = _container(repository, observability: observability);
      addTearDown(container.dispose);

      container.read(catalogControllerProvider);
      await _flush();
      await container
          .read(catalogControllerProvider.notifier)
          .submitSearch('ricerca sensibile cliente@example.invalid');

      final events = observability.events
          .where(
            (event) => event.name == ObservabilityEventName.catalogQueryResult,
          )
          .toList();
      expect(events, hasLength(2));
      expect(events.last.attributes['kind'], CatalogQueryKind.search.name);
      final payload = events.last.toSafeMap(environment: 'staging').toString();
      expect(payload, isNot(contains('ricerca sensibile')));
      expect(payload, isNot(contains('cliente@example.invalid')));
      expect(payload, isNot(contains('Café Privato')));
      expect(payload, isNot(contains('50000000-0000-4000-8000-000000000001')));
    },
  );

  test('carica prima pagina e concatena una sola pagina keyset', () async {
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [
        () async => _catalogPage([_product('1', 'Café')], nextCursor: 'cursor'),
        () async => _catalogPage([_product('2', 'Té')]),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);

    expect(
      container.read(catalogControllerProvider).status,
      CatalogLoadStatus.loading,
    );
    await _flush();
    expect(container.read(catalogControllerProvider).items, hasLength(1));

    await container.read(catalogControllerProvider.notifier).loadMore();

    final state = container.read(catalogControllerProvider);
    expect(state.items.map((item) => item.name), ['Café', 'Té']);
    expect(state.nextCursor, isNull);
    expect(repository.catalogCalls.map((call) => call.cursor), [
      null,
      'cursor',
    ]);
    await container.read(catalogControllerProvider.notifier).loadMore();
    expect(repository.catalogCalls, hasLength(2));
  });

  test(
    'page append al limite canonico rispetta budget e una request per pagina',
    () async {
      const pageCount = 36;
      const pageSize = 24;
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: List.generate(pageCount, (pageIndex) {
          return () async => _catalogPage(
            List.generate(
              pageSize,
              (itemIndex) =>
                  _performanceProduct(pageIndex * pageSize + itemIndex),
              growable: false,
            ),
            nextCursor: pageIndex == pageCount - 1
                ? null
                : 'cursor-${pageIndex + 1}',
          );
        }, growable: false),
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      container.read(catalogControllerProvider);
      await _flush();
      final controller = container.read(catalogControllerProvider.notifier);

      for (var warmup = 0; warmup < 5; warmup++) {
        await controller.loadMore();
      }
      final samples = <int>[];
      for (var sample = 0; sample < 30; sample++) {
        final stopwatch = Stopwatch()..start();
        await controller.loadMore();
        stopwatch.stop();
        samples.add(stopwatch.elapsedMicroseconds);
      }

      final p50 = _percentileMicros(samples, 0.50);
      final p95 = _percentileMicros(samples, 0.95);
      final p99 = _percentileMicros(samples, 0.99);
      debugPrint(
        'CATALOG_APPEND_PERF environment=flutter_test_host '
        'warmup=5 samples=30 page_size=$pageSize '
        'p50_us=$p50 p95_us=$p95 p99_us=$p99 requests=${repository.catalogCalls.length}',
      );
      expect(p95, lessThan(500000));
      expect(repository.catalogCalls, hasLength(pageCount));
      expect(
        container.read(catalogControllerProvider).items,
        hasLength(pageCount * pageSize),
      );
    },
    tags: const ['performance'],
  );

  test('cambio categoria cancella e ignora la risposta precedente', () async {
    final stale = Completer<StorefrontCatalogPage>();
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [
        () async => _catalogPage([_product('1', 'Todos')]),
        () => stale.future,
        () async => _catalogPage([_product('3', 'Té filtrado')]),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    container.read(catalogControllerProvider);
    await _flush();

    final first = container
        .read(catalogControllerProvider.notifier)
        .selectCategory('bebidas');
    await Future<void>.delayed(Duration.zero);
    final second = container
        .read(catalogControllerProvider.notifier)
        .selectCategory('te');
    await second;
    stale.complete(_catalogPage([_product('2', 'Risposta stale')]));
    await first;

    final state = container.read(catalogControllerProvider);
    expect(state.selectedCategorySlug, 'te');
    expect(state.items.single.name, 'Té filtrado');
    expect(repository.cancellations[1].isCancelled, isTrue);
  });

  test(
    'catalog_changed durante load-more ricomincia dalla prima pagina',
    () async {
      final repository = _CatalogRepository(
        categoryResponses: [
          () async => _categoriesPage(),
          () async => _categoriesPage(version: 8),
        ],
        catalogResponses: [
          () async =>
              _catalogPage([_product('1', 'Vecchio')], nextCursor: 'next'),
          () => Future.error(
            const StorefrontFailure(
              StorefrontFailureKind.catalogChanged,
              code: 'catalog_changed',
            ),
          ),
          () async => _catalogPage([_product('4', 'Nuovo')], catalogVersion: 8),
        ],
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      container.read(catalogControllerProvider);
      await _flush();

      await container.read(catalogControllerProvider.notifier).loadMore();

      final state = container.read(catalogControllerProvider);
      expect(state.catalogVersion, 8);
      expect(state.items.single.name, 'Nuovo');
      expect(repository.categoryCalls, 2);
      expect(repository.catalogCalls, hasLength(3));
    },
  );

  test(
    'errore incrementale conserva gli item e retry riprende il cursor',
    () async {
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: [
          () async => _catalogPage([_product('1', 'Café')], nextCursor: 'next'),
          () => Future.error(
            const StorefrontFailure(
              StorefrontFailureKind.offline,
              code: 'network_offline',
            ),
          ),
          () async => _catalogPage([_product('2', 'Té')]),
        ],
      );
      final scheduler = ManualAppScheduler();
      final container = _container(repository, scheduler: scheduler);
      addTearDown(container.dispose);
      container.read(catalogControllerProvider);
      await _flush();

      await container.read(catalogControllerProvider.notifier).loadMore();
      expect(container.read(catalogControllerProvider).loadMoreFailed, isTrue);
      expect(container.read(catalogControllerProvider).items, hasLength(1));

      await container.read(catalogControllerProvider.notifier).retry();
      expect(container.read(catalogControllerProvider).items, hasLength(2));
      expect(container.read(catalogControllerProvider).loadMoreFailed, isFalse);
    },
  );

  test(
    'refresh conserva i dati visibili e sostituisce la prima pagina',
    () async {
      final refreshed = Completer<StorefrontCatalogPage>();
      final repository = _CatalogRepository(
        categoryResponses: [
          () async => _categoriesPage(),
          () async => _categoriesPage(version: 8),
        ],
        catalogResponses: [
          () async => _catalogPage([_product('1', 'Prima')]),
          () => refreshed.future,
        ],
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      container.read(catalogControllerProvider);
      await _flush();

      final operation = container
          .read(catalogControllerProvider.notifier)
          .refresh();
      await Future<void>.delayed(Duration.zero);

      var state = container.read(catalogControllerProvider);
      expect(state.isRefreshing, isTrue);
      expect(state.items.single.name, 'Prima');

      refreshed.complete(
        _catalogPage([_product('2', 'Dopo refresh')], catalogVersion: 8),
      );
      await operation;

      state = container.read(catalogControllerProvider);
      expect(state.isRefreshing, isFalse);
      expect(state.catalogVersion, 8);
      expect(state.items.single.name, 'Dopo refresh');
      expect(repository.catalogCalls.map((call) => call.cursor), [null, null]);
    },
  );

  test(
    'ricerca applica debounce, normalizza e pagina sul cursor search',
    () async {
      final scheduler = ManualAppScheduler();
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: [
          () async => _catalogPage([_product('1', 'Prima')]),
        ],
        searchResponses: [
          () async => _searchPage(
            [_product('2', 'Café')],
            query: 'cafe',
            nextCursor: 'search-cursor',
          ),
          () async =>
              _searchPage([_product('3', 'Café molido')], query: 'cafe'),
        ],
      );
      final container = _container(repository, scheduler: scheduler);
      addTearDown(container.dispose);
      container.read(catalogControllerProvider);
      await _flush();

      container
          .read(catalogControllerProvider.notifier)
          .updateSearchQuery('  cafe  ');
      scheduler.advance(const Duration(milliseconds: 299));
      await _flush();
      expect(repository.searchCalls, isEmpty);
      scheduler.advance(const Duration(milliseconds: 1));
      await _flush();

      var state = container.read(catalogControllerProvider);
      expect(state.searchQuery, 'cafe');
      expect(state.items.single.name, 'Café');
      expect(repository.searchCalls.single.query, 'cafe');

      await container.read(catalogControllerProvider.notifier).loadMore();
      state = container.read(catalogControllerProvider);
      expect(state.items.map((item) => item.name), ['Café', 'Café molido']);
      expect(repository.searchCalls.last.cursor, 'search-cursor');
    },
  );

  test(
    'submit dopo il debounce condivide la ricerca lenta e conserva le pagine',
    () async {
      final scheduler = ManualAppScheduler();
      final pending = Completer<StorefrontSearchPage>();
      final repository = _CatalogRepository(
        categoryResponses: [() async => _categoriesPage()],
        catalogResponses: [() async => _catalogPage([])],
        searchResponses: [
          () => pending.future,
          () async =>
              _searchPage([_product('2', 'Café molido')], query: 'cafe'),
        ],
      );
      final container = _container(repository, scheduler: scheduler);
      addTearDown(container.dispose);
      final controller = container.read(catalogControllerProvider.notifier);
      await _flush();
      controller.updateSearchQuery('cafe');
      scheduler.advance(CatalogController.searchDebounce);
      await _flush();
      expect(repository.searchCalls, hasLength(1));
      final same = controller.submitSearch(' cafe ');
      await _flush();
      expect(repository.searchCalls, hasLength(1));
      expect(repository.searchCancellations.single.isCancelled, isFalse);
      pending.complete(
        _searchPage([_product('1', 'Café')], query: 'cafe', nextCursor: 'next'),
      );
      await same;
      await _flush();
      await controller.loadMore();
      await controller.submitSearch('cafe');
      expect(repository.searchCalls.map((call) => call.cursor), [null, 'next']);
      expect(container.read(catalogControllerProvider).items, hasLength(2));
    },
  );

  test(
    'la prima ricerca non ripete la pagina se il catalogo è ancora in volo',
    () async {
      final pending = Completer<StorefrontCatalogPage>();
      final repository = _CatalogRepository(
        categoryResponses: [
          () async => _categoriesPage(),
          () async => _categoriesPage(),
        ],
        catalogResponses: [() => pending.future],
        searchResponses: [
          () async => _searchPage([], query: 'cafe'),
          () async => _searchPage([], query: 'cafe'),
        ],
      );
      final container = _container(repository);
      addTearDown(container.dispose);
      final controller = container.read(catalogControllerProvider.notifier);
      await _flush();
      controller.updateSearchQuery('cafe');
      await controller.submitSearch('cafe');
      pending.complete(_catalogPage([_product('1', 'Vecchio')]));
      await _flush();
      expect(repository.searchCalls, hasLength(1));
      expect(
        container.read(catalogControllerProvider).status,
        CatalogLoadStatus.empty,
      );
      await controller.submitSearch('cafe');
      expect(repository.searchCalls, hasLength(1));
    },
  );

  test('submit della stessa query dopo timeout ritenta la richiesta', () async {
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [() async => _catalogPage([])],
      searchResponses: [
        () => Future.error(
          const StorefrontFailure(
            StorefrontFailureKind.timeout,
            code: 'request_timeout',
          ),
        ),
        () async => _searchPage([_product('1', 'Café')], query: 'cafe'),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    final controller = container.read(catalogControllerProvider.notifier);
    await _flush();
    await controller.submitSearch('cafe');
    expect(
      container.read(catalogControllerProvider).status,
      CatalogLoadStatus.offline,
    );
    await controller.submitSearch('cafe');
    expect(repository.searchCalls, hasLength(2));
    expect(
      container.read(catalogControllerProvider).status,
      CatalogLoadStatus.data,
    );
  });

  test('la stessa ricerca conserva la scadenza del catalogo', () async {
    final scheduler = ManualAppScheduler();
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [() async => _catalogPage([])],
      searchResponses: [
        () async => _searchPage([], query: 'cafe'),
        () async => _searchPage([_product('1', 'Café')], query: 'cafe'),
      ],
    );
    final container = _container(repository, scheduler: scheduler);
    addTearDown(container.dispose);
    final controller = container.read(catalogControllerProvider.notifier);
    await _flush();
    await controller.submitSearch('cafe');
    scheduler.advance(storefrontCacheFreshTtl);
    await controller.submitSearch('cafe');
    expect(repository.searchCalls, hasLength(1));
    scheduler.advance(const Duration(microseconds: 1));
    await controller.submitSearch('cafe');
    expect(repository.searchCalls, hasLength(2));
    expect(container.read(catalogControllerProvider).items.single.name, 'Café');
  });

  test('filtri e sort sono server-side e reset atomico', () async {
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [
        () async => _catalogPage([_product('1', 'Prima')]),
        () async => _catalogPage([_product('2', 'Disponibile')]),
        () async => _catalogPage([_product('3', 'Scontato')]),
        () async => _catalogPage([
          _product('4', 'Prezzo'),
        ], sort: StorefrontCatalogSort.priceAscending),
        () async => _catalogPage([_product('5', 'Reset')]),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    container.read(catalogControllerProvider);
    await _flush();

    final controller = container.read(catalogControllerProvider.notifier);
    await controller.selectAvailability(StorefrontAvailability.available);
    await controller.setDiscountedOnly(true);
    await controller.selectSort(StorefrontCatalogSort.priceAscending);

    var state = container.read(catalogControllerProvider);
    expect(state.availabilityFilter, StorefrontAvailability.available);
    expect(state.discountedOnly, isTrue);
    expect(state.sort, StorefrontCatalogSort.priceAscending);
    expect(repository.catalogCalls.last, (
      cursor: null,
      categorySlug: null,
      availability: StorefrontAvailability.available,
      discounted: true,
      sort: StorefrontCatalogSort.priceAscending,
    ));

    await controller.resetFilters();
    state = container.read(catalogControllerProvider);
    expect(state.hasCatalogFilters, isFalse);
    expect(state.items.single.name, 'Reset');
    expect(repository.catalogCalls, hasLength(5));
  });

  test('ricerca compone categoria e blocca filtri catalog-only', () async {
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [
        () async => _catalogPage([_product('1', 'Prima')]),
      ],
      searchResponses: [
        () async => _searchPage([_product('2', 'Té')], query: 'te'),
        () async => _searchPage([_product('3', 'Té categoria')], query: 'te'),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    container.read(catalogControllerProvider);
    await _flush();

    final controller = container.read(catalogControllerProvider.notifier);
    await controller.submitSearch('te');
    await controller.selectAvailability(StorefrontAvailability.available);
    await controller.setDiscountedOnly(true);
    await controller.selectSort(StorefrontCatalogSort.name);
    await controller.selectCategory('te');

    final state = container.read(catalogControllerProvider);
    expect(state.isSearchActive, isTrue);
    expect(state.selectedCategorySlug, 'te');
    expect(state.hasCatalogFilters, isFalse);
    expect(repository.catalogCalls, hasLength(1));
    expect(repository.searchCalls, hasLength(2));
    expect(repository.searchCalls.last.categorySlug, 'te');
  });

  test('nuova query cancella e scarta una risposta search stale', () async {
    final stale = Completer<StorefrontSearchPage>();
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [
        () async => _catalogPage([_product('1', 'Prima')]),
      ],
      searchResponses: [
        () => stale.future,
        () async => _searchPage([_product('3', 'Té')], query: 'te'),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    container.read(catalogControllerProvider);
    await _flush();

    final controller = container.read(catalogControllerProvider.notifier);
    final first = controller.submitSearch('cafe');
    await Future<void>.delayed(Duration.zero);
    await controller.submitSearch('te');
    stale.complete(_searchPage([_product('2', 'Stale')], query: 'cafe'));
    await first;

    final state = container.read(catalogControllerProvider);
    expect(state.searchQuery, 'te');
    expect(state.items.single.name, 'Té');
    expect(repository.searchCancellations.first.isCancelled, isTrue);
  });

  test('search empty e timeout usano stati coerenti con retry', () async {
    final repository = _CatalogRepository(
      categoryResponses: [() async => _categoriesPage()],
      catalogResponses: [
        () async => _catalogPage([_product('1', 'Prima')]),
      ],
      searchResponses: [
        () async => _searchPage([], query: 'zz'),
        () => Future.error(
          const StorefrontFailure(
            StorefrontFailureKind.timeout,
            code: 'request_timeout',
          ),
        ),
        () async => _searchPage([_product('2', 'Café')], query: 'cafe'),
      ],
    );
    final container = _container(repository);
    addTearDown(container.dispose);
    container.read(catalogControllerProvider);
    await _flush();

    final controller = container.read(catalogControllerProvider.notifier);
    await controller.submitSearch('zz');
    expect(
      container.read(catalogControllerProvider).status,
      CatalogLoadStatus.empty,
    );

    await controller.submitSearch('cafe');
    expect(
      container.read(catalogControllerProvider).status,
      CatalogLoadStatus.offline,
    );
    await controller.retry();
    final state = container.read(catalogControllerProvider);
    expect(state.status, CatalogLoadStatus.data);
    expect(state.items.single.name, 'Café');
  });
}

final _shop = StateProvider((_) => 'storefront-test');

ProviderContainer _container(
  StorefrontRepository repository, {
  AppScheduler? scheduler,
  ObservabilityPort? observability,
}) => ProviderContainer(
  overrides: [
    appConfigProvider.overrideWith(
      (ref) => AppConfig.fromValues(
        appEnvironment: 'staging',
        supabaseUrl: 'https://staging.example.invalid',
        supabasePublishableKey: 'sb_publishable_staging',
        authRedirectUri: AppConfig.allowedAuthRedirectUri,
        googleAuthEnabled: 'false',
        storefrontShopSlug: ref.watch(_shop),
      ),
    ),
    backendReadinessRepositoryProvider.overrideWithValue(
      const _ReadyRepository(),
    ),
    storefrontRepositoryProvider.overrideWithValue(repository),
    if (observability != null)
      observabilityProvider.overrideWithValue(observability),
    if (scheduler != null) appSchedulerProvider.overrideWithValue(scheduler),
    if (scheduler is ManualAppScheduler)
      appClockProvider.overrideWithValue(scheduler.now),
    storefrontCacheRepositoryProvider.overrideWithValue(
      const DisabledStorefrontCacheRepository(),
    ),
  ],
);

Future<void> _flush() async {
  for (var index = 0; index < 5; index += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

StorefrontCategoriesPage _categoriesPage({int version = 7}) =>
    StorefrontCategoriesPage(
      catalogVersion: version,
      categories: const [
        StorefrontCategory(
          id: '40000000-0000-4000-8000-000000000001',
          slug: 'bebidas',
          name: 'Bebidas',
          sortRank: 1,
        ),
        StorefrontCategory(
          id: '40000000-0000-4000-8000-000000000002',
          slug: 'te',
          name: 'Té',
          sortRank: 2,
        ),
      ],
      nextCursor: null,
    );

StorefrontCatalogPage _catalogPage(
  List<StorefrontProductSummary> items, {
  String? nextCursor,
  int catalogVersion = 7,
  StorefrontCatalogSort sort = StorefrontCatalogSort.catalog,
}) => StorefrontCatalogPage(
  catalogVersion: catalogVersion,
  items: items,
  nextCursor: nextCursor,
  sort: sort,
);

StorefrontSearchPage _searchPage(
  List<StorefrontProductSummary> items, {
  required String query,
  String? nextCursor,
  int catalogVersion = 7,
}) => StorefrontSearchPage(
  catalogVersion: catalogVersion,
  query: query,
  items: items,
  nextCursor: nextCursor,
);

StorefrontProductSummary _product(String suffix, String name) {
  final id = '50000000-0000-4000-8000-00000000000$suffix';
  return StorefrontProductSummary(
    id: id,
    category: const StorefrontCategory(
      id: '40000000-0000-4000-8000-000000000001',
      slug: 'bebidas',
      name: 'Bebidas',
      sortRank: 1,
    ),
    name: name,
    priceClp: 1500,
    featured: false,
    sortRank: int.parse(suffix),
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
}

StorefrontProductSummary _performanceProduct(int index) =>
    StorefrontProductSummary(
      id: '50000000-0000-4000-8000-${index.toString().padLeft(12, '0')}',
      category: const StorefrontCategory(
        id: '40000000-0000-4000-8000-000000000001',
        slug: 'bebidas',
        name: 'Bebidas',
        sortRank: 1,
      ),
      name: 'Producto $index',
      priceClp: 1500 + index,
      featured: false,
      sortRank: index,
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

int _percentileMicros(List<int> values, double percentile) {
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * percentile).ceil()];
}

typedef _CatalogResponse = Future<StorefrontCatalogPage> Function();
typedef _CategoryResponse = Future<StorefrontCategoriesPage> Function();
typedef _SearchResponse = Future<StorefrontSearchPage> Function();

typedef _CatalogCall = ({
  String? cursor,
  String? categorySlug,
  StorefrontAvailability? availability,
  bool? discounted,
  StorefrontCatalogSort sort,
});

typedef _SearchCall = ({String query, String? cursor, String? categorySlug});

final class _CatalogRepository implements StorefrontRepository {
  _CatalogRepository({
    required this.categoryResponses,
    required this.catalogResponses,
    this.searchResponses = const [],
  });

  final List<_CategoryResponse> categoryResponses;
  final List<_CatalogResponse> catalogResponses;
  final List<_SearchResponse> searchResponses;
  final List<_CatalogCall> catalogCalls = [];
  final List<_SearchCall> searchCalls = [];
  final List<StorefrontRequestCancellation> cancellations = [];
  final List<StorefrontRequestCancellation> searchCancellations = [];
  var categoryCalls = 0;

  @override
  Future<StorefrontCategoriesPage> fetchCategories({
    required String shopSlug,
    required String? cursor,
    required int limit,
    required StorefrontRequestCancellation cancellation,
  }) {
    cancellations.add(cancellation);
    return categoryResponses[categoryCalls++]();
  }

  @override
  Future<StorefrontCatalogPage> fetchCatalog({
    required String shopSlug,
    required String? cursor,
    required int limit,
    required String? categorySlug,
    required StorefrontCatalogSort sort,
    StorefrontAvailability? availability,
    bool? discounted,
    required StorefrontRequestCancellation cancellation,
  }) {
    cancellations.add(cancellation);
    catalogCalls.add((
      cursor: cursor,
      categorySlug: categorySlug,
      availability: availability,
      discounted: discounted,
      sort: sort,
    ));
    return catalogResponses[catalogCalls.length - 1]();
  }

  @override
  Future<StorefrontHomeData> fetchHome({
    required String shopSlug,
    required StorefrontRequestCancellation cancellation,
  }) => throw UnsupportedError('fetchHome is outside this test');

  @override
  Future<StorefrontProductSummary> fetchProductDetail({
    required String shopSlug,
    required String publicationId,
    required StorefrontRequestCancellation cancellation,
  }) => throw UnsupportedError('fetchProductDetail is outside this test');

  @override
  Future<StorefrontSearchPage> fetchSearch({
    required String shopSlug,
    required String query,
    required String? cursor,
    required int limit,
    required String? categorySlug,
    required StorefrontRequestCancellation cancellation,
  }) {
    cancellations.add(cancellation);
    searchCancellations.add(cancellation);
    searchCalls.add((query: query, cursor: cursor, categorySlug: categorySlug));
    return searchResponses[searchCalls.length - 1]();
  }
}

final class _ReadyRepository implements BackendReadinessRepository {
  const _ReadyRepository();

  @override
  BackendReadinessState get initialState => BackendReadinessState.ready;

  @override
  bool get canCheck => false;

  @override
  Future<BackendReadinessState> check({
    required BackendProbeCancellation cancellation,
  }) async => BackendReadinessState.ready;
}
