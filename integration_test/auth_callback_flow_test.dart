import 'dart:async';
import 'dart:io';

import 'package:client_merchandise_control/app/client_merchandise_control_app.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/account/presentation/account_screen.dart';
import 'package:client_merchandise_control/features/auth/application/auth_providers.dart';
import 'package:client_merchandise_control/features/auth/data/auth_callback_source.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_repository.dart';
import 'package:client_merchandise_control/features/auth/domain/authenticated_customer.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/cart/presentation/cart_screen.dart';
import 'package:client_merchandise_control/features/catalog/application/search_assist_controller.dart';
import 'package:client_merchandise_control/features/catalog/presentation/catalog_screen.dart';
import 'package:client_merchandise_control/features/checkout/application/checkout_providers.dart';
import 'package:client_merchandise_control/features/customer_devices/application/customer_device_providers.dart';
import 'package:client_merchandise_control/features/customer_notifications/application/customer_notification_providers.dart';
import 'package:client_merchandise_control/features/delivery_context/application/delivery_context_providers.dart';
import 'package:client_merchandise_control/features/home/presentation/home_screen.dart';
import 'package:client_merchandise_control/features/orders/application/customer_order_providers.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/features/storefront/cache/storefront_cache_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/features/cart/cart_mutation_fixture.dart';
import '../test/features/checkout/checkout_test_support.dart';
import '../test/features/customer_devices/customer_device_test_support.dart';
import '../test/features/orders/customer_order_test_support.dart';
import '../test/support/commerce_surface_fixtures.dart';
import '../test/support/storefront_surface_fixtures.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'callback fake, restore, logout e invalid callback restano safe',
    (tester) async {
      final repository = _IntegrationAuthRepository();
      final firstSource = _IntegrationCallbackSource();

      await tester.pumpWidget(_testApp(repository, firstSource));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('account-google-button')));
      await tester.pump();
      await tester.pump();
      expect(repository.launchCalls, 1);

      for (final destination in const [
        (ValueKey('nav-home'), HomeScreen),
        (ValueKey('nav-catalog'), CatalogScreen),
        (ValueKey('nav-cart'), CartScreen),
      ]) {
        await tester.tap(find.byKey(destination.$1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(destination.$2), findsOneWidget);
      }

      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final cancellation = Completer<void>();
      repository.signOutCompleter = cancellation;
      await tester.tap(find.byKey(const ValueKey('account-auth-secondary')));
      await tester.pump();
      expect(find.byKey(const ValueKey('account-auth-status')), findsOneWidget);
      for (final destination in const [
        (ValueKey('nav-home'), HomeScreen),
        (ValueKey('nav-catalog'), CatalogScreen),
        (ValueKey('nav-cart'), CartScreen),
      ]) {
        await tester.tap(find.byKey(destination.$1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(destination.$2), findsOneWidget);
      }
      cancellation.complete();
      repository.signOutCompleter = null;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('account-auth-primary')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('account-auth-primary')));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('nav-home')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      firstSource.emit(
        Uri.parse(
          '${AppConfig.allowedAuthRedirectUri}?code=integration-fake-code',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AccountScreen), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      expect(find.text('Integration Customer'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('account-session-status')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await firstSource.dispose();

      final restartSource = _IntegrationCallbackSource();
      await tester.pumpWidget(_testApp(repository, restartSource));
      await tester.pumpAndSettle();
      expect(
        find.byType(HomeScreen),
        findsOneWidget,
        reason: 'Il cold restore non deve forzare Account.',
      );
      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pumpAndSettle();
      expect(find.text('Integration Customer'), findsOneWidget);

      final logoutButton = find.byKey(const ValueKey('account-logout-button'));
      await tester.ensureVisible(logoutButton);
      await tester.pump();
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('account-google-button')),
        findsOneWidget,
      );
      expect(repository.signOutCalls, 2);

      repository.launchError = const SocketException('offline sentinel');
      await tester.tap(find.byKey(const ValueKey('account-google-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('account-auth-status')), findsOneWidget);
      for (final destination in const [
        (ValueKey('nav-home'), HomeScreen),
        (ValueKey('nav-catalog'), CatalogScreen),
        (ValueKey('nav-cart'), CartScreen),
      ]) {
        await tester.tap(find.byKey(destination.$1));
        await tester.pumpAndSettle();
        expect(find.byType(destination.$2), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('nav-account')));
      await tester.pumpAndSettle();

      repository.launchError = null;
      await tester.tap(find.byKey(const ValueKey('account-auth-primary')));
      await tester.pump();
      await tester.pump();
      restartSource.emit(
        Uri.parse('invalid.scheme://auth-callback/?code=must-not-exchange'),
      );
      await tester.pumpAndSettle();
      expect(repository.exchangeCalls, 1);
      expect(find.byKey(const ValueKey('account-auth-status')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('nav-home')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('nav-catalog')));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('nav-cart')));
      await tester.pumpAndSettle();
      expect(find.byType(CartScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      binding.reportData = <String, Object?>{
        'fakeGoogleLaunch': 'PASS',
        'validatedCallback': 'PASS',
        'callbackReturnsToAccount': 'PASS',
        'guestNavigationDuringAuthenticating': 'PASS',
        'guestNavigationDuringCancelling': 'PASS',
        'guestNavigationDuringOffline': 'PASS',
        'authenticatedAccount': 'PASS',
        'coldRestoreWithoutForcedNavigation': 'PASS',
        'localLogout': 'PASS',
        'invalidCallbackNoExchange': 'PASS',
        'guestNavigationAfterAuthError': 'PASS',
        'processAlive': 'PASS',
      };

      await restartSource.dispose();
      await repository.dispose();
    },
  );
}

Widget _testApp(
  _IntegrationAuthRepository repository,
  _IntegrationCallbackSource source,
) {
  // Isola i repository della shell senza sostituire l'identità di sessione.
  final fixtures = Task054VisualFixtures(state: Task054VisualState.empty);
  fixtures.account.profile = null;
  final storefront = Task054StorefrontRpcFixture(Task054StorefrontState.empty);
  final search = Task054SearchFixture(Task054StorefrontState.empty);
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWithValue(AppConfig.authFlowTest()),
      authRepositoryFactoryProvider.overrideWithValue(
        (config) async => repository,
      ),
      authCallbackSourceProvider.overrideWithValue(source),
      backendReadinessRepositoryProvider.overrideWithValue(
        const Task054ReadyRepository(),
      ),
      storefrontRpcInvokerProvider.overrideWithValue(storefront.call),
      storefrontCacheRepositoryProvider.overrideWithValue(
        const DisabledStorefrontCacheRepository(),
      ),
      searchAssistRepositoryProvider.overrideWithValue(search),
      searchHistoryStoreProvider.overrideWithValue(search),
      customerAccountRepositoryProvider.overrideWithValue(fixtures.account),
      deliveryContextRepositoryProvider.overrideWithValue(fixtures.delivery),
      deliveryContextCacheProvider.overrideWithValue(fixtures.deliveryCache),
      customerOrderRepositoryProvider.overrideWithValue(
        FakeCustomerOrderRepository()
          ..listOutcomes.add(orderTestPage(orders: [])),
      ),
      customerOrderCacheStoreProvider.overrideWithValue(
        MemoryCustomerOrderCacheStore(),
      ),
      guestCartStoreProvider.overrideWithValue(Guest()),
      customerCartRepositoryProvider.overrideWithValue(Remote([])),
      checkoutDraftStoreProvider.overrideWithValue(MemoryCheckoutDraftStore()),
      customerNotificationRepositoryProvider.overrideWithValue(fixtures.inbox),
      customerNotificationCacheProvider.overrideWithValue(
        fixtures.notificationCache,
      ),
      customerDeviceRepositoryProvider.overrideWithValue(
        FakeCustomerDeviceRepository(),
      ),
      customerDeviceLocalStoreProvider.overrideWithValue(
        MemoryCustomerDeviceStore(),
      ),
    ],
    child: const ClientMerchandiseControlApp(locale: Locale('es')),
  );
}

