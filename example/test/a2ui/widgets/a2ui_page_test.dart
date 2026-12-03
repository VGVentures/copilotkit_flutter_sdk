import 'dart:convert';

import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/item_catalog.dart';
import 'package:example/a2ui/widgets/a2ui_page.dart';
import 'package:example/a2ui/widgets/item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/a2ui_wire_replay.dart';

void main() {
  group(A2uiPage, () {
    final runtimeUrl = Uri.parse('http://runtime.test/api/copilotkit');

    List<ItemCard> cardsOf(WidgetTester tester) =>
        tester.widgetList<ItemCard>(find.byType(ItemCard)).toList();

    for (final version in A2uiWireReplay.runtimeVersions) {
      testWidgets('replays the item flow recorded from runtime $version: the '
          'list renders, the action carries the pins and the filter, and '
          'only the third card rebuilds', (tester) async {
        final replay = A2uiWireReplay.load(version, 'item_refresh');
        addTearDown(replay.close);
        final clientErrors = <Object>[];
        late List<ItemCard> beforeRefresh;

        await replay.run(tester, () async {
          final client = CopilotKitClient(
            runtimeUrl: runtimeUrl,
            onError: (error, _) => clientErrors.add(error),
          );
          addTearDown(client.close);
          await tester.pumpWidget(MaterialApp(home: A2uiPage(client: client)));

          await tester.tap(find.byKey(const Key('a2ui_suggestion')));
          await replay.serve(tester);

          expect(cardsOf(tester).map((card) => (card.title, card.price)), [
            ('Lamp', 24),
            ('Mug', 12),
            ('Plant', 28),
          ]);
          expect(find.text(r'Up to $30'), findsOneWidget);

          await tester.tap(find.byTooltip('Pin Lamp'));
          await tester.pump();
          await tester.tap(find.byTooltip('Pin Mug'));
          tester.widget<Slider>(find.byType(Slider)).onChanged!(25);
          await tester.pump();
          expect(find.text(r'Up to $25'), findsOneWidget);
          beforeRefresh = cardsOf(tester);
          expect(beforeRefresh.map((card) => card.pinned), [true, true, false]);

          await tester.tap(find.byTooltip('Refresh Plant'));
          await replay.serve(tester);
        });

        expect(replay.unexpected, isEmpty);
        expect(clientErrors, isEmpty);
        expect(replay.requests, hasLength(2));
        final catalog = replay.requests.first['context']! as List<Object?>;
        expect(
          catalog.map(
            (entry) => (jsonDecode(
              (entry! as Map<String, Object?>)['value']! as String,
            ) as Map<String, Object?>)['catalogId'],
          ),
          contains(ItemCatalog.id),
        );
        final props = replay.requests.last['forwardedProps']!;
        expect(props, {
          'a2uiCatalogAvailable': true,
          'a2uiAction': {
            'userAction': {
              'name': 'refresh_item',
              'surfaceId': 'items',
              'sourceComponentId': 'card-2',
              'timestamp': isA<String>(),
              'context': {
                'itemIndex': 2,
                'pinnedIds': ['a', 'b'],
                'filterMax': 25,
              },
            },
          },
        });

        final afterRefresh = cardsOf(tester);
        expect(afterRefresh[0], same(beforeRefresh[0]));
        expect(afterRefresh[1], same(beforeRefresh[1]));
        expect(afterRefresh[2], isNot(same(beforeRefresh[2])));
        expect(afterRefresh.map((card) => (card.title, card.pinned)), [
          ('Lamp', true),
          ('Mug', true),
          ('Fern', false),
        ]);
        expect(
          find.text(r'I swapped the plant for a fern under $25.'),
          findsOneWidget,
        );
      });
    }
  });
}
