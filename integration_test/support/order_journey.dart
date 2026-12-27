import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:client_merchandise_control/core/formatting/clp_currency_formatter.dart';
import 'package:client_merchandise_control/features/checkout/data/shared_preferences_checkout_draft_store.dart';
import 'package:client_merchandise_control/features/checkout/data/supabase_checkout_repository.dart';
import 'package:client_merchandise_control/features/checkout/domain/checkout_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
// Come nel gate nativo del carrello, intercetta anche errori dopo il test.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:test_api/src/backend/invoker.dart' show Invoker;

import 'native_ios_semantics.dart';

void checkOrder(bool ok, String step) {
  if (!ok) throw StateError(step);
}

/// Il chiamante seleziona un solo ambiente prima di avviare l'app.
void registerOrderJourney(
  String label,
  String inputFile,
  OrderJourney Function(String, Map<String, dynamic>) prepare,
) {
  late final _OrderBinding binding;
  OrderJourney? candidate;
  // Registrato prima del binding, eseguito dopo il teardown SDK (LIFO).
  tearDownAll(() async {
    final run = candidate;
    if (run == null) return;
    final success = await binding.allTestsPassed.future;
    await Future<void>.delayed(Duration.zero);
    if (!success ||
        !binding.completed ||
        binding.failureMethodsDetails.isNotEmpty ||
        Invoker.current?.liveTest.state.result.isFailing != false) {
      await run.mark('fail', {'type': 'test', 'phase': 'teardown'});
    }
    checkOrder(
      success &&
          binding.completed &&
          binding.failureMethodsDetails.isEmpty &&
          Invoker.current?.liveTest.state.result.isFailing == false &&
          !await run.file(run.unexpectedSendMarker).exists(),
      'chiusura',
    );
    await run.mark('pass');
  });
  binding = _OrderBinding();
  prepareNativeIosSemantics(binding);
  testWidgets(label, (tester) async {
    checkOrder(kDebugMode, 'debug');
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/$inputFile');
    late final OrderJourney run;
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      run = prepare(dir.path, data);
    } catch (error, stack) {
      Error.throwWithStackTrace(
        StateError('Preparazione ordine: ${error.runtimeType}'),
        stack,
      );
    }
    try {
      await run.execute(tester);
      checkOrder(tester.takeException() == null, 'eccezione Flutter');
      candidate = run;
    } catch (error, stack) {
      await run.mark('fail', {
        'type': error.runtimeType.toString(),
        'phase': run.phase,
      });
      Error.throwWithStackTrace(
        StateError('Acquisto ${run.phase} (${error.runtimeType})'),
        stack,
      );
    }
  });
}

final class _OrderBinding extends IntegrationTestWidgetsFlutterBinding {
  bool completed = false;
  @override
  void postTest() {
    final success = Invoker.current?.liveTest.state.result.isFailing == false;
    super.postTest();
    completed = success;
  }
}

