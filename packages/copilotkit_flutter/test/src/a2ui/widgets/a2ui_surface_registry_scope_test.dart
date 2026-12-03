import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registries.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_surface_registry_scope.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiSurfaceRegistryScope, () {
    A2uiSurfaceRegistries registries() =>
        A2uiSurfaceRegistries(catalogs: A2uiActivityRenderer.basicCatalogs);

    test('notifies only for other registries or builders', () {
      final first = registries();
      final scope = A2uiSurfaceRegistryScope(
        registries: first,
        child: const SizedBox(),
      );

      expect(
        scope.updateShouldNotify(
          A2uiSurfaceRegistryScope(registries: first, child: const SizedBox()),
        ),
        isFalse,
      );
      expect(
        scope.updateShouldNotify(
          A2uiSurfaceRegistryScope(
            registries: registries(),
            child: const SizedBox(),
          ),
        ),
        isTrue,
      );
      expect(
        scope.updateShouldNotify(
          A2uiSurfaceRegistryScope(
            registries: first,
            building: (context, status) => const SizedBox(),
            child: const SizedBox(),
          ),
        ),
        isTrue,
      );
      expect(
        scope.updateShouldNotify(
          A2uiSurfaceRegistryScope(
            registries: first,
            action: (context, status) => const SizedBox(),
            child: const SizedBox(),
          ),
        ),
        isTrue,
      );
    });

    testWidgets('returns null without a scope', (tester) async {
      late A2uiSurfaceRegistryScope? found;

      await tester.pumpWidget(
        Builder(
          builder: (context) {
            found = A2uiSurfaceRegistryScope.maybeOf(context);
            return const SizedBox();
          },
        ),
      );

      expect(found, isNull);
    });
  });
}
