import 'package:flutter/material.dart';

/// A card for one item of an A2UI item list: its title, subtitle and price,
/// a pin toggle and a refresh button.
///
/// The `ItemCard` component of `ItemCatalog` builds it from the surface's
/// data.
class const ItemCard({
  /// The item's name.
  required final String title,

  /// A line under [title], or `null` for none.
  final String? subtitle,

  /// The item's price, or `null` when it has none.
  final double? price,

  /// Whether the user pinned the item.
  final bool pinned = false,

  /// Called when the user taps the pin, or `null` to disable it.
  final VoidCallback? onTogglePin,

  /// Called when the user asks for another item in this one's place, or
  /// `null` to disable it.
  final VoidCallback? onRefresh,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final price = this.price;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: pinned ? 'Unpin $title' : 'Pin $title',
              isSelected: pinned,
              icon: const Icon(Icons.push_pin_outlined),
              selectedIcon: const Icon(Icons.push_pin),
              onPressed: onTogglePin,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleMedium),
                  if (subtitle case final subtitle?)
                    Text(subtitle, style: textTheme.bodySmall),
                ],
              ),
            ),
            if (price != null)
              Text(
                '\$${price.toStringAsFixed(2)}',
                style: textTheme.titleSmall,
              ),
            IconButton(
              tooltip: 'Refresh $title',
              icon: const Icon(Icons.refresh),
              onPressed: onRefresh,
            ),
          ],
        ),
      ),
    );
  }
}
