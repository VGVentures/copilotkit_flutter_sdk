import 'package:ag_ui/ag_ui.dart' as ag_ui;
import 'package:copilotkit/src/messages/models/tool_call.dart';
import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

/// A message of a conversation with an agent.
///
/// Sealed: switch over it to handle every kind of message. Messages the SDK
/// doesn't model, e.g. reasoning, are kept as an [UnsupportedMessage] so they
/// go back to the runtime unchanged. An [ActivityMessage] is the agent's
/// structured content, like a UI surface, and never goes back to the
/// runtime.
sealed class Message extends Equatable {
  const new({required this.id});

  /// Creates the message that the AG-UI [message] describes.
  ///
  /// Lossless: a message that can't be modeled exactly, e.g. reasoning or a
  /// user message with images, becomes an [UnsupportedMessage] that holds its
  /// JSON, and [toAgUi] turns it back into the same AG-UI message. The only
  /// changes are a generated id for a message that has none, and an empty
  /// list of tool calls, which goes back as no list.
  @internal
  factory fromAgUi(ag_ui.Message message) {
    // AG-UI types the id as nullable; only reasoning messages may omit it on
    // the wire.
    final id = message.id ?? const Uuid().v4();
    return switch (message) {
      ag_ui.UserMessage(messageContent: ag_ui.TextContent(:final text)) =>
        UserMessage(
          id: id,
          content: text,
          name: message.name,
          encryptedValue: message.encryptedValue,
        ),
      ag_ui.AssistantMessage(:final toolCalls)
          when toolCalls?.every((call) => call.type == 'function') ?? true =>
        AssistantMessage(
          id: id,
          content: message.content,
          toolCalls: List.unmodifiable([...?toolCalls?.map(ToolCall.fromAgUi)]),
          name: message.name,
          encryptedValue: message.encryptedValue,
        ),
      ag_ui.SystemMessage() => SystemMessage(
        id: id,
        content: message.content,
        name: message.name,
        encryptedValue: message.encryptedValue,
      ),
      ag_ui.DeveloperMessage() => DeveloperMessage(
        id: id,
        content: message.content,
        name: message.name,
        encryptedValue: message.encryptedValue,
      ),
      ag_ui.ToolMessage() => ToolMessage(
        id: id,
        content: message.content,
        toolCallId: message.toolCallId,
        error: message.error,
        encryptedValue: message.encryptedValue,
      ),
      ag_ui.ActivityMessage(:final activityType, :final activityContent) =>
        ActivityMessage(
          id: id,
          activityType: activityType,
          content: Map.unmodifiable(activityContent),
        ),
      _ => UnsupportedMessage(id: id, data: Map.unmodifiable(message.toJson())),
    };
  }

  /// Creates a text message from the author [role] with the text [content].
  @internal
  factory fromRole(
    ag_ui.TextMessageRole role, {
    required String id,
    required String content,
    String? name,
  }) => switch (role) {
    ag_ui.TextMessageRole.assistant => AssistantMessage(
      id: id,
      content: content,
      name: name,
    ),
    ag_ui.TextMessageRole.user => UserMessage(
      id: id,
      content: content,
      name: name,
    ),
    ag_ui.TextMessageRole.system => SystemMessage(
      id: id,
      content: content,
      name: name,
    ),
    ag_ui.TextMessageRole.developer => DeveloperMessage(
      id: id,
      content: content,
      name: name,
    ),
  };

  /// Unique id of the message in its conversation.
  final String id;

  /// Text of the message, or `null` when it has none.
  ///
  /// The text of a user, system or developer message, and the text of an
  /// assistant message if it has any. Tool results, activities and
  /// unsupported messages have no text.
  String? get text => switch (this) {
    UserMessage(:final content) ||
    SystemMessage(:final content) ||
    DeveloperMessage(:final content) => content,
    AssistantMessage(:final content) => content,
    ToolMessage() || ActivityMessage() || UnsupportedMessage() => null,
  };

