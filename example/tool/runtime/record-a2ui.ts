// Records the A2UI wire traffic of a Copilot Runtime as test fixtures for
// the Flutter SDK. See "Re-recording A2UI fixtures" in CONTRIBUTING.md.
//
//   npm run record:a2ui                                  # runtime/ (1.79)
//   npm run record:a2ui -- --runtime-dir ../runtime-1.91 # runtime-1.91/
//
// Each case starts the runtime of --runtime-dir in this process, on a free
// local port, with a scripted AG-UI agent instead of a model: no model, no
// key and no network beyond localhost. The runtime applies its own A2UI
// middleware, as it does for a Flutter client that advertises a catalog.
// The recorder posts what the Flutter client posts, reads the SSE stream the
// client would read, and writes one JSONL file per case to
// packages/copilotkit/test/fixtures/a2ui/<runtime version>/<case>.jsonl, or,
// for a case of the example app, to example/test/fixtures/a2ui/:
//
//   {"fixture": {...}}            header
//   {"info": {...}}               the runtime's GET /info
//   {"request": {...}}            a POST to the run or connect route
//   {"type": "RUN_STARTED", ...}  the events of its SSE stream, in order
//   ...                           more requests, each followed by its events
//
// Ids and timestamps are normalized so that a re-recording only changes
// what the runtime changed: every UUID becomes uuid-<n>, numbered in order
// of first appearance in the file, and the recorder picks every other id
// and the action timestamp itself.
import { createServer, type Server } from "node:http";
import { createRequire } from "node:module";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

process.env.COPILOTKIT_TELEMETRY_DISABLED = "true";
process.env.DO_NOT_TRACK = "1";

const here = dirname(fileURLToPath(import.meta.url));
const args = parseArgs(process.argv.slice(2));
const runtimeDir = resolve(here, args["runtime-dir"] ?? ".");
const outRoot = resolve(
  here,
  args.out ?? "../../../packages/copilotkit/test/fixtures/a2ui",
);

// Load the runtime, and the AG-UI client and rxjs it was installed with, from
// --runtime-dir, so one recorder serves every runtime generation.
const runtimeEntry = createRequire(join(runtimeDir, "package.json")).resolve(
  "@copilotkit/runtime/v2",
);
const fromRuntime = createRequire(runtimeEntry);
const { CopilotRuntime } = fromRuntime("@copilotkit/runtime/v2");
const { createCopilotNodeListener } = fromRuntime("@copilotkit/runtime/v2/node");
const { AbstractAgent, EventType } = fromRuntime("@ag-ui/client");
const { Observable } = fromRuntime("rxjs");
const middlewareEntry = fromRuntime.resolve("@ag-ui/a2ui-middleware");
const { runA2UIGenerationWithRecovery } = createRequire(middlewareEntry)(
  "@ag-ui/a2ui-toolkit",
);

const runtimeVersion = packageVersion(runtimeEntry, "@copilotkit/runtime");
const middlewareVersion = packageVersion(
  middlewareEntry,
  "@ag-ui/a2ui-middleware",
);

const basePath = "/api/copilotkit";

// The ids a2ui_flutter's basic catalog uses, and the one the middleware's
// own prompt teaches a model, which tool results below are written with.
const flutterCatalogId =
  "https://a2ui.org/specification/v0_9/catalogs/basic/catalog.json";
const legacyCatalogId = "https://a2ui.org/specification/v0_9/basic_catalog.json";

// A small inline v0.9 catalog: the components the cases use, with the
// required props of the basic catalog, in the context entry the Flutter
// client's CopilotA2ui sends. The real one carries every basic component.
const catalogContext = {
  description:
    "A2UI Component Schema — available components for generating UI " +
    "surfaces. Use these component names and properties when creating A2UI " +
    "operations.",
  value: JSON.stringify({
    catalogId: flutterCatalogId,
    components: {
      Column: { type: "object", required: ["children"] },
      List: { type: "object", required: ["children"] },
      Text: { type: "object", required: ["text"] },
      Button: { type: "object", required: ["child", "action"] },
    },
  }),
};

type Json = Record<string, any>;
type Message = Json;
type Event = Json;

// ---------------------------------------------------------------------------
// The scripted agent
// ---------------------------------------------------------------------------

