import 'dart:convert';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiProtocol, () {
    final v0_9 = BasicCatalog.v0_9();
    final v1_0 = BasicCatalog.v1_0();

    group('accepts', () {
      test('a v1.0 catalog for v1_0 only', () {
        expect(A2uiProtocol.v1_0.accepts(v1_0), isTrue);
        expect(A2uiProtocol.v0_9.accepts(v1_0), isFalse);
      });

      test('a v0.9 catalog for v0_9 only', () {
        expect(A2uiProtocol.v0_9.accepts(v0_9), isTrue);
        expect(A2uiProtocol.v1_0.accepts(v0_9), isFalse);
      });

      test('a catalog without a protocol version for v0_9', () {
        final catalog = Catalog<ComponentApi, FunctionApi>(
          id: 'https://example.com/catalog.json',
          components: const [],
        );

        expect(A2uiProtocol.v0_9.accepts(catalog), isTrue);
        expect(A2uiProtocol.v1_0.accepts(catalog), isFalse);
      });
    });

    group('schemaOf', () {
      test('is the catalog document for v1_0', () {
        final schema = A2uiProtocol.v1_0.schemaOf(v1_0);

        expect(schema, v1_0.toJson());
        expect(schema['catalogId'], BasicCatalog.v1_0Id);
        expect(schema['protocolVersion'], '1.0');
      });

      test('declares protocol 1.0 for a document that declares none', () {
        final catalog = Catalog<ComponentApi, FunctionApi>(
          id: 'https://example.com/catalog.json',
          components: const [],
          protocolVersion: A2uiProtocolVersion.v1_0,
          declaresProtocolVersion: false,
        );

        final schema = A2uiProtocol.v1_0.schemaOf(catalog);

        expect(catalog.toJson(), isNot(contains('protocolVersion')));
        expect(schema, {...catalog.toJson(), 'protocolVersion': '1.0'});
      });

      test('is the v0.9 inline catalog with its common types for v0_9', () {
        final schema = A2uiProtocol.v0_9.schemaOf(v0_9);
        final inline = v0_9.toV09InlineCatalog();

        expect(schema.keys, [...inline.keys, A2uiProtocol.commonTypesKey]);
        expect({...schema}..remove(A2uiProtocol.commonTypesKey), inline);
        expect(schema['catalogId'], BasicCatalog.v0_9Id);
        expect(schema, isNot(contains('protocolVersion')));
      });

      test('bundles every common type the v0.9 schema references', () {
        final schema = A2uiProtocol.v0_9.schemaOf(v0_9);
        final referenced = RegExp(r'common_types\.json#/\$defs/(\w+)')
            .allMatches(jsonEncode(schema))
            .map((match) => match[1])
            .toSet();

        final bundle = schema[A2uiProtocol.commonTypesKey]! as Map;
        final definitions = bundle[r'$defs']! as Map<String, Object?>;
        expect(referenced, contains('ComponentCommon'));
        expect(definitions.keys, containsAll(referenced));
      });
    });
  });
}
