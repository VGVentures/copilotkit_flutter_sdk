// Local Copilot Runtime for the example app. Start it with
// ../start_runtime.sh.
import { createServer } from "node:http";
import { networkInterfaces } from "node:os";
import {
  BuiltInAgent,
  CopilotKitIntelligence,
  CopilotRuntime,
} from "@copilotkit/runtime/v2";
import { createCopilotNodeListener } from "@copilotkit/runtime/v2/node";
import { a2uiAgent, a2uiAgentId } from "./a2ui_agent.ts";
import { defaultUser, resolveLearningContainerId } from "./config.ts";
import { documentAgent } from "./document_agent.ts";

const basePath = "/api/copilotkit";
const port = Number(process.env.PORT ?? 8200);
const model = process.env.COPILOTKIT_MODEL ?? "openai:gpt-5-mini";

const agents = {
  default: new BuiltInAgent({
    model,
    prompt:
      "You are a helpful assistant for a Flutter app. The app shows the " +
      "user a todo list, kept in the application state as " +
      '{"todos": [{"title": string, "done": boolean}]}. When the user ' +
      "asks to add, finish or remove a todo, edit that list with the state " +
      "tools and keep the other items as they are.",
  }),
  // Writes a document into the shared state while it streams; the app's
  // Document screen renders it token by token.
  document: documentAgent(model),
  // Renders the app's item catalog with A2UI and refreshes one item in
  // place through its refresh_item tool; the app's A2UI screen chats with it.
  [a2uiAgentId]: a2uiAgent(model),
};

// Turns the A2UI middleware on for the a2ui agent only: it gives the agent
// the render_a2ui tool, turns the surfaces it renders and the a2ui_operations
// its tools return into activities, and writes the user's actions into the
// thread. The app advertises its catalog with every run, so the runtime
// needs no schema of its own.
const a2ui = { injectA2UITool: true, agents: [a2uiAgentId] };

// With CPK_INTELLIGENCE_API_KEY the runtime records threads in Intelligence
// and assigns each one to a Learning container. Without it, it serves plain
// SSE, as before. The key is server-side only: keep it in the shell or in
// the git-ignored example/tool/.env.
const intelligenceApiKey = process.env.CPK_INTELLIGENCE_API_KEY;
const learningContainerId = intelligenceApiKey
  ? resolveLearningContainerId(process.env.CPK_INTELLIGENCE_LEARNING_CONTAINER_ID)
  : undefined;

const runtime = intelligenceApiKey
  ? new CopilotRuntime({
      agents,
      a2ui,
      intelligence: new CopilotKitIntelligence({
        apiKey: intelligenceApiKey,
        // Must return the same id for every run of a thread, and before its
        // first run: a thread can't move to another container later.
        getLearningContainerId: () => learningContainerId,
      }),
      identifyUser: () => defaultUser,
      // Lets the agent and the app read and change the user's memories, and
      // read the project's. Without it the /memories routes answer 404.
      memory: { access: () => ({ user: "read-write", project: "read" }) },
    })
  : new CopilotRuntime({ agents, a2ui });

function lanAddresses(): string[] {
  return Object.values(networkInterfaces())
    .flat()
    .filter((net) => net !== undefined && net.family === "IPv4" && !net.internal)
    .map((net) => net!.address);
}

createServer(createCopilotNodeListener({ runtime, basePath, cors: true })).listen(
  port,
  "0.0.0.0",
  () => {
    const mode = learningContainerId
      ? `Intelligence, Learning container "${learningContainerId}"`
      : "SSE";
    console.log(`Copilot Runtime (${model}, ${mode}) listening on:`);
    console.log(`  http://localhost:${port}${basePath}`);
    for (const address of lanAddresses()) {
      console.log(`  http://${address}:${port}${basePath}`);
    }
  },
);