// What the agent does in one invocation. `emit` sends an AG-UI event; `ids`
// derives deterministic ids from the run id.
type Script = (turn: Turn) => Promise<void> | void;

class Turn {
  constructor(
    readonly input: Json,
    readonly emit: (event: Event) => void,
  ) {}

  /** A deterministic id for this invocation. */
  id(name: string): string {
    return `${this.input.runId}-${name}`;
  }

  private get messages(): Message[] {
    return this.input.messages ?? [];
  }

  /** User messages typed by the user (not the middleware's action context). */
  get userTurn(): number {
    return this.messages.filter(
      (m) => m.role === "user" && !String(m.name ?? "").startsWith("a2ui_action_context_"),
    ).length;
  }

  /** Whether the run answers an A2UI action, in either middleware's form. */
  get isAction(): boolean {
    const last = this.messages.at(-1);
    if (!last) return false;
    if (last.role === "user") {
      return String(last.name ?? "").startsWith("a2ui_action_context_");
    }
    if (last.role !== "tool") return false;
    return this.messages.some(
      (m) =>
        m.role === "assistant" &&
        (m.toolCalls ?? []).some(
          (call: Json) =>
            call.id === last.toolCallId && call.function.name === "log_a2ui_event",
        ),
    );
  }

  /** Whether the last message is a tool result, as when the 0.0.16
   * middleware re-invokes the agent after a render. */
  get answersToolResult(): boolean {
    return !this.isAction && this.messages.at(-1)?.role === "tool";
  }

  text(text: string, messageId = this.id("text")): void {
    this.emit({ type: EventType.TEXT_MESSAGE_START, messageId, role: "assistant" });
    this.emit({ type: EventType.TEXT_MESSAGE_CONTENT, messageId, delta: text });
    this.emit({ type: EventType.TEXT_MESSAGE_END, messageId });
  }

  /** Streams a tool call whose arguments arrive in [chunks]. */
  toolCall(
    toolCallId: string,
    toolCallName: string,
    chunks: string[],
    parentMessageId = this.id("assistant"),
  ): void {
    this.emit({ type: EventType.TOOL_CALL_START, toolCallId, toolCallName, parentMessageId });
    for (const delta of chunks) {
      this.emit({ type: EventType.TOOL_CALL_ARGS, toolCallId, delta });
    }
    this.emit({ type: EventType.TOOL_CALL_END, toolCallId });
  }

  toolResult(toolCallId: string, content: string): void {
    this.emit({
      type: EventType.TOOL_CALL_RESULT,
      messageId: `${toolCallId}-result`,
      toolCallId,
      role: "tool",
      content,
    });
  }

  /** A server-side tool: its call, then its result. */
  backendTool(name: string, args: Json, result: string): void {
    const id = this.id(`${name}`);
    this.toolCall(id, name, [JSON.stringify(args)]);
    this.toolResult(id, result);
  }

  /** The frontend render_a2ui tool the middleware injects, as a model streams
   * it: its arguments in [chunks]. */
  render(chunks: string[], name = "render"): void {
    this.toolCall(this.id(name), "render_a2ui", chunks);
  }

  /** A server-side `generate_a2ui` tool that runs a sub-agent through the
   * toolkit's validate-and-retry loop, as the framework adapters do: each
   * attempt streams as a nested render_a2ui call of the sub-agent, and the
   * outer call's result is the toolkit's final envelope. */
  async generate(attempts: Json[]): Promise<void> {
    const outer = this.id("generate");
    this.toolCall(outer, "generate_a2ui", [JSON.stringify({ request: "Build it." })]);
    const recovery = await runA2UIGenerationWithRecovery({
      basePrompt: "Generate the surface.",
      catalog: JSON.parse(catalogContext.value),
      invokeSubagent: async (_prompt: string, attempt: number) => {
        const args = attempts[attempt - 1];
        this.toolCall(
          this.id(`subagent-render-${attempt}`),
          "render_a2ui",
          splitArgs(args),
          this.id(`subagent-${attempt}`),
        );
        return args;
      },
      buildEnvelope: (args: Json) =>
        JSON.stringify({ a2ui_operations: surfaceOps(args, legacyCatalogId) }),
    });
    this.toolResult(outer, recovery.envelope);
  }
}

class ScriptedAgent extends AbstractAgent {
  script!: Script;

