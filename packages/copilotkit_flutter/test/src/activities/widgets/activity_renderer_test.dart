import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ActivityMessage _activity(
  String activityType, {
  String id = 'act-1',
  Map<String, Object?> content = const {},
}) => ActivityMessage(id: id, activityType: activityType, content: content);

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group(ActivityRenderer, () {
    testWidgets('renders an activity with the builder for its type', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          ActivityRenderer(
            activityType: 'progress',
            builder: (context, activity) =>
                Text('step ${activity.content['step']}'),
            child: ActivityWidget(
              activity: _activity('progress', content: const {'step': 'one'}),
            ),
          ),
        ),
      );

      expect(find.text('step one'), findsOneWidget);
    });

    testWidgets('renders each type with its own builder', (tester) async {
      await tester.pumpWidget(
        _app(
          ActivityRenderer(
            activityType: 'progress',
            builder: (context, activity) => const Text('progress'),
            child: ActivityRenderer(
              activityType: 'a2ui-surface',
              builder: (context, activity) => const Text('surface'),
              child: Column(
                children: [
                  ActivityWidget(activity: _activity('progress')),
                  ActivityWidget(
                    activity: _activity('a2ui-surface', id: 'act-2'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('progress'), findsOneWidget);
      expect(find.text('surface'), findsOneWidget);
    });

    testWidgets('the nearest builder for a type wins', (tester) async {
      await tester.pumpWidget(
        _app(
          ActivityRenderer(
            activityType: 'progress',
            builder: (context, activity) => const Text('outer'),
            child: ActivityRenderer(
              activityType: 'progress',
              builder: (context, activity) => const Text('inner'),
              child: ActivityWidget(activity: _activity('progress')),
            ),
          ),
        ),
      );

      expect(find.text('inner'), findsOneWidget);
    });

    testWidgets('rebuilds with a new builder', (tester) async {
      Widget build(String label) => _app(
        ActivityRenderer(
          activityType: 'progress',
          builder: (context, activity) => Text(label),
          child: ActivityWidget(activity: _activity('progress')),
        ),
      );
      await tester.pumpWidget(build('first'));

      await tester.pumpWidget(build('second'));

      expect(find.text('second'), findsOneWidget);
    });
  });
}
