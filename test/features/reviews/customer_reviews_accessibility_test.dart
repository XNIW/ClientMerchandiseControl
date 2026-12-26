import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/app/theme/app_theme.dart';
import 'package:client_merchandise_control/features/reviews/presentation/customer_reviews.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/commerce_surface_fixtures.dart';

void main() {
  for (final mine in [false, true]) {
    testWidgets(
      'aggiornamento della scheda vuota nella stessa sessione mine=$mine',
      (tester) async {
        final fixture = Task054VisualFixtures(state: Task054VisualState.empty);
        await tester.pumpWidget(
          fixture.wrap(
            MaterialApp(
              theme: AppTheme.light(),
              locale: const Locale('es', 'CL'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const CustomerReviewsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
        if (mine) {
          await tester.tap(find.text(l10n.reviewsMine));
          await tester.pumpAndSettle();
        }
        final empty = find.text(
          mine ? l10n.reviewsMineEmpty : l10n.reviewsEligibleEmpty,
        );
        expect(empty, findsOneWidget);
        fixture.reviews.state = Task054VisualState.loaded;
        await tester.drag(empty, const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(empty, findsNothing);
        expect(
          mine
              ? find.byTooltip(l10n.reviewsEdit)
              : find.text(l10n.reviewsLeave),
          findsOneWidget,
        );
        expect(fixture.reviews.submitCalls, 0);
        expect(fixture.reviews.updateCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'errore dopo aggiornamento manuale consente di riprovare la lettura',
    (tester) async {
      final fixture = Task054VisualFixtures();
      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('es', 'CL'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const CustomerReviewsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
      expect(find.text(l10n.reviewsLeave), findsOneWidget);
      fixture.reviews.state = Task054VisualState.error;
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.reviewsLoadFailure), findsOneWidget);
      fixture.reviews.state = Task054VisualState.loaded;
      await tester.tap(find.text(l10n.backendRetry));
      await tester.pumpAndSettle();
      expect(find.text(l10n.reviewsLeave), findsOneWidget);
      expect(fixture.reviews.submitCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final orderCard in [false, true]) {
    testWidgets('errore recensioni e nuovo caricamento order=$orderCard', (
      tester,
    ) async {
      final fixture = Task054VisualFixtures(state: Task054VisualState.error);
      await tester.pumpWidget(
        fixture.wrap(
          MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('es', 'CL'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: orderCard
                ? const Scaffold(
                    body: SingleChildScrollView(
                      child: CustomerOrderReviewsCard(
                        orderId: task054VisualOrder,
                      ),
                    ),
                  )
                : const CustomerReviewsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
      expect(find.text(l10n.reviewsLoadFailure), findsOneWidget);
      expect(find.text(l10n.reviewsEmpty), findsNothing);
      fixture.reviews.state = Task054VisualState.loaded;
      await tester.tap(find.text(l10n.backendRetry));
      await tester.pumpAndSettle();
      expect(find.text(l10n.reviewsLeave), findsOneWidget);
      expect(find.text(l10n.reviewsLoadFailure), findsNothing);
      expect(fixture.reviews.submitCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('recensioni vuote distinguono le sezioni e aprono gli ordini', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoutes.reviewsLocation,
      routes: [
        GoRoute(
          path: AppRoutes.reviewsLocation,
          builder: (_, _) => const CustomerReviewsScreen(),
        ),
        GoRoute(
          path: AppRoutes.ordersLocation,
          builder: (_, _) => const Scaffold(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      Task054VisualFixtures(state: Task054VisualState.empty).wrap(
        MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.light(),
          locale: const Locale('es', 'CL'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(CustomerReviewsScreen)),
    );
    expect(find.text(l10n.reviewsEligibleEmpty), findsOneWidget);
    await tester.tap(find.text(l10n.reviewsMine));
    await tester.pumpAndSettle();
    expect(find.text(l10n.reviewsMineEmpty), findsOneWidget);
    final orders = find.text(l10n.ordersTitle);
    await tester.ensureVisible(orders);
    await tester.pumpAndSettle();
    await tester.tap(orders);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, AppRoutes.ordersLocation);
    expect(tester.takeException(), isNull);
  });

  for (final locale in const [
    Locale('es', 'CL'),
    Locale('it'),
    Locale('en'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  ]) {
    testWidgets('recensioni pubbliche compact 200% ${locale.toLanguageTag()}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();

      final fixtures = Task054VisualFixtures();
      await tester.pumpWidget(
        fixtures.wrap(
          MaterialApp(
            theme: AppTheme.light(),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: StorefrontProductReviewsSection(
                  publicationId: task054VisualPublication,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(StorefrontProductReviewsSection)),
      );
      expect(find.text(l10n.reviewsCount(24)), findsOneWidget);
      expect(find.text(l10n.reviewsVerified), findsOneWidget);
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(l10n.reviewsVerified))
            .didExceedMaxLines,
        isFalse,
        reason: 'Badge leggibile per intero',
      );
      final cardRight = tester
          .getRect(find.byKey(const ValueKey('product-reviews')))
          .right;
      expect(
        tester.getRect(find.text(l10n.reviewsVerified)).right,
        lessThanOrEqualTo(cardRight),
      );
      await tester.ensureVisible(find.text(l10n.reviewsVerified));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(l10n.reviewsRating))),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
