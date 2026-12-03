import 'dart:convert';

import 'package:ag_ui/ag_ui.dart';
import 'package:test/test.dart';

import 'helpers/fixtures.dart';

void main() {
  group('fixtures', () {
    const names = [
      'text_stream',
      'frontend_tool_call',
      'state_snapshot_delta',
      'run_error',
      'unknown_events',
      'dropped_connection',
      'connect_replay',
      'document_state_stream',
      'activity_snapshots',
      'activity_delta_merge',
      'activity_messages_snapshot',
      'a2ui_tool_result',
      'a2ui_v1_surface',
      'a2ui_update_turn',
      'a2ui_delete_surface',
      'a2ui_history_snapshot',
      'a2ui_building_painted',
      'a2ui_retrying_painted',
      'a2ui_failed',
      'a2ui_invalid_after_good',
      'a2ui_unknown_catalog',
      'a2ui_action_round_trip_0_0_10',
      'a2ui_action_round_trip_0_0_16',
    ];

    for (final name in names) {
      test('$name has a header and starts with RUN_STARTED', () {
        final fixture = loadFixture(name);

        expect(fixture.header['source'], anyOf('recorded', 'synthetic'));
        expect(fixture.events.first, isA<RunStartedEvent>());
      });
    }

    test('recorded fixtures decode completely', () {
      for (final name in [
        'text_stream',
        'frontend_tool_call',
        'state_snapshot_delta',
        'run_error',
      ]) {
        final fixture = loadFixture(name);

        expect(fixture.isSynthetic, isFalse, reason: name);
        expect(fixture.undecodable, isEmpty, reason: name);
      }
    });

    test('unknown_events only drops the event type ag_ui does not know', () {
      final fixture = loadFixture('unknown_events');

      expect(fixture.isSynthetic, isTrue);
      expect(fixture.undecodable, [containsPair('type', 'SUBAGENT_STARTED')]);
      expect(fixture.events.last, isA<RunFinishedEvent>());
    });

    test('connect_replay replays two finished runs', () {
      final fixture = loadFixture('connect_replay');

      expect(fixture.isSynthetic, isFalse);
      expect(fixture.undecodable, isEmpty);
      expect(fixture.events.whereType<RunStartedEvent>(), hasLength(2));
      expect(fixture.events.whereType<RunFinishedEvent>(), hasLength(2));
    });

    test('document_state_stream grows the document snapshot by snapshot', () {
      final fixture = loadFixture('document_state_stream');
      final documents = [
        for (final event in fixture.events.whereType<StateSnapshotEvent>())
          (event.snapshot as Map<String, Object?>)['document']! as String,
      ];

      expect(fixture.isSynthetic, isFalse);
      expect(fixture.undecodable, isEmpty);
      expect(documents.length, greaterThan(1));
      for (final (index, document) in documents.indexed.skip(1)) {
        expect(document, startsWith(documents[index - 1]));
      }
      expect(fixture.events.last, isA<RunFinishedEvent>());
    });

    test('activity fixtures decode completely', () {
      for (final name in [
        'activity_snapshots',
        'activity_delta_merge',
        'activity_messages_snapshot',
        'a2ui_tool_result',
        'a2ui_v1_surface',
        'a2ui_update_turn',
        'a2ui_delete_surface',
        'a2ui_history_snapshot',
        'a2ui_building_painted',
        'a2ui_retrying_painted',
        'a2ui_failed',
        'a2ui_invalid_after_good',
        'a2ui_unknown_catalog',
        'a2ui_action_round_trip_0_0_10',
        'a2ui_action_round_trip_0_0_16',
      ]) {
        final fixture = loadFixture(name);

        expect(fixture.isSynthetic, isTrue, reason: name);
        expect(fixture.undecodable, isEmpty, reason: name);
        expect(fixture.events.last, isA<RunFinishedEvent>(), reason: name);
      }
    });

    test('activity_snapshots repeats createSurface in each painted '
        'snapshot', () {
      final contents = [
        for (final event in loadFixture(
          'activity_snapshots',
        ).events.whereType<ActivitySnapshotEvent>())
          event.content! as Map<String, Object?>,
      ];

      expect(contents.first, {'status': 'building'});
      for (final content in contents.skip(1)) {
        expect(
          (content['a2ui_operations']! as List<Object?>).first,
          containsPair('createSurface', isA<Map<String, Object?>>()),
        );
      }
    });

    test('the A2UI action round trips send the action on a run with no new '
        'user message', () {
      for (final name in [
        'a2ui_action_round_trip_0_0_10',
        'a2ui_action_round_trip_0_0_16',
      ]) {
        final [first, second] = loadFixture(name).events
            .whereType<RunStartedEvent>()
            .toList();
        List<Object?> userIds(RunStartedEvent event) => [
          for (final message in event.input!.messages)
            if (message is UserMessage) message.id,
        ];

        expect(first.input!.forwardedProps, isNot(contains('a2uiAction')));
        expect(
          second.input!.forwardedProps,
          containsPair('a2uiAction', {
            'userAction': {
              'name': 'refresh_item',
              'surfaceId': 'items',
              'sourceComponentId': 'refresh-2',
              'timestamp': isA<String>(),
              'context': {
                'itemIndex': 2,
                'pinnedIds': ['a', 'b'],
                'filterMax': 30,
              },
            },
          }),
          reason: name,
        );
        expect(userIds(second), userIds(first), reason: name);
      }
    });

    test('the A2UI lifecycle fixtures pin the pre-paint status shapes', () {
      List<Map<String, Object?>> statusesOf(String name) => [
        for (final event in loadFixture(
          name,
        ).events.whereType<ActivitySnapshotEvent>())
          if (event.content case final Map<String, Object?> content
              when content.containsKey('status'))
            content,
      ];
      final issue = {
        'code': isA<String>(),
        'path': isA<String>(),
        'message': isA<String>(),
      };

      expect(statusesOf('a2ui_building_painted'), [
        {'status': 'building'},
        {'status': 'building', 'progressTokens': 20},
      ]);
      expect(statusesOf('a2ui_retrying_painted'), [
        {'status': 'building', 'debugExposure': 'collapsed'},
        {
          'status': 'retrying',
          'attempt': 2,
          'maxAttempts': 3,
          'errors': [issue],
          'debugExposure': 'collapsed',
        },
      ]);
      expect(statusesOf('a2ui_failed'), [
        {'status': 'building'},
        containsPair('status', 'retrying'),
        {
          'status': 'failed',
          'error': isA<String>(),
          'attempts': everyElement({
            'attempt': isA<int>(),
            'ok': false,
            'errors': [issue],
          }),
          'maxAttempts': 2,
        },
        {'status': 'building'},
        {
          'status': 'failed',
          'error': isA<String>(),
          'errors': [issue],
        },
      ]);
    });

    test('dropped_connection ends without a terminal event', () {
      final fixture = loadFixture('dropped_connection');

      expect(fixture.isSynthetic, isTrue);
      expect(fixture.events.last, isA<TextMessageContentEvent>());
    });
  });

  group('recorded A2UI fixtures', () {
    const cases = [
      'action_round_trip',
      'delete_surface',
      'failed_render',
      'history_snapshot',
      'invalid_render',
      'progressive_data',
      'retry_then_success',
      'tool_result',
      'update_turn',
    ];
    const middlewares = {'1.79.0': '0.0.10', '1.91.0': '0.0.16'};

    List<Map<String, Object?>> statusesOf(List<BaseEvent> events) => [
      for (final event in events.whereType<ActivitySnapshotEvent>())
        if (event.content case final Map<String, Object?> content
            when content.containsKey('status'))
          content,
    ];

    for (final version in A2uiRecording.runtimeVersions) {
      test('$version records every case', () {
        expect(A2uiRecording.namesOf(version), cases);
      });

      for (final name in cases) {
        test('$version $name decodes completely, run by run', () {
          final recording = A2uiRecording.load(version, name);

          expect(recording.header, {
            'source': 'recorded',
            'runtimeVersion': version,
            'middlewareVersion': middlewares[version],
            'case': name,
            'recorder': 'example/tool/runtime/record-a2ui.ts',
            'note': isA<String>(),
          });
          expect(recording.info['version'], version);
          for (final exchange in recording.exchanges) {
            expect(exchange.route, anyOf('run', 'connect'));
            expect(exchange.undecodable, isEmpty);
            expect(exchange.events.first, isA<RunStartedEvent>());
            expect(exchange.events.last, isA<RunFinishedEvent>());
          }
        });
      }
    }

    test('a failed render_a2ui result decodes without its metadata', () {
      final results = A2uiRecording.load('1.91.0', 'invalid_render')
          .exchanges
          .single
          .rawEvents
          .where((event) => event['type'] == 'TOOL_CALL_RESULT');

      expect(results.single, containsPair('metadata', isA<Object>()));
      expect(
        A2uiRecording.load(
          '1.91.0',
          'invalid_render',
        ).events.whereType<ToolCallResultEvent>().single.content,
        contains('"status":"failed"'),
      );
    });

    test('0.0.10 paints components the catalog lacks, 0.0.16 fails them', () {
      final painted = statusesOf(
        A2uiRecording.load('1.79.0', 'invalid_render').events,
      );
      final failed = statusesOf(
        A2uiRecording.load('1.91.0', 'invalid_render').events,
      );

      expect(painted, everyElement(containsPair('status', 'building')));
      expect(
        A2uiRecording.load(
          '1.79.0',
          'invalid_render',
        ).events.whereType<ActivitySnapshotEvent>().last.content,
        containsPair(
          'a2ui_operations',
          contains(
            containsPair(
              'updateComponents',
              containsPair(
                'components',
                contains(containsPair('component', 'Carousel')),
              ),
            ),
          ),
        ),
      );
      expect(failed.first, {'status': 'building'});
      expect(failed, contains(containsPair('status', 'retrying')));
      expect(failed.last, {
        'status': 'failed',
        'error': isA<String>(),
        'errors': [containsPair('code', 'unknown_component')],
      });
    });

    test('a generation that never validates fails with its attempts', () {
      for (final version in A2uiRecording.runtimeVersions) {
        final statuses = statusesOf(
          A2uiRecording.load(version, 'failed_render').events,
        );

        expect(statuses.first, {'status': 'building'}, reason: version);
        expect(statuses.last, {
          'status': 'failed',
          'error': 'Failed to generate valid A2UI after 3 attempt(s)',
          'attempts': hasLength(3),
          'maxAttempts': 3,
        }, reason: version);
      }
    });

    test('a connect replays the history, with a MESSAGES_SNAPSHOT from '
        '1.91.0 on', () {
      List<BaseEvent> connect(String version) =>
          A2uiRecording.load(version, 'history_snapshot').exchanges.last.events;

      expect(connect('1.79.0').whereType<MessagesSnapshotEvent>(), isEmpty);
      final [empty, history] = connect('1.91.0')
          .whereType<MessagesSnapshotEvent>()
          .toList();
      expect(empty.messages, isEmpty);
      expect(history.messages.whereType<ActivityMessage>().map((m) => m.id), [
        'a2ui-surface-run-1-render',
        'a2ui-surface-run-2-track_order',
      ]);
    });

    test('a tool result may hold its operations as a JSON string', () {
      final contents = [
        for (final event in A2uiRecording.load(
          '1.79.0',
          'tool_result',
        ).events.whereType<ToolCallResultEvent>())
          jsonDecode(event.content),
      ];

      expect(
        contents.first,
        containsPair('a2ui_operations', isA<List<Object?>>()),
      );
      expect(
        jsonDecode(contents.last as String),
        containsPair('a2ui_operations', isA<List<Object?>>()),
      );
    });
  });
}
