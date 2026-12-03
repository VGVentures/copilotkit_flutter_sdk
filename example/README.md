# example

CopilotKit Flutter SDK demo app.

## Local Copilot Runtime

The app talks to a Copilot Runtime server. A local one lives in
`tool/runtime/`.

**Requirements:** Node.js 20+ and an API key for the model provider.

The model key is read from an environment variable. Set it in your shell (for
example in `~/.zshrc`); never commit it to a file in this repo. The script
checks the variable that matches the provider of `COPILOTKIT_MODEL`:

| Provider | `COPILOTKIT_MODEL` example | Key variable |
| --- | --- | --- |
| OpenAI (default) | `openai:gpt-5-mini` | `OPENAI_API_KEY` |
| Google Gemini | `google:gemini-3.8-flash` | `GOOGLE_API_KEY` |
| Anthropic | `anthropic:claude-sonnet-4-5` | `ANTHROPIC_API_KEY` |
| MiniMax | `minimax:<model>` | `MINIMAX_API_KEY` |
| Vertex AI | `vertex:<model>` | GCP application default credentials |

Instead of exporting variables, you can put them in `example/tool/.env`, which
`start_runtime.sh` loads and git ignores. Variables already set in your shell
win over the file.

```sh
COPILOTKIT_MODEL=google:gemini-3.8-flash
GOOGLE_API_KEY=<your key>
```

For an OpenAI-compatible server (Azure, OpenRouter, Ollama), use an `openai:`
model and set `OPENAI_BASE_URL`.

```sh
export OPENAI_API_KEY=<your key>
./example/tool/start_runtime.sh

# or, with Gemini
export GOOGLE_API_KEY=<your key>
COPILOTKIT_MODEL=google:gemini-3.8-flash ./example/tool/start_runtime.sh
```

The script installs dependencies on first run and prints the runtime URLs,
including your LAN address for physical devices:

```
Copilot Runtime (openai:gpt-5-mini) listening on:
  http://localhost:8200/api/copilotkit
  http://192.168.1.23:8200/api/copilotkit
```

Check it is up with `curl http://localhost:8200/api/copilotkit/info`.

Optional environment variables:

| Variable | Default | Purpose |
| --- | --- | --- |
| `PORT` | `8200` | Port to listen on. |
| `COPILOTKIT_MODEL` | `openai:gpt-5-mini` | Model used by the `default` agent. |

From an Android emulator use `10.0.2.2` instead of `localhost`; from a
physical device use the LAN URL. In Chrome use `localhost`.

### Model availability

<!-- prettier-ignore -->
> [!WARNING]
> Older models, such as `google:gemini-2.5-flash`, aren't available to new
> API keys. The runtime still starts and `/info` still responds, but every
> message fails. Use the model that the error message recommends.

## Learning with Intelligence

With a CopilotKit Intelligence project, the runtime records the app's
conversations as threads, and Automatic Learning turns them into Insights and
reviewable Skills. This is optional: without `CPK_INTELLIGENCE_API_KEY` the
runtime serves plain SSE, exactly as before.

| Variable | Default | Purpose |
| --- | --- | --- |
| `CPK_INTELLIGENCE_API_KEY` | none | Project API key. Setting it turns Intelligence mode on. |
| `CPK_INTELLIGENCE_LEARNING_CONTAINER_ID` | `flutter-example` | Learning container that threads are assigned to. |

`example/tool/.env.example` lists them. The key is server-side only: keep it in
your shell or in the git-ignored `example/tool/.env`, never in the app or in a
committed file. The container id must be 1-64 lowercase letters, numbers or
single hyphens (for example `expense-review`); the runtime refuses to start
with an invalid one.

<!-- prettier-ignore -->
> [!IMPORTANT]
> A thread's container is permanent. The runtime assigns it before the
> thread's first run, and the thread can never move to another container or
> be backfilled. The app keeps one thread id across launches (see
> `lib/app/thread_id_store.dart`) and opens its agent on it, so a device's
> conversation stays in one thread. Create the container before the first
> message. To start a new thread, clear the app's data.