  /// The AG-UI role of the author of a text message, or `null` for a tool
  /// result, an activity or an unsupported message.
  @internal
  ag_ui.TextMessageRole? get textRole => switch (this) {
    AssistantMessage() => ag_ui.TextMessageRole.assistant,
    UserMessage() => ag_ui.TextMessageRole.user,
    SystemMessage() => ag_ui.TextMessageRole.system,
    DeveloperMessage() => ag_ui.TextMessageRole.developer,
    ToolMessage() || ActivityMessage() || UnsupportedMessage() => null,
  };

  /// Returns this message with [delta] appended to its text.
  ///
  /// A tool result, an activity or an unsupported message has no text, so
  /// it is returned unchanged.
  @internal
  Message appended(String delta) => switch (this) {
    final UserMessage message => message.copyWith(
      content: '${message.content}$delta',
    ),
    final AssistantMessage message => message.copyWith(
      content: () => '${message.content ?? ''}$delta',
    ),
    final SystemMessage message => message.copyWith(
      content: '${message.content}$delta',
    ),
    final DeveloperMessage message => message.copyWith(
      content: '${message.content}$delta',
    ),
    ToolMessage() || ActivityMessage() || UnsupportedMessage() => this,
  };

  /// This message as an AG-UI message.
  @internal
  ag_ui.Message toAgUi();
}

