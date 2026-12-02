import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:flutter/widgets.dart';

/// Provides the [A2uiSurfaceRegistries] of an `A2uiActivityRenderer` to its
/// subtree.
class const A2uiSurfaceRegistryScope({
  /// The registries the surfaces below are read from.
  required final A2uiSurfaceRegistries registries,
  required super.child,
  super.key,
}) extends InheritedWidget {
  /// Creates a scope that provides [registries] to [child].
  this;

  /// The registries of the nearest [A2uiSurfaceRegistryScope] ancestor, or
  /// `null` when there is none.
  static A2uiSurfaceRegistries? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<A2uiSurfaceRegistryScope>()
      ?.registries;

  @override
  bool updateShouldNotify(A2uiSurfaceRegistryScope oldWidget) =>
      registries != oldWidget.registries;
}
