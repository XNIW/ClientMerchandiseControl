import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'os_frame_sync.dart';

const visualCaptureEnabled = bool.fromEnvironment('CMC_VISUAL_CAPTURE');
var _captureIndex = 0;
var _androidSurfaceConverted = false;
const _osFrameCaptureEnabled = bool.fromEnvironment('CMC_OS_FRAME_CAPTURE');
const _androidVisualSpool = bool.fromEnvironment('CMC_ANDROID_VISUAL_SPOOL');
final _osFrameSync = OsFrameSync();
Directory? _visualSpool;

/// Cattura il componente di produzione già montato dal test con fixture sintetiche.
/// Il file prova solo rendering/interazione deterministica, mai API o staging live.
Future<void> captureVisual(
  WidgetTester tester,
  String state, {
  bool settle = true,
}) async {
  if (!visualCaptureEnabled) return;
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid && !_androidSurfaceConverted) {
    await binding.convertFlutterSurfaceToImage();
    _androidSurfaceConverted = true;
    addTearDown(() => _androidSurfaceConverted = false);
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 100));
  }
  final name = '${(++_captureIndex).toString().padLeft(2, '0')}-$state';
  // Attende l'acquisizione Flutter del frame prima della richiesta OS.
  // L'ACK resta necessario e il confronto dei pixel richiede evidence native.
  final bytes = await binding.takeScreenshot(name);
  if (Platform.isAndroid && _androidVisualSpool) {
    final screenshots = binding.reportData!['screenshots'] as List<dynamic>;
    final capture = screenshots.last as Map<String, dynamic>;
    if (capture['screenshotName'] != name || bytes.isEmpty) {
      throw StateError('FAIL: frame Flutter incompleto');
    }
    if (_visualSpool == null) {
      final cache = await getTemporaryDirectory();
      final spool = Directory('${cache.path}/task054-flutter-frames');
      if (await spool.exists()) throw StateError('FAIL: spool già presente');
      _visualSpool = await spool.create();
    }
    final target = '${_visualSpool!.path}/$name.png';
    final temporary = await File(
      '$target.tmp',
    ).writeAsBytes(bytes, flush: true);
    await temporary.rename(target);
    // Conserva l'ordine e la stessa lista reportData verificata dal flow cart.
    // L'RPC terminale porta solo il riferimento ai byte già acquisiti.
    screenshots[screenshots.length - 1] = <String, Object>{
      'screenshotName': name,
      'byteLength': bytes.length,
      'sha256': sha256.convert(bytes).toString(),
    };
  }
  if (_osFrameCaptureEnabled && validOsFrameMarker(name)) {
    await _osFrameSync.capture(name);
  }
}
