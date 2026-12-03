import 'package:example/a2ui/widgets/item_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ItemList, () {
    testWidgets('shows its children', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ItemList(children: [Text('One'), Text('Two')])),
      );

      expect(find.text('One'), findsOneWidget);
      expect(find.text('Two'), findsOneWidget);
    });

    testWidgets('says when it has no items', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ItemList(children: [])));

      expect(find.text('No items yet.'), findsOneWidget);
    });
  });
}
