import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_action_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_user_action.dart';

/// Sends A2UI user actions to the agent, the way the runtime's A2UI
/// middleware expects them.
///
/// An action goes as the [A2uiUserAction.forwardedProps] of a turn that
/// [CopilotKitClient.runAgent] starts without a user message. The props
/// reach the first run of that turn only, and the middleware writes the
/// action into the thread's history itself: a `log_a2ui_event` tool call
/// and result up to `@ag-ui/a2ui-middleware` 0.0.10, a hidden user message
/// that starts with `A2UI user action:` from 0.0.16.
class const A2uiActionDispatcher({required final CopilotKitClient _client}) {
  /// Creates a dispatcher that sends actions through `client`.
  this;

  /// Sends [action] to [agent], and completes when the turn it started
  /// ends.
  ///
  /// Completes with `null` when the turn ended without an error, with
  /// [A2uiActionFailed] when it ended with one, and with
  /// [A2uiActionDropped] at once when the agent was already in a turn, so
  /// that nothing was sent. Never throws.
  Future<A2uiActionStatus?> call(
    CopilotAgent agent,
    A2uiUserAction action,
  ) async {
    final started = await _client.runAgent(
      agent.state.agentId,
      forwardedProps: action.forwardedProps,
    );
    if (!started) return A2uiActionDropped(action: action);
    final error = agent.state.error;
    return error == null
        ? null
        : A2uiActionFailed(action: action, error: error);
  }
}
