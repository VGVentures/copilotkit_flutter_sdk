import 'dart:async';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_entry.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_error.dart';

/// The A2UI surfaces of one agent's thread, built from the agent's
/// `a2ui-surface` activities with one `MessageProcessor`.
///
/// A mutable class: it follows the [CopilotAgent]'s state and keeps
/// [surfaces] up to date until [close]. A surface belongs to the thread, not
/// to the activity that created it, so a later activity, in the same turn or
/// a later one, updates it in place: its [SurfaceModel] stays the same and
/// only the widgets bound to the changed data rebuild.
///
/// Each new or changed activity applies in message order:
///
/// - Its operations are read as [A2uiOperations], without routing ids.
/// - When they extend the ones applied before for the same message, as
///   cumulative snapshots do, only the new envelopes apply.
/// - A surface's operations that match, as canonical JSON, the last ones
///   applied for the same message and surface are skipped.
/// - A `createSurface` for a surface that exists is dropped; one that names
///   another catalog is rejected with an [A2uiIntegrityError].
/// - Each surface's operations apply on their own. An [A2uiError] goes to
///   [errors] and leaves the other surfaces alone.
///
/// The surfaces are rebuilt from scratch when the agent moves to another
/// thread (empty until the new thread's history arrives), and when an
/// activity it applied is gone or the activities change order, as when a
/// `MESSAGES_SNAPSHOT` replaces the conversation. History that holds the
/// same activities leaves the surfaces as they are.
class A2uiSurfaceRegistry {
  /// Creates the registry of [agent]'s surfaces, rendered with `catalogs`,
  /// and applies the activities the agent already holds.
  ///
  /// It follows the agent's [CopilotAgent.stream] until [close], or until
  /// the agent is closed with its client. Every error also goes to
  /// `onError` when given, including those of the activities applied here,
  /// before anyone can listen to [errors].
  new({required CopilotAgent agent, required this._catalogs, this._onError}) {
    _ingest(agent.state);
    _subscription = agent.stream.listen(
      _ingest,
      onDone: () => unawaited(close()),
    );
  }

  final List<CatalogImplementation> _catalogs;
  final void Function(A2uiSurfaceError error)? _onError;
  late final StreamSubscription<CopilotAgentState> _subscription;
  final _surfaceChanges =
      StreamController<Map<String, A2uiSurfaceEntry>>.broadcast();
  final _errors = StreamController<A2uiSurfaceError>.broadcast();

  /// The thread whose activities were applied, or `null` before the first.
  String? _threadId;

  /// The processor of the thread's surfaces, created by the first operation.
  MessageProcessor<ComponentImplementation>? _processor;

  /// The `a2ui-surface` activities seen, by id, in message order.
  final _activities = <String, ActivityMessage>{};

  /// The operations of each activity, by id, once all of them applied.
  final _applied = <String, A2uiOperations>{};

  /// The canonical JSON of the operations applied to each surface, by
  /// activity id and surface id.
  final _appliedJson = <(String, String?), String>{};

  /// Where each live surface was created and last changed, by surface id.
  final _placements =
      <String, ({String ownerId, String lastUpdatedId, int turn})>{};

  /// The activity being applied and its turn, while one is.
  ({String messageId, int turn})? _applying;

  Map<String, A2uiSurfaceEntry> _surfaces = const {};

  /// The live surfaces of the thread, by surface id, in creation order.
  Map<String, A2uiSurfaceEntry> get surfaces => _surfaces;

  /// Every new [surfaces], when a surface is created, deleted or changes
  /// placement, from the moment of listening.
  ///
  /// A change inside a surface, like new data, is not a new value: the
  /// [SurfaceModel] notifies its widgets itself.
  Stream<Map<String, A2uiSurfaceEntry>> get stream => _surfaceChanges.stream;

  /// The errors raised while applying operations, from the moment of
  /// listening.
  Stream<A2uiSurfaceError> get errors => _errors.stream;

  /// Whether [close] has been called.
  bool get isClosed => _surfaceChanges.isClosed;

  /// Stops following the agent and disposes the surfaces.
  Future<void> close() async {
    if (isClosed) return;
    _reset();
    _surfaces = const {};
    await _subscription.cancel();
    await _surfaceChanges.close();
    await _errors.close();
  }

