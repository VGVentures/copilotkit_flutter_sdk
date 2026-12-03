import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:example/a2ui/widgets/range_filter.dart';
import 'package:flutter/widgets.dart';
import 'package:json_schema_builder/json_schema_builder.dart' show Schema;

/// The `RangeFilter` A2UI component: a [RangeFilter] whose `value` is
/// two-way bound, like `/filter/max`.
///
/// Each move of the slider writes the new whole value to the bound path,
/// where an action's context reads it. A literal `value` renders the slider
/// disabled.
class const RangeFilterComponent() {
  /// Creates the `RangeFilter` component.
  this;

  /// The component's name in the catalog.
  static const name = 'RangeFilter';

  /// The component's schema, in the A2UI v0.9 common types.
  Schema get schema => Schema.object(
    description:
        'A slider for an upper bound, such as a maximum price. Bind value to '
        'a data path, e.g. {"path": "/filter/max"}: the user\'s moves are '
        'written there.',
    properties: {
      'label': CommonSchemas.dynamicString,
      'value': CommonSchemas.dynamicNumber,
      'min': Schema.number(description: 'The lowest bound. Defaults to 0.'),
      'max': Schema.number(description: 'The highest bound. Defaults to 100.'),
    },
    required: ['value'],
  );

  /// The component with its Flutter implementation, for a catalog.
  ComponentImplementation get implementation =>
      ComponentImplementation(name: name, schema: schema, builder: call);

  /// Builds the [RangeFilter] for [props].
  Widget call(
    BuildContext context,
    ComponentNode<ComponentImplementation> node,
    ComponentProps props,
    ChildWidgetBuilder buildChild,
  ) {
    final max = props.number('max') ?? 100;
    final binding = props.writable('value');
    return RangeFilter(
      label: props.string('label') ?? 'Up to',
      value: props.number('value') ?? max,
      min: props.number('min') ?? 0,
      max: max,
      onChanged: binding == null ? null : (value) => binding.set(value.round()),
    );
  }
}