/// A text message written by the user.
final class const UserMessage({
  required super.id,

  /// Text of the message.
  required final String content,

  /// Name of the author, if the runtime sets one.
  final String? name,

  /// Opaque payload from the runtime, sent back to it unchanged.
  final String? encryptedValue,
}) extends Message {
  /// Creates a message from the user with the text [content].
  this;

  /// Returns a copy with [content] replaced.
  @internal
  UserMessage copyWith({String? content}) => UserMessage(
    id: id,
    content: content ?? this.content,
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.UserMessage(
    id: id,
    content: content,
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  List<Object?> get props => [id, content, name, encryptedValue];
}

/// A message from the assistant: text, tool calls or both.
final class const AssistantMessage({
  required super.id,

  /// Text of the message, if any.
  final String? content,

  /// Calls to tools the assistant made in this message, in order.
  ///
  /// Unmodifiable in every message the SDK produces; a list passed to this
  /// constructor is kept as it is.
  final List<ToolCall> toolCalls = const [],

  /// Name of the author, if the runtime sets one.
  final String? name,

  /// Opaque payload from the runtime, sent back to it unchanged.
  final String? encryptedValue,
}) extends Message {
  /// Creates a message from the assistant.
  this;

  /// Returns a copy with the given fields replaced.
  ///
  /// The list passed as [toolCalls] is copied into an unmodifiable list, so
  /// a message the SDK produces can't be changed in place.
  ///
  /// [content] is a getter so a caller can set it (`content: () => text`),
  /// clear it (`content: () => null`) or leave it alone by not passing it.
  AssistantMessage copyWith({
    String? Function()? content,
    List<ToolCall>? toolCalls,
  }) => AssistantMessage(
    id: id,
    content: content == null ? this.content : content(),
    toolCalls: toolCalls == null
        ? this.toolCalls
        : List.unmodifiable(toolCalls),
    name: name,
    encryptedValue: encryptedValue,
  );

  /// Whether any of the [toolCalls] of this message is the call
  /// [toolCallId].
  @internal
  bool anyToolCall(String toolCallId) =>
      toolCalls.any((call) => call.id == toolCallId);

  /// Returns this message with [call] after its tool calls.
  @internal
  AssistantMessage toolCallAdded(ToolCall call) =>
      copyWith(toolCalls: [...toolCalls, call]);

  /// Returns this message with the tool call that has the id of [call]
  /// replaced by it.
  @internal
  AssistantMessage toolCallReplaced(ToolCall call) => copyWith(
    toolCalls: [
      for (final held in toolCalls)
        if (held.id == call.id) call else held,
    ],
  );

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.AssistantMessage(
    id: id,
    content: content,
    toolCalls: toolCalls.isEmpty
        ? null
        : [for (final call in toolCalls) call.toAgUi()],
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  List<Object?> get props => [id, content, toolCalls, name, encryptedValue];
}

/// A system prompt: instructions for the agent.
final class const SystemMessage({
  required super.id,

  /// Text of the instructions.
  required final String content,

  /// Name of the author, if the runtime sets one.
  final String? name,

  /// Opaque payload from the runtime, sent back to it unchanged.
  final String? encryptedValue,
}) extends Message {
  /// Creates a system message with the text [content].
  this;

  /// Returns a copy with [content] replaced.
  @internal
  SystemMessage copyWith({String? content}) => SystemMessage(
    id: id,
    content: content ?? this.content,
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.SystemMessage(
    id: id,
    content: content,
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  List<Object?> get props => [id, content, name, encryptedValue];
}

/// A developer prompt: instructions for the agent from the app's developer.
final class const DeveloperMessage({
  required super.id,

  /// Text of the instructions.
  required final String content,

  /// Name of the author, if the runtime sets one.
  final String? name,

  /// Opaque payload from the runtime, sent back to it unchanged.
  final String? encryptedValue,
}) extends Message {
  /// Creates a developer message with the text [content].
  this;

  /// Returns a copy with [content] replaced.
  @internal
  DeveloperMessage copyWith({String? content}) => DeveloperMessage(
    id: id,
    content: content ?? this.content,
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.DeveloperMessage(
    id: id,
    content: content,
    name: name,
    encryptedValue: encryptedValue,
  );

  @override
  List<Object?> get props => [id, content, name, encryptedValue];
}

/// The result of the tool call [toolCallId].
final class const ToolMessage({
  required super.id,

  /// The result, as sent to the agent.
  required final String content,

  /// Id of the [ToolCall] this message answers.
  required final String toolCallId,

  /// Error reported for the call, if it failed.
  final String? error,

  /// Opaque payload from the runtime, sent back to it unchanged.
  final String? encryptedValue,
}) extends Message {
  /// Creates the result [content] of the tool call [toolCallId].
  this;

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.ToolMessage(
    id: id,
    content: content,
    toolCallId: toolCallId,
    error: error,
    encryptedValue: encryptedValue,
  );

  @override
  List<Object?> get props => [id, content, toolCallId, error, encryptedValue];
}

/// An activity of the agent, like a UI surface it shows or a step it is
/// working on: structured [content] instead of text.
///
/// The agent creates it with an `ACTIVITY_SNAPSHOT` event and changes it
/// with `ACTIVITY_DELTA` JSON Patches, so it can change while the run
/// streams, and it comes back in a `MESSAGES_SNAPSHOT` when the runtime
/// keeps it. What [content] holds depends on [activityType]; the SDK doesn't
/// read it.
///
/// It is the app's to show, not the agent's to read: like the AG-UI
/// TypeScript client, the SDK leaves activity messages out of the messages
/// it sends with a run.
final class const ActivityMessage({
  required super.id,

  /// The kind of activity, e.g. `a2ui-surface`, which says what [content]
  /// holds and how to render it.
  required final String activityType,

  /// The activity's data, a JSON object whose shape [activityType] defines.
  ///
  /// Unmodifiable in every message the SDK produces; a map passed to this
  /// constructor is kept as it is.
  required final Map<String, Object?> content,
}) extends Message {
  /// Creates an activity of the kind [activityType] that holds [content].
  this;

  /// Returns a copy with the given fields replaced.
  ///
  /// The map passed as [content] is copied into an unmodifiable map.
  @internal
  ActivityMessage copyWith({
    String? activityType,
    Map<String, Object?>? content,
  }) => ActivityMessage(
    id: id,
    activityType: activityType ?? this.activityType,
    content: content == null ? this.content : Map.unmodifiable(content),
  );

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.ActivityMessage(
    id: id,
    activityType: activityType,
    activityContent: content,
  );

  @override
  List<Object?> get props => [id, activityType, content];
}

/// A message the SDK doesn't model, e.g. reasoning or a user message with
/// images.
///
/// Kept so the conversation goes back to the runtime unchanged; chat UIs
/// usually skip it.
final class const UnsupportedMessage({
  required super.id,

  /// The message as the runtime sent it, as a JSON object. Don't change
  /// it: it is sent back as is.
  required final Map<String, Object?> data,
}) extends Message {
  /// Creates a message that holds the runtime's [data].
  this;

  @override
  @internal
  ag_ui.Message toAgUi() => ag_ui.Message.fromJson(data);

  @override
  List<Object?> get props => [id, data];
}
