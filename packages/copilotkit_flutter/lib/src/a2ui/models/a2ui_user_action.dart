/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_action_dispatcher.dart';
library;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_surface_error.dart';
import 'package:equatable/equatable.dart';

/// An action the user took on an A2UI surface, like a button tap, as the
/// agent receives it.
///
/// An [A2uiActionDispatcher] sends it in a run's [forwardedProps], as
/// `a2uiAction.userAction`, which is where the runtime's A2UI middleware
/// reads it. Its JSON is the body of the A2UI `action` message, the same in
/// v0.9 and v1.0: what a surface emits when a component's `event` action
/// fires, with the `context` already resolved against the surface's data, so
/// a context entry bound to `/filter/max` carries the value the user set.
class const A2uiUserAction({
  /// The name of the action, from the component's `event`.
  required final String name,

  /// When the user took the action.
  required final DateTime timestamp,

  /// The id of the surface the action was taken on, or `null` for an
  /// action that concerns no one surface.
  final String? surfaceId,

  /// The id of the component that fired the action, or `null` for an
  /// action no component fired.
  final String? sourceComponentId,

  /// The data the action carries, resolved against the surface's data.
  final Map<String, Object?> context = const {},

  /// The text the component asks the agent to read as the user's words,
  /// when it gives one.
  final String? userMessage,

  /// The id of the catalog that defines the component, when the action
  /// names it.
  final String? catalogId,

  /// The action's metadata, when it has some. From A2UI v1.0 it holds at
  /// most an `extensions` object.
  final Map<String, Object?>? metadata,
}) extends Equatable {
  /// Creates the action [name] taken at [timestamp].
  this;

  /// Creates the action a surface emitted, [action].
  factory fromRendererAction(A2uiRendererAction action) => A2uiUserAction(
    name: action.name,
    timestamp: action.timestamp,
    surfaceId: action.surfaceId,
    sourceComponentId: action.sourceComponentId,
    context: Map.unmodifiable(action.context),
    userMessage: action.userMessage,
    catalogId: action.catalogId,
    metadata: action.metadata == null
        ? null
        : Map.unmodifiable(action.metadata!),
  );

  /// Creates the action named [errorName] that reports [errors] to the
  /// agent at [timestamp].
  ///
  /// Its `context` holds the JSON of each error under `errors`. Its
  /// [surfaceId] is the surface of the errors when they all concern the
  /// same one.
  factory errorReport(
    List<A2uiSurfaceError> errors, {
    required DateTime timestamp,
  }) {
    final surfaceIds = {for (final error in errors) error.surfaceId};
    return A2uiUserAction(
      name: errorName,
      timestamp: timestamp,
      surfaceId: surfaceIds.length == 1 ? surfaceIds.single : null,
      context: Map.unmodifiable({
        'errors': List<Object?>.unmodifiable([
          for (final error in errors) error.toJson(),
        ]),
      }),
    );
  }

  /// The [name] of an action that reports errors of the app's surfaces to
  /// the agent, `a2ui_error`.
  static const errorName = 'a2ui_error';

  /// The forwarded prop the runtime's A2UI middleware reads an action from,
  /// `a2uiAction`.
  static const forwardedProp = 'a2uiAction';

  /// The action as JSON: the body of an A2UI `action` message, with the
  /// [timestamp] in ISO 8601 UTC and the fields that are `null` left out.
  Map<String, Object?> toJson() => Map.unmodifiable({
    'name': name,
    'surfaceId': ?surfaceId,
    'sourceComponentId': ?sourceComponentId,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'context': context,
    'userMessage': ?userMessage,
    'catalogId': ?catalogId,
    'metadata': ?metadata,
  });

  /// The forwarded props of the run that sends the action:
  /// `{"a2uiAction": {"userAction": ...}}`, with [toJson] as the
  /// `userAction`.
  Map<String, Object?> get forwardedProps => Map.unmodifiable({
    forwardedProp: Map<String, Object?>.unmodifiable({'userAction': toJson()}),
  });

  @override
  List<Object?> get props => [
    name,
    timestamp,
    surfaceId,
    sourceComponentId,
    context,
    userMessage,
    catalogId,
    metadata,
  ];
}
