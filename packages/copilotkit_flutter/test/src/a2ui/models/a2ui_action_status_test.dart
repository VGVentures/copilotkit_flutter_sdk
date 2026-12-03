import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiActionStatus, () {
    final action = A2uiUserAction(name: 'a', timestamp: DateTime.utc(2026));
    final other = A2uiUserAction(name: 'b', timestamp: DateTime.utc(2026));

    test('compares by value', () {
      expect(
        A2uiActionPending(action: action),
        A2uiActionPending(action: action),
      );
      expect(
        A2uiActionPending(action: action),
        isNot(A2uiActionPending(action: other)),
      );
      expect(
        A2uiActionFailed(action: action, error: 'boom'),
        A2uiActionFailed(action: action, error: 'boom'),
      );
      expect(
        A2uiActionFailed(action: action, error: 'boom'),
        isNot(A2uiActionFailed(action: action, error: 'bang')),
      );
      expect(
        A2uiActionDropped(action: action),
        A2uiActionDropped(action: action),
      );
      expect(
        A2uiActionDropped(action: action),
        isNot(A2uiActionPending(action: action)),
      );
    });
  });
}
