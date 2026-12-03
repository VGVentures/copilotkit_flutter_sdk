import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/a2ui_fixtures.dart';

class _MockCopilotKitClient extends Mock implements CopilotKitClient;

void main() {
  group(A2uiActivityRenderer, () {
    late CopilotKitClient client;
    late CopilotAgent agent;

    setUp(() {
      client = CopilotKitClient(runtimeUrl: Uri.parse('http://runtime.test'));
      agent = client.agent('default');
    });

    tearDown(() => client.close());

    Widget app({
      List<CatalogImplementation>? catalogs,
      Widget? child,
      bool reportErrorsToAgent = false,
      CopilotKitClient? withClient,
    }) => CopilotKit.value(
      client: withClient ?? client,
      child: MaterialApp(
        home: Scaffold(
          body: A2uiActivityRenderer(
            catalogs: catalogs,
            reportErrorsToAgent: reportErrorsToAgent,
            child: CopilotAgentScope(
              agentId: 'default',
              child:
                  child ??
                  ActivityWidget(
                    activity: agent.state.messages.single as ActivityMessage,
                  ),
            ),
          ),
        ),
      ),
    );

    test('renders the a2ui-surface activity type', () {
      expect(A2uiActivityRenderer.activityType, 'a2ui-surface');
    });

    testWidgets('hides the A2UI plumbing rows from the chats below', (
      tester,
    ) async {
      ChatRowFilter? filter;
      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);

      await tester.pumpWidget(
        app(
          child: Builder(
            builder: (context) {
              filter = ChatRowFilterScope.maybeOf(context);
              return const SizedBox();
            },
          ),
        ),
      );

      expect(filter, A2uiActivityRenderer.hiddenChatRows);
      expect(filter!.toolNames, {'render_a2ui', 'log_a2ui_event'});
      expect(
        filter!.hidesMessage(
          const UserMessage(
            id: 'u',
            content: 'clicked',
            name: 'a2ui_action_context_AAAA',
          ),
        ),
        isTrue,
      );
    });

    test('registers the v0.9 and v1.0 basic catalogs by default', () {
      expect(A2uiActivityRenderer.basicCatalogs.map((c) => c.id), [
        BasicCatalog.v0_9Id,
        BasicCatalog.v1_0Id,
      ]);
    });

    testWidgets('renders a2ui-surface activities with the basic catalogs', (
      tester,
    ) async {
      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);

      await tester.pumpWidget(app());

      expect(find.byType(A2uiActivityView), findsOneWidget);
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('leaves other activity types alone', (tester) async {
      agent.setMessages(const [
        ActivityMessage(
          id: 'progress-1',
          activityType: 'progress',
          content: {'step': 'done'},
        ),
      ]);

      await tester.pumpWidget(app());

      expect(find.byType(A2uiActivityView), findsNothing);
    });

    testWidgets('rebuilds the surfaces when the catalogs change', (
      tester,
    ) async {
      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);
      await tester.pumpWidget(app());
      final surface = tester.widget<A2uiSurface>(find.byType(A2uiSurface));

      await tester.pumpWidget(app(catalogs: [v0_9.basicCatalog()]));

      final rebuilt = tester.widget<A2uiSurface>(find.byType(A2uiSurface));
      expect(rebuilt.surface, isNot(same(surface.surface)));
      expect(surface.surface.isDisposed, isTrue);
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('rebuilds the surfaces when reportErrorsToAgent changes', (
      tester,
    ) async {
      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);
      await tester.pumpWidget(app());
      final surface = tester.widget<A2uiSurface>(find.byType(A2uiSurface));

      await tester.pumpWidget(app(reportErrorsToAgent: true));

      expect(surface.surface.isDisposed, isTrue);
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('sends the actions of its surfaces through the nearest '
        'client, and moves to a new one', (tester) async {
      final first = _MockCopilotKitClient();
      final second = _MockCopilotKitClient();
      for (final mock in [first, second]) {
        when(
          () => mock.runAgent(
            any(),
            forwardedProps: any(named: 'forwardedProps'),
          ),
        ).thenAnswer((_) async => true);
        when(() => mock.agent(any())).thenReturn(agent);
      }
      agent.setMessages([
        loadA2uiActivities('a2ui_action_round_trip_0_0_16')[1],
      ]);
      final view = A2uiSurfaceView(surfaceId: 'items', agent: agent);
      await tester.pumpWidget(app(withClient: first, child: view));

      await tester.tap(find.text('Refresh'));
      await tester.pump();
      verify(
        () => first.runAgent(
          'default',
          forwardedProps: any(
            named: 'forwardedProps',
            that: contains('a2uiAction'),
          ),
        ),
      ).called(1);
      clearInteractions(first);

      await tester.pumpWidget(app(withClient: second, child: view));
      await tester.tap(find.text('Refresh'));
      await tester.pump();

      verify(
        () => second.runAgent(
          'default',
          forwardedProps: any(named: 'forwardedProps'),
        ),
      ).called(1);
      verifyNever(
        () =>
            first.runAgent(any(), forwardedProps: any(named: 'forwardedProps')),
      );
    });

    testWidgets('keeps the surfaces for equal catalogs', (tester) async {
      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);
      await tester.pumpWidget(app());
      final surface = tester.widget<A2uiSurface>(find.byType(A2uiSurface));

      await tester.pumpWidget(
        app(catalogs: List.of(A2uiActivityRenderer.basicCatalogs)),
      );

      final kept = tester.widget<A2uiSurface>(find.byType(A2uiSurface));
      expect(kept.surface, same(surface.surface));
    });

    testWidgets('shows rejected operations as a row, without throwing', (
      tester,
    ) async {
      agent.setMessages(const [
        ActivityMessage(
          id: 'a2ui-surface-call-5',
          activityType: 'a2ui-surface',
          content: {
            'a2ui_operations': [
              {
                'version': 'v0.9',
                'createSurface': {'surfaceId': 's', 'catalogId': 'unknown'},
              },
            ],
          },
        ),
      ]);

      await tester.pumpWidget(app());
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(A2uiSurface), findsNothing);
      expect(find.text('This interface could not be shown.'), findsOneWidget);
    });

    testWidgets('disposes the surfaces with the renderer', (tester) async {
      agent.setMessages([loadA2uiActivities('activity_snapshots').last]);
      await tester.pumpWidget(app());
      final surface = tester.widget<A2uiSurface>(find.byType(A2uiSurface));

      await tester.pumpWidget(const SizedBox());

      expect(surface.surface.isDisposed, isTrue);
    });

    group('maybeOf', () {
      testWidgets('returns the registry of the scoped agent', (tester) async {
        agent.setMessages([loadA2uiActivities('activity_snapshots').last]);
        late A2uiSurfaceRegistry? registry;
        late A2uiSurfaceRegistry? explicit;

        await tester.pumpWidget(
          app(
            child: Builder(
              builder: (context) {
                registry = A2uiActivityRenderer.maybeOf(context);
                explicit = A2uiActivityRenderer.maybeOf(context, agent: agent);
                return const SizedBox();
              },
            ),
          ),
        );

        expect(registry, isNotNull);
        expect(explicit, same(registry));
        expect(registry!.surfaces.keys, ['weather']);
      });

      testWidgets('returns null without an agent or a renderer', (
        tester,
      ) async {
        A2uiSurfaceRegistry? withoutAgent;
        A2uiSurfaceRegistry? withoutRenderer;

        await tester.pumpWidget(
          Column(
            children: [
              A2uiActivityRenderer(
                child: Builder(
                  builder: (context) {
                    withoutAgent = A2uiActivityRenderer.maybeOf(context);
                    return const SizedBox();
                  },
                ),
              ),
              Builder(
                builder: (context) {
                  withoutRenderer = A2uiActivityRenderer.maybeOf(
                    context,
                    agent: agent,
                  );
                  return const SizedBox();
                },
              ),
            ],
          ),
        );

        expect(withoutAgent, isNull);
        expect(withoutRenderer, isNull);
      });
    });
  });
}
