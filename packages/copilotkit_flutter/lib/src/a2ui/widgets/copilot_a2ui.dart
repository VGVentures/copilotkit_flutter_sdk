import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_action_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_catalog_schema.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_protocol.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_status.dart';
import 'package:copilotkit_flutter/src/a2ui/widgets/a2ui_activity_renderer.dart';
import 'package:copilotkit_flutter/src/client/client.dart';
import 'package:copilotkit_flutter/src/context/context.dart';
import 'package:flutter/widgets.dart';

/// Turns A2UI on for the agent while this widget is mounted: it advertises
/// one of [catalogs] to the agent, and renders the surfaces the agent creates
/// with [catalogs] in [child].
///
/// On the nearest [CopilotKit] client, it adds the context entry of an
/// [A2uiCatalogSchema] and sets its
/// [A2uiCatalogSchema.catalogAvailableProperty] forwarded prop, so the
/// runtime turns its A2UI middleware on, gives the agent its `render_a2ui`
/// tool, and stamps the advertised catalog's id on the surfaces it creates.
/// It removes both on dispose. Below it, an [A2uiActivityRenderer] with the
/// same [catalogs] renders the `a2ui-surface` activities, and sends the
/// actions the user takes on them to the agent:
///
/// ```dart
/// CopilotA2ui(
///   protocol: A2uiProtocol.v1_0, // CopilotKit runtime 1.91 or later
///   catalogs: catalogs, // e.g. [appCatalog, ...basicCatalogs]
///   child: const ChatPage(),
/// )
/// ```
///
/// Put one above the chat, below [CopilotKit]. The context entry and the
/// prop go to every agent of the client. Every run carries the advertised
/// catalog's schema, so a catalog with only the components the app uses
/// costs fewer tokens; the basic catalog alone is close to 30 KB.
class const CopilotA2ui({
  /// The protocol version the agent generates surfaces in.
  ///
  /// [A2uiProtocol.v1_0] needs CopilotKit runtime 1.91 or later; use
  /// [A2uiProtocol.v0_9] with earlier runtimes.
  required final A2uiProtocol protocol,

  /// The subtree where the agent's surfaces render.
  required final Widget child,

  /// The catalogs the surfaces are rendered with, in priority order, or
  /// `null` for [A2uiActivityRenderer.basicCatalogs].
  ///
  /// The first one that [protocol] accepts is the one advertised. Create the
  /// list once, outside `build`: a list with different catalogs advertises
  /// and renders them again.
  final List<CatalogImplementation>? catalogs,

  /// Builds what a surface shows while it is building or retrying, as
  /// [A2uiActivityRenderer.building] does.
  final Widget Function(BuildContext context, A2uiSurfaceStatus status)?
  building,

  /// Builds what a surface that failed shows, as
  /// [A2uiActivityRenderer.failed] does.
  final Widget Function(BuildContext context, A2uiSurfaceFailed status)? failed,

  /// Builds what a surface that was rejected shows, as
  /// [A2uiActivityRenderer.rejected] does.
  final Widget Function(BuildContext context, A2uiSurfaceRejected status)?
  rejected,

  /// Builds the row under a surface whose last action is pending, failed
  /// or dropped, as [A2uiActivityRenderer.action] does.
  final Widget Function(BuildContext context, A2uiActionStatus status)? action,

  /// Whether the errors of the surfaces are sent to the agent, as
  /// [A2uiActivityRenderer.reportErrorsToAgent] says. Off by default.
  final bool reportErrorsToAgent = false,

  super.key,
}) extends StatefulWidget {
  /// Creates a widget that turns A2UI on while mounted.
  this;

  @override
  State<CopilotA2ui> createState() => _CopilotA2uiState();
}

class _CopilotA2uiState extends State<CopilotA2ui> {
  /// The client the forwarded prop was set on, so only it is changed.
  CopilotKitClient? _client;

  /// The value of the context entry, built once per protocol and catalogs.
  late Map<String, Object?> _value = _schema.value;

  A2uiCatalogSchema get _schema => A2uiCatalogSchema(
    catalogs: widget.catalogs ?? A2uiActivityRenderer.basicCatalogs,
    protocol: widget.protocol,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final client = CopilotKit.of(context);
    if (client == _client) return;
    _removeProperty();
    _client = client
      ..setProperty(A2uiCatalogSchema.catalogAvailableProperty, true);
  }

  @override
  void didUpdateWidget(CopilotA2ui oldWidget) {
    super.didUpdateWidget(oldWidget);
    final catalogsChanged = !const ListEquality<CatalogImplementation>().equals(
      widget.catalogs,
      oldWidget.catalogs,
    );
    if (catalogsChanged || widget.protocol != oldWidget.protocol) {
      _value = _schema.value;
    }
  }

  void _removeProperty() =>
      _client?.removeProperty(A2uiCatalogSchema.catalogAvailableProperty);

  @override
  void dispose() {
    _removeProperty();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CopilotContext(
    description: A2uiCatalogSchema.description,
    value: _value,
    child: A2uiActivityRenderer(
      catalogs: widget.catalogs,
      building: widget.building,
      failed: widget.failed,
      rejected: widget.rejected,
      action: widget.action,
      reportErrorsToAgent: widget.reportErrorsToAgent,
      child: widget.child,
    ),
  );
}
