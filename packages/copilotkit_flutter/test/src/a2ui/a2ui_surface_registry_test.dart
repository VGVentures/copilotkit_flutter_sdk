import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:flutter_test/flutter_test.dart';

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
      expect(entry.lastUpdatedMessageId, 'a2ui-surface-cities-call-2');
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
}
