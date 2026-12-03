import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/chat/widgets/composer.dart';
import 'package:example/chat/widgets/message_list.dart';
import 'package:example/document/document.dart';
import 'package:example/memories/memories.dart';
import 'package:example/threads/threads.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// The chat screen: an optional header and the messages above a composer,
/// with an error banner when the last run failed.
class const ChatView({
  /// Shown between the app bar and the messages. `null` for none.
  final Widget? header,

  /// Called with the id of the thread the user switches to. `null` for none.
  final ValueChanged<String>? onThreadSelected,

  /// More buttons for the app bar, after the chat's own.
  final List<Widget> actions = const [],
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasError = context.select<CopilotChatBloc, bool>(
      (bloc) => bloc.state.error != null,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('CopilotKit'),
        actions: [
          IconButton(
            key: const Key('open_document'),
            tooltip: 'Document',
            icon: const Icon(Icons.edit_document),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                // Named, so learning capture records which screen opened.
                settings: const RouteSettings(name: '/document'),
                builder: (_) => DocumentPage(client: CopilotKit.of(context)),
              ),
            ),
          ),
          IconButton(
            key: const Key('open_memories'),
            tooltip: 'Memories',
            icon: const Icon(Icons.psychology_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                settings: const RouteSettings(name: '/memories'),
                builder: (_) =>
                    MemoriesPage(client: CopilotKit.of(context).memories),
              ),
            ),
          ),
          IconButton(
            key: const Key('open_threads'),
            tooltip: 'Conversations',
            icon: const Icon(Icons.forum_outlined),
            onPressed: () => _openThreads(context),
          ),
          ...actions,
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ?header,
            const Expanded(child: MessageList()),
            if (hasError)
              Padding(
                key: const Key('chat_error'),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Something went wrong. Try again.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const Composer(),
          ],
        ),
      ),
    );
  }

  Future<void> _openThreads(BuildContext context) async {
    final client = CopilotKit.of(context);
    // The agent this chat is on, not whichever the client opened first.
    final agent = CopilotAgentScope.of(context).state;
    final agentId = agent.agentId;
    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/threads'),
        builder: (_) => ThreadsPage(
          client: client,
          agentId: agentId,
          currentThreadId: agent.threadId,
        ),
      ),
    );
    if (selected == null) return;
    await client.switchAgentThread(agentId, selected);
    onThreadSelected?.call(selected);
  }
}
