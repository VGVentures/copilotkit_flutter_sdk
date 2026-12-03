import 'package:example/a2ui/range_filter_component.dart';
import 'package:example/a2ui/widgets/range_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/item_surface.dart';

void main() {
  group(RangeFilterComponent, () {
    test('requires a value', () {
      expect(const RangeFilterComponent().schema.value['required'], ['value']);
    });

    testWidgets('writes each move to the bound path as a whole number', (
      tester,
    ) async {
      final surface = ItemSurface(
        components: [
          {
            'id': 'root',
            'component': RangeFilterComponent.name,
            'label': 'Max price',
            'value': {'path': '/filter/max'},
            'min': 10,
            'max': 50,
          },
        ],
        data: {
          'filter': {'max': 30},
        },
      );
      await surface.pump(tester);
      expect(find.text(r'Max price $30'), findsOneWidget);

      tester.widget<Slider>(find.byType(Slider)).onChanged!(24.6);
      await tester.pump();

      expect(surface.read('/filter/max'), 25);
      expect(find.text(r'Max price $25'), findsOneWidget);
    });

    testWidgets('is disabled with a literal value, with the defaults', (
      tester,
    ) async {
      await ItemSurface(
        components: [
          {'id': 'root', 'component': RangeFilterComponent.name, 'value': 40},
        ],
      ).pump(tester);

      final filter = tester.widget<RangeFilter>(find.byType(RangeFilter));
      expect(filter.onChanged, isNull);
      expect((filter.label, filter.min, filter.max), ('Up to', 0, 100));
    });

    testWidgets('starts at the maximum while the value is unset', (
      tester,
    ) async {
      await ItemSurface(
        components: [
          {
            'id': 'root',
            'component': RangeFilterComponent.name,
            'value': {'path': '/filter/max'},
            'max': 60,
          },
        ],
      ).pump(tester);

      expect(tester.widget<RangeFilter>(find.byType(RangeFilter)).value, 60);
    });
  });
}
