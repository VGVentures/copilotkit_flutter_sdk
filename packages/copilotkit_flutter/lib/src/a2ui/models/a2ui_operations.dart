import 'dart:convert';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:collection/collection.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:equatable/equatable.dart';

/// The A2UI operations an `a2ui-surface` activity carries, ready for a
/// `MessageProcessor`.
///
/// The CopilotKit runtime's A2UI middleware puts them in the activity's
/// content under [contentKey]. [A2uiOperations.fromActivity] keeps the
/// envelopes in order and makes two changes, so that payloads `a2ui_core`
/// would reject render:
///
/// - It drops a top-level `surfaceId` from an operation envelope. Some agents
///   add it for routing, and `a2ui_core` rejects unknown envelope keys.
/// - It renames the legacy basic catalog id that the middleware stamps on
///   `createSurface` when the client advertises no catalog,
///   [legacyBasicCatalogId], to the v0.9 basic catalog's id.
class const A2uiOperations(
  /// The operation envelopes, in the order they apply.
  final List<Map<String, Object?>> envelopes,
) extends Equatable {
  /// Creates the operations [envelopes].
  this;

  /// Reads the operations of [activity], or none when its content holds no
  /// list under [contentKey], as while the surface is still building.
  factory fromActivity(ActivityMessage activity) => A2uiOperations([
    if (activity.content[contentKey] case final List<Object?> operations)
      for (final operation in operations)
        if (operation is Map<String, Object?>) operation,
  ]).normalized;

  /// The activity type of A2UI surfaces, `a2ui-surface`.
  static const activityType = 'a2ui-surface';

  /// The key of the operations in an `a2ui-surface` activity's content.
  static const contentKey = 'a2ui_operations';

  /// The basic catalog id that `@ag-ui/a2ui-middleware` stamps on
  /// `createSurface` when the client advertises no catalog.
  ///
  /// It predates the v0.9 basic catalog's current id,
  /// [BasicCatalog.v0_9Id], which no longer resolves to it.
  static const legacyBasicCatalogId =
      'https://a2ui.org/specification/v0_9/basic_catalog.json';

  /// A copy whose envelopes have no routing `surfaceId` and no
  /// [legacyBasicCatalogId], in unmodifiable maps.
  A2uiOperations get normalized =>
      A2uiOperations(List.unmodifiable(envelopes.map(_normalizedEnvelope)));

  /// The envelopes added after [previous], or `null` when these operations
  /// don't start with all of [previous].
  ///
  /// The middleware sends cumulative snapshots, so a new snapshot usually
  /// extends the one before it and only its new envelopes need applying.
  List<Map<String, Object?>>? envelopesAfter(A2uiOperations previous) {
    final count = previous.envelopes.length;
    if (count > envelopes.length) return null;
    final extendsPrevious = const DeepCollectionEquality().equals(
      envelopes.take(count).toList(),
      previous.envelopes,
    );
    return extendsPrevious ? envelopes.sublist(count) : null;
  }

  /// The ids of the surfaces the envelopes target, in the order each first
  /// appears, with `null` for envelopes that name no surface.
  List<String?> get surfaceIds =>
      List.unmodifiable(envelopes.map(_surfaceIdOf).toSet());

  /// The envelopes that target the surface [surfaceId], in order, or those
  /// that name no surface when it is `null`.
  A2uiOperations forSurface(String? surfaceId) => A2uiOperations(
    List.unmodifiable(
      envelopes.where((envelope) => _surfaceIdOf(envelope) == surfaceId),
    ),
  );

  /// Whether an envelope creates a surface.
  bool get createsSurface => envelopes.any(_isCreateSurface);

  /// The catalog id the first `createSurface` envelope names, or `null` when
  /// there is none or it names no catalog.
  String? get catalogId => switch (envelopes.firstWhereOrNull(
    _isCreateSurface,
  )?[_OperationKey.createSurface.name]) {
    {'catalogId': final String id} => id,
    _ => null,
  };

  /// A copy without the `createSurface` envelopes, to apply to a surface
  /// that exists already.
  A2uiOperations get withoutCreateSurface =>
      A2uiOperations(List.unmodifiable(envelopes.whereNot(_isCreateSurface)));

  /// The envelopes as JSON with every object's keys sorted, so equal
  /// operations give the same string whatever their key order.
  ///
  /// The middleware repeats a surface's operations in every cumulative
  /// snapshot, so a list already applied is recognized by this key.
  String get canonicalJson => jsonEncode(_canonical(envelopes));

  Object? _canonical(Object? value) => switch (value) {
    final Map<String, Object?> map => {
      for (final key in map.keys.sorted()) key: _canonical(map[key]),
    },
    final List<Object?> list => list.map(_canonical).toList(),
    _ => value,
  };

  String? _surfaceIdOf(Map<String, Object?> envelope) {
    for (final key in _OperationKey.values) {
      if (envelope[key.name] case {'surfaceId': final String id}) return id;
    }
    return null;
  }

  bool _isCreateSurface(Map<String, Object?> envelope) =>
      envelope.containsKey(_OperationKey.createSurface.name);

  Map<String, Object?> _normalizedEnvelope(Map<String, Object?> envelope) {
    final isOperation = _OperationKey.values.any(
      (key) => envelope.containsKey(key.name),
    );
    if (!isOperation) return envelope;
    final createSurface = envelope[_OperationKey.createSurface.name];
    final renamesCatalog =
        createSurface is Map<String, Object?> &&
        createSurface['catalogId'] == legacyBasicCatalogId;
    return Map.unmodifiable({
      for (final MapEntry(:key, :value) in envelope.entries)
        if (key != 'surfaceId') key: value,
      if (renamesCatalog)
        _OperationKey.createSurface.name: {
          ...createSurface,
          'catalogId': BasicCatalog.v0_9Id,
        },
    });
  }

  @override
  List<Object?> get props => [envelopes];
}

enum _OperationKey {
  createSurface,
  updateComponents,
  updateDataModel,
  deleteSurface,
}
