/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
/// @docImport 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_renderer.dart';
library;

import 'dart:async';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_action_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_status.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surfaces_builder.dart';
import 'package:copilotkit_flutter/src/agent/agent.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surface [surfaceId] of an agent's thread, and keeps it
/// up to date as later activities change it.
///
/// Reads the surface and its status from the [A2uiSurfaceRegistry] of
/// [agent], kept by the nearest [A2uiActivityRenderer]:
///
/// - A painted surface renders, and keeps its last tree while later
///   operations that fail leave it stale.
/// - While it is [A2uiSurfaceBuilding] or [A2uiSurfaceRetrying], it shows
///   [building].
/// - When it is [A2uiSurfaceFailed], it shows [failed], and when it is
///   [A2uiSurfaceRejected], [rejected].
/// - Under a painted surface, while the last action the user took on it is
///   pending, or after it failed or was dropped (see
///   [A2uiSurfaceRegistry.actionStatuses]), it shows [action]. The surface
///   ignores other actions while one is pending.
/// - While the thread has neither a surface nor a status [surfaceId], for
///   example before the agent creates it or after it is deleted, it shows
///   [placeholder].
///
/// A builder left `null` falls back to the one given to the
/// [A2uiActivityRenderer], and then to a small row of text. The default
/// building row announces once, to assistive technologies, that the surface
/// is building; a [building] of the app's own makes its own announcement.
///
/// The chat shows each surface at the activity that created it. Use this
/// widget to show one somewhere else, like a panel pinned above the chat:
///
/// ```dart
/// A2uiSurfaceView(
///   surfaceId: 'dashboard',
///   placeholder: const Text('No dashboard yet'),
///   building: (context, status) => const LinearProgressIndicator(),
/// )
/// ```
class const A2uiSurfaceView({
  /// The id of the surface to show, or the id of its activity message while
  /// the activity holds no surface id yet (see
  /// [A2uiSurfaceRegistry.statuses]).
  required final String surfaceId,

  /// The agent whose thread holds the surface, or `null` for the agent of
  /// the nearest [CopilotAgentScope].
  final CopilotAgent? agent,

  /// What to show while the thread has no surface [surfaceId].
  final Widget placeholder = const SizedBox.shrink(),

  /// Builds what to show while the surface is building or retrying, given
  /// its [A2uiSurfaceBuilding] or [A2uiSurfaceRetrying] status.
  final Widget Function(BuildContext context, A2uiSurfaceStatus status)?
  building,

  /// Builds what to show when the surface failed.
  final Widget Function(BuildContext context, A2uiSurfaceFailed status)? failed,

  /// Builds what to show when the surface was rejected.
  final Widget Function(BuildContext context, A2uiSurfaceRejected status)?
  rejected,

  /// Builds the row shown under the painted surface while its last action
  /// is [A2uiActionPending], or after it is [A2uiActionFailed] or
  /// [A2uiActionDropped].
  final Widget Function(BuildContext context, A2uiActionStatus status)? action,

  super.key,
}) extends StatefulWidget {
  /// Creates a view of the surface [surfaceId].
  this;

  @override
  State<A2uiSurfaceView> createState() => _A2uiSurfaceViewState();
}

class _A2uiSurfaceViewState extends State<A2uiSurfaceView> {
  /// The widget of the surface shown, kept while the surface is the same so
  /// that a change of its entry, like a new last update, rebuilds nothing:
  /// the surface rebuilds the components whose data changed by itself.
  A2uiSurface? _view;

  Widget _viewOf(SurfaceModel<ComponentImplementation> surface) {
    final view = _view;
    if (view != null && view.surface == surface) return view;
    return _view = A2uiSurface(key: ObjectKey(surface), surface: surface);
  }

  @override
  Widget build(BuildContext context) {
    final agent = widget.agent ?? CopilotAgentScope.maybeOf(context);
    final scope = A2uiSurfaceRegistryScope.maybeOf(context);
    if (agent == null || scope == null) return widget.placeholder;
    final registry = scope.registries.registryFor(agent);
    return A2uiSurfacesBuilder(
      registry: registry,
      builder: (context, surfaces) {
        if (surfaces[widget.surfaceId] case final entry?) {
          final status = registry.actionStatuses[widget.surfaceId];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _viewOf(entry.surface),
              if (status != null)
                (widget.action ?? scope.action)?.call(context, status) ??
                    _A2uiActionRow(status),
            ],
          );
        }
        return switch (registry.statuses[widget.surfaceId]) {
          final A2uiSurfaceFailed status =>
            (widget.failed ?? scope.failed)?.call(context, status) ??
                _A2uiStatusRow(status.error),
          final A2uiSurfaceRejected status =>
            (widget.rejected ?? scope.rejected)?.call(context, status) ??
                const _A2uiStatusRow('This interface could not be shown.'),
          final status? when status is! A2uiSurfaceReady =>
            (widget.building ?? scope.building)?.call(context, status) ??
                _A2uiBuildingRow(status),
          _ => widget.placeholder,
        };
      },
    );
  }
}

/// The default row of a surface that failed or was rejected.
class const _A2uiStatusRow(final String text) extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.all(8), child: Text(text));
}

/// The default row under a surface whose last action is pending, failed or
/// dropped, which announces a failed or dropped action as it appears.
class const _A2uiActionRow(final A2uiActionStatus status)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: status is! A2uiActionPending,
    child: _A2uiStatusRow(switch (status) {
      A2uiActionPending() => 'Sending…',
      A2uiActionFailed() => 'The action failed. Try again.',
      A2uiActionDropped() =>
        'The assistant is busy. Try again when it is done.',
    }),
  );
}

/// The default row of a surface that is building or retrying, which
/// announces once that it is building.
class const _A2uiBuildingRow(final A2uiSurfaceStatus status)
    extends StatefulWidget {
  static const announcement = 'Building the interface';

  @override
  State<_A2uiBuildingRow> createState() => _A2uiBuildingRowState();
}

class _A2uiBuildingRowState extends State<_A2uiBuildingRow> {
  bool _announced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_announced) return;
    _announced = true;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        _A2uiBuildingRow.announcement,
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _A2uiStatusRow(switch (widget.status) {
    A2uiSurfaceRetrying(:final attempt, :final maxAttempts)
        when maxAttempts > 0 =>
      'Retrying the interface ($attempt/$maxAttempts)…',
    A2uiSurfaceRetrying() => 'Retrying the interface…',
    _ => '${_A2uiBuildingRow.announcement}…',
  });
}
