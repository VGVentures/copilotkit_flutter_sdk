/// @docImport 'package:copilotkit_flutter/src/activities/widgets/activity_widget.dart';
library;

import 'package:copilotkit/copilotkit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Builds the widget for an activity message.
typedef ActivityWidgetBuilder = Widget Function(
  BuildContext context,
  ActivityMessage activity,
);

/// Registers how activity messages of the type [activityType] render in its
/// subtree.
///
/// The counterpart of `ToolRenderer` for activity messages: an
/// [ActivityWidget] below it renders each activity of [activityType] with
/// [builder]. Nested renderers for the same type override outer ones. An
/// activity whose type has no renderer is not shown.
class const ActivityRenderer({
  /// The type of the activities to render, e.g. `a2ui-surface`.
  required final String activityType,

  /// Builds the widget for each activity of [activityType].
  required final ActivityWidgetBuilder builder,

  /// The subtree where [builder] applies.
  required final Widget child,
  super.key,
}) extends StatelessWidget {
  /// Creates a renderer for activities of the type [activityType].
  this;

  /// The builders registered by the renderers above [context], by activity
  /// type, or `null` when there are none. Used by [ActivityWidget].
  @internal
  static Map<String, ActivityWidgetBuilder>? maybeOf(BuildContext context) =>
      _ActivityBuilders.maybeOf(context);

  @override
  Widget build(BuildContext context) {
    final parent = _ActivityBuilders.maybeOf(context);
    return _ActivityBuilders(
      builders: {...?parent, activityType: builder},
      child: child,
    );
  }
}

class const _ActivityBuilders({
  required final Map<String, ActivityWidgetBuilder> builders,
  required super.child,
}) extends InheritedWidget {
  static Map<String, ActivityWidgetBuilder>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ActivityBuilders>()?.builders;

  @override
  bool updateShouldNotify(_ActivityBuilders oldWidget) =>
      builders.length != oldWidget.builders.length ||
      builders.entries.any((e) => oldWidget.builders[e.key] != e.value);
}
