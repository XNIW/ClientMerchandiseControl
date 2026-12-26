import 'package:integration_test/integration_test.dart';

import '../test/features/checkout/customer_purchase_route_test.dart' as purchase;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  purchase.main();
}
