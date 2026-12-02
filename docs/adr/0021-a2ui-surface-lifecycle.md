# 0021. A2UI surface lifecycle, errors and hidden plumbing rows

**Status:** Accepted

## Context

[#246](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/246)
asks for the states between "the agent started a surface" and "the surface
is painted", and for a defined path for bad payloads. What the runtime and
`a2ui_core` 0.10.0 do, checked in `@ag-ui/a2ui-middleware` 0.0.10 and
0.0.16:

- Before the first paintable snapshot, the middleware sends `a2ui-surface`
  activities with a `status` and no `a2ui_operations`, on the message id
  the painted snapshot later replaces (`a2ui-surface-<outer call id>`):
  - `{status: "building"}`, then `{status: "building", progressTokens}`
    about every 20 estimated tokens (both versions);
  - `{status: "retrying", attempt, maxAttempts, errors: [{code, path,
    message}]}` (both);
  - `{status: "failed", error, attempts: [{attempt, ok, errors}],
    maxAttempts}` when the recovery adapter gives up (both);
  - `{status: "failed", error, errors?}` at the end of a run whose
    `render_a2ui` call never streamed a valid surface, and `{status:
    "failed", error}` for a call left unanswered by a previous run (0.0.16
    only). 0.0.16 also stamps `debugExposure` when configured.
- The middleware validates only what `render_a2ui` streams. Operations an
  agent tool returns pass through as activities unchecked.
- `processMessages` throws `A2uiError`s and also reports each to the
  surface group's `onError` (synchronously when the surface doesn't exist,
  a microtask later through the surface when it does), and to an
  `outboundListener`. Errors a surface raises while rendering, like a
  failed data write or an invalid action, only reach `onError`.
- Without a `ValidationConfig`, an unknown component type is accepted and
  renders nothing.

The synthetic fixtures `a2ui_building_painted`, `a2ui_retrying_painted`,
`a2ui_failed`, `a2ui_invalid_after_good` and `a2ui_unknown_catalog` pin
these shapes until the recorded fixtures of #247 replace them.

## Decision

- **Statuses live in the registry.** `A2uiSurfaceRegistry.statuses` maps
  each key to a sealed `A2uiSurfaceStatus`: `A2uiSurfaceBuilding`,
  `A2uiSurfaceRetrying`, `A2uiSurfaceReady`, `A2uiSurfaceFailed` or
  `A2uiSurfaceRejected`. A status-only activity is keyed by its message id
  (the surface id is not known yet); once its operations name a surface, the
  status moves to the surface id. Each status carries the message id it
  came from, so a row shows what its activity built or failed to
  (`idsShownAt`).
- **The last good tree stays.** The processor checks each component batch
  with the cross-message checks off but unknown component types rejected.
  A batch that fails leaves the surface as it was; the surface is
  `A2uiSurfaceReady(isStale: true)` until operations apply again. A
  status-only snapshot replacing an activity that painted marks its
  surfaces stale the same way. Operations rejected before the surface
  exists, like an unknown catalog, make it `A2uiSurfaceRejected`.
- **One error stream.** `errors` (and `errorsOf(surfaceId)`) carries the
  thrown `A2uiError`s with their stack traces, and the renderer errors from
  `onError`, wrapped in an `A2uiError` whose `cause` is the
  `A2uiRendererError`. The processor's own reports of the errors it throws
  are dropped: those emitted while it processes, and the one a surface
  emits a microtask later. The registry sets no `outboundListener`, so
  there is no third copy. Each error is logged with `dart:developer`
  instead of `FlutterError.reportError`, so a bad payload never fails a
  test or crashes a debug build.
- **Builder hooks.** `A2uiSurfaceView` takes `building`, `failed` and
  `rejected`. `A2uiActivityRenderer` and `CopilotA2ui` take the same three
  and provide them to every view below, so the chat rows use the host's
  design. The defaults are a row of text; the default building row
  announces once with `SemanticsService.sendAnnouncement`.
- **Hidden plumbing rows.** `chat` gets `ChatRowFilter` and
  `ChatRowFilterScope`, which hide rows by tool name and message-name
  prefix. `A2uiActivityRenderer` wraps its child in a scope with
  `hiddenChatRows` (`render_a2ui`, `log_a2ui_event`,
  `a2ui_action_context_`). `CopilotChatProvider` builds its mapper from the
  merged scopes above it. `a2ui` now imports `chat`; `chat` imports
  nothing of `a2ui`.

## Alternatives

- **Errors from `onError` only.** Rejected: it loses the error type and
  stack trace that `A2uiSurfaceRejected.cause` needs.
- **`reportErrorsOnly` on the processor.** Rejected: it applies a payload
  message by message, so a malformed envelope no longer rejects it whole.
- **Strict graph validation.** Rejected: a surface may arrive across
  several messages, and v0.9 leaves orphans behind by design.
- **The hide list on `CopilotChatProvider` or the core client.** Rejected:
  the app would wire it by hand, or the core would learn about chat rows.

## Consequences

- `A2uiSurfaceError.messageId` is nullable: a renderer error belongs to no
  activity.
- A host that provides its own `building` builder makes its own
  announcement.
- A chat provider above `A2uiActivityRenderer` doesn't see its filter and
  shows the plumbing rows.
- `reportErrorsToAgent` is deferred to
  [#96](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/96),
  which adds the action path it needs.
