enum StorefrontFailureKind {
  cancelled,
  catalogChanged,
  invalidConfiguration,
  invalidPayload,
  offline,
  timeout,
  unauthorized,
  unavailable,
  unknown,
}

class StorefrontFailure implements Exception {
  const StorefrontFailure(this.kind, {required this.code});

  final StorefrontFailureKind kind;
  final String code;

  /// Un errore HTTP non dimostra che il negozio o il prodotto siano ritirati.
  bool get isPublicContractError =>
      code == 'public_contract_unavailable' ||
      code == 'public_contract_unauthorized';

  @override
  String toString() => 'StorefrontFailure(kind: ${kind.name}, code: $code)';
}
