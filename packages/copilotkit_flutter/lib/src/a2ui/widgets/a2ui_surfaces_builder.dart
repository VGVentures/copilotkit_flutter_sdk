import 'dart:async';

import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_entry.dart';
import 'package:flutter/widgets.dart';

/// Builds a widget from the surfaces of [registry], and builds it again
/// every time they, their statuses or their action statuses change.
class A2uiSurfacesBuilder extends StatefulWidget {
  /// Creates a widget built from the surfaces of [registry] with [builder].
  const new({required this.registry, required this.builder, super.key});

  /// The registry whose surfaces are watched.
  final A2uiSurfaceRegistry registry;

  /// Builds the widget from the surfaces, by surface id.
  ///
  /// Read their statuses from the registry's
  /// [A2uiSurfaceRegistry.statuses], and the statuses of their actions from
  /// [A2uiSurfaceRegistry.actionStatuses].
  final Widget Function(
    BuildContext context,
    Map<String, A2uiSurfaceEntry> surfaces,
  )
  builder;

  @override
  State<A2uiSurfacesBuilder> createState() => _A2uiSurfacesBuilderState();
}

class _A2uiSurfacesBuilderState extends State<A2uiSurfacesBuilder> {
  late List<StreamSubscription<Object?>> _subscriptions;

  @override
  void initState() {
    super.initState();
    _subscriptions = _listen();
  }

  List<StreamSubscription<Object?>> _listen() => [
    widget.registry.stream.listen((_) => setState(() {})),
    widget.registry.statusChanges.listen((_) => setState(() {})),
    widget.registry.actionStatusChanges.listen((_) => setState(() {})),
  ];

  void _cancel() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  @override
  void didUpdateWidget(A2uiSurfacesBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.registry == oldWidget.registry) return;
    _cancel();
    _subscriptions = _listen();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.registry.surfaces);
}
