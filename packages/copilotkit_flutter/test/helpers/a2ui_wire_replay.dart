import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A recorded A2UI fixture in `copilotkit`'s `test/fixtures/a2ui/`, served
/// as the Copilot Runtime it was recorded from.
///
/// [run] answers every HTTP request the SDK makes inside it: `GET /info` with
/// the recorded info, and each POST to a `run` or `connect` route with the
/// SSE stream recorded for the next exchange. So a real [http.Client], the
/// SDK's transport, `ag_ui`'s SSE decoder, the agent's event mapper and the
/// widgets above it all see the recorded wire, while the test steps through
/// it with [serve].
class A2uiWireReplay({
  required final Map<String, Object?> header,
  required final Map<String, Object?> info,
  required final List<A2uiRecordedExchange> exchanges,
}) {
  /// Loads `<runtimeVersion>/<name>.jsonl`.
  factory load(String runtimeVersion, String name) {
    final lines = File('$_root/$runtimeVersion/$name.jsonl')
        .readAsLinesSync()
        .where((line) => line.trim().isNotEmpty)
        .map((line) => jsonDecode(line) as Map<String, Object?>)
        .toList();
    final exchanges = <A2uiRecordedExchange>[];
    for (final line in lines.skip(2)) {
      if (line['request'] case {
        'route': final String route,
        'body': final Map<String, Object?> body,
      }) {
        exchanges.add(A2uiRecordedExchange(route: route, body: body));
      } else {
        exchanges.last.events.add(line);
      }
    }
    return A2uiWireReplay(
      header: lines.first['fixture']! as Map<String, Object?>,
      info: lines[1]['info']! as Map<String, Object?>,
      exchanges: exchanges,
    );
  }

  /// The runtime versions the fixtures are recorded from, oldest first.
  static const runtimeVersions = ['1.79.0', '1.91.0'];

  /// The names of the recorded cases of [runtimeVersion], sorted.
  static List<String> namesOf(String runtimeVersion) =>
      Directory('$_root/$runtimeVersion')
          .listSync()
          .map((entry) => entry.uri.pathSegments.last)
          .where((name) => name.endsWith('.jsonl'))
          .map((name) => name.substring(0, name.length - '.jsonl'.length))
          .toList()
        ..sort();

  static const _root = '../copilotkit/test/fixtures/a2ui';

  /// The bodies the SDK posted, in order.
  final List<Map<String, Object?>> requests = [];

  /// The requests the recording has no answer for, as `METHOD path`.
  final List<String> unexpected = [];

  /// Runs [body] with every [http.Client] the SDK creates answered by this
  /// recording.
  ///
  /// [body] runs in real async, through [WidgetTester.runAsync]: the SDK's
  /// SSE stream never reports its end under the fake async of a widget test,
  /// so a run there never finishes. [serve] and [settle] pump frames as they
  /// go.
  Future<T?> run<T>(WidgetTester tester, Future<T> Function() body) =>
      tester.runAsync(
        () => http.runWithClient(body, () => MockClient.streaming(_handle)),
      );

  /// Lets the SDK's async work run, then pumps a frame.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    await tester.pump();
  }

  /// Waits for the SDK to post the next exchange's request, then streams its
  /// events one at a time, settling after each and calling [onEvent] with
  /// it, and ends the stream.
  Future<void> serve(
    WidgetTester tester, {
    void Function(Map<String, Object?> event)? onEvent,
  }) async {
    final index = _served;
    for (var i = 0; i < 100 && _streams.length <= index; i++) {
      await settle(tester);
    }
    expect(
      _streams.length,
      greaterThan(index),
      reason:
          'the SDK never sent request ${index + 1}; '
          'unexpected: $unexpected',
    );
    _served++;
    final stream = _streams[index];
    for (final event in exchanges[index].events) {
      stream.add(utf8.encode('data: ${jsonEncode(event)}\n\n'));
      await settle(tester);
      onEvent?.call(event);
    }
    await stream.close();
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
  }

  /// Ends every stream still open, so a failed test doesn't hang.
  Future<void> close() async {
    for (final stream in _streams) {
      if (!stream.isClosed) await stream.close();
    }
  }

  int _served = 0;
  final List<StreamController<List<int>>> _streams = [];

  Future<http.StreamedResponse> _handle(
    http.BaseRequest request,
    http.ByteStream body,
  ) async {
    final segments = request.url.pathSegments;
    if (request.method == 'GET' && segments.last == 'info') {
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(info))),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    final index = requests.length;
    if (request.method != 'POST' ||
        index >= exchanges.length ||
        exchanges[index].route != segments.last) {
      unexpected.add('${request.method} ${request.url.path}');
      return http.StreamedResponse(const Stream.empty(), 500);
    }
    requests.add(
      jsonDecode(await body.bytesToString()) as Map<String, Object?>,
    );
    final stream = StreamController<List<int>>();
    _streams.add(stream);
    return http.StreamedResponse(
      stream.stream,
      200,
      headers: {'content-type': 'text/event-stream'},
    );
  }
}

/// A request in an [A2uiWireReplay], and the events the runtime streamed
/// back.
class A2uiRecordedExchange({
  required final String route,
  required final Map<String, Object?> body,
}) {
  /// The raw events of the SSE stream, in order.
  final List<Map<String, Object?>> events = [];
}
