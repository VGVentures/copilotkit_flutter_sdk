import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:example/a2ui/widgets/item_card.dart';
import 'package:flutter/widgets.dart';
import 'package:json_schema_builder/json_schema_builder.dart' show Schema;

/// The `ItemCard` A2UI component: one item, rendered as an [ItemCard].
///
/// Its props are `itemId`, `title`, `subtitle` and `price`, `pinnedIds`, and
/// the `onRefresh` action. The agent binds each value to the item's own
/// path, like `/items/2/title`, so an update of `/items/2` rebuilds this
/// card and no other.
///
/// Pinning is the user's local state: the card is pinned while
/// `pinnedIds`, bound to a list such as `/pinnedIds`, holds its `itemId`, and
/// tapping the pin adds or removes it there. Nothing goes to the agent
/// until an action's context reads the list.
class const ItemCardComponent() {
  /// Creates the `ItemCard` component.
  this;

  /// The component's name in the catalog.
  static const name = 'ItemCard';

  /// The component's schema, in the A2UI v0.9 common types.
  Schema get schema => Schema.object(
    description:
        'One item as a card with a pin and a refresh button. Bind every '
        'value to the item\'s own path, e.g. {"path": "/items/2/title"}, so '
        'an update of /items/2 changes only this card.',
    properties: {
      'itemId': CommonSchemas.dynamicString,
      'title': CommonSchemas.dynamicString,
      'subtitle': CommonSchemas.dynamicString,
      'price': CommonSchemas.dynamicNumber,
      'pinnedIds': CommonSchemas.dynamicStringList,
      'onRefresh': CommonSchemas.action,
    },
    required: ['itemId', 'title'],
  );

  /// The component with its Flutter implementation, for a catalog.
  ComponentImplementation get implementation =>
      ComponentImplementation(name: name, schema: schema, builder: call);

  /// Builds the [ItemCard] for [props].
  Widget call(
    BuildContext context,
    ComponentNode<ComponentImplementation> node,
    ComponentProps props,
    ChildWidgetBuilder buildChild,
  ) {
    final id = props.string('itemId');
    final pinnedIds = props.list('pinnedIds').whereType<String>().toList();
    final pinned = pinnedIds.contains(id);
    final binding = props.writable('pinnedIds');
    return ItemCard(
      title: props.string('title') ?? '',
      subtitle: props.string('subtitle'),
      price: props.number('price'),
      pinned: pinned,
      onTogglePin: id == null || binding == null
          ? null
          : () => binding.set([
              for (final pinnedId in pinnedIds)
                if (pinnedId != id) pinnedId,
              if (!pinned) id,
            ]),
      onRefresh: props.action('onRefresh'),
    );
  }
}