AuthenticatedCustomer _integrationCustomer() {
  return AuthenticatedCustomer.fromUntrustedIdentity(
    subjectId: 'integration-subject',
    email: null,
    metadata: const {'name': 'Integration Customer'},
  );
}

final class _IntegrationCallbackSource implements AuthCallbackSource {
  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get callbacks => _controller.stream;

  void emit(Uri callback) => _controller.add(callback);

  @override
  Future<void> dispose() async {
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}

final class _IntegrationAuthRepository implements AuthRepository {
  @override
  Future<void> beginSignOut() async {}

  @override
  Future<void> completeSignOut() => signOutLocal();

  @override
  Future<void> retryPendingRemoteRevocations() async {}

  final StreamController<AuthSessionEvent> _events =
      StreamController<AuthSessionEvent>.broadcast();

  @override
  AuthenticatedCustomer? currentCustomer;
  int launchCalls = 0;
  int exchangeCalls = 0;
  int signOutCalls = 0;
  Object? launchError;
  Completer<void>? signOutCompleter;

  @override
  Stream<AuthSessionEvent> get sessionChanges => _events.stream;

  @override
  Future<void> clearPendingOAuth() async {}

  @override
  Future<AuthenticatedCustomer> exchangeCodeForSession(String code) async {
    exchangeCalls++;
    currentCustomer = _integrationCustomer();
    return currentCustomer!;
  }

  @override
  Future<bool> launchGoogleSignIn() async {
    launchCalls++;
    if (launchError case final error?) {
      throw error;
    }
    return true;
  }

  @override
  Future<void> signOutLocal() async {
    signOutCalls++;
    await signOutCompleter?.future;
    currentCustomer = null;
  }

  Future<void> dispose() async {
    if (!_events.isClosed) {
      await _events.close();
    }
  }
}
