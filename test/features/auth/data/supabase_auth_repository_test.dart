import 'dart:async';
import 'dart:convert';

import 'package:client_merchandise_control/core/backend/secure_supabase_auth_storage.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/features/auth/application/auth_controller.dart';
import 'package:client_merchandise_control/features/auth/application/auth_providers.dart';
import 'package:client_merchandise_control/features/auth/data/auth_callback_source.dart';
import 'package:client_merchandise_control/features/auth/data/supabase_auth_repository.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_repository.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_state.dart'
    show AuthAuthenticated;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../integration_test/support/staging_session.dart';

void main() {
  late _FakeSupabaseAuthPort port;
  late _MemorySecureStore secureStore;
  late SecureSupabaseAuthStorage storage;
  late SupabaseAuthRepository repository;

  setUp(() {
    port = _FakeSupabaseAuthPort();
    secureStore = _MemorySecureStore();
    storage = SecureSupabaseAuthStorage(
      secureStore: secureStore,
      installationMarkerStore: _MarkedInstall(),
      cleanupJournalStore: _MemoryCleanupJournalStore(),
    );
    repository = SupabaseAuthRepository(
      authPort: port,
      secureStorage: storage,
      redirectUri: AppConfig.allowedAuthRedirectUri,
    );
  });

  tearDown(() => port.dispose());

  test('la revoca del pilota verifica tutta la coda prima di agire', () async {
    final session = _session(
      expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 600,
    ).toJson();
    final current = jsonEncode(session);
    final other = jsonEncode({
      ...session,
      'user': {..._sdkUser().toJson(), 'id': 'altro'},
    });
    var checks = 0;
    Future<void> check(List<String> items, String? owner) =>
        verifyRevocationOwners(
          items,
          owners: {'sdk-subject'},
          verify: (_) async {
            checks++;
            return owner;
          },
        );
    for (final items in [
      <String>[],
      [current, other],
      [jsonEncode(_session(expiresAt: 1).toJson())],
      [
        jsonEncode({...session, 'access_token': 'invalido'}),
      ],
    ]) {
      await expectLater(check(items, 'sdk-subject'), throwsStateError);
    }
    expect(checks, 0);
    await expectLater(check([current], 'altro'), throwsStateError);
    await check([current], 'sdk-subject');
    expect(checks, 2);
  });

  for (final offline in [false, true]) {
    test(
      'pilota TEST, errore dopo login revoca solo la sessione verificata, offline=$offline',
      () async {
        const session = '{"session":"synthetic"}';
        port.serializedSession = session;
        port.currentIdentity = const SupabaseIdentitySnapshot(
          subjectId: 'owner-a',
          email: null,
          metadata: {},
        );
        await storage.persistSession(session);
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
            authRepositoryFactoryProvider.overrideWithValue(
              (_) async => repository,
            ),
            authCallbackSourceProvider.overrideWithValue(_NoCallbacks()),
          ],
        );
        addTearDown(container.dispose);
        container.read(authControllerProvider);
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(authControllerProvider),
          isA<AuthAuthenticated>(),
        );
        final error = StateError('fascia scaduta');
        Future<void> failed(String? owner, String sdk) => expectLater(
          withStagingSessionCleanup(
            container,
            verifiedOwner: () => owner,
            sdkOwner: () => sdk,
            exercise: () async => throw error,
          ),
          throwsA(same(error)),
        );
        await failed(null, 'owner-a');
        await failed('owner-a', 'owner-b');
        await failed('owner-b', 'owner-b');
        expect(port.signOutCalls, 0);
        expect(await storage.hasAccessToken(), isTrue);
        if (offline) port.signOutError = StateError('offline');
        await failed('owner-a', 'owner-a');
        expect(port.signOutCalls, 2);
        expect(await storage.hasAccessToken(), isFalse);
        expect(
          await storage.pendingRemoteRevocations(),
          hasLength(offline ? 1 : 0),
        );
        port.signOutError = null;
        port.serializedSession = null;
        await repository.retryPendingRemoteRevocations();
        expect(port.revokedSessions, [if (offline) session]);
        expect(await storage.pendingRemoteRevocations(), isEmpty);
      },
    );
  }

  test(
    'lancia soltanto Google con redirect canonico tramite il port',
    () async {
      port.launchResult = true;

      final launched = await repository.launchGoogleSignIn();

      expect(launched, isTrue);
      expect(port.launchCalls, 1);
      expect(port.redirects, [AppConfig.allowedAuthRedirectUri]);
    },
  );

  test('mappa identità corrente senza avatar o metadata autorizzativi', () {
    port.currentIdentity = const SupabaseIdentitySnapshot(
      subjectId: 'subject',
      email: 'customer@example.test',
      metadata: {
        'full_name': 'Customer',
        'avatar_url': 'https://untrusted.example/avatar.png',
        'role': 'admin',
        'shop_id': 'not-an-authorization',
      },
    );

    final customer = repository.currentCustomer;

    expect(customer?.subjectId, 'subject');
    expect(customer?.displayName, 'Customer');
    expect(customer?.email, 'customer@example.test');
    expect(customer.toString(), isNot(contains('avatar')));
    expect(customer.toString(), isNot(contains('admin')));
  });

  test(
    'exchange usa soltanto il code e richiede una sessione customer',
    () async {
      port.exchangeResult = const SupabaseAuthExchange(
        identity: SupabaseIdentitySnapshot(
          subjectId: 'subject',
          email: null,
          metadata: {'name': 'Safe Customer'},
        ),
        serializedSession: '{"session":"bounded"}',
      );

      final customer = await repository.exchangeCodeForSession('fake-code');

      expect(port.exchangedCodes, ['fake-code']);
      expect(customer.displayName, 'Safe Customer');
      expect(await storage.accessToken(), '{"session":"bounded"}');

      port.exchangeResult = const SupabaseAuthExchange(
        identity: null,
        serializedSession: '{"session":"missing-customer"}',
      );
      await expectLater(
        repository.exchangeCodeForSession('second-fake-code'),
        throwsA(
          isA<AuthRepositoryException>().having(
            (error) => error.code,
            'code',
            'missing_customer_session',
          ),
        ),
      );
      expect(await storage.accessToken(), isNull);
    },
  );

  test(
    'traduce stream sessione, refresh e scadenza senza oggetti SDK',
    () async {
      final events = <AuthSessionEvent>[];
      final subscription = repository.sessionChanges.listen(events.add);
      const identity = SupabaseIdentitySnapshot(
        subjectId: 'subject',
        email: null,
        metadata: {},
      );

      port.emit(
        const SupabaseAuthChange(
          kind: SupabaseAuthChangeKind.initialSession,
          identity: identity,
        ),
      );
      port.emit(
        const SupabaseAuthChange(
          kind: SupabaseAuthChangeKind.tokenRefreshed,
          identity: identity,
        ),
      );
      port.emit(
        const SupabaseAuthChange(
          kind: SupabaseAuthChangeKind.signedOut,
          identity: null,
          signOutKind: SupabaseSignOutKind.sessionExpired,
          shouldRemovePersistedSession: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(events.map((event) => event.type), [
        AuthSessionEventType.initialSession,
        AuthSessionEventType.tokenRefreshed,
        AuthSessionEventType.signedOut,
      ]);
      expect(events.last.signOutReason, AuthSignOutReason.sessionExpired);
      await subscription.cancel();
    },
  );

  test(
    'refresh concorrenti persistono in ordine e pubblicano solo dopo storage',
    () async {
      const identity = SupabaseIdentitySnapshot(
        subjectId: 'subject',
        email: null,
        metadata: {},
      );
      final firstWrite = Completer<void>();
      secureStore.nextWriteBarrier = firstWrite;
      final events = <AuthSessionEvent>[];
      final subscription = repository.sessionChanges.listen(events.add);

      port.emit(
        const SupabaseAuthChange(
          kind: SupabaseAuthChangeKind.tokenRefreshed,
          identity: identity,
          serializedSession: '{"session":"refresh-1"}',
        ),
      );
      port.emit(
        const SupabaseAuthChange(
          kind: SupabaseAuthChangeKind.tokenRefreshed,
          identity: identity,
          serializedSession: '{"session":"refresh-2"}',
        ),
      );
      await _flushUntil(() => secureStore.writtenValues.isNotEmpty);

      expect(secureStore.writtenValues, ['{"session":"refresh-1"}']);
      expect(events, isEmpty);

      firstWrite.complete();
      await _flushUntil(() => events.length == 2);

      expect(secureStore.writtenValues, [
        '{"session":"refresh-1"}',
        '{"session":"refresh-2"}',
      ]);
      expect(
        events.map((event) => event.type),
        everyElement(AuthSessionEventType.tokenRefreshed),
      );
      expect(await storage.accessToken(), '{"session":"refresh-2"}');
      await subscription.cancel();
    },
  );

  test(
    'logout pulisce sessione e verifier anche se il remoto fallisce',
    () async {
      const sentinel = 'REMOTE_ERROR_WITH_SECRET_SENTINEL';
      await storage.persistSession('local-session');
      await storage.setItem(
        key: SecureSupabaseAuthStorage.sdkPkceStorageKey,
        value: 'local-verifier',
      );
      port.signOutError = StateError(sentinel);

      Object? captured;
      try {
        await repository.signOutLocal();
      } on Object catch (error) {
        captured = error;
      }

      expect(captured, isA<StateError>());
      expect(await storage.hasAccessToken(), isFalse);
      expect(
        await storage.getItem(key: SecureSupabaseAuthStorage.sdkPkceStorageKey),
        isNull,
      );
      expect(port.signOutCalls, 1);
    },
  );

  test('exchange fallisce chiuso se la sessione non è persistibile', () async {
    port.exchangeResult = const SupabaseAuthExchange(
      identity: SupabaseIdentitySnapshot(
        subjectId: 'subject',
        email: null,
        metadata: {},
      ),
      serializedSession: '{"session":"must-not-leak"}',
    );
    secureStore.writeError = StateError('private driver detail');

    await expectLater(
      repository.exchangeCodeForSession('storage-failure-code'),
      throwsA(isA<AuthStorageException>()),
    );

    expect(port.signOutCalls, 1);
    expect(await storage.hasAccessToken(), isFalse);
  });

  test('failure di persistenza refresh raggiunge il boundary Auth', () async {
    secureStore.writeError = StateError('private refresh detail');
    final streamError = Completer<Object>();
    final subscription = repository.sessionChanges.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        if (!streamError.isCompleted) {
          streamError.complete(error);
        }
      },
    );

    port.emit(
      const SupabaseAuthChange(
        kind: SupabaseAuthChangeKind.tokenRefreshed,
        identity: SupabaseIdentitySnapshot(
          subjectId: 'subject',
          email: null,
          metadata: {},
        ),
        serializedSession: '{"session":"rotated"}',
      ),
    );

    expect(await streamError.future, isA<AuthStorageException>());
    await subscription.cancel();
  });

  test(
    'expiry sintetica non elimina il refresh token prima del retry SDK',
    () async {
      await storage.persistSession('expired-session-with-refresh-token');
      final eventReady = Completer<AuthSessionEvent>();
      final subscription = repository.sessionChanges.listen((event) {
        if (!eventReady.isCompleted) {
          eventReady.complete(event);
        }
      });

      port.emit(
        const SupabaseAuthChange(
          kind: SupabaseAuthChangeKind.signedOut,
          identity: null,
          signOutKind: SupabaseSignOutKind.sessionExpired,
          shouldRemovePersistedSession: false,
        ),
      );

      final event = await eventReady.future;
      expect(event.signOutReason, AuthSignOutReason.sessionExpired);
      expect(await storage.accessToken(), 'expired-session-with-refresh-token');
      await subscription.cancel();
    },
  );

  test(
    'logout tenta verifier anche quando il delete sessione fallisce',
    () async {
      await storage.persistSession('local-session');
      await storage.setItem(
        key: SecureSupabaseAuthStorage.sdkPkceStorageKey,
        value: 'local-verifier',
      );
      secureStore.deleteErrors[SecureSupabaseAuthStorage.sessionStorageKey] =
          StateError('private session delete detail');

      await expectLater(
        repository.signOutLocal(),
        throwsA(isA<AuthStorageException>()),
      );

      expect(
        secureStore.deleted,
        containsAll([
          SecureSupabaseAuthStorage.sessionStorageKey,
          SecureSupabaseAuthStorage.pkceStorageKey,
        ]),
      );
      expect(
        secureStore.values[SecureSupabaseAuthStorage.pkceStorageKey],
        isNull,
      );
    },
  );

  test('logout remoto fallito resta cifrato e viene ritentato', () async {
    port.serializedSession = '{"session":"remote-retry"}';
    port.signOutError = StateError('offline');

    await repository.beginSignOut();
    await repository.completeSignOut();

    expect(repository.currentCustomer, isNull);
    expect(await storage.pendingRemoteRevocations(), hasLength(1));

    port.signOutError = null;
    port.serializedSession = null;
    await repository.retryPendingRemoteRevocations();

    expect(port.revokedSessions, ['{"session":"remote-retry"}']);
    expect(await storage.pendingRemoteRevocations(), isEmpty);
  });

  test('bootstrap completa una revoca interrotta dopo logout intent', () async {
    await storage.beginLogoutIntent('{"session":"interrupted"}');

    await repository.retryPendingRemoteRevocations();

    expect(port.revokedSessions, ['{"session":"interrupted"}']);
    expect(storage.logoutRequested, isTrue);
    expect(await storage.pendingLogoutSession(), isNull);
  });

  test('bootstrap normale preserva una sessione persistita valida', () async {
    await storage.persistSession('{"session":"valid-restore"}');

    await repository.retryPendingRemoteRevocations();

    expect(await storage.accessToken(), '{"session":"valid-restore"}');
    expect(port.signOutCalls, 0);
  });

  test(
    'nuovo OAuth resta bloccato finché la revoca pending non è drenata',
    () async {
      await storage.beginLogoutIntent('{"session":"must-revoke"}');
      await storage.finishLogout(remoteRevoked: false);
      port.revokeError = StateError('offline');

      await expectLater(
        repository.launchGoogleSignIn(),
        throwsA(
          isA<AuthRepositoryException>().having(
            (error) => error.code,
            'code',
            'pending_remote_revocation',
          ),
        ),
      );
      expect(port.launchCalls, 0);

      port.revokeError = null;
      port.launchResult = true;
      expect(await repository.launchGoogleSignIn(), isTrue);
      expect(port.launchCalls, 1);
      expect(await storage.pendingRemoteRevocations(), isEmpty);
    },
  );

  test('sessioni scadute o senza expiry non espongono identità', () {
    final expired = _session(expiresAt: 1, refreshToken: 'refreshable');
    final valid = _session(
      expiresAt:
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000,
    );
    final missingExpiry = Session(
      accessToken: 'not-a-jwt',
      tokenType: 'bearer',
      user: _sdkUser(),
    );

    expect(PlatformSupabaseAuthPort.identityFromSession(expired), isNull);
    expect(PlatformSupabaseAuthPort.identityFromSession(missingExpiry), isNull);
    expect(
      PlatformSupabaseAuthPort.shouldPreserveForSdkRecovery(expired),
      isTrue,
    );
    expect(
      PlatformSupabaseAuthPort.shouldPreserveForSdkRecovery(missingExpiry),
      isFalse,
    );
    expect(
      PlatformSupabaseAuthPort.shouldPreserveForSdkRecovery(
        _session(expiresAt: 1),
      ),
      isFalse,
    );
    expect(
      PlatformSupabaseAuthPort.identityFromSession(valid)?.subjectId,
      'sdk-subject',
    );
  });

  test('mapping SDK preserva solo sessione scaduta realmente refreshable', () {
    final refreshableExpired = _session(
      expiresAt: 1,
      refreshToken: 'refreshable',
    );
    final missingExpiry = Session(
      accessToken: 'not-a-jwt',
      tokenType: 'bearer',
      refreshToken: 'must-not-loop',
      user: _sdkUser(),
    );

    final refreshableChange = PlatformSupabaseAuthPort.mapSdkAuthChange(
      AuthState(AuthChangeEvent.initialSession, refreshableExpired),
    );
    final malformedChange = PlatformSupabaseAuthPort.mapSdkAuthChange(
      AuthState(AuthChangeEvent.initialSession, missingExpiry),
    );
    final terminatedChange = PlatformSupabaseAuthPort.mapSdkAuthChange(
      AuthState(
        AuthChangeEvent.signedOut,
        refreshableExpired,
        signOutReason: SignOutReason.sessionExpired,
      ),
    );

    expect(refreshableChange.kind, SupabaseAuthChangeKind.signedOut);
    expect(refreshableChange.shouldRemovePersistedSession, isFalse);
    expect(malformedChange.shouldRemovePersistedSession, isTrue);
    expect(terminatedChange.shouldRemovePersistedSession, isTrue);
  });
}

