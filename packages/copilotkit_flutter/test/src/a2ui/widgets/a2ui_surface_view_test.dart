import 'dart:async';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/a2ui_fixtures.dart';

class _MockA2uiActionDispatcher extends Mock implements A2uiActionDispatcher;

class _FakeCopilotAgent extends Fake implements CopilotAgent;

void main() {
  group(A2uiSurfaceView, () {
    late CopilotKitClient client;
    late CopilotAgent agent;

    setUp(() {
      client = CopilotKitClient(runtimeUrl: Uri.parse('http://runtime.test'));
      agent = client.agent('default');
    });

    tearDown(() => client.close());

    Widget app(Widget view, {List<CatalogImplementation>? catalogs}) =>
        CopilotKit.value(
          client: client,
          child: MaterialApp(
            home: Scaffold(
              body: A2uiActivityRenderer(
                catalogs: catalogs,
                child: CopilotAgentScope(agentId: 'default', child: view),
              ),
            ),
          ),
        );

    Future<void> replay(
      WidgetTester tester,
      List<List<Message>> conversations,
    ) async {
      for (final messages in conversations) {
        agent.setMessages(messages);
        await tester.pump();
        await tester.pump();
      }
    }

    testWidgets('shows the placeholder until the surface exists', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const A2uiSurfaceView(
            surfaceId: 'weather',
            placeholder: Text('waiting'),
          ),
        ),
      );
      expect(find.text('waiting'), findsOneWidget);

      await replay(tester, loadA2uiConversations('activity_snapshots'));

      expect(find.text('waiting'), findsNothing);
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('shows the placeholder again once the surface is deleted', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const A2uiSurfaceView(
            surfaceId: 'weather',
            placeholder: Text('gone'),
          ),
        ),
      );

      await replay(tester, loadA2uiConversations('a2ui_delete_surface'));

      expect(find.text('gone'), findsOneWidget);
      expect(find.byType(A2uiSurface), findsNothing);
    });

    testWidgets('shows the surface of the given agent', (tester) async {
      final other = client.agent('other')
        ..setMessages([loadA2uiActivities('activity_snapshots').last]);

      await tester.pumpWidget(
        app(A2uiSurfaceView(surfaceId: 'weather', agent: other)),
      );

      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('shows the placeholder without an agent or a renderer', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Column(
            children: [
              A2uiActivityRenderer(
                child: A2uiSurfaceView(
                  surfaceId: 'weather',
                  placeholder: Text('no agent'),
                ),
              ),
              A2uiSurfaceView(
                surfaceId: 'weather',
                placeholder: Text('no renderer'),
              ),
            ],
          ),
        ),
      );

      expect(find.text('no agent'), findsOneWidget);
      expect(find.text('no renderer'), findsOneWidget);
    });

    testWidgets('shows a default building row that announces once, then the '
        'surface', (tester) async {
      const id = 'a2ui-surface-call-outer';
      final conversations = loadA2uiConversations('a2ui_retrying_painted');
      await tester.pumpWidget(app(const A2uiSurfaceView(surfaceId: id)));

      await replay(tester, conversations.take(2).toList());
      expect(find.text('Building the interface…'), findsOneWidget);

      await replay(tester, conversations.skip(2).take(1).toList());
      expect(find.text('Retrying the interface (2/3)…'), findsOneWidget);
      expect(tester.takeAnnouncements().map((a) => a.message), [
        'Building the interface',
      ]);

      await replay(tester, conversations.skip(3).toList());
      expect(find.textContaining('interface'), findsNothing);
    });

    testWidgets('shows a retrying row without counts', (tester) async {
      agent.setMessages(const [
        ActivityMessage(
          id: 'm',
          activityType: 'a2ui-surface',
          content: {'status': 'retrying'},
        ),
      ]);

      await tester.pumpWidget(app(const A2uiSurfaceView(surfaceId: 'm')));

      expect(find.text('Retrying the interface…'), findsOneWidget);
    });

    testWidgets('shows default failed and rejected rows', (tester) async {
      await replay(tester, loadA2uiConversations('a2ui_failed'));
      agent.setMessages([
        ...agent.state.messages,
        ...loadA2uiActivities('a2ui_unknown_catalog'),
      ]);

      await tester.pumpWidget(
        app(
          const Column(
            children: [
              A2uiSurfaceView(surfaceId: 'a2ui-surface-call-outer'),
              A2uiSurfaceView(surfaceId: 'trip'),
            ],
          ),
        ),
      );

      expect(
        find.text('Could not generate a valid interface after 2 attempts.'),
        findsOneWidget,
      );
      expect(find.text('This interface could not be shown.'), findsOneWidget);
    });

    testWidgets('builds the states with its own builders first, then the '
        'the renderer ones', (tester) async {
      agent.setMessages([
        const ActivityMessage(
          id: 'building',
          activityType: 'a2ui-surface',
          content: {'status': 'building'},
        ),
        const ActivityMessage(
          id: 'failed',
          activityType: 'a2ui-surface',
          content: {'status': 'failed', 'error': 'Nope.'},
        ),
        ...loadA2uiActivities('a2ui_unknown_catalog'),
      ]);

      await tester.pumpWidget(
        CopilotKit.value(
          client: client,
          child: MaterialApp(
            home: A2uiActivityRenderer(
              building: (context, status) => const Text('renderer building'),
              failed: (context, status) => const Text('renderer failed'),
              rejected: (context, status) => const Text('renderer rejected'),
              child: CopilotAgentScope(
                agentId: 'default',
                child: Column(
                  children: [
                    A2uiSurfaceView(
                      surfaceId: 'building',
                      building: (context, status) =>
                          Text('own ${status.messageId}'),
                    ),
                    A2uiSurfaceView(
                      surfaceId: 'failed',
                      failed: (context, status) => Text('own ${status.error}'),
                    ),
                    A2uiSurfaceView(
                      surfaceId: 'trip',
                      rejected: (context, status) =>
                          Text('own ${status.cause.code}'),
                    ),
                    const A2uiSurfaceView(surfaceId: 'building'),
                    const A2uiSurfaceView(surfaceId: 'failed'),
                    const A2uiSurfaceView(surfaceId: 'trip'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('own building'), findsOneWidget);
      expect(find.text('own Nope.'), findsOneWidget);
      expect(find.text('own CATALOG_ERROR'), findsOneWidget);
      expect(find.text('renderer building'), findsOneWidget);
      expect(find.text('renderer failed'), findsOneWidget);
      expect(find.text('renderer rejected'), findsOneWidget);
      expect(tester.takeAnnouncements(), isEmpty);
    });

    testWidgets('keeps showing a stale surface', (tester) async {
      await tester.pumpWidget(app(const A2uiSurfaceView(surfaceId: 'cities')));

      final conversations = loadA2uiConversations('a2ui_invalid_after_good');
      await replay(
        tester,
        conversations
            .where((m) => m.whereType<UserMessage>().length < 3)
            .toList(),
      );

      expect(find.text('Cusco'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rebuilds only the card bound to /items/1 when a later turn '
        'updates it', (tester) async {
      final built = <String>[];
      final text = ComponentImplementation(
        name: 'Text',
        schema: v0_9.BasicComponents.text.schema,
        builder: (context, node, props, buildChild) {
          final value = props.string('text') ?? '';
          built.add(value);
          return Text(value);
        },
      );
      final catalog = CatalogImplementation(
        id: BasicCatalog.v0_9Id,
        components: [
          for (final component in v0_9.BasicComponents.all)
            if (component.name != 'Text') component,
          text,
        ],
        functions: BasicCatalog.v0_9().functions.values.toList(),
        themeSchema: v0_9.BasicComponents.api.themeSchema,
        definitions: v0_9.BasicComponents.api.definitions,
      );
      final conversations = loadA2uiConversations('a2ui_update_turn');
      final surfaceKey = GlobalKey();
      await tester.pumpWidget(
        app(
          A2uiSurfaceView(key: surfaceKey, surfaceId: 'cities'),
          catalogs: [catalog],
        ),
      );
      await replay(tester, conversations.take(4).toList());
      expect(find.text('Cusco'), findsOneWidget);
      final view = surfaceKey.currentContext;
      final surface = tester.element(find.byType(A2uiSurface));
      final lima = tester.element(find.text('Lima'));
      built.clear();

      await replay(tester, conversations.skip(4).toList());

      expect(surfaceKey.currentContext, same(view));
      expect(tester.element(find.byType(A2uiSurface)), same(surface));
      expect(tester.element(find.text('Lima')), same(lima));
      expect(find.text('Arequipa'), findsOneWidget);
      expect(find.text('Cusco'), findsNothing);
      expect(find.text('Puno'), findsOneWidget);
      expect(built, ['Arequipa']);
    });

    group('with an action', () {
      late _MockA2uiActionDispatcher dispatcher;
      late Completer<A2uiActionStatus?> turn;
      late A2uiSurfaceRegistries registries;

      setUpAll(() {
        registerFallbackValue(_FakeCopilotAgent());
        registerFallbackValue(
          A2uiUserAction(name: 'fallback', timestamp: DateTime.utc(2026)),
        );
      });

      setUp(() {
        dispatcher = _MockA2uiActionDispatcher();
        // Each test creates its completer, in the zone of the test.
        when(() => dispatcher(any(), any())).thenAnswer((_) => turn.future);
        registries = A2uiSurfaceRegistries(
          catalogs: A2uiActivityRenderer.basicCatalogs,
          dispatcher: dispatcher,
        );
        agent.setMessages([
          loadA2uiActivities('a2ui_action_round_trip_0_0_16')[1],
        ]);
      });

      tearDown(() => registries.close());

      Widget scoped(
        Widget view, {
        Widget Function(BuildContext, A2uiActionStatus)? action,
      }) => MaterialApp(
        home: Scaffold(
          body: A2uiSurfaceRegistryScope(
            registries: registries,
            action: action,
            child: view,
          ),
        ),
      );

      A2uiUserAction sentAction() =>
          verify(() => dispatcher(agent, captureAny())).captured.single
              as A2uiUserAction;

      testWidgets('shows a row while it is pending, then none', (tester) async {
        turn = Completer();
        await tester.pumpWidget(
          scoped(A2uiSurfaceView(surfaceId: 'items', agent: agent)),
        );

        await tester.tap(find.text('Refresh'));
        await tester.pump();
        expect(find.text('Sending…'), findsOneWidget);

        turn.complete(null);
        await tester.pump();
        await tester.pump();
        expect(find.text('Sending…'), findsNothing);
        expect(find.text('Plant'), findsOneWidget);
      });

      testWidgets('shows a live row when it failed or was dropped', (
        tester,
      ) async {
        turn = Completer();
        await tester.pumpWidget(
          scoped(A2uiSurfaceView(surfaceId: 'items', agent: agent)),
        );

        await tester.tap(find.text('Refresh'));
        await tester.pump();
        turn.complete(A2uiActionFailed(action: sentAction(), error: 'boom'));
        await tester.pump();
        await tester.pump();
        expect(find.text('The action failed. Try again.'), findsOneWidget);
        expect(
          tester.getSemantics(find.text('The action failed. Try again.')),
          isSemantics(
            isLiveRegion: true,
            label: 'The action failed. Try again.',
          ),
        );

        clearInteractions(dispatcher);
        turn = Completer();
        await tester.tap(find.text('Refresh'));
        await tester.pump();
        turn.complete(A2uiActionDropped(action: sentAction()));
        await tester.pump();
        await tester.pump();

        expect(
          find.text('The assistant is busy. Try again when it is done.'),
          findsOneWidget,
        );
      });

      testWidgets('builds the row with its own builder first, then the '
          'scope one', (tester) async {
        turn = Completer();
        await tester.pumpWidget(
          scoped(
            Column(
              children: [
                A2uiSurfaceView(
                  surfaceId: 'items',
                  agent: agent,
                  action: (context, status) =>
                      Text('own ${status.action.name}'),
                ),
                A2uiSurfaceView(surfaceId: 'items', agent: agent),
              ],
            ),
            action: (context, status) => const Text('scope'),
          ),
        );

        await tester.tap(find.text('Refresh').first);
        await tester.pump();

        expect(find.text('own refresh_item'), findsOneWidget);
        expect(find.text('scope'), findsOneWidget);
        turn.complete(null);
        await tester.pump();
      });
    });
  });
}
