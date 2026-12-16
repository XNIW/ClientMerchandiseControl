import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

const requiresIosFixtureAdmission = bool.fromEnvironment(
  'CMC_IOS_NATIVE_INSTALL_ADMISSION',
);

Future<void> waitForIosFixtureAdmission(String runId) async {
  const budget = Duration(seconds: 15);
  if (!Platform.isIOS ||
      !RegExp(
        r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
      ).hasMatch(runId)) {
    throw StateError('Identità della fixture iOS non valida.');
  }
  final watch = Stopwatch()..start();
  final support = await getApplicationSupportDirectory().timeout(budget);
  final directory = Directory('${support.path}/task054-ios-admission-$runId');
  await directory.create(recursive: true);
  final file = File('${directory.path}/$pid.json');
  while (watch.elapsed < budget) {
    if (await file.exists()) {
      if (await file.length() > 1024) {
        throw StateError('Ammissione della fixture iOS oltre il limite.');
      }
      final receipt = jsonDecode(await file.readAsString());
      if (receipt is! Map ||
          receipt.length != 4 ||
          receipt['apiVersion'] != 'ios-native-install-admission.v1' ||
          receipt['runId'] != runId ||
          receipt['processId'] is! int ||
          receipt['processId'] != pid ||
          receipt['device'] is! String ||
          !RegExp(
            r'^[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$',
          ).hasMatch(receipt['device'] as String)) {
        throw StateError('Ammissione della fixture iOS non corrispondente.');
      }
      if (watch.elapsed < budget) return;
      break;
    }
    const interval = Duration(milliseconds: 25);
    final remaining = budget - watch.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining < interval ? remaining : interval);
    }
  }
  throw TimeoutException('Ammissione host della fixture iOS assente.', budget);
}
