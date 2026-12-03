import 'dart:async';
import 'dart:developer' as developer;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_action_dispatcher.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_action_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_operations.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_entry.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_error.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_status.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_user_action.dart';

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
/// - A batch of components is checked before it applies: its components'
///   schemas, that each type is one the catalog declares, duplicate ids and
///   cycles. A batch that fails leaves the surface as it was.
///
/// [statuses] says where each surface is: building, retrying or failed
/// while the activity holds a pre-paint `status` and no operations, ready
/// once painted, and rejected when its operations failed before anything
/// painted. A surface whose later operations fail keeps its last tree and is
/// ready but stale until operations apply again.
///
/// [errors] gets each error once: the [A2uiError]s that rejected operations,
/// and the errors a surface raises while it renders, like a failed data
/// write or an invalid action. The processor also reports the errors it
/// throws to its surfaces; those reports are dropped. The registry gives the
/// processor no outbound listener, which would carry the same reports again.
///
/// With an [A2uiActionDispatcher], the actions the user takes on the
/// surfaces go to the agent, and [actionStatuses] says where the last one of
/// each surface is. While a surface's action is pending, the surface takes no
/// other: its later actions are ignored. An action taken while the agent is
/// in a turn reaches no agent and is [A2uiActionDropped]. With
/// `reportsErrors`, [errors] go to the agent too, in batches, each as one
/// [A2uiUserAction.errorReport] (see [A2uiSurfaceRegistry.new]).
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
  ///
  /// The user's actions go to the agent through `dispatcher`; without one
  /// they go nowhere. With `reportsErrors` and a `dispatcher`, the errors go
  /// to the agent as well:
  ///
  /// - Only the errors of activities that arrive while the agent is in a
  ///   turn, and the errors surfaces raise while they render, are reported.
  ///   Those of history, like a thread's replay, are not.
  /// - The errors raised during a turn wait for it to end, and go in one
  ///   action: an action sent during a turn would start none.
  /// - After a report, nothing more is reported until the user acts again,
  ///   by an action or a message, so an agent that keeps sending bad
  ///   surfaces is not asked again and again.
  new({
    required CopilotAgent agent,
    required this._catalogs,
    this._onError,
    this._dispatcher,
    this._reportsErrors = false,
  }) : _agent = agent {
    _ingest(agent.state);
    _subscription = agent.stream.listen(
      _ingest,
      onDone: () => unawaited(close()),
    );
  }

  final CopilotAgent _agent;
  final List<CatalogImplementation> _catalogs;
  final void Function(A2uiSurfaceError error)? _onError;
  final A2uiActionDispatcher? _dispatcher;
  final bool _reportsErrors;
  late final StreamSubscription<CopilotAgentState> _subscription;
  final _surfaceChanges =
      StreamController<Map<String, A2uiSurfaceEntry>>.broadcast();
  final _errors = StreamController<A2uiSurfaceError>.broadcast();
  final _statusChanges =
      StreamController<Map<String, A2uiSurfaceStatus>>.broadcast();
  final _actionStatusChanges =
      StreamController<Map<String, A2uiActionStatus>>.broadcast();

  /// The checks a batch of components passes before it applies.
  ///
  /// The checks that span messages are off, so a surface can arrive across
  /// several of them, but a component type the catalog doesn't declare is
  /// rejected instead of rendering nothing.
  static const _validation = ValidationConfig(
    allowOrphanComponents: true,
    allowDanglingReferences: true,
    allowMissingRoot: true,
  );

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

  /// The status of each surface by surface id, or by activity id while the
  /// surface id is unknown.
  final _statuses = <String, A2uiSurfaceStatus>{};

  /// Whether the processor is processing operations.
  ///
  /// The only error it reports while it does is the one it throws, which is
  /// reported where it is caught.
  bool _processing = false;

  /// The messages of the errors the processor threw, which a surface reports
  /// again a microtask later, so that they are reported once.
  final _echoes = <String>[];

  Map<String, A2uiSurfaceEntry> _surfaces = const {};

  Map<String, A2uiSurfaceStatus> _publishedStatuses = const {};

  Map<String, A2uiActionStatus> _actionStatuses = const {};

  /// Whether the agent was in a turn when the activities being applied
  /// arrived.
  bool _isLive = false;

  /// The errors waiting for the agent's turn to end to be reported.
  final _unreported = <A2uiSurfaceError>[];

  /// Whether the last thing sent to the agent was an error report, so that
  /// no more are sent until the user acts.
  bool _hasReported = false;

  /// The number of user messages in the thread, to tell when the user sends
  /// one.
  int _userMessages = 0;

  /// The live surfaces of the thread, by surface id, in creation order.
  Map<String, A2uiSurfaceEntry> get surfaces => _surfaces;

  /// Every new [surfaces], when a surface is created, deleted or changes
  /// placement, from the moment of listening.
  ///
  /// A change inside a surface, like new data, is not a new value: the
  /// [SurfaceModel] notifies its widgets itself.
  Stream<Map<String, A2uiSurfaceEntry>> get stream => _surfaceChanges.stream;

  /// The status of each surface of the thread, by surface id, or by the id
  /// of its activity message while the activity holds no surface id yet.
  ///
  /// A surface that is painted is [A2uiSurfaceReady]. Before that, its
  /// activity's pre-paint status is kept under the activity's id, and moves
  /// to the surface id once the activity's operations name it.
  Map<String, A2uiSurfaceStatus> get statuses => _publishedStatuses;

  /// Every new [statuses], when one changes, from the moment of listening.
  Stream<Map<String, A2uiSurfaceStatus>> get statusChanges =>
      _statusChanges.stream;

  /// The status of the last action the user took on each surface, by
  /// surface id, while it is pending, or after it failed or was dropped.
  ///
  /// A surface whose last action's turn ended well has none.
  Map<String, A2uiActionStatus> get actionStatuses => _actionStatuses;

  /// Every new [actionStatuses], when one changes, from the moment of
  /// listening.
  Stream<Map<String, A2uiActionStatus>> get actionStatusChanges =>
      _actionStatusChanges.stream;

  /// The errors of every surface, from the moment of listening: operations
  /// the registry rejected, and the errors the surfaces raised while they
  /// rendered.
  ///
  /// Each is reported once, and logged with `dart:developer`'s `log`.
  Stream<A2uiSurfaceError> get errors => _errors.stream;

  /// The [errors] of the surface [surfaceId], from the moment of listening.
  Stream<A2uiSurfaceError> errorsOf(String surfaceId) =>
      errors.where((error) => error.surfaceId == surfaceId);

  /// The keys of [surfaces] and [statuses] the activity [messageId] shows,
  /// in order: the surfaces it created, then the ones it is building, or
  /// failed to build or to create.
  List<String> idsShownAt(String messageId) => List.unmodifiable([
    for (final entry in _surfaces.values)
      if (entry.ownerMessageId == messageId) entry.surfaceId,
    for (final MapEntry(:key, :value) in _publishedStatuses.entries)
      if (value.messageId == messageId && !_surfaces.containsKey(key)) key,
  ]);

  /// Whether [close] has been called.
  bool get isClosed => _surfaceChanges.isClosed;

  /// Stops following the agent and disposes the surfaces.
  Future<void> close() async {
    if (isClosed) return;
    _reset();
    _surfaces = const {};
    _publishedStatuses = const {};
    _actionStatuses = const {};
    await _subscription.cancel();
    await _surfaceChanges.close();
    await _statusChanges.close();
    await _actionStatusChanges.close();
    await _errors.close();
  }

  void _ingest(CopilotAgentState state) {
    if (state.threadId != _threadId) {
      _reset();
      _threadId = state.threadId;
      _unreported.clear();
      _hasReported = false;
      _userMessages = 0;
      if (_actionStatuses.isNotEmpty) {
        _actionStatuses = const {};
        _actionStatusChanges.add(_actionStatuses);
      }
    }
    _isLive = state.isRunning;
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
    if (turn > _userMessages) _hasReported = false;
    _userMessages = turn;
    for (final (:activity, :turn) in activities) {
      if (_activities[activity.id] == activity) continue;
      _activities[activity.id] = activity;
      _apply(activity, turn);
    }
    _isLive = false;
    _publish();
    if (!state.isRunning && _unreported.isNotEmpty) {
      scheduleMicrotask(_sendErrors);
    }
  }

  /// Sends the action a surface emitted to the agent, unless the surface's
  /// last action is still pending, and keeps its status.
  void _onAction(A2uiRendererAction emitted) {
    final dispatcher = _dispatcher;
    final surfaceId = emitted.surfaceId;
    if (dispatcher == null || _actionStatuses[surfaceId] is A2uiActionPending) {
      return;
    }
    final action = A2uiUserAction.fromRendererAction(emitted);
    _hasReported = false;
    _setActionStatus(surfaceId, A2uiActionPending(action: action));
    unawaited(
      dispatcher(_agent, action).then((status) {
        if (_actionStatuses[surfaceId]?.action == action) {
          _setActionStatus(surfaceId, status);
        }
      }),
    );
  }

  void _setActionStatus(String surfaceId, A2uiActionStatus? status) {
    if (isClosed) return;
    _actionStatuses = Map.unmodifiable({
      ...Map.of(_actionStatuses)..remove(surfaceId),
      surfaceId: ?status,
    });
    _actionStatusChanges.add(_actionStatuses);
  }

  /// Sends the errors waiting to be reported in one action, once the agent
  /// is out of its turn.
  void _sendErrors() {
    final dispatcher = _dispatcher;
    if (isClosed ||
        dispatcher == null ||
        _unreported.isEmpty ||
        _agent.state.isRunning) {
      return;
    }
    final action = A2uiUserAction.errorReport(
      List.of(_unreported),
      timestamp: DateTime.now().toUtc(),
    );
    _unreported.clear();
    _hasReported = true;
    unawaited(dispatcher(_agent, action));
  }

  /// Applies the operations of [activity], in the turn [turn], surface by
  /// surface.
  void _apply(ActivityMessage activity, int turn) {
    final operations = A2uiOperations.fromActivity(activity);
    if (operations.envelopes.isEmpty &&
        activity.content.containsKey(A2uiSurfaceStatus.contentKey)) {
      _applyStatus(
        A2uiSurfaceStatus.fromJson(activity.content, messageId: activity.id),
      );
    } else {
      _statuses.remove(activity.id);
    }
    final previous = _applied.remove(activity.id);
    final added = A2uiOperations(
      (previous == null ? null : operations.envelopesAfter(previous)) ??
          operations.envelopes,
    );
    var appliedAll = true;
    for (final surfaceId in operations.surfaceIds) {
      final key = (activity.id, surfaceId);
      final json = operations.forSurface(surfaceId).canonicalJson;
      if (_appliedJson[key] == json) {
        _settle(activity.id, surfaceId);
        continue;
      }
      _appliedJson.remove(key);
      _applying = (messageId: activity.id, turn: turn);
      final error = _applySurface(
        activity.id,
        surfaceId,
        added.forSurface(surfaceId),
      );
      if (error == null) {
        _appliedJson[key] = json;
      } else {
        appliedAll = false;
      }
      _settle(activity.id, surfaceId, error: error);
      _applying = null;
    }
    if (appliedAll) _applied[activity.id] = operations;
  }

  /// Keeps the pre-paint [status] of its activity, or marks the surfaces the
  /// activity painted before as stale.
  void _applyStatus(A2uiSurfaceStatus status) {
    final painted = [
      for (final MapEntry(:key, :value) in _placements.entries)
        if (value.ownerId == status.messageId) key,
    ];
    if (painted.isEmpty) {
      _statuses[status.messageId] = status;
      return;
    }
    for (final surfaceId in painted) {
      _statuses[surfaceId] = A2uiSurfaceReady(
        messageId: status.messageId,
        isStale: true,
      );
    }
  }

  /// Sets the status of the surface [surfaceId] after the operations of
  /// [messageId] applied to it, or failed with [error].
  void _settle(String messageId, String? surfaceId, {A2uiError? error}) {
    final key = surfaceId ?? messageId;
    if (surfaceId != null && _processor?.model.getSurface(surfaceId) != null) {
      _statuses[key] = A2uiSurfaceReady(
        messageId: messageId,
        isStale: error != null,
      );
    } else if (error != null) {
      _statuses[key] = A2uiSurfaceRejected(messageId: messageId, cause: error);
    } else {
      _statuses.remove(key);
    }
  }

  /// Applies [operations] to the surface [surfaceId], and returns the error
  /// that rejected them, or `null` when they all applied.
  A2uiError? _applySurface(
    String messageId,
    String? surfaceId,
    A2uiOperations operations,
  ) {
    final processor = _processor ??= _createProcessor();
    final existing = surfaceId == null
        ? null
        : processor.model.getSurface(surfaceId);
    _processing = true;
    A2uiError? rejected;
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
      rejected = error;
      _report(
        A2uiSurfaceError(
          messageId: messageId,
          error: error,
          surfaceId: error.surfaceId ?? surfaceId,
          stackTrace: stackTrace,
        ),
      );
    } finally {
      _processing = false;
    }
    if (rejected != null) {
      // A surface these operations created holds no tree that applied:
      // drop it, so it is rejected rather than ready and blank.
      if (existing == null && surfaceId != null) {
        processor.model.deleteSurface(surfaceId);
      }
      final message = rejected.message;
      _echoes.add(message);
      scheduleMicrotask(() => _echoes.remove(message));
      return rejected;
    }
    if (_placements[surfaceId] case final placement?) {
      _placements[surfaceId!] = (
        ownerId: placement.ownerId,
        lastUpdatedId: messageId,
        turn: _applying!.turn,
      );
    }
    return null;
  }

  /// Reports an error a surface raised, unless it is the processor's report
  /// of an error it threw: the processor reports those to the surface group
  /// while it processes, or to the surface a microtask later.
  void _onRendererError(A2uiRendererError error) {
    if (isClosed || _processing || _echoes.remove(error.message)) return;
    final surfaceId = error.surfaceId;
    _report(
      A2uiSurfaceError(
        error: A2uiError(
          error.message,
          code: error.code,
          cause: error,
          surfaceId: surfaceId,
        ),
        surfaceId: surfaceId == null || surfaceId.isEmpty ? null : surfaceId,
      ),
    );
  }

  void _report(A2uiSurfaceError error) {
    developer.log(
      'A2UI error on surface ${error.surfaceId} '
      'of activity ${error.messageId}',
      name: 'copilotkit',
      level: 900, // WARNING
      error: error.error,
      stackTrace: error.stackTrace,
    );
    _onError?.call(error);
    _errors.add(error);
    // An error of an activity applied out of a turn is history.
    if (!_reportsErrors ||
        _hasReported ||
        (error.messageId != null && !_isLive)) {
      return;
    }
    _unreported.add(error);
    if (error.messageId == null) scheduleMicrotask(_sendErrors);
  }

  MessageProcessor<ComponentImplementation> _createProcessor() {
    final processor = MessageProcessor<ComponentImplementation>(
      catalogs: _catalogs,
      validationConfig: _validation,
    );
    processor.model.onError.subscribe(_onRendererError);
    processor.model.onAction.subscribe(_onAction);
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
    _statuses.clear();
    _echoes.clear();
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
    if (!const MapEquality<String, A2uiSurfaceEntry>().equals(
      surfaces,
      _surfaces,
    )) {
      _surfaces = surfaces;
      _surfaceChanges.add(surfaces);
    }
    final statuses = Map<String, A2uiSurfaceStatus>.unmodifiable(_statuses);
    if (!const MapEquality<String, A2uiSurfaceStatus>().equals(
      statuses,
      _publishedStatuses,
    )) {
      _publishedStatuses = statuses;
      _statusChanges.add(statuses);
    }
  }
}
