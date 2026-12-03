import 'dart:async';

import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/a2ui_fixtures.dart';

class _MockCopilotKitClient extends Mock implements CopilotKitClient;

class _MockCopilotAgent extends Mock implements CopilotAgent;

void main() {
  group(A2uiActionDispatcher, () {
    late CopilotKitClient owner;
    late CopilotAgent agent;
    late _MockCopilotKitClient client;
    late A2uiActionDispatcher dispatcher;

    final action = A2uiUserAction(
      name: 'refresh_item',
      timestamp: DateTime.utc(2026, 11, 30, 12),
      surfaceId: 'items',
      sourceComponentId: 'refresh-2',
      context: const {'itemIndex': 2},
    );

    void stubRunAgent(Future<bool> Function() answer) => when(
      () =>
          client.runAgent(any(), forwardedProps: any(named: 'forwardedProps')),
    ).thenAnswer((_) => answer());

    Map<String, Object?> sentProps() =>
        verify(
              () => client.runAgent(
                'default',
                forwardedProps: captureAny(named: 'forwardedProps'),
              ),
            ).captured.single
            as Map<String, Object?>;

    setUp(() {
      owner = CopilotKitClient(
        runtimeUrl: Uri.parse('http://runtime.test'),
        onError: (_, _) {},
      );
      agent = owner.agent('default');
      client = _MockCopilotKitClient();
      dispatcher = A2uiActionDispatcher(client: client);
    });

    tearDown(() => owner.close());

    test('runs the agent with the action as forwarded props and no '
        'message', () async {
      stubRunAgent(() async => true);

      expect(await dispatcher(agent, action), isNull);

      expect(sentProps(), {
        'a2uiAction': {
          'userAction': {
            'name': 'refresh_item',
            'surfaceId': 'items',
            'sourceComponentId': 'refresh-2',
            'timestamp': '2026-11-30T12:00:00.000Z',
            'context': {'itemIndex': 2},
          },
        },
      });
      verifyNever(
        () => client.runAgent(
          any(),
          message: any(named: 'message'),
          forwardedProps: any(named: 'forwardedProps'),
        ),
      );
    });

    test('reports a turn that ended with an error as failed', () async {
      final error = Exception('boom');
      final failing = _MockCopilotAgent();
      when(() => failing.state).thenReturn(
        CopilotAgentState(agentId: 'default', threadId: 't', error: error),
      );
      stubRunAgent(() async => true);

      expect(
        await dispatcher(failing, action),
        A2uiActionFailed(action: action, error: error),
      );
    });

    test(
      'reports an action the agent was too busy to take as dropped',
      () async {
        stubRunAgent(() async => false);

        expect(
          await dispatcher(agent, action),
          A2uiActionDropped(action: action),
        );
      },
    );

    group('wire contract', () {
      Widget app(A2uiSurfaceRegistries registries, String surfaceId) =>
          MaterialApp(
            home: Scaffold(
              body: A2uiSurfaceRegistryScope(
                registries: registries,
                child: A2uiSurfaceView(surfaceId: surfaceId, agent: agent),
              ),
            ),
          );

      Map<String, Object?> withoutTimestamp(Map<String, Object?> props) {
        final action = props['a2uiAction']! as Map<String, Object?>;
        final userAction = action['userAction']! as Map<String, Object?>;
        return {
          'a2uiAction': {
            'userAction': {...userAction}..remove('timestamp'),
          },
        };
      }

      for (final generation in ['0_0_10', '0_0_16']) {
        testWidgets('a tap sends the forwarded props of the $generation round '
            'trip, and its update changes the surface in place', (
          tester,
        ) async {
          final name = 'a2ui_action_round_trip_$generation';
          final turn = Completer<bool>();
          stubRunAgent(() => turn.future);
          final registries = A2uiSurfaceRegistries(
            catalogs: A2uiActivityRenderer.basicCatalogs,
            dispatcher: dispatcher,
          );
          addTearDown(registries.close);
          final conversations = loadA2uiConversations(name);
          final beforeAction = conversations.where(
            (messages) => messages.every((m) => m.id != 'a2ui-surface-call-2'),
          );
          await tester.pumpWidget(app(registries, 'items'));
          for (final messages in beforeAction) {
            agent.setMessages(messages);
            await tester.pump();
          }
          final registry = registries.registryFor(agent);
          final surface = registry.surfaces['items']!.surface;
          expect(find.text('Plant'), findsOneWidget);

          await tester.tap(find.text('Refresh'));
          await tester.pump();

          final sent = sentProps();
          final expected = loadA2uiForwardedProps(name)[1];
          expect(withoutTimestamp(sent), withoutTimestamp(expected));
          final userAction =
              (sent['a2uiAction']! as Map<String, Object?>)['userAction']!
                  as Map<String, Object?>;
          expect(
            DateTime.parse(userAction['timestamp']! as String).isUtc,
            isTrue,
          );
          expect(registry.actionStatuses['items'], isA<A2uiActionPending>());
          expect(find.text('Sending…'), findsOneWidget);

          for (final messages in conversations.skip(beforeAction.length)) {
            agent.setMessages(messages);
            await tester.pump();
          }
          turn.complete(true);
          await tester.pump();

          expect(registry.surfaces['items']!.surface, same(surface));
          expect(find.text('Fern'), findsOneWidget);
          expect(find.text('Plant'), findsNothing);
          expect(registry.actionStatuses, isEmpty);
          expect(find.text('Sending…'), findsNothing);
        });
      }

      testWidgets('a v1.0 surface, which binds with @path, sends the same '
          'action shape', (tester) async {
        stubRunAgent(() async => true);
        final registries = A2uiSurfaceRegistries(
          catalogs: A2uiActivityRenderer.basicCatalogs,
          dispatcher: dispatcher,
        );
        addTearDown(registries.close);
        await tester.pumpWidget(app(registries, 'form'));
        agent.setMessages([
          const ActivityMessage(
            id: 'a2ui-surface-call-1',
            activityType: 'a2ui-surface',
            content: {
              'a2ui_operations': [
                {
                  'version': '1.0',
                  'createSurface': {
                    'surfaceId': 'form',
                    'catalogId': 'https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json',
                  },
                },
                {
                  'version': '1.0',
                  'updateComponents': {
                    'surfaceId': 'form',
                    'components': [
                      {
                        'id': 'root',
                        'component': 'Button',
                        'child': 'label',
                        'action': {
                          'event': {
                            'name': 'submit',
                            'context': {
                              'max': {'@path': '/filter/max'},
                            },
                          },
                        },
                      },
                      {'id': 'label', 'component': 'Text', 'text': 'Submit'},
                    ],
                  },
                },
                {
                  'version': '1.0',
                  'updateDataModel': {
                    'surfaceId': 'form',
                    'value': {
                      'filter': {'max': 30},
                    },
                  },
                },
              ],
            },
          ),
        ]);
        await tester.pump();

        await tester.tap(find.text('Submit'));
        await tester.pump();

        expect(withoutTimestamp(sentProps()), {
          'a2uiAction': {
            'userAction': {
              'name': 'submit',
              'surfaceId': 'form',
              'sourceComponentId': 'root',
              'context': {'max': 30},
            },
          },
        });
      });
    });
  });
}
