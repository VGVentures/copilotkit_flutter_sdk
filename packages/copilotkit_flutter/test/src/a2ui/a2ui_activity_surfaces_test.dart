import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_activity_surfaces.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/a2ui_fixtures.dart';

void main() {
  group(A2uiActivitySurfaces, () {
    late A2uiActivitySurfaces surfaces;

    setUp(() {
      surfaces = A2uiActivitySurfaces(
        catalogs: A2uiActivityRenderer.basicCatalogs,
      );
    });

    tearDown(() => surfaces.dispose());

    A2uiOperations operationsOf(ActivityMessage activity) =>
        A2uiOperations.fromActivity(activity);

    test('has no surfaces before any operation', () {
      expect(surfaces.surfaces, isEmpty);
    });

    test('replays cumulative snapshots onto one surface', () {
      final activities = loadA2uiActivities('activity_snapshots');

      for (final activity in activities) {
        surfaces.apply(operationsOf(activity));
      }
      surfaces.apply(operationsOf(activities.last));

      final surface = surfaces.surfaces.single;
      expect(surface.id, 'weather');
      expect(surface.dataModel.get('/city'), 'Lima');
    });

    test('keeps the surface when a snapshot extends the last one', () {
      final activities = loadA2uiActivities('activity_snapshots');
      surfaces.apply(operationsOf(activities[1]));
      final painted = surfaces.surfaces.single;

      surfaces.apply(operationsOf(activities[2]));

      expect(surfaces.surfaces.single, same(painted));
    });

    test('rebuilds the surface when an earlier operation changed', () {
      final activities = loadA2uiActivities('activity_snapshots');
      final operations = operationsOf(activities[2]);
      surfaces.apply(operations);
      final first = surfaces.surfaces.single;

      surfaces.apply(
        A2uiOperations([
          ...operations.envelopes.take(2),
          const {
            'version': 'v0.9',
            'updateDataModel': {
              'surfaceId': 'weather',
              'path': '/',
              'value': {'city': 'Cusco'},
            },
          },
        ]),
      );

      final rebuilt = surfaces.surfaces.single;
      expect(rebuilt, isNot(same(first)));
      expect(rebuilt.dataModel.get('/city'), 'Cusco');
    });

    test('renders v1.0 surfaces with the v1.0 basic catalog', () {
      final activities = loadA2uiActivities('a2ui_v1_surface');

      for (final activity in activities) {
        surfaces.apply(operationsOf(activity));
      }

      final surface = surfaces.surfaces.single;
      expect(surface.defaultCatalog?.id, BasicCatalog.v1_0Id);
      expect(surface.dataModel.get('/city'), 'Lima');
    });

    test('throws for a payload it rejects, then rebuilds on the next '
        'apply', () {
      final activities = loadA2uiActivities('activity_snapshots');
      final operations = operationsOf(activities[2]);
      const unknownCatalog = A2uiOperations([
        {
          'version': 'v0.9',
          'createSurface': {'surfaceId': 'other', 'catalogId': 'unknown'},
        },
      ]);
      surfaces.apply(operations);

      expect(
        () => surfaces.apply(
          A2uiOperations([
            ...operations.envelopes,
            ...unknownCatalog.envelopes,
          ]),
        ),
        throwsA(isA<A2uiCatalogError>()),
      );
      surfaces.apply(operations);

      expect(surfaces.surfaces.single.id, 'weather');
    });

    test('returns an unmodifiable list of surfaces', () {
      expect(
        () => surfaces.surfaces.add(surfaces.surfaces.first),
        throwsA(anything),
      );
    });
  });
}
