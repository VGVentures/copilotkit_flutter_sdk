import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/a2ui_wire_replay.dart';

/// What the widgets showed after an `ACTIVITY_SNAPSHOT` reached them.
typedef _Frame = ({
  Map<String, A2uiSurfaceStatus> statuses,
  List<String?> texts,
});

/// What a replay of a recorded fixture left behind.
typedef _Replayed = ({
  WidgetTester tester,
  A2uiWireReplay replay,
  CopilotAgent agent,
  A2uiSurfaceRegistry registry,
  List<A2uiSurfaceError> errors,
  List<_Frame> frames,
  Map<String, Object?> surfacesBeforeLastRun,
});

void main() {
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
  final runtimeUrl = Uri.parse('http://runtime.test/api/copilotkit');

  Widget app(CopilotKitClient client) => CopilotKit.value(
    client: client,
    child: MaterialApp(
      home: Scaffold(
        body: CopilotA2ui(
          protocol: A2uiProtocol.v0_9,
          child: CopilotAgentScope(
            agentId: 'default',
            child: AgentStateBuilder<List<ActivityMessage>>(
              selector: (state) =>
                  state.messages.whereType<ActivityMessage>().toList(),
              builder: (context, activities) => ListView(
                children: [
                  for (final activity in activities)
                    ActivityWidget(activity: activity),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<String?> textsOf(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(find.byType(Text))) text.data,
  ];

  /// The forwarded props of a run, without the action's timestamp, which
  /// is the time of the tap.
  Map<String, Object?> propsOf(Map<String, Object?> body) {
    final props = {...body['forwardedProps']! as Map<String, Object?>};
    if (props['a2uiAction'] case {
      'userAction': final Map<String, Object?> action,
    }) {
      props['a2uiAction'] = {
        'userAction': {...action}..remove('timestamp'),
      };
    }
    return props;
  }

  List<String> messagesOf(Map<String, Object?> body) => [
    for (final message in body['messages']! as List<Object?>)
      if (message case {'role': final String role, 'id': final String id})
        '$role:$id',
  ];

  /// Drives the client through every exchange of [replay]: a run that adds
  /// a user message sends it with `runAgent`, a run that carries an action
  /// taps the button that emits it, and a connect opens the thread again in
  /// a new client, as an app does on its next launch.
  Future<_Replayed> drive(WidgetTester tester, A2uiWireReplay replay) async {
    final clientErrors = <Object>[];
    final errors = <A2uiSurfaceError>[];
    final frames = <_Frame>[];
    var surfacesBeforeLastRun = <String, Object?>{};
    late CopilotAgent agent;
    late A2uiSurfaceRegistry registry;
    addTearDown(replay.close);

    CopilotKitClient newClient() {
      final client = CopilotKitClient(
        runtimeUrl: runtimeUrl,
        onError: (error, _) => clientErrors.add(error),
      );
      addTearDown(client.close);
      return client;
    }

    Future<void> open(CopilotKitClient client, {String? threadId}) async {
      agent = client.agent('default', threadId: threadId);
      await tester.pumpWidget(app(client));
      registry = tester
          .widget<A2uiSurfaceRegistryScope>(
            find.byType(A2uiSurfaceRegistryScope),
          )
          .registries
          .registryFor(agent);
      registry.errors.listen(errors.add);
    }

    void onEvent(Map<String, Object?> event) {
      if (event['type'] != 'ACTIVITY_SNAPSHOT') return;
      frames.add((statuses: registry.statuses, texts: textsOf(tester)));
    }

    await replay.run(tester, () async {
      final client = newClient();
      await open(client);
      for (final exchange in replay.exchanges) {
        final body = exchange.body;
        surfacesBeforeLastRun = {
          for (final MapEntry(:key, :value) in registry.surfaces.entries)
            key: value.surface,
        };
        if (exchange.route == 'connect') {
          await open(newClient(), threadId: body['threadId']! as String);
        } else if (propsOf(body).containsKey('a2uiAction')) {
          await tester.tap(find.text('Refresh'));
        } else {
          final last = (body['messages']! as List<Object?>).last;
          final {'id': id, 'content': content} = last! as Map<String, Object?>;
          // The run's end shows in the agent's state, checked below.
          // ignore: unawaited_futures
          client.runAgent(
            'default',
            message: UserMessage(
              id: id! as String,
              content: content! as String,
            ),
          );
        }
        await replay.serve(tester, onEvent: onEvent);
        expect(agent.state.isRunning, isFalse);
      }
    });

    expect(replay.unexpected, isEmpty);
    expect(replay.requests, hasLength(replay.exchanges.length));
    expect(clientErrors, isEmpty);
    expect(agent.state.error, isNull);
    return (
      tester: tester,
      replay: replay,
      agent: agent,
      registry: registry,
      errors: errors,
      frames: frames,
      surfacesBeforeLastRun: surfacesBeforeLastRun,
    );
  }

  final expectations = <String, void Function(_Replayed, String version)>{
    'progressive_data': (replayed, _) {
      final cards = [
        for (final frame in replayed.frames)
          if (frame.texts.contains('Picks'))
            frame.texts.where((text) => text != 'Picks').toList(),
      ];
      expect(cards, contains(equals(['Lamp'])));
      expect(cards.last, ['Lamp', 'Mug', 'Plant']);
      expect(replayed.registry.statuses, {
        'picks': const A2uiSurfaceReady(messageId: 'a2ui-surface-run-1-render'),
      });
      expect(replayed.errors, isEmpty);
    },
    'action_round_trip': (replayed, _) {
      expect(propsOf(replayed.replay.requests.last), {
        'a2uiCatalogAvailable': true,
        'a2uiAction': {
          'userAction': {
            'name': 'refresh_item',
            'surfaceId': 'items',
            'sourceComponentId': 'refresh-2',
            'context': {
              'itemIndex': 2,
              'pinnedIds': ['a', 'b'],
              'filterMax': 30,
            },
          },
        },
      });
      expect(
        replayed.registry.surfaces['items']!.surface,
        same(replayed.surfacesBeforeLastRun['items']),
      );
      expect(find.text('Fern'), findsOneWidget);
      expect(find.text('Plant'), findsNothing);
      expect(replayed.registry.actionStatuses, isEmpty);
      expect(replayed.errors, isEmpty);
    },
    'update_turn': (replayed, _) {
      final entry = replayed.registry.surfaces['order']!;
      expect(entry.ownerMessageId, 'a2ui-surface-run-1-render');
      expect(entry.lastUpdatedMessageId, 'a2ui-surface-run-2-render');
      expect(entry.surface, same(replayed.surfacesBeforeLastRun['order']));
      expect(find.text('Shipped'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Packing'), findsNothing);
      expect(replayed.errors, isEmpty);
    },
    'retry_then_success': (replayed, _) {
      const id = 'a2ui-surface-run-1-generate';
      expect(
        replayed.frames.map((frame) => frame.statuses[id]),
        contains(isA<A2uiSurfaceRetrying>()),
      );
      expect(replayed.registry.statuses, {
        'picks': const A2uiSurfaceReady(messageId: id),
      });
      expect(textsOf(replayed.tester), ['Picks', 'Lamp', 'Mug', 'Plant']);
      expect(replayed.errors, isEmpty);
    },
    'failed_render': (replayed, _) {
      const id = 'a2ui-surface-run-1-generate';
      expect(
        replayed.frames.map((frame) => frame.statuses[id]),
        contains(isA<A2uiSurfaceRetrying>()),
      );
      expect(replayed.registry.surfaces, isEmpty);
      expect(replayed.registry.statuses, {
        id: const A2uiSurfaceFailed(
          messageId: id,
          error: 'Failed to generate valid A2UI after 3 attempt(s)',
        ),
      });
      expect(replayed.errors, isEmpty);
    },
    'invalid_render': (replayed, version) {
      expect(replayed.registry.surfaces, isEmpty);
      expect(find.byType(A2uiSurface), findsNothing);
      if (version == '1.79.0') {
        // The 0.0.10 middleware checks no catalog it wasn't configured with,
        // so the unknown component reaches the client, which rejects it.
        expect(
          replayed.registry.statuses['picks'],
          isA<A2uiSurfaceRejected>().having(
            (status) => status.messageId,
            'messageId',
            'a2ui-surface-run-1-render',
          ),
        );
        expect(replayed.errors.single.surfaceId, 'picks');
      } else {
        expect(
          replayed.registry.statuses['a2ui-surface-run-1-render'],
          isA<A2uiSurfaceFailed>().having(
            (status) => status.errors.single.code,
            'code',
            'unknown_component',
          ),
        );
        expect(replayed.errors, isEmpty);
      }
    },
    'delete_surface': (replayed, _) {
      expect(
        replayed.frames.map((frame) => frame.texts),
        contains(equals(['Free shipping this week'])),
      );
      expect(replayed.registry.surfaces, isEmpty);
      expect(find.text('Free shipping this week'), findsNothing);
      expect(replayed.errors, isEmpty);
    },
    'history_snapshot': (replayed, _) {
      expect(
        replayed.agent.state.messages.whereType<ActivityMessage>().length,
        2,
      );
      expect(
        replayed.registry.surfaces['order']!.ownerMessageId,
        'a2ui-surface-run-1-render',
      );
      expect(textsOf(replayed.tester), ['Order 42', 'Shipped']);
      expect(replayed.errors, isEmpty);
    },
    'tool_result': (replayed, _) {
      expect(replayed.registry.surfaces.keys, ['order', 'receipt']);
      expect(find.text('Packing'), findsOneWidget);
      expect(find.text(r'$36.00'), findsOneWidget);
      expect(replayed.errors, isEmpty);
    },
  };

  group('recorded A2UI fixtures', () {
    test('cover every case for every runtime version', () {
      for (final version in A2uiWireReplay.runtimeVersions) {
        expect(A2uiWireReplay.namesOf(version), cases, reason: version);
      }
      expect(expectations.keys, unorderedEquals(cases));
    });

    for (final version in A2uiWireReplay.runtimeVersions) {
      group(version, () {
        for (final name in cases) {
          testWidgets('$name replays through the client, the registry and '
              'the surfaces', (tester) async {
            final replay = A2uiWireReplay.load(version, name);

            final replayed = await drive(tester, replay);

            for (final (index, exchange) in replay.exchanges.indexed) {
              final sent = replay.requests[index];
              if (exchange.route == 'connect') {
                expect(sent['threadId'], exchange.body['threadId']);
              }
              expect(propsOf(sent), propsOf(exchange.body), reason: '$index');
              expect(
                messagesOf(sent),
                messagesOf(exchange.body),
                reason: 'request ${index + 1}',
              );
            }
            expectations[name]!(replayed, version);
          });
        }
      });
    }
  });
}
