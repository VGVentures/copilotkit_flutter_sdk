# 0018. A2UI renderer: `a2ui_flutter` inside `copilotkit_flutter`

**Status:** Accepted

## Context

A2UI surfaces reach the client as activity messages of the type
`a2ui-surface` ([#93](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/93)).
Their content holds `a2ui_operations`: `createSurface`, `updateComponents`,
`updateDataModel` and `deleteSurface` envelopes, in A2UI v0.9 from
`@ag-ui/a2ui-middleware` 0.0.10 (CopilotKit runtime 1.79) and in v0.9 or 1.0
from 0.0.16 (runtime 1.91). The spike
([#94](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/94))
had to pick what renders them, and where that code lives.

Three renderers were on the table, checked on pub.dev in December 2026:

- **`genui`** (0.10.4, Flutter team). Discontinued on pub.dev, with
  `a2ui_flutter` as its replacement. It depends on `a2ui_core: ^0.1.0`, ten
  minors behind the current one, and pulls in `audioplayers`, `url_launcher`,
  `video_player`, `video_player_win`, `flutter_markdown_plus`,
  `genai_primitives` and `stream_transform`. Its API is a chat-session
  framework that owns the conversation with the model, which CopilotKit
  already owns.
- **`a2ui_flutter` 0.6.0 + `a2ui_core` 0.10.0** (Flutter team, the A2UI
  project's own Dart renderer). `a2ui_core` is pure Dart: a
  `MessageProcessor` that validates and applies envelopes of v0.9, v0.9.1 and
  1.0 against catalogs, reactive surface models, and the v0.9 and v1.0 basic
  catalogs. `a2ui_flutter` adds `A2uiSurface` and Material implementations
  of the basic components, and takes custom components as
  `ComponentImplementation`s in a `CatalogImplementation`. Its own
  dependencies are `a2ui_core`, `path_parsing` and `video_player`; with
  `a2ui_core`'s, the workspace gains 14 packages (`csslib`, `decimal`,
  `email_validator`, `html`, `json_schema_builder`, `preact_signals`,
  `rational`, the five `video_player` packages and the two A2UI ones), all
  MIT, BSD-3-Clause or Apache-2.0. It is WASM-ready. It is pre-1.0 and
  ships a breaking minor about once a week: 0.1.0 on 4 November, 0.6.0 on
  1 December.
- **An in-house renderer.** It would reimplement the envelope validation,
  JSON Pointer data binding, the expression language, the catalog schemas
  and every basic component, and follow the protocol's changes by hand.

CopilotKit React builds A2UI into its main package: `@copilotkit/react-core`
1.91.0 depends on `@copilotkit/a2ui-renderer` and `@a2ui/web_core`, and pins
`@a2ui/web_core` exactly (`0.15.0`, no caret).

## Decision

- **Renderer: `a2ui_flutter` and `a2ui_core`.** They are what the A2UI
  project maintains for Flutter and what replaced `genui`, they speak every
  protocol version the runtime sends, and they leave the conversation to
  CopilotKit. An in-house renderer would be the same code, maintained by us.
- **Placement: a feature of `copilotkit_flutter`, `lib/src/a2ui/`,** not a
  package of its own, as React does. Apps depend on one package and the
  repository releases one; the core `copilotkit` stays free of A2UI.
- **Pin exact versions:** `a2ui_flutter: 0.6.0` and `a2ui_core: 0.10.0`, as
  React pins `@a2ui/web_core`. A caret allows nothing on a 0.x package with
  weekly breaking minors, and an exact pin makes every upgrade a deliberate
  change, with its own pull request, tests and changelog entry.
- **No re-export.** `copilotkit_flutter`'s public API names
  `CatalogImplementation`, but its barrel re-exports nothing from
  `a2ui_flutter` or `a2ui_core`. An app that builds its own catalog declares
  them itself, as it does `ack`. `a2ui_flutter`'s v0.9 and v1.0 basic
  catalogs share names (`basicCatalog`, `BasicComponents`) and are imported
  with prefixes, and a custom component's schema also needs
  `json_schema_builder`, so a `show` list would be long and still
  incomplete.
- **Wire compatibility, kept in `A2uiOperations`:** it drops a top-level
  routing `surfaceId` from an envelope, which some agents add and
  `a2ui_core` rejects (React's `stripRoutingSurfaceId`), and renames the
  legacy basic catalog id that the 0.0.10 middleware stamps when the client
  advertises no catalog,
  `https://a2ui.org/specification/v0_9/basic_catalog.json`, to the v0.9
  basic catalog's current id.
- **Scope of the first renderer.** `A2uiActivityRenderer(catalogs:, child:)`
  registers the `ActivityRenderer` for `a2ui-surface`, with both basic
  catalogs by default. Each activity renders its own surfaces with its own
  `MessageProcessor`. Cumulative snapshots apply only the envelopes they add,
  and a snapshot that changes an earlier envelope rebuilds the surfaces.

## Alternatives

- **`genui`.** Rejected: discontinued, built on a stale `a2ui_core`, heavier,
  and it owns the model conversation.
- **An in-house renderer.** Rejected: it duplicates a maintained renderer and
  would drift from the protocol.
- **A separate `copilotkit_a2ui` package.** It would keep `a2ui_flutter` and
  `video_player` out of apps that don't render A2UI, and decouple
  `copilotkit_flutter`'s releases from `a2ui_flutter`'s. Rejected for one
  package to depend on, configure and release, as in React. The costs are
  below.
- **A caret constraint.** Rejected: `^0.6.0` is the same as `0.6.0` for any
  newer minor, and a patch could still change rendering without review.

## Consequences

- Every app that depends on `copilotkit_flutter` pulls in `a2ui_flutter`,
  `a2ui_core` and their 12 transitive packages, whether it renders A2UI or
  not. Unused Dart code is tree-shaken from the build, but `video_player` is
  a native plugin: its iOS and Android code is linked into every app, and
  its web implementation registers itself. The example app still builds for
  the web with WebAssembly.
- `a2ui_flutter`'s breaking minors become `copilotkit_flutter` releases:
  every upgrade of the pin is a pull request in this repository and, when it
  changes what apps see, a breaking `copilotkit_flutter` release.
- An app that declares `a2ui_flutter` itself must accept the pinned version,
  so its constraint has to move with `copilotkit_flutter`'s.
- A surface lives in the activity that created it. An update in a later
  activity, history rebuilt from a `MESSAGES_SNAPSHOT`, and `deleteSurface`
  across activities need a thread-scoped registry, which
  [#244](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/244)
  adds behind the same `A2uiActivityRenderer`. Advertising the catalog to the
  runtime ([#245](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/245)),
  lifecycle states and errors
  ([#246](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/246))
  and user actions
  ([#96](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/96))
  build on this feature.
- A payload the processor rejects is reported to `FlutterError.reportError`
  until #246 gives errors a channel of their own.