Session _session({required int expiresAt, String? refreshToken}) {
  final header = base64Url
      .encode(utf8.encode('{"alg":"none"}'))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode('{"exp":$expiresAt}'))
      .replaceAll('=', '');
  return Session(
    accessToken: '$header.$payload.signature',
    tokenType: 'bearer',
    refreshToken: refreshToken,
    user: _sdkUser(),
  );
}

User _sdkUser() {
  return const User(
    id: 'sdk-subject',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  );
}

final class _NoCallbacks implements AuthCallbackSource {
  @override
  Stream<Uri> get callbacks => const Stream.empty();

  @override
  Future<void> dispose() async {}
}

final class _FakeSupabaseAuthPort implements SupabaseAuthPort {
  final StreamController<SupabaseAuthChange> _changes =
      StreamController<SupabaseAuthChange>.broadcast();

  @override
  SupabaseIdentitySnapshot? currentIdentity;

  String? serializedSession;

  @override
  String? get serializedCurrentSession => serializedSession;
  SupabaseAuthExchange exchangeResult = const SupabaseAuthExchange(
    identity: null,
    serializedSession: '{"session":"fake"}',
  );
  bool launchResult = false;
  Object? launchError;
  Object? exchangeError;
  Object? signOutError;
  Object? revokeError;
  int launchCalls = 0;
  int signOutCalls = 0;
  final List<String> redirects = [];
  final List<String> exchangedCodes = [];
  final List<String> revokedSessions = [];

