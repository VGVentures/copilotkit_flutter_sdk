/// Flutter widgets and blocs for the CopilotKit SDK.
///
/// Re-exports the `copilotkit` core, so apps only import this library.
library;

export 'package:copilotkit/copilotkit.dart';

export 'src/a2ui/a2ui.dart'
    show
        A2uiActionDispatcher,
        A2uiActionDropped,
        A2uiActionFailed,
        A2uiActionPending,
        A2uiActionStatus,
        A2uiActivityRenderer,
        A2uiCatalogSchema,
        A2uiIssue,
        A2uiProtocol,
        A2uiSurfaceBuilding,
        A2uiSurfaceEntry,
        A2uiSurfaceError,
        A2uiSurfaceFailed,
        A2uiSurfaceReady,
        A2uiSurfaceRegistry,
        A2uiSurfaceRejected,
        A2uiSurfaceRetrying,
        A2uiSurfaceStatus,
        A2uiSurfaceView,
        A2uiUserAction,
        CopilotA2ui;
export 'src/activities/activities.dart';
export 'src/agent/agent.dart';
export 'src/chat/chat.dart';
export 'src/client/client.dart';
export 'src/context/context.dart';
export 'src/learning/learning.dart';
export 'src/memories/memories.dart';
export 'src/threads/threads.dart';
export 'src/tools/tools.dart';
