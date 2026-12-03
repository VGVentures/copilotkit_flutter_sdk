import 'dart:convert';
import 'dart:io';

import 'package:copilotkit_flutter/copilotkit_flutter.dart';

/// The `a2ui-surface` activities of a wire fixture in `copilotkit`'s
/// `test/fixtures/`, one per `ACTIVITY_SNAPSHOT` that replaces its message,
/// in order.
///
/// Reads the raw JSON, since `ag_ui` is internal to `copilotkit`.
List<ActivityMessage> loadA2uiActivities(String name) => [
  for (final line in File(
    '../copilotkit/test/fixtures/$name.jsonl',
  ).readAsLinesSync().skip(1).where((line) => line.trim().isNotEmpty))
    if (jsonDecode(line)
        case {
          'type': 'ACTIVITY_SNAPSHOT',
          'messageId': final String id,
          'activityType': 'a2ui-surface',
          'content': final Map<String, Object?> content,
        }
        when (jsonDecode(line) as Map<String, Object?>)['replace'] != false)
      ActivityMessage(
        id: id,
        activityType: 'a2ui-surface',
        content: Map.unmodifiable(content),
      ),
];

/// The `forwardedProps` of each `RUN_STARTED` input of a wire fixture in
/// `copilotkit`'s `test/fixtures/`, in order: what the client sent with each
/// run.
List<Map<String, Object?>> loadA2uiForwardedProps(String name) => [
  for (final line in File(
    '../copilotkit/test/fixtures/$name.jsonl',
  ).readAsLinesSync().skip(1).where((line) => line.trim().isNotEmpty))
    if (jsonDecode(line) case {
      'type': 'RUN_STARTED',
      'input': {'forwardedProps': final Map<String, Object?> props},
    })
      props,
];

/// The conversations an agent holds while it applies a wire fixture in
/// `copilotkit`'s `test/fixtures/`, one after each event that changes its
/// user or activity messages, in order.
///
/// Follows the agent's event mapper, since `ag_ui` is internal to
/// `copilotkit`: a run's input adds the user messages the agent doesn't
/// have, as `runAgent` does; an `ACTIVITY_SNAPSHOT` replaces the message
/// with its id in place, or adds it, and with `replace: false` only adds a
/// missing one; a `MESSAGES_SNAPSHOT` replaces the conversation. Other
/// messages are left out. Feed each to `CopilotAgent.setMessages`.
List<List<Message>> loadA2uiConversations(String name) {
  var messages = <Message>[];
  final conversations = <List<Message>>[];
  for (final line in File(
    '../copilotkit/test/fixtures/$name.jsonl',
  ).readAsLinesSync().skip(1).where((line) => line.trim().isNotEmpty)) {
    final event = jsonDecode(line) as Map<String, Object?>;
    final next = switch (event) {
      {'type': 'RUN_STARTED', 'input': {'messages': final List<Object?> input}}
          when input.isNotEmpty =>
        [
          ...messages,
          for (final message in input.map(_A2uiFixtureMessage.of).nonNulls)
            if (messages.every((known) => known.id != message.id)) message,
        ],
      {
        'type': 'ACTIVITY_SNAPSHOT',
        'messageId': final String id,
        'activityType': final String activityType,
        'content': final Map<String, Object?> content,
      } =>
        _A2uiFixtureMessage.snapshotApplied(
          messages,
          ActivityMessage(
            id: id,
            activityType: activityType,
            content: Map.unmodifiable(content),
          ),
          replace: event['replace'] != false,
        ),
      {'type': 'MESSAGES_SNAPSHOT', 'messages': final List<Object?> all} => [
        ...all.map(_A2uiFixtureMessage.of).nonNulls,
      ],
      _ => null,
    };
    if (next == null) continue;
    messages = next;
    conversations.add(List.unmodifiable(next));
  }
  return conversations;
}

abstract final class _A2uiFixtureMessage {
  static Message? of(Object? json) => switch (json) {
    {'role': 'user', 'id': final String id, 'content': final String content} =>
      UserMessage(id: id, content: content),
    {
      'role': 'activity',
      'id': final String id,
      'activityType': final String activityType,
      'content': final Map<String, Object?> content,
    } =>
      ActivityMessage(
        id: id,
        activityType: activityType,
        content: Map.unmodifiable(content),
      ),
    _ => null,
  };

  static List<Message> snapshotApplied(
    List<Message> messages,
    ActivityMessage activity, {
    required bool replace,
  }) {
    final index = messages.indexWhere((m) => m.id == activity.id);
    if (index == -1) return [...messages, activity];
    if (!replace) return messages;
    return [...messages]..[index] = activity;
  }
}
