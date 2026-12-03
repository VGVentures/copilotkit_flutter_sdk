import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/item_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ItemCatalog, () {
    test('is a v0.9 catalog of the item components and a basic layout', () {
      final catalog = const ItemCatalog().catalog;

      expect(catalog.id, ItemCatalog.id);
      expect(A2uiProtocol.v0_9.accepts(catalog), isTrue);
      expect(catalog.components.keys, [
        'Column',
        'Row',
        'Text',
        'Divider',
        'ItemList',
        'ItemCard',
        'RangeFilter',
      ]);
    });

    test('is advertised with its id', () {
      final schema = A2uiCatalogSchema(
        catalogs: [const ItemCatalog().catalog],
        protocol: A2uiProtocol.v0_9,
      ).value;

      expect(schema['catalogId'], ItemCatalog.id);
    });
  });
}
