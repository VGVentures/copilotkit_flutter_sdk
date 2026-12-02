import 'dart:async';

import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/chat/bloc/copilot_chat_bloc.dart';
import 'package:copilotkit_flutter/src/chat/chat_row_mapper.dart';
import 'package:copilotkit_flutter/src/chat/models/chat_row_filter.dart';
import 'package:copilotkit_flutter/src/chat/widgets/chat_row_filter_scope.dart';
import 'package:copilotkit_flutter/src/client/client.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Provides a [CopilotChatBloc] for the agent [agentId] of the nearest
/// [CopilotKit] client to [child].
///
/// The bloc is subscribed to the agent and closed with this widget. Its
/// rows leave out what the [ChatRowFilterScope]s above hide. When the
/// client, [agentId] or those filters change, a new bloc replaces it and the
/// old one is closed; [child] keeps its state.
class const CopilotChatProvider({
  /// Id of the agent to chat with, e.g. `default`.
  required final String agentId,

  /// The subtree that reads the bloc, e.g. with `context.read`.
  required final Widget child,
  super.key,
}) extends StatefulWidget {
  /// Creates a provider of the chat with the agent [agentId].
  this;

  @override
  State<CopilotChatProvider> createState() => _CopilotChatProviderState();
}

class _CopilotChatProviderState extends State<CopilotChatProvider> {
  /// The bloc provided and the client, agent id and filter it was created
  /// for.
  (CopilotKitClient, String, ChatRowFilter, CopilotChatBloc)? _current;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(CopilotChatProvider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  /// Creates a bloc when the client, agent id or filter differs from the
  /// ones the current bloc was created for, and closes the current one.
  ///
  /// Both callbacks read the latest client, so a client and an agent id
  /// that change together create one bloc, on the new client.
  void _sync() {
    final client = CopilotKit.of(context);
    final agentId = widget.agentId;
    final filter = ChatRowFilterScope.maybeOf(context) ?? const ChatRowFilter();
    final previous = _current;
    if (previous
        case (final currentClient, final currentAgentId, final currentFilter, _)
        when currentClient == client &&
            currentAgentId == agentId &&
            currentFilter == filter) {
      return;
    }
    _current = (
      client,
      agentId,
      filter,
      CopilotChatBloc(
        client: client,
        agentId: agentId,
        mapper: ChatRowMapper(filter: filter),
      )..add(const ChatSubscriptionRequested()),
    );
    if (previous case (_, _, _, final bloc)) unawaited(bloc.close());
  }

  @override
  void dispose() {
    if (_current case (_, _, _, final bloc)) unawaited(bloc.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(value: _current!.$4, child: widget.child);
  }
}
