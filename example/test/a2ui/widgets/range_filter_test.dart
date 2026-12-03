import 'package:example/a2ui/widgets/range_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(RangeFilter, () {
    Future<void> pump(WidgetTester tester, RangeFilter filter) =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: filter)));

    testWidgets('shows the bound in whole steps and reports moves', (
      tester,
    ) async {
      final moves = <double>[];
      await pump(
        tester,
        RangeFilter(value: 30, min: 0, max: 100, onChanged: moves.add),
      );

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(find.text(r'Up to $30'), findsOneWidget);
      expect(slider.divisions, 100);
      slider.onChanged!(40);
      expect(moves, [40]);
    });

    testWidgets('keeps the value inside the range', (tester) async {
      await pump(
        tester,
        RangeFilter(value: 500, min: 0, max: 50, onChanged: (_) {}),
      );

      expect(tester.widget<Slider>(find.byType(Slider)).value, 50);
    });

    testWidgets('is disabled when the range is empty or inverted', (
      tester,
    ) async {
      await pump(
        tester,
        RangeFilter(value: 5, min: 10, max: 2, onChanged: (_) {}),
      );

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect((slider.min, slider.max, slider.value), (10, 10, 10));
      expect(slider.divisions, isNull);
      expect(slider.onChanged, isNull);
    });
  });
}
