import 'dart:convert';
import 'dart:io';

import 'package:copilotkit_flutter/copilotkit_flutter.dart';

/// The `a2ui-surface` activities of a wire fixture in `copilotkit`'s
/// `test/fixtures/`, one per `ACTIVITY_SNAPSHOT` that replaces its message,
/// in order.
///
/// Reads the raw JSON, since `ag_ui` is internal to `copilotkit`.
List<ActivityMessage> loadA2uiActivities(String name) => [
  for (final line in File(
    '../copilotkit/test/fixtures/$name.jsonl',
  ).readAsLinesSync().skip(1).where((line) => line.trim().isNotEmpty))
    if (jsonDecode(line)
        case {
          'type': 'ACTIVITY_SNAPSHOT',
          'messageId': final String id,
          'activityType': 'a2ui-surface',
          'content': final Map<String, Object?> content,
        }
        when (jsonDecode(line) as Map<String, Object?>)['replace'] != false)
      ActivityMessage(
        id: id,
        activityType: 'a2ui-surface',
        content: Map.unmodifiable(content),
      ),
];
