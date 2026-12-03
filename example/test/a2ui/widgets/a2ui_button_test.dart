import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/widgets/a2ui_button.dart';
import 'package:example/a2ui/widgets/a2ui_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiButton, () {
    testWidgets('opens the A2UI page on the same client', (tester) async {
      final client = CopilotKitClient(runtimeUrl: Uri.parse('http://x/api'));
      addTearDown(client.close);
      final observer = _RouteNames();

      await tester.pumpWidget(
        CopilotKit.value(
          client: client,
          child: MaterialApp(
            navigatorObservers: [observer],
            home: Scaffold(appBar: AppBar(actions: const [A2uiButton()])),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_a2ui')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<A2uiPage>(find.byType(A2uiPage)).client,
        same(client),
      );
      expect(observer.names, contains('/a2ui'));
    });
  });
}

class _RouteNames extends NavigatorObserver {
  final List<String?> names = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      names.add(route.settings.name);
}
