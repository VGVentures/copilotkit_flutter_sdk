import 'dart:async';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/a2ui_fixtures.dart';

/// What a surface shows and where it sits, to compare registries.
Map<String, Object?> _summary(A2uiSurfaceEntry entry) => {
  'owner': entry.ownerMessageId,
  'lastUpdated': entry.lastUpdatedMessageId,
  'isSuperseded': entry.isSuperseded,
  'catalog': entry.surface.defaultCatalog?.id,
  'data': entry.surface.dataModel.get('/'),
  'components': entry.surface.componentsModel.keys.toList(),
};

class _MockCopilotAgent extends Mock implements CopilotAgent;

class _MockA2uiActionDispatcher extends Mock implements A2uiActionDispatcher;

ActivityMessage _activity(String id, List<Map<String, Object?>> operations) =>
    ActivityMessage(
      id: id,
      activityType: 'a2ui-surface',
      content: {'a2ui_operations': operations},
    );

void main() {
  group(A2uiSurfaceRegistry, () {
    late CopilotKitClient client;
    late CopilotAgent agent;
    late A2uiSurfaceRegistry registry;
    late List<A2uiSurfaceError> errors;

    A2uiSurfaceRegistry open() {
      final opened = A2uiSurfaceRegistry(
        agent: agent,
        catalogs: A2uiActivityRenderer.basicCatalogs,
      );
      opened.errors.listen(errors.add);
      return opened;
    }

    Future<void> replay(List<List<Message>> conversations) async {
      for (final messages in conversations) {
        agent.setMessages(messages);
        await pumpEventQueue();
      }
    }

    setUp(() {
      client = CopilotKitClient(
        runtimeUrl: Uri.parse('http://runtime.test'),
        onError: (_, _) {},
      );
      agent = client.agent('default');
      errors = [];
      registry = open();
    });

    tearDown(() async {
      await registry.close();
      await client.close();
    });

    test('has no surfaces before any activity', () {
      expect(registry.surfaces, isEmpty);
    });

    test('replays cumulative snapshots that repeat createSurface onto one '
        'surface', () async {
      final conversations = loadA2uiConversations('activity_snapshots');
      await replay(conversations.take(3).toList());
      final painted = registry.surfaces['weather']!.surface;

      await replay(conversations.skip(3).toList());

      final entry = registry.surfaces.values.single;
      expect(entry.surface, same(painted));
      expect(entry.surface.dataModel.get('/city'), 'Lima');
      expect(entry.ownerMessageId, 'a2ui-surface-call-1');
      expect(entry.lastUpdatedMessageId, 'a2ui-surface-call-1');
      expect(errors, isEmpty);
    });

    test('creates nothing for an activity that is still building', () async {
      await replay(
        loadA2uiConversations('activity_snapshots').take(2).toList(),
      );

      expect(registry.surfaces, isEmpty);
    });

    test('renders v1.0 surfaces with the v1.0 basic catalog', () async {
      await replay(loadA2uiConversations('a2ui_v1_surface'));

      final surface = registry.surfaces['weather']!.surface;
      expect(surface.defaultCatalog?.id, BasicCatalog.v1_0Id);
      expect(surface.dataModel.get('/city'), 'Lima');
    });

    test('keeps each surface of a tool result with the activity that created '
        'it', () async {
      await replay(loadA2uiConversations('a2ui_tool_result'));

      expect(registry.surfaces.keys, ['lima', 'cusco']);
      expect(
        registry.surfaces['lima']!.ownerMessageId,
        'a2ui-surface-lima-call-2',
      );
      expect(
        registry.surfaces['cusco']!.ownerMessageId,
        'a2ui-surface-cusco-call-2',
      );
      expect(registry.surfaces.values.map((e) => e.isSuperseded), [
        false,
        false,
      ]);
      expect(errors, isEmpty);
    });

    test('updates a surface in place from an update-only activity of a later '
        'turn', () async {
      final conversations = loadA2uiConversations('a2ui_update_turn');
      final secondTurn = conversations.indexWhere(
        (messages) => messages.whereType<UserMessage>().length == 2,
      );
      await replay(conversations.take(secondTurn).toList());
      final created = registry.surfaces['cities']!.surface;

      await replay(conversations.skip(secondTurn).toList());

      final entry = registry.surfaces['cities']!;
      expect(entry.surface, same(created));
      expect(entry.surface.dataModel.get('/items/1/name'), 'Arequipa');
      expect(entry.surface.dataModel.get('/items/0/name'), 'Lima');
      expect(entry.ownerMessageId, 'a2ui-surface-call-1');
      expect(entry.lastUpdatedMessageId, 'a2ui-surface-call-2');
      expect(entry.isSuperseded, isFalse);
      expect(errors, isEmpty);
    });

    test('rebuilds from a MESSAGES_SNAPSHOT the surfaces the live stream '
        'built', () async {
      await replay(loadA2uiConversations('a2ui_update_turn'));
      final live = registry.surfaces.map((id, e) => MapEntry(id, _summary(e)));
      final liveSurface = registry.surfaces['cities']!.surface;

      agent.setMessages(const []);
      await pumpEventQueue();
      expect(registry.surfaces, isEmpty);
      expect(liveSurface.isDisposed, isTrue);
      await replay(loadA2uiConversations('a2ui_history_snapshot'));

      expect(registry.surfaces.map((id, e) => MapEntry(id, _summary(e))), live);
      expect(errors, isEmpty);
    });

    test('builds the same surfaces from history alone', () async {
      await replay(loadA2uiConversations('a2ui_update_turn'));
      final live = registry.surfaces.map((id, e) => MapEntry(id, _summary(e)));
      final otherClient = CopilotKitClient(
        runtimeUrl: Uri.parse('http://runtime.test'),
      );
      addTearDown(otherClient.close);
      final other = otherClient.agent('default')
        ..setMessages(loadA2uiConversations('a2ui_history_snapshot').last);

      final rebuilt = A2uiSurfaceRegistry(
        agent: other,
        catalogs: A2uiActivityRenderer.basicCatalogs,
      );
      addTearDown(rebuilt.close);

      expect(rebuilt.surfaces.map((id, e) => MapEntry(id, _summary(e))), live);
    });

    test('keeps the surfaces when history holds the same activities', () async {
      await replay(loadA2uiConversations('a2ui_update_turn'));
      final surface = registry.surfaces['cities']!.surface;

      await replay(loadA2uiConversations('a2ui_history_snapshot'));

      expect(registry.surfaces['cities']!.surface, same(surface));
      expect(surface.dataModel.get('/items/1/name'), 'Arequipa');
    });

    test('rebuilds when an activity it applied changes place', () async {
      final weather = loadA2uiActivities('activity_snapshots').last;
      final [lima, cusco] = loadA2uiActivities('a2ui_tool_result');
      agent.setMessages([weather, lima, cusco]);
      await pumpEventQueue();
      final first = registry.surfaces['weather']!.surface;

      agent.setMessages([lima, weather, cusco]);
      await pumpEventQueue();

      expect(registry.surfaces.keys, ['lima', 'weather', 'cusco']);
      expect(registry.surfaces['weather']!.surface, isNot(same(first)));
    });

    test('removes a surface on a deleteSurface in a later activity', () async {
      final conversations = loadA2uiConversations('a2ui_delete_surface');
      await replay(conversations.take(2).toList());
      final surface = registry.surfaces['weather']!.surface;

      await replay(conversations.skip(2).toList());

      expect(registry.surfaces, isEmpty);
      expect(surface.isDisposed, isTrue);
      expect(errors, isEmpty);
    });

    test(
      'starts empty on another thread and disposes the old surfaces',
      () async {
        await replay(loadA2uiConversations('activity_snapshots'));
        final surface = registry.surfaces['weather']!.surface;

        await client.switchAgentThread('default', 'thread-2');
        await pumpEventQueue();

        expect(agent.state.threadId, 'thread-2');
        expect(registry.surfaces, isEmpty);
        expect(surface.isDisposed, isTrue);
      },
    );

    test('applies a delta that changes an earlier operation to the same '
        'surface', () async {
      final conversations = loadA2uiConversations('activity_delta_merge');
      await replay(conversations.take(2).toList());
      final surface = registry.surfaces['weather']!.surface;
      // The delta itself is applied by the agent: replay its result.
      agent.setMessages([
        conversations[1].first,
        _activity('a2ui-surface-call-1', [
          {
            'version': 'v0.9',
            'createSurface': {
              'surfaceId': 'weather',
              'catalogId': A2uiOperations.legacyBasicCatalogId,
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
        ]),
      ]);
      await pumpEventQueue();

      expect(registry.surfaces['weather']!.surface, same(surface));
      expect(surface.dataModel.get('/city'), 'Cusco');
      expect(surface.dataModel.get('/unit'), 'celsius');
      expect(errors, isEmpty);
    });

    test('skips a surface whose operations only changed key order', () async {
      final [lima, cusco] = loadA2uiActivities('a2ui_tool_result');
      List<Map<String, Object?>> operationsOf(ActivityMessage activity) => [
        for (final operation
            in activity.content['a2ui_operations']! as List<Object?>)
          operation! as Map<String, Object?>,
      ];
      agent.setMessages([
        _activity('both', [...operationsOf(lima), ...operationsOf(cusco)]),
      ]);
      await pumpEventQueue();
      final limaSurface = registry.surfaces['lima']!.surface;
      final cuscoSurface = registry.surfaces['cusco']!.surface;
      limaSurface.dataModel.set('/city', 'Lima, edited');

      agent.setMessages([
        _activity('both', [
          for (final operation in operationsOf(lima))
            Map.fromEntries(operation.entries.toList().reversed),
          ...operationsOf(cusco).take(2),
          const {
            'version': 'v0.9',
            'updateDataModel': {
              'surfaceId': 'cusco',
              'path': '/',
              'value': {'city': 'Cusco, again'},
            },
          },
        ]),
      ]);
      await pumpEventQueue();

      expect(registry.surfaces['lima']!.surface, same(limaSurface));
      expect(limaSurface.dataModel.get('/city'), 'Lima, edited');
      expect(registry.surfaces['cusco']!.surface, same(cuscoSurface));
      expect(cuscoSurface.dataModel.get('/city'), 'Cusco, again');
    });

    test('reports a createSurface with another catalog and keeps the '
        'surface', () async {
      final weather = loadA2uiActivities('activity_snapshots').last;
      agent.setMessages([weather]);
      await pumpEventQueue();
      final surface = registry.surfaces['weather']!.surface;

      agent.setMessages([
        weather,
        _activity('a2ui-surface-call-9', [
          {
            'version': '1.0',
            'createSurface': {
              'surfaceId': 'weather',
              'catalogId': BasicCatalog.v1_0Id,
            },
          },
        ]),
      ]);
      await pumpEventQueue();

      expect(registry.surfaces['weather']!.surface, same(surface));
      expect(errors.single.error, isA<A2uiIntegrityError>());
      expect(errors.single.surfaceId, 'weather');
      expect(errors.single.messageId, 'a2ui-surface-call-9');
    });

    test('reports a rejected surface, applies the others, and retries it on '
        'the next snapshot', () async {
      final [lima, _] = loadA2uiActivities('a2ui_tool_result');
      final limaOperations = [
        for (final operation
            in lima.content['a2ui_operations']! as List<Object?>)
          operation! as Map<String, Object?>,
      ];
      const unknown = {
        'version': 'v0.9',
        'createSurface': {'surfaceId': 'other', 'catalogId': 'unknown'},
      };
      agent.setMessages([
        _activity('mixed', [...limaOperations, unknown]),
      ]);
      await pumpEventQueue();

      expect(registry.surfaces.keys, ['lima']);
      expect(errors.single.error, isA<A2uiCatalogError>());
      expect(errors.single.surfaceId, 'other');

      agent.setMessages([
        _activity('mixed', [
          ...limaOperations,
          {
            'version': 'v0.9',
            'createSurface': {
              'surfaceId': 'other',
              'catalogId': BasicCatalog.v0_9Id,
            },
          },
        ]),
      ]);
      await pumpEventQueue();

      expect(registry.surfaces.keys, ['lima', 'other']);
      expect(errors, hasLength(1));
    });

    test(
      'passes the errors of the activities it starts with to onError',
      () async {
        final reported = <A2uiSurfaceError>[];
        agent.setMessages([
          _activity('broken', [
            {'version': 'v0.9'},
          ]),
        ]);

        final other = A2uiSurfaceRegistry(
          agent: agent,
          catalogs: A2uiActivityRenderer.basicCatalogs,
          onError: reported.add,
        );
        addTearDown(other.close);

        expect(reported.single.messageId, 'broken');
      },
    );

    test('reports operations that name no surface', () async {
      agent.setMessages([
        _activity('broken', [
          {'version': 'v0.9'},
        ]),
      ]);
      await pumpEventQueue();

      expect(errors.single.surfaceId, isNull);
      expect(errors.single.messageId, 'broken');
      expect(registry.surfaces, isEmpty);
    });

    test('marks a surface superseded when another changes in a later '
        'turn', () async {
      final weather = loadA2uiActivities('activity_snapshots').last;
      final [lima, _] = loadA2uiActivities('a2ui_tool_result');
      agent.setMessages([
        const UserMessage(id: 'user-1', content: 'Weather?'),
        weather,
        const UserMessage(id: 'user-2', content: 'Lima?'),
        lima,
      ]);
      await pumpEventQueue();

      expect(registry.surfaces['weather']!.isSuperseded, isTrue);
      expect(registry.surfaces['lima']!.isSuperseded, isFalse);
    });

    test('emits the surfaces only when they change', () async {
      final emitted = <Map<String, A2uiSurfaceEntry>>[];
      registry.stream.listen(emitted.add);
      final weather = loadA2uiActivities('activity_snapshots').last;

      agent.setMessages([weather]);
      await pumpEventQueue();
      agent.setMessages([
        weather,
        const UserMessage(id: 'user-1', content: 'Thanks'),
      ]);
      await pumpEventQueue();

      expect(emitted, hasLength(1));
      expect(emitted.single.keys, ['weather']);
    });

    group('statuses', () {
      Future<List<Map<String, A2uiSurfaceStatus>>> statusesOf(
        String fixture,
      ) async {
        final seen = <Map<String, A2uiSurfaceStatus>>[];
        final subscription = registry.statusChanges.listen(seen.add);
        await replay(loadA2uiConversations(fixture));
        await subscription.cancel();
        return seen;
      }

      test('are empty before any activity', () {
        expect(registry.statuses, isEmpty);
        expect(registry.idsShownAt('a2ui-surface-call-1'), isEmpty);
      });

      test('move a building activity onto its surface once painted', () async {
        const id = 'a2ui-surface-call-1';

        final seen = await statusesOf('a2ui_building_painted');

        expect(seen, [
          {id: const A2uiSurfaceBuilding(messageId: id)},
          {id: const A2uiSurfaceBuilding(messageId: id, progressTokens: 20)},
          {'greeting': const A2uiSurfaceReady(messageId: id)},
        ]);
        expect(registry.idsShownAt(id), ['greeting']);
        expect(errors, isEmpty);
      });

      test('map a retrying activity, then its painted surface', () async {
        const id = 'a2ui-surface-call-outer';

        final seen = await statusesOf('a2ui_retrying_painted');

        expect(seen, [
          {id: const A2uiSurfaceBuilding(messageId: id)},
          {
            id: const A2uiSurfaceRetrying(
              messageId: id,
              attempt: 2,
              maxAttempts: 3,
              errors: [
                A2uiIssue(
                  code: 'unknown_component',
                  path: 'components[0].component',
                  message:
                      'Unknown component "Carousel"; the catalog has no '
                      'such component.',
                ),
              ],
            ),
          },
          {'greeting': const A2uiSurfaceReady(messageId: id)},
        ]);
      });

      test('keep failed activities under their message ids', () async {
        await replay(loadA2uiConversations('a2ui_failed'));

        expect(registry.surfaces, isEmpty);
        expect(registry.statuses, {
          'a2ui-surface-call-outer': const A2uiSurfaceFailed(
            messageId: 'a2ui-surface-call-outer',
            error: 'Could not generate a valid interface after 2 attempts.',
          ),
          'a2ui-surface-call-2': const A2uiSurfaceFailed(
            messageId: 'a2ui-surface-call-2',
            error: 'Invalid A2UI components: No component has the id "root".',
            errors: [
              A2uiIssue(
                code: 'no_root',
                path: 'components',
                message: 'No component has the id "root".',
              ),
            ],
          ),
        });
        expect(registry.idsShownAt('a2ui-surface-call-2'), [
          'a2ui-surface-call-2',
        ]);
        expect(errors, isEmpty);
      });

      test('keep the last good tree, stale, when a later snapshot fails '
          'validation', () async {
        final conversations = loadA2uiConversations('a2ui_invalid_after_good');
        final turn = conversations.indexWhere(
          (messages) => messages.whereType<UserMessage>().length == 3,
        );
        await replay(conversations.take(turn).toList());
        await pumpEventQueue();

        final entry = registry.surfaces['cities']!;
        expect(entry.surface.componentsModel.get('root')?.type, 'Column');
        expect(
          registry.statuses['cities'],
          const A2uiSurfaceReady(
            messageId: 'a2ui-surface-call-2',
            isStale: true,
          ),
        );
        expect(errors.single.messageId, 'a2ui-surface-call-2');
        expect(errors.single.surfaceId, 'cities');
        expect(registry.idsShownAt('a2ui-surface-call-2'), isEmpty);

        await replay(conversations.skip(turn).toList());

        expect(registry.surfaces['cities']!.surface, same(entry.surface));
        expect(entry.surface.dataModel.get('/items/1/name'), 'Arequipa');
        expect(
          registry.statuses['cities'],
          const A2uiSurfaceReady(messageId: 'a2ui-surface-call-3'),
        );
        expect(errors, hasLength(1));
      });

      test('reject a surface of an unknown catalog with one error', () async {
        await replay(loadA2uiConversations('a2ui_unknown_catalog'));
        await pumpEventQueue();

        expect(registry.surfaces, isEmpty);
        expect(
          registry.statuses['trip'],
          isA<A2uiSurfaceRejected>()
              .having((s) => s.messageId, 'messageId', 'a2ui-surface-call-1')
              .having((s) => s.cause, 'cause', isA<A2uiCatalogError>()),
        );
        expect(registry.idsShownAt('a2ui-surface-call-1'), ['trip']);
        expect(errors.single.error, isA<A2uiCatalogError>());
      });

      test('reject a new surface whose components fail, rather than show it '
          'blank', () async {
        agent.setMessages([
          _activity('a2ui-surface-run-1-render', const [
            {
              'version': 'v0.9',
              'createSurface': {
                'surfaceId': 'picks',
                'catalogId':
                    'https://a2ui.org/specification/v0_9/basic_catalog.json',
              },
            },
            {
              'version': 'v0.9',
              'updateComponents': {
                'surfaceId': 'picks',
                'components': [
                  {'id': 'root', 'component': 'Carousel'},
                ],
              },
            },
          ]),
        ]);
        await pumpEventQueue();

        expect(registry.surfaces, isEmpty);
        expect(
          registry.statuses['picks'],
          isA<A2uiSurfaceRejected>().having(
            (s) => s.messageId,
            'messageId',
            'a2ui-surface-run-1-render',
          ),
        );
        expect(registry.idsShownAt('a2ui-surface-run-1-render'), ['picks']);
        expect(errors.single.surfaceId, 'picks');
      });

      test('mark a painted surface stale when its activity goes back to a '
          'status, and ready when it paints again', () async {
        final painted = loadA2uiActivities('a2ui_building_painted').last;
        agent.setMessages([painted]);
        await pumpEventQueue();

        agent.setMessages([
          ActivityMessage(
            id: painted.id,
            activityType: 'a2ui-surface',
            content: const {'status': 'failed', 'error': 'Bad data.'},
          ),
        ]);
        await pumpEventQueue();

        expect(registry.surfaces.keys, ['greeting']);
        expect(registry.statuses, {
          'greeting': A2uiSurfaceReady(messageId: painted.id, isStale: true),
        });

        agent.setMessages([painted]);
        await pumpEventQueue();

        expect(registry.statuses, {
          'greeting': A2uiSurfaceReady(messageId: painted.id),
        });
      });

      test('key a rejection of operations that name no surface by message '
          'id', () async {
        agent.setMessages([
          _activity('broken', [
            {'version': 'v0.9'},
          ]),
        ]);
        await pumpEventQueue();

        expect(registry.statuses['broken'], isA<A2uiSurfaceRejected>());
        expect(registry.idsShownAt('broken'), ['broken']);
      });

      test('drop the status of a deleted surface', () async {
        await replay(loadA2uiConversations('a2ui_delete_surface'));

        expect(registry.statuses, isEmpty);
      });
    });

    group('errors', () {
      test('reports an error a surface raises while it renders, once, on '
          'its own stream', () async {
        agent.setMessages([loadA2uiActivities('a2ui_building_painted').last]);
        await pumpEventQueue();
        final ofGreeting = <A2uiSurfaceError>[];
        final ofOther = <A2uiSurfaceError>[];
        registry.errorsOf('greeting').listen(ofGreeting.add);
        registry.errorsOf('other').listen(ofOther.add);
        final rendererError = A2uiRendererError(
          code: 'INVALID_ACTION',
          surfaceId: 'greeting',
          message: 'Missing action name.',
        );

        await registry.surfaces['greeting']!.surface.dispatchError(
          rendererError,
        );
        await pumpEventQueue();

        final error = ofGreeting.single;
        expect(errors, [error]);
        expect(ofOther, isEmpty);
        expect(error.messageId, isNull);
        expect(error.surfaceId, 'greeting');
        expect(error.error.code, 'INVALID_ACTION');
        expect(error.error.message, 'Missing action name.');
        expect(error.error.cause, same(rendererError));
      });

      test('reports a renderer error with an empty surface id as one of no '
          'surface', () async {
        agent.setMessages([loadA2uiActivities('a2ui_building_painted').last]);
        await pumpEventQueue();

        await registry.surfaces['greeting']!.surface.dispatchError(
          A2uiRendererError(code: 'X', surfaceId: '', message: 'Odd.'),
        );
        await pumpEventQueue();

        expect(errors.single.surfaceId, isNull);
      });
    });

    test('closes with the agent', () async {
      await replay(loadA2uiConversations('activity_snapshots'));
      final surface = registry.surfaces['weather']!.surface;

      await client.close();
      await pumpEventQueue();

      expect(registry.isClosed, isTrue);
      expect(registry.surfaces, isEmpty);
      expect(surface.isDisposed, isTrue);
    });

    test('ignores the agent once closed', () async {
      await registry.close();
      await registry.close();

      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);
      await pumpEventQueue();

      expect(registry.isClosed, isTrue);
      expect(registry.surfaces, isEmpty);
    });
  });

  group('$A2uiSurfaceRegistry actions', () {
    late _MockCopilotAgent agent;
    late StreamController<CopilotAgentState> states;
    late CopilotAgentState state;
    late _MockA2uiActionDispatcher dispatcher;
    late List<A2uiUserAction> sent;
    late Completer<A2uiActionStatus?> turn;
    late A2uiSurfaceRegistry registry;

    final button = _activity('a2ui-surface-call-1', const [
      {
        'version': 'v0.9',
        'createSurface': {
          'surfaceId': 'form',
          'catalogId': 'https://a2ui.org/specification/v0_9/basic_catalog.json',
        },
      },
      {
        'version': 'v0.9',
        'updateComponents': {
          'surfaceId': 'form',
          'components': [
            {'id': 'root', 'component': 'Text', 'text': 'Hi'},
          ],
        },
      },
    ]);
    final unknownCatalog = _activity('a2ui-surface-call-2', const [
      {
        'version': 'v0.9',
        'createSurface': {'surfaceId': 'other', 'catalogId': 'unknown'},
      },
    ]);
    const user = UserMessage(id: 'user-1', content: 'Hi');

    void emit(CopilotAgentState next) {
      state = next;
      states.add(next);
    }

    A2uiSurfaceRegistry open({
      bool reportsErrors = false,
      bool dispatches = true,
    }) => A2uiSurfaceRegistry(
      agent: agent,
      catalogs: A2uiActivityRenderer.basicCatalogs,
      dispatcher: dispatches ? dispatcher : null,
      reportsErrors: reportsErrors,
    );

    Future<void> tap({String name = 'tap'}) async {
      await registry.surfaces['form']!.surface.dispatchAction({
        'event': {'name': name},
      }, 'root');
      await pumpEventQueue();
    }

    setUpAll(() {
      registerFallbackValue(_MockCopilotAgent());
      registerFallbackValue(
        A2uiUserAction(name: 'fallback', timestamp: DateTime.utc(2026)),
      );
    });

    setUp(() {
      states = StreamController<CopilotAgentState>.broadcast();
      state = CopilotAgentState(
        agentId: 'default',
        threadId: 'thread-1',
        messages: [user, button],
      );
      agent = _MockCopilotAgent();
      when(() => agent.state).thenAnswer((_) => state);
      when(() => agent.stream).thenAnswer((_) => states.stream);
      dispatcher = _MockA2uiActionDispatcher();
      sent = [];
      turn = Completer();
      when(() => dispatcher(any(), any())).thenAnswer((invocation) {
        sent.add(invocation.positionalArguments[1] as A2uiUserAction);
        return turn.future;
      });
      registry = open();
    });

    tearDown(() async {
      await registry.close();
      await states.close();
    });

    test('sends an action and keeps it pending until its turn ends', () async {
      final changes = <Map<String, A2uiActionStatus>>[];
      registry.actionStatusChanges.listen(changes.add);

      await tap();

      final action = sent.single;
      expect(action.name, 'tap');
      expect(action.surfaceId, 'form');
      expect(action.sourceComponentId, 'root');
      verify(() => dispatcher(agent, action)).called(1);
      expect(registry.actionStatuses, {
        'form': A2uiActionPending(action: action),
      });

      turn.complete(null);
      await pumpEventQueue();

      expect(registry.actionStatuses, isEmpty);
      expect(changes, [
        {'form': A2uiActionPending(action: action)},
        isEmpty,
      ]);
    });

    test('ignores the actions of a surface whose action is pending', () async {
      await tap();
      await tap(name: 'again');

      expect(sent.map((action) => action.name), ['tap']);
    });

    test('keeps a failed or dropped status until the next action', () async {
      await tap();
      final failed = A2uiActionFailed(action: sent.single, error: 'boom');
      turn.complete(failed);
      await pumpEventQueue();
      expect(registry.actionStatuses, {'form': failed});

      turn = Completer();
      await tap(name: 'again');
      final dropped = A2uiActionDropped(action: sent.last);
      turn.complete(dropped);
      await pumpEventQueue();

      expect(registry.actionStatuses, {'form': dropped});
    });

    test('sends nothing without a dispatcher', () async {
      await registry.close();
      registry = open(dispatches: false);

      await tap();

      verifyNever(() => dispatcher(any(), any()));
      expect(registry.actionStatuses, isEmpty);
    });

    test('forgets the statuses of another thread, and the end of their '
        'turns', () async {
      await tap();

      emit(const CopilotAgentState(agentId: 'default', threadId: 'thread-2'));
      await pumpEventQueue();
      expect(registry.actionStatuses, isEmpty);

      turn.complete(A2uiActionDropped(action: sent.single));
      await pumpEventQueue();

      expect(registry.actionStatuses, isEmpty);
    });

    test('ignores the end of a turn once closed', () async {
      await tap();
      await registry.close();

      turn.complete(null);
      await pumpEventQueue();

      expect(registry.actionStatuses, isEmpty);
    });

    group('with reportsErrors', () {
      setUp(() async {
        await registry.close();
        turn.complete(null);
        registry = open(reportsErrors: true);
      });

      Map<String, Object?> contextOf(A2uiUserAction action) => action.context;

      test('reports the errors of a turn in one action once it ends', () async {
        emit(state.copyWith(isRunning: true));
        emit(state.copyWith(messages: [user, button, unknownCatalog]));
        await pumpEventQueue();
        expect(sent, isEmpty);

        emit(state.copyWith(isRunning: false));
        await pumpEventQueue();

        final report = sent.single;
        expect(report.name, A2uiUserAction.errorName);
        expect(report.surfaceId, 'other');
        expect(contextOf(report), {
          'errors': [
            {
              'code': isA<String>(),
              'message': isA<String>(),
              'surfaceId': 'other',
              'messageId': 'a2ui-surface-call-2',
            },
          ],
        });
        expect(registry.actionStatuses, isEmpty);
      });

      test('reports the error a surface raises at once', () async {
        await registry.surfaces['form']!.surface.dispatchAction(
          const {},
          'root',
        );
        await pumpEventQueue();

        expect(sent.single.name, A2uiUserAction.errorName);
        expect(
          (contextOf(sent.single)['errors']! as List<Object?>).single,
          containsPair('code', 'INVALID_ACTION'),
        );
      });

      test('does not report the errors of history', () async {
        emit(state.copyWith(messages: [user, button, unknownCatalog]));
        await pumpEventQueue();

        expect(sent, isEmpty);
      });

      test('reports nothing more until the user acts again', () async {
        final surface = registry.surfaces['form']!.surface;
        await surface.dispatchAction(const {}, 'root');
        await pumpEventQueue();
        await surface.dispatchAction(const {}, 'root');
        await pumpEventQueue();
        expect(sent, hasLength(1));

        emit(
          state.copyWith(
            messages: [
              user,
              button,
              const UserMessage(id: 'user-2', content: 'Again'),
            ],
          ),
        );
        await pumpEventQueue();
        await surface.dispatchAction(const {}, 'root');
        await pumpEventQueue();
        expect(sent, hasLength(2));

        await tap();
        await surface.dispatchAction(const {}, 'root');
        await pumpEventQueue();

        expect(sent.map((action) => action.name), [
          A2uiUserAction.errorName,
          A2uiUserAction.errorName,
          'tap',
          A2uiUserAction.errorName,
        ]);
      });

      test('reports nothing without a dispatcher', () async {
        await registry.close();
        registry = open(reportsErrors: true, dispatches: false);

        await registry.surfaces['form']!.surface.dispatchAction(
          const {},
          'root',
        );
        await pumpEventQueue();

        verifyNever(() => dispatcher(any(), any()));
      });

      test('sends nothing once closed', () async {
        emit(state.copyWith(isRunning: true));
        emit(state.copyWith(messages: [user, button, unknownCatalog]));
        await pumpEventQueue();
        await registry.close();

        emit(state.copyWith(isRunning: false));
        await pumpEventQueue();

        expect(sent, isEmpty);
      });
    });
  });
}
