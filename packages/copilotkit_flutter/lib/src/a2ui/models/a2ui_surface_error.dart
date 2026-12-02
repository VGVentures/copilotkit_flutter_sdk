/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
library;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:equatable/equatable.dart';

/// An [A2uiError] raised while an [A2uiSurfaceRegistry] applied the
/// operations of an activity message to one surface.
///
/// The operations of the other surfaces still apply, and the surface keeps
/// what it had before the rejected operations.
class const A2uiSurfaceError({
  /// The id of the activity message whose operations were rejected.
  required final String messageId,

  /// The error the operations raised.
  required final A2uiError error,

  /// The id of the surface the operations target, or `null` for operations
  /// that name no surface.
  final String? surfaceId,

  /// Where [error] was thrown, when known.
  final StackTrace? stackTrace,
}) extends Equatable {
  /// Creates the error [error] of the operations of [messageId].
  this;

  @override
  List<Object?> get props => [messageId, error, surfaceId, stackTrace];
}
