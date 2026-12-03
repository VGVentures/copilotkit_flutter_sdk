import assert from "node:assert/strict";
import { test } from "node:test";
import { a2uiPrompt, refreshItemOperations, refreshItemTool } from "./a2ui_agent.ts";

const item = { id: "d", title: "Fern", subtitle: "Low light", price: 22 };

test("refresh_item updates only the item's path", () => {
  assert.deepEqual(refreshItemOperations({ surfaceId: "items", itemIndex: 2, item }), {
    a2ui_operations: [
      {
        version: "v0.9",
        updateDataModel: { surfaceId: "items", path: "/items/2", value: item },
      },
    ],
  });
});

test("refresh_item's result is the operations envelope", async () => {
  const result = await refreshItemTool.execute!({ surfaceId: "items", itemIndex: 0, item });

  assert.deepEqual(result, refreshItemOperations({ surfaceId: "items", itemIndex: 0, item }));
});

test("refresh_item rejects a negative index", () => {
  const parsed = refreshItemTool.parameters["~standard"].validate({
    surfaceId: "items",
    itemIndex: -1,
    item,
  });

  assert.ok("issues" in parsed && parsed.issues !== undefined);
});

test("the prompt binds each card to its own item and names the action", () => {
  assert.match(a2uiPrompt, /"title": \{"path": "\/items\/i\/title"\}/);
  assert.match(a2uiPrompt, /"context": \{"itemIndex": i, "pinnedIds": \{"path": "\/pinnedIds"\}, "filterMax": \{"path": "\/filter\/max"\}\}/);
  assert.match(a2uiPrompt, /Never call render_a2ui to answer an action/);
});