  static of(script: Script): ScriptedAgent {
    const agent = new ScriptedAgent();
    agent.script = script;
    return agent;
  }

  clone(): ScriptedAgent {
    const cloned = super.clone() as ScriptedAgent;
    cloned.script = this.script;
    return cloned;
  }

  run(input: Json) {
    return new Observable((subscriber: any) => {
      const emit = (event: Event) => subscriber.next(event);
      void (async () => {
        emit({ type: EventType.RUN_STARTED, threadId: input.threadId, runId: input.runId });
        await this.script(new Turn(input, emit));
        emit({ type: EventType.RUN_FINISHED, threadId: input.threadId, runId: input.runId });
        subscriber.complete();
      })().catch((error) => subscriber.error(error));
    });
  }
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

function surfaceOps(args: Json, catalogId: string): Json[] {
  const { surfaceId, components, data } = args;
  return [
    { version: "v0.9", createSurface: { surfaceId, catalogId } },
    { version: "v0.9", updateComponents: { surfaceId, components } },
    ...(data ? [{ version: "v0.9", updateDataModel: { surfaceId, path: "/", value: data } }] : []),
  ];
}

/** Splits render_a2ui arguments the way a model streams them: the keys and
 * components first, then the data a few characters at a time. */
function splitArgs(args: Json): string[] {
  const json = JSON.stringify(args);
  const chunks: string[] = [];
  for (let i = 0; i < json.length; i += 48) chunks.push(json.slice(i, i + 48));
  return chunks;
}

const picks = {
  surfaceId: "picks",
  components: [
    { id: "root", component: "Column", children: ["title", "list"] },
    { id: "title", component: "Text", text: "Picks" },
    { id: "list", component: "List", children: { componentId: "card", path: "/items" } },
    { id: "card", component: "Text", text: { path: "title" } },
  ],
  data: { items: [{ title: "Lamp" }, { title: "Mug" }, { title: "Plant" }] },
};

const items = {
  surfaceId: "items",
  components: [
    { id: "root", component: "Column", children: ["card0", "card1", "card2", "refresh-2"] },
    { id: "card0", component: "Text", text: { path: "/items/0/title" } },
    { id: "card1", component: "Text", text: { path: "/items/1/title" } },
    { id: "card2", component: "Text", text: { path: "/items/2/title" } },
    {
      id: "refresh-2",
      component: "Button",
      child: "refresh-2-label",
      action: {
        event: {
          name: "refresh_item",
          context: {
            itemIndex: 2,
            pinnedIds: { path: "/pinnedIds" },
            filterMax: { path: "/filter/max" },
          },
        },
      },
    },
    { id: "refresh-2-label", component: "Text", text: "Refresh" },
  ],
  data: {
    items: [
      { id: "a", title: "Lamp", price: 24 },
      { id: "b", title: "Mug", price: 12 },
      { id: "c", title: "Plant", price: 28 },
    ],
    pinnedIds: ["a", "b"],
    filter: { max: 30 },
  },
};

function statusSurface(status: string, extra = false): Json {
  return {
    surfaceId: "order",
    components: [
      { id: "root", component: "Column", children: extra ? ["title", "status", "eta"] : ["title", "status"] },
      { id: "title", component: "Text", text: "Order 42" },
      { id: "status", component: "Text", text: { path: "/status" } },
      ...(extra ? [{ id: "eta", component: "Text", text: { path: "/eta" } }] : []),
    ],
    data: extra ? { status, eta: "Tomorrow" } : { status },
  };
}

const promo = {
  surfaceId: "promo",
  components: [
    { id: "root", component: "Column", children: ["headline"] },
    { id: "headline", component: "Text", text: "Free shipping this week" },
  ],
};

const receipt = {
  surfaceId: "receipt",
  components: [
    { id: "root", component: "Column", children: ["total"] },
    { id: "total", component: "Text", text: { path: "/total" } },
  ],
  data: { total: "$36.00" },
};

// Invalid trees. The 0.0.10 middleware validates only the structure of a
// tree (it has no catalog unless the server configures one), so the failure
// cases use structural errors, which both generations reject; the unknown
// component is the catalog error only 0.0.16 catches.
const unknownComponent = {
  surfaceId: "picks",
  components: [
    { id: "root", component: "Column", children: ["carousel"] },
    { id: "carousel", component: "Carousel", items: ["Lamp", "Mug"] },
  ],
};
const noRoot = {
  surfaceId: "picks",
  components: [{ id: "title", component: "Text", text: "Picks" }],
};
const duplicateIds = {
  surfaceId: "picks",
  components: [
    { id: "root", component: "Column", children: ["title"] },
    { id: "title", component: "Text", text: "Picks" },
    { id: "title", component: "Text", text: "More picks" },
  ],
};
const danglingChild = {
  surfaceId: "picks",
  components: [{ id: "root", component: "Column", children: ["title", "list"] }, { id: "title", component: "Text", text: "Picks" }],
};

const ops = (operations: Json[]) => JSON.stringify({ a2ui_operations: operations });

// The example app's catalog (example/lib/a2ui/item_catalog.dart), as the
// context entry its CopilotA2ui sends: the id, and the required props of the
// components the item_refresh case uses.
const exampleCatalogContext = {
  description: catalogContext.description,
  value: JSON.stringify({
    catalogId: "https://github.com/VGVentures/copilotkit_flutter_sdk/example/item_catalog/v0_9.json",
    components: {
      Column: { type: "object", required: ["children"] },
      ItemList: { type: "object", required: ["items"] },
      ItemCard: { type: "object", required: ["itemId", "title"] },
      RangeFilter: { type: "object", required: ["value"] },
    },
  }),
};

/** An ItemCard bound to /items/<index>, as the example agent's prompt asks. */
function itemCard(index: number): Json {
  const at = (key: string) => ({ path: `/items/${index}/${key}` });
  return {
    id: `card-${index}`,
    component: "ItemCard",
    itemId: at("id"),
    title: at("title"),
    subtitle: at("subtitle"),
    price: at("price"),
    pinnedIds: { path: "/pinnedIds" },
    onRefresh: {
      event: {
        name: "refresh_item",
        context: {
          itemIndex: index,
          pinnedIds: { path: "/pinnedIds" },
          filterMax: { path: "/filter/max" },
        },
      },
    },
  };
}

const itemSurface = {
  surfaceId: "items",
  components: [
    { id: "root", component: "Column", children: ["filter", "list"] },
    {
      id: "filter",
      component: "RangeFilter",
      label: "Up to",
      value: { path: "/filter/max" },
      min: 0,
      max: 100,
    },
    { id: "list", component: "ItemList", items: ["card-0", "card-1", "card-2"] },
    itemCard(0),
    itemCard(1),
    itemCard(2),
  ],
  data: {
    items: [
      { id: "a", title: "Lamp", subtitle: "Brass desk lamp", price: 24 },
      { id: "b", title: "Mug", subtitle: "Stoneware, 350 ml", price: 12 },
      { id: "c", title: "Plant", subtitle: "Snake plant", price: 28 },
    ],
    pinnedIds: [],
    filter: { max: 30 },
  },
};

/** What the agent says when the 0.0.16 middleware re-invokes it after a
 * render: a short reply and no tool call, which ends the run. */
function acknowledge(turn: Turn): boolean {
  if (!turn.answersToolResult) return false;
  turn.text("Done.");
  return true;
}

// ---------------------------------------------------------------------------
// The cases, mirroring CopilotKit's tools/runtime-conformance/ui-cases.mjs
// ---------------------------------------------------------------------------

type Step =
  | { run: string }
  | { action: Json }
  | { connect: true };

interface Case {
  note: string;
  steps: Step[];
  script: Script;
  /** The agent the client runs, when it is not `default`. */
  agentId?: string;
  /** The catalog context entry the client sends, when it is not the
   * shared small basic one. */
  catalog?: Json;
  /** Where the case's fixtures go, relative to this file, when they are not
   * the SDK's: a case of the example app is replayed by the example. */
  out?: string;
}

const cases: Record<string, Case> = {
  progressive_data: {
    note:
      "render_a2ui streams a List bound to /items; the data array grows item " +
      "by item, so the middleware paints cumulative snapshots on one messageId.",
    steps: [{ run: "Show me three picks." }],
    script: (turn) => {
      if (acknowledge(turn)) return;
      turn.render(splitArgs(picks));
    },
  },
  action_round_trip: {
    note:
      "Turn 1 renders a surface with a Button. The client then sends the " +
      "Button's action as forwardedProps.a2uiAction with no new message; the " +
      "agent answers with a tool result that updates /items/2.",
    steps: [
      { run: "Three suggestions under 30." },
      {
        action: {
          name: "refresh_item",
          surfaceId: "items",
          sourceComponentId: "refresh-2",
          timestamp: "2026-12-01T12:00:00.000Z",
          context: { itemIndex: 2, pinnedIds: ["a", "b"], filterMax: 30 },
        },
      },
    ],
    script: (turn) => {
      if (turn.isAction) {
        turn.backendTool(
          "refresh_item",
          { index: 2 },
          ops([
            {
              version: "v0.9",
              updateDataModel: {
                surfaceId: "items",
                path: "/items/2",
                value: { id: "c", title: "Fern", price: 22 },
              },
            },
          ]),
        );
        turn.text("I swapped the plant for a fern.");
        return;
      }
      if (acknowledge(turn)) return;
      turn.render(splitArgs(items));
    },
  },
  update_turn: {
    note:
      "Turn 1 renders the order surface; turn 2 renders the same surfaceId " +
      "again with a new component and data, so a second activity repeats " +
      "createSurface.",
    steps: [{ run: "Where is my order?" }, { run: "Add the delivery date." }],
    script: (turn) => {
      if (acknowledge(turn)) return;
      turn.render(
        splitArgs(turn.userTurn === 1 ? statusSurface("Packing") : statusSurface("Shipped", true)),
      );
    },
  },
  retry_then_success: {
    note:
      "A generate_a2ui tool runs a sub-agent through the toolkit's recovery " +
      "loop: attempt 1 has no root component, attempt 2 is valid, and the " +
      "outer result is the final envelope.",
    steps: [{ run: "Show me three picks." }],
    script: async (turn) => {
      if (acknowledge(turn)) return;
      await turn.generate([noRoot, picks]);
    },
  },
  failed_render: {
    note:
      "A generate_a2ui tool exhausts the toolkit's recovery loop: the three " +
      "attempts have no root, a duplicate id and a missing child, and the " +
      "outer result is the " +
      "a2ui_recovery_exhausted envelope.",
    steps: [{ run: "Show me three picks." }],
    script: async (turn) => {
      if (acknowledge(turn)) return;
      await turn.generate([noRoot, duplicateIds, danglingChild]);
    },
  },
  invalid_render: {
    note:
      "The agent calls render_a2ui directly with a component the client's " +
      "catalog doesn't have, and never retries.",
    steps: [{ run: "Show me three picks." }],
    script: (turn) => {
      if (acknowledge(turn)) return;
      turn.render(splitArgs(unknownComponent));
    },
  },
  delete_surface: {
    note:
      "Turn 1 renders a promo surface; in turn 2 a tool result deletes it.",
    steps: [{ run: "Any deals?" }, { run: "Dismiss it." }],
    script: (turn) => {
      if (acknowledge(turn)) return;
      if (turn.userTurn === 1) {
        turn.render(splitArgs(promo));
        return;
      }
      turn.backendTool(
        "dismiss_promo",
        {},
        ops([{ version: "v0.9", deleteSurface: { surfaceId: "promo" } }]),
      );
      turn.text("Dismissed.");
    },
  },
  history_snapshot: {
    note:
      "Two turns render and then update the order surface; the client then " +
      "reconnects to the thread, as an app does when it opens it again.",
    steps: [{ run: "Where is my order?" }, { run: "Has it shipped?" }, { connect: true }],
    script: (turn) => {
      if (acknowledge(turn)) return;
      if (turn.userTurn === 1) {
        turn.render(splitArgs(statusSurface("Packing")));
        return;
      }
      turn.backendTool(
        "track_order",
        {},
        ops([
          {
            version: "v0.9",
            updateDataModel: { surfaceId: "order", path: "/status", value: "Shipped" },
          },
        ]),
      );
      turn.text("It shipped.");
    },
  },
  tool_result: {
    note:
      "Two server tools return fixed-schema A2UI: show_order's result is the " +
      "a2ui_operations object, show_receipt's is that object encoded twice, as " +
      "a JSON string of a JSON string.",
    steps: [{ run: "Show my order and the receipt." }],
    script: (turn) => {
      if (acknowledge(turn)) return;
      turn.backendTool(
        "show_order",
        {},
        ops(surfaceOps(statusSurface("Packing"), legacyCatalogId)),
      );
      turn.backendTool(
        "show_receipt",
        {},
        JSON.stringify(ops(surfaceOps(receipt, legacyCatalogId))),
      );
      turn.text("Here you go.");
    },
  },
  item_refresh: {
    note:
      "The example app's A2UI flow, with its custom catalog: turn 1 renders an " +
      "ItemList of three ItemCards bound to /items/0 to /items/2 and a " +
      "RangeFilter bound to /filter/max. The user pins two items, moves the " +
      "filter to 25 and refreshes the third; the action carries that state " +
      "in its context, and the refresh_item server tool answers with one " +
      "updateDataModel of /items/2.",
    agentId: "a2ui",
    catalog: exampleCatalogContext,
    out: "../../test/fixtures/a2ui",
    steps: [
      { run: "Show me three suggestions under $30." },
      {
        action: {
          name: "refresh_item",
          surfaceId: "items",
          sourceComponentId: "card-2",
          timestamp: "2026-12-01T12:00:00.000Z",
          context: { itemIndex: 2, pinnedIds: ["a", "b"], filterMax: 25 },
        },
      },
    ],
    script: (turn) => {
      if (turn.isAction) {
        const args = {
          surfaceId: "items",
          itemIndex: 2,
          item: { id: "d", title: "Fern", subtitle: "Boston fern", price: 22 },
        };
        turn.backendTool(
          "refresh_item",
          args,
          ops([
            {
              version: "v0.9",
              updateDataModel: { surfaceId: args.surfaceId, path: "/items/2", value: args.item },
            },
          ]),
        );
        turn.text("I swapped the plant for a fern under $25.");
        return;
      }
      if (acknowledge(turn)) return;
      turn.render(splitArgs(itemSurface));
    },
  },
};

// ---------------------------------------------------------------------------
// The client side: what the Flutter client posts and keeps
// ---------------------------------------------------------------------------

/** Folds a run's events into the messages the Flutter client sends with the
 * next run: user, assistant (text and tool calls) and tool messages. Activity
 * messages stay out, as RunInputBuilder leaves them out. */
function foldMessages(messages: Message[], events: Event[]): Message[] {
  const result = messages.map((m) => ({ ...m }));
  const byId = new Map(result.map((m) => [m.id, m]));
  const assistant = (id: string) => {
    let message = byId.get(id);
    if (!message) {
      message = { id, role: "assistant" };
      result.push(message);
      byId.set(id, message);
    }
    return message;
  };
  const calls = new Map<string, Json>();
  for (const event of events) {
    switch (event.type) {
      case "TEXT_MESSAGE_START":
        assistant(event.messageId).content = "";
        break;
      case "TEXT_MESSAGE_CONTENT":
        assistant(event.messageId).content += event.delta;
        break;
      case "TOOL_CALL_START": {
        const call = { id: event.toolCallId, type: "function", function: { name: event.toolCallName, arguments: "" } };
        calls.set(event.toolCallId, call);
        const parent = assistant(event.parentMessageId ?? event.toolCallId);
        parent.toolCalls = [...(parent.toolCalls ?? []), call];
        break;
      }
      case "TOOL_CALL_ARGS":
        calls.get(event.toolCallId)!.function.arguments += event.delta;
        break;
      case "TOOL_CALL_RESULT":
        result.push({ id: event.messageId, role: "tool", toolCallId: event.toolCallId, content: event.content });
        byId.set(event.messageId, result.at(-1)!);
        break;
    }
  }
  return result;
}

async function post(url: string, body: Json): Promise<Event[]> {
  const response = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "text/event-stream" },
    body: JSON.stringify(body),
  });
  if (!response.ok) {
    throw new Error(`${url} answered ${response.status}: ${await response.text()}`);
  }
  const text = await response.text();
  const events: Event[] = [];
  for (const block of text.split(/\r?\n\r?\n/)) {
    const data = block
      .split(/\r?\n/)
      .filter((line) => line.startsWith("data:"))
      .map((line) => line.slice(5).replace(/^ /, ""))
      .join("\n");
    if (data) events.push(JSON.parse(data));
  }
  return events;
}

