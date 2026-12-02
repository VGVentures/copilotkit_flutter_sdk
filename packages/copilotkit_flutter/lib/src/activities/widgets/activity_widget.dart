import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/activities/widgets/activity_renderer.dart';
import 'package:flutter/widgets.dart';

/// Renders [activity] with the nearest builder registered for its type, or
/// nothing when no [ActivityRenderer] above it handles that type.
///
/// Keyed by the message id and kept alive inside lists, so builder state
/// survives snapshots, deltas, rebuilds and scrolling.
class ActivityWidget extends StatefulWidget {
  /// Creates a widget that renders [activity].
  new({required this.activity}) : super(key: ValueKey(activity.id));

  /// The activity to render.
  final ActivityMessage activity;

  @override
  State<ActivityWidget> createState() => _ActivityWidgetState();
}

class _ActivityWidgetState extends State<ActivityWidget>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final builder = ActivityRenderer.maybeOf(
      context,
    )?[widget.activity.activityType];
    return builder?.call(context, widget.activity) ?? const SizedBox.shrink();
  }
}
