import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../data/search_assist_data.dart';
import '../domain/search_assist_models.dart';
import '../domain/search_assist_repository.dart';

final searchAssistRepositoryProvider = Provider<SearchAssistRepository>((ref) {
  return SupabaseSearchAssistRepository(
    port: PlatformSearchAssistPort(Supabase.instance.client),
  );
});

final searchHistoryStoreProvider = Provider<SearchHistoryStore>((ref) {
  return SharedPreferencesSearchHistoryStore();
});

final searchAssistControllerProvider =
    NotifierProvider<SearchAssistController, SearchAssistState>(
      SearchAssistController.new,
    );

final class SearchAssistController extends Notifier<SearchAssistState> {
  Timer? _debounce;
  var _requestGeneration = 0;
  var _historyScope = 0;
  late Future<void> _historyReady;
  Future<void> _writes = Future.value();
  String? _shopSlug;

  @override
  SearchAssistState build() {
    final shopSlug = ref.watch(appConfigProvider).storefrontShopSlug;
    _shopSlug = shopSlug;
    final scope = ++_historyScope;
    _historyReady = _writes.then((_) => _loadHistory(shopSlug, scope));
    ref.onDispose(() {
      _debounce?.cancel();
      _requestGeneration++;
      _historyScope++;
    });
    return const SearchAssistState();
  }

  void queryChanged(String raw) {
    final query = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    _debounce?.cancel();
    final generation = ++_requestGeneration;
    if (_shopSlug == null ||
        query.runes.length < 2 ||
        query.runes.length > 80) {
      state = state.copyWith(
        query: query,
        suggestions: const [],
        isLoading: false,
      );
      return;
    }
    state = state.copyWith(
      query: query,
      isLoading: true,
      suggestions: const [],
    );
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final shopSlug = _shopSlug;
      if (shopSlug == null) return;
      try {
        final items = await ref
            .read(searchAssistRepositoryProvider)
            .suggestions(shopSlug: shopSlug, query: query);
        if (generation == _requestGeneration) {
          state = state.copyWith(suggestions: items, isLoading: false);
        }
      } on Object {
        if (generation == _requestGeneration) {
          state = state.copyWith(suggestions: const [], isLoading: false);
        }
      }
    });
  }

  Future<void> submit(String raw) async {
    _debounce?.cancel();
    _requestGeneration++;
    final query = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    state = state.copyWith(
      query: query,
      isLoading: false,
      suggestions: const [],
    );
    if (query.runes.length < 2 || query.runes.length > 80) return;
    await _editHistory(
      (current) => [
        query,
        ...current.where((value) => value.toLowerCase() != query.toLowerCase()),
      ].take(10).toList(growable: false),
    );
  }

  Future<void> remove(String query) => _editHistory(
    (current) => current.where((value) => value != query).toList(),
  );

  Future<void> clear() => _editHistory((_) => const []);

  Future<void> retryHistory() {
    if (state.historyStatus == SearchHistoryStatus.readFailed) {
      state = state.copyWith(historyStatus: SearchHistoryStatus.ready);
      return _historyReady = _loadHistory(_shopSlug, _historyScope);
    }
    return _editHistory((current) => current);
  }

  // La lettura iniziale precede le modifiche, ma né i suggerimenti né i
  // risultati del catalogo dipendono dalla velocità dello storage locale.
  Future<void> _editHistory(List<String> Function(List<String>) edit) async {
    final shopSlug = _shopSlug;
    if (shopSlug == null) return;
    final scope = _historyScope;
    await _historyReady;
    // Non sostituire lo storico su disco con una lista parziale.
    if (scope != _historyScope ||
        state.historyStatus == SearchHistoryStatus.readFailed) {
      return;
    }
    final next = edit(state.history);
    state = state.copyWith(
      history: next,
      historyStatus: SearchHistoryStatus.ready,
    );
    final store = ref.read(searchHistoryStoreProvider);
    // Anche la cancellazione deve arrivare dopo un salvataggio già partito.
    _writes = _writes.then((_) async {
      try {
        await store.write(shopSlug, next);
      } on Exception {
        if (scope == _historyScope && identical(state.history, next)) {
          state = state.copyWith(
            historyStatus: SearchHistoryStatus.writeFailed,
          );
        }
      }
    });
    await _writes;
  }

  Future<void> _loadHistory(String? shopSlug, int scope) async {
    if (shopSlug == null || scope != _historyScope) return;
    try {
      final values = await ref.read(searchHistoryStoreProvider).read(shopSlug);
      if (scope == _historyScope) state = state.copyWith(history: values);
    } on Exception {
      if (scope == _historyScope) {
        state = state.copyWith(historyStatus: SearchHistoryStatus.readFailed);
      }
    }
  }
}
