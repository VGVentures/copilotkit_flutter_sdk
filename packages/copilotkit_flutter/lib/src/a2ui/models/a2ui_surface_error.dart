/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
library;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:equatable/equatable.dart';

/// An [A2uiError] of one surface of an [A2uiSurfaceRegistry]: operations of
/// an activity message it rejected, or an error the surface raised while it
/// rendered, like a failed data write or an invalid action.
///
/// The operations of the other surfaces still apply, and the surface keeps
/// what it had before the rejected operations.
class const A2uiSurfaceError({
  /// The error raised.
  ///
  /// For an error the surface raised while it rendered, its `cause` is the
  /// renderer's [A2uiRendererError].
  required final A2uiError error,

  /// The id of the activity message whose operations were rejected, or
  /// `null` for an error the surface raised while it rendered.
  final String? messageId,

  /// The id of the surface the error concerns, or `null` for operations
  /// that name no surface.
  final String? surfaceId,

  /// Where [error] was thrown, when known.
  final StackTrace? stackTrace,
}) extends Equatable {
  /// Creates the error [error] of the surface [surfaceId].
  this;

  /// The JSON of the error the agent reads when the app reports it:
  /// its `code` and `message`, the `surfaceId` and `messageId` when known,
  /// and the `path` a renderer error names.
  Map<String, Object?> toJson() => Map.unmodifiable({
    'code': error.code,
    'message': error.message,
    'surfaceId': ?surfaceId,
    'messageId': ?messageId,
    if (error.cause case A2uiRendererError(:final path?)) 'path': path,
  });

  @override
  List<Object?> get props => [messageId, error, surfaceId, stackTrace];
}
