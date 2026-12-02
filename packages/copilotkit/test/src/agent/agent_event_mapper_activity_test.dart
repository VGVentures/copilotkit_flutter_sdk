import 'package:ag_ui/ag_ui.dart' as ag_ui;
import 'package:copilotkit/src/agent/agent_event_mapper.dart';
import 'package:copilotkit/src/messages/messages.dart';
import 'package:test/test.dart';

import '../../helpers/agent.dart';
import '../../helpers/fixtures.dart';

void main() {
  group('$AgentEventMapper maps activities', () {
    const user = UserMessage(id: 'u1', content: 'Hi');
    const progress = ActivityMessage(
      id: 'act-1',
      activityType: 'progress',
      content: {'step': 'drafting'},
    );

    group('ActivitySnapshot', () {
      test('adds an activity message after the messages', () {
        final result = mapEvents(const [
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: {'step': 'drafting'},
          ),
        ], from: agentState.copyWith(messages: [user]));

        expect(result.states, [
          agentState.copyWith(messages: [user, progress]),
        ]);
      });

      test('keeps the content unmodifiable', () {
        final result = mapEvents([
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: Map.of(const {'step': 'drafting'}),
          ),
        ]);
        final activity = result.state.messages.single as ActivityMessage;

        expect(() => activity.content['step'] = 'x', throwsUnsupportedError);
      });

      test('replaces the message with the same id in place', () {
        const assistant = AssistantMessage(id: 'a1', content: 'Hello');
        final result = mapEvents(const [
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: {'status': 'building'},
          ),
        ], from: agentState.copyWith(messages: [user, progress, assistant]));

        expect(result.state.messages, const [
          user,
          ActivityMessage(
            id: 'act-1',
            activityType: 'progress',
            content: {'status': 'building'},
          ),
          assistant,
        ]);
      });

      test('with replace false keeps an existing message', () {
        final result = mapEvents(const [
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: {'step': 'done'},
            replace: false,
          ),
          ag_ui.ActivitySnapshotEvent(
            messageId: 'u1',
            activityType: 'progress',
            content: {'step': 'done'},
            replace: false,
          ),
        ], from: agentState.copyWith(messages: [user, progress]));

        expect(result.states, isEmpty);
      });

      test('with replace false adds a new message', () {
        final result = mapEvents(const [
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: {'step': 'drafting'},
            replace: false,
          ),
        ]);

        expect(result.state.messages, const [progress]);
      });

      test('drops a snapshot whose content is not an object', () {
        final result = mapEvents(const [
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: null,
          ),
          ag_ui.ActivitySnapshotEvent(
            messageId: 'act-1',
            activityType: 'progress',
            content: ['a'],
          ),
        ]);

        expect(result.states, isEmpty);
      });
    });

    group('ActivityDelta', () {
      test('patches the content and type of the activity', () {
        final result = mapEvents(const [
          ag_ui.ActivityDeltaEvent(
            messageId: 'act-1',
            activityType: 'steps',
            patch: [
              {'op': 'replace', 'path': '/step', 'value': 'done'},
              {'op': 'add', 'path': '/count', 'value': 2},
            ],
          ),
        ], from: agentState.copyWith(messages: [user, progress]));

        expect(result.states, [
          agentState.copyWith(
            messages: const [
              user,
              ActivityMessage(
                id: 'act-1',
                activityType: 'steps',
                content: {'step': 'done', 'count': 2},
              ),
            ],
          ),
        ]);
      });

      test('keeps the patched content unmodifiable', () {
        final result = mapEvents(const [
          ag_ui.ActivityDeltaEvent(
            messageId: 'act-1',
            activityType: 'progress',
            patch: [
              {'op': 'replace', 'path': '/step', 'value': 'done'},
            ],
          ),
        ], from: agentState.copyWith(messages: [progress]));
        final activity = result.state.messages.single as ActivityMessage;

        expect(() => activity.content['step'] = 'x', throwsUnsupportedError);
      });

      test('drops a delta for a missing or non-activity message, or one '
          'that does not apply', () {
        final result = mapEvents(const [
          ag_ui.ActivityDeltaEvent(
            messageId: 'missing',
            activityType: 'progress',
            patch: [
              {'op': 'add', 'path': '/step', 'value': 'x'},
            ],
          ),
          ag_ui.ActivityDeltaEvent(
            messageId: 'u1',
            activityType: 'progress',
            patch: [
              {'op': 'add', 'path': '/step', 'value': 'x'},
            ],
          ),
          ag_ui.ActivityDeltaEvent(
            messageId: 'act-1',
            activityType: 'progress',
            patch: [
              {'op': 'remove', 'path': '/missing'},
            ],
          ),
        ], from: agentState.copyWith(messages: [user, progress]));

        expect(result.states, isEmpty);
      });
    });

    group('MessagesSnapshot', () {
      const assistant = AssistantMessage(id: 'a1', content: 'Hello');

      test('keeps activity messages as activity messages', () {
        final result = mapEvents([
          ag_ui.MessagesSnapshotEvent(
            messages: [
              ag_ui.UserMessage(id: 'u1', content: 'Hi'),
              const ag_ui.ActivityMessage(
                id: 'act-1',
                activityType: 'progress',
                activityContent: {'step': 'drafting'},
              ),
            ],
          ),
        ]);

        expect(result.state.messages, const [user, progress]);
      });

      test('keeps the activities of a snapshot without any, in place', () {
        final result = mapEvents(
          [
            ag_ui.MessagesSnapshotEvent(
              messages: [
                ag_ui.UserMessage(id: 'u1', content: 'Hi again'),
                const ag_ui.AssistantMessage(id: 'a1', content: 'Hello'),
              ],
            ),
          ],
          from: agentState.copyWith(
            messages: [
              user,
              progress,
              const UserMessage(id: 'u0', content: ''),
            ],
          ),
        );

        expect(result.state.messages, const [
          UserMessage(id: 'u1', content: 'Hi again'),
          progress,
          assistant,
        ]);
      });

      test('a snapshot with activities replaces them', () {
        final result = mapEvents([
          ag_ui.MessagesSnapshotEvent(
            messages: [
              ag_ui.UserMessage(id: 'u1', content: 'Hi'),
              const ag_ui.ActivityMessage(
                id: 'act-2',
                activityType: 'progress',
                activityContent: {'step': 'done'},
              ),
            ],
          ),
        ], from: agentState.copyWith(messages: [user, progress]));

        expect(result.state.messages, const [
          user,
          ActivityMessage(
            id: 'act-2',
            activityType: 'progress',
            content: {'step': 'done'},
          ),
        ]);
      });
    });

    group('fixtures', () {
      test('activity_snapshots keeps one activity with the last snapshot', () {
        final fixture = loadFixture('activity_snapshots');
        final result = mapEvents(fixture.events);
        final activities = result.state.messages.whereType<ActivityMessage>();

        expect(activities, hasLength(1));
        expect(activities.single.id, 'a2ui-surface-call-1');
        expect(
          activities.single.content,
          fixture.events.whereType<ag_ui.ActivitySnapshotEvent>().last.content,
        );
        expect(
          [
            for (final state in result.states)
              ?state.messages.whereType<ActivityMessage>().firstOrNull,
          ].first.content,
          {'status': 'building'},
        );
      });

      test('activity_delta_merge patches, keeps and adds activities', () {
        final result = mapEvents(loadFixture('activity_delta_merge').events);

        expect(result.state.messages.whereType<ActivityMessage>(), const [
          ActivityMessage(
            id: 'a2ui-surface-call-1',
            activityType: 'a2ui-surface',
            content: {
              'a2ui_operations': [
                {
                  'version': 'v0.9',
                  'createSurface': {
                    'surfaceId': 'weather',
                    'catalogId': 'https://a2ui.org/specification/v0_9/basic_catalog.json',
                  },
                },
                {
                  'version': 'v0.9',
                  'updateDataModel': {
                    'surfaceId': 'weather',
                    'path': '/',
                    'value': {'city': 'Cusco'},
                  },
                },
                {
                  'version': 'v0.9',
                  'updateDataModel': {
                    'surfaceId': 'weather',
                    'path': '/unit',
                    'value': 'celsius',
                  },
                },
              ],
            },
          ),
          ActivityMessage(
            id: 'progress-1',
            activityType: 'progress',
            content: {'step': 'done'},
          ),
        ]);
      });

      test('a2ui_history_snapshot holds the activities a2ui_update_turn '
          'streams', () {
        final live = mapEvents(loadFixture('a2ui_update_turn').events);
        final history = mapEvents(loadFixture('a2ui_history_snapshot').events);

        expect(
          history.state.messages.whereType<ActivityMessage>(),
          live.state.messages.whereType<ActivityMessage>(),
        );
        expect(
          live.state.messages.whereType<ActivityMessage>().map((m) => m.id),
          ['a2ui-surface-call-1', 'a2ui-surface-cities-call-2'],
        );
      });

      test('activity_messages_snapshot keeps the activity typed', () {
        final result = mapEvents(
          loadFixture('activity_messages_snapshot').events,
        );
        final activity = result.state.messages.last as ActivityMessage;

        expect(activity.id, 'a2ui-surface-call-1');
        expect(activity.activityType, 'a2ui-surface');
        expect(activity.content['a2ui_operations'], hasLength(2));
      });
    });
  });
}
