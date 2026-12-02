import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/chat/models/chat_row.dart';

/// Maps an agent's messages and tool calls to the rows a chat UI shows.
class const ChatRowMapper() {
  /// Creates a mapper.
  this;

  /// The rows shown for [agentState], oldest first.
  ///
  /// User and assistant messages with text become [ChatMessageRow]s; each
  /// tool call on an assistant message follows it as a [ChatToolCallRow].
  /// Each activity message becomes a [ChatActivityRow], whatever its type:
  /// the renderer decides which types show. Tool results, system, developer
  /// and unsupported messages are not shown.
  List<ChatRow> call(CopilotAgentState agentState) {
    final calls = agentState.toolCallsById;
    return [
      for (final message in agentState.messages) ...[
        if ((message is UserMessage || message is AssistantMessage) &&
            (message.text?.isNotEmpty ?? false))
          ChatMessageRow(message),
        if (message is ActivityMessage) ChatActivityRow(message),
        if (message is AssistantMessage)
          for (final toolCall in message.toolCalls)
            if (calls[toolCall.id] case final view?) ChatToolCallRow(view),
      ],
    ];
  }
}
