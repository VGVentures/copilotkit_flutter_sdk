import 'dart:convert';
import 'dart:io';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

/// A runtime on the loopback interface that keeps the body of every run it
/// receives, as it arrives on the wire.
class _Runtime {
  final List<Map<String, Object?>> runs = [];
  late final HttpServer _server;

  Uri get url => Uri.parse('http://127.0.0.1:${_server.port}');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final body = await utf8.decodeStream(request);
      final response = request.response;
      if (request.uri.path == '/info') {
        response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'mode': 'sse'}));
      } else {
        final input = jsonDecode(body) as Map<String, Object?>;
        runs.add(input);
        final ids = {'threadId': input['threadId'], 'runId': input['runId']};
        response
          ..headers.contentType = ContentType.parse('text/event-stream')
          ..write('data: ${jsonEncode({'type': 'RUN_STARTED', ...ids})}\n\n')
          ..write('data: ${jsonEncode({'type': 'RUN_FINISHED', ...ids})}\n\n');
      }
      await response.close();
    });
  }

  Future<void> stop() => _server.close(force: true);
}

/// The real [HttpClient], which flutter_test replaces with one that answers
/// every request with a 400.
class _RealHttp extends HttpOverrides;

void main() {
  group(A2uiCatalogSchema, () {
    final basic = A2uiActivityRenderer.basicCatalogs;

    test('describes its entry with the text the A2UI middleware finds', () {
      // A contract with @ag-ui/a2ui-middleware, not documented API: an edit
      // here breaks A2UI on every runtime.
      expect(
        A2uiCatalogSchema.description,
        'A2UI Component Schema — available components for generating UI '
        'surfaces. Use these component names and properties when creating '
        'A2UI operations.',
      );
      expect(A2uiCatalogSchema.description.codeUnits, contains(0x2014));
    });

    test('turns A2UI on with the a2uiCatalogAvailable prop', () {
      expect(
        A2uiCatalogSchema.catalogAvailableProperty,
        'a2uiCatalogAvailable',
      );
    });

    group('catalog', () {
      test('is the first catalog the protocol accepts', () {
        expect(
          A2uiCatalogSchema(
            catalogs: basic,
            protocol: A2uiProtocol.v1_0,
          ).catalog.id,
          BasicCatalog.v1_0Id,
        );
        expect(
          A2uiCatalogSchema(
            catalogs: basic,
            protocol: A2uiProtocol.v0_9,
          ).catalog.id,
          BasicCatalog.v0_9Id,
        );
      });

      test('prefers an app catalog listed before the basic ones', () {
        final appCatalog = CatalogImplementation(
          id: 'https://example.com/app_catalog.json',
          components: const [],
          protocolVersion: A2uiProtocolVersion.v1_0,
        );

        final schema = A2uiCatalogSchema(
          catalogs: [appCatalog, ...basic],
          protocol: A2uiProtocol.v1_0,
        );

        expect(schema.catalog, same(appCatalog));
        expect(schema.value['catalogId'], appCatalog.id);
      });

      test('throws when no catalog fits the protocol', () {
        final schema = A2uiCatalogSchema(
          catalogs: [basic.first],
          protocol: A2uiProtocol.v1_0,
        );

        expect(() => schema.catalog, throwsStateError);
      });
    });

    test('is valued as the catalog in the shape of the protocol', () {
      for (final protocol in A2uiProtocol.values) {
        final schema = A2uiCatalogSchema(catalogs: basic, protocol: protocol);

        expect(schema.value, protocol.schemaOf(schema.catalog));
      }
    });

    test('compares by catalogs and protocol', () {
      expect(
        A2uiCatalogSchema(catalogs: basic, protocol: A2uiProtocol.v1_0),
        A2uiCatalogSchema(catalogs: [...basic], protocol: A2uiProtocol.v1_0),
      );
      expect(
        A2uiCatalogSchema(catalogs: basic, protocol: A2uiProtocol.v1_0),
        isNot(A2uiCatalogSchema(catalogs: basic, protocol: A2uiProtocol.v0_9)),
      );
    });

    group('on the wire', () {
      late _Runtime runtime;
      late CopilotKitClient client;
      late HttpOverrides? overrides;

      setUp(() async {
        overrides = HttpOverrides.current;
        HttpOverrides.global = _RealHttp();
        runtime = _Runtime();
        await runtime.start();
        client = CopilotKitClient(runtimeUrl: runtime.url);
      });

      tearDown(() async {
        await client.close();
        await runtime.stop();
        HttpOverrides.global = overrides;
      });

      for (final (protocol, catalogId) in [
        (A2uiProtocol.v1_0, BasicCatalog.v1_0Id),
        (A2uiProtocol.v0_9, BasicCatalog.v0_9Id),
      ]) {
        test('reaches the runtime with catalogId at the top of the value '
            '(${protocol.name})', () async {
          final schema = A2uiCatalogSchema(catalogs: basic, protocol: protocol);
          client
            ..addContext(
              AgentContextEntry(
                description: A2uiCatalogSchema.description,
                value: schema.value,
              ),
            )
            ..setProperty(A2uiCatalogSchema.catalogAvailableProperty, true);

          await client.runAgent('default');
          await client.runAgent('default');

          expect(runtime.runs, hasLength(2));
          for (final run in runtime.runs) {
            // The middleware runs JSON.parse(entry.value).catalogId: the
            // value is one JSON encoding of a map, not of a string.
            final entry = (run['context']! as List).single as Map;
            expect(entry['description'], A2uiCatalogSchema.description);
            final value = jsonDecode(entry['value']! as String) as Map;
            expect(value['catalogId'], catalogId);
            expect(value, schema.value);
            expect(run['forwardedProps'], {'a2uiCatalogAvailable': true});
          }
        });
      }
    });
  });
}
