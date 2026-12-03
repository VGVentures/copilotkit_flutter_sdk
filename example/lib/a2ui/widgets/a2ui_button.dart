import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:example/a2ui/widgets/a2ui_page.dart';
import 'package:flutter/material.dart';

/// An app bar button that opens the [A2uiPage] on the nearest `CopilotKit`
/// client.
class const A2uiButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('open_a2ui'),
    tooltip: 'A2UI',
    icon: const Icon(Icons.dashboard_customize_outlined),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        // Named, so learning capture records which screen opened.
        settings: const RouteSettings(name: '/a2ui'),
        builder: (_) => A2uiPage(client: CopilotKit.of(context)),
      ),
    ),
  );
}
