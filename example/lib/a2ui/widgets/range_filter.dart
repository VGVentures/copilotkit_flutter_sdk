import 'package:flutter/material.dart';

/// A slider that picks the upper bound of a range, such as a maximum price.
///
/// The `RangeFilter` component of `ItemCatalog` builds it, and writes each
/// move back to the surface's data.
class const RangeFilter({
  /// The current bound, kept between [min] and [max].
  required final double value,

  /// The lowest bound the slider offers.
  required final double min,

  /// The highest bound the slider offers.
  required final double max,

  /// What the bound is, shown with its value.
  final String label = 'Up to',

  /// Called with the bound the user moves the slider to, or `null` to
  /// disable it.
  final ValueChanged<double>? onChanged,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final upper = max < min ? min : max;
    final range = upper - min;
    final shown = value.clamp(min, upper);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label \$${shown.round()}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Slider(
          value: shown,
          min: min,
          max: upper,
          divisions: range >= 1 ? range.round() : null,
          label: '\$${shown.round()}',
          onChanged: range > 0 ? onChanged : null,
        ),
      ],
    );
  }
}
