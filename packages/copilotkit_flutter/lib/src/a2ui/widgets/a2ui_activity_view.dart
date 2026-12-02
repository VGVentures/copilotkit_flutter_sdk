import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_view.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surfaces_builder.dart';
import 'package:copilotkit_flutter/src/agent/agent.dart';
import 'package:copilotkit_flutter/src/client/client.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surfaces that the `a2ui-surface` [activity] created.
///
/// The surfaces live in the registry of the agent's thread, so they keep
/// updating in place when later activities change them. An activity that
/// only changes surfaces created by another one, or that has not created one
/// yet, shows nothing.
///
/// The agent is the one of the nearest [CopilotAgentScope], or else the
/// [CopilotKit] client's open agent whose messages hold [activity].
class const A2uiActivityView({
  /// The `a2ui-surface` activity whose surfaces are shown.
  required final ActivityMessage activity,
  super.key,
}) extends StatelessWidget {
  /// Creates a view of the surfaces [activity] created.
  this;

  @override
  Widget build(BuildContext context) {
    final agent =
        CopilotAgentScope.maybeOf(context) ??
        CopilotKit.maybeOf(context)?.agents.values.firstWhereOrNull(
          (agent) => agent.state.messages.any((m) => m.id == activity.id),
        );
    final registries = A2uiSurfaceRegistryScope.maybeOf(context);
    if (agent == null || registries == null) return const SizedBox.shrink();
    return A2uiSurfacesBuilder(
      registry: registries.registryFor(agent),
      builder: (context, surfaces) {
        final views = [
          for (final entry in surfaces.values)
            if (entry.ownerMessageId == activity.id)
              A2uiSurfaceView(
                key: ValueKey(entry.surfaceId),
                surfaceId: entry.surfaceId,
                agent: agent,
              ),
        ];
        return switch (views) {
          [] => const SizedBox.shrink(),
          [final view] => view,
          _ => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: views,
          ),
        };
      },
    );
  }
}
