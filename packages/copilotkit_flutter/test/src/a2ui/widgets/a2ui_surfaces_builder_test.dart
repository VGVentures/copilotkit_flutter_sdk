import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surfaces_builder.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';

void main() {
  group(A2uiSurfacesBuilder, () {
    late CopilotKitClient client;

    setUp(() {
      client = CopilotKitClient(runtimeUrl: Uri.parse('http://runtime.test'));
    });

    tearDown(() => client.close());

    A2uiSurfaceRegistry registryOf(String agentId) {
      final registry = A2uiSurfaceRegistry(
        agent: client.agent(agentId),
        catalogs: A2uiActivityRenderer.basicCatalogs,
      );
      addTearDown(registry.close);
      return registry;
    }

    Widget build(A2uiSurfaceRegistry registry) => Directionality(
      textDirection: TextDirection.ltr,
      child: A2uiSurfacesBuilder(
        registry: registry,
        builder: (context, surfaces) => Text(surfaces.keys.join(',')),
      ),
    );

    testWidgets('builds again when the surfaces change', (tester) async {
      await tester.pumpWidget(build(registryOf('default')));
      expect(find.text(''), findsOneWidget);

      client.agent('default').setMessages([
        loadA2uiActivities('activity_snapshots').last,
      ]);
      await tester.pump();
      await tester.pump();

      expect(find.text('weather'), findsOneWidget);
    });

    testWidgets('follows a new registry', (tester) async {
      await tester.pumpWidget(build(registryOf('default')));
      final other = registryOf('other');

      await tester.pumpWidget(build(other));
      client.agent('other').setMessages(loadA2uiActivities('a2ui_tool_result'));
      await tester.pump();
      await tester.pump();

      expect(find.text('lima,cusco'), findsOneWidget);
    });
  });
}
