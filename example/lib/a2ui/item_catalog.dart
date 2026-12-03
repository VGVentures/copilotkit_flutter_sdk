import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:example/a2ui/item_card_component.dart';
import 'package:example/a2ui/item_list_component.dart';
import 'package:example/a2ui/range_filter_component.dart';

/// The example's A2UI catalog: `ItemList`, `ItemCard` and `RangeFilter`,
/// with the basic `Column`, `Row`, `Text` and `Divider` to lay them out.
///
/// It is an A2UI v0.9 catalog, the version the example runtime's
/// CopilotKit 1.79 generates. A v0.9 surface draws on one catalog, so the
/// basic components it needs go in this one, under the example's own id,
/// and the agent is told about these eight components only: the whole basic
/// catalog would add about 40 KB to every run.
class const ItemCatalog({
  final ItemListComponent _list = const ItemListComponent(),
  final ItemCardComponent _card = const ItemCardComponent(),
  final RangeFilterComponent _filter = const RangeFilterComponent(),
}) {
  /// Creates the example's catalog.
  this;

  /// The catalog's id, which the runtime stamps on the surfaces it creates.
  static const id =
      'https://github.com/VGVentures/copilotkit_flutter_sdk/example/item_catalog/v0_9.json';

  /// The catalog, with the Flutter implementation of each component.
  CatalogImplementation get catalog => CatalogImplementation(
    id: id,
    components: [
      v0_9.BasicComponents.column,
      v0_9.BasicComponents.row,
      v0_9.BasicComponents.text,
      v0_9.BasicComponents.divider,
      _list.implementation,
      _card.implementation,
      _filter.implementation,
    ],
    themeSchema: v0_9.BasicComponents.api.themeSchema,
    protocolVersion: v0_9.BasicComponents.api.protocolVersion,
    definitions: v0_9.BasicComponents.api.definitions,
  );
}
