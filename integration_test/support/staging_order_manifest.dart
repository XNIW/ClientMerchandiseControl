import 'dart:convert';

import 'package:client_merchandise_control/core/config/release_config_attestation.dart';
import 'package:crypto/crypto.dart';

// DateTime.parse normalizza anche date impossibili. Rifiuta qualunque
// componente normalizzata e richiedi una finestra UTC legata al namespace.
bool _validWindow(String name, Object? expiresAt, DateTime now) {
  if (expiresAt is! String ||
      !RegExp(
        r'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,6})?(?:Z|\+00:00)$',
      ).hasMatch(expiresAt)) {
    return false;
  }
  final stamp = name.split('-')[1];
  final start = DateTime.tryParse(
    '${stamp.substring(0, 8)}T${stamp.substring(8)}Z',
  );
  final until = DateTime.tryParse(expiresAt);
  return start != null &&
      until != null &&
      start
              .toIso8601String()
              .substring(0, 19)
              .replaceAll(RegExp('[-:T]'), '') ==
          stamp &&
      until.toIso8601String().substring(0, 19) == expiresAt.substring(0, 19) &&
      !start.isAfter(now) &&
      until.isAfter(now) &&
      !until.isAfter(start.add(const Duration(hours: 1)));
}

/// Solo metadati sintetici. Nessuna sessione, chiave o credenziale nel file.
void validateStagingOrder(
  Map<String, dynamic> data, {
  required String digest,
  required String platform,
  required String shop,
  required DateTime now,
}) {
  final name = data['namespace'];
  final delivery = data['case'] == 'delivery';
  final fields = {
    'namespace',
    'stage',
    'project',
    'case',
    'shop',
    'shopId',
    'secondShop',
    'owner',
    'ownerB',
    'publication',
    'slot',
    'query',
    'mode',
    'unitPrice',
    'subtotal',
    'expectedTotal',
    'expiresAt',
    'promotion',
    'catalogVersion',
    if (delivery) ...{'zone', 'address'} else 'pickup',
  };
  final ids = [
    'owner',
    'ownerB',
    'shopId',
    'publication',
    'slot',
    'promotion',
    if (delivery) ...['zone', 'address'] else 'pickup',
  ];
  final uuid = RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$');
  if (data.length != fields.length ||
      !fields.containsAll(data.keys) ||
      digest != sha256.convert(utf8.encode(jsonEncode(data))).toString() ||
      data['stage'] != 'staging' ||
      data['project'] != TestReleaseConfigAttestation.projectRef ||
      name is! String ||
      !RegExp(
        r'^cmc054r-[0-9]{14}-(double|before|timeout|cut|delivery)-(android|ios)$',
      ).hasMatch(name) ||
      !name.endsWith('-${data['case']}-$platform') ||
      data['shop'] != shop ||
      shop != '$name-s' ||
      data['secondShop'] != '$name-t' ||
      data['mode'] != (delivery ? 'delivery' : 'pickup') ||
      ids.any(
        (key) => data[key] is! String || !uuid.hasMatch(data[key] as String),
      ) ||
      data['owner'] == data['ownerB'] ||
      data['query'] is! String ||
      (data['query'] as String).trim().isEmpty ||
      (data['query'] as String).length > 80 ||
      [
        'unitPrice',
        'subtotal',
        'expectedTotal',
        'catalogVersion',
      ].any((k) => data[k] is! int || (data[k] as int) <= 0) ||
      data['unitPrice'] * 2 != data['subtotal'] ||
      (data['expectedTotal'] as int) < (data['subtotal'] as int) ||
      (!delivery && data['expectedTotal'] != data['subtotal']) ||
      !_validWindow(name, data['expiresAt'], now)) {
    throw StateError('Manifest TEST non valido o scaduto');
  }
}
