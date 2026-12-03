import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:example/a2ui/widgets/item_list.dart';
import 'package:flutter/widgets.dart';
import 'package:json_schema_builder/json_schema_builder.dart' show Schema;

/// The `ItemList` A2UI component: its `items`, one card per item, rendered
/// as an [ItemList].
///
/// `items` lists the cards' component ids, one `ItemCard` per index bound
/// to `/items/<index>`. A template (`{"componentId", "path"}`) renders too,
/// but its cards read paths relative to the list, so the agent can't give
/// each card's action its own index.
class const ItemListComponent() {
  /// Creates the `ItemList` component.
  this;

  /// The component's name in the catalog.
  static const name = 'ItemList';

  /// The component's schema, in the A2UI v0.9 common types.
  Schema get schema => Schema.object(
    description:
        'A vertical list of ItemCards. List one ItemCard id per item, e.g. '
        '["card-0", "card-1", "card-2"], each bound to /items/<index>.',
    properties: {'items': CommonSchemas.childList},
    required: ['items'],
  );

  /// The component with its Flutter implementation, for a catalog.
  ComponentImplementation get implementation =>
      ComponentImplementation(name: name, schema: schema, builder: call);

  /// Builds the [ItemList] of the `items` of [props].
  Widget call(
    BuildContext context,
    ComponentNode<ComponentImplementation> node,
    ComponentProps props,
    ChildWidgetBuilder buildChild,
  ) => ItemList(children: props.children('items').map(buildChild).toList());
}
