import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ChatRowFilter, () {
    const filter = ChatRowFilter(
      toolNames: {'render_a2ui'},
      messageNamePrefixes: {'hidden_'},
    );

    test('hides the tool calls it names', () {
      expect(
        filter.hidesToolCall(
          const ToolCallView(
            id: 'c',
            name: 'render_a2ui',
            status: ToolCallStatus.complete,
          ),
        ),
        isTrue,
      );
      expect(
        filter.hidesToolCall(
          const ToolCallView(
            id: 'c',
            name: 'showWeather',
            status: ToolCallStatus.complete,
          ),
        ),
        isFalse,
      );
    });

    test('hides user and assistant messages named with a prefix', () {
      expect(
        filter.hidesMessage(
          const UserMessage(id: 'u', content: 'x', name: 'hidden_1'),
        ),
        isTrue,
      );
      expect(
        filter.hidesMessage(
          const AssistantMessage(id: 'a', content: 'x', name: 'hidden_2'),
        ),
        isTrue,
      );
      expect(
        filter.hidesMessage(
          const UserMessage(id: 'u', content: 'x', name: 'shown'),
        ),
        isFalse,
      );
      expect(
        filter.hidesMessage(const UserMessage(id: 'u', content: 'x')),
        isFalse,
      );
      expect(
        filter.hidesMessage(
          const SystemMessage(id: 's', content: 'x', name: 'hidden_3'),
        ),
        isFalse,
      );
    });

    test('merges with another filter', () {
      expect(
        filter.mergedWith(
          const ChatRowFilter(
            toolNames: {'log'},
            messageNamePrefixes: {'other_'},
          ),
        ),
        const ChatRowFilter(
          toolNames: {'render_a2ui', 'log'},
          messageNamePrefixes: {'hidden_', 'other_'},
        ),
      );
    });
  });
}
