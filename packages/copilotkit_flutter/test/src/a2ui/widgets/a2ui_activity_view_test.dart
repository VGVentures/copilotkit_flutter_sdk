import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

A2uiActivityView _view(
  ActivityMessage activity, {
  List<CatalogImplementation>? catalogs,
}) => A2uiActivityView(
  activity: activity,
  catalogs: catalogs ?? A2uiActivityRenderer.basicCatalogs,
);

void main() {
  group(A2uiActivityView, () {
    testWidgets('renders nothing while the surface is building', (
      tester,
    ) async {
      final activities = loadA2uiActivities('activity_snapshots');

      await tester.pumpWidget(_app(_view(activities.first)));

      expect(find.byType(A2uiSurface), findsNothing);
    });

    testWidgets('renders a surface of the recorded snapshots', (tester) async {
      final activities = loadA2uiActivities('activity_snapshots');

      for (final activity in activities) {
        await tester.pumpWidget(_app(_view(activity)));
      }

      expect(find.byType(A2uiSurface), findsOneWidget);
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('keeps the surface as snapshots extend it', (tester) async {
      final activities = loadA2uiActivities('activity_snapshots');
      await tester.pumpWidget(_app(_view(activities[1])));
      final element = tester.element(find.byType(A2uiSurface));

      await tester.pumpWidget(_app(_view(activities[2])));

      expect(tester.element(find.byType(A2uiSurface)), same(element));
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('replaces the surface when an earlier operation changes', (
      tester,
    ) async {
      final activity = loadA2uiActivities('activity_snapshots').last;
      final operations = activity.content['a2ui_operations']! as List<Object?>;
      await tester.pumpWidget(_app(_view(activity)));

      await tester.pumpWidget(
        _app(
          _view(
            ActivityMessage(
              id: activity.id,
              activityType: activity.activityType,
              content: {
                'a2ui_operations': [
                  ...operations.take(2),
                  const {
                    'version': 'v0.9',
                    'updateDataModel': {
                      'surfaceId': 'weather',
                      'path': '/',
                      'value': {'city': 'Cusco'},
                    },
                  },
                ],
              },
            ),
          ),
        ),
      );

      expect(find.text('Cusco'), findsOneWidget);
      expect(find.text('Lima'), findsNothing);
    });

    testWidgets('renders v1.0 surfaces', (tester) async {
      final activities = loadA2uiActivities('a2ui_v1_surface');

      await tester.pumpWidget(_app(_view(activities.last)));

      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('renders every surface of an activity', (tester) async {
      final [lima, cusco] = loadA2uiActivities('a2ui_tool_result');
      final both = ActivityMessage(
        id: 'a2ui-surface-call-2',
        activityType: 'a2ui-surface',
        content: {
          'a2ui_operations': [
            ...lima.content['a2ui_operations']! as List<Object?>,
            ...cusco.content['a2ui_operations']! as List<Object?>,
          ],
        },
      );

      await tester.pumpWidget(_app(_view(both)));

      expect(find.byType(A2uiSurface), findsNWidgets(2));
      expect(find.text('Lima'), findsOneWidget);
      expect(find.text('Cusco'), findsOneWidget);
    });

    testWidgets('renders custom components of an app catalog', (tester) async {
      final badge = ComponentImplementation(
        name: 'Badge',
        schema: v0_9.BasicComponents.text.schema,
        builder: (context, node, props, buildChild) =>
            Text('badge: ${props.string('text')}'),
      );
      final catalog = CatalogImplementation(
        id: 'https://example.com/app/catalog.json',
        components: [...v0_9.BasicComponents.all, badge],
        functions: BasicCatalog.v0_9().functions.values.toList(),
        themeSchema: v0_9.BasicComponents.api.themeSchema,
        definitions: v0_9.BasicComponents.api.definitions,
      );
      const activity = ActivityMessage(
        id: 'a2ui-surface-call-4',
        activityType: 'a2ui-surface',
        content: {
          'a2ui_operations': [
            {
              'version': 'v0.9',
              'createSurface': {
                'surfaceId': 'badge',
                'catalogId': 'https://example.com/app/catalog.json',
              },
            },
            {
              'version': 'v0.9',
              'updateComponents': {
                'surfaceId': 'badge',
                'components': [
                  {'id': 'root', 'component': 'Badge', 'text': 'new'},
                ],
              },
            },
          ],
        },
      );

      await tester.pumpWidget(
        _app(
          _view(
            activity,
            catalogs: [catalog, ...A2uiActivityRenderer.basicCatalogs],
          ),
        ),
      );

      expect(find.text('badge: new'), findsOneWidget);
    });

    testWidgets('rebuilds the surfaces when the catalogs change', (
      tester,
    ) async {
      final activity = loadA2uiActivities('activity_snapshots').last;
      await tester.pumpWidget(_app(_view(activity)));
      final surface = tester.widget<A2uiSurface>(find.byType(A2uiSurface));

      await tester.pumpWidget(
        _app(_view(activity, catalogs: [v0_9.basicCatalog()])),
      );

      final rebuilt = tester.widget<A2uiSurface>(find.byType(A2uiSurface));
      expect(rebuilt.surface, isNot(same(surface.surface)));
      expect(find.text('Lima'), findsOneWidget);
    });

    testWidgets('keeps the surfaces for equal catalogs and activity', (
      tester,
    ) async {
      final activity = loadA2uiActivities('activity_snapshots').last;
      await tester.pumpWidget(_app(_view(activity)));
      final surface = tester.widget<A2uiSurface>(find.byType(A2uiSurface));

      await tester.pumpWidget(
        _app(
          _view(
            activity,
            catalogs: List.of(A2uiActivityRenderer.basicCatalogs),
          ),
        ),
      );

      final kept = tester.widget<A2uiSurface>(find.byType(A2uiSurface));
      expect(kept.surface, same(surface.surface));
    });

    testWidgets('reports a rejected payload and renders what applied', (
      tester,
    ) async {
      const activity = ActivityMessage(
        id: 'a2ui-surface-call-5',
        activityType: 'a2ui-surface',
        content: {
          'a2ui_operations': [
            {
              'version': 'v0.9',
              'createSurface': {'surfaceId': 's', 'catalogId': 'unknown'},
            },
          ],
        },
      );

      await tester.pumpWidget(_app(_view(activity)));

      expect(tester.takeException(), isA<A2uiCatalogError>());
      expect(find.byType(A2uiSurface), findsNothing);
    });
  });
}
