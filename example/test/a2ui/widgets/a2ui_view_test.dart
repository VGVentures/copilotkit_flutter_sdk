import 'package:bloc_test/bloc_test.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/widgets/a2ui_view.dart';
import 'package:example/chat/chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCopilotChatBloc extends MockBloc<CopilotChatEvent, CopilotChatState>
    implements CopilotChatBloc;

void main() {
  group(A2uiView, () {
    late _MockCopilotChatBloc bloc;

    setUp(() => bloc = _MockCopilotChatBloc());

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<CopilotChatBloc>.value(
          value: bloc,
          child: const A2uiView(),
        ),
      ),
    );

    testWidgets('offers the suggestion in an empty chat and sends it', (
      tester,
    ) async {
      when(() => bloc.state).thenReturn(const CopilotChatState());

      await pump(tester);
      await tester.tap(find.byKey(const Key('a2ui_suggestion')));

      expect(find.byType(MessageList), findsNothing);
      expect(find.byType(Composer), findsOneWidget);
      verify(() => bloc.add(const ChatMessageSent(A2uiView.suggestion)))
          .called(1);
    });

    testWidgets('shows the messages once the chat has rows', (tester) async {
      when(() => bloc.state).thenReturn(
        const CopilotChatState(
          rows: [ChatMessageRow(UserMessage(id: 'u1', content: 'Hi'))],
        ),
      );

      await pump(tester);

      expect(find.byType(MessageList), findsOneWidget);
      expect(find.byKey(const Key('a2ui_suggestion')), findsNothing);
    });
  });
}
