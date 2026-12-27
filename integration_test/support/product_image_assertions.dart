import 'package:client_merchandise_control/features/home/presentation/storefront_product_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// La presenza di Image da sola non esclude il placeholder di errorBuilder.
Future<void> expectDecodedProductImage(
  WidgetTester tester,
  Finder card,
  Finder scrollable,
) async {
  if (card.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      card,
      220,
      scrollable: scrollable,
      maxScrolls: 60,
    );
  }
  await tester.ensureVisible(card);
  final picture = find.descendant(
    of: card,
    matching: find.byType(StorefrontProductImage),
  );
  final decoded = find.descendant(
    of: picture,
    matching: find.byWidgetPredicate(
      (widget) => widget is RawImage && widget.image != null,
      description: 'foto decodificata',
    ),
  );
  for (var i = 0; i < 160 && decoded.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(picture, findsOneWidget);
  expect(
    find.descendant(of: picture, matching: find.byType(Image)),
    findsWidgets,
  );
  expect(decoded, findsWidgets);
}
