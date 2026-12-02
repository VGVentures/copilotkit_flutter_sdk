import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_activity_surfaces.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:flutter/widgets.dart';

/// Renders the A2UI surfaces that the operations of one `a2ui-surface`
/// [activity] build, with [catalogs].
///
/// The view keeps its surfaces while [activity] changes, and applies each
/// new snapshot or delta to them. A payload the processor rejects is
/// reported to [FlutterError.reportError], and the surfaces keep what
/// applied before it.
class A2uiActivityView extends StatefulWidget {
  /// Creates a view of the surfaces of [activity].
  const new({required this.activity, required this.catalogs, super.key});

  /// The `a2ui-surface` activity whose surfaces are shown.
  final ActivityMessage activity;

  /// The catalogs the surfaces are rendered with, in priority order.
  final List<CatalogImplementation> catalogs;

  @override
  State<A2uiActivityView> createState() => _A2uiActivityViewState();
}

class _A2uiActivityViewState extends State<A2uiActivityView> {
  late A2uiActivitySurfaces _surfaces;

  @override
  void initState() {
    super.initState();
    _surfaces = A2uiActivitySurfaces(catalogs: widget.catalogs);
    _apply();
  }

  @override
  void didUpdateWidget(A2uiActivityView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!const ListEquality<CatalogImplementation>().equals(
      oldWidget.catalogs,
      widget.catalogs,
    )) {
      _surfaces.dispose();
      _surfaces = A2uiActivitySurfaces(catalogs: widget.catalogs);
      _apply();
    } else if (oldWidget.activity != widget.activity) {
      _apply();
    }
  }

  void _apply() {
    try {
      _surfaces.apply(A2uiOperations.fromActivity(widget.activity));
    } on A2uiError catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'copilotkit_flutter',
          context: ErrorDescription(
            'while applying the A2UI operations of ${widget.activity.id}',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _surfaces.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = [
      for (final surface in _surfaces.surfaces)
        A2uiSurface(key: ObjectKey(surface), surface: surface),
    ];
    return switch (surfaces) {
      [] => const SizedBox.shrink(),
      [final surface] => surface,
      _ => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: surfaces,
      ),
    };
  }
}
