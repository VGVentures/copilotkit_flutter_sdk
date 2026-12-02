import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const agentState = CopilotAgentState(agentId: 'default', threadId: 't');
  const user = UserMessage(id: 'u1', content: 'Weather in Lima?');
  const assistant = AssistantMessage(id: 'a1', content: 'Let me check');
  const call = ToolCallView(
    id: 'c1',
    name: 'showWeather',
    status: ToolCallStatus.executing,
    args: {'city': 'Lima'},
  );

  group(ChatRowMapper, () {
    const mapper = ChatRowMapper();

    test('hides tool, system, unsupported and empty messages', () {
      final rows = mapper(
        agentState.copyWith(
          messages: [
            const SystemMessage(id: 's', content: 'Be nice'),
            user,
            const AssistantMessage(id: 'empty', content: ''),
            const AssistantMessage(id: 'none'),
            const ToolMessage(id: 't', content: 'ok', toolCallId: 'c'),
            const DeveloperMessage(id: 'd', content: 'Debug'),
            const UnsupportedMessage(
              id: 'r',
              data: {'id': 'r', 'role': 'reasoning', 'content': 'Hmm'},
            ),
            const UserMessage(id: 'blank', content: ''),
            assistant,
          ],
        ),
      );

      expect(rows, [
        const ChatMessageRow(user),
        const ChatMessageRow(assistant),
      ]);
    });

    test('shows every activity in place, whatever its type', () {
      const surface = ActivityMessage(
        id: 'act-1',
        activityType: 'a2ui-surface',
        content: {'status': 'building'},
      );
      const unknown = ActivityMessage(
        id: 'act-2',
        activityType: 'unknown',
        content: {},
      );

      final rows = mapper(
        agentState.copyWith(messages: [user, surface, assistant, unknown]),
      );

      expect(rows, [
        const ChatMessageRow(user),
        const ChatActivityRow(surface),
        const ChatMessageRow(assistant),
        const ChatActivityRow(unknown),
      ]);
    });

    test('shows tool calls after their message, even without text', () {
      const callOnly = AssistantMessage(
        id: 'a2',
        toolCalls: [
          ToolCall(id: 'c1', name: 'showWeather', arguments: '{}'),
          ToolCall(id: 'unknown', name: 'other', arguments: '{}'),
        ],
      );

      final rows = mapper(
        agentState.copyWith(messages: [callOnly], toolCalls: [call]),
      );

      expect(rows, [const ChatToolCallRow(call)]);
    });

    test('leaves out the messages and tool calls its filter hides', () {
      const plumbing = ToolCallView(
        id: 'c2',
        name: 'render_a2ui',
        status: ToolCallStatus.complete,
      );
      const withCalls = AssistantMessage(
        id: 'a2',
        content: 'Here it is',
        toolCalls: [
          ToolCall(id: 'c1', name: 'showWeather', arguments: '{}'),
          ToolCall(id: 'c2', name: 'render_a2ui', arguments: '{}'),
        ],
      );
      const hidden = UserMessage(
        id: 'u2',
        content: 'Clicked',
        name: 'a2ui_action_context_x',
      );

      final rows =
          const ChatRowMapper(
            filter: ChatRowFilter(
              toolNames: {'render_a2ui'},
              messageNamePrefixes: {'a2ui_action_context_'},
            ),
          )(
            agentState.copyWith(
              messages: [user, hidden, withCalls],
              toolCalls: [call, plumbing],
            ),
          );

      expect(rows, [
        const ChatMessageRow(user),
        const ChatMessageRow(withCalls),
        const ChatToolCallRow(call),
      ]);
    });
  });
}
