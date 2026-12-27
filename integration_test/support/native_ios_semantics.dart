import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Solo per i test a freddo avviati direttamente dal runner nativo.
/// Chiamare dopo la creazione del binding e prima di registrare i test.
/// Le verifiche di WidgetTester e del publisher restano attive.
void prepareNativeIosSemantics(LiveTestWidgetsFlutterBinding binding) {
  // Su iOS al cold start la richiesta nativa di accessibilità può arrivare
  // durante il test. Attivare l'albero prima della misura del tester, attendere
  // il primo frame e rilasciare il nostro handle al termine della suite.
  if (Platform.isIOS) {
    setUpAll(() async {
      final semantics = binding.ensureSemantics();
      addTearDown(semantics.dispose);
      final policy = binding.framePolicy;
      try {
        binding.framePolicy =
            LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
        runApp(const SizedBox.shrink());
        await binding.waitUntilFirstFrameRasterized.timeout(
          const Duration(seconds: 8),
        );
      } finally {
        binding.framePolicy = policy;
      }
    });
  }
}
