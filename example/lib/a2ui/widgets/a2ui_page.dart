import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/item_catalog.dart';
import 'package:example/a2ui/widgets/a2ui_view.dart';
import 'package:flutter/widgets.dart';

/// Opens the runtime's `a2ui` agent on a new thread of [client] and shows
/// the [A2uiView] for it: the agent renders surfaces from the example's
/// [ItemCatalog], updates them in place, and gets the user's actions.
///
/// It takes the client, like the document screen, so it works on a route
/// pushed above the `CopilotKit` of the chat. While it is open, its
/// [CopilotA2ui] advertises the catalog on that client.
class const A2uiPage({
  /// The client whose `a2ui` agent renders the surfaces.
  required final CopilotKitClient client,
  super.key,
}) extends StatelessWidget {
  /// Id of the agent on the runtime, see `tool/runtime/a2ui_agent.ts`.
  static const agentId = 'a2ui';

  /// The A2UI version the agent generates.
  ///
  /// The example runtime pins CopilotKit 1.79, whose A2UI middleware only
  /// generates v0.9. With runtime 1.91 or later, `A2uiProtocol.v1_0` needs
  /// a catalog written for v1.0 too: see "A2UI" in `example/README.md`.
  static const A2uiProtocol protocol = A2uiProtocol.v0_9;

  /// The catalogs the surfaces render with, built once.
  static final List<CatalogImplementation> catalogs = List.unmodifiable([
    const ItemCatalog().catalog,
  ]);

  @override
  Widget build(BuildContext context) => CopilotKit.value(
    client: client,
    child: CopilotA2ui(
      protocol: protocol,
      catalogs: catalogs,
      child: const CopilotAgentScope(
        agentId: agentId,
        child: CopilotChatProvider(agentId: agentId, child: A2uiView()),
      ),
    ),
  );
}
