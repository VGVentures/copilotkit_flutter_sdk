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

    test('writes the JSON the agent reads', () {
      expect(
        A2uiSurfaceError(
          messageId: 'a',
          surfaceId: 's',
          error: A2uiError('bad', code: 'BAD'),
        ).toJson(),
        {'code': 'BAD', 'message': 'bad', 'surfaceId': 's', 'messageId': 'a'},
      );
      expect(
        A2uiSurfaceError(
          error: A2uiError(
            'no write',
            code: 'VALIDATION_FAILED',
            cause: A2uiRendererError(
              code: 'VALIDATION_FAILED',
              surfaceId: 's',
              message: 'no write',
              path: '/form/name',
            ),
          ),
        ).toJson(),
        {
          'code': 'VALIDATION_FAILED',
          'message': 'no write',
          'path': '/form/name',
        },
      );
    });
  });
}