async function record(name: string, spec: Case): Promise<Json[]> {
  const agentId = spec.agentId ?? "default";
  const runtime = new CopilotRuntime({ agents: { [agentId]: ScriptedAgent.of(spec.script) } });
  const server: Server = createServer(createCopilotNodeListener({ runtime, basePath }));
  await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
  const { port } = server.address() as { port: number };
  const root = `http://127.0.0.1:${port}${basePath}`;
  const base = `${root}/agent/${agentId}`;
  const threadId = `thread-${name.replaceAll("_", "-")}`;
  // The runtime's GET /info, which the client reads before its first run.
  const lines: Json[] = [{ info: await (await fetch(`${root}/info`)).json() }];
  let messages: Message[] = [];
  let run = 0;
  try {
    for (const step of spec.steps) {
      let route = "run";
      let body: Json;
      if ("connect" in step) {
        route = "connect";
        body = { threadId, runId: `${threadId}-connect`, state: {}, messages: [], tools: [], context: [], forwardedProps: {} };
      } else {
        run++;
        const forwardedProps: Json = { a2uiCatalogAvailable: true };
        if ("run" in step) {
          messages = [...messages, { id: `user-${run}`, role: "user", content: step.run }];
        } else {
          forwardedProps.a2uiAction = { userAction: step.action };
        }
        body = {
          threadId,
          runId: `run-${run}`,
          state: {},
          messages,
          tools: [],
          context: [spec.catalog ?? catalogContext],
          forwardedProps,
        };
      }
      const events = await post(`${base}/${route}`, body);
      lines.push({ request: { route, body } }, ...events);
      if (route === "run") messages = foldMessages(messages, events);
    }
  } finally {
    await new Promise<void>((done) => server.close(() => done()));
  }
  return lines;
}

