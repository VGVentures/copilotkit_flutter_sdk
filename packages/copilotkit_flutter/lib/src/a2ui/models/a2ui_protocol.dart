import 'package:a2ui_core/a2ui_core.dart';

/// The A2UI protocol version a client asks the agent to generate surfaces in.
///
/// The CopilotKit runtime's A2UI middleware reads it from the catalog the
/// client advertises, and only runtimes from 1.91 (`@ag-ui/a2ui-middleware`
/// 0.0.16) generate [v1_0]. Earlier runtimes always generate [v0_9].
enum A2uiProtocol {
  /// A2UI v0.9, which every runtime with A2UI generates.
  ///
  /// The catalog is advertised in the v0.9 inline catalog shape, with the
  /// v0.9 `common_types.json` definitions its components reference.
  v0_9,

  /// A2UI 1.0, which needs CopilotKit runtime 1.91 or later.
  ///
  /// The catalog is advertised as its catalog document, with
  /// `protocolVersion` `1.0`. A runtime before 1.91 ignores the version and
  /// generates v0.9 envelopes for the 1.0 catalog, which the client rejects.
  v1_0;

  /// The key of the common types bundle in a v0.9 catalog's schema.
  static const commonTypesKey = 'common_types.json';

  /// Whether [catalog] is written for this protocol version.
  ///
  /// A catalog that declares no protocol version is a v0.9 catalog.
  bool accepts(Catalog<ComponentApi, FunctionApi> catalog) {
    final isV1_0 =
        catalog.protocolVersion?.isAtLeast(A2uiProtocolVersion.v1_0) ?? false;
    return isV1_0 == (this == v1_0);
  }

  /// The schema of [catalog] that the agent receives for this protocol
  /// version, a JSON object with the catalog's id under `catalogId`.
  ///
  /// For [v1_0], the catalog document, `catalog.toJson()`, with
  /// `protocolVersion` `1.0` when the document declares none. For [v0_9],
  /// the v0.9 inline catalog, `catalog.toV09InlineCatalog()`, with the
  /// `common_types.json` definitions it references under [commonTypesKey].
  Map<String, Object?> schemaOf(Catalog<ComponentApi, FunctionApi> catalog) =>
      switch (this) {
        // The document's own protocolVersion, when it declares one, wins.
        v1_0 => {'protocolVersion': '1.0', ...catalog.toJson()},
        v0_9 => {
          ...catalog.toV09InlineCatalog(),
          commonTypesKey: {
            // a2ui_core keeps the common types document internal, and
            // copilotkit_flutter pins it to an exact version, so an upgrade
            // that moves it fails this package's tests rather than an app's.
            // ignore: invalid_use_of_internal_member
            r'$defs': catalog.commonTypesSchema[r'$defs'],
          },
        },
      };
}
