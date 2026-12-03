import 'package:example/a2ui/widgets/item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ItemCard, () {
    Future<void> pump(WidgetTester tester, ItemCard card) =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: card)));

    testWidgets('shows the title, subtitle and price', (tester) async {
      await pump(
        tester,
        const ItemCard(title: 'Lamp', subtitle: 'Brass', price: 24),
      );

      expect(find.text('Lamp'), findsOneWidget);
      expect(find.text('Brass'), findsOneWidget);
      expect(find.text(r'$24.00'), findsOneWidget);
    });

    testWidgets('leaves out a missing subtitle and price', (tester) async {
      await pump(tester, const ItemCard(title: 'Lamp'));

      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('calls back on the pin and the refresh', (tester) async {
      final taps = <String>[];
      await pump(
        tester,
        ItemCard(
          title: 'Lamp',
          onTogglePin: () => taps.add('pin'),
          onRefresh: () => taps.add('refresh'),
        ),
      );

      await tester.tap(find.byTooltip('Pin Lamp'));
      await tester.tap(find.byTooltip('Refresh Lamp'));

      expect(taps, ['pin', 'refresh']);
    });

    testWidgets('marks a pinned item', (tester) async {
      await pump(tester, const ItemCard(title: 'Lamp', pinned: true));

      expect(find.byTooltip('Unpin Lamp'), findsOneWidget);
      expect(find.byIcon(Icons.push_pin), findsOneWidget);
    });
  });
}
