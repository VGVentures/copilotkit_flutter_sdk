// The "document" agent: writes a document into the shared state while it
// streams, so the app can render it token by token (state rendering).
import { randomUUID } from "node:crypto";
import { EventType, type BaseEvent } from "@ag-ui/core";
import {
  BuiltInAgent,
  convertMessagesToVercelAISDKMessages,
  resolveModel,
} from "@copilotkit/runtime/v2";
import { streamText } from "ai";

/** What the agent says in the chat once the document is written. */
export const doneReply = "I updated the document.";

/** The system prompt for a run on a state whose document is [document]. */
export function documentPrompt(document: string): string {
  return (
    "You write and edit a document with the user. Reply with the complete " +
    "new document only: no preamble, no notes, no code fences. Keep what the " +
    "user did not ask to change, and use blank lines between paragraphs.\n\n" +
    `The current document is:\n<document>\n${document}\n</document>`
  );
}

/** The state of a run as an object, so its other keys are kept. */
export function stateOf(state: unknown): Record<string, unknown> {
  return state !== null && typeof state === "object" && !Array.isArray(state)
    ? (state as Record<string, unknown>)
    : {};
}

/** A piece of the model's stream, as far as the document agent reads it. */
export type StreamPart =
  | { type: "text-delta"; text: string }
  | { type: "error"; error: unknown }
  | { type: string };

/**
 * The messages of a thread without the agent's own [doneReply] turns. The
 * model sees the current document in the system prompt, and those fixed
 * replies would otherwise read as examples of what to answer.
 */
export function withoutDoneReplies<T extends { role: string; content?: unknown }>(
  messages: T[],
): T[] {
  return messages.filter(
    (message) => !(message.role === "assistant" && message.content === doneReply),
  );
}

/**
 * The AG-UI events for a stream whose text is the new document: a
 * STATE_SNAPSHOT of the document so far on each piece, then [doneReply].
 *
 * When the stream fails or is aborted partway, it sends a snapshot of
 * [base], the state before the turn, and rethrows, so the user's document
 * isn't left as a truncated fragment.
 */
export async function* documentEvents(
  stream: AsyncIterable<StreamPart>,
  base: Record<string, unknown>,
): AsyncIterable<BaseEvent> {
  let document = "";
  try {
    for await (const part of stream) {
      if (part.type === "error") throw (part as { error: unknown }).error;
      if (part.type !== "text-delta") continue;
      const text = (part as { text: string }).text;
      if (text.length === 0) continue;
      document += text;
      yield {
        type: EventType.STATE_SNAPSHOT,
        snapshot: { ...base, document },
      } as BaseEvent;
    }
  } catch (error) {
    yield { type: EventType.STATE_SNAPSHOT, snapshot: base } as BaseEvent;
    throw error;
  }
  const messageId = randomUUID();
  yield {
    type: EventType.TEXT_MESSAGE_START,
    messageId,
    role: "assistant",
  } as BaseEvent;
  yield {
    type: EventType.TEXT_MESSAGE_CONTENT,
    messageId,
    delta: doneReply,
  } as BaseEvent;
  yield { type: EventType.TEXT_MESSAGE_END, messageId } as BaseEvent;
}

/**
 * Creates the document agent on [model]. The model's text is the new
 * document, streamed as STATE_SNAPSHOTs by [documentEvents].
 *
 * A text stream is used instead of a tool's arguments because not every
 * provider streams tool arguments (Gemini sends them in one piece).
 */
export function documentAgent(model: string): BuiltInAgent {
  return new BuiltInAgent({
    type: "custom",
    factory: (ctx): AsyncIterable<BaseEvent> => {
      const base = stateOf(ctx.input.state);
      const current = typeof base.document === "string" ? base.document : "";
      const result = streamText({
        model: resolveModel(model),
        system: documentPrompt(current),
        messages: convertMessagesToVercelAISDKMessages(
          withoutDoneReplies(ctx.input.messages),
        ),
        abortSignal: ctx.abortSignal,
      });
      return documentEvents(result.fullStream, base);
    },
  });
}
