import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_protocol.dart';
import 'package:equatable/equatable.dart';

/// The A2UI catalog a client advertises to the agent: one of the [catalogs]
/// it renders, in the shape [protocol] calls for.
///
/// The CopilotKit runtime reads it from the run's context: an entry whose
/// description is [description] and whose value is [value]. Its A2UI
/// middleware then stamps the [catalog]'s id on every surface it creates,
/// and, from runtime 1.91, generates the surfaces in [protocol]. The runtime
/// turns the middleware on for a run whose forwarded props set
/// [catalogAvailableProperty] to `true`, unless its own `a2ui` config does.
class const A2uiCatalogSchema({
  /// The catalogs the client renders, in priority order.
  required final List<CatalogImplementation> catalogs,

  /// The protocol version the agent generates surfaces in.
  required final A2uiProtocol protocol,
}) extends Equatable {
  /// Creates the schema of the first of [catalogs] that [protocol] accepts.
  this;

  /// The description of the context entry that carries the schema.
  ///
  /// `@ag-ui/a2ui-middleware` finds the entry by this exact text, em dash
  /// included, so it must not change.
  static const description =
      'A2UI Component Schema — available components for generating UI '
      'surfaces. Use these component names and properties when creating A2UI '
      'operations.';

  /// The forwarded prop that tells the runtime the client advertises a
  /// catalog, so it turns A2UI on for the run.
  static const catalogAvailableProperty = 'a2uiCatalogAvailable';

  /// The catalog the agent is told about: the first of [catalogs] that
  /// [protocol] accepts.
  ///
  /// Being one of [catalogs], it always renders the surfaces the agent
  /// creates with it. Throws a [StateError] when no catalog fits [protocol].
  CatalogImplementation get catalog => catalogs.firstWhere(
    protocol.accepts,
    orElse: () => throw StateError(
      'None of the A2UI catalogs is written for protocol ${protocol.name}.',
    ),
  );

  /// The value of the context entry: [catalog] in the shape of [protocol],
  /// with its id at the top level under `catalogId`.
  ///
  /// Each call builds a new map, and the basic catalog alone is close to
  /// 30 KB of JSON, so keep the result rather than calling it on every
  /// build.
  Map<String, Object?> get value => protocol.schemaOf(catalog);

  @override
  List<Object?> get props => [catalogs, protocol];
}
