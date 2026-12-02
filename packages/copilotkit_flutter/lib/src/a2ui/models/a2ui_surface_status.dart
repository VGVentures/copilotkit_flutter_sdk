/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
library;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:copilotkit_flutter/src/a2ui/models/a2ui_issue.dart';
import 'package:equatable/equatable.dart';

/// Where an A2UI surface is between the agent starting it and the app
/// painting it, as an [A2uiSurfaceRegistry] tracks it.
///
/// Before the first paintable snapshot, the runtime's A2UI middleware sends
/// `a2ui-surface` activities with a `status` and no operations, read with
/// [A2uiSurfaceStatus.fromJson]: [A2uiSurfaceBuilding],
/// [A2uiSurfaceRetrying] or [A2uiSurfaceFailed]. The painted snapshot then
/// replaces them on the same message, and the surface is
/// [A2uiSurfaceReady]. A surface whose operations the app rejects is
/// [A2uiSurfaceRejected].
sealed class A2uiSurfaceStatus extends Equatable {
  const new({required this.messageId});

  /// Reads the status of the pre-paint `content` of the activity
  /// [messageId].
  ///
  /// A `status` of `retrying` or `failed` gives [A2uiSurfaceRetrying] or
  /// [A2uiSurfaceFailed]; any other gives [A2uiSurfaceBuilding].
  factory fromJson(Map<String, Object?> content, {required String messageId}) {
    final issues = [
      if (content['errors'] case final List<Object?> errors)
        for (final error in errors)
          if (error is Map<String, Object?>) A2uiIssue.fromJson(error),
    ];
    return switch (content[contentKey]) {
      'retrying' => A2uiSurfaceRetrying(
        messageId: messageId,
        attempt: content['attempt'] is int ? content['attempt']! as int : 0,
        maxAttempts: content['maxAttempts'] is int
            ? content['maxAttempts']! as int
            : 0,
        errors: issues,
      ),
      'failed' => A2uiSurfaceFailed(
        messageId: messageId,
        error: content['error'] is String
            ? content['error']! as String
            : A2uiSurfaceFailed.defaultError,
        errors: issues,
      ),
      _ => A2uiSurfaceBuilding(
        messageId: messageId,
        progressTokens: content['progressTokens'] is int
            ? content['progressTokens']! as int
            : null,
      ),
    };
  }

  /// The key of the status in the pre-paint content of an `a2ui-surface`
  /// activity.
  static const contentKey = 'status';

  /// The id of the activity message the status comes from.
  final String messageId;
}

/// The agent is generating the surface and nothing is paintable yet.
final class const A2uiSurfaceBuilding({
  required super.messageId,

  /// A rough count of the tokens of the surface streamed so far, when the
  /// middleware reports it.
  final int? progressTokens,
}) extends A2uiSurfaceStatus {
  /// Creates the building status of the activity [messageId].
  this;

  @override
  List<Object?> get props => [messageId, progressTokens];
}

/// The middleware rejected the surface the agent generated and the agent is
/// trying again.
final class const A2uiSurfaceRetrying({
  required super.messageId,

  /// The attempt in progress, from 2, or 0 when the middleware doesn't say.
  required final int attempt,

  /// How many attempts the agent gets, or 0 when the middleware doesn't say.
  required final int maxAttempts,

  /// What was wrong with the previous attempt.
  final List<A2uiIssue> errors = const [],
}) extends A2uiSurfaceStatus {
  /// Creates the retrying status of the activity [messageId].
  this;

  @override
  List<Object?> get props => [messageId, attempt, maxAttempts, errors];
}

/// The surface is painted.
final class const A2uiSurfaceReady({
  required super.messageId,

  /// Whether the last snapshot of the surface failed, so it still shows the
  /// last tree that applied, until the next one that does.
  final bool isStale = false,
}) extends A2uiSurfaceStatus {
  /// Creates the ready status of a surface last changed by the activity
  /// [messageId].
  this;

  @override
  List<Object?> get props => [messageId, isStale];
}

/// The agent gave up on the surface: the middleware reported that it failed.
final class const A2uiSurfaceFailed({
  required super.messageId,

  /// Why the surface failed, in words.
  required final String error,

  /// The problems the middleware found, when it lists them.
  final List<A2uiIssue> errors = const [],
}) extends A2uiSurfaceStatus {
  /// Creates the failed status of the activity [messageId].
  this;

  /// The [error] of a failed status that gives none, the one the middleware
  /// uses itself.
  static const defaultError = 'A2UI generation failed';

  @override
  List<Object?> get props => [messageId, error, errors];
}

/// The app could not apply the surface's operations, like a `createSurface`
/// for a catalog it doesn't render, and nothing is painted.
final class const A2uiSurfaceRejected({
  required super.messageId,

  /// The error the operations raised.
  required final A2uiError cause,
}) extends A2uiSurfaceStatus {
  /// Creates the rejected status of the operations of the activity
  /// [messageId].
  this;

  @override
  List<Object?> get props => [messageId, cause];
}