  @override
  Stream<SupabaseAuthChange> get changes => _changes.stream;

  @override
  Future<bool> launchGoogleOAuth(String redirectUri) async {
    launchCalls++;
    redirects.add(redirectUri);
    if (launchError case final error?) {
      throw error;
    }
    return launchResult;
  }

  @override
  Future<SupabaseAuthExchange> exchangeCode(String code) async {
    exchangedCodes.add(code);
    if (exchangeError case final error?) {
      throw error;
    }
    return exchangeResult;
  }

  @override
  Future<void> signOutLocal() async {
    signOutCalls++;
    if (signOutError case final error?) {
      throw error;
    }
  }

  @override
  Future<void> signOutGlobal() => signOutLocal();

  @override
  Future<void> revokeSerializedSession(String serializedSession) async {
    revokedSessions.add(serializedSession);
    if (revokeError case final error?) {
      throw error;
    }
    await signOutLocal();
  }

  void emit(SupabaseAuthChange change) => _changes.add(change);

  Future<void> dispose() => _changes.close();
}

final class _MemorySecureStore implements SecureAuthKeyValueStore {
  final Map<String, String> values = {};
  final List<String> deleted = [];
  final Map<String, Object> deleteErrors = {};
  Object? writeError;
  Completer<void>? nextWriteBarrier;
  final List<String> writtenValues = [];

