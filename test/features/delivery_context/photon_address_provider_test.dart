import 'dart:async';
import 'dart:convert';

import 'package:client_merchandise_control/features/delivery_context/data/photon_address_provider.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_address_ports.dart';
import 'package:client_merchandise_control/features/delivery_context/domain/delivery_context_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final config = AddressProviderConfiguration.fromValues(
    enabled: 'true',
    approved: 'true',
    endpoint: 'https://geo.example.org',
  );
  final feature = {
    'type': 'Feature',
    'properties': {
      'street': 'Via Test',
      'housenumber': '2',
      'city': 'Comune Test',
      'state': 'Regione Test',
      'countrycode': 'CL',
    },
    'geometry': {
      'type': 'Point',
      'coordinates': [-70.0, -33.0],
    },
  };
  String body([Object? item]) => jsonEncode({
    'features': [item ?? feature],
  });
  test(
    'OFF, approvazione mancante, origine non canonica e production non inviano richieste',
    () async {
      for (final c in [
        AddressProviderConfiguration.fromValues(),
        AddressProviderConfiguration.fromValues(
          enabled: 'true',
          endpoint: 'https://geo.example.org',
        ),
        AddressProviderConfiguration.fromValues(
          enabled: 'true',
          approved: 'true',
          endpoint: 'http://geo.example.org',
        ),
        AddressProviderConfiguration.fromValues(
          enabled: 'true',
          approved: 'true',
          endpoint: 'https://geo.example.org',
          environment: 'production',
        ),
      ]) {
        final provider = PhotonAddressProvider(
          configuration: c,
          client: MockClient(
            (_) async => throw TestFailure('request forbidden'),
          ),
        );
        expect(provider.configured, isFalse);
        await expectLater(
          provider.search('via test'),
          throwsA(isA<AddressProviderNotConfiguredException>()),
        );
        provider.dispose();
      }
    },
  );
  test(
    'ricerca, risoluzione e reverse usano GeoJSON bounded senza identità',
    () async {
      final requests = <http.Request>[];
      final provider = PhotonAddressProvider(
        configuration: config,
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(body(), 200);
        }),
      );
      addTearDown(provider.dispose);
      final suggestions = await provider.search('  Via   Test ');
      final resolved = await provider.resolve(suggestions.single);
      expect(resolved?.addressLine1, 'Via Test 2');
      expect(resolved?.coordinate.latitude, -33);
      expect(requests.single.url.queryParameters, {
        'q': 'Via Test',
        'limit': '8',
      });
      expect(requests.single.headers.containsKey('authorization'), isFalse);
      final reverse = await provider.reverse(
        const DeliveryCoordinate(latitude: -33.1234567, longitude: -70),
      );
      expect(reverse?.countryCode, 'CL');
      expect(reverse?.coordinate.latitude, -33.1234567);
      expect(requests.last.url.path, '/reverse');
      expect(requests.last.url.queryParameters['lat'], '-33.12346');
    },
  );
  test(
    'risposta obsoleta non sostituisce la pagina risolvibile e dispose la elimina',
    () async {
      final first = Completer<http.Response>();
      int calls = 0;
      final provider = PhotonAddressProvider(
        configuration: config,
        client: MockClient(
          (_) async => ++calls == 1 ? first.future : http.Response(body(), 200),
        ),
      );
      final old = provider.search('vecchia');
      final current = await provider.search('nuova');
      first.complete(http.Response(body(), 200));
      expect(await old, isEmpty);
      expect(await provider.resolve(current.single), isNotNull);
      provider.dispose();
      await expectLater(
        provider.resolve(current.single),
        throwsA(isA<AddressProviderNotConfiguredException>()),
      );
    },
  );
  test(
    '429 rispetta cooldown, niente retry automatici; errori non espongono URL',
    () async {
      int calls = 0;
      var now = DateTime.utc(2026);
      final provider = PhotonAddressProvider(
        configuration: config,
        clock: () => now,
        client: MockClient((_) async {
          calls++;
          return http.Response(
            'private provider body',
            429,
            headers: {'retry-after': '5'},
          );
        }),
      );
      addTearDown(provider.dispose);
      for (var i = 0; i < 2; i++) {
        await expectLater(
          provider.search('via test'),
          throwsA(isA<AddressProviderUnavailableException>()),
        );
      }
      expect(calls, 1);
      now = now.add(const Duration(seconds: 6));
      await expectLater(
        provider.search('via test'),
        throwsA(isA<AddressProviderUnavailableException>()),
      );
      expect(calls, 2);
    },
  );
  test(
    'timeout, redirect, payload enorme e schema invalido falliscono bounded',
    () async {
      for (final outcome in [
        http.Response('', 302),
        http.Response('x' * 65537, 200),
        http.Response('{}', 200),
        http.Response('not json', 200),
      ]) {
        final provider = PhotonAddressProvider(
          configuration: config,
          client: MockClient((_) async => outcome),
        );
        await expectLater(
          provider.search('via test'),
          throwsA(isA<AddressProviderUnavailableException>()),
        );
        provider.dispose();
      }
      final provider = PhotonAddressProvider(
        configuration: config,
        timeout: const Duration(milliseconds: 1),
        client: MockClient((_) => Completer<http.Response>().future),
      );
      await expectLater(
        provider.search('via test'),
        throwsA(isA<AddressProviderUnavailableException>()),
      );
      provider.dispose();
    },
  );
  testWidgets(
    'timeout intestazioni annulla, non accumula e scarta la risposta tardiva',
    (tester) async {
      const limit = Duration(seconds: 1);
      final headers = Completer<http.StreamedResponse>();
      var aborted = false;
      var cancelled = false;
      var calls = 0;
      final lateBody = StreamController<List<int>>(
        onCancel: () {
          cancelled = true;
        },
      );
      final provider = PhotonAddressProvider(
        configuration: config,
        timeout: limit,
        client: MockClient.streaming((request, _) async {
          if (++calls == 1) {
            if (request is http.AbortableRequest) {
              unawaited(
                request.abortTrigger?.then<void>((_) {
                  aborted = true;
                }),
              );
            }
            return headers.future;
          }
          return http.StreamedResponse(Stream.value(utf8.encode(body())), 200);
        }),
      );
      addTearDown(provider.dispose);
      final unavailable = throwsA(isA<AddressProviderUnavailableException>());
      final first = expectLater(provider.search('via test'), unavailable);
      await tester.pump();
      await tester.pump(limit);
      await first;
      final wasAborted = aborted;
      final blocked = provider
          .reverse(const DeliveryCoordinate(latitude: -33, longitude: -70))
          .then(
            (_) => false,
            onError: (Object error) =>
                error is AddressProviderUnavailableException,
          );
      await tester.pump();
      expect(calls, 1);
      // Un trasporto che ignora l'annullamento non libera il primo invio.
      await tester.pump(limit);
      expect(await blocked, isTrue);
      expect(calls, 1);
      headers.complete(http.StreamedResponse(lateBody.stream, 200));
      await tester.pump();
      final lateCancelled = cancelled;
      lateBody.close().ignore();
      expect(wasAborted, isTrue);
      expect(lateCancelled, isTrue);
      expect(calls, 1);
      expect(await provider.search('nuova via'), hasLength(1));
      expect(calls, 2);
    },
  );
  testWidgets(
    'il nuovo invio attende il rilascio del primo senza perdere la ricerca',
    (tester) async {
      const limit = Duration(seconds: 1);
      final headers = Completer<http.StreamedResponse>();
      var calls = 0;
      final provider = PhotonAddressProvider(
        configuration: config,
        timeout: limit,
        client: MockClient.streaming((request, _) async {
          if (++calls == 1) return headers.future;
          return http.StreamedResponse(Stream.value(utf8.encode(body())), 200);
        }),
      );
      addTearDown(provider.dispose);
      final unavailable = throwsA(isA<AddressProviderUnavailableException>());
      final first = expectLater(provider.search('via vecchia'), unavailable);
      await tester.pump();
      await tester.pump(limit);
      await first;
      final stale = expectLater(provider.search('via intermedia'), unavailable);
      final current = expectLater(
        provider.search('via nuova'),
        completion(hasLength(1)),
      );
      await tester.pump();
      expect(calls, 1);
      headers.complete(http.StreamedResponse(const Stream.empty(), 200));
      await tester.pump();
      await stale;
      await current;
      expect(calls, 2);
    },
  );

  testWidgets('dopo la cancellazione si può riprovare', (tester) async {
    const limit = Duration(seconds: 1);
    var calls = 0;
    final provider = PhotonAddressProvider(
      configuration: config,
      timeout: limit,
      client: MockClient.streaming((request, _) async {
        if (++calls == 1) {
          if (request is http.AbortableRequest) {
            await request.abortTrigger;
          }
          throw const AddressProviderUnavailableException();
        }
        return http.StreamedResponse(Stream.value(utf8.encode(body())), 200);
      }),
    );
    addTearDown(provider.dispose);
    final first = expectLater(
      provider.search('via test'),
      throwsA(isA<AddressProviderUnavailableException>()),
    );
    await tester.pump();
    await tester.pump(limit);
    await first;
    expect(await provider.search('nuova via'), hasLength(1));
    expect(calls, 2);
  });
  for (final status in [200, 302, 429, 503]) {
    testWidgets('rilascia il corpo aperto dopo HTTP $status', (tester) async {
      var cancelled = false;
      final chunks = StreamController<List<int>>(
        onCancel: () {
          cancelled = true;
        },
      );
      const limit = Duration(seconds: 1);
      final provider = PhotonAddressProvider(
        configuration: config,
        timeout: limit,
        client: MockClient.streaming(
          (_, _) async => http.StreamedResponse(chunks.stream, status),
        ),
      );
      addTearDown(provider.dispose);
      final result = expectLater(
        provider.search('via test'),
        throwsA(isA<AddressProviderUnavailableException>()),
      );
      await tester.pump();
      if (status == 200) {
        expect(chunks.hasListener, isTrue);
        await tester.pump(const Duration(milliseconds: 900));
        chunks.add([123]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }
      await result;
      final wasCancelled = cancelled;
      final stillListening = chunks.hasListener;
      chunks.close().ignore();
      expect(wasCancelled, isTrue);
      expect(stillListening, isFalse);
    });
  }
  testWidgets('intestazioni e risposta consumano un unico budget', (
    tester,
  ) async {
    const limit = Duration(seconds: 1);
    final headers = Completer<http.StreamedResponse>();
    final chunks = StreamController<List<int>>();
    final provider = PhotonAddressProvider(
      configuration: config,
      timeout: limit,
      client: MockClient.streaming((_, _) => headers.future),
    );
    addTearDown(provider.dispose);
    final outcome = expectLater(
      provider.search('via test'),
      throwsA(isA<AddressProviderUnavailableException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    headers.complete(http.StreamedResponse(chunks.stream, 200));
    await tester.pump();
    expect(chunks.hasListener, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    final stillReading = chunks.hasListener;
    chunks.close().ignore();
    await tester.pump();
    await outcome;
    expect(stillReading, isFalse);
  });

  testWidgets(
    'una 429 tardiva blocca il nuovo invio prima di liberare la richiesta',
    (tester) async {
      const limit = Duration(seconds: 1);
      var now = DateTime.utc(2026, 1, 1);
      final headers = Completer<http.StreamedResponse>();
      var calls = 0;
      final provider = PhotonAddressProvider(
        configuration: config,
        timeout: limit,
        clock: () => now,
        client: MockClient.streaming((_, _) async {
          if (++calls == 1) return headers.future;
          return http.StreamedResponse(Stream.value(utf8.encode(body())), 200);
        }),
      );
      addTearDown(provider.dispose);
      final unavailable = throwsA(isA<AddressProviderUnavailableException>());
      final first = expectLater(provider.search('via test'), unavailable);
      await tester.pump();
      await tester.pump(limit);
      await first;
      final next = provider
          .search('via nuova')
          .then(
            (_) => false,
            onError: (Object error) =>
                error is AddressProviderUnavailableException,
          );
      await tester.pump();
      headers.complete(
        http.StreamedResponse(
          const Stream.empty(),
          429,
          headers: {'retry-after': '90'},
        ),
      );
      await tester.pump();
      expect(await next, isTrue);
      now = now.add(const Duration(seconds: 89));
      await expectLater(provider.search('via test'), unavailable);
      expect(calls, 1);
      now = now.add(const Duration(seconds: 1));
      expect(await provider.search('via test'), hasLength(1));
      expect(calls, 2);
    },
  );

  testWidgets('un limite breve non accorcia un blocco già attivo', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 1, 1);
    final first = Completer<http.StreamedResponse>();
    var calls = 0;
    final provider = PhotonAddressProvider(
      configuration: config,
      clock: () => now,
      client: MockClient.streaming((_, _) async {
        if (++calls == 1) return first.future;
        return http.StreamedResponse(
          const Stream.empty(),
          429,
          headers: {'retry-after': '240'},
        );
      }),
    );
    addTearDown(provider.dispose);
    final unavailable = throwsA(isA<AddressProviderUnavailableException>());
    final delayed = expectLater(provider.search('via vecchia'), unavailable);
    await tester.pump();
    await expectLater(provider.search('via nuova'), unavailable);
    first.complete(
      http.StreamedResponse(
        const Stream.empty(),
        429,
        headers: {'retry-after': '5'},
      ),
    );
    await tester.pump();
    await delayed;
    now = now.add(const Duration(seconds: 6));
    await expectLater(provider.search('via test'), unavailable);
    expect(calls, 2);
  });

  testWidgets('dispose annulla la lettura aperta senza aspettare la scadenza', (
    tester,
  ) async {
    final chunks = StreamController<List<int>>();
    final provider = PhotonAddressProvider(
      configuration: config,
      client: MockClient.streaming(
        (_, _) async => http.StreamedResponse(chunks.stream, 200),
      ),
    );
    final result = expectLater(
      provider.search('via test'),
      throwsA(isA<AddressProviderUnavailableException>()),
    );
    await tester.pump();
    expect(chunks.hasListener, isTrue);
    provider.dispose();
    await tester.pump();
    final stillReading = chunks.hasListener;
    chunks.close().ignore();
    await tester.pump();
    await result;
    expect(stillReading, isFalse);
  });

  test('coordinate e record non validi non diventano indirizzi', () async {
    final provider = PhotonAddressProvider(
      configuration: config,
      client: MockClient(
        (_) async => http.Response(
          body({
            'geometry': {
              'type': 'Point',
              'coordinates': [190, 10],
            },
            'properties': {'street': 'via', 'countrycode': 'CL'},
          }),
          200,
        ),
      ),
    );
    addTearDown(provider.dispose);
    expect(await provider.search('via test'), isEmpty);
    expect(
      await provider.reverse(
        const DeliveryCoordinate(latitude: double.nan, longitude: 0),
      ),
      isNull,
    );
  });
}
