import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/chat/chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// The A2UI screen: the chat with the `a2ui` agent, whose surfaces render in
/// the messages, above a composer.
///
/// An empty chat offers the prompt the example is built around.
class const A2uiView({super.key}) extends StatelessWidget {
  /// The prompt the empty chat offers.
  static const suggestion = r'Show me three suggestions under $30.';

  @override
  Widget build(BuildContext context) {
    final isEmpty = context.select<CopilotChatBloc, bool>(
      (bloc) => bloc.state.rows.isEmpty,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('A2UI')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: isEmpty
                  ? Center(
                      child: ActionChip(
                        key: const Key('a2ui_suggestion'),
                        label: const Text(suggestion),
                        onPressed: () => context.read<CopilotChatBloc>().add(
                          const ChatMessageSent(suggestion),
                        ),
                      ),
                    )
                  : const MessageList(),
            ),
            const Composer(),
          ],
        ),
      ),
    );
  }
}
