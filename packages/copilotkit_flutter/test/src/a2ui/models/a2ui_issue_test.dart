import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(A2uiIssue, () {
    test('reads the middleware JSON', () {
      expect(
        A2uiIssue.fromJson(const {
          'code': 'no_root',
          'path': 'components',
          'message': 'No root.',
        }),
        const A2uiIssue(
          code: 'no_root',
          path: 'components',
          message: 'No root.',
        ),
      );
    });

    test('reads a missing field as an empty string', () {
      expect(
        A2uiIssue.fromJson(const {'code': 7}),
        const A2uiIssue(code: '', path: '', message: ''),
      );
    });
  });
}
