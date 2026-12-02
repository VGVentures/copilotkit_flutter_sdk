import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';

ActivityMessage _activity(Map<String, Object?> content) => ActivityMessage(
  id: 'a2ui-surface-call-1',
  activityType: 'a2ui-surface',
  content: content,
);

void main() {
  group(A2uiOperations, () {
    group('fromActivity', () {
      test('reads the operations in order', () {
        final activities = loadA2uiActivities('activity_snapshots');

        final operations = A2uiOperations.fromActivity(activities.last);

        expect(operations.envelopes.map((e) => e.keys.last), [
          'createSurface',
          'updateComponents',
          'updateDataModel',
        ]);
      });

      test('has no operations for a status-only activity', () {
        final activities = loadA2uiActivities('activity_snapshots');

        expect(
          A2uiOperations.fromActivity(activities.first).envelopes,
          isEmpty,
        );
      });

      test('skips operations that are not JSON objects', () {
        final operations = A2uiOperations.fromActivity(
          _activity({
            'a2ui_operations': [
              'nope',
              {
                'version': 'v0.9',
                'deleteSurface': {'surfaceId': 's'},
              },
            ],
          }),
        );

        expect(operations.envelopes, [
          {
            'version': 'v0.9',
            'deleteSurface': {'surfaceId': 's'},
          },
        ]);
      });

      test('drops the routing surfaceId of each operation', () {
        final activities = loadA2uiActivities('a2ui_tool_result');

        final operations = A2uiOperations.fromActivity(activities.first);

        expect(operations.envelopes, hasLength(3));
        for (final envelope in operations.envelopes) {
          expect(envelope.containsKey('surfaceId'), isFalse);
        }
      });

      test('keeps a top-level surfaceId on an envelope that is not an '
          'operation', () {
        final envelope = {'version': '1.0', 'surfaceId': 's', 'other': 1};

        final operations = A2uiOperations.fromActivity(
          _activity({
            'a2ui_operations': [envelope],
          }),
        );

        expect(operations.envelopes, [envelope]);
      });

      test('renames the legacy basic catalog id', () {
        final activities = loadA2uiActivities('a2ui_tool_result');

        final createSurface =
            A2uiOperations.fromActivity(activities.first)
                    .envelopes
                    .first['createSurface']!
                as Map<String, Object?>;

        expect(createSurface, {
          'surfaceId': 'lima',
          'catalogId': BasicCatalog.v0_9Id,
        });
      });

      test('keeps any other catalog id', () {
        final activities = loadA2uiActivities('a2ui_v1_surface');

        final createSurface =
            A2uiOperations.fromActivity(activities.last)
                    .envelopes
                    .first['createSurface']!
                as Map<String, Object?>;

        expect(createSurface['catalogId'], BasicCatalog.v1_0Id);
      });

      test('returns unmodifiable envelopes', () {
        final activities = loadA2uiActivities('a2ui_tool_result');

        final operations = A2uiOperations.fromActivity(activities.first);

        expect(() => operations.envelopes.add({}), throwsUnsupportedError);
        expect(
          () => operations.envelopes.first['version'] = '1.0',
          throwsUnsupportedError,
        );
      });
    });

    group('envelopesAfter', () {
      final activities = loadA2uiActivities('activity_snapshots');
      final painted = A2uiOperations.fromActivity(activities[1]);
      final withData = A2uiOperations.fromActivity(activities[2]);

      test('returns the envelopes a snapshot adds', () {
        expect(withData.envelopesAfter(painted), [withData.envelopes.last]);
      });

      test('returns every envelope after no operations', () {
        expect(
          withData.envelopesAfter(const A2uiOperations([])),
          withData.envelopes,
        );
      });

      test('returns none for the same operations', () {
        expect(withData.envelopesAfter(withData), isEmpty);
      });

      test('returns null for fewer operations', () {
        expect(painted.envelopesAfter(withData), isNull);
      });

      test('returns null when an earlier operation changed', () {
        final changed = A2uiOperations([
          ...withData.envelopes.take(2),
          const {
            'version': 'v0.9',
            'updateDataModel': {
              'surfaceId': 'weather',
              'path': '/',
              'value': {'city': 'Cusco'},
            },
          },
        ]);

        expect(changed.envelopesAfter(withData), isNull);
      });
    });

    test('supports value equality', () {
      final activities = loadA2uiActivities('activity_snapshots');

      expect(
        A2uiOperations.fromActivity(activities.last),
        A2uiOperations([
          for (final envelope in A2uiOperations.fromActivity(
            activities.last,
          ).envelopes)
            Map.of(envelope),
        ]),
      );
    });
  });
}
