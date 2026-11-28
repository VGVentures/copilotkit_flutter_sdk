import assert from "node:assert/strict";
import { test } from "node:test";
import {
  documentEvents,
  documentPrompt,
  doneReply,
  stateOf,
  withoutDoneReplies,
  type StreamPart,
} from "./document_agent.ts";

test("puts the current document in the prompt", () => {
  const prompt = documentPrompt("Line one.\n\nLine two.");

  assert.match(prompt, /complete new document only/);
  assert.match(prompt, /<document>\nLine one\.\n\nLine two\.\n<\/document>$/);
});

test("keeps an object state and drops anything else", () => {
  assert.deepEqual(stateOf({ document: "a", todos: [] }), {
    document: "a",
    todos: [],
  });
  assert.deepEqual(stateOf(null), {});
  assert.deepEqual(stateOf([1, 2]), {});
  assert.deepEqual(stateOf("text"), {});
});

async function collect(events: AsyncIterable<unknown>): Promise<unknown[]> {
  const seen: unknown[] = [];
  for await (const event of events) seen.push(event);
  return seen;
}

async function* parts(...items: StreamPart[]): AsyncIterable<StreamPart> {
  for (const item of items) yield item;
}

test("streams the document as snapshots, then the reply", async () => {
  const events = (await collect(
    documentEvents(
      parts(
        { type: "text-delta", text: "Hello" },
        { type: "text-delta", text: "" },
        { type: "finish" },
        { type: "text-delta", text: " world" },
      ),
      { document: "old", todos: [] },
    ),
  )) as Array<{ type: string; snapshot?: unknown; delta?: string }>;

  assert.deepEqual(
    events.filter((e) => e.type === "STATE_SNAPSHOT").map((e) => e.snapshot),
    [
      { document: "Hello", todos: [] },
      { document: "Hello world", todos: [] },
    ],
  );
  assert.deepEqual(
    events.slice(-3).map((e) => e.type),
    ["TEXT_MESSAGE_START", "TEXT_MESSAGE_CONTENT", "TEXT_MESSAGE_END"],
  );
  assert.equal(events.at(-2)?.delta, doneReply);
});

test("puts the previous document back when the stream fails", async () => {
  const base = { document: "My draft" };
  const seen: Array<{ type: string; snapshot?: unknown }> = [];
  const failure = new Error("rate limited");

  await assert.rejects(async () => {
    for await (const event of documentEvents(
      parts({ type: "text-delta", text: "Half" }, { type: "error", error: failure }),
      base,
    )) {
      seen.push(event as { type: string; snapshot?: unknown });
    }
  }, failure);

  assert.deepEqual(seen.map((e) => e.snapshot), [{ document: "Half" }, base]);
});

test("puts the previous document back when the stream is aborted", async () => {
  async function* aborted(): AsyncIterable<StreamPart> {
    yield { type: "text-delta", text: "Half" };
    throw new DOMException("aborted", "AbortError");
  }
  const seen: Array<{ snapshot?: unknown }> = [];

  await assert.rejects(async () => {
    for await (const event of documentEvents(aborted(), { document: "Mine" })) {
      seen.push(event as { snapshot?: unknown });
    }
  });

  assert.deepEqual(seen.at(-1)?.snapshot, { document: "Mine" });
});

test("leaves the agent's fixed replies out of the history", () => {
  const messages = [
    { role: "user", content: "Write a poem" },
    { role: "assistant", content: doneReply },
    { role: "assistant", content: "Something else" },
    { role: "user", content: "Shorter" },
  ];

  assert.deepEqual(withoutDoneReplies(messages), [
    { role: "user", content: "Write a poem" },
    { role: "assistant", content: "Something else" },
    { role: "user", content: "Shorter" },
  ]);
});
