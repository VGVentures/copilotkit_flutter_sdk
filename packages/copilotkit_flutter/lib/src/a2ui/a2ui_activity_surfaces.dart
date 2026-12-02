import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';

/// The A2UI surfaces of one `a2ui-surface` activity, built by a
/// `MessageProcessor` of their own.
///
/// A mutable class: [apply] changes the surfaces as the activity changes.
/// When new operations extend the ones applied before, as the middleware's
/// cumulative snapshots do, only the new envelopes are applied, so the
/// surfaces keep their state. Otherwise the surfaces are rebuilt from a new
/// processor. Call [dispose] when the activity is no longer shown.
class A2uiActivitySurfaces {
  /// Creates the surfaces of an activity, rendered with [catalogs].
  new({required List<CatalogImplementation> catalogs})
    : _catalogs = catalogs,
      _processor = MessageProcessor(catalogs: catalogs);

  final List<CatalogImplementation> _catalogs;
  MessageProcessor<ComponentImplementation> _processor;

  /// The operations applied so far, or `null` after a payload was rejected.
  A2uiOperations? _applied = const A2uiOperations([]);

  /// The surfaces the applied operations created, in creation order.
  List<SurfaceModel<ComponentImplementation>> get surfaces =>
      List.unmodifiable(_processor.model.allSurfaces);

  /// Applies [operations], the whole operation list of the activity.
  ///
  /// Throws the processor's [A2uiError] for a payload it rejects. The
  /// surfaces then keep what applied before the error, and the next call
  /// rebuilds them from scratch.
  void apply(A2uiOperations operations) {
    final applied = _applied;
    if (operations == applied) return;
    final added = applied == null ? null : operations.envelopesAfter(applied);
    if (added == null) {
      _processor.dispose();
      _processor = MessageProcessor(catalogs: _catalogs);
    }
    _applied = null;
    _processor.processMessages(added ?? operations.envelopes);
    _applied = operations;
  }

  /// Disposes the processor and its surfaces.
  void dispose() => _processor.dispose();
}
