// The "a2ui" agent: renders the app's item catalog with A2UI and refreshes
// one item in place when the user asks. The app's A2UI screen chats with it.
import { BuiltInAgent, defineTool } from "@copilotkit/runtime/v2";
import { z } from "zod";

/** The agent's id, which the runtime's A2UI middleware is limited to. */
export const a2uiAgentId = "a2ui";

/** One item of the surface's /items list. */
export interface Item {
  id: string;
  title: string;
  subtitle?: string;
  price: number;
}

/** What the agent passes to refresh_item. */
export interface RefreshItemArgs {
  surfaceId: string;
  itemIndex: number;
  item: Item;
}

/**
 * The result of refresh_item: one A2UI v0.9 updateDataModel that replaces
 * /items/<itemIndex>, in the `a2ui_operations` envelope the A2UI middleware
 * turns into an activity. Only the card bound to that path changes.
 */
export function refreshItemOperations(args: RefreshItemArgs) {
  return {
    a2ui_operations: [
      {
        version: "v0.9",
        updateDataModel: {
          surfaceId: args.surfaceId,
          path: `/items/${args.itemIndex}`,
          value: args.item,
        },
      },
    ],
  };
}

/**
 * The fixed-schema server tool: the model picks the new item, and the tool
 * writes the A2UI itself, so a refresh never depends on the model
 * generating a valid surface.
 */
export const refreshItemTool = defineTool({
  name: "refresh_item",
  description:
    "Replace one item of an A2UI item list in place. Call it once when the " +
    "user performs the refresh_item action, with a new item for itemIndex.",
  parameters: z.object({
    surfaceId: z.string().describe('The surface\'s id, e.g. "items".'),
    itemIndex: z.number().int().min(0).describe("The action's itemIndex."),
    item: z.object({
      id: z.string().describe("A new id, unlike every other item's."),
      title: z.string(),
      subtitle: z.string().optional(),
      price: z.number().describe("At or under the action's filterMax."),
    }),
  }),
  execute: async (args) => refreshItemOperations(args),
});

/** The system prompt: how to build the surface and answer its actions. */
export const a2uiPrompt = `You suggest items to the user with A2UI, using only the components of the app's catalog.

When the user asks for suggestions, call render_a2ui once with surfaceId "items" and:
- data: {"items": [{"id": "a", "title": ..., "subtitle": ..., "price": ...}, ...], "pinnedIds": [], "filter": {"max": <the user's budget, or 100>}}, with prices as numbers.
- components:
  - {"id": "root", "component": "Column", "children": ["filter", "list"]}
  - {"id": "filter", "component": "RangeFilter", "label": "Up to", "value": {"path": "/filter/max"}, "min": 0, "max": 100}
  - {"id": "list", "component": "ItemList", "items": ["card-0", "card-1", ...]}, one id per item
  - for each index i, {"id": "card-i", "component": "ItemCard", ...} with every value bound to the item's own path: "itemId": {"path": "/items/i/id"}, "title": {"path": "/items/i/title"}, "subtitle": {"path": "/items/i/subtitle"}, "price": {"path": "/items/i/price"}, "pinnedIds": {"path": "/pinnedIds"}, "onRefresh": {"event": {"name": "refresh_item", "context": {"itemIndex": i, "pinnedIds": {"path": "/pinnedIds"}, "filterMax": {"path": "/filter/max"}}}}

When the user performs the refresh_item action, call the refresh_item tool once with the surface's id, the action's itemIndex and a new item: priced at or under filterMax, and unlike the items whose ids are in pinnedIds, which the user wants to keep. Never call render_a2ui to answer an action: the tool changes that one card in place. Then reply in one short sentence.`;

/** Creates the agent on [model]. */
export function a2uiAgent(model: string): BuiltInAgent {
  return new BuiltInAgent({
    model,
    prompt: a2uiPrompt,
    tools: [refreshItemTool],
    // One step for the tool call and one for the reply after it.
    maxSteps: 2,
  });
}
