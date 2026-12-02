# 0020. A2UI surfaces live per thread, not per message

**Status:** Accepted

## Context

[ADR 0018](0018-a2ui-renderer.md) rendered each `a2ui-surface` activity with
a `MessageProcessor` of its own, so a surface lived in the activity that
created it. That breaks as soon as a surface outlives one activity
([#244](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/244)):

- **Updates across turns.** Each tool result gets a new activity id
  (`a2ui-surface-<surfaceId>-<toolCallId>` for operations an agent tool
  returns). An activity that holds only `updateComponents`,
  `updateDataModel` or `deleteSurface` for a surface created earlier has
  nothing to apply to in a processor of its own.
- **Repeated `createSurface`.** The middleware's cumulative snapshots repeat
  `createSurface` + `updateComponents` + `updateDataModel{path: "/"}` on one
  message id. `a2ui_core` throws `A2uiIntegrityError` on a second
  `createSurface` for a surface it has.
- **History.** A `MESSAGES_SNAPSHOT` (connect, thread switch) carries the
  thread's activities, typed since #93, and the surfaces must come back from
  them in order.

CopilotKit React keeps one processor for the chat and replays snapshots
onto it (`replaySnapshotOperations`): it drops `createSurface` for a surface
that exists, skips an operation list it applied already, and applies the
rest.

## Decision

- **One `MessageProcessor` per agent and thread**, in an
  `A2uiSurfaceRegistry`: a plain, mutable class in `copilotkit_flutter`'s
  `a2ui` feature that takes the `CopilotAgent` and the catalogs. It creates
  its processor with the first operation, disposes it when the agent's
  `threadId` changes, and closes with the agent (so with the client).
- **The agent's state is the source of truth.** The registry follows
  `CopilotAgent.stream`, not raw events, and applies each new or changed
  `a2ui-surface` activity in message order. Per activity and surface:
  - only the envelopes a cumulative snapshot adds apply (the prefix check of
    `A2uiOperations.envelopesAfter`);
  - a surface's operation list whose canonical JSON (sorted keys) matches
    the last one applied for the same message and surface is skipped, so key
    order doesn't matter;
  - `createSurface` for a surface that exists is dropped, and one that names
    another catalog is an `A2uiIntegrityError`;
  - each surface's operations apply on their own, and an `A2uiError` is
    reported as an `A2uiSurfaceError` (on `errors`, and to `onError`) for
    that surface only. The renderer forwards them to
    `FlutterError.reportError` until
    [#246](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/246)
    turns them into surface states.
- **Rebuilds.** History that removes or reorders the activities applied, as
  a `MESSAGES_SNAPSHOT` after a clear does, rebuilds the processor from
  scratch by replaying every activity. History with the same activities
  changes nothing, so the surfaces keep their state.
- **Placement is the app's.** `surfaces` maps each surface id to an
  `A2uiSurfaceEntry` with `ownerMessageId` (the activity that created it),
  `lastUpdatedMessageId` and `isSuperseded` (another surface was created or
  changed in a later turn, a hint for apps that freeze older surfaces). The
  chat renders a surface in the row of its owner activity with
  `A2uiSurfaceView`; an update-only activity renders nothing in its own row.
  `A2uiSurfaceView(surfaceId:)` shows a surface anywhere, with a placeholder
  while the thread has none.
- **Who owns the registries.** `A2uiActivityRenderer`, which `CopilotA2ui`
  wraps, keeps one registry per agent it renders for, and closes them when it
  is disposed or its catalogs change. An activity's agent is the one of the
  nearest `CopilotAgentScope`, or else the client's open agent whose
  messages hold the activity. `A2uiActivityRenderer.maybeOf` returns a
  registry for an app that places surfaces itself. The renderer, not
  `CopilotA2ui`, owns them so that an app whose runtime turns A2UI on by
  itself gets the same behavior.

## Alternatives

- **One processor per activity** (ADR 0018). Rejected: it can't apply an
  update or a delete that arrives in another activity.
- **Ingest raw AG-UI events.** Rejected: `ag_ui` stays inside `copilotkit`,
  and the agent's state already folds snapshots and deltas.
- **Rebuild the processor on every changed activity.** Rejected: every
  surface would remount on every streamed token, losing scroll and input
  state.
- **The registry decides placement** (pinned vs inline). Rejected: hosts
  differ, and the entry's ids are enough for either.

## Consequences

- An agent can create a surface in one turn and change one part of it in a
  later turn; the `SurfaceModel` stays the same and only the widgets bound to
  the changed data rebuild. The docs recommend binding each part to its own
  data path (`/items/N`).
- Re-applying a snapshot that changed an earlier envelope of a surface
  re-applies that surface's operations from its activity, which can override
  a later activity's update to the same data. Snapshots only stream while
  their activity is the latest, so this is not expected from the middleware.
- `isSuperseded` counts turns as user messages, so two surfaces of one turn
  are never superseded by each other.
- [#246](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/246)
  builds statuses on `errors` and on status-only activities, which the
  registry skips today, and
  [#96](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/96)
  sends actions through the registry's processor.
