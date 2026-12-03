# CopilotKit Flutter

<a href="https://verygood.ventures">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/VGVentures/copilotkit_flutter_sdk/main/docs/assets/vgv_logo_light.svg">
    <img alt="Very Good Ventures" src="https://raw.githubusercontent.com/VGVentures/copilotkit_flutter_sdk/main/docs/assets/vgv_logo_dark.svg" width="300">
  </picture>
</a>

Developed with 💙 by [Very Good Ventures][very_good_ventures_link] 🦄

[![ci][ci_badge]][ci_link]
[![coverage][coverage_badge]][ci_link]
[![pub package][pub_badge]][pub_link]
[![License: MIT][license_badge]][license_link]
[![style: very good analysis][very_good_analysis_badge]][very_good_analysis_link]

---

Flutter widgets and blocs for the [CopilotKit](https://copilotkit.ai) SDK.
Add agent chat, frontend tools, shared state and human-in-the-loop to a
Flutter app. It re-exports
[`copilotkit`](https://pub.dev/packages/copilotkit), the pure Dart core.

## Installation 💻

Requires Flutter 3.47 or later.

```sh
flutter pub add copilotkit_flutter
```

## Reading the agent below the client

`CopilotAgentScope` opens an agent on the nearest `CopilotKit` client and
provides it to its subtree, so a tool card, a form or any other widget can
read the agent's state or edit its shared state without wiring the client by
hand. The client owns the agent: the scope never closes it.

```dart
CopilotAgentScope(
  agentId: 'ops',
  child: AgentStateBuilder<SharedState?>(
    selector: (state) => state.sharedState,
    builder: (context, shared) => Text('${shared?.toJson()}'),
  ),
)

// Below the scope, e.g. in a tool card or a button:
CopilotAgentScope.of(context).setSharedState(
  const SharedState({'theme': 'dark'}),
);
```

The agent's conversation is rebuilt when the runtime sends a
`MESSAGES_SNAPSHOT`, tool calls included, so tool calls that only exist in a
snapshot (a loaded history) render through `ToolCallWidget` like live ones.

## Asking the user

`CopilotHumanInTheLoop` registers a `HumanInTheLoopTool` while it is mounted
and renders its calls with their arguments decoded by the tool's `decode`.
`respond` is `null` until the call waits for the user, so a card can only
answer when it is time.

A tool's `parameters` is an [`ack`](https://pub.dev/packages/ack) schema.
Neither `copilotkit_flutter` nor `copilotkit` re-exports `ack`, so add it to
your app with `flutter pub add ack` and import it:

```dart
import 'package:ack/ack.dart';

final confirmAction = HumanInTheLoopTool(
  name: 'confirmAction',
  description: 'Ask the user to confirm an action before doing it.',
  parameters: Ack.object({'action': Ack.string()}),
  decode: ConfirmAction.fromJson,
);

CopilotHumanInTheLoop(
  tool: confirmAction,
  builder: (context, call, args, respond) => Column(
    children: [
      Text('${args?.action}'),
      if (respond != null) ...[
        FilledButton(
          onPressed: () => respond({'decision': 'approve'}),
          child: const Text('Approve'),
        ),
        OutlinedButton(
          onPressed: () => respond({'decision': 'reject'}),
          child: const Text('Reject'),
        ),
      ],
    ],
  ),
  child: const ChatPage(),
)
```

The widget the builder returns keeps its state while the call moves from
streaming to waiting to complete. Keep the tool stable across rebuilds (a
field, not a new instance in `build`): a different tool replaces the
registered one, and unmounting the widget while a call waits answers the call
as cancelled. The agent's `isRunning` stays `true` while a call waits; read
`CopilotAgentState.awaitingResponseIds` to know the agent waits for the user.

## Showing a component

`CopilotComponent` is the Flutter version of `useComponent`: it lets the
agent show a widget in the chat, with nothing to run in the app. It registers
a tool without a handler while it is mounted, and renders each call with the
arguments decoded by `decode`, partial while they stream in. The tool's
description starts with the same text as upstream's, so the agent knows the
tool only displays something.

```dart
// A field, not built in `build`: a new schema on each rebuild would register
// the tool again every time.
static final _parameters = Ack.object({
  'title': Ack.string(),
  'bars': Ack.list(Ack.object({'label': Ack.string(), 'value': Ack.double()})),
});

CopilotComponent<BarChartArgs>(
  name: 'showBarChart',
  description: 'Shows a horizontal bar chart of labelled values.',
  parameters: _parameters,
  decode: BarChartArgs.fromJson,
  builder: (context, call, args) => BarChartCard(call: call, args: args),
  child: const ChatPage(),
)
```

The call's result is `''`. The agent runs again after it, unless `followUp`
is `false`.

## Showing activities

The agent can stream structured content as activity messages, like an A2UI
surface or a progress step. `CopilotChatBloc` gives each one a
`ChatActivityRow` in place in the conversation; render it with
`ActivityWidget`, which uses the nearest `ActivityRenderer` for the
activity's type. An activity whose type has no renderer shows nothing.

```dart
ActivityRenderer(
  activityType: 'progress',
  builder: (context, activity) => Text('${activity.content['step']}'),
  child: const ChatPage(),
)

// In the chat's list:
switch (row) {
  ChatActivityRow(:final activity) => ActivityWidget(activity: activity),
  // ...
}
```

The widget keeps its state while snapshots and patches update the activity.

## Showing A2UI surfaces

[A2UI](https://a2ui.org) lets the agent build UI from a catalog of
components the app can render. Put a `CopilotA2ui` below `CopilotKit`
and above the chat. While it is mounted, it tells the runtime which
catalog the app renders, so the runtime turns A2UI on and gives the agent
its `render_a2ui` tool, and it renders the surfaces the agent creates,
which arrive as `a2ui-surface` activities, in the chat's `ActivityWidget`:

```dart
CopilotA2ui(
  protocol: A2uiProtocol.v1_0,
  child: const ChatPage(),
)
```

`protocol` is the A2UI version the agent generates surfaces in. Use
`A2uiProtocol.v1_0` with CopilotKit runtime 1.91 or later, and
`A2uiProtocol.v0_9` with earlier runtimes, which only generate v0.9.

By default the surfaces render with the v0.9 and v1.0 basic catalogs of
[`a2ui_flutter`](https://pub.dev/packages/a2ui_flutter). To add your own
components, build an `a2ui_flutter` `CatalogImplementation` and pass it
before the basic catalogs. The first catalog written for `protocol` is the
one the agent is told about. Create the list once, outside `build`.
`copilotkit_flutter` pins `a2ui_flutter` and `a2ui_core` to exact versions
and doesn't re-export them, so declare the same versions in your
`pubspec.yaml`:

```dart
final catalogs = [appCatalog, ...A2uiActivityRenderer.basicCatalogs];

CopilotA2ui(
  protocol: A2uiProtocol.v1_0,
  catalogs: catalogs,
  child: const ChatPage(),
)
```

Every run carries the advertised catalog's schema. The basic catalog alone
is about 31 KB in the request for v1.0 and 40 KB for v0.9, roughly 7,000 to
9,000 tokens. Advertise only the components you use with
`catalog.derive(catalogId: ..., components: [...])`.

When the runtime turns A2UI on by itself, with its `a2ui` config,
`A2uiActivityRenderer(catalogs: ..., child: ...)` renders the surfaces
without advertising a catalog.

### Quickstart: a custom catalog

The example app's A2UI screen
([`example/lib/a2ui/`](https://github.com/VGVentures/copilotkit_flutter_sdk/tree/main/example/lib/a2ui)) is a complete app to copy:
a catalog of three components, the agent's surfaces in the chat, one card
refreshed in place, and an action that carries local state. These are its
steps.

**1. Declare the A2UI packages** at the versions `copilotkit_flutter` pins,
and `json_schema_builder` for the schemas:

```yaml
dependencies:
  a2ui_core: 0.10.0
  a2ui_flutter: 0.6.0
  json_schema_builder: ^0.1.7
```

**2. Write each component** as a schema and a builder. The builder reads
its props with `ComponentProps`, writes a two-way bound prop with
`props.writable`, and runs an action with `props.action`:

```dart
final itemCard = ComponentImplementation(
  name: 'ItemCard',
  schema: Schema.object(
    description: 'One item. Bind every value to the item\'s own path.',
    properties: {
      'title': CommonSchemas.dynamicString,
      'price': CommonSchemas.dynamicNumber,
      'onRefresh': CommonSchemas.action,
    },
    required: ['title'],
  ),
  builder: (context, node, props, buildChild) => ItemCard(
    title: props.string('title') ?? '',
    price: props.number('price'),
    onRefresh: props.action('onRefresh'),
  ),
);
```

**3. Put them in a catalog** under your own id. A v0.9 surface draws on
one catalog, so add the basic components it lays them out with; a v1.0
catalog holds only your components and goes next to the basic one:

```dart
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;

final itemCatalog = CatalogImplementation(
  id: 'https://example.com/items/v0_9/catalog.json',
  components: [v0_9.BasicComponents.column, v0_9.BasicComponents.text, itemCard],
  themeSchema: v0_9.BasicComponents.api.themeSchema,
  protocolVersion: v0_9.BasicComponents.api.protocolVersion,
  definitions: v0_9.BasicComponents.api.definitions,
);
```

**4. Attach it** with `CopilotA2ui` above the chat. It advertises the
catalog, so the runtime stamps its id on the surfaces it creates, and the
chat's `ActivityWidget` renders them:

```dart
static final catalogs = [itemCatalog]; // once, outside build

CopilotA2ui(
  protocol: A2uiProtocol.v0_9, // v1_0 with CopilotKit runtime 1.91+
  catalogs: catalogs,
  child: const ChatPage(),
)
```

**5. Turn A2UI on in the runtime** for the agent, and give it a
fixed-schema tool for updates, so a small change never depends on the model
writing a valid surface:

```ts
const runtime = new CopilotRuntime({
  agents,
  a2ui: { injectA2UITool: true, agents: ["a2ui"] },
});

// refresh_item's result: one card, in place.
return { a2ui_operations: [{ version: "v0.9",
  updateDataModel: { surfaceId, path: `/items/${itemIndex}`, value: item } }] };
```

**6. Handle actions.** An action reaches the agent as a turn of its own,
with the context its component declared (see [Actions](#actions)). The
example's cards keep pins in the surface's data, at `/pinnedIds`, and its
filter writes `/filter/max`; the refresh action reads both, so the agent
gets `{"itemIndex": 2, "pinnedIds": ["a", "b"], "filterMax": 25}`.

To update one card alone, the agent binds each card to its own
`/items/<index>` and lists the cards by id, as the next section shows. A
template over `/items` renders the same list, but its cards can't each
carry their own index in an action.

### Surfaces live per thread

A surface belongs to the agent's thread, not to the activity that created
it. The chat shows it in the row of that activity, and a later activity,
in the same turn or a later one, updates it in place: an activity that
only changes or deletes a surface shows nothing in its own row. The
surfaces render below a `CopilotAgentScope`, or, without one, for the
client's agent whose messages hold the activity. Moving the agent to
another thread starts with no surfaces, and the thread's history rebuilds
them.

To show a surface somewhere else, like a panel pinned above the chat, use
`A2uiSurfaceView`. `A2uiActivityRenderer.maybeOf(context)` returns the
thread's `A2uiSurfaceRegistry`, whose `surfaces` say which activity created
each surface and which changed it last. `isSuperseded` is `true` once
another surface was created or changed in a later turn, for apps that
freeze older surfaces:

```dart
A2uiSurfaceView(
  surfaceId: 'dashboard',
  placeholder: const Text('No dashboard yet'),
)
```

To let the agent change one part of a surface cheaply, bind each part to
its own data path. A list of cards whose texts read `/items/0/name`,
`/items/1/name` and so on is updated by a single small operation, and only
the card bound to it rebuilds:

```json
{"version": "v0.9", "updateDataModel": {"surfaceId": "cities", "path": "/items/1", "value": {"name": "Arequipa"}}}
```

### Loading and error states

Before a surface paints, the runtime reports where it is, and
`A2uiSurfaceRegistry.statuses` keeps it as an `A2uiSurfaceStatus`:

- `A2uiSurfaceBuilding`: the agent is generating it (`progressTokens` is a
  rough count of what streamed so far).
- `A2uiSurfaceRetrying`: the runtime rejected an attempt and the agent is
  trying again (`attempt` of `maxAttempts`, with the `errors` found).
- `A2uiSurfaceReady`: it is painted. When later operations fail, it keeps
  its last tree and `isStale` is `true` until operations apply again.
- `A2uiSurfaceFailed`: the agent gave up (`error`).
- `A2uiSurfaceRejected`: the app couldn't apply its operations, like a
  surface of a catalog it doesn't render (`cause`).

The chat shows a small row of text for building, retrying, failed and
rejected surfaces. Give `CopilotA2ui` (or `A2uiActivityRenderer`) builders
to show your own, or give them to one `A2uiSurfaceView`:

```dart
CopilotA2ui(
  protocol: A2uiProtocol.v1_0,
  building: (context, status) => const LinearProgressIndicator(),
  failed: (context, status) => ErrorRow(message: status.error),
  rejected: (context, status) => const ErrorRow(message: 'Unavailable'),
  child: const ChatPage(),
)
```

The default building row announces once to screen readers that the
surface is building; a builder of your own makes its own announcement.

Malformed operations never throw: the registry's `errors`, and
`errorsOf(surfaceId)` for one surface, report them once, together with the
errors a surface raises while it renders, and they are logged with
`dart:developer`. They are not sent to the agent unless you turn on
`reportErrorsToAgent` (see [Actions](#actions)).

The chat hides the runtime's A2UI plumbing below the renderer: the
`render_a2ui` and `log_a2ui_event` tool calls and the
`a2ui_action_context_*` messages (`A2uiActivityRenderer.hiddenChatRows`).
Put `CopilotChatProvider` below `CopilotA2ui` for that. Hide more rows with
a `ChatRowFilterScope`:

```dart
ChatRowFilterScope(
  filter: const ChatRowFilter(toolNames: {'log_analytics'}),
  child: const ChatPage(),
)
```

### Actions

When the user taps a button or submits a form on a surface, the component
fires its `event` action, and the action goes back to the agent: it starts
a turn with no user message, and the action travels as the run's forwarded
props, `{"a2uiAction": {"userAction": {...}}}`, which is where the
runtime's A2UI middleware reads it. The middleware writes the action into
the thread's history itself, and the chat hides that entry. The
`userAction` is the A2UI `action` body: `name`, `surfaceId`,
`sourceComponentId`, `timestamp` and `context`, plus `userMessage`,
`catalogId` and `metadata` when the action has them (`A2uiUserAction`).

The `context` is how an action carries local state. Its entries are
resolved against the surface's data when the action fires, so bind them to
the paths the user changed. A refresh button whose context reads the pinned
items and a slider's value:

```json
{
  "id": "refresh-2",
  "component": "Button",
  "child": "refresh-2-label",
  "action": {
    "event": {
      "name": "refresh_item",
      "context": {
        "itemIndex": 2,
        "pinnedIds": {"path": "/pinnedIds"},
        "filterMax": {"path": "/filter/max"}
      }
    }
  }
}
```

sends `"context": {"itemIndex": 2, "pinnedIds": ["a", "b"], "filterMax": 30}`.
A2UI v1.0 writes the bindings as `{"@path": "/filter/max"}`; the action
the agent gets is the same.

The registry's `actionStatuses` keeps the last action of each surface while
it is `A2uiActionPending`, and after it is `A2uiActionFailed` (its turn
ended with an error) or `A2uiActionDropped` (the agent was already in a
turn, so nothing was sent; the action is not queued). A surface ignores
its other actions while one is pending. The surface shows a small row of
text for each; pass `action` to `CopilotA2ui`, `A2uiActivityRenderer` or
one `A2uiSurfaceView` to show your own:

```dart
CopilotA2ui(
  protocol: A2uiProtocol.v1_0,
  action: (context, status) => switch (status) {
    A2uiActionPending() => const LinearProgressIndicator(),
    A2uiActionFailed() => const ErrorRow(message: 'That did not work.'),
    A2uiActionDropped() => const ErrorRow(message: 'Wait for the reply.'),
  },
  child: const ChatPage(),
)
```

Actions go through the nearest `CopilotKit` client. With
`reportErrorsToAgent: true`, the surfaces' errors go to the agent too, as
an action named `a2ui_error` whose context lists them, so it can fix what it
sent. It is off by default. Only the errors of what arrives during a turn,
and those a surface raises while it renders, are reported, in one action
once the turn ends; after one report nothing more is reported until the
user acts again.

## Learning from what the user does

> [!WARNING]
> Experimental. Learning captures a trajectory, which is in early access on
> CopilotKit Intelligence and needs the project to be enabled for it.
> Without that, capture stops after the refused join. See
> [Trajectories](https://pub.dev/packages/copilotkit#trajectories).

Set `learning` on `CopilotKit` to capture a trajectory for Automatic
Learning while it is mounted, then say what to capture:

```dart
CopilotKit(
  runtimeUrl: runtimeUrl,
  learning: const CopilotLearning(),
  child: MaterialApp(
    navigatorObservers: [CopilotNavigatorObserver()],
    home: const ChatPage(),
  ),
)

// In a tool card: the tap is captured with the call's thread and tool.
CopilotAction(
  name: 'approve',
  child: FilledButton(onPressed: approve, child: const Text('Approve')),
)
```

`CopilotNavigatorObserver` records `navigation` events from route names,
and `CopilotAction` records a `click` for a tap on its child without taking
the tap from it. Record outcomes with
`CopilotKit.of(context).emitTrajectoryEvent('deal.approved', {...})`.
Capture is opt-in and records no text the user types; ask for the user's
consent first. Nothing is captured without `learning`.

## Contributing

To run the tests and the checks CI runs, see [CONTRIBUTING.md][contributing_link].

[ci_badge]: https://github.com/VGVentures/copilotkit_flutter_sdk/actions/workflows/main.yaml/badge.svg
[ci_link]: https://github.com/VGVentures/copilotkit_flutter_sdk/actions/workflows/main.yaml
[contributing_link]: https://github.com/VGVentures/copilotkit_flutter_sdk/blob/main/CONTRIBUTING.md
[coverage_badge]: https://raw.githubusercontent.com/VGVentures/copilotkit_flutter_sdk/main/coverage_badge.svg
[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
[pub_badge]: https://img.shields.io/pub/v/copilotkit_flutter.svg
[pub_link]: https://pub.dev/packages/copilotkit_flutter
[very_good_analysis_badge]: https://img.shields.io/badge/style-very_good_analysis-B22C89.svg
[very_good_analysis_link]: https://pub.dev/packages/very_good_analysis
[very_good_ventures_link]: https://verygood.ventures
