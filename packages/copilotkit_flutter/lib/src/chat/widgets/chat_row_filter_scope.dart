/// @docImport 'package:copilotkit_flutter/src/chat/widgets/copilot_chat_provider.dart';
library;

import 'package:copilotkit_flutter/src/chat/models/chat_row_filter.dart';
import 'package:flutter/widgets.dart';

/// Hides the rows [filter] names from the chats in its subtree.
///
/// A [CopilotChatProvider] below it maps the agent's messages with the
/// filters of every scope above it together, so a feature that adds
/// plumbing to the conversation, like A2UI, hides its own rows, and an app
/// adds its own:
///
/// ```dart
/// ChatRowFilterScope(
///   filter: const ChatRowFilter(toolNames: {'log_analytics'}),
///   child: const ChatPage(),
/// )
/// ```
class const ChatRowFilterScope({
  /// What the chats below hide, on top of what the scopes above hide.
  required final ChatRowFilter filter,

  /// The subtree where [filter] applies.
  required final Widget child,
  super.key,
}) extends StatelessWidget {
  /// Creates a scope that hides the rows [filter] names in [child].
  this;

  /// The filters of every scope above [context], merged, or `null` when
  /// there is none.
  static ChatRowFilter? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ChatRowFilters>()?.filter;

  @override
  Widget build(BuildContext context) => _ChatRowFilters(
    filter: maybeOf(context)?.mergedWith(filter) ?? filter,
    child: child,
  );
}

class const _ChatRowFilters({
  required final ChatRowFilter filter,
  required super.child,
}) extends InheritedWidget {
  @override
  bool updateShouldNotify(_ChatRowFilters oldWidget) =>
      filter != oldWidget.filter;
}
