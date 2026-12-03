# 0017. Run-scoped forwarded props

**Status:** Accepted

## Context

`CopilotKitClient` takes `properties` once, in its constructor, and
`RunStreamer` sends that map as `RunAgentInput.forwardedProps` on every run.
Nothing can send a forwarded prop for one run only.

A2UI user actions need exactly that
([#96](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/96),
[#243](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/243)).
The CopilotKit runtime's A2UI middleware (`@ag-ui/a2ui-middleware` 0.0.10 and
0.0.16) reads the action from `forwardedProps.a2uiAction.userAction`, and
CopilotKit React's `runA2UIAction` sets it, calls `runAgent` without a user
message, and restores the props in `finally`. The middleware writes the
history entry of the action itself, so the action must reach one run and
never the next one: a second run that carried it would replay the action.

Without a run-level value, the only way is to change the client-wide map
around the call. That races with any other run of the client, and when the
call is dropped because the agent is in a turn
([ADR 0014](0014-run-agent-during-a-turn.md)) the action stays in the map and
goes out with the next run.

## Decision

`CopilotKitClient.runAgent` and `AgentRunner.run` take
`Map<String, Object?> forwardedProps = const {}`:

```dart
await client.runAgent(
  'default',
  forwardedProps: {
    'a2uiAction': {'userAction': action.toJson()},
  },
);
```

- **Merge.** `RunInputBuilder` merges the run's props over the client's
  `properties`, shallowly: a key in both takes the run's value, and a nested
  map is replaced, not merged. With no run props the input is built as
  before, so `forwardedProps` is `null` when the client has no `properties`.
- **The first run of the turn only.** The `Turn` holds the props, and the
  first run to stream takes them (`Turn.takeForwardedProps`). The runs that
  follow frontend tool results or human-in-the-loop answers in the same turn
  send the client's `properties` alone, so an action is never replayed.
- **Dropped calls.** A `runAgent` that returns `false` creates no turn, so
  its props are discarded with its message, and nothing is kept for a later
  run.
- **Naming.** `forwardedProps` is AG-UI's name for the field and the name
  React uses, so the runtime's docs map one to one.

`CopilotChatBloc` doesn't change: chat messages carry no run props.

## Alternatives

- **Change the client-wide `properties` around the call**, as React does.
  Rejected: it races with any other agent's run on the same client, and a
  dropped call leaks the props into the next run.
- **Send the run props on every run of the turn.** Rejected: the middleware
  logs the action on the run that receives it, so a follow-up run after a
  tool call would log it again.
- **A deep merge.** Rejected for now: no caller needs to change one key of a
  nested client prop, and a shallow merge is what a reader expects from
  `{...properties, ...forwardedProps}`.

## Consequences

- `runAgent` gains an optional parameter. Callers and mocks that don't pass
  it are unchanged; `api.txt` of both packages changes.
- If a later record turns a dropped `runAgent` into a queue (ADR 0014,
  Alternatives), the queued props must be queued with their message.
- #96 sends an A2UI action with this parameter, without touching client
  state.
