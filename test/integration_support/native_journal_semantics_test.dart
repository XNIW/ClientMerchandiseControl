import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/native_journal_semantics.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final dispatcher = binding.platformDispatcher;

  tearDown(dispatcher.clearSemanticsEnabledTestValue);

  test('accepts a Simulator bridge that was already ready', () async {
    dispatcher.semanticsEnabledTestValue = true;

    await waitForNativeJournalSemantics(binding, timeout: Duration.zero);
  });

  test(
    'waits until platform semantics arrives and the handle exists',
    () async {
      dispatcher.semanticsEnabledTestValue = false;
      final frameworkHandle = binding.ensureSemantics();
      addTearDown(frameworkHandle.dispose);
      final beforePlatform = binding.debugOutstandingSemanticsHandles;
      final ready = waitForNativeJournalSemantics(binding);
      dispatcher.semanticsEnabledTestValue = true;

      await ready;

      expect(binding.debugOutstandingSemanticsHandles, beforePlatform + 1);
    },
  );

  test(
    'a framework handle never substitutes for the platform signal',
    () async {
      dispatcher.semanticsEnabledTestValue = false;
      final ready = waitForNativeJournalSemantics(
        binding,
        timeout: Duration.zero,
      );
      final handle = binding.ensureSemantics();
      addTearDown(handle.dispose);

      await expectLater(ready, throwsA(isA<TimeoutException>()));
    },
  );
}
