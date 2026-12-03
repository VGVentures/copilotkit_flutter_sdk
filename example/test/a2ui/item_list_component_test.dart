import 'package:example/a2ui/item_list_component.dart';
import 'package:example/a2ui/widgets/item_list.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/item_surface.dart';

void main() {
  group(ItemListComponent, () {
    test('requires its items', () {
      expect(const ItemListComponent().schema.value['required'], ['items']);
    });

    testWidgets('renders one child per item id, in order', (tester) async {
      await ItemSurface(
        components: [
          {
            'id': 'root',
            'component': ItemListComponent.name,
            'items': ['first', 'second'],
          },
          {'id': 'first', 'component': 'Text', 'text': 'One'},
          {'id': 'second', 'component': 'Text', 'text': 'Two'},
        ],
      ).pump(tester);

      expect(find.byType(ItemList), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('One')).dy,
        lessThan(tester.getTopLeft(find.text('Two')).dy),
      );
    });
  });
}
