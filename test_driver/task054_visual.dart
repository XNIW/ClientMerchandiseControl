import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/common.dart' show Response;
import 'package:integration_test/integration_test_driver_extended.dart';

import '../integration_test/support/os_frame_sync.dart';
import 'support/android_startup_observer.dart';

Future<void> main() async {
  final output = Directory(
    Platform.environment['CMC_VISUAL_OUTPUT_DIR'] ?? 'build/task054/visual',
  );
  await output.create(recursive: true);
  final platform = Platform.environment['CMC_OS_FRAME_PLATFORM'];
  final device = Platform.environment['CMC_OS_FRAME_DEVICE'];
  final androidSpool =
      Platform.environment['CMC_ANDROID_VISUAL_SPOOL'] == 'true';
  final ownedVmPid = Platform.environment['CMC_ANDROID_VISUAL_VM_PID'];
  if ((platform == null) != (device == null)) {
    throw StateError('BLOCKED: configurazione OS frame incompleta');
  }
  if ((androidSpool || ownedVmPid != null) &&
      (!androidSpool ||
          platform != 'android' ||
          ownedVmPid == null ||
          (Platform.environment['VM_SERVICE_URL'] ?? '').isEmpty)) {
    throw StateError('FAIL: contesto VM visuale propria incompleto');
  }
  final driver = await connectVisualDriver(platform);
  var driverClosed = false;
  StreamSubscription<dynamic>? osFrames;
  final osJobs = <Future<void>>{};
  var acknowledgementFailed = false;

  Future<void> settleOsJobs({bool verify = true}) async {
    await osFrames?.cancel();
    osFrames = null;
    await Future.wait(osJobs.toList());
    if (verify && acknowledgementFailed) {
      throw StateError('FAIL: ACK OS incompleto');
    }
  }

  try {
    if (platform != null || device != null) {
      if (platform == null || device == null) {
        throw StateError('BLOCKED: configurazione OS frame incompleta');
      }
      final service = driver.serviceClient;
      final isolate = driver.appIsolate.id;
      if (isolate == null) {
        throw StateError('FAIL: isolate app non disponibile');
      }
      await service
          .streamListen('Extension')
          .timeout(const Duration(seconds: 5));
      final host = OsFrameHost(
        claim: (parameters) async {
          final response = await service
              .callServiceExtension(
                osFrameClaimExtension,
                isolateId: isolate,
                args: parameters,
              )
              .timeout(const Duration(seconds: 5));
          return response.json?['accepted'] == true;
        },
        capture: (name) async {
          Process? capture;
          final captureEnvironment = androidSpool
              ? (Map.of(Platform.environment)..remove('VM_SERVICE_URL'))
              : null;
          try {
            capture = await Process.start(
              'python3',
              <String>[
                'scripts/capture-task054-os-frame.py',
                '--name',
                name,
                '--platform',
                platform,
                '--device',
                device,
              ],
              environment: captureEnvironment,
              includeParentEnvironment: !androidSpool,
            );
            capture.stdout.listen(stdout.add);
            capture.stderr.listen(stderr.add);
            return await capture.exitCode.timeout(
                  const Duration(seconds: 25),
                ) ==
                0;
          } on Object catch (error) {
            capture?.kill(ProcessSignal.sigterm);
            if (capture != null) {
              try {
                await capture.exitCode.timeout(const Duration(seconds: 15));
              } on TimeoutException {
                capture.kill(ProcessSignal.sigkill);
                try {
                  await capture.exitCode.timeout(const Duration(seconds: 5));
                } on Object {
                  stderr.writeln('FAIL: OS frame transport cleanup');
                }
              } on Object {
                stderr.writeln('FAIL: OS frame transport cleanup');
              }
            }
            stderr.writeln('FAIL: OS frame transport ${error.runtimeType}');
            return false;
          }
        },
        acknowledge: (parameters) async {
          final response = await service
              .callServiceExtension(
                osFrameAckExtension,
                isolateId: isolate,
                args: parameters,
              )
              .timeout(const Duration(seconds: 5));
          requireOsFrameAck(response.json);
        },
      );
      Future<void> handleRequest(Map<dynamic, dynamic>? request) async {
        try {
          await host.handle(request);
        } on Object catch (error) {
          acknowledgementFailed = true;
          stderr.writeln('FAIL: OS frame acknowledgement ${error.runtimeType}');
        }
      }

      osFrames = service.onExtensionEvent.listen((event) {
        if (event.extensionKind != osFrameRequestEvent ||
            event.isolate?.id != isolate) {
          return;
        }
        final job = handleRequest(event.extensionData?.data);
        osJobs.add(job);
        unawaited(job.whenComplete(() => osJobs.remove(job)));
      });
      // Una prima capture può precedere FlutterDriver.connect: postEvent non è
      // buffered. Il listener precede lo snapshot; OsFrameHost deduplica l'incrocio.
      final app = await service
          .getIsolate(isolate)
          .timeout(const Duration(seconds: 5));
      if (app.extensionRPCs?.contains(osFramePendingExtension) == true) {
        final pending = await service
            .callServiceExtension(osFramePendingExtension, isolateId: isolate)
            .timeout(const Duration(seconds: 5));
        final request = pending.json?['pending'];
        if (request is Map) await handleRequest(request);
      }
    }
    if (androidSpool) {
      final watch = Stopwatch()..start();
      final payload = await driver.requestData(null);
      final response = Response.fromJson(payload);
      await settleOsJobs();
      if (!response.allTestsPassed) {
        throw StateError(response.formattedFailureDetails);
      }
      final screenshots = response.data?['screenshots'];
      if (screenshots is! List || screenshots.isEmpty) {
        throw StateError('FAIL: manifest frame Flutter assente');
      }
      await driver.close().timeout(const Duration(seconds: 5));
      driverClosed = true;
      final receipt = File('${output.parent.path}/android-visual-driver.json');
      final temporary = await File('${receipt.path}.tmp').writeAsString(
        jsonEncode(<String, Object>{
          'screenshots': screenshots,
          'responseBytes': utf8.encode(payload).length,
          'vmPid': int.parse(ownedVmPid!),
        }),
        flush: true,
      );
      await temporary.rename(receipt.path);
      stdout.writeln(
        'PASS: RequestData e drain OS in ${watch.elapsedMilliseconds} ms',
      );
      return;
    }
    await integrationDriver(
      driver: driver,
      writeResponseOnFailure: true,
      // integrationDriver chiude con exit(): il drain deve precedere quel punto.
      responseDataCallback: (data) async {
        await settleOsJobs();
        await writeResponseData(data);
      },
      onScreenshot: (name, bytes, [args]) async {
        if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(name) || bytes.isEmpty) {
          return false;
        }
        await File('${output.path}/$name.png').writeAsBytes(bytes);
        return true; // Trasporto della cattura, non approvazione del giudizio visivo.
      },
    );
  } finally {
    await settleOsJobs(verify: false);
    if (!driverClosed) {
      try {
        await driver.close().timeout(const Duration(seconds: 5));
      } on Object catch (error) {
        stderr.writeln('FAIL: driver cleanup ${error.runtimeType}');
      }
    }
  }
}

