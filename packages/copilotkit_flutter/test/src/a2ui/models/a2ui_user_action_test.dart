import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiUserAction, () {
    final timestamp = DateTime.utc(2026, 11, 30, 12);

    test('reads every field of the action a surface emits', () {
      final action = A2uiUserAction.fromRendererAction(
        A2uiRendererAction(
          name: 'refresh_item',
          surfaceId: 'items',
          sourceComponentId: 'refresh-2',
          timestamp: timestamp,
          context: {
            'pinnedIds': ['a', 'b'],
          },
          userMessage: 'Refresh the plant',
          catalogId: 'catalog',
          metadata: {
            'extensions': {'x': 1},
          },
        ),
      );

      expect(action.toJson(), {
        'name': 'refresh_item',
        'surfaceId': 'items',
        'sourceComponentId': 'refresh-2',
        'timestamp': '2026-11-30T12:00:00.000Z',
        'context': {
          'pinnedIds': ['a', 'b'],
        },
        'userMessage': 'Refresh the plant',
        'catalogId': 'catalog',
        'metadata': {
          'extensions': {'x': 1},
        },
      });
    });

    test('leaves out the fields it does not have', () {
      final action = A2uiUserAction.fromRendererAction(
        A2uiRendererAction(
          name: 'tap',
          surfaceId: 's',
          sourceComponentId: 'b',
          timestamp: DateTime.utc(2026),
          context: const {},
        ),
      );

      expect(action.metadata, isNull);
      expect(A2uiUserAction(name: 'tap', timestamp: timestamp).toJson(), {
        'name': 'tap',
        'timestamp': '2026-11-30T12:00:00.000Z',
        'context': <String, Object?>{},
      });
    });

    test('puts itself in the forwarded props the middleware reads', () {
      final action = A2uiUserAction(name: 'tap', timestamp: timestamp);

      expect(action.forwardedProps, {
        'a2uiAction': {'userAction': action.toJson()},
      });
    });

    test('reports errors, with the surface they share', () {
      final error = A2uiSurfaceError(
        error: A2uiError('bad', code: 'BAD'),
        surfaceId: 's',
        messageId: 'm',
      );
      final other = A2uiSurfaceError(error: A2uiError('worse'));

      final report = A2uiUserAction.errorReport([
        error,
        error,
      ], timestamp: timestamp);
      expect(report.name, 'a2ui_error');
      expect(report.surfaceId, 's');
      expect(report.context, {
        'errors': [error.toJson(), error.toJson()],
      });

      expect(
        A2uiUserAction.errorReport([
          error,
          other,
        ], timestamp: timestamp).surfaceId,
        isNull,
      );
    });

    test('compares by value', () {
      expect(
        A2uiUserAction(
          name: 'a',
          timestamp: timestamp,
          context: const {'k': 1},
        ),
        A2uiUserAction(
          name: 'a',
          timestamp: timestamp,
          context: Map.of({'k': 1}),
        ),
      );
      expect(
        A2uiUserAction(name: 'a', timestamp: timestamp),
        isNot(A2uiUserAction(name: 'b', timestamp: timestamp)),
      );
    });
  });
}
