import 'dart:async';

import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_entry.dart';
import 'package:flutter/widgets.dart';

/// Builds a widget from the surfaces of [registry], and builds it again
/// every time they change.
class A2uiSurfacesBuilder extends StatefulWidget {
  /// Creates a widget built from the surfaces of [registry] with [builder].
  const new({required this.registry, required this.builder, super.key});

  /// The registry whose surfaces are watched.
  final A2uiSurfaceRegistry registry;

  /// Builds the widget from the surfaces, by surface id.
  final Widget Function(
    BuildContext context,
    Map<String, A2uiSurfaceEntry> surfaces,
  )
  builder;

  @override
  State<A2uiSurfacesBuilder> createState() => _A2uiSurfacesBuilderState();
}

class _A2uiSurfacesBuilderState extends State<A2uiSurfacesBuilder> {
  late StreamSubscription<Object?> _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = _listen();
  }

  StreamSubscription<Object?> _listen() =>
      widget.registry.stream.listen((_) => setState(() {}));

  @override
  void didUpdateWidget(A2uiSurfacesBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.registry == oldWidget.registry) return;
    unawaited(_subscription.cancel());
    _subscription = _listen();
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.registry.surfaces);
}
