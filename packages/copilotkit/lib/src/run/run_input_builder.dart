import 'dart:convert';

import 'package:ag_ui/ag_ui.dart';
import 'package:copilotkit/src/agent/agent.dart';
import 'package:copilotkit/src/context/context.dart';
import 'package:copilotkit/src/json/json.dart';
import 'package:copilotkit/src/tools/tools.dart';
import 'package:uuid/uuid.dart';

/// Builds the input of a run from an agent and what the app registered.
class const RunInputBuilder({
  /// Generates the id of each run.
  final Uuid _uuid = const Uuid(),

  /// Normalizes the JSON Schema of each tool's parameters.
  final JsonSchemaNormalizer _schemaNormalizer = const JsonSchemaNormalizer(),
}) {
  /// Creates a builder.
  this;

  /// The input for a new run of [agent], with the client [tools], the
  /// [context] entries (each value JSON-encoded) and the forwarded
  /// [properties], if any.
  ///
  /// The input holds the agent's messages except its activity messages,
  /// which never go to the runtime.
  ///
  /// The run's own [forwardedProps] are merged over [properties], key by
  /// key: a key in both takes the value from [forwardedProps]. The merge is
  /// shallow, so a nested map is replaced, not merged.
  RunAgentInput call({
    required CopilotAgentState agent,
    required Iterable<ClientTool<Object?>> tools,
    required Iterable<AgentContextEntry> context,
    Map<String, Object?>? properties,
    Map<String, Object?> forwardedProps = const {},
  }) => RunAgentInput(
    threadId: agent.threadId,
    runId: _uuid.v4(),
    state: agent.sharedState?.toJson(),
    // Activity messages are for the app, not the agent: like the AG-UI
    // TypeScript client, the input leaves them out.
    messages: [
      for (final message in agent.messages.map((message) => message.toAgUi()))
        if (message is! ActivityMessage) message,
    ],
    tools: [
      for (final tool in tools)
        Tool(
          name: tool.name,
          description: tool.description,
          // Ack omits `properties` on empty objects, which some providers
          // reject.
          parameters: _schemaNormalizer.normalize(
            tool.parameters.toJsonSchema(),
          ),
        ),
    ],
    context: [
      for (final entry in context)
        Context(description: entry.description, value: jsonEncode(entry.value)),
    ],
    forwardedProps: forwardedProps.isEmpty
        ? properties
        : {...?properties, ...forwardedProps},
  );
}
