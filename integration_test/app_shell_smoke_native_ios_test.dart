import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
// Match the fail-closed postTest hooks used by the native address journal.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:test_api/src/backend/invoker.dart' show Invoker;

import 'app_shell_smoke_test.dart' show registerAppShellSmoke;
import 'support/ios_fixture_admission.dart';
import 'support/native_journal_semantics.dart';

const _runId = String.fromEnvironment('CMC_NATIVE_SMOKE_RUN_ID');
const _contract = 'app-shell-smoke-native-ios.v1';

void main() {
  Directory? receiptDirectory;
  late final _ShellSmokeBinding binding;
  // The SDK installs a later tearDownAll, so the file is written only after
  // runTest, postTest, test teardown and the SDK's terminal reporting.
  tearDownAll(() async {
    final directory = receiptDirectory;
    if (directory == null) return;
    final sdkPassed = await binding.allTestsPassed.future;
    await Future<void>.delayed(Duration.zero);
    final teardownPassed =
        Invoker.current?.liveTest.state.result.isFailing == false;
    final checks = binding.reportData;
    final gateMask =
        (sdkPassed ? 0 : 1) |
        (binding.postTestPassed ? 0 : 2) |
        (teardownPassed ? 0 : 4) |
        (binding.failureMethodsDetails.isEmpty ? 0 : 8) |
        (checks == null ? 16 : 0);
    await _publish(directory, 'terminal', {
      'status': gateMask == 0 ? 'PASS' : 'FAIL',
      'gateMask': gateMask,
      if (gateMask == 0) 'checks': checks,
    });
  });
  binding = _ShellSmokeBinding();
  setUpAll(() async {
    if (!Platform.isIOS ||
        !RegExp(
          r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
        ).hasMatch(_runId)) {
      throw StateError('Il runner richiede iOS e un UUID nuovo.');
    }
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/task054-ios-smoke-$_runId');
    if (await directory.exists()) {
      throw StateError('Directory della prova già presente.');
    }
    await directory.create(recursive: true);
    receiptDirectory = directory;
    await _publish(directory, 'engine', {'status': 'PASS'});
    final semanticsReady = waitForNativeJournalSemantics(binding);
    final admission = requiresIosFixtureAdmission
        ? waitForIosFixtureAdmission(_runId)
        : Future<void>.value();
    runApp(const SizedBox.shrink());
    await Future.wait([semanticsReady, admission]);
  });
  registerAppShellSmoke(binding);
}

class _ShellSmokeBinding extends IntegrationTestWidgetsFlutterBinding {
  bool postTestPassed = false;

  @override
  void postTest() {
    final enteredPassing =
        Invoker.current?.liveTest.state.result.isFailing == false;
    super.postTest();
    postTestPassed =
        enteredPassing &&
        Invoker.current?.liveTest.state.result.isFailing == false;
  }
}

Future<void> _publish(
  Directory directory,
  String phase,
  Map<String, Object?> evidence,
) async {
  final file = File('${directory.path}/$phase.json');
  final pending = File('${file.path}.pending');
  await pending.create(exclusive: true);
  await pending.writeAsString(
    jsonEncode({
      'apiVersion': _contract,
      'phase': phase,
      'runId': _runId,
      'processId': pid,
      ...evidence,
    }),
    flush: true,
  );
  if (await file.exists()) throw StateError('Ricevuta già pubblicata.');
  await pending.rename(file.path);
}
