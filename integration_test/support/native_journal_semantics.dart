import 'dart:async';

import 'package:flutter/widgets.dart';

Future<void> waitForNativeJournalSemantics(
  WidgetsBinding binding, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final watch = Stopwatch()..start();
  while (!binding.platformDispatcher.semanticsEnabled) {
    final remaining = timeout - watch.elapsed;
    if (remaining <= Duration.zero) {
      throw TimeoutException(
        'Simulator accessibility bridge did not start.',
        timeout,
      );
    }
    const interval = Duration(milliseconds: 25);
    await Future<void>.delayed(remaining < interval ? remaining : interval);
  }
}
