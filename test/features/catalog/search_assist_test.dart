import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/features/catalog/application/search_assist_controller.dart';
import 'package:client_merchandise_control/features/catalog/domain/search_assist_repository.dart';
import 'package:client_merchandise_control/features/catalog/data/search_assist_data.dart';
import 'package:client_merchandise_control/features/catalog/domain/search_assist_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'la cronologia legacy o malformata rimane intatta anche dopo submit e retry',
    () async {
      const key = 'storefront.search_history.v1.storefront-test';
      for (final legacy in <Object>[
        'legacy',
        ['té', 1],
        ['té', ''],
      ]) {
        SharedPreferences.setMockInitialValues({key: legacy});
        final store = SharedPreferencesSearchHistoryStore();
        await expectLater(store.read('storefront-test'), throwsFormatException);
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
            searchHistoryStoreProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(
          searchAssistControllerProvider.notifier,
        );
        await controller.submit('café');
        await controller.retryHistory();
        final state = container.read(searchAssistControllerProvider);
        expect(state.historyStatus, SearchHistoryStatus.readFailed);
        expect(state.query, 'café');
        expect((await SharedPreferences.getInstance()).get(key), legacy);
      }
    },
  );

  testWidgets('una nuova query toglie subito i suggerimenti precedenti', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repository = _DeferredSuggestions();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
        searchAssistRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(searchAssistControllerProvider.notifier);
    controller.queryChanged('café');
    await tester.pump(const Duration(milliseconds: 250));
    repository.pending.complete([
      const StorefrontSearchSuggestion(
        value: 'Café molido',
        kind: StorefrontSearchSuggestionKind.product,
      ),
    ]);
    await tester.pump();
    expect(
      container.read(searchAssistControllerProvider).suggestions,
      hasLength(1),
    );
    controller.queryChanged('té');
    expect(container.read(searchAssistControllerProvider).suggestions, isEmpty);
    controller.queryChanged('');
  });

  testWidgets(
    'cronologia lenta conserva lo storico e rispetta la cancellazione successiva',
    (tester) async {
      final store = _DeferredHistory();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
          searchHistoryStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(
        searchAssistControllerProvider.notifier,
      );
      await tester.pump();
      final submitted = controller.submit('café');
      store.previous.complete(['té']);
      await tester.pump();
      expect(container.read(searchAssistControllerProvider).history, [
        'café',
        'té',
      ]);
      final clear = controller.clear();
      await tester.pump();
      store.firstWrite.complete();
      await Future.wait([submitted, clear]);
      expect(store.saved, isEmpty);
      expect(container.read(searchAssistControllerProvider).history, isEmpty);
    },
  );

  testWidgets(
    'un errore di scrittura locale non interrompe la ricerca né le scritture successive',
    (tester) async {
      final store = _DeferredHistory();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
          searchHistoryStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(
        searchAssistControllerProvider.notifier,
      );
      store.previous.complete([]);
      await tester.pump();
      final submitted = controller.submit('café');
      await tester.pump();
      store.firstWrite.completeError(Exception('storage unavailable'));
      await submitted;
      expect(container.read(searchAssistControllerProvider).query, 'café');
      expect(
        container.read(searchAssistControllerProvider).historyStatus,
        SearchHistoryStatus.writeFailed,
      );
      await controller.retryHistory();
      expect(store.saved, ['café']);
      expect(
        container.read(searchAssistControllerProvider).historyStatus,
        SearchHistoryStatus.ready,
      );
      await controller.submit('té');
      expect(store.saved, ['té', 'café']);
    },
  );

  testWidgets('submit invalida suggerimenti pendenti e spinner', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repository = _DeferredSuggestions();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
        searchAssistRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.read(searchAssistControllerProvider);
    await tester.pump();
    final controller = container.read(searchAssistControllerProvider.notifier);
    controller.queryChanged('caffè');
    await tester.pump(const Duration(milliseconds: 251));
    await controller.submit('caffè');
    expect(container.read(searchAssistControllerProvider).isLoading, isFalse);
    repository.pending.complete([
      const StorefrontSearchSuggestion(
        value: 'vecchio',
        kind: StorefrontSearchSuggestionKind.product,
      ),
    ]);
    await tester.pump();
    expect(container.read(searchAssistControllerProvider).suggestions, isEmpty);
  });

  test('cronologia resta locale, shop-scoped e bounded a dieci', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SharedPreferencesSearchHistoryStore();
    await store.write(
      'storefront-test',
      List.generate(12, (index) => 'ricerca $index'),
    );

    expect(await store.read('storefront-test'), hasLength(10));
    expect(await store.read('other-shop'), isEmpty);
  });

  test(
    'suggerimenti sono pubblicati, tipizzati e senza query identitaria',
    () async {
      final port = _Port();
      final items = await SupabaseSearchAssistRepository(
        port: port,
      ).suggestions(shopSlug: 'storefront-test', query: 'cafè');

      expect(items.single.kind, StorefrontSearchSuggestionKind.product);
      expect(port.parameters, {
        'p_shop_slug': 'storefront-test',
        'p_query': 'cafè',
        'p_limit': 10,
      });
      expect(port.parameters, isNot(contains(anyOf('userId', 'ownerUserId'))));
    },
  );
}

final class _DeferredHistory implements SearchHistoryStore {
  final previous = Completer<List<String>>();
  final firstWrite = Completer<void>();
  List<String> saved = [];
  int writes = 0;
  @override
  Future<List<String>> read(String shopSlug) => previous.future;
  @override
  Future<void> write(String shopSlug, List<String> values) async {
    if (++writes == 1) await firstWrite.future;
    saved = values;
  }
}

final class _Port implements SearchAssistPort {
  Map<String, Object?>? parameters;

  @override
  Future<Object?> invoke(
    String function,
    Map<String, Object?> parameters,
  ) async {
    this.parameters = parameters;
    return {
      'apiVersion': 'storefront-search-suggestions.v1',
      'status': 'ok',
      'items': [
        {'value': 'Caffè pubblicato', 'kind': 'product'},
      ],
      'serverTime': '2026-08-23T12:00:00Z',
    };
  }
}

final class _DeferredSuggestions implements SearchAssistRepository {
  final pending = Completer<List<StorefrontSearchSuggestion>>();
  @override
  Future<List<StorefrontSearchSuggestion>> suggestions({
    required String shopSlug,
    required String query,
  }) => pending.future;
}
