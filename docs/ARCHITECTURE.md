# Architecture

This document describes how the SDK is built: the packages and their
layers, the layout of each package, and how data flows through them. The
rules for code, tests and doc comments are in
[`CONVENTIONS.md`](CONVENTIONS.md). Both apply to every change, whether an
agent or a person writes it. Reviewers check each pull request against
them.

## Packages

The SDK has two packages, layered from the network up:

```text
packages/copilotkit           pure Dart, no Flutter and no bloc
  json        partial JSON parsing, JSON Patch and JSON Schema helpers
              over Map<String, Object?> (internal)
  phoenix     a Phoenix channels (v2) client that opens a socket, joins
              a topic, pushes and streams events, and never reconnects
              (internal)
  transport   sends runs to the Copilot Runtime over AG-UI
  threads     ThreadsClient: the agent's threads over the runtime's REST
              routes, their changes live over the real-time service's
              thread metadata channel, and their models
  memories    MemoriesClient: the user's memories over the runtime's REST
              routes, their changes live over the real-time service's
              memory channels, and their models
  trajectory  TrajectorySession: captures what the user does as a
              trajectory for Automatic Learning, in batches over the
              real-time service (internal, through the client)
  tools       client tools, their calls and the user's answers
  context     the app data shared with the agent
  messages    the conversation's messages and their AG-UI mapping
  agent       CopilotAgent: one conversation, its state and stream
  run         AgentRunner: streams a turn's runs and runs the tool calls
              between them (internal)
  client      CopilotKitClient: agents, tools, context and runs
packages/copilotkit_flutter   Flutter, re-exports copilotkit
  client      CopilotKit: provides the client to the widget tree, and
              starts its trajectory when `learning` is set
  activities  ActivityRenderer, ActivityWidget: render the agent's
              activity messages by activity type
  a2ui        CopilotA2ui: advertises the app's A2UI catalog to the
              agent and renders the A2UI surfaces of `a2ui-surface`
              activities with `a2ui_flutter` and its catalogs
              (A2uiActivityRenderer), kept per thread in an
              A2uiSurfaceRegistry with their lifecycle statuses
              (A2uiSurfaceView), sends the user's actions back to
              the agent (A2uiActionDispatcher), and hides its
              plumbing rows from the chat
  agent       CopilotAgentScope, AgentStateBuilder
  tools       CopilotTool, CopilotHumanInTheLoop, ToolRenderer,
              ToolCallWidget
  context     CopilotContext
  chat        CopilotChatProvider, and CopilotChatBloc: a thin adapter
              from an agent to a chat UI; ChatRowFilterScope hides
              rows by tool and message name
  threads     ThreadsBloc: a thin adapter from the threads client to a
              threads UI, kept live by the thread metadata channel
  memories    MemoriesBloc: a thin adapter from the memories client to
              a memories UI
  learning    CopilotNavigatorObserver and CopilotAction: capture
              navigation and taps for the client's trajectory
```

The core holds all the logic in plain Dart classes. Flutter adds widgets and
blocs on top of it and never reimplements core behavior. A core class never
imports `package:flutter` or `package:bloc`.

`json` and `phoenix` know nothing about CopilotKit: they import no other
feature, so either could become a package of its own again without changes.
They were packages until the first release; pub.dev only publishes a package
whose dependencies are on pub.dev too, so they moved into `copilotkit`
rather than being published
([ADR 0016](adr/0016-fold-helper-packages-into-the-core.md)). `json` declares
no model types and depends only on `collection`, and its classes take and
return `Map<String, Object?>`, never `Object?`.

## Layers

