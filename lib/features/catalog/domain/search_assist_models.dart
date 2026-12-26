enum StorefrontSearchSuggestionKind { product, category, brand }

enum SearchHistoryStatus { ready, readFailed, writeFailed }

final class StorefrontSearchSuggestion {
  const StorefrontSearchSuggestion({required this.value, required this.kind});

  final String value;
  final StorefrontSearchSuggestionKind kind;
}

final class SearchAssistState {
  const SearchAssistState({
    this.history = const [],
    this.historyStatus = SearchHistoryStatus.ready,
    this.suggestions = const [],
    this.isLoading = false,
    this.query = '',
  });

  final List<String> history;
  final SearchHistoryStatus historyStatus;
  final List<StorefrontSearchSuggestion> suggestions;
  final bool isLoading;
  final String query;

  SearchAssistState copyWith({
    List<String>? history,
    SearchHistoryStatus? historyStatus,
    List<StorefrontSearchSuggestion>? suggestions,
    bool? isLoading,
    String? query,
  }) => SearchAssistState(
    history: history ?? this.history,
    historyStatus: historyStatus ?? this.historyStatus,
    suggestions: suggestions ?? this.suggestions,
    isLoading: isLoading ?? this.isLoading,
    query: query ?? this.query,
  );
}
