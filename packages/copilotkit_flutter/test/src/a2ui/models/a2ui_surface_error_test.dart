import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiSurfaceError, () {
    test('compares by value', () {
      final error = A2uiError('bad');

      expect(
        A2uiSurfaceError(messageId: 'a', error: error, surfaceId: 's'),
        A2uiSurfaceError(messageId: 'a', error: error, surfaceId: 's'),
      );
      expect(
        A2uiSurfaceError(messageId: 'a', error: error),
        isNot(A2uiSurfaceError(messageId: 'b', error: error)),
      );
      expect(A2uiSurfaceError(error: error).messageId, isNull);
    });
  });
}
