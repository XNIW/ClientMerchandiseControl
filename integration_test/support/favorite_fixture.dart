import 'dart:io';

import 'package:client_merchandise_control/features/storefront/cache/storefront_cache_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Due aperture dello stesso file SQLite privato. Lo smoke non accede mai
/// ai preferiti e al carrello dell'installazione in uso.
Future<void> withFavoriteDatabase(
  Future<void> Function(StorefrontCacheDatabase database) write,
  Future<void> Function(StorefrontCacheDatabase database) reopen,
) async {
  final dir = await Directory.systemTemp.createTemp('cmc-favorite-');
  final file = File('${dir.path}/storefront.sqlite');
  try {
    for (final phase in [write, reopen]) {
      final database = StorefrontCacheDatabase(NativeDatabase(file));
      try {
        await phase(database);
      } finally {
        await database.close();
      }
    }
  } finally {
    await dir.delete(recursive: true);
  }
  expect(await dir.exists(), isFalse);
}

/// Il termine delle animazioni non implica il commit della transazione Drift.
Future<void> waitForSavedFavorite(
  WidgetTester tester,
  bool Function() saved,
) async {
  for (var attempt = 0; attempt < 160; attempt++) {
    if (saved()) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('Il preferito non è stato confermato entro otto secondi.');
}