  @override
  Future<void> delete(String key) async {
    deleted.add(key);
    if (deleteErrors[key] case final error?) {
      throw error;
    }
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (writeError case final error?) {
      throw error;
    }
    if (key == SecureSupabaseAuthStorage.sessionStorageKey) {
      writtenValues.add(value);
    }
    final barrier = nextWriteBarrier;
    if (barrier != null) {
      nextWriteBarrier = null;
      await barrier.future;
    }
    values[key] = value;
  }
}

Future<void> _flushUntil(bool Function() predicate) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (predicate()) return;
    await Future<void>.delayed(Duration.zero);
  }
  throw TestFailure('Condizione async non raggiunta');
}

final class _MarkedInstall implements AuthInstallationMarkerStore {
  @override
  Future<void> clearCleanupPending(AuthCleanupTarget target) async {}

  @override
  Future<bool> isCleanupPending(AuthCleanupTarget target) async => false;

  @override
  Future<bool> isCurrentInstallMarked() async => true;

  @override
  Future<void> markCurrentInstall() async {}

  @override
  Future<void> markCleanupPending(AuthCleanupTarget target) async {}
}

final class _MemoryCleanupJournalStore implements AuthCleanupJournalStore {
  final Set<AuthCleanupTarget> pendingCleanup = {};

  @override
  Future<bool> isCleanupPending(AuthCleanupTarget target) async {
    return pendingCleanup.contains(target);
  }

  @override
  Future<void> markCleanupPending(AuthCleanupTarget target) async {
    pendingCleanup.add(target);
  }

  @override
  Future<void> clearCleanupPending(AuthCleanupTarget target) async {
    pendingCleanup.remove(target);
  }
}
