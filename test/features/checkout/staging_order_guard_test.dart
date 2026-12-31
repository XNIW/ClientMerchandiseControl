import 'dart:convert';

import 'package:client_merchandise_control/core/config/release_config_attestation.dart';
import 'package:client_merchandise_control/features/cart/data/supabase_customer_cart_repository.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../integration_test/support/staging_cart_port.dart';
import '../../../integration_test/support/staging_order_manifest.dart';

void main() {
  test(
    'manifest TEST vincolato a caso, build, piattaforma, shop, durata e prezzi',
    () {
      final now = DateTime.utc(2026, 12, 27);
      const namespace = 'cmc054r-20261227000000-cut-ios';
      const shop = '$namespace-s';
      final data = <String, dynamic>{
        'namespace': namespace,
        'stage': 'staging',
        'project': TestReleaseConfigAttestation.projectRef,
        'shop': shop,
        'secondShop': '$namespace-t',
        'case': 'cut',
        'mode': 'pickup',
        'query': 'Té',
        'unitPrice': 1490,
        'subtotal': 2980,
        'expectedTotal': 2980,
        'catalogVersion': 12,
        'expiresAt': now.add(const Duration(minutes: 40)).toIso8601String(),
      };
      var i = 0;
      for (final key in [
        'shopId',
        'owner',
        'ownerB',
        'slot',
        'promotion',
        'publication',
        'pickup',
      ]) {
        data[key] = '61000000-0000-4000-8000-00000000000${++i}';
      }
      void verify(
        Map<String, dynamic> input, {
        String platform = 'ios',
        String? digest,
        String expectedShop = shop,
      }) => validateStagingOrder(
        input,
        digest:
            digest ?? sha256.convert(utf8.encode(jsonEncode(input))).toString(),
        platform: platform,
        shop: expectedShop,
        now: now,
      );
      verify(data);
      verify({...data, 'query': 'a' * 80});
      verify({...data, 'query': '🍎' * 40});
      for (final stamp in [
        '20261225000000',
        '20261227030000',
        '20260230000000',
        '20261226230100',
      ]) {
        final name = 'cmc054r-$stamp-cut-ios';
        expect(
          () => verify({
            ...data,
            'namespace': name,
            'shop': '$name-s',
            'secondShop': '$name-t',
          }, expectedShop: '$name-s'),
          throwsStateError,
        );
      }
      expect(() => verify(data, platform: 'android'), throwsStateError);
      expect(() => verify(data, digest: 'estraneo'), throwsStateError);
      for (final changed in [
        {'query': 'a' * 80 + ' '},
        {'query': '🍎' * 41},
        {'query': ' \ufeff '},
        {'query': null},
        {'ownerB': data['owner']},
        {'project': 'altro'},
        {'shop': 'altro'},
        {'case': 'before'},
        {'stage': 'local'},
        {'port': 58371},
        {'extra': 0},
        {'slot': null},
        {'subtotal': 3980},
        {'unitPrice': 1490.0},
        {'expectedTotal': 2990},
        {'expiresAt': now.toIso8601String()},
        {'expiresAt': now.add(const Duration(hours: 2)).toIso8601String()},
      ]) {
        expect(() => verify({...data, ...changed}), throwsStateError);
      }
    },
  );

  test(
    'il trasporto ammette una sola sequenza 1 → 2 e rifiuta merge, scope e sessione scaduta',
    () async {
      var authorized = true;
      final remote = _Recorder();
      StagingCartPort port() => StagingCartPort(
        remote: remote,
        validateOwner: ({required bool writing}) {
          if (!authorized) throw StateError('sessione');
        },
        shop: 'negozio',
        publication: 'prodotto',
      );
      final first = <String, Object?>{
        'p_shop_slug': 'negozio',
        'p_operation': 'set',
        'p_publication_id': 'prodotto',
        'p_quantity': 1,
      };
      final second = {...first, 'p_quantity': 2};
      const set = 'customer_cart_mutate_v1';
      final p = port()..enabled = true;
      await p.invoke(set, first);
      await p.invoke(set, second);
      expect(p.complete, isTrue);
      expect(() => p.invoke(set, second), throwsStateError);
      expect(p.complete, isFalse);
      expect(() => port().invoke(set, first), throwsStateError);
      for (final input in [
        second,
        {...first, 'p_shop_slug': 'altro'},
        {...first, 'p_publication_id': 'altro'},
      ]) {
        expect(
          () => (port()..enabled = true).invoke(set, input),
          throwsStateError,
        );
      }
      expect(
        () => (port()..enabled = true).invoke(
          'customer_cart_merge_guest_v1',
          first,
        ),
        throwsStateError,
      );
      final stale = port()..enabled = true;
      await stale.invoke(set, first);
      authorized = false;
      expect(() => stale.invoke(set, second), throwsStateError);
      expect(remote.quantities, [1, 2, 1]);
    },
  );
}

final class _Recorder implements CustomerCartPort {
  final quantities = <Object?>[];
  @override
  Future<Object?> invoke(
    String function,
    Map<String, Object?> parameters,
  ) async {
    quantities.add(parameters['p_quantity']);
    return null;
  }
}