abstract base class OrderJourney implements CheckoutPort {
  OrderJourney(this.path, this.data);
  final String path;
  final Map<String, dynamic> data;
  final draft = SharedPreferencesCheckoutDraftStore();
  late final String scenario = data['case'] as String;
  late final String shop = data['shop'] as String;
  late final bool delivery = scenario == 'delivery';
  late final bool restart;
  CheckoutPort get remote;
  String phase = 'boot';
  String? orderId;
  String? orderCode;
  int? version;
  int attempts = 0;
  bool allowSend = false;
  bool canRetry = false;
  int reads = 0;
  String get unexpectedSendMarker => 'extra';
  File file(String key) => File('$path/${data['namespace']}.$key');
  Future<void> mark(String key, [Map<String, Object?> other = const {}]) async {
    final tmp = file('$key.tmp');
    await tmp.writeAsString(jsonEncode({'pid': pid, ...other}), flush: true);
    await tmp.rename(file(key).path);
  }

  Future<void> barrier(String key) async {
    final until = DateTime.now().add(const Duration(seconds: 9));
    while (!await file('allow-$key').exists()) {
      checkOrder(DateTime.now().isBefore(until), 'barriera $key');
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  Future<CheckoutLocalDraft?> read() =>
      draft.read(ownerSubjectId: data['owner'] as String, shopSlug: shop);

  void validateSession();
  Future<void> execute(WidgetTester tester);

  @override
  Future<Object?> invoke(
    String function,
    Map<String, Object?> parameters,
  ) async {
    validateSession();
    if (function.startsWith('customer_checkout_quote_create_')) {
      version = parameters['p_cart_version'] as int;
    }
    if (function == 'customer_order_read_v2') {
      checkOrder(parameters['p_order_id'] == orderId, 'lettura ordine');
      reads++;
    }
    if (function != 'customer_order_create_v2') {
      return remote.invoke(function, parameters);
    }
    final elapsed = Stopwatch()..start();
    if (!allowSend) {
      file(
        unexpectedSendMarker,
      ).writeAsStringSync('invio inatteso', flush: true);
      throw StateError('invio inatteso');
    }
    allowSend = false;
    attempts++;
    final op = (await read())!.pendingOperation!;
    final method = delivery ? 'cash_on_delivery' : 'pay_at_pickup';
    checkOrder(
      op.kind == CheckoutPendingOperationKind.order &&
          op.cartVersion == version &&
          op.quoteId == parameters['p_quote_id'] &&
          op.expectedQuoteVersion == parameters['p_expected_quote_version'] &&
          op.idempotencyKey == parameters['p_idempotency_key'] &&
          op.paymentMethod ==
              (delivery
                  ? CheckoutPaymentMethod.cashOnDelivery
                  : CheckoutPaymentMethod.payAtPickup) &&
          method == parameters['p_payment_method'],
      'journal',
    );
    if (!restart && attempts == 1) {
      await mark('before', {'params': parameters, 'version': version});
      await barrier('before');
      if (scenario == 'before') {
        canRetry = true;
        throw const SocketException('prima della trasmissione');
      }
    } else {
      final prior =
          jsonDecode(await file('before').readAsString())
              as Map<String, dynamic>;
      checkOrder(
        jsonEncode(parameters) == jsonEncode(prior['params']) &&
            version == prior['version'],
        'replay',
      );
    }
    validateSession();
    final result = await remote.invoke(function, parameters) as Map;
    final replay = restart || attempts == 2 && scenario == 'timeout';
    checkOrder(
      result['status'] == 'ok' &&
          result['idempotent'] == replay &&
          result['currencyCode'] == 'CLP' &&
          result['totalClp'] == data['expectedTotal'] &&
          (orderId == null || orderId == result['orderId']),
      'ricevuta',
    );
    orderId = result['orderId'] as String;
    orderCode = result['orderCode'] as String;
    if (!replay) {
      await mark('commit', {
        'id': orderId,
        'elapsedMs': elapsed.elapsedMilliseconds,
        'attempts': attempts,
      });
      if (scenario == 'cut' || delivery) {
        // Il primo processo non deve ricevere alcuna risposta, nemmeno
        // un timeout. Il controllore esterno verifica il termine del PID.
        await Completer<void>().future;
      }
      await barrier('commit');
      canRetry = scenario == 'timeout';
      if (scenario == 'timeout') throw TimeoutException('risposta persa');
    }
    return result;
  }

  Future<void> verifyRestart() async {
    if (restart) {
      final committed = jsonDecode(await file('commit').readAsString()) as Map;
      final killed = jsonDecode(await file('killed').readAsString()) as Map;
      checkOrder(
        committed['pid'] != pid &&
            killed['pid'] == committed['pid'] &&
            (killed['upperBoundMs'] as int) < 10000 &&
            committed['attempts'] == 1 &&
            !await file('extra').exists() &&
            !await file('fail').exists(),
        'nuovo processo',
      );
      orderId = committed['id'] as String;
      version =
          (jsonDecode(await file('before').readAsString()) as Map)['version']
              as int;
    }
  }

  late WidgetTester tester;
  Future<void> wait(String step, bool Function() ready) async {
    phase = step.replaceAll(
      RegExp(
        r'[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}',
        caseSensitive: false,
      ),
      'id',
    );
    final until = DateTime.now().add(const Duration(seconds: 18));
    while (!ready()) {
      checkOrder(DateTime.now().isBefore(until), 'attesa $step');
      await tester.pump(const Duration(milliseconds: 70));
    }
  }

  Finder findKey(String key) => find.byKey(ValueKey(key));
  Future<Finder> show(String key) async {
    final target = findKey(key);
    await wait(key, () => target.evaluate().isNotEmpty);
    await tester.ensureVisible(target);
    await wait(key, () {
      if (target.hitTestable().evaluate().isEmpty) return false;
      final widget = tester.widget(target);
      return widget is! ButtonStyleButton || widget.enabled;
    });
    return target;
  }

  Future<void> tap(String key) async {
    await tester.tap(await show(key));
    await tester.pumpAndSettle();
  }

  Future<void> purchase({
    required bool Function() offlineBlocked,
    required Future<void> Function() reconnect,
  }) async {
    final format = ClpCurrencyFormatter();
    final amount = format.format(data['expectedTotal']);
    final subtotal = format.format(data['subtotal'] ?? 3980);
    if (restart) {
      await tap('nav-cart');
      await show('cart-recover-order');
      checkOrder(
        attempts == 0 &&
            offlineBlocked() &&
            find.text('Verificar mi pedido').evaluate().isNotEmpty,
        'ripresa offline',
      );
      await mark('offline');
      await barrier('offline');
      await reconnect();
      final retry = await show('cart-recover-order');
      allowSend = true;
      await tester.tap(retry);
      await tester.pumpAndSettle();
    } else {
      final item = data['publication'] as String;
      validateSession();
      await tap('nav-catalog');
      await tester.enterText(
        await show('catalog-search'),
        data['query'] as String? ?? 'Café',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tap('open-product-$item');
      await show('product-detail-content');
      validateSession();
      await tap('add-to-cart-$item');
      await tester.tap(
        find.byTooltip(
          MaterialLocalizations.of(
            tester.element(findKey('product-detail-content')),
          ).backButtonTooltip,
        ),
      );
      await tester.pumpAndSettle();
      await tap('nav-cart');
      await tap('cart-increase-$item');
      await wait(
        'totale carrello',
        () => find.text(subtotal).evaluate().isNotEmpty,
      );
      await tap('cart-checkout');
      await tap('checkout-mode-${data['mode']}');
      await tap('checkout-next-mode');
      await tap('checkout-next-destination');
      await tap('checkout-slot-${data['slot']}');
      await tap('checkout-next-slot');
      await tap(
        delivery
            ? 'checkout-payment-cashOnDelivery'
            : 'checkout-payment-payAtPickup',
      );
      await tap('checkout-create-quote');
      await show('checkout-authoritative-total');
      checkOrder(
        find
            .descendant(
              of: findKey('checkout-authoritative-total'),
              matching: find.text(amount),
            )
            .evaluate()
            .isNotEmpty,
        'preventivo',
      );
      await tap('checkout-confirm-quote');
      await tap('checkout-open-payment');
      checkOrder(
        tester.widget<Text>(await show('payment-authoritative-total')).data ==
            amount,
        'pagamento',
      );
      final button = await show('payment-confirm-order');
      allowSend = true;
      await tester.tap(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      if (scenario == 'before' || scenario == 'timeout') {
        await wait(
          'incertezza',
          () => find
              .textContaining('No sabemos si la tienda recibió tu pedido')
              .evaluate()
              .isNotEmpty,
        );
        checkOrder(attempts == 1 && canRetry, 'doppio tap e barriera');
        final retry = await show('storefront-status-action');
        allowSend = true;
        await tester.tap(retry);
        await tester.pumpAndSettle();
      }
    }
    await show('checkout-order-authoritative-total');
    checkOrder(
      attempts ==
              (!restart && (scenario == 'before' || scenario == 'timeout')
                  ? 2
                  : 1) &&
          (!restart && scenario != 'timeout' || reads == 1) &&
          orderId != null &&
          (await read())?.orderId == orderId &&
          find
              .descendant(
                of: findKey('checkout-order-authoritative-total'),
                matching: find.text(amount),
              )
              .evaluate()
              .isNotEmpty &&
          find.text(orderCode!).evaluate().isNotEmpty,
      'conferma',
    );
    await tap('checkout-order-continue');
    await tap('nav-orders');
    await tap('order-card-$orderId');
    await show('order-detail-header');
    checkOrder(
      find.text(orderCode!).evaluate().isNotEmpty &&
          find.text(amount).evaluate().isNotEmpty,
      'dettaglio',
    );
  }
}
