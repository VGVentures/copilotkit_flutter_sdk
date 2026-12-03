import 'dart:convert';
import 'dart:io';

import 'package:ag_ui/ag_ui.dart';

/// A JSONL fixture of raw AG-UI events from `test/fixtures/`.
///
/// The first line is a `{"fixture": {...}}` header saying whether the events
/// were `recorded` from a runtime or written by hand (`synthetic`).
class Fixture({
  required final Map<String, Object?> header,
  required final List<Map<String, Object?>> rawEvents,
}) {
  /// Every event `ag_ui` can decode, in order. Undecodable events are
  /// skipped, like `AgUiTransport` does.
  late final List<BaseEvent> events = [
    for (final json in rawEvents) ?_decode(json),
  ];

  /// Raw events `ag_ui` can't decode.
  late final List<Map<String, Object?>> undecodable = [
    for (final json in rawEvents)
      if (_decode(json) == null) json,
  ];

  /// Whether the events were written by hand rather than recorded.
  bool get isSynthetic => header['source'] == 'synthetic';
}

/// Loads `test/fixtures/<name>.jsonl`.
Fixture loadFixture(String name) {
  final lines = File('test/fixtures/$name.jsonl')
      .readAsLinesSync()
      .where((line) => line.trim().isNotEmpty)
      .map((line) => jsonDecode(line) as Map<String, Object?>)
      .toList();
  return Fixture(
    header: lines.first['fixture']! as Map<String, Object?>,
    rawEvents: lines.skip(1).toList(),
  );
}

BaseEvent? _decode(Map<String, Object?> json) {
  try {
    return const EventDecoder().decodeJson(json);
  } on DecodingError {
    return null;
  }
}

/// A recorded A2UI fixture from `test/fixtures/a2ui/<runtime version>/`,
/// written by `example/tool/runtime/record-a2ui.ts`.
///
/// After the header, an `{"info": {...}}` line holds the runtime's
/// `GET /info`. Each `{"request": {"route", "body"}}` line is a POST the
/// client made to the runtime's `run` or `connect` route, and the events
/// after it, up to the next request, are its SSE stream.
class A2uiRecording({
  required final Map<String, Object?> header,
  required final Map<String, Object?> info,
  required final List<A2uiExchange> exchanges,
}) {
  /// Loads `test/fixtures/a2ui/<runtimeVersion>/<name>.jsonl`.
  factory load(String runtimeVersion, String name) {
    final lines = File('test/fixtures/a2ui/$runtimeVersion/$name.jsonl')
        .readAsLinesSync()
        .where((line) => line.trim().isNotEmpty)
        .map((line) => jsonDecode(line) as Map<String, Object?>)
        .toList();
    final exchanges = <A2uiExchange>[];
    for (final line in lines.skip(2)) {
      if (line['request'] case final Map<String, Object?> request) {
        exchanges.add(
          A2uiExchange(
            route: request['route']! as String,
            body: request['body']! as Map<String, Object?>,
            rawEvents: [],
          ),
        );
      } else {
        exchanges.last.rawEvents.add(line);
      }
    }
    return A2uiRecording(
      header: lines.first['fixture']! as Map<String, Object?>,
      info: lines[1]['info']! as Map<String, Object?>,
      exchanges: exchanges,
    );
  }

  /// The runtime versions the fixtures are recorded from, oldest first.
  static const runtimeVersions = ['1.79.0', '1.91.0'];

  /// The names of the recorded cases of [runtimeVersion], sorted.
  static List<String> namesOf(String runtimeVersion) =>
      Directory('test/fixtures/a2ui/$runtimeVersion')
          .listSync()
          .map((entry) => entry.uri.pathSegments.last)
          .where((name) => name.endsWith('.jsonl'))
          .map((name) => name.substring(0, name.length - '.jsonl'.length))
          .toList()
        ..sort();

  /// Every event of every exchange, in order.
  List<BaseEvent> get events => [
    for (final exchange in exchanges) ...exchange.events,
  ];
}

/// A request a recorded client made, and the events the runtime streamed
/// back.
class A2uiExchange({
  required final String route,
  required final Map<String, Object?> body,
  required final List<Map<String, Object?>> rawEvents,
}) {
  /// The events `ag_ui` decodes, in order.
  List<BaseEvent> get events => [for (final json in rawEvents) ?_decode(json)];

  /// Raw events `ag_ui` can't decode.
  List<Map<String, Object?>> get undecodable => [
    for (final json in rawEvents)
      if (_decode(json) == null) json,
  ];
}
