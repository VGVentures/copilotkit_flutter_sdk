import 'package:ag_ui/ag_ui.dart' as ag_ui;
import 'package:copilotkit/src/agent/models/copilot_agent_state.dart';
import 'package:copilotkit/src/agent/models/run_error.dart';
import 'package:copilotkit/src/json/json.dart';
import 'package:copilotkit/src/messages/messages.dart';
import 'package:meta/meta.dart';

/// Applies AG-UI events to a [CopilotAgentState].
class const AgentEventMapper({
  /// Parses the streamed arguments of tool calls.
  final PartialJsonParser _parser = const PartialJsonParser(),

  /// Applies `STATE_DELTA` patches to the shared state and `ACTIVITY_DELTA`
  /// patches to activity messages.
  final JsonPatcher _patcher = const JsonPatcher(),
}) {
  /// Creates a mapper.
  this;

  /// Applies an AG-UI [event] to [state] and returns the resulting state.
  ///
  /// Doesn't touch `isRunning`: the client sets it for a whole turn, which
  /// spans several runs and the tool handlers between them.
  ///
  /// Pure: no I/O, no clocks, and [state] is never mutated. Events that
  /// don't change the agent return [state] itself.
  CopilotAgentState call(CopilotAgentState state, ag_ui.BaseEvent event) {
    return switch (event) {
      ag_ui.RunStartedEvent() => state.copyWith(error: () => null),
      ag_ui.RunFinishedEvent() => state.toolCallsMarkedExecuting(),
      ag_ui.RunErrorEvent(:final message, :final code) => state.copyWith(
        error: () => RunError(message: message, code: code),
      ),
      ag_ui.TextMessageStartEvent(:final messageId, :final role, :final name) =>
        state.messageAdded(
          Message.fromRole(role, id: messageId, content: '', name: name),
        ),
      ag_ui.TextMessageContentEvent(:final messageId, :final delta) =>
        state.textAppended(messageId, ag_ui.TextMessageRole.assistant, delta),
      ag_ui.TextMessageChunkEvent() => _appendTextChunk(state, event),
      ag_ui.ToolCallStartEvent(
        :final toolCallId,
        :final toolCallName,
        :final parentMessageId,
      ) =>
        state.toolCallStarted(toolCallId, toolCallName, parentMessageId),
      ag_ui.ToolCallArgsEvent(:final toolCallId, :final delta) =>
        state.toolArgumentsAppended(toolCallId, delta, parse: _parser.parse),
      ag_ui.ToolCallEndEvent(:final toolCallId) => state.toolCallUpdated(
        toolCallId,
        (view) => view.markedExecuting(),
      ),
      ag_ui.ToolCallChunkEvent() => _applyToolChunk(state, event),
      ag_ui.ToolCallResultEvent(
        :final messageId,
        :final toolCallId,
        :final content,
      ) =>
        state.toolCallCompleted(messageId, toolCallId, content),
      // Shared state is always a JSON object, so a snapshot of any other
      // JSON value is dropped, like a delta that doesn't apply.
      ag_ui.StateSnapshotEvent(snapshot: null) => state.sharedStateReplaced(
        null,
      ),
      ag_ui.StateSnapshotEvent(snapshot: final Map<String, Object?> json) =>
        state.sharedStateReplaced(json),
      ag_ui.StateDeltaEvent() => _applyStateDelta(state, event),
      ag_ui.MessagesSnapshotEvent(:final messages) => replaceMessages(
        state,
        state.messagesFromSnapshot([
          for (final message in messages) Message.fromAgUi(message),
        ]),
      ),
      // An activity's content is always a JSON object, so a snapshot of any
      // other JSON value is dropped, like a delta that doesn't apply.
      ag_ui.ActivitySnapshotEvent(
        :final messageId,
        :final activityType,
        :final Map<String, Object?> content,
        :final replace,
      ) =>
        state.activitySnapshotApplied(
          ActivityMessage(
            id: messageId,
            activityType: activityType,
            content: Map.unmodifiable(content),
          ),
          replace: replace,
        ),
      ag_ui.ActivityDeltaEvent() => _applyActivityDelta(state, event),
      _ => state,
    };
  }

  /// Returns [state] with [messages] as its conversation, and its tool
  /// calls rebuilt from them; see [CopilotAgentState.messagesReplaced].
  /// Calls that only exist in [messages] get the arguments parsed from
  /// their raw JSON.
  @internal
  CopilotAgentState replaceMessages(
    CopilotAgentState state,
    List<Message> messages,
  ) => state.messagesReplaced(messages, parse: _parser.parse);

  /// Applies a text chunk: its text is appended to the message it names.
  ///
  /// A chunk without a message id continues the last message, but only
  /// when it has the chunk's role, so assistant text never lands in a user
  /// message; otherwise it is dropped. A chunk without a role is from the
  /// assistant.
  CopilotAgentState _appendTextChunk(
    CopilotAgentState state,
    ag_ui.TextMessageChunkEvent event,
  ) {
    final role = event.role ?? ag_ui.TextMessageRole.assistant;
    final last = state.messages.lastOrNull;
    final id =
        event.messageId ??
        (last != null && last.textRole == role ? last.id : null);
    if (id == null) return state;
    return state.textAppended(id, role, event.delta ?? '');
  }

  /// Applies a tool call chunk: it starts the call when it is new, then
  /// appends its arguments. A chunk without an id continues the last call.
  CopilotAgentState _applyToolChunk(
    CopilotAgentState state,
    ag_ui.ToolCallChunkEvent event,
  ) {
    final id = event.toolCallId ?? state.toolCalls.lastOrNull?.id;
    if (id == null) return state;
    var next = state;
    if (!next.anyToolCall(id)) {
      final name = event.toolCallName;
      if (name == null) return state;
      next = next.toolCallStarted(id, name, event.parentMessageId);
    }
    final delta = event.delta;
    return delta == null
        ? next
        : next.toolArgumentsAppended(id, delta, parse: _parser.parse);
  }

  /// Patches the shared state with the delta of [event].
  ///
  /// A delta that doesn't apply (e.g. it was computed against a state this
  /// client never saw) is dropped; the next snapshot resyncs the state.
  /// Before any state exists the delta applies to an empty object, as in the
  /// AG-UI client, instead of being dropped.
  CopilotAgentState _applyStateDelta(
    CopilotAgentState state,
    ag_ui.StateDeltaEvent event,
  ) {
    try {
      return state.sharedStateReplaced(
        _patcher.apply(state.sharedState?.toJson() ?? const {}, event.delta),
      );
    } on FormatException {
      return state;
    }
  }

  /// Patches the content of the activity message that [event] names with
  /// its JSON Patch.
  ///
  /// A delta for a message that isn't an activity, or that doesn't apply,
  /// is dropped, as in the AG-UI TypeScript client.
  CopilotAgentState _applyActivityDelta(
    CopilotAgentState state,
    ag_ui.ActivityDeltaEvent event,
  ) {
    try {
      return state.activityPatched(
        event.messageId,
        event.activityType,
        event.patch,
        patch: _patcher.apply,
      );
    } on FormatException {
      return state;
    }
  }
}
