# 0022. A2UI user actions

**Status:** Accepted

## Context

[#96](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/96)
asks for the actions a user takes on an A2UI surface, like a button tap,
to reach the agent, with loading and failed states.
[#246](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/246)
adds an opt-in `reportErrorsToAgent` that sends the surfaces' errors the
same way. What the runtime and the renderers do, checked in
`@ag-ui/a2ui-middleware` 0.0.10 and 0.0.16, CopilotKit React 1.79 and
`a2ui_core` 0.10.0:

- The middleware reads the action from
  `forwardedProps.a2uiAction.userAction`: `{name, surfaceId,
  sourceComponentId?, context?, timestamp?}`. It writes the history entry
  itself: 0.0.10 appends a `log_a2ui_event` tool call and its result, and
  0.0.16 a user message named `a2ui_action_context_<43 base64url chars>`
  whose content is `A2UI user action:` and the action's JSON, which it
  filters out of `RUN_STARTED` and `MESSAGES_SNAPSHOT`. Both serialize the
  whole `userAction`, so extra fields reach the agent.
- React's `runA2UIAction` sets the prop on the client, calls `runAgent`
  without a message and removes the prop in `finally`. Its provider builds
  the `userAction` from the renderer's action: `name`, `surfaceId`,
  `sourceComponentId`, `context`, `timestamp`.
- `a2ui_core` emits an `A2uiRendererAction` on the surface group's
  `onAction`, with the `context` resolved against the surface's data. It is
  the same in v0.9 and v1.0: only the binding syntax of the component
  differs (`{"path": ...}` against `{"@path": ...}`), and v1.0 may add
  `metadata`.
- `runAgent` returns `false`, and sends nothing, while the agent is in a
  turn ([ADR 0014](0014-run-agent-during-a-turn.md)).

The synthetic fixtures `a2ui_action_round_trip_0_0_10` and
`a2ui_action_round_trip_0_0_16` pin the outgoing props and the update that
comes back until #247 records real ones.

## Decision

- **The wire.** `A2uiActionDispatcher` sends an `A2uiUserAction` with
  `runAgent(agentId, forwardedProps: action.forwardedProps)` and no
  message ([ADR 0017](0017-run-scoped-forwarded-props.md)), so the action
  reaches one run and never leaks into the next. The `userAction` is the
  A2UI `action` body (`A2uiRendererAction.toJson` without the null
  fields), React's five fields plus `userMessage`, `catalogId` and
  `metadata` when the action has them: the spec defines them for the agent,
  and both middleware versions pass them through.
- **Statuses next to the surface statuses.** The registry that owns the
  processor also listens to its actions, and keeps an `A2uiActionStatus`
  per surface in `actionStatuses`, with `actionStatusChanges`, the way it
  keeps `statuses`. `A2uiSurfaceView` shows an `action` builder's row under
  the painted surface; `A2uiActivityRenderer` and `CopilotA2ui` take the
  same builder, like `building`, `failed` and `rejected`. A turn that ends
  well clears the status.
- **A busy agent drops, and says so.** An action taken while the agent is
  in a turn is `A2uiActionDropped`: nothing is sent and nothing is queued.
  A surface ignores its own actions while one of them is pending, so a
  double tap sends one action and the pending row stays.
- **Error reports are batched and bounded.** With `reportErrorsToAgent`,
  the registry reports errors as an action named `a2ui_error` whose
  `context.errors` lists each error's `code`, `message`, `surfaceId`,
  `messageId` and `path` when known:
  - Errors raised during a turn wait for it to end and go in one action,
    because an action sent during a turn would be dropped.
  - Errors of activities applied out of a turn, like a thread's replay,
    are history and are not reported.
  - After a report, nothing more is reported until the user acts again,
    by an action or a message, so an agent that keeps sending a bad
    surface is not asked again and again.

## Alternatives

- **Disable the surface while the agent runs.** Rejected: `a2ui_flutter`
  has no way to disable components from outside, and graying out every
  surface during every turn hides the cause. The dropped status says why
  nothing happened.
- **Queue the action for the end of the turn.** Rejected for the reasons
  ADR 0014 gives for messages; it can be added on top of the dropped
  status.
- **Set the prop client-wide, like React.** Rejected in ADR 0017.
- **Send React's five fields only.** Rejected: it drops the
  `userMessage` the A2UI spec defines for the agent, and the middleware
  takes the whole object.
- **One error report per error.** Rejected: each would start a turn, and
  all but the first would be dropped.

## Consequences

- An action shows up in the chat as whatever the agent answers; the
  middleware's history entry stays hidden by `hiddenChatRows`, whose
  `a2ui_action_context_` prefix matches what 0.0.16 writes.
- An action needs a `CopilotKit` client above the renderer; without one it
  goes nowhere.
- An error raised just as the user sends a message can be dropped with its
  report; the report is logged with the error either way.
