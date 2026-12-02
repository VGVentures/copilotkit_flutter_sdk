import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ChatRowFilterScope, () {
    Future<ChatRowFilter?> filterBelow(
      WidgetTester tester,
      Widget Function(Widget) wrap,
    ) async {
      ChatRowFilter? found;
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) {
              found = ChatRowFilterScope.maybeOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return found;
    }

    testWidgets('returns null without a scope', (tester) async {
      expect(await filterBelow(tester, (child) => child), isNull);
    });

    testWidgets('merges the filters of nested scopes', (tester) async {
      final found = await filterBelow(
        tester,
        (child) => ChatRowFilterScope(
          filter: const ChatRowFilter(toolNames: {'outer'}),
          child: ChatRowFilterScope(
            filter: const ChatRowFilter(messageNamePrefixes: {'inner_'}),
            child: child,
          ),
        ),
      );

      expect(
        found,
        const ChatRowFilter(
          toolNames: {'outer'},
          messageNamePrefixes: {'inner_'},
        ),
      );
    });

    testWidgets('notifies the widgets below when the filter changes', (
      tester,
    ) async {
      final seen = <ChatRowFilter?>[];
      Widget app(Set<String> names) => ChatRowFilterScope(
        filter: ChatRowFilter(toolNames: names),
        child: Builder(
          builder: (context) {
            seen.add(ChatRowFilterScope.maybeOf(context));
            return const SizedBox();
          },
        ),
      );
      await tester.pumpWidget(app({'a'}));
      await tester.pumpWidget(app({'a'}));
      await tester.pumpWidget(app({'b'}));

      expect(seen.last, const ChatRowFilter(toolNames: {'b'}));
    });
  });
}
