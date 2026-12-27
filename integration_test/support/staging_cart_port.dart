import 'package:client_merchandise_control/features/cart/data/supabase_customer_cart_repository.dart';

/// Riduce le operazioni del pilota alle due modifiche deliberate dalla UI.
final class StagingCartPort implements CustomerCartPort {
  StagingCartPort({
    required this.remote,
    required this.validateOwner,
    required this.shop,
    required this.publication,
  });

  final CustomerCartPort remote;
  final void Function({required bool writing}) validateOwner;
  final String shop;
  final String publication;
  bool enabled = false;
  int _quantity = 0;
  bool rejected = false;

  bool get complete => !rejected && _quantity == 2;

  @override
  Future<Object?> invoke(String function, Map<String, Object?> parameters) {
    final writing = function != 'customer_cart_read_v1';
    try {
      validateOwner(writing: writing);
      if (parameters['p_shop_slug'] != shop ||
          (writing &&
              !(enabled &&
                  _quantity < 2 &&
                  function == 'customer_cart_mutate_v1' &&
                  parameters['p_operation'] == 'set' &&
                  parameters['p_publication_id'] == publication &&
                  parameters['p_quantity'] == _quantity + 1))) {
        throw StateError('Operazione carrello fuori perimetro');
      }
    } catch (_) {
      rejected = true;
      rethrow;
    }
    if (writing) _quantity++;
    return remote.invoke(function, parameters);
  }
}
