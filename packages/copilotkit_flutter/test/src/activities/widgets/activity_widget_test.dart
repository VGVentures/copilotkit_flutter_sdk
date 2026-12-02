import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ActivityMessage _activity(Map<String, Object?> content) =>
    ActivityMessage(id: 'act-1', activityType: 'progress', content: content);

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

class const _Counter(final String label) extends StatefulWidget {
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => setState(() => _count++),
      child: Text('${widget.label} $_count'),
    );
  }
}

void main() {
  group(ActivityWidget, () {
    testWidgets('renders nothing for a type without a renderer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          ActivityRenderer(
            activityType: 'other',
            builder: (context, activity) => const Text('other'),
            child: ActivityWidget(activity: _activity(const {})),
          ),
        ),
      );

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('renders nothing without any renderer', (tester) async {
      await tester.pumpWidget(_app(ActivityWidget(activity: _activity({}))));

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('is keyed by the message id', (tester) async {
      expect(
        ActivityWidget(activity: _activity(const {})).key,
        const ValueKey('act-1'),
      );
    });

    testWidgets('keeps builder state while the activity updates', (
      tester,
    ) async {
      Widget build(String step) => _app(
        ActivityRenderer(
          activityType: 'progress',
          builder: (context, activity) =>
              _Counter('${activity.content['step']}'),
          child: ActivityWidget(activity: _activity({'step': step})),
        ),
      );
      await tester.pumpWidget(build('building'));
      await tester.tap(find.text('building 0'));
      await tester.pump();

      await tester.pumpWidget(build('ready'));

      expect(find.text('ready 1'), findsOneWidget);
    });

    testWidgets('keeps builder state when scrolled off-screen and back', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          ActivityRenderer(
            activityType: 'progress',
            builder: (context, activity) => const _Counter('count'),
            child: ListView(
              children: [
                ActivityWidget(activity: _activity(const {})),
                for (var i = 0; i < 50; i++)
                  SizedBox(height: 100, child: Text('row $i')),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('count 0'));
      await tester.pump();

      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, 3000));
      await tester.pump();

      expect(find.text('count 1'), findsOneWidget);
    });
  });
}