// Una sola finestra20s comprende observer e connect originario. Il socket
// diagnostico aggiunge timing: un verde non dimostra la causa del FAIL storico.
Future<FlutterDriver> connectVisualDriver(String? platform) async {
  final pid = Platform.environment['CMC_ANDROID_VISUAL_VM_PID'];
  if (pid != null) {
    if (platform != 'android') {
      throw StateError('FAIL: PID VM fuori da Android');
    }
    return connectOwnedAndroidVisualDriver(
      pid,
      Uri.tryParse(Platform.environment['VM_SERVICE_URL'] ?? ''),
    );
  }
  if (platform != 'android' ||
      Platform.environment['CMC_TASK054_ANDROID_STARTUP_OBSERVER'] != 'true') {
    return FlutterDriver.connect(
      logCommunicationToFile: false,
    ).timeout(const Duration(seconds: 20));
  }
  return connectObservedAndroidDriver(
    AndroidStartupObserver(
      File('build/task054/android-startup-vm.jsonl'),
      Platform.environment['CMC_TASK054_VISUAL_APK_SHA256'] ?? '',
      Uri.parse(Platform.environment['VM_SERVICE_URL'] ?? ''),
    ),
    connect: (remaining) =>
        FlutterDriver.connect(logCommunicationToFile: false).timeout(remaining),
  );
}

