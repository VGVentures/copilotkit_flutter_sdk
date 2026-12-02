/// @docImport 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';
library;

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:equatable/equatable.dart';

/// An A2UI surface of a thread, with the activity messages that created and
/// last changed it.
///
/// An [A2uiSurfaceRegistry] holds one per live surface. The app decides
/// where to show it: inline at the [ownerMessageId] activity, as the chat
/// does, or pinned in one place.
class const A2uiSurfaceEntry({
  /// The surface, which changes in place as later operations apply to it.
  required final SurfaceModel<ComponentImplementation> surface,

  /// The id of the activity message that created the surface.
  required final String ownerMessageId,

  /// The id of the last activity message whose operations changed the
  /// surface, the same as [ownerMessageId] until another one does.
  required final String lastUpdatedMessageId,

  /// Whether another surface of the thread was created or changed in a
  /// later turn than this one was last changed.
  ///
  /// A hint for apps that freeze older surfaces, e.g. by ignoring taps on
  /// them; the registry renders and updates them all the same.
  final bool isSuperseded = false,
}) extends Equatable {
  /// Creates the entry of [surface].
  this;

  /// The id of the [surface].
  String get surfaceId => surface.id;

  @override
  List<Object?> get props => [
    surface,
    ownerMessageId,
    lastUpdatedMessageId,
    isSuperseded,
  ];
}
