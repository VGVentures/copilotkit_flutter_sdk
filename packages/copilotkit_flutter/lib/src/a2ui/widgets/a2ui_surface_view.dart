/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
/// @docImport 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_renderer.dart';
library;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surfaces_builder.dart';
import 'package:copilotkit_flutter/src/agent/agent.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surface [surfaceId] of an agent's thread, and keeps it
/// up to date as later activities change it.
///
/// Reads the surface from the [A2uiSurfaceRegistry] of [agent], kept by the
/// nearest [A2uiActivityRenderer]. While the thread has no surface
/// [surfaceId], for example before the agent creates it or after it is
/// deleted, it shows [placeholder].
///
/// The chat shows each surface at the activity that created it. Use this
/// widget to show one somewhere else, like a panel pinned above the chat:
///
/// ```dart
/// A2uiSurfaceView(
///   surfaceId: 'dashboard',
///   placeholder: const Text('No dashboard yet'),
/// )
/// ```
class const A2uiSurfaceView({
  /// The id of the surface to show.
  required final String surfaceId,

  /// The agent whose thread holds the surface, or `null` for the agent of
  /// the nearest [CopilotAgentScope].
  final CopilotAgent? agent,

  /// What to show while the thread has no surface [surfaceId].
  final Widget placeholder = const SizedBox.shrink(),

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
    final registries = A2uiSurfaceRegistryScope.maybeOf(context);
    if (agent == null || registries == null) return widget.placeholder;
    return A2uiSurfacesBuilder(
      registry: registries.registryFor(agent),
      builder: (context, surfaces) => switch (surfaces[widget.surfaceId]) {
        final entry? => _viewOf(entry.surface),
        null => widget.placeholder,
      },
    );
  }
}
