import 'dart:async';

import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_action_dispatcher.dart';
import 'package:copilotkit_flutter/src/a2ui/a2ui_surface_registry.dart';

/// The [A2uiSurfaceRegistry] of each agent whose surfaces are shown, all
/// rendered with the same catalogs and sending actions with the same
/// dispatcher.
///
/// A mutable class: [registryFor] creates an agent's registry the first time
/// it is asked for, and [close] closes them all.
class A2uiSurfaceRegistries({
  required final List<CatalogImplementation> _catalogs,
  final A2uiActionDispatcher? _dispatcher,
  final bool _reportsErrors = false,
}) {
  /// Creates the registries of surfaces rendered with `catalogs`, whose
  /// actions, and errors when `reportsErrors`, go to their agent through
  /// `dispatcher` (see [A2uiSurfaceRegistry.new]).
  this;

  final _registries = <CopilotAgent, A2uiSurfaceRegistry>{};

  /// The registry of [agent]'s surfaces, created and following the agent
  /// from the first call.
  A2uiSurfaceRegistry registryFor(CopilotAgent agent) =>
      _registries[agent] ??= A2uiSurfaceRegistry(
        agent: agent,
        catalogs: _catalogs,
        dispatcher: _dispatcher,
        reportsErrors: _reportsErrors,
      );

  /// Closes every registry and forgets them.
  Future<void> close() async {
    final registries = [..._registries.values];
    _registries.clear();
    await Future.wait([for (final registry in registries) registry.close()]);
  }
}
