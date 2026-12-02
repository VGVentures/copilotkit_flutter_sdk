/// @docImport 'package:copilotkit/src/client/client.dart';
library;

import 'package:copilotkit/src/agent/agent.dart';
import 'package:copilotkit/src/run/active_run.dart';
import 'package:copilotkit/src/tools/tools.dart';

/// The turn in flight of one agent: the runs and tool calls between
/// [CopilotKitClient.runAgent] and the moment the agent stops calling tools.
///
/// The run being streamed comes and goes during the turn, so this is
/// mutable: a documented exception to the immutability rule.
class Turn(
  /// The agent the turn runs.
  final CopilotAgent agent, {
  Map<String, Object?> forwardedProps = const {},
}) {
  /// Creates a turn of [agent].
  ///
  /// `forwardedProps` are sent with the first run of the turn only, on top
  /// of the client's properties; see [takeForwardedProps].
  this;

  Map<String, Object?> _forwardedProps = forwardedProps;

  /// Returns the forwarded props of this turn's first run, and empty props
  /// from then on.
  ///
  /// The run that streams first takes them, so the follow-up runs after tool
  /// calls never send them again.
  Map<String, Object?> takeForwardedProps() {
    final props = _forwardedProps;
    _forwardedProps = const {};
    return props;
  }

  /// Cancelled when the turn is stopped or the runner is closed.
  final CancellationSignal signal = CancellationSignal();

  ActiveRun? _run;

  /// The run being streamed, or `null` between runs.
  ActiveRun? get run => _run;

  /// Records [run] as the run being streamed, so a stop can cancel it.
  // A method, not a setter: the run is never set from outside the turn's
  // lifecycle, and `detach` is its counterpart.
  // ignore: use_setters_to_change_properties
  void attach(ActiveRun run) => _run = run;

  /// Clears the run being streamed, once it has ended.
  void detach() => _run = null;
}
