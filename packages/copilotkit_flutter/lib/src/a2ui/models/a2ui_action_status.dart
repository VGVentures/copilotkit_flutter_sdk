/// @docImport 'package:copilotkit/copilotkit.dart';
/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
library;

import 'package:copilotkit_flutter/src/a2ui/models/a2ui_user_action.dart';
import 'package:equatable/equatable.dart';

/// Where the last action the user took on an A2UI surface is, as an
/// [A2uiSurfaceRegistry] tracks it in
/// [A2uiSurfaceRegistry.actionStatuses].
///
/// An action is [A2uiActionPending] while the turn it started runs. A turn
/// that ends with an error leaves it [A2uiActionFailed], and an action that
/// started no turn, because the agent was already running, is
/// [A2uiActionDropped]. An action whose turn ends well leaves no status.
sealed class A2uiActionStatus extends Equatable {
  const new({required this.action});

  /// The action the status is about.
  final A2uiUserAction action;
}

/// The action started a turn of the agent, which is still running.
///
/// The surface takes no other action until the turn ends.
final class const A2uiActionPending({required super.action})
    extends A2uiActionStatus {
  /// Creates the pending status of [action].
  this;

  @override
  List<Object?> get props => [action];
}

/// The turn the action started ended with an error.
final class const A2uiActionFailed({
  required super.action,

  /// The error the turn ended with, as in [CopilotAgentState.error].
  required final Object error,
}) extends A2uiActionStatus {
  /// Creates the failed status of [action].
  this;

  @override
  List<Object?> get props => [action, error];
}

/// The action reached no agent: the agent was already in a turn, so
/// [CopilotKitClient.runAgent] started none, and nothing was sent.
///
/// The action is not queued. The user can take it again once the agent is
/// done.
final class const A2uiActionDropped({required super.action})
    extends A2uiActionStatus {
  /// Creates the dropped status of [action].
  this;

  @override
  List<Object?> get props => [action];
}
