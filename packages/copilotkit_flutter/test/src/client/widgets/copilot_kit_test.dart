import 'dart:async';

import 'package:copilotkit_flutter/copilotkit_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/recording_client.dart';

class _MockCopilotKitClient extends Mock implements CopilotKitClient;

class const _ClientProbe(final void Function(CopilotKitClient client) onBuild)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    onBuild(CopilotKit.of(context));
    return const SizedBox();
  }
}

void main() {
  final runtimeUrl = Uri.parse('http://runtime.test/api/copilotkit');

  group(CopilotKit, () {
    testWidgets('creates a client', (tester) async {
      late CopilotKitClient client;
      Future<Map<String, String>> headers() async => {'a': 'b'};
      void onError(Object error, StackTrace stackTrace) {}

      await tester.pumpWidget(
        CopilotKit(
          runtimeUrl: runtimeUrl,
          headers: headers,
          properties: const {'userId': '42'},
          onError: onError,
          child: _ClientProbe((c) => client = c),
        ),
      );

      expect(client.agents, isEmpty);
      expect(client.tools, isEmpty);
      expect(client.context, isEmpty);
    });

    testWidgets('keeps the same client across rebuilds', (tester) async {
      final clients = <CopilotKitClient>[];
      Widget build() =>
          CopilotKit(runtimeUrl: runtimeUrl, child: _ClientProbe(clients.add));

      await tester.pumpWidget(build());
      await tester.pumpWidget(build());

      expect(clients, hasLength(2));
      expect(clients.last, same(clients.first));
    });

    testWidgets('disposes the client it created when removed', (tester) async {
      late CopilotKitClient client;
      await tester.pumpWidget(
        CopilotKit(
          runtimeUrl: runtimeUrl,
          child: _ClientProbe((c) => client = c),
        ),
      );
      final agent = client.agent('default');

      // close() only completes with a real event loop.
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await Future<void>.delayed(Duration.zero);
      });

      expect(agent.isClosed, isTrue);
    });

    group('value', () {
      late _MockCopilotKitClient client;

      setUp(() => client = _MockCopilotKitClient());

      testWidgets('provides the injected client', (tester) async {
        late CopilotKitClient provided;

        await tester.pumpWidget(
          CopilotKit.value(
            client: client,
            child: _ClientProbe((c) => provided = c),
          ),
        );

        expect(provided, same(client));
      });

      testWidgets('does not dispose the injected client', (tester) async {
        await tester.pumpWidget(
          CopilotKit.value(client: client, child: const SizedBox()),
        );

        await tester.pumpWidget(const SizedBox());

        verifyNever(() => client.close());
      });

      testWidgets('rebuilds dependents when the client changes', (
        tester,
      ) async {
        final other = _MockCopilotKitClient();
        final provided = <CopilotKitClient>[];
        Widget build(CopilotKitClient c) =>
            CopilotKit.value(client: c, child: _ClientProbe(provided.add));

        await tester.pumpWidget(build(client));
        await tester.pumpWidget(build(other));

        expect(provided, [same(client), same(other)]);
      });
    });

    group('of', () {
      testWidgets('throws a clear error without an ancestor', (tester) async {
        await tester.pumpWidget(_ClientProbe((_) {}));

        final error = tester.takeException();
        expect(error, isA<FlutterError>());
        expect(
          (error as FlutterError).message,
          contains('No CopilotKit found in context'),
        );
      });

      testWidgets('maybeOf returns null without an ancestor', (tester) async {
        CopilotKitClient? client = _MockCopilotKitClient();

        await tester.pumpWidget(
          Builder(
            builder: (context) {
              client = CopilotKit.maybeOf(context);
              return const SizedBox();
            },
          ),
        );

        expect(client, isNull);
      });
    });

    group('learning', () {
      late RecordingClient client;

      setUp(() => client = RecordingClient());

      List<String> methods() => [for (final call in client.calls) call.method];

      Widget kit({CopilotLearning? learning}) => CopilotKit.value(
        client: client,
        learning: learning,
        child: const SizedBox(),
      );

      testWidgets('captures a trajectory while mounted', (tester) async {
        await tester.pumpWidget(
          kit(learning: const CopilotLearning(trajectoryId: 't1')),
        );
        expect(
          client.calls.single,
          const ClientCall('startTrajectory', ['t1']),
        );

        await tester.pumpWidget(const SizedBox());
        expect(methods(), ['startTrajectory', 'stopTrajectory']);
      });

      testWidgets('starts and stops when learning is set and unset', (
        tester,
      ) async {
        await tester.pumpWidget(kit());
        await tester.pumpWidget(kit(learning: const CopilotLearning()));
        await tester.pumpWidget(kit(learning: const CopilotLearning()));
        await tester.pumpWidget(kit());
        await tester.pumpWidget(const SizedBox());

        expect(methods(), ['startTrajectory', 'stopTrajectory']);
      });

      testWidgets('moves the capture to a new client', (tester) async {
        final other = RecordingClient();
        await tester.pumpWidget(kit(learning: const CopilotLearning()));

        await tester.pumpWidget(
          CopilotKit.value(
            client: other,
            learning: const CopilotLearning(),
            child: const SizedBox(),
          ),
        );
        await tester.pumpWidget(const SizedBox());

        expect(methods(), ['startTrajectory', 'stopTrajectory']);
        expect(other.calls.map((call) => call.method), [
          'startTrajectory',
          'stopTrajectory',
        ]);
      });

      testWidgets('restarts the capture when the configuration changes', (
        tester,
      ) async {
        await tester.pumpWidget(
          kit(learning: const CopilotLearning(trajectoryId: 't1')),
        );

        await tester.pumpWidget(kit(learning: const CopilotLearning()));

        expect(client.calls, const [
          ClientCall('startTrajectory', ['t1']),
          ClientCall('stopTrajectory', []),
          ClientCall('startTrajectory', [null]),
        ]);
      });

      testWidgets('does not start after it is disposed', (tester) async {
        await tester.pumpWidget(kit(learning: const CopilotLearning()));
        final gate = client.stopGate = Completer<void>();
        await tester.pumpWidget(
          kit(learning: const CopilotLearning(trajectoryId: 't2')),
        );

        // Disposed while the stop is still running, before the restart.
        await tester.pumpWidget(const SizedBox());
        gate.complete();
        await tester.pump();

        expect(
          client.calls.where((call) => call.method == 'startTrajectory'),
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('captures nothing without learning', (tester) async {
        await tester.pumpWidget(kit());
        await tester.pumpWidget(const SizedBox());

        expect(methods(), isEmpty);
      });

      testWidgets('maybeRead returns the client without depending on it', (
        tester,
      ) async {
        CopilotKitClient? read;
        await tester.pumpWidget(
          CopilotKit.value(
            client: client,
            child: Builder(
              builder: (context) {
                read = CopilotKit.maybeRead(context);
                return const SizedBox();
              },
            ),
          ),
        );

        expect(read, same(client));
      });
    });
  });
}
