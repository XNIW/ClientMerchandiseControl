import 'dart:async';
import 'dart:io' show File, pid;

import 'package:client_merchandise_control/features/checkout/data/shared_preferences_checkout_draft_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/features/catalog/catalog_screen_test.dart' as catalog;
import '../test/features/checkout/customer_purchase_route_test.dart'
    as purchase;
import '../test/features/delivery_context/delivery_context_screen_test.dart'
    as delivery;
import '../test/features/orders/presentation/customer_orders_screen_test.dart'
    as orders;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const run = String.fromEnvironment('CMC_CHECKOUT_RUN_ID');
  if (run.isEmpty) {
    purchase.main();
    catalog.registerNativeCatalogJourney();
    orders.registerOrderTrackingTests();
    delivery.registerDeliveryChoiceTests();
    return;
  }
  if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(run)) {
    throw ArgumentError(
      'Occorre un identificatore esadecimale nuovo di 32 caratteri.',
    );
  }
  purchase.registerPurchaseTests(restart: _ProcessRun(run));
}

/// Eseguire due volte con --no-uninstall e lo stesso CMC_CHECKOUT_RUN_ID.
/// La chiave di produzione non viene mai letta o scritta.
final class _ProcessRun
    implements purchase.PurchaseRestart, CheckoutDraftPreferences {
  _ProcessRun(String run) : prefix = 'task054.checkout.$run.';
  final String prefix;
  final _preferences = SharedPreferencesAsync();
  @override
  late final store = SharedPreferencesCheckoutDraftStore(preferences: this);

  @override
  Future<String?> getString(String key) =>
      _preferences.getString('$prefix$key');

  @override
  Future<void> setString(String key, String value) =>
      _preferences.setString('$prefix$key', value);

  @override
  Future<void> remove(String key) => _preferences.remove('$prefix$key');

  @override
  Future<String?> previousRequest() async {
    final seed = await getString('pid');
    final request = await getString('request');
    if (seed == null) {
      expect(request, isNull);
      return null;
    }
    expect(int.parse(seed), isNot(pid));
    expect(request, isNotEmpty);
    return request;
  }

  Future<File> _marker() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/${prefix}inflight');
  }

  @override
  Future<void> beforeReply(String request) async {
    if (!const bool.fromEnvironment('CMC_CHECKOUT_INTERRUPT')) return;
    // Un runner esterno termina soltanto il PID identificato dal marker.
    // Nessuna risposta è consegnata al controller prima della terminazione.
    await recordRequest(request);
    final marker = await _marker();
    await marker.create(exclusive: true);
    await marker.writeAsString(pid.toString(), flush: true);
    await Completer<void>().future.timeout(const Duration(minutes: 2));
  }

  @override
  Future<void> recordRequest(String request) async {
    await setString('request', request);
    await setString('pid', pid.toString());
    debugPrint('CHECKOUT_PROCESS seed pid=$pid');
  }

  @override
  Future<void> clear() async {
    final seed = await getString('pid');
    final marker = await _marker();
    if (await marker.exists()) {
      expect(await marker.readAsString(), seed);
      await marker.delete();
    }
    await remove('request');
    await remove('pid');
    expect(await getString('pid'), isNull);
    expect(await getString('request'), isNull);
    expect(
      await getString(SharedPreferencesCheckoutDraftStore.storageKey),
      isNull,
    );
    debugPrint('CHECKOUT_PROCESS recover seed=$seed pid=$pid');
  }
}
