import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';
import '../../../helpers/recording_client.dart';

void main() {
  group(CopilotA2ui, () {
    const property = A2uiCatalogSchema.catalogAvailableProperty;
    final basic = A2uiActivityRenderer.basicCatalogs;
    late RecordingClient client;

    setUp(() => client = RecordingClient());

    Widget build({
      A2uiProtocol protocol = A2uiProtocol.v1_0,
      List<CatalogImplementation>? catalogs,
      CopilotKitClient? withClient,
      Widget child = const SizedBox(),
    }) => CopilotKit.value(
      client: withClient ?? client,
      child: MaterialApp(
        home: Scaffold(
          body: CopilotA2ui(
            protocol: protocol,
            catalogs: catalogs,
            child: child,
          ),
        ),
      ),
    );

    testWidgets('sets the prop and adds the schema on mount', (tester) async {
      await tester.pumpWidget(build());

      final entry = client.addedEntries.single;
      expect(client.calls, [
        const ClientCall('setProperty', [property, true]),
        ClientCall('addContext', [entry]),
      ]);
      expect(entry.description, A2uiCatalogSchema.description);
      expect(
        entry.value,
        A2uiCatalogSchema(catalogs: basic, protocol: A2uiProtocol.v1_0).value,
      );
      expect(entry.value['catalogId'], BasicCatalog.v1_0Id);
    });

    testWidgets('advertises the first of the given catalogs that fits', (
      tester,
    ) async {
      final catalogs = [...basic];

      await tester.pumpWidget(
        build(protocol: A2uiProtocol.v0_9, catalogs: catalogs),
      );

      expect(
        client.addedEntries.single.value['catalogId'],
        BasicCatalog.v0_9Id,
      );
      expect(
        tester
            .widget<A2uiActivityRenderer>(find.byType(A2uiActivityRenderer))
            .catalogs,
        same(catalogs),
      );
    });

    testWidgets('renders the surfaces in its child', (tester) async {
      final activity = loadA2uiActivities('activity_snapshots').last;
      final realClient = CopilotKitClient(
        runtimeUrl: Uri.parse('http://runtime.test'),
      );
      addTearDown(realClient.close);
      realClient.agent('default').setMessages([activity]);

      await tester.pumpWidget(
        build(
          withClient: realClient,
          child: CopilotAgentScope(
            agentId: 'default',
            child: ActivityWidget(activity: activity),
          ),
        ),
      );

      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('passes its state builders to the renderer', (tester) async {
      Widget building(BuildContext context, A2uiSurfaceStatus status) =>
          const SizedBox();
      Widget failed(BuildContext context, A2uiSurfaceFailed status) =>
          const SizedBox();
      Widget rejected(BuildContext context, A2uiSurfaceRejected status) =>
          const SizedBox();
      Widget action(BuildContext context, A2uiActionStatus status) =>
          const SizedBox();

      await tester.pumpWidget(
        CopilotKit.value(
          client: client,
          child: CopilotA2ui(
            protocol: A2uiProtocol.v1_0,
            building: building,
            failed: failed,
            rejected: rejected,
            action: action,
            reportErrorsToAgent: true,
            child: const SizedBox(),
          ),
        ),
      );

      final renderer = tester.widget<A2uiActivityRenderer>(
        find.byType(A2uiActivityRenderer),
      );
      expect(renderer.building, same(building));
      expect(renderer.failed, same(failed));
      expect(renderer.rejected, same(rejected));
      expect(renderer.action, same(action));
      expect(renderer.reportErrorsToAgent, isTrue);
    });

    testWidgets('updates the schema when the protocol changes', (tester) async {
      await tester.pumpWidget(build());

      await tester.pumpWidget(build(protocol: A2uiProtocol.v0_9));

      final entry = client.addedEntries.single;
      expect(client.calls.skip(2), [
        ClientCall('updateContext', [
          entry.id,
          A2uiCatalogSchema(catalogs: basic, protocol: A2uiProtocol.v0_9).value,
        ]),
      ]);
    });

    testWidgets('updates the schema when the catalogs change', (tester) async {
      await tester.pumpWidget(build());

      await tester.pumpWidget(build(catalogs: [basic.last]));
      // Equal catalogs in a new list keep the schema.
      await tester.pumpWidget(build(catalogs: [basic.last]));

      expect(client.calls.skip(2), isEmpty);

      await tester.pumpWidget(
        build(
          catalogs: [
            basic.last.derive(catalogId: 'app', components: ['Text']),
          ],
        ),
      );

      final update = client.calls.skip(2).single;
      expect(update.method, 'updateContext');
      expect((update.arguments.last! as Map)['catalogId'], 'app');
    });

    testWidgets('removes the prop and the schema on dispose', (tester) async {
      await tester.pumpWidget(build());
      final entry = client.addedEntries.single;

      await tester.pumpWidget(const SizedBox());

      expect(
        client.calls.skip(2),
        unorderedEquals([
          const ClientCall('removeProperty', [property]),
          ClientCall('removeContext', [entry.id]),
        ]),
      );
    });

    testWidgets('moves the prop to a new client', (tester) async {
      final other = RecordingClient();
      await tester.pumpWidget(build());

      await tester.pumpWidget(build(withClient: other));

      expect(client.calls.skip(2), [
        const ClientCall('removeProperty', [property]),
        ClientCall('removeContext', [client.addedEntries.single.id]),
      ]);
      expect(other.calls, [
        const ClientCall('setProperty', [property, true]),
        ClientCall('addContext', [other.addedEntries.single]),
      ]);
    });
  });
}