Set it up:

1. Log in with `npx copilotkit@latest login` and
   `npx copilotkit@latest project select`, or open the
   [Intelligence dashboard](https://dashboard.operations.copilotkit.ai/). The
   project needs Learning available.
2. In the dashboard, open Learning and create a container whose id matches
   `CPK_INTELLIGENCE_LEARNING_CONTAINER_ID` (default `flutter-example`).
3. Put `CPK_INTELLIGENCE_API_KEY` in `example/tool/.env` and start the runtime.
   Its first line names the mode:
   `Copilot Runtime (<model>, Intelligence, Learning container "<id>")`.
   If every message fails with `404 {"error":"Failed to initialize thread"}`,
   the container doesn't exist in the project yet. Create it, then send
   again.
4. Run the app and chat. The app reuses one thread per install, so collect
   several threads by clearing the app's data between conversations or by using
   several devices or simulators.
5. In the dashboard, check that the threads appear under AG-UI Streams and that
   the container's readiness count goes up.
6. An automatic run needs 15 eligible threads by default and is scheduled daily
   (02:00 UTC by default). To check sooner, choose **Start manual run now** on
   the container.
7. When the run finishes, open the container's Insights. They should describe
   patterns from your conversations (todos, weather, approvals). Skills are
   proposed there for review; nothing reaches the agent until you publish one.

Tap and navigation capture (trajectories) is not part of this example.

## Run the app

Pass the runtime URL with `--dart-define`:

```sh
cd example
flutter run --dart-define=RUNTIME_URL=<runtime url>
```

| Target | `RUNTIME_URL` |
| --- | --- |
| iOS simulator or desktop | `http://localhost:8200/api/copilotkit` |
| Android emulator | `http://10.0.2.2:8200/api/copilotkit` |
| Physical device on the same network | The LAN URL printed by the runtime |

### Run on the web

The app has a `web` target. Start the local runtime and run the app in Chrome
with the runtime URL:

```sh
cd example
flutter run -d chrome --dart-define=RUNTIME_URL=http://localhost:8200/api/copilotkit
```

The local runtime starts with `cors: true`, so the page may call it from any
origin. A runtime that you run elsewhere must answer CORS preflight requests; see
[Web and CORS](../packages/copilotkit/README.md#web-and-cors). To build for
production, use `flutter build web --wasm` with the same `--dart-define`;
CI builds the example this way on every change.

Without a valid `RUNTIME_URL`, the app shows a **Runtime URL missing** screen
instead of the chat. The app logs errors through `dart:developer`, so check the
debug console when something fails.

## A2UI

The **A2UI** button in the chat's app bar opens a chat with the runtime's
`a2ui` agent (`tool/runtime/a2ui_agent.ts`), which builds its UI from the
app's own A2UI catalog. It is the reference for an app that renders A2UI
with custom components:

- `lib/a2ui/item_catalog.dart`: the catalog. Three components,
  `ItemList`, `ItemCard` and `RangeFilter`, next to the basic `Column`,
  `Row`, `Text` and `Divider`. Each component is a class with a schema and
  a builder (`item_card_component.dart` and the others), and its widget is
  plain Flutter (`widgets/item_card.dart` and the others).
- `lib/a2ui/widgets/a2ui_page.dart`: `CopilotA2ui` advertises the catalog
  and renders the agent's surfaces in the chat below it.
- `tool/runtime/server.ts`: `a2ui: { injectA2UITool: true, agents: ["a2ui"] }`
  turns the runtime's A2UI middleware on for that agent only, and
  `refresh_item`, a server tool with a fixed schema, answers a refresh with
  one `updateDataModel` of `/items/<index>`.

The flow it shows:

1. The agent renders an `ItemList` of `ItemCard`s, each bound to its own
   `/items/<index>`, and a `RangeFilter` bound to `/filter/max`.
2. Pinning a card and moving the filter only change the surface's data:
   pins go to `/pinnedIds`, the filter to `/filter/max`. Nothing is sent.
3. Refresh on a card sends its `refresh_item` action. Its context,
   `{itemIndex, pinnedIds, filterMax}`, reads that local state.
4. The agent calls `refresh_item`, and only that card changes.

### Protocol version

The runtime pins CopilotKit 1.79, whose A2UI middleware (0.0.10) only
generates A2UI v0.9, so `A2uiPage.protocol` is `A2uiProtocol.v0_9` and the
catalog is a v0.9 catalog. To use A2UI 1.0 on CopilotKit 1.91 or later:

1. Set `@copilotkit/runtime` to `1.91.0` in `tool/runtime/package.json` and
   run `npm install` there. Change the `version: "v0.9"` of the
   `refresh_item` envelope in `tool/runtime/a2ui_agent.ts` to `"1.0"`.
2. Write the components' schemas with `CommonSchemasV1` and a `$ref` to
   `common_types.json` for the action, in a catalog with
   `protocolVersion: A2uiProtocolVersion.v1_0` and only the three item
   components, and pass it with the v1.0 basic catalog:
   `[itemCatalogV1_0, basicCatalog()]`. A v1.0 surface draws on several
   catalogs, so it doesn't copy the basic components.
3. Set `A2uiPage.protocol` to `A2uiProtocol.v1_0`.

See the `a2ui_flutter` README, "Defining Custom Components", for a v1.0
component.

### Tests

`test/a2ui/widgets/a2ui_page_test.dart` replays the flow recorded from
runtimes 1.79 and 1.91 (`test/fixtures/a2ui/`) through the real client and
page, and checks that the action carries the pins and the filter and that
only the third card rebuilds. `npm run record:a2ui -- --case item_refresh`
in `tool/runtime` records it again (see "Re-recording A2UI fixtures" in
`CONTRIBUTING.md`).

`test/a2ui_live_test.dart` runs the same flow against a real runtime and
model. It is skipped unless `COPILOTKIT_LIVE_RUNTIME_URL` is set, so it never
runs on CI:

```sh
./tool/start_runtime.sh   # in one terminal, with a model key
cd example
COPILOTKIT_LIVE_RUNTIME_URL=http://localhost:8200/api/copilotkit \
  flutter test test/a2ui_live_test.dart
```

## Troubleshooting

When a message fails in the app, the chat only shows **Something went wrong.
Try again.** To find out if the runtime or the app is at fault, send a run
directly to the runtime:

```sh
curl -N -X POST http://localhost:8200/api/copilotkit/agent/default/run \
  -H 'Content-Type: application/json' \
  -H 'Accept: text/event-stream' \
  -d '{"threadId":"t1","runId":"r1","state":{},"messages":[{"id":"m1","role":"user","content":"Say hi"}],"tools":[],"context":[],"forwardedProps":{}}'
```

- If the stream contains `TEXT_MESSAGE_CONTENT` events, the runtime works and
  the problem is in the app or its `RUNTIME_URL`.
- If the stream contains a `RUN_ERROR` event, its `message` explains the
  failure, for example a missing key or an unavailable model. Fix the runtime
  environment and restart the server. You don't need to restart the app.

## Manual test checklist

Use this checklist to check the app end to end against a running runtime. The
demo in `lib/demo/widgets/weather_demo.dart` registers a `showWeather`
frontend tool and a `confirmAction` human-in-the-loop tool
(`lib/demo/widgets/approval_demo.dart`), a `showBarChart` component
(`lib/demo/widgets/bar_chart_demo.dart`),
shows a todo list kept in the agent's shared state
(`lib/demo/widgets/todo_panel.dart`), and shares a current user
(`{name: Ada, homeCity: Lima}`) as context.

<!-- prettier-ignore -->
> [!NOTE]
> The forecast is fake and deterministic per city, so you can confirm that
> the result came from the app. Lima always shows **21°C · Rainy**.

### Chat and streaming

These checks cover sending messages and rendering replies.

- Send "Hi". The reply streams in and the list stays scrolled to the bottom.
- Ask for a bulleted list and a code block. The markdown renders correctly,
  including while it streams.
- With an empty or whitespace-only input, the **Send** button is disabled.

### Context

This check confirms that the app shares the current user with the agent.

- Ask "What's my name?" or "Where do I live?" The agent answers Ada or Lima.

### Frontend tool and generative UI

These checks cover the tool call lifecycle and the weather card.

- Ask "What's the weather in Lima?" The card shows these states in order:
  1. **Looking up the weather…** with a progress bar, while the arguments
     stream.
  2. **Checking Lima…** for about one second, while the handler runs.
  3. **Lima** with **21°C · Rainy**.
- After the card completes, the agent replies with text that uses the
  forecast. This confirms that the tool result went back to the runtime.
- Ask "What's the weather at home?" The agent uses the context and picks Lima.
- Ask for two cities in one message. Two cards appear.

### Component

This check covers `CopilotComponent` (`lib/demo/widgets/bar_chart_demo.dart`).

- Ask "Show a bar chart of quarterly sales: Q1 5, Q2 10, Q3 7." A card titled
  with the chart's name fills in bar by bar while the arguments stream, and
  Q2 is the longest bar.

### Streamed document

These checks cover state rendering with the runtime's `document` agent
(`tool/runtime/document_agent.ts`), which streams the document it writes
into its shared state.

- Tap the document icon in the app bar, then ask "Write a short note about
  Flutter". A **LIVE** badge shows, and the text fills in as it streams
  (how many pieces depends on the model). The badge goes away when the agent
  answers.
- Edit a word in the document, then ask "Add one sentence at the end". The
  new version keeps your edit.

### A2UI

These checks cover the A2UI screen (see [A2UI](#a2ui)).

- Tap the A2UI button in the app bar, then tap **Show me three suggestions
  under $30.** A building row shows, then a filter set to $30 and three
  cards, each priced at $30 or less.
- Pin the first two cards and move the filter to $25. Nothing is sent.
- Tap refresh on the third card. A pending row shows under the surface, then
  only the third card changes, to an item at $25 or less. The first two keep
  their pins, and the agent replies in one sentence.
- The chat shows no `render_a2ui`, `refresh_item` or `log_a2ui_event` rows
  besides the agent's reply.

### Learning capture

Run the app with `--dart-define=LEARNING=true` against an Intelligence
runtime whose project has trajectories. The app then captures a trajectory:
screen changes, and taps on **Approve** and **Reject** in approval cards.

- Open the memories and come back, then approve an action. In the
  Intelligence dashboard, the trajectory has `navigation` events from `/` to
  `/memories` and back, and a `click` with the approval call's thread and
  tool. The first screen, shown before the capture joins, isn't recorded.
- Without the define, nothing is captured.

### Human in the loop

These checks cover the `confirmAction` approval tool.

- Ask "Delete my draft files, but ask me first." An approval card shows what
  will happen with **Approve** and **Reject**. The composer's send button
  stays a stop button while the card waits.
- Tap **Approve**. The card shows the answer, and the agent replies using it.
- Repeat and tap **Reject**. The agent acknowledges that it did not proceed.
- Repeat and tap **Stop** instead of answering. The card shows
  `Tool call cancelled.` and the button turns back into **Send**.

### Shared state

These checks cover the todo list above the chat, which lives in the agent's
shared state (`{"todos": [{"title", "done"}]}`). Restart the runtime first if
it started before this demo: its prompt tells the agent about the list.

- The panel starts with **Nothing yet**. Type "Buy milk" and tap **Add**. The
  item appears.
- Ask "What's on my todo list?" The agent names Buy milk. This confirms that
  the app's edit reached the runtime.
- Ask "Add call Ada and pay rent to my list." Both items appear in the panel
  without you touching it, and Buy milk stays. This confirms that the agent's
  state edit reached the app.
- Tick Buy milk, then ask "What's left to do?" The agent leaves it out.
- Ask "Remove everything I finished." The ticked item disappears.
- Tap the **×** of an item. It disappears.

### Stop

These checks cover cancelling a run.

- Ask for a long reply and tap **Stop** while it streams. Streaming stops, the
  partial reply stays, and the button turns back into **Send**.
- Ask for the weather and tap **Stop** during **Checking…**. The card shows
  **Cancelled**.
- After stopping, send another message. The chat still works.

### Multi-turn

This check confirms that the conversation history reaches the agent.

- After a weather answer, ask "And in Tokyo?" or "Which one was warmer?" The
  agent uses the earlier messages.

### Thread across restarts

The app keeps its thread id, so a conversation stays on the same thread after
a restart.

- Send a message, then close and reopen the app (not the runtime). The chat
  opens on the same thread and replays it: the earlier messages and the todo
  list come back. The local runtime keeps history in memory, so restarting the
  runtime loses it, and the chat then starts empty.
- With a thread the runtime has no history for, for example right after
  clearing the app's data, the chat starts empty and nothing fails.
- Clear the app's data (or reinstall it) to start on a new thread.
- To see what the runtime replays for a thread, post to its connect route.
  The stream has the `RUN_STARTED`, text and `RUN_FINISHED` events of every
  run, and a thread without history answers `204 No Content`:

  ```sh
  curl -i -N -X POST http://localhost:8200/api/copilotkit/agent/default/connect \
    -H 'Content-Type: application/json' \
    -H 'Accept: text/event-stream' \
    -d '{"threadId":"<thread id>","runId":"c1","state":{},"messages":[],"tools":[],"context":[],"forwardedProps":{}}'
  ```

### Conversations

Needs a runtime in Intelligence mode (`CPK_INTELLIGENCE_*` set), which keeps threads.

- [ ] Tap the conversations icon in the app bar: the list shows the thread you chatted on, marked as selected.
- [ ] Send a message, reopen the list: the thread is named after it.
- [ ] Tap another thread: its messages replace the chat's. Restart the app: it opens on that thread.
- [ ] Tap "+": the chat is empty, and your next message starts a new thread.
- [ ] Archive a thread from its menu: it leaves the list. Delete another: it leaves the list at once.
- [ ] With the list open, rename a thread on another device: the new name shows without a refresh.
- [ ] On a runtime without Intelligence the list says it keeps no conversations.

### Memories

Needs a runtime with memory: Intelligence mode, with `memory.access` set, as
the local runtime in `tool/runtime/server.ts` does.

- [ ] Tap the memories icon in the app bar: the screen lists what is remembered, or says nothing is yet.
- [ ] Type a fact under "Remember something" and tap add: it appears at the top of the list.
- [ ] Add the same fact again: a notice says it was already remembered.
- [ ] Search for a word of a memory: the matches show under "Search results".
- [ ] Tap the bin on a memory: it leaves the list.
- [ ] With the screen open, save a memory from another device or with
  `curl -X POST <runtime>/memories`: it appears without a refresh.
- [ ] On a runtime without memory the screen says it keeps none.

### Errors and recovery

These checks cover runtime failures.

- Stop the runtime and send a message. The chat shows **Something went wrong.
  Try again.** and the app doesn't crash.
- Restart the runtime and send another message. The chat recovers.

### Scrolling

This check covers how the list follows new content.

- During a long reply, scroll up. The list stops following new text. Scroll
  back to the bottom, and it follows again.
