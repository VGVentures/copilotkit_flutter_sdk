import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiSurfaceStatus, () {
    A2uiSurfaceStatus read(Map<String, Object?> content) =>
        A2uiSurfaceStatus.fromJson(content, messageId: 'm');

    test('reads building, with or without progress', () {
      expect(
        read(const {'status': 'building'}),
        const A2uiSurfaceBuilding(messageId: 'm'),
      );
      expect(
        read(const {'status': 'building', 'progressTokens': 40}),
        const A2uiSurfaceBuilding(messageId: 'm', progressTokens: 40),
      );
    });

    test('reads any other status as building', () {
      expect(
        read(const {'status': 'thinking', 'progressTokens': 'many'}),
        const A2uiSurfaceBuilding(messageId: 'm'),
      );
    });

    test('reads retrying with its issues', () {
      expect(
        read(const {
          'status': 'retrying',
          'attempt': 2,
          'maxAttempts': 3,
          'errors': [
            {'code': 'no_root', 'path': 'components', 'message': 'No root.'},
            'not an issue',
          ],
        }),
        const A2uiSurfaceRetrying(
          messageId: 'm',
          attempt: 2,
          maxAttempts: 3,
          errors: [
            A2uiIssue(code: 'no_root', path: 'components', message: 'No root.'),
          ],
        ),
      );
    });

    test('reads a retrying status without counts as 0 of 0', () {
      expect(
        read(const {'status': 'retrying'}),
        const A2uiSurfaceRetrying(messageId: 'm', attempt: 0, maxAttempts: 0),
      );
    });

    test('reads failed, with the default error when it gives none', () {
      expect(
        read(const {'status': 'failed', 'error': 'Too many attempts.'}),
        const A2uiSurfaceFailed(messageId: 'm', error: 'Too many attempts.'),
      );
      expect(
        read(const {'status': 'failed'}),
        const A2uiSurfaceFailed(
          messageId: 'm',
          error: A2uiSurfaceFailed.defaultError,
        ),
      );
    });

    test('compares ready and rejected statuses by value', () {
      final cause = A2uiError('bad');

      expect(
        const A2uiSurfaceReady(messageId: 'm'),
        isNot(const A2uiSurfaceReady(messageId: 'm', isStale: true)),
      );
      expect(
        A2uiSurfaceRejected(messageId: 'm', cause: cause),
        A2uiSurfaceRejected(messageId: 'm', cause: cause),
      );
    });
  });
}