The SDK's features stack in five layers, and the example app sits on top. A
feature imports only features in its own layer or the layers below it, and
only along the edges in the [feature table](#layout):

```text
example                 the app: pages and views built on the SDK
  ▼
copilotkit_flutter      Presentation: widgets, and blocs that adapt a
                        state holder to a widget tree
  ▼
client, run             Client: CopilotKitClient, the facade, and run, the
                        machinery that streams runs over the transport and
                        runs the tool calls between them
  ▼
agent                   State: CopilotAgent, a state holder, and the mapper
                        that applies AG-UI events to its state
  ▼
messages, tools,        Domain: the SDK's models and the registries over
context                 them, with no I/O
  ▼
transport, threads,
memories, trajectory,   Data: the wire and JSON, with no SDK logic
json, phoenix
```

These are VGV's layers fitted to an SDK. The data layer is the same: it
talks to the outside and knows nothing of the SDK's domain. Domain, state and
client together do the repository's job: they turn wire data into the SDK's
models and keep `ag_ui` from leaking out. State lives in plain state holders
rather than blocs, so the core depends on neither Flutter nor bloc, and the
blocs in `copilotkit_flutter` only adapt a holder to a widget tree.

A few other differences are deliberate:

- Logic classes create their collaborators by default (see
  [Logic lives in classes](CONVENTIONS.md#logic-lives-in-classes)), so an app doesn't wire
  the SDK's internals. Tests still pass their own.
- `transport` is a feature of `copilotkit`, not a package of its own. The
  message models convert to and from `ag_ui` themselves
  ([ADR 0010](adr/0010-logic-lives-on-its-type.md)), so a transport package
  would carry `ag_ui` types across a package boundary.
- Local packages depend on each other by version, like `copilotkit: ^0.1.0`,
  not with `path:`. The root `pubspec.yaml` is a pub workspace, so they
  resolve to the copies in this repository.
- Widgets live in `widgets/`, not `view/`.

`phoenix` speaks the Phoenix channels protocol over `web_socket_channel`. It
never reconnects. The join token
of the Intelligence gateway is single-use, so a reconnect needs fresh
credentials, and only the transport that asks the runtime for them can do it
([ADR 0012](adr/0012-phoenix-client-for-intelligence.md)).

## Layout

Every package has one folder per feature in `lib/src/`, and every feature
folder has the same shape:

```text
lib/src/<feature>/
  <feature>.dart   barrel: exports what other features and the package use
  models/          immutable value types
  <name>.dart      logic classes: services, state holders, mappers
  bloc/            blocs (copilotkit_flutter only)
  widgets/         widgets (copilotkit_flutter only)
```

A feature only has the folders it needs. Code shared by several features is a
feature of its own, and code that doesn't depend on the SDK, like JSON
parsing, is a feature that imports no other, like `json`. No files sit directly in
`lib/src/`, and there is no `support/`, `utils/`, `helpers/` or `extensions/`
folder. Widgets and blocs sit in their folders, never at the root of a
feature.

Inside a feature, dependencies point one way: `widgets` → `bloc` → logic →
`models`. A model imports only other models, never I/O, streams or state
management.

Between features, dependencies form a fixed graph with no cycles. Both
packages have `client`, `agent`, `tools` and `context` features, so a feature
in the table is one of its own package, and "the core" is the `copilotkit`
barrel:

| Package | Feature | Layer | May import |
| --- | --- | --- | --- |
| `copilotkit` | `json` | Data | — |
| | `phoenix` | Data | — |
| | `transport` | Data | `phoenix` |
| | `threads` | Data | `phoenix` |
| | `memories` | Data | `phoenix` |
| | `trajectory` | Data | `phoenix` |
| | `tools` | Domain | — |
| | `context` | Domain | — |
| | `messages` | Domain | — |
| | `agent` | State | `messages`, `tools`, `json` |
| | `run` | Client | `transport`, `messages`, `agent`, `tools`, `context`, `json` |
| | `client` | Client | `run`, `transport`, `threads`, `memories`, `trajectory`, `messages`, `agent`, `tools`, `context` |
| `copilotkit_flutter` | `client` | Presentation | the core |
| | `activities` | Presentation | the core |
| | `a2ui` | Presentation | `activities`, `agent`, `chat`, `client`, `context`, the core |
| | `agent`, `tools`, `context` | Presentation | `client`, the core |
| | `chat` | Presentation | `client`, the core |
| | `learning` | Presentation | `client`, `agent`, `tools`, the core |
| | `threads` | Presentation | the core |
| | `memories` | Presentation | the core |

A feature imports another feature only through its barrel
(`package:copilotkit/src/tools/tools.dart`), never one of its files; a model may
import another feature's model directly. The package barrel
(`lib/copilotkit.dart`) exports only feature barrels, and uses `show` / `hide`
to keep internal types private. A new feature, or a new edge between
features, is a design change: add it to this table in the same pull request,
in the lowest layer it fits.

A `/// @docImport` on a `library;` directive, used only to link a symbol in
a doc comment, isn't a feature edge and doesn't go in the table. It imports
the other feature's barrel, never one of its files.

One export crosses a package boundary: the `copilotkit_flutter` barrel
re-exports `package:copilotkit/copilotkit.dart`, so a Flutter app imports
only `copilotkit_flutter`. A future front end built on the core may
re-export the same barrel. No other library re-exports another package, and
nothing re-exports a file under `copilotkit`'s `lib/src/`.

`ack` is the one dependency whose types are part of the public API:
`ClientTool.parameters` is an `ack` `ObjectSchema`. No package re-exports
it, so every package or app that builds a schema declares `ack` in its
`pubspec.yaml` and imports `package:ack/ack.dart` itself.

`a2ui_flutter` and `a2ui_core` are the A2UI renderer
([ADR 0018](adr/0018-a2ui-renderer.md)). Only the `a2ui` feature imports
them, and its public signatures name their catalog types:
`CopilotA2ui.catalogs` and `A2uiActivityRenderer.catalogs` are lists of
`a2ui_flutter` `CatalogImplementation`s. Like `ack`, nothing re-exports them, so an app
that builds its own catalog declares `a2ui_flutter` and `a2ui_core` (and
`json_schema_builder` for component schemas) in its `pubspec.yaml`, at
versions that resolve with the exact ones `copilotkit_flutter` pins.

`ag_ui`, `json` and `phoenix` are implementation details of `copilotkit`.
No other package imports them, and `copilotkit` exports none of them:

- `json` is imported under `lib/src/` and `tool/` through its barrel,
  `package:copilotkit/src/json/json.dart`, and features convert to and from
  `Map<String, Object?>` at the call site.
- `phoenix` is imported only by the data features that open channels:
  `transport`, `threads`, `memories` and `trajectory`.
- `ag_ui` is how the core talks to the runtime. The transport that speaks
  it is internal, and the message models convert to and from it with
  `@internal` members (`Message.fromAgUi`, `Message.toAgUi`). A public
  signature names an `ag_ui` type only on an `@internal` or
  `@visibleForTesting` member, and public doc comments and READMEs don't
  name `ag_ui` types. Only `transport`, `messages`, `agent` and `run`
  import it; `tools`, `context` and `client` never do. In a package's
  `api.txt`, the `ag_ui` types it names are listed under
  `package:ag_ui/...`, and every member that names one ends in `internal`
  or `visible for testing`. `api_summary` doesn't show annotations on
  parameters, so a `@visibleForTesting` parameter reads like any other. A
  member that isn't marked but names a `(non-public)` type, like the
  `AgentTransport? transport` parameter of `CopilotKitClient.new`, needs a
  reviewer to check it.

Tests mirror `lib/src/`: `lib/src/tools/models/tool_call_view.dart` is covered
by `test/src/tools/models/tool_call_view_test.dart`. Tests of a package as a
whole sit at the top of `test/`, outside the mirror: `test/api_test.dart`
checks the public API against the package's `api.txt` (the summary of what
its library exports, from `package:api_summary`), and
`test/fixtures_test.dart` checks the wire fixtures. The A2UI fixtures
recorded from real runtimes, in `copilotkit`'s `test/fixtures/a2ui/`, are
also replayed end to end by `copilotkit_flutter`'s
`test/a2ui_recorded_fixtures_test.dart`: an HTTP client from
`package:http/testing` answers the SDK's requests with the recorded
streams, so the transport, the SSE decoder, the agent's event mapper, the
surface registry and the widgets all run. `copilotkit`'s
`test/live_test.dart` runs against a real runtime and is skipped unless
`COPILOTKIT_LIVE_RUNTIME_URL` is set, so it never runs on CI
([ADR 0015](adr/0015-live-tests-behind-a-flag.md)).

## Data flow

A message the user sends goes down the layers to the runtime, and the
agent's reply comes back up as state:

```text
chat widget          adds a ChatMessageSent event
  ▼
CopilotChatBloc      calls CopilotKitClient.runAgent
  ▼
CopilotKitClient     hands the agent to its AgentRunner
  ▼
AgentRunner          opens a Turn and streams runs until no tool call is left
  ▼
RunStreamer          builds the run's input with RunInputBuilder
  ▼
AgUiTransport        sends the run and streams AG-UI events back
  ▲
CopilotAgent.apply   folds each event into the state with AgentEventMapper
  ▲
CopilotAgent.stream  emits each new state
  ▲
CopilotChatBloc      mirrors it with emit.forEach as a CopilotChatState
  ▲
chat widget          rebuilds
```

When a run ends with tool calls, `AgentRunner` hands the turn to its
`ToolCallRunner`, which runs each call with a `ToolCallExecutor`. A
`FrontendTool` handler returns its result. A `HumanInTheLoopTool` waits in
`ToolResponses` until the app calls `CopilotKitClient.respondToToolCall`
([ADR 0009](adr/0009-human-in-the-loop-responses.md)). Each result is applied
to the agent as an event, and `AgentRunner` starts the next run.

`RunInputBuilder` sends the client's `properties` as the forwarded props of
every run. Props given to `runAgent` belong to its `Turn`: the turn's first
run takes them and merges them over `properties`, and the runs after tool
calls don't send them
([ADR 0017](adr/0017-run-scoped-forwarded-props.md)). `setProperty` and
`removeProperty` change `properties` for the runs that start afterwards;
each run reads a copy of them.

Activity messages are the agent's structured content, like an A2UI
surface, MCP App or progress step. `AgentEventMapper` adds or replaces one on
an `ACTIVITY_SNAPSHOT` (with `replace: false` it only adds a missing one),
patches its content with `JsonPatcher` on an `ACTIVITY_DELTA`, and keeps them
typed in a `MESSAGES_SNAPSHOT`; a snapshot without any keeps the agent's own,
as in the AG-UI TypeScript client. `RunInputBuilder` leaves them out of the
run's messages: they are for the app, not the agent. In Flutter,
`ChatRowMapper` turns each into a `ChatActivityRow`, and `ActivityWidget`
renders it with the `ActivityRenderer` registered for its type, or not at
all.

`CopilotA2ui` turns A2UI on: while mounted, it adds a context entry with
the schema of one of its catalogs (`A2uiCatalogSchema`), which the
runtime's A2UI middleware stamps on the surfaces it creates, and sets the
`a2uiCatalogAvailable` forwarded prop, which turns the middleware on for
every run ([ADR 0019](adr/0019-a2ui-catalog-advertising-and-protocol-baseline.md)).
It renders its child below an `A2uiActivityRenderer` with the same
catalogs. `A2uiActivityRenderer` is the `ActivityRenderer` for
`a2ui-surface`. A2UI surfaces live per thread, not per activity
([ADR 0020](adr/0020-a2ui-surfaces-live-per-thread.md)). The renderer keeps
an `A2uiSurfaceRegistry` for each agent whose activities it shows: one
`MessageProcessor` for the agent's thread, which follows `CopilotAgent.stream`
and applies every `a2ui-surface` activity of the state in message order. It
reads each activity's `a2ui_operations` as `A2uiOperations`, which drops the
routing `surfaceId` some agents put on an envelope and renames the
middleware's legacy basic catalog id. A cumulative snapshot applies only the
envelopes it adds; a surface's operations that match, as canonical JSON, the
ones already applied for the same activity are skipped; and a repeated
`createSurface` is dropped. A thread switch, or history that removes or
reorders the activities applied, rebuilds the surfaces from scratch. Each
`ActivityWidget` renders, with `A2uiSurfaceView`, the surfaces its activity
created (`ownerMessageId`), so a later activity updates a surface in place,
in the row where it was born.

The registry also keeps each surface's `A2uiSurfaceStatus`
([ADR 0021](adr/0021-a2ui-surface-lifecycle.md)). A status-only activity
(the middleware's `building`, `retrying` or `failed`) is kept under the
activity's id until its operations name a surface, and the status then
moves to the surface id as ready. Operations rejected before a surface
exists make it rejected; rejected later, the surface keeps its last tree
and is ready but stale. Every error goes once to the registry's `errors`,
and is logged. `A2uiActivityRenderer` wraps its child in a
`ChatRowFilterScope` that hides the `render_a2ui` and `log_a2ui_event` tool
calls and the `a2ui_action_context_*` messages; `CopilotChatProvider` maps
rows with the filters of the scopes above it, so `chat` learns names to
hide without importing `a2ui`.

The actions a surface emits go back to the agent
([ADR 0022](adr/0022-a2ui-user-actions.md)). The registry listens to its
processor's `onAction` and hands each action, as an `A2uiUserAction`, to an
`A2uiActionDispatcher`, which `A2uiActivityRenderer` builds with the
nearest `CopilotKit` client. The dispatcher calls `runAgent` with no message
and the action as run-scoped `forwardedProps` (`a2uiAction.userAction`),
and reads the end of the turn into an `A2uiActionStatus` the registry keeps
per surface: pending, failed, or dropped when `runAgent` returned `false`.
With `reportErrorsToAgent`, the registry also batches its errors into one
`a2ui_error` action per turn.

An agent opened on an existing thread, or switched to one, gets its
conversation back through `AgentRunner`'s `ThreadConnector`: it clears the
agent, asks the transport to `connect` to the thread, and applies the replayed
events like those of a run. A turn holds the replay, so a stop cancels it.

## The example app

`example/` is an app built on the SDK. It follows the rules for a package,
with its features in `lib/` instead of `lib/src/`:

- `main.dart` reads the runtime URL and runs `App`, which provides the
  `CopilotKit` client to the widget tree.
- Each feature (`app`, `chat`, `demo`, `a2ui`, ...) has a barrel and only
  the folders it needs: `models/` for the app's JSON models, logic classes
  like `WeatherService` at its root, and `widgets/`. Features import each
  other only through their barrels, without cycles: `app` puts the `a2ui`
  feature's button in the chat's app bar, and `a2ui` reuses the chat's
  message list and composer.
- `a2ui` is the A2UI reference: its catalog (`ItemCatalog`) and a class per
  component (`ItemCardComponent`, with its schema and builder) at its root,
  and the components' plain Flutter widgets in `widgets/`.
- A page provides what its view reads: `ChatPage` wraps `ChatView` in a
  `CopilotChatProvider`.
- It imports the SDK only through the `copilotkit_flutter` barrel, `ack`
  to build tool schemas, and `a2ui_flutter`, `a2ui_core` and
  `json_schema_builder` to build its A2UI catalog. It doesn't declare
  `copilotkit` in its `pubspec.yaml`.
- Tests mirror `lib/`: `lib/demo/weather_service.dart` is covered by
  `test/demo/weather_service_test.dart`.
  `test/a2ui/widgets/a2ui_page_test.dart` replays the A2UI flow recorded in
  `test/fixtures/a2ui/` through the real client and page, the way
  `copilotkit_flutter`'s recorded fixture test does, and
  `test/a2ui_live_test.dart` runs it against a real runtime, skipped unless
  `COPILOTKIT_LIVE_RUNTIME_URL` is set.

## Following the architecture

The rules in this document and in [`CONVENTIONS.md`](CONVENTIONS.md) hold
in the code today, and no CI check enforces the layering, so each change
keeps them by design and each review checks them.

Before you change code:

1. Find the package, the feature and the layer the change belongs to, using
   the [feature table](#layout) and the [layers](#layers).
2. Put each new type in the folder its kind calls for: `models/`, a logic
   class at the feature root, `bloc/` or `widgets/`.
3. Import other features only through their barrels, and only along the
   edges in the table.

A change that needs to break one of these rules is a design change, not an
exception. Make it on purpose:

- Update this document, or `CONVENTIONS.md` for a code convention, in the
  same pull request, so both keep matching the code. A new feature, a new edge between features, a new cross-package
  import or export, or a new dependency in a public signature all count.
- Record the decision as an ADR in [`adr/`](adr/) when the reason isn't
  obvious from the change: its context, the decision, and its consequences.

These commands check the package boundaries before you push. The first one
lists only the `copilotkit_flutter` barrel, and the others find nothing:

```sh
rg -n "^export 'package:" packages/*/lib
rg -l "package:(ag_ui/|copilotkit/src/(json|phoenix)/)" -g "*.dart" \
  packages/copilotkit_flutter example
rg -l "package:ag_ui/" packages/copilotkit/lib/src \
  -g '!**/src/{transport,messages,agent,run}/**'
```
