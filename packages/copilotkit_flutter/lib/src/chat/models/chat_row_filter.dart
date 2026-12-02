/// @docImport 'package:copilotkit_flutter/src/chat/chat_row_mapper.dart';
/// @docImport 'package:copilotkit_flutter/src/chat/models/chat_row.dart';
library;

import 'package:copilotkit/copilotkit.dart';
import 'package:equatable/equatable.dart';

/// The tool calls and messages a chat doesn't show, by name, like the
/// plumbing a runtime middleware adds to the conversation.
///
/// A [ChatRowMapper] leaves out a [ChatToolCallRow] for a tool call named
/// in [toolNames], and the rows of a user or assistant message whose `name`
/// starts with one of [messageNamePrefixes].
class const ChatRowFilter({
  /// The names of the tool calls that get no row.
  final Set<String> toolNames = const {},

  /// The prefixes of the names of the messages that get no row.
  final Set<String> messageNamePrefixes = const {},
}) extends Equatable {
  /// Creates a filter that hides the tool calls named in [toolNames] and
  /// the messages named with one of [messageNamePrefixes].
  this;

  /// Whether the row of the tool [call] is hidden.
  bool hidesToolCall(ToolCallView call) => toolNames.contains(call.name);

  /// Whether the rows of [message] are hidden.
  bool hidesMessage(Message message) => switch (message) {
    UserMessage(name: final name?) || AssistantMessage(name: final name?) =>
      messageNamePrefixes.any(name.startsWith),
    _ => false,
  };

  /// A filter that hides what this one and [other] hide.
  ChatRowFilter mergedWith(ChatRowFilter other) => ChatRowFilter(
    toolNames: Set.unmodifiable({...toolNames, ...other.toolNames}),
    messageNamePrefixes: Set.unmodifiable({
      ...messageNamePrefixes,
      ...other.messageNamePrefixes,
    }),
  );

  @override
  List<Object?> get props => [toolNames, messageNamePrefixes];
}
