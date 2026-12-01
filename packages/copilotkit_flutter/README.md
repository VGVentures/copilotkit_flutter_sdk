# Copilotkit Flutter

[![style: very good analysis][very_good_analysis_badge]][very_good_analysis_link]
[![Powered by Mason](https://img.shields.io/endpoint?url=https%3A%2F%2Ftinyurl.com%2Fmason-badge)](https://github.com/felangel/mason)
[![License: MIT][license_badge]][license_link]

Flutter widgets and blocs for the CopilotKit SDK.

## Installation 💻

**❗ In order to start using Copilotkit Flutter you must have the [Flutter SDK][flutter_install_link] installed on your machine.**

Install via `flutter pub add`:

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

## Learning from what the user does

> [!WARNING]
> Experimental. Learning captures a trajectory, which is in early access on
> CopilotKit Intelligence and needs the project to be enabled for it.
> Without that, capture stops after the refused join. See
> [Trajectories](../copilotkit/README.md#trajectories).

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

---

## Continuous Integration 🤖

Copilotkit Flutter comes with a built-in [GitHub Actions workflow][github_actions_link] powered by [Very Good Workflows][very_good_workflows_link] but you can also add your preferred CI/CD solution.

Out of the box, on each pull request and push, the CI `formats`, `lints`, and `tests` the code. This ensures the code remains consistent and behaves correctly as you add functionality or make changes. The project uses [Very Good Analysis][very_good_analysis_link] for a strict set of analysis options used by our team. Code coverage is enforced using the [Very Good Workflows][very_good_workflows_link].

---

## Running Tests 🧪

For first time users, install the [very_good_cli][very_good_cli_link]:

```sh
dart pub global activate very_good_cli
```

To run all unit tests:

```sh
very_good test --coverage
```

To view the generated coverage report you can use [lcov](https://github.com/linux-test-project/lcov).

```sh
# Generate Coverage Report
genhtml coverage/lcov.info -o coverage/

# Open Coverage Report
open coverage/index.html
```

[flutter_install_link]: https://docs.flutter.dev/get-started/install
[github_actions_link]: https://docs.github.com/en/actions/learn-github-actions
[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
[logo_black]: https://raw.githubusercontent.com/VGVentures/very_good_brand/main/styles/README/vgv_logo_black.png#gh-light-mode-only
[logo_white]: https://raw.githubusercontent.com/VGVentures/very_good_brand/main/styles/README/vgv_logo_white.png#gh-dark-mode-only
[mason_link]: https://github.com/felangel/mason
[very_good_analysis_badge]: https://img.shields.io/badge/style-very_good_analysis-B22C89.svg
[very_good_analysis_link]: https://pub.dev/packages/very_good_analysis
[very_good_cli_link]: https://pub.dev/packages/very_good_cli
[very_good_ventures_link]: https://verygood.ventures
[very_good_ventures_link_light]: https://verygood.ventures#gh-light-mode-only
[very_good_ventures_link_dark]: https://verygood.ventures#gh-dark-mode-only
[very_good_workflows_link]: https://github.com/VeryGoodOpenSource/very_good_workflows
