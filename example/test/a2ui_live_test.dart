import 'dart:io';

import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/widgets/a2ui_page.dart';
import 'package:example/a2ui/widgets/item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The A2UI flow of the example against a real runtime and model: three
/// suggestions, two pins, a refresh of the third, and only that card
/// changes.
///
/// Skipped unless `COPILOTKIT_LIVE_RUNTIME_URL` is set, so it never runs on
/// CI (ADR 0015). Start the example runtime with a model key first:
///
/// ```sh
/// ./tool/start_runtime.sh
/// COPILOTKIT_LIVE_RUNTIME_URL=http://localhost:8200/api/copilotkit \
///   flutter test test/a2ui_live_test.dart
/// ```
void main() {
  final url = Platform.environment['COPILOTKIT_LIVE_RUNTIME_URL'];

  group(
    'A2UI example, live',
    skip: url == null ? 'Set COPILOTKIT_LIVE_RUNTIME_URL to run it.' : false,
    () {
      List<ItemCard> cardsOf(WidgetTester tester) =>
          tester.widgetList<ItemCard>(find.byType(ItemCard)).toList();

      /// Pumps in real time until [done] holds or two minutes pass.
      Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
        final deadline = DateTime.now().add(const Duration(minutes: 2));
        while (!done() && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          await tester.pump();
        }
        expect(done(), isTrue, reason: 'timed out');
      }

      testWidgets('refreshes only the third card, keeping the pins', (
        tester,
      ) async {
        // The test binding answers every request with 400; this test talks
        // to the real runtime.
        HttpOverrides.global = null;
        final client = CopilotKitClient(runtimeUrl: Uri.parse(url!));
        addTearDown(client.close);

        await tester.runAsync(() async {
          await tester.pumpWidget(MaterialApp(home: A2uiPage(client: client)));
          await tester.tap(find.byKey(const Key('a2ui_suggestion')));
          await pumpUntil(tester, () => cardsOf(tester).length == 3);
          final agent = client.agent(A2uiPage.agentId);
          await pumpUntil(tester, () => !agent.state.isRunning);
          expect(
            cardsOf(tester).map((card) => card.price),
            everyElement(lessThanOrEqualTo(30)),
          );

          final titles = cardsOf(tester).map((card) => card.title).toList();
          await tester.tap(find.byTooltip('Pin ${titles[0]}'));
          await tester.pump();
          await tester.tap(find.byTooltip('Pin ${titles[1]}'));
          await tester.pump();
          final before = cardsOf(tester);
          await tester.tap(find.byTooltip('Refresh ${titles[2]}'));
          await pumpUntil(tester, () => cardsOf(tester)[2].title != titles[2]);
          await pumpUntil(tester, () => !agent.state.isRunning);

          final after = cardsOf(tester);
          expect(after, hasLength(3));
          expect(after[0], same(before[0]));
          expect(after[1], same(before[1]));
          expect(after.map((card) => card.pinned), [true, true, false]);
          expect(agent.state.error, isNull);
        });
      });
    },
  );
}
