# 0019. Advertise the A2UI catalog, and A2UI 1.0 as the protocol baseline

**Status:** Accepted

## Context

[ADR 0018](0018-a2ui-renderer.md) renders the A2UI surfaces the runtime
sends, but the client never tells the runtime what it can render
([#245](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/245)).
So a runtime without an `a2ui` config never turns A2UI on, and one with it
stamps a catalog id the client may not have.

What the runtime expects was checked in the installed code:

| Package | Version | Where |
| --- | --- | --- |
| `@copilotkit/runtime` | 1.79.0 | `example/tool/runtime` |
| `@ag-ui/a2ui-middleware` | 0.0.10 | `example/tool/runtime` |
| `@copilotkit/runtime` | 1.91.0 | another local project's `node_modules` |
| `@ag-ui/a2ui-middleware` | 0.0.16 | the same project, a dependency of 1.91.0 |
| `@copilotkit/react-core`, `@copilotkit/a2ui-renderer` | 1.79.0 | another local project's `node_modules` |
| `a2ui_core` | 0.10.0 | the pub cache |

- **Turning A2UI on.** In both runtimes, `handle-run.mjs` passes
  `providerA2UIHasCatalog: input.forwardedProps?.a2uiCatalogAvailable === true`
  to `configureAgentForRequest` (`handlers/shared/agent-utils.mjs`), which
  adds the A2UI middleware when that flag is set and the runtime's `a2ui`
  config doesn't say `enabled: false`, or when that config turns A2UI on.
  With the flag, `injectA2UITool` defaults to `true`, so the agent gets the
  `render_a2ui` tool. The runtime's `a2ui.agents` limits which agents get the
  middleware either way.
- **The catalog.** Both middleware versions find the context entry whose
  description is exactly
  `A2UI Component Schema — available components for generating UI surfaces. Use these component names and properties when creating A2UI operations.`
  (em dash U+2014), and read `JSON.parse(entry.value).catalogId`. The
  catalog id a surface gets is the runtime's `defaultCatalogId`, else that
  `catalogId`, else the one the model passed (unless it is `basic`), else a
  default. The default is the legacy
  `https://a2ui.org/specification/v0_9/basic_catalog.json` in 0.0.10, and in
  0.0.16 the same for v0.9 or the v1.0 basic catalog's id for 1.0.
- **The protocol.** 0.0.10 always writes `version: "v0.9"` envelopes.
  0.0.16 reads `protocolVersion` from the same value (`"1.0"` gives 1.0, and
  anything else or nothing gives v0.9), writes envelopes in it, and
  validates the model's components against the value's `components`.
- **The shape React sends.** React 1.79.0 sends `{catalogId, components}`
  in the v0.9 inline shape, with no common types. The 1.91 React client,
  which sends `catalog.toJson()` for 1.0 and a `common_types.json` bundle
  for v0.9 according to #245, was not installed and was not checked.
- **`a2ui_core`.** `Catalog.toJson()` is the catalog document, with
  `catalogId` and `protocolVersion` at the top level.
  `Catalog.toV09InlineCatalog()` is the v0.9 shape
  `{catalogId, components, functions, theme}`, whose components reference
  `common_types.json#/$defs/...`. A v0.9 surface rejects a 1.0 catalog, and
  the other way around.
- **Encoding.** `RunInputBuilder` JSON-encodes each `AgentContextEntry.value`
  map once, which is what `JSON.parse` expects. A value encoded to a string
  first would arrive encoded twice, and `catalogId` would be `undefined`.

The client's forwarded props were fixed at construction: `properties` is a
constructor argument, and run props
([ADR 0017](0017-run-scoped-forwarded-props.md)) last one run. Nothing could
add a prop to every run from a widget mounted later.

## Decision

- **`CopilotA2ui(protocol:, catalogs:, child:)`** is the one place an app
  turns A2UI on. While mounted, on the nearest `CopilotKit` client, it:
  - adds the context entry with `A2uiCatalogSchema.description` and the
    advertised catalog's schema as a `Map`, through `CopilotContext`;
  - sets the `a2uiCatalogAvailable: true` forwarded prop;
  - renders the agent's surfaces in its child with an
    `A2uiActivityRenderer` over the same `catalogs`.

  It removes the entry and the prop on dispose. An app names its catalogs
  once, so the advertised catalog is always one the renderer has: it is the
  first of `catalogs` that `protocol` accepts, and no runtime check is
  needed. `A2uiCatalogSchema` and `A2uiProtocol` hold the logic (which
  catalog, which shape) as plain classes, for tests and for an app that
  wires its client by hand. It follows `CopilotContext` (a widget that owns
  an entry for its lifetime) rather than the `attach(client, agentId:)`
  sketched in #245, which would have left the app to undo it and to pass the
  catalogs to the renderer a second time.
- **Shapes.** For `A2uiProtocol.v1_0` the value is `catalog.toJson()`, with
  `protocolVersion: "1.0"` added when the document declares none. For
  `A2uiProtocol.v0_9` it is `catalog.toV09InlineCatalog()` plus
  `"common_types.json": {"$defs": ...}`, the v0.9 common types its
  components reference. `a2ui_core` 0.10.0 exposes that document only
  through `Catalog.commonTypesSchema`, an `@internal` member. The exact pin
  of ADR 0018 makes that safe for this version, and a test fails when an
  upgrade drops a referenced definition.
- **Client-wide props.** `CopilotKitClient` gains `properties` (a read-only
  view), `setProperty(key, value)` and `removeProperty(key)`. `RunStreamer`
  reads a copy of them for each run, as it calls `headers` for each run. A
  run already built keeps the props it was built with. When no prop is set,
  a run sends no forwarded props, as before.
- **Protocol baseline: A2UI 1.0** on CopilotKit runtime 1.91 or later
  (`@ag-ui/a2ui-middleware` 0.0.16 or later): it is the version `a2ui_core`
  is built around, with `@path` bindings, several catalogs per surface, and
  the hidden user message that keeps an action's history. **v0.9** stays
  for runtime 1.79 (middleware 0.0.10). `protocol` has no default, because
  the right value depends on the runtime: 1.0 on a 1.79 runtime produces
  v0.9 envelopes naming a 1.0 catalog, which `a2ui_core` rejects. The first
  middleware version with 1.0 is somewhere in 0.0.11 to 0.0.16 and was not
  bisected, so the docs say "1.91 or later".
- **The legacy catalog id rename stays** in `A2uiOperations`. Without
  `CopilotA2ui`, an app that only renders (its runtime turns A2UI on with an
  `a2ui` config) still gets the legacy id from 0.0.10, and so does a
  surface replayed from a thread that ran before the app advertised.

## Size

The schema goes into every run. Measured with `a2ui_core` 0.10.0's basic
catalogs, as UTF-8 bytes:

| Protocol | JSON value | In the request (value encoded as a string) | Request part, gzipped |
| --- | --- | --- | --- |
| 1.0, `toJson()` | 27,585 | 30,732 | 6,364 |
| v0.9, inline + common types | 36,381 (30,793 without the bundle) | 39,601 | 6,328 |

That is roughly 7,000 to 9,000 model tokens per run. An app that uses a few
components advertises a smaller catalog, made with
`catalog.derive(catalogId: ..., components: [...])` and passed in `catalogs`.

## Alternatives

- **`CopilotA2ui(...).attach(client, agentId:)`** as in #245. Rejected: the
  app repeats its catalogs for the renderer, and has to detach by hand.
- **A2UI in the core's run input**, e.g. adding the prop when the context
  holds the schema entry. Rejected: the core stays free of A2UI.
- **The prop in the `CopilotKit` widget's `properties`.** It works without a
  core change, but each app has to remember it, and it stays on when the
  A2UI widget is gone.
- **`setProperties(Map)`**, as React's core has. Rejected: a widget that
  owns one key would read, merge and write back the whole map.
- **A default `protocol`.** Rejected for now; see above. With
  `RuntimeInfo.version` public, the widget could pick it.
- **No common types for v0.9.** Neither middleware reads them, and React
  1.79 sends none, but the components point at them, so the model would see
  references it can't resolve. They cost about 5.6 KB.

## Consequences

- A runtime without an `a2ui` config renders A2UI for a Flutter app that
  mounts `CopilotA2ui`.
- `CopilotKitClient` and `copilotkit_flutter` gain public API, and both
  `api.txt` files change. Two `CopilotA2ui`s on one client share the prop:
  the first to be disposed removes it. Put one per client.
- The description string is a contract with the middleware, not a
  documented API. A test pins it, and the wire fixtures of
  [#247](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/247)
  check it against recorded runs.
- Still to do: the opt-in "A2UI catalog capabilities" and guideline text
  entries, and a warning when `GET /info` limits A2UI to other agents
  (`a2ui.agents`). The second needs `RuntimeInfo`, which the core doesn't
  export yet.
- Not checked here: a live run against a runtime, where `render_a2ui`
  creates a surface with the advertised catalog id and it renders.
