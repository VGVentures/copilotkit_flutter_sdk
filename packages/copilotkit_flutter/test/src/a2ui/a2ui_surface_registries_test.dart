import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiSurfaceRegistries, () {
    late CopilotKitClient client;
    late A2uiSurfaceRegistries registries;

    setUp(() {
      client = CopilotKitClient(runtimeUrl: Uri.parse('http://runtime.test'));
      registries = A2uiSurfaceRegistries(
        catalogs: A2uiActivityRenderer.basicCatalogs,
      );
    });

    tearDown(() => client.close());

    test('keeps one registry per agent', () {
      final agent = client.agent('default');

      final registry = registries.registryFor(agent);

      expect(registries.registryFor(agent), same(registry));
      expect(registries.registryFor(client.agent('other')), isNot(registry));
    });

    test('closes every registry and starts over', () async {
      final agent = client.agent('default');
      final registry = registries.registryFor(agent);

      await registries.close();

      expect(registry.isClosed, isTrue);
      expect(registries.registryFor(agent), isNot(same(registry)));
    });
  });
}