  void _ingest(CopilotAgentState state) {
    if (state.threadId != _threadId) {
      _reset();
      _threadId = state.threadId;
    }
    var turn = 0;
    final activities = <({ActivityMessage activity, int turn})>[];
    for (final message in state.messages) {
      if (message is UserMessage) turn++;
      if (message case ActivityMessage(
        activityType: A2uiOperations.activityType,
      )) {
        activities.add((activity: message, turn: turn));
      }
    }
    final seen = _activities.keys.toList();
    final ids = [for (final (:activity, turn: _) in activities) activity.id];
    if (!const ListEquality<String>().equals(
      ids.take(seen.length).toList(),
      seen,
    )) {
      _reset();
    }
    for (final (:activity, :turn) in activities) {
      if (_activities[activity.id] == activity) continue;
      _activities[activity.id] = activity;
      _apply(activity, turn);
    }
    _publish();
  }

  /// Applies the operations of [activity], in the turn [turn], surface by
  /// surface.
  void _apply(ActivityMessage activity, int turn) {
    final operations = A2uiOperations.fromActivity(activity);
    final previous = _applied.remove(activity.id);
    final added = A2uiOperations(
      (previous == null ? null : operations.envelopesAfter(previous)) ??
          operations.envelopes,
    );
    var appliedAll = true;
    for (final surfaceId in operations.surfaceIds) {
      final key = (activity.id, surfaceId);
      final json = operations.forSurface(surfaceId).canonicalJson;
      if (_appliedJson[key] == json) continue;
      _appliedJson.remove(key);
      _applying = (messageId: activity.id, turn: turn);
      if (_applySurface(activity.id, surfaceId, added.forSurface(surfaceId))) {
        _appliedJson[key] = json;
      } else {
        appliedAll = false;
      }
      _applying = null;
    }
    if (appliedAll) _applied[activity.id] = operations;
  }

  /// Applies [operations] to the surface [surfaceId], and returns whether
  /// they all applied.
  bool _applySurface(
    String messageId,
    String? surfaceId,
    A2uiOperations operations,
  ) {
    final processor = _processor ??= _createProcessor();
    final existing = surfaceId == null
        ? null
        : processor.model.getSurface(surfaceId);
    try {
      if (existing == null) {
        processor.processMessages(operations.envelopes);
      } else {
        final catalogId = existing.defaultCatalog?.id;
        if (operations.createsSurface && operations.catalogId != catalogId) {
          throw A2uiIntegrityError(
            'Surface $surfaceId already exists with the catalog $catalogId, '
            'not ${operations.catalogId}.',
            surfaceId: surfaceId,
          );
        }
        processor.processMessages(operations.withoutCreateSurface.envelopes);
      }
    } on A2uiError catch (error, stackTrace) {
      final surfaceError = A2uiSurfaceError(
        messageId: messageId,
        error: error,
        surfaceId: error.surfaceId ?? surfaceId,
        stackTrace: stackTrace,
      );
      _onError?.call(surfaceError);
      _errors.add(surfaceError);
      return false;
    }
    if (_placements[surfaceId] case final placement?) {
      _placements[surfaceId!] = (
        ownerId: placement.ownerId,
        lastUpdatedId: messageId,
        turn: _applying!.turn,
      );
    }
    return true;
  }

  MessageProcessor<ComponentImplementation> _createProcessor() {
    final processor = MessageProcessor<ComponentImplementation>(
      catalogs: _catalogs,
    );
    processor.model.onSurfaceCreated.subscribe((surface) {
      final (:messageId, :turn) = _applying!;
      _placements[surface.id] = (
        ownerId: messageId,
        lastUpdatedId: messageId,
        turn: turn,
      );
    });
    processor.model.onSurfaceDeleted.subscribe(_placements.remove);
    return processor;
  }

  /// Disposes the processor and forgets every activity applied.
  void _reset() {
    _processor?.dispose();
    _processor = null;
    _activities.clear();
    _applied.clear();
    _appliedJson.clear();
    _placements.clear();
  }

  void _publish() {
    final latestTurns = _placements.values.map((placement) => placement.turn);
    final surfaces = Map<String, A2uiSurfaceEntry>.unmodifiable({
      for (final surface
          in _processor?.model.allSurfaces ??
              const <SurfaceModel<ComponentImplementation>>[])
        if (_placements[surface.id] case final placement?)
          surface.id: A2uiSurfaceEntry(
            surface: surface,
            ownerMessageId: placement.ownerId,
            lastUpdatedMessageId: placement.lastUpdatedId,
            isSuperseded: latestTurns.any((turn) => turn > placement.turn),
          ),
    });
    if (const MapEquality<String, A2uiSurfaceEntry>().equals(
      surfaces,
      _surfaces,
    )) {
      return;
    }
    _surfaces = surfaces;
    _surfaceChanges.add(surfaces);
  }
}
