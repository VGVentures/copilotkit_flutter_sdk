import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/a2ui_fixtures.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group(A2uiActivityRenderer, () {
    test('renders the a2ui-surface activity type', () {
      expect(A2uiActivityRenderer.activityType, 'a2ui-surface');
    });

    test('registers the v0.9 and v1.0 basic catalogs by default', () {
      expect(A2uiActivityRenderer.basicCatalogs.map((c) => c.id), [
        BasicCatalog.v0_9Id,
        BasicCatalog.v1_0Id,
      ]);
    });

    testWidgets('renders a2ui-surface activities with the basic catalogs', (
      tester,
    ) async {
      final activity = loadA2uiActivities('activity_snapshots').last;

      await tester.pumpWidget(
        _app(A2uiActivityRenderer(child: ActivityWidget(activity: activity))),
      );

      expect(find.byType(A2uiSurface), findsOneWidget);
      expect(find.text('Lima'), findsOneWidget);
      expect(
        tester.widget<A2uiActivityView>(find.byType(A2uiActivityView)).catalogs,
        A2uiActivityRenderer.basicCatalogs,
      );
    });

    testWidgets('renders with the given catalogs', (tester) async {
      final activity = loadA2uiActivities('activity_snapshots').last;
      final catalogs = [...A2uiActivityRenderer.basicCatalogs];

      await tester.pumpWidget(
        _app(
          A2uiActivityRenderer(
            catalogs: catalogs,
            child: ActivityWidget(activity: activity),
          ),
        ),
      );

      expect(
        tester.widget<A2uiActivityView>(find.byType(A2uiActivityView)).catalogs,
        same(catalogs),
      );
    });

    testWidgets('leaves other activity types alone', (tester) async {
      await tester.pumpWidget(
        _app(
          A2uiActivityRenderer(
            child: ActivityWidget(
              activity: const ActivityMessage(
                id: 'progress-1',
                activityType: 'progress',
                content: {'step': 'done'},
              ),
            ),
          ),
        ),
      );

      expect(find.byType(A2uiActivityView), findsNothing);
    });
  });
}
