import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';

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
  });
}
