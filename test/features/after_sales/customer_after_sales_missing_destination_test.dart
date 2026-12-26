import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/app/theme/app_theme.dart';
import 'package:client_merchandise_control/features/after_sales/presentation/customer_after_sales_screen.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/commerce_surface_fixtures.dart';

void main() {
  testWidgets('lista assistenza in errore offre retry, senza falso vuoto', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures(state: Task054VisualState.error);
    final router = _router()..go(AppRoutes.afterSalesBaseLocation);
    addTearDown(router.dispose);
    await tester.pumpWidget(fixture.wrap(_app(router)));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CustomerAfterSalesScreen)),
    );
    expect(find.text(l10n.afterSalesFailure), findsOneWidget);
    expect(find.text(l10n.afterSalesEmpty), findsNothing);
    fixture.afterSales.state = Task054VisualState.loaded;
    await tester.tap(find.text(l10n.customerAccountRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.afterSalesFailure), findsNothing);
    final item = find.textContaining(task054AfterSalesCase().caseCode);
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(
      router.state.uri.path,
      AppRoutes.afterSalesLocation(task054VisualCase),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('errore sulle righe si recupera nello stesso ordine', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures(state: Task054VisualState.error);
    final router = _router()
      ..go(AppRoutes.afterSalesCreateLocation(task054VisualOrder));
    addTearDown(router.dispose);
    await tester.pumpWidget(fixture.wrap(_app(router)));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CustomerAfterSalesScreen)),
    );
    expect(find.text(l10n.afterSalesFailure), findsOneWidget);
    fixture.afterSales.state = Task054VisualState.loaded;
    await tester.tap(find.text(l10n.customerAccountRetry));
    await tester.pumpAndSettle();
    expect(router.state.uri.queryParameters['orderId'], task054VisualOrder);
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(fixture.afterSales.createCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'nessuna riga eleggibile chiude il modulo e mostra le richieste',
    (tester) async {
      final fixture = Task054VisualFixtures(state: Task054VisualState.empty);
      final router = _router()
        ..go(AppRoutes.afterSalesCreateLocation(task054VisualOrder));
      addTearDown(router.dispose);
      await tester.pumpWidget(fixture.wrap(_app(router)));
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(CustomerAfterSalesScreen)),
      );
      expect(find.byKey(const ValueKey('after-sales-submit')), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(l10n.afterSalesNoEligibleItems), findsOneWidget);
      await tester.tap(find.text(l10n.afterSalesBackToList));
      await tester.pumpAndSettle();
      expect(find.text(l10n.afterSalesEmpty), findsOneWidget);
      await tester.tap(find.text(l10n.ordersTitle));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.ordersLocation);
      expect(fixture.afterSales.createCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'caso assistenza mancante spiega destinazione e permette proseguire',
    (tester) async {
      final fixture = Task054VisualFixtures(state: Task054VisualState.empty);
      final router = _router();
      addTearDown(router.dispose);
      await tester.pumpWidget(fixture.wrap(_app(router)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('after-sales-destination-unavailable')),
        findsOneWidget,
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(CustomerAfterSalesScreen)),
      );
      expect(find.text(l10n.afterSalesFailure), findsNothing);
      await tester.tap(find.byKey(const ValueKey('after-sales-back-to-list')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.afterSalesBaseLocation);
      expect(find.text(l10n.afterSalesEmpty), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('errore temporaneo dettaglio assistenza offre retry reale', (
    tester,
  ) async {
    final fixture = Task054VisualFixtures(state: Task054VisualState.error);
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(fixture.wrap(_app(router)));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('after-sales-destination-unavailable')),
      findsNothing,
    );
    final retry = find.byKey(const ValueKey('after-sales-detail-retry'));
    expect(retry, findsOneWidget);
    fixture.afterSales.state = Task054VisualState.loaded;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text(task054AfterSalesCase().caseCode), findsOneWidget);
    expect(
      router.state.uri.path,
      AppRoutes.afterSalesLocation(task054VisualCase),
    );
    expect(tester.takeException(), isNull);
  });
}

GoRouter _router() => GoRouter(
  initialLocation: AppRoutes.afterSalesLocation(task054VisualCase),
  routes: [
    GoRoute(
      path: AppRoutes.afterSalesBaseLocation,
      builder: (_, state) => CustomerAfterSalesScreen(
        orderId: state.uri.queryParameters['orderId'],
      ),
    ),
    GoRoute(
      path: AppRoutes.ordersLocation,
      builder: (_, _) => const Scaffold(),
    ),
    GoRoute(
      path: AppRoutes.afterSalesPattern,
      builder: (_, state) =>
          CustomerAfterSalesScreen(caseId: state.pathParameters['caseId']),
    ),
  ],
);

Widget _app(GoRouter router) => MaterialApp.router(
  routerConfig: router,
  theme: AppTheme.light(),
  locale: const Locale('es', 'CL'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
);
