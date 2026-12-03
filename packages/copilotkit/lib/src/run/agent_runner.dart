import 'dart:async';

import 'package:copilotkit/src/agent/agent.dart';
import 'package:copilotkit/src/messages/messages.dart';
import 'package:copilotkit/src/run/models/run_result.dart';
import 'package:copilotkit/src/run/run_streamer.dart';
import 'package:copilotkit/src/run/thread_connector.dart';
import 'package:copilotkit/src/run/tool_call_runner.dart';
import 'package:copilotkit/src/run/turn.dart';
import 'package:copilotkit/src/tools/tools.dart';
import 'package:copilotkit/src/transport/transport.dart';

/// Runs agents turn by turn.
///
/// A turn starts with a run of the agent. When the agent calls frontend
/// tools, their handlers run and the agent runs again with the results,
/// until it answers without calling one. When it calls a human-in-the-loop
/// tool, the turn waits for the user's answer (see [respond]) and continues
/// the same way, unless that tool sets `followUp` to `false`. A turn ends
/// when that happens, when a run fails, or when it is stopped.
///
/// It tracks the turn in flight for each agent, so it is mutable: a
/// documented exception to the immutability rule.
class AgentRunner({
  /// Sends stop requests to the runtime.
  required final AgentTransport _transport,

  /// Receives the errors of stop requests.
  required final CopilotErrorHandler _onError,

  /// Streams each run of a turn.
  required final RunStreamer _streamer,

  /// Produces the results of the tool calls between runs.
  required final ToolCallRunner _toolCalls,

  /// Replays the thread of an agent.
  required final ThreadConnector _connector,
}) {
  /// Creates a runner that streams runs with the given streamer, runs
  /// tool calls with the given tool call runner and replays threads with the
  /// given connector.
  this;

  final _turns = <String, Turn>{};

  // The stops that are still ending their turn locally, by agent id. Until
  // one is done the agent has no turn but is still running.
  final _stopping = <String, Future<void>>{};

  /// Runs a turn of [agent], after appending [message] if given.
  ///
  /// [forwardedProps] go with the first run of the turn only, merged over
  /// the client's properties; the follow-up runs after tool calls don't send
  /// them. A call that doesn't start a turn discards them.
  ///
  /// Completes with `true` when the turn ends, whatever its outcome, and
  /// never throws: errors go to the error handler and to
  /// [CopilotAgentState.error]. Completes with `false` at once, without
  /// appending [message] or changing any state, while [agent] is already in a
  /// turn or a stop of its turn is still in flight.
  Future<bool> run(
    CopilotAgent agent, {
    Message? message,
    Map<String, Object?> forwardedProps = const {},
  }) async {
    final agentId = agent.state.agentId;
    // A stop removes the turn before it ends it, so the agent is still
    // running until the stop is done.
    if (_turns.containsKey(agentId) || agent.state.isRunning) return false;
    final turn = Turn(agent, forwardedProps: forwardedProps);
    _turns[agentId] = turn;
    // Started first, so the agent's first new state is already running.
    agent.startTurn();
    if (message != null) agent.addMessage(message);
    try {
      while (await _runOnce(turn) && await _toolCalls.runPending(turn)) {}
      return true;
    } finally {
      // A stop or close already ended the turn otherwise, and a newer turn
      // may have replaced this one.
      if (!agent.isClosed && _turns[agentId] == turn) {
        _turns.remove(agentId);
        agent.endTurn();
      }
    }
  }

  /// Rebuilds the conversation of [agent] from the replay of its thread.
  ///
  /// The agent is running until the replay ends, which is when a run still
  /// going on the thread ends. Completes then and never throws: errors go to
  /// the error handler and to [CopilotAgentState.error]. When the replay ends,
  /// tool calls it left without a result are closed as cancelled, so the next
  /// run does not send a call nobody will answer. Called while the agent's
  /// replay is already running, it returns that replay's future. Does nothing
  /// while [agent] is in another turn, or while a stop of its turn is still in
  /// flight. A stop or a thread switch ends the replay on the device and sends
  /// no stop request: a run still going on the runtime keeps going.
  Future<void> connect(CopilotAgent agent) {
    final agentId = agent.state.agentId;
    if (_replays[agentId] case final replay?
        when identical(_turns[agentId], replay.turn)) {
      return replay.done;
    }
    if (_turns.containsKey(agentId) || agent.state.isRunning) {
      return Future.value();
    }
    final turn = Turn(agent);
    _turns[agentId] = turn;
    final done = _replay(agent, turn);
    _replays[agentId] = (turn: turn, done: done);
    return done;
  }

  Future<void> _replay(CopilotAgent agent, Turn turn) async {
    final agentId = agent.state.agentId;
    agent.startTurn();
    try {
      await _connector(turn);
    } finally {
      if (_replays[agentId]?.turn == turn) _replays.remove(agentId);
      if (!agent.isClosed && _turns[agentId] == turn) {
        _turns.remove(agentId);
        _toolCalls.closeOpen(agent, FallbackToolResult.cancelled);
        agent.endTurn();
      }
    }
  }

  /// Answers the human-in-the-loop call [toolCallId] of an agent in a turn
  /// with [result]; see `ToolCallRunner.respond`.
  void respond(String toolCallId, Object? result) =>
      _toolCalls.respond(_agentsInTurn, toolCallId, result);

  /// Answers the calls of the tool [toolName] that wait for the user as
  /// cancelled; see `ToolCallRunner.cancelAwaiting`.
  void cancelAwaiting(String toolName) =>
      _toolCalls.cancelAwaiting(_agentsInTurn, toolName);

  /// The replays in flight, so a second [connect] can wait for the first.
  final _replays = <String, ({Turn turn, Future<void> done})>{};

  /// Stops the turn of [agent]: cancels its tool handlers, closes its open
  /// tool calls and asks the runtime to stop the run in flight, if any.
  ///
  /// Does nothing when [agent] isn't in a turn. Errors from cancelling the
  /// run and from the stop request go to the error handler.
  Future<void> stop(CopilotAgent agent) => _stop(agent);

  /// Moves [agent] to the thread [threadId]: stops its turn, as [stop] does,
  /// and starts it over on the new thread, where it connects to replay the
  /// thread's history (see [connect]).
  ///
  /// Does nothing when [agent] is on that thread already. The agent is on
  /// the new thread, empty, as soon as the turn has ended locally, and the
  /// replay starts then without being awaited; the returned
  /// future completes once the runtime has answered the stop request, which
  /// asks for the run of the old thread to stop. No event of the old turn
  /// reaches the agent after the switch, and a failed stop request goes to
  /// the error handler.
  Future<void> switchThread(CopilotAgent agent, String threadId) async {
    if (agent.state.threadId == threadId) return;
    await _stop(
      agent,
      afterTurn: () {
        agent.switchThread(threadId);
        unawaited(connect(agent));
      },
    );
  }

  Future<void> _stop(CopilotAgent agent, {void Function()? afterTurn}) async {
    final agentId = agent.state.agentId;
    final turn = _turns.remove(agentId);
    if (turn == null) {
      // A stop that is still ending its turn would end a turn started after
      // [afterTurn], so wait for it.
      final pending = _stopping[agentId];
      if (pending != null) await pending;
      afterTurn?.call();
      return;
    }
    final ended = Completer<void>();
    _stopping[agentId] = ended.future;
    // The thread of the run being stopped, before [afterTurn] moves the agent.
    final threadId = agent.state.threadId;
    turn.signal.cancel();
    final run = turn.run;
    try {
      if (run != null) {
        // A failed cancel must not skip the end of the turn below: the run
        // guard would then drop every later run of the agent.
        try {
          await run.subscription.cancel();
        } on Object catch (error, stackTrace) {
          _onError(error, stackTrace);
        }
      }

      _toolCalls.closeOpen(agent, FallbackToolResult.cancelled);
      // close() ended the turn while this stop was waiting; like close(), it
      // sends no stop request.
      if (agent.isClosed) return;
      agent.endTurn();
      afterTurn?.call();
    } finally {
      ended.complete();
      if (identical(_stopping[agentId], ended.future)) {
        unawaited(_stopping.remove(agentId));
      }
    }
    // A replay has no run id: there is no run of its own to stop.
    final runId = run?.runId;
    if (run == null || runId == null) return;
    try {
      await _transport.stop(
        agentId: agent.state.agentId,
        threadId: threadId,
        runId: runId,
        headers: run.headers,
      );
    } on Object catch (error, stackTrace) {
      _onError(error, stackTrace);
    }
  }

  /// Cancels every turn without sending stop requests.
  Future<void> close() async {
    // A copy: a turn removes itself once its subscription is cancelled.
    for (final turn in _turns.values.toList()) {
      turn.signal.cancel();
      await turn.run?.subscription.cancel();
    }
    _toolCalls.clear();
  }

  Iterable<CopilotAgent> get _agentsInTurn =>
      _turns.values.map((turn) => turn.agent);

  /// Streams one run of the agent of [turn]. Returns whether it finished
  /// successfully and wasn't stopped; a failed run closes the open tool
  /// calls, so the next run sends a valid conversation.
  Future<bool> _runOnce(Turn turn) async {
    switch (await _streamer(turn)) {
      case RunResult.finished:
        return true;
      case RunResult.failed:
        _toolCalls.closeOpen(turn.agent, FallbackToolResult.failed);
        return false;
      case RunResult.stopped:
        return false;
    }
  }
}
