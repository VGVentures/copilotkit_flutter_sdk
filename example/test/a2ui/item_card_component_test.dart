import 'package:example/a2ui/item_card_component.dart';
import 'package:example/a2ui/widgets/item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/item_surface.dart';

void main() {
  group(ItemCardComponent, () {
    Map<String, Object?> card({bool bindPins = true, bool withId = true}) => {
      'id': 'root',
      'component': ItemCardComponent.name,
      'itemId': {'path': withId ? '/items/0/id' : '/items/0/missing'},
      'title': {'path': '/items/0/title'},
      'subtitle': {'path': '/items/0/subtitle'},
      'price': {'path': '/items/0/price'},
      'pinnedIds': bindPins ? {'path': '/pinnedIds'} : ['a'],
      'onRefresh': {
        'event': {
          'name': 'refresh_item',
          'context': {
            'itemIndex': 0,
            'pinnedIds': {'path': '/pinnedIds'},
          },
        },
      },
    };
    const data = {
      'items': [
        {'id': 'a', 'title': 'Lamp', 'subtitle': 'Brass', 'price': 24},
      ],
      'pinnedIds': <String>[],
    };

    test('requires the item id and the title', () {
      expect(const ItemCardComponent().schema.value['required'], [
        'itemId',
        'title',
      ]);
    });

    testWidgets('renders the item bound to its path', (tester) async {
      await ItemSurface(components: [card()], data: data).pump(tester);

      final widget = tester.widget<ItemCard>(find.byType(ItemCard));
      expect(widget.title, 'Lamp');
      expect(widget.subtitle, 'Brass');
      expect(widget.price, 24);
      expect(widget.pinned, isFalse);
    });

    testWidgets('pins and unpins the item in the bound list', (tester) async {
      final surface = ItemSurface(components: [card()], data: data);
      await surface.pump(tester);

      await tester.tap(find.byTooltip('Pin Lamp'));
      await tester.pump();
      expect(surface.read('/pinnedIds'), ['a']);
      expect(tester.widget<ItemCard>(find.byType(ItemCard)).pinned, isTrue);

      await tester.tap(find.byTooltip('Unpin Lamp'));
      await tester.pump();
      expect(surface.read('/pinnedIds'), isEmpty);
    });

    testWidgets('sends its refresh action with the pins in context', (
      tester,
    ) async {
      final surface = ItemSurface(
        components: [card()],
        data: {
          ...data,
          'pinnedIds': ['a'],
        },
      );
      await surface.pump(tester);

      await tester.tap(find.byTooltip('Refresh Lamp'));
      await tester.pump();

      final action = surface.actions.single;
      expect(action.name, 'refresh_item');
      expect(action.context, {
        'itemIndex': 0,
        'pinnedIds': ['a'],
      });
    });

    testWidgets('disables the pin when the list is a literal', (tester) async {
      await ItemSurface(
        components: [card(bindPins: false)],
        data: data,
      ).pump(tester);

      final widget = tester.widget<ItemCard>(find.byType(ItemCard));
      expect(widget.pinned, isTrue);
      expect(widget.onTogglePin, isNull);
    });

    testWidgets('disables the pin without an item id', (tester) async {
      await ItemSurface(
        components: [card(withId: false)],
        data: data,
      ).pump(tester);

      expect(
        tester.widget<ItemCard>(find.byType(ItemCard)).onTogglePin,
        isNull,
      );
    });

    testWidgets('shows an empty title while the data streams in', (
      tester,
    ) async {
      await ItemSurface(components: [card()]).pump(tester);

      expect(tester.widget<ItemCard>(find.byType(ItemCard)).title, isEmpty);
      expect(find.byType(Card), findsOneWidget);
    });
  });
}
