import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_view.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surfaces_builder.dart';
import 'package:copilotkit_flutter/src/agent/agent.dart';
import 'package:copilotkit_flutter/src/client/client.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surfaces that the `a2ui-surface` [activity] created, or
/// its status while it has none.
///
/// The surfaces live in the registry of the agent's thread, so they keep
/// updating in place when later activities change them. While [activity]
/// is building, retrying or failed, or when the surfaces it creates are
/// rejected, it shows that status with an [A2uiSurfaceView]. An activity that
/// only changes surfaces created by another one shows nothing.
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
    final scope = A2uiSurfaceRegistryScope.maybeOf(context);
    if (agent == null || scope == null) return const SizedBox.shrink();
    final registry = scope.registries.registryFor(agent);
    return A2uiSurfacesBuilder(
      registry: registry,
      builder: (context, _) {
        final views = [
          for (final id in registry.idsShownAt(activity.id))
            A2uiSurfaceView(key: ValueKey(id), surfaceId: id, agent: agent),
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
