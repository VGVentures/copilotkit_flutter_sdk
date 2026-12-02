/// @docImport 'package:copilotkit_flutter/src/activities/activities.dart';
library;

import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart' as v1_0;
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_view.dart';
import 'package:copilotkit_flutter/src/activities/activities.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surfaces of the agent's `a2ui-surface` activities in its
/// subtree, with [catalogs].
///
/// An [ActivityRenderer] for [activityType]: every [ActivityWidget] below it
/// renders an `a2ui-surface` activity as the surfaces its operations build.
/// Put it above the chat, next to the other renderers:
///
/// ```dart
/// A2uiActivityRenderer(
///   catalogs: [appCatalog, ...A2uiActivityRenderer.basicCatalogs],
///   child: const ChatView(),
/// )
/// ```
///
/// Each activity is rendered on its own: a surface lives in the activity
/// that created it, and an activity that only updates a surface created by
/// another one shows nothing. An activity without operations, like one whose
/// surface is still building, shows nothing either.
class const A2uiActivityRenderer({
  /// The subtree where `a2ui-surface` activities render.
  required final Widget child,

  /// The catalogs the surfaces are rendered with, in priority order, or
  /// `null` for [basicCatalogs].
  ///
  /// Add an app's own components by passing its catalog together with
  /// [basicCatalogs]. Create the list once, outside `build`: a list with
  /// different catalogs rebuilds every surface.
  final List<CatalogImplementation>? catalogs,

  super.key,
}) extends StatelessWidget {
  /// Creates a renderer for the A2UI surfaces in [child].
  this;

  /// The activity type of A2UI surfaces, `a2ui-surface`.
  static const activityType = 'a2ui-surface';

  /// The v0.9 and v1.0 basic catalogs of `a2ui_flutter`, the default
  /// [catalogs].
  ///
  /// The runtime sends v0.9 surfaces up to CopilotKit runtime 1.79 and can
  /// send v1.0 from 1.91, so both are registered.
  static final List<CatalogImplementation> basicCatalogs = List.unmodifiable([
    v0_9.basicCatalog(),
    v1_0.basicCatalog(),
  ]);

  @override
  Widget build(BuildContext context) {
    final catalogs = this.catalogs ?? basicCatalogs;
    return ActivityRenderer(
      activityType: activityType,
      builder: (context, activity) =>
          A2uiActivityView(activity: activity, catalogs: catalogs),
      child: child,
    );
  }
}
