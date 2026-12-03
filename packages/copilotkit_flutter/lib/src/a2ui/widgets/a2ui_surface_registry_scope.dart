/// @docImport 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_renderer.dart';
/// @docImport 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_view.dart';
library;

import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_action_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_status.dart';
import 'package:flutter/widgets.dart';

/// Provides the [A2uiSurfaceRegistries] of an [A2uiActivityRenderer] to its
/// subtree, with the builders its [A2uiSurfaceView]s use for the states of a
/// surface they are not given builders for.
class const A2uiSurfaceRegistryScope({
  /// The registries the surfaces below are read from.
  required final A2uiSurfaceRegistries registries,
  required super.child,

  /// Builds what a surface that is building or retrying shows, or `null`
  /// for the default.
  final Widget Function(BuildContext context, A2uiSurfaceStatus status)?
  building,

  /// Builds what a surface that failed shows, or `null` for the default.
  final Widget Function(BuildContext context, A2uiSurfaceFailed status)? failed,

  /// Builds what a surface that was rejected shows, or `null` for the
  /// default.
  final Widget Function(BuildContext context, A2uiSurfaceRejected status)?
  rejected,

  /// Builds the row under a painted surface whose last action is pending,
  /// failed or dropped, or `null` for the default.
  final Widget Function(BuildContext context, A2uiActionStatus status)? action,

  super.key,
}) extends InheritedWidget {
  /// Creates a scope that provides [registries] to [child].
  this;

  /// The nearest [A2uiSurfaceRegistryScope] ancestor, or `null` when there
  /// is none.
  static A2uiSurfaceRegistryScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<A2uiSurfaceRegistryScope>();

  @override
  bool updateShouldNotify(A2uiSurfaceRegistryScope oldWidget) =>
      registries != oldWidget.registries ||
      building != oldWidget.building ||
      failed != oldWidget.failed ||
      rejected != oldWidget.rejected ||
      action != oldWidget.action;
}