// ---------------------------------------------------------------------------
// Normalization and output
// ---------------------------------------------------------------------------

const uuid = /[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/gi;

/** Replaces each UUID with uuid-<n>, numbered by first appearance, and drops
 * event timestamps. */
function normalize(lines: Json[]): Json[] {
  const names = new Map<string, string>();
  const rename = (value: unknown): unknown => {
    if (typeof value === "string") {
      return value.replace(uuid, (match) => {
        const key = match.toLowerCase();
        if (!names.has(key)) names.set(key, `uuid-${names.size + 1}`);
        return names.get(key)!;
      });
    }
    if (Array.isArray(value)) return value.map(rename);
    if (value && typeof value === "object") {
      return Object.fromEntries(
        Object.entries(value)
          .filter(([key]) => key !== "timestamp" || !("type" in value))
          .map(([key, inner]) => [key, rename(inner)]),
      );
    }
    return value;
  };
  return lines.map((line) => rename(line) as Json);
}

async function main() {
  const selected = args.case ? [args.case] : Object.keys(cases);
  for (const name of selected) {
    const spec = cases[name];
    if (!spec) throw new Error(`Unknown case ${name}. Cases: ${Object.keys(cases).join(", ")}`);
    const outDir = join(spec.out ? resolve(here, spec.out) : outRoot, runtimeVersion);
    mkdirSync(outDir, { recursive: true });
    const lines = normalize(await record(name, spec));
    const header = {
      fixture: {
        source: "recorded",
        runtimeVersion,
        middlewareVersion,
        case: name,
        recorder: "example/tool/runtime/record-a2ui.ts",
        note: spec.note,
      },
    };
    const file = join(outDir, `${name}.jsonl`);
    writeFileSync(file, [header, ...lines].map((line) => JSON.stringify(line)).join("\n") + "\n");
    console.log(`${file}: ${lines.length} lines`);
  }
}

function parseArgs(argv: string[]): Record<string, string> {
  const parsed: Record<string, string> = {};
  for (let i = 0; i < argv.length; i++) {
    const match = /^--([\w-]+)(?:=(.*))?$/.exec(argv[i]);
    if (!match) throw new Error(`Unexpected argument ${argv[i]}`);
    parsed[match[1]] = match[2] ?? argv[++i];
  }
  return parsed;
}

/** The version of [name], read from the package.json above its [entry]. */
function packageVersion(entry: string, name: string): string {
  let dir = dirname(entry);
  while (!dir.endsWith(join("node_modules", ...name.split("/")))) {
    const parent = dirname(dir);
    if (parent === dir) throw new Error(`No package.json for ${name}`);
    dir = parent;
  }
  return JSON.parse(readFileSync(join(dir, "package.json"), "utf8")).version;
}

await main();
