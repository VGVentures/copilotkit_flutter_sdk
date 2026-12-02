import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';

void main() {
  group(A2uiActivityView, () {
    late CopilotKitClient client;
    late CopilotAgent agent;

    setUp(() {
      client = CopilotKitClient(runtimeUrl: Uri.parse('http://runtime.test'));
      agent = client.agent('default');
    });

    tearDown(() => client.close());

    /// The rows a chat shows for the agent's activities, below a renderer.
    Widget chat({List<CatalogImplementation>? catalogs, bool scoped = true}) {
      final rows = StreamBuilder<CopilotAgentState>(
        stream: agent.stream,
        initialData: agent.state,
        builder: (context, snapshot) => ListView(
          children: [
            for (final message in snapshot.data!.messages)
              if (message is ActivityMessage) ActivityWidget(activity: message),
          ],
        ),
      );
      return CopilotKit.value(
        client: client,
        child: MaterialApp(
          home: Scaffold(
            body: A2uiActivityRenderer(
              catalogs: catalogs,
              child: scoped
                  ? CopilotAgentScope(agentId: 'default', child: rows)
                  : rows,
            ),
          ),
        ),
      );
    }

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

    testWidgets('renders a building row while the surface is building', (
      tester,
    ) async {
      await tester.pumpWidget(chat());

      await replay(
        tester,
        loadA2uiConversations('activity_snapshots').take(2).toList(),
      );

      expect(
        find.byType(A2uiActivityView, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(A2uiSurface), findsNothing);
      expect(find.text('Building the interface…'), findsOneWidget);
    });

    testWidgets('replaces the building row with the painted surface in the '
        'same row', (tester) async {
      await tester.pumpWidget(chat());

      await replay(tester, loadA2uiConversations('a2ui_building_painted'));

      expect(find.text('Building the interface…'), findsNothing);
      expect(find.text('Hello, Lima'), findsOneWidget);
      expect(tester.takeAnnouncements(), hasLength(1));
    });

    testWidgets('renders failed and rejected rows', (tester) async {
      await tester.pumpWidget(chat());

      await replay(tester, loadA2uiConversations('a2ui_failed'));
      await replay(tester, [
        [
          ...agent.state.messages,
          ...loadA2uiActivities('a2ui_unknown_catalog'),
        ],
      ]);

      expect(
        find.text('Could not generate a valid interface after 2 attempts.'),
        findsOneWidget,
      );
      expect(
        find.text('Invalid A2UI components: No component has the id "root".'),
        findsOneWidget,
      );
      expect(find.text('This interface could not be shown.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the surface as snapshots repeat createSurface', (
      tester,
    ) async {
      final conversations = loadA2uiConversations('activity_snapshots');
      await tester.pumpWidget(chat());
      await replay(tester, conversations.take(3).toList());
      final element = tester.element(find.byType(A2uiSurface));

      await replay(tester, conversations.skip(3).toList());

      expect(tester.element(find.byType(A2uiSurface)), same(element));
      expect(find.text('Lima'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders v1.0 surfaces', (tester) async {
      await tester.pumpWidget(chat());

      await replay(tester, loadA2uiConversations('a2ui_v1_surface'));

      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('renders each surface in the row of the activity that created '
        'it', (tester) async {
      await tester.pumpWidget(chat());

      await replay(tester, loadA2uiConversations('a2ui_tool_result'));

      for (final (id, city) in [
        ('a2ui-surface-lima-call-2', 'Lima'),
        ('a2ui-surface-cusco-call-2', 'Cusco'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey(id)),
            matching: find.text(city),
          ),
          findsOneWidget,
        );
      }
    });

    testWidgets('renders every surface one activity created', (tester) async {
      final [lima, cusco] = loadA2uiActivities('a2ui_tool_result');
      await tester.pumpWidget(chat());

      await replay(tester, [
        [
          ActivityMessage(
            id: 'a2ui-surface-call-2',
            activityType: 'a2ui-surface',
            content: {
              'a2ui_operations': [
                ...lima.content['a2ui_operations']! as List<Object?>,
                ...cusco.content['a2ui_operations']! as List<Object?>,
              ],
            },
          ),
        ],
      ]);

      expect(find.byType(A2uiSurface), findsNWidgets(2));
      expect(find.text('Lima'), findsOneWidget);
      expect(find.text('Cusco'), findsOneWidget);
    });

    testWidgets('updates the surface in the owner row from a later turn, and '
        'renders nothing in the update row', (tester) async {
      final conversations = loadA2uiConversations('a2ui_update_turn');
      await tester.pumpWidget(chat());
      await replay(tester, conversations.take(4).toList());
      final element = tester.element(find.byType(A2uiSurface));

      await replay(tester, conversations.skip(4).toList());

      expect(tester.element(find.byType(A2uiSurface)), same(element));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('a2ui-surface-call-1')),
          matching: find.text('Arequipa'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('a2ui-surface-cities-call-2')),
          matching: find.byType(A2uiSurface),
        ),
        findsNothing,
      );
    });

    testWidgets('removes the surface on a deleteSurface', (tester) async {
      final conversations = loadA2uiConversations('a2ui_delete_surface');
      await tester.pumpWidget(chat());
      await replay(tester, conversations.take(2).toList());
      expect(find.text('Lima'), findsOneWidget);

      await replay(tester, conversations.skip(2).toList());

      expect(find.byType(A2uiSurface), findsNothing);
    });

    testWidgets('finds the agent on the client without a scope', (
      tester,
    ) async {
      await tester.pumpWidget(chat(scoped: false));

      await replay(tester, loadA2uiConversations('activity_snapshots'));

      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('renders nothing without an agent', (tester) async {
      final activity = loadA2uiActivities('activity_snapshots').last;

      await tester.pumpWidget(
        MaterialApp(
          home: A2uiActivityRenderer(child: ActivityWidget(activity: activity)),
        ),
      );

      expect(find.byType(A2uiActivityView), findsOneWidget);
      expect(find.byType(A2uiSurface), findsNothing);
    });

    testWidgets('renders custom components of an app catalog', (tester) async {
      final badge = ComponentImplementation(
        name: 'Badge',
        schema: v0_9.BasicComponents.text.schema,
        builder: (context, node, props, buildChild) =>
            Text('badge: ${props.string('text')}'),
      );
      final catalog = CatalogImplementation(
        id: 'https://example.com/app/catalog.json',
        components: [...v0_9.BasicComponents.all, badge],
        functions: BasicCatalog.v0_9().functions.values.toList(),
        themeSchema: v0_9.BasicComponents.api.themeSchema,
        definitions: v0_9.BasicComponents.api.definitions,
      );
      await tester.pumpWidget(
        chat(catalogs: [catalog, ...A2uiActivityRenderer.basicCatalogs]),
      );

      await replay(tester, [
        const [
          ActivityMessage(
            id: 'a2ui-surface-call-4',
            activityType: 'a2ui-surface',
            content: {
              'a2ui_operations': [
                {
                  'version': 'v0.9',
                  'createSurface': {
                    'surfaceId': 'badge',
                    'catalogId': 'https://example.com/app/catalog.json',
                  },
                },
                {
                  'version': 'v0.9',
                  'updateComponents': {
                    'surfaceId': 'badge',
                    'components': [
                      {'id': 'root', 'component': 'Badge', 'text': 'new'},
                    ],
                  },
                },
              ],
            },
          ),
        ],
      ]);

      expect(find.text('badge: new'), findsOneWidget);
    });
  });
}
