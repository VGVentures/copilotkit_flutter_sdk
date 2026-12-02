import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiSurfaceEntry, () {
    final surface = SurfaceModel<ComponentImplementation>('weather');

    test('reads the surface id', () {
      expect(
        A2uiSurfaceEntry(
          surface: surface,
          ownerMessageId: 'a',
          lastUpdatedMessageId: 'a',
        ).surfaceId,
        'weather',
      );
    });

    test('compares by value', () {
      A2uiSurfaceEntry entry({bool isSuperseded = false}) => A2uiSurfaceEntry(
        surface: surface,
        ownerMessageId: 'a',
        lastUpdatedMessageId: 'b',
        isSuperseded: isSuperseded,
      );

      expect(entry(), entry());
      expect(entry(), isNot(entry(isSuperseded: true)));
      expect(entry().isSuperseded, isFalse);
    });
  });
}