// La stessa connessione SDK attestata è consegnata al driver prima del resume.
Future<FlutterDriver> connectOwnedAndroidVisualDriver(
  String pid,
  Uri? uri,
) async {
  if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(pid) ||
      uri == null ||
      uri.scheme != 'http' ||
      uri.host != '127.0.0.1' ||
      !uri.hasPort ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      !RegExp(r'^/[A-Za-z0-9_-]{4,128}={0,2}/$').hasMatch(uri.path)) {
    throw StateError('FAIL: contesto VM Android proprio non valido');
  }
  final expectedPid = int.parse(pid);
  final originalConnect = vmServiceConnectFunction;
  final originalLog = driverLog;
  Future<void> Function()? disposeOwnedConnection;
  Future<void>? pendingDisposal;
  var connectActive = true;

  Future<void> closeFailedConnection() {
    final dispose = disposeOwnedConnection;
    disposeOwnedConnection = null;
    if (dispose == null) return pendingDisposal ?? Future<void>.value();
    return pendingDisposal = () async {
      try {
        await dispose().timeout(const Duration(seconds: 1));
      } on Object {
        stderr.writeln('FAIL: cleanup connessione VM Android');
      }
    }();
  }

  vmServiceConnectFunction = (url, headers) async {
    final service = await originalConnect(url, headers);
    disposeOwnedConnection = service.dispose;
    if (!connectActive) {
      await closeFailedConnection();
      throw StateError('FAIL: connessione VM dopo il timeout');
    }
    final vm = await service.getVM();
    if (!connectActive) {
      await closeFailedConnection();
      throw StateError('FAIL: risposta VM dopo il timeout');
    }
    if (vm.pid != expectedPid) {
      stderr.writeln('FAIL: PID VM diverso dal processo Android proprio');
      throw StateError('FAIL: identità VM Android');
    }
    stdout.writeln('PASS: VM Android autenticata sul PID $expectedPid');
    return service;
  };
  driverLog = (source, message) {
    if (source == 'VMServiceFlutterDriver' &&
        message.startsWith('Connecting to Flutter application at ')) {
      originalLog(source, 'Connessione alla VM Android propria');
    } else {
      originalLog(source, message);
    }
  };
  try {
    return await connectObservedAndroidDriver(
      AndroidStartupObserver(
        File('build/task054/android-startup-vm.jsonl'),
        Platform.environment['CMC_TASK054_VISUAL_APK_SHA256'] ?? '',
        uri,
      ),
      connect: (remaining) =>
          VMServiceFlutterDriver.connect(
            dartVmServiceUrl: uri.toString(),
            logCommunicationToFile: false,
          ).timeout(
            remaining,
            onTimeout: () {
              connectActive = false;
              unawaited(closeFailedConnection());
              throw TimeoutException(
                'budget connessione VM Android',
                remaining,
              );
            },
          ),
    );
  } on Object catch (error) {
    connectActive = false;
    await closeFailedConnection();
    // Errori HTTP/WebSocket possono includere il bearer path del VM Service.
    throw StateError('FAIL: connessione VM Android ${error.runtimeType}');
  } finally {
    vmServiceConnectFunction = originalConnect;
    driverLog = originalLog;
  }
}
