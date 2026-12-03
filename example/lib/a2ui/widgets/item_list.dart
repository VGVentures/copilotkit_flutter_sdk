import 'package:flutter/material.dart';

/// The cards of an A2UI item list, one under the other.
///
/// The `ItemList` component of `ItemCatalog` builds it with one child per
/// item.
class const ItemList({
  /// The cards, in order.
  required final List<Widget> children,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const Text('No items yet.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: children,
    );
  }
}
