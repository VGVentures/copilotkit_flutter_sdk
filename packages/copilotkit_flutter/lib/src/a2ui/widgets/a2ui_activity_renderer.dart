/// @docImport 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_view.dart';
/// @docImport 'package:copilotkit_flutter/src/activities/activities.dart';
library;

import 'dart:async';

import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart' as v1_0;
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_action_dispatcher.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_action_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_user_action.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_view.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:copilotkit_flutter/src/activities/activities.dart';
import 'package:copilotkit_flutter/src/agent/agent.dart';
import 'package:copilotkit_flutter/src/chat/chat.dart';
import 'package:copilotkit_flutter/src/client/client.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surfaces of the agent's `a2ui-surface` activities in its
/// subtree, with [catalogs].
///
/// An [ActivityRenderer] for [activityType]. Put it above the chat, next to
/// the other renderers:
///
/// ```dart
/// A2uiActivityRenderer(
///   catalogs: [appCatalog, ...A2uiActivityRenderer.basicCatalogs],
///   child: const ChatView(),
/// )
/// ```
///
/// Surfaces live per thread, not per activity: it keeps an
/// [A2uiSurfaceRegistry] for each agent whose activities it renders, and
/// every activity of the thread applies to it in message order. An
/// [ActivityWidget] below shows the surfaces its activity created, and they
/// update in place when a later activity, in the same turn or a later one,
/// changes them. An activity that only changes or deletes surfaces created
/// by an earlier one shows nothing. One whose surface is building,
/// retrying, failed or rejected shows that status, with [building],
/// [failed] and [rejected] when given. Read a registry with [maybeOf] to
/// place surfaces elsewhere, or show one with [A2uiSurfaceView].
///
/// The agent of an activity is the one of the nearest [CopilotAgentScope],
/// or else the client's open agent whose messages hold it. Errors go to the
/// registry's [A2uiSurfaceRegistry.errors] and are logged.
///
/// The actions the user takes on a surface, like a button tap, go to the
/// agent through the nearest [CopilotKit] client: each starts a turn, with
/// the action as the run's forwarded props and no user message (see
/// [A2uiActionDispatcher]). A painted surface shows [action] while its
/// action is pending, failed or dropped. With [reportErrorsToAgent], the
/// errors go to the agent too, as [A2uiUserAction.errorReport] actions.
///
/// The chats below it hide the rows of the A2UI plumbing, [hiddenChatRows].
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

  /// Builds what a surface shows while it is building or retrying, given
  /// its [A2uiSurfaceBuilding] or [A2uiSurfaceRetrying] status, or `null`
  /// for a row of text.
  final Widget Function(BuildContext context, A2uiSurfaceStatus status)?
  building,

  /// Builds what a surface that failed shows, or `null` for a row of text.
  final Widget Function(BuildContext context, A2uiSurfaceFailed status)? failed,

  /// Builds what a surface that was rejected shows, or `null` for a row of
  /// text.
  final Widget Function(BuildContext context, A2uiSurfaceRejected status)?
  rejected,

  /// Builds the row under a painted surface whose last action is pending,
  /// failed or dropped, or `null` for a row of text.
  final Widget Function(BuildContext context, A2uiActionStatus status)? action,

  /// Whether the errors of the surfaces are sent to the agent, as actions
  /// named [A2uiUserAction.errorName], so it can correct what it sent.
  ///
  /// Off by default. Only the errors of what arrives during a turn, and
  /// those a surface raises while it renders, are reported. They are sent
  /// in one action once the turn ends, and after one report nothing more is
  /// reported until the user acts again (see [A2uiSurfaceRegistry.new]).
  final bool reportErrorsToAgent = false,

  super.key,
}) extends StatefulWidget {
  /// Creates a renderer for the A2UI surfaces in [child].
  this;

  /// The activity type of A2UI surfaces, `a2ui-surface`.
  static const String activityType = A2uiOperations.activityType;

  /// The rows the chats below a renderer hide: the calls of the runtime's
  /// `render_a2ui` and `log_a2ui_event` tools, and the user messages that
  /// carry the context of a user's action, named `a2ui_action_context_*`.
  ///
  /// Hide more with a [ChatRowFilterScope] of your own.
  static const hiddenChatRows = ChatRowFilter(
    toolNames: {'render_a2ui', 'log_a2ui_event'},
    messageNamePrefixes: {'a2ui_action_context_'},
  );

  /// The v0.9 and v1.0 basic catalogs of `a2ui_flutter`, the default
  /// [catalogs].
  ///
  /// The runtime sends v0.9 surfaces up to CopilotKit runtime 1.79 and can
  /// send v1.0 from 1.91, so both are registered.
  static final List<CatalogImplementation> basicCatalogs = List.unmodifiable([
    v0_9.basicCatalog(),
    v1_0.basicCatalog(),
  ]);

  /// Returns the surface registry of [agent], or of the agent of the
  /// nearest [CopilotAgentScope] when [agent] is `null`, kept by the nearest
  /// [A2uiActivityRenderer].
  ///
  /// Returns `null` when there is no renderer or no agent.
  static A2uiSurfaceRegistry? maybeOf(
    BuildContext context, {
    CopilotAgent? agent,
  }) {
    final scope = A2uiSurfaceRegistryScope.maybeOf(context);
    final scoped = agent ?? CopilotAgentScope.maybeOf(context);
    return scoped == null ? null : scope?.registries.registryFor(scoped);
  }

  @override
  State<A2uiActivityRenderer> createState() => _A2uiActivityRendererState();
}

class _A2uiActivityRendererState extends State<A2uiActivityRenderer> {
  /// The client the actions go through, or `null` without one.
  CopilotKitClient? _client;

  /// The registries, created once the client is known.
  A2uiSurfaceRegistries? _registries;

  A2uiSurfaceRegistries _createRegistries() {
    final client = _client;
    return A2uiSurfaceRegistries(
      catalogs: widget.catalogs ?? A2uiActivityRenderer.basicCatalogs,
      dispatcher: client == null ? null : A2uiActionDispatcher(client: client),
      reportsErrors: widget.reportErrorsToAgent,
    );
  }

  void _recreateRegistries() {
    unawaited(_registries?.close());
    _registries = _createRegistries();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final client = CopilotKit.maybeOf(context);
    if (_registries != null && client == _client) return;
    _client = client;
    _recreateRegistries();
  }

  @override
  void didUpdateWidget(A2uiActivityRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reportErrorsToAgent == oldWidget.reportErrorsToAgent &&
        const ListEquality<CatalogImplementation>().equals(
          oldWidget.catalogs ?? A2uiActivityRenderer.basicCatalogs,
          widget.catalogs ?? A2uiActivityRenderer.basicCatalogs,
        )) {
      return;
    }
    _recreateRegistries();
  }

  @override
  void dispose() {
    unawaited(_registries?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => A2uiSurfaceRegistryScope(
    registries: _registries!,
    building: widget.building,
    failed: widget.failed,
    rejected: widget.rejected,
    action: widget.action,
    child: ChatRowFilterScope(
      filter: A2uiActivityRenderer.hiddenChatRows,
      child: ActivityRenderer(
        activityType: A2uiActivityRenderer.activityType,
        builder: (context, activity) => A2uiActivityView(activity: activity),
        child: widget.child,
      ),
    ),
  );
}
