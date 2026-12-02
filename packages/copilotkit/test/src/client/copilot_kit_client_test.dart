// cspell:ignore realtime
import 'dart:async';

import 'package:ack/ack.dart';
import 'package:ag_ui/ag_ui.dart' as ag_ui;
import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit/src/trajectory/trajectory.dart';
import 'package:copilotkit/src/transport/models/runtime_info.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/client_harness.dart';
import '../../helpers/messages.dart';
import '../../helpers/mock_agent_transport.dart';
import '../../helpers/tool_runs.dart';

class _MockThreadsClient extends Mock implements ThreadsClient;

class _MockTrajectorySession extends Mock implements TrajectorySession;

void main() {
  setUpAll(() {
    MockAgentTransport.registerFallbacks();
    registerFallbackValue(Uri());
  });

  group(CopilotKitClient, () {
    final runtimeUrl = Uri.parse('http://runtime.test/api/copilotkit');
    late MockAgentTransport transport;
    late List<(Object, StackTrace)> errors;
    late CopilotKitClient client;

    setUp(() {
      transport = MockAgentTransport();
      when(() => transport.close()).thenAnswer((_) async {});
      transport.stubConnect(() => const Stream.empty());
      errors = [];
      client = CopilotKitClient(
        runtimeUrl: runtimeUrl,
        headers: () async => {'Authorization': 'Bearer token'},
        properties: const {'userId': '42'},
        onError: (error, stackTrace) => errors.add((error, stackTrace)),
        transport: transport,
      );
    });

    void stubRun(Stream<ag_ui.BaseEvent> events) {
      transport.stubRun(() => events);
    }

    /// The input of the only run sent so far.
    ag_ui.RunAgentInput sentInput() => transport.sentInputs().single;

    test('starts with no agents, tools or context', () {
      expect(client.agents, isEmpty);
      expect(client.tools, isEmpty);
      expect(client.context, isEmpty);
    });

    test('creates a default transport when none is given', () async {
      final client = CopilotKitClient(runtimeUrl: runtimeUrl);

      await expectLater(client.close(), completes);
    });

    group('tools and context', () {
      final tool = FrontendTool(
        name: 'showWeather',
        description: 'Weather',
        parameters: Ack.object({}),
        decode: Map<String, Object?>.of,
        handler: (_, {required signal}) async => '',
      );
      final entry = AgentContextEntry(
        id: 'e1',
        description: 'Unread',
        value: const {'count': 3},
      );

      test('registerTool and unregisterTool add and remove the tool', () {
        client.registerTool(tool);
        expect(client.tools, {'showWeather': tool});

        client.unregisterTool(tool);
        expect(client.tools, isEmpty);
      });

      test('addContext, updateContext and removeContext edit the context', () {
        client.addContext(entry);
        expect(client.context, [entry]);

        client.updateContext('e1', const {'count': 4});
        expect(client.context, [
          entry.copyWith(value: const {'count': 4}),
        ]);

        client.removeContext('e1');
        expect(client.context, isEmpty);
      });

      test('exposes read-only views', () {
        expect(() => client.tools['x'] = tool, throwsUnsupportedError);
        expect(() => client.context.add(entry), throwsUnsupportedError);
        expect(
          () => client.agents['x'] = CopilotAgent(agentId: 'x'),
          throwsUnsupportedError,
        );
      });
    });

    group('agent', () {
      test('opens an idle, empty agent once', () {
        final agent = client.agent('default');

        expect(client.agent('default'), same(agent));
        expect(client.agents.keys, ['default']);
        expect(agent.state.agentId, 'default');
        expect(agent.state.messages, isEmpty);
        expect(agent.state.sharedState, isNull);
        expect(agent.state.isRunning, isFalse);
        expect(agent.state.toolCalls, isEmpty);
        expect(agent.state.error, isNull);
      });

      test('opens the agent on the given thread', () async {
        final agent = client.agent('default', threadId: 'thread-9');
        await pumpEventQueue();
        stubRun(
          Stream.fromIterable([
            ag_ui.RunStartedEvent(threadId: 'thread-9', runId: 'r'),
            const ag_ui.RunFinishedEvent(threadId: 'thread-9', runId: 'r'),
          ]),
        );

        await client.runAgent('default');

        expect(agent.state.threadId, 'thread-9');
        expect(sentInput().threadId, 'thread-9');
      });

      test('ignores the thread for an agent that is already open', () {
        final agent = client.agent('default', threadId: 'thread-1');

        expect(client.agent('default', threadId: 'thread-2'), same(agent));
        expect(agent.state.threadId, 'thread-1');
      });

      test('gives each agent its own thread', () {
        final a = client.agent('a').state.threadId;
        final b = client.agent('b').state.threadId;

        expect(Uuid.isValidUUID(fromString: a), isTrue);
        expect(a, isNot(b));
      });
    });

    group('runAgent', () {
      const message = UserMessage(id: 'u1', content: 'Hi');

      test('runs the agent with its tools, context and properties', () async {
        final agent = client.agent('default');
        client
          ..registerTool(
            FrontendTool(
              name: 'showWeather',
              description: 'Weather',
              parameters: Ack.object({}),
              decode: Map<String, Object?>.of,
              handler: (_, {required signal}) async => '',
            ),
          )
          ..addContext(
            AgentContextEntry(description: 'Unread', value: const {'count': 3}),
          );
        stubRun(
          Stream.fromIterable([
            ag_ui.RunStartedEvent(threadId: agent.state.threadId, runId: 'r'),
            const ag_ui.TextMessageStartEvent(messageId: 'm1'),
            const ag_ui.TextMessageContentEvent(
              messageId: 'm1',
              delta: 'Hello',
            ),
            ag_ui.RunFinishedEvent(threadId: agent.state.threadId, runId: 'r'),
          ]),
        );

        await client.runAgent('default', message: message);

        final input =
            verify(
                  () => transport.run(
                    agentId: 'default',
                    input: captureAny(named: 'input'),
                    headers: {'Authorization': 'Bearer token'},
                  ),
                ).captured.single
                as ag_ui.RunAgentInput;
        expect(input.messages.map(Message.fromAgUi), [message]);
        expect(input.tools.single.name, 'showWeather');
        expect(input.context.single.value, '{"count":3}');
        expect(input.forwardedProps, {'userId': '42'});
        expect(textOf(agent.state.messages.last), 'Hello');
        expect(agent.state.isRunning, isFalse);
      });

      test('sends the run props over the properties for one turn', () async {
        stubRun(const Stream.empty());

        await client.runAgent(
          'default',
          forwardedProps: const {
            'a2uiAction': {
              'userAction': {'name': 'refresh'},
            },
          },
        );
        expect(sentInput().forwardedProps, {
          'userId': '42',
          'a2uiAction': {
            'userAction': {'name': 'refresh'},
          },
        });

        stubRun(const Stream.empty());
        await client.runAgent('default');
        expect(sentInput().forwardedProps, {'userId': '42'});
      });

      group('properties', () {
        test('start as the ones given to the client', () {
          expect(client.properties, {'userId': '42'});
          expect(
            () => client.properties['userId'] = '7',
            throwsUnsupportedError,
          );
        });

        test('are sent with every run after a change', () async {
          client.setProperty('a2uiCatalogAvailable', true);
          stubRun(const Stream.empty());
          await client.runAgent('default');
          expect(sentInput().forwardedProps, {
            'userId': '42',
            'a2uiCatalogAvailable': true,
          });

          client.removeProperty('userId');
          stubRun(const Stream.empty());
          await client.runAgent('default');
          expect(sentInput().forwardedProps, {'a2uiCatalogAvailable': true});
          expect(client.properties, {'a2uiCatalogAvailable': true});
        });

        test('are not sent once all are removed', () async {
          client.removeProperty('userId');
          stubRun(const Stream.empty());

          await client.runAgent('default');

          expect(sentInput().forwardedProps, isNull);
        });

        test('never change the props of a run already built', () async {
          stubRun(const Stream.empty());
          await client.runAgent('default');
          final sent = sentInput().forwardedProps as Map<String, Object?>;

          client.setProperty('userId', '7');

          expect(sent, {'userId': '42'});
          expect(() => sent['userId'] = '7', throwsUnsupportedError);
        });
      });

      test('opens an agent that was never opened', () async {
        stubRun(const Stream.empty());

        await client.runAgent('other');

        expect(client.agents.keys, ['other']);
        expect(sentInput().threadId, client.agents['other']!.state.threadId);
      });

      final failure = Exception('connection refused');

      test('reports errors to onError', () async {
        final agent = client.agent('default');
        stubRun(Stream.error(failure));

        expect(await client.runAgent('default'), isTrue);

        expect(errors.single.$1, same(failure));
        expect(agent.state.error, same(failure));
      });

      test('returns false for a second call during a turn', () async {
        final agent = client.agent('default');
        final events = StreamController<ag_ui.BaseEvent>();
        stubRun(events.stream);
        final first = client.runAgent('default');
        await pumpEventQueue();

        expect(await client.runAgent('default', message: message), isFalse);
        expect(agent.state.messages, isEmpty);

        events.add(
          ag_ui.RunFinishedEvent(threadId: agent.state.threadId, runId: 'r'),
        );
        await events.close();
        expect(await first, isTrue);
      });

      test(
        'logs errors instead of throwing without an onError handler',
        () async {
          client = CopilotKitClient(
            runtimeUrl: runtimeUrl,
            transport: transport,
          );
          final agent = client.agent('default');
          stubRun(Stream.error(Exception('boom')));

          await client.runAgent('default');

          expect(agent.state.error, isA<Exception>());
        },
      );
    });

    group('switchAgentThread', () {
      test('moves the agent to the thread and stops its run', () async {
        final agent = client.agent('default', threadId: 'thread-1');
        await pumpEventQueue();
        final events = StreamController<ag_ui.BaseEvent>();
        stubRun(events.stream);
        transport.stubStop();
        final run = client.runAgent(
          'default',
          message: const UserMessage(id: 'u1', content: 'Hi'),
        );
        events.add(ag_ui.RunStartedEvent(threadId: 'thread-1', runId: 'r'));
        await pumpEventQueue();

        await client.switchAgentThread('default', 'thread-2');
        await run;
        await pumpEventQueue();

        expect(
          agent.state,
          const CopilotAgentState(agentId: 'default', threadId: 'thread-2'),
        );
        verify(
          () => transport.stop(
            agentId: 'default',
            threadId: 'thread-1',
            runId: any(named: 'runId'),
            headers: any(named: 'headers'),
          ),
        ).called(1);
      });

      test('opens an agent that was never opened on the thread', () async {
        await client.switchAgentThread('default', 'thread-2');

        expect(client.agent('default').state.threadId, 'thread-2');
        transport.verifyNoStop();
      });

      test('sends the new thread with the next run', () async {
        client.agent('default', threadId: 'thread-1');
        await pumpEventQueue();
        await client.switchAgentThread('default', 'thread-2');
        await pumpEventQueue();
        stubRun(
          Stream.fromIterable([
            ag_ui.RunStartedEvent(threadId: 'thread-2', runId: 'r'),
            const ag_ui.RunFinishedEvent(threadId: 'thread-2', runId: 'r'),
          ]),
        );

        await client.runAgent('default');

        expect(sentInput().threadId, 'thread-2');
      });
    });

    group('connectAgent', () {
      final replay = [
        ag_ui.RunStartedEvent(
          threadId: 'thread-1',
          runId: 'r1',
          input: ag_ui.RunAgentInput(
            threadId: 'thread-1',
            runId: 'r1',
            messages: [ag_ui.UserMessage(id: 'u1', content: 'Hi')],
            tools: const [],
            context: const [],
          ),
        ),
        const ag_ui.TextMessageStartEvent(messageId: 'a1'),
        const ag_ui.TextMessageContentEvent(messageId: 'a1', delta: 'Hello'),
        const ag_ui.TextMessageEndEvent(messageId: 'a1'),
        const ag_ui.RunFinishedEvent(threadId: 'thread-1', runId: 'r1'),
      ];

      test('restores the conversation of the thread', () async {
        final agent = client.agent('default', threadId: 'thread-1');
        await pumpEventQueue();
        transport.stubConnect(() => Stream.fromIterable(replay));

        await client.connectAgent('default');

        expect(agent.state.messages.map((m) => m.text), ['Hi', 'Hello']);
        expect(agent.state.isRunning, isFalse);
        expect(agent.state.error, isNull);
        final input = transport.connectedInputs().last;
        expect(input.threadId, 'thread-1');
        expect(input.messages, isEmpty);
      });

      test('opens an agent that is not open', () async {
        transport.stubConnect(() => Stream.fromIterable(replay));

        await client.connectAgent('default');

        expect(client.agents.keys, ['default']);
        transport.connectedInputs();
      });

      test('restores an agent opened on a given thread', () async {
        transport.stubConnect(() => Stream.fromIterable(replay));

        final agent = client.agent('default', threadId: 'thread-1');
        await pumpEventQueue();

        expect(agent.state.messages.map((m) => m.text), ['Hi', 'Hello']);
      });

      test('does not connect an agent opened without a thread', () async {
        client.agent('default');
        await pumpEventQueue();

        transport.verifyNoConnect();
      });

      test('restores the agent after a thread switch', () async {
        final agent = client.agent('default', threadId: 'thread-1');
        await pumpEventQueue();
        transport.stubConnect(() => Stream.fromIterable(replay));

        await client.switchAgentThread('default', 'thread-2');
        await pumpEventQueue();

        expect(agent.state.threadId, 'thread-2');
        expect(agent.state.messages.map((m) => m.text), ['Hi', 'Hello']);
        expect(transport.connectedInputs().last.threadId, 'thread-2');
      });

      test('reports a failed connection and leaves the agent usable', () async {
        final agent = client.agent('default');
        final failure = StateError('runtime down');
        transport.stubConnect(() => Stream.error(failure));

        await client.connectAgent('default');

        expect(errors.map((e) => e.$1), [same(failure)]);
        expect(agent.state.error, same(failure));
        expect(agent.state.isRunning, isFalse);
        stubRun(
          Stream.fromIterable([
            ag_ui.RunStartedEvent(threadId: 'thread-1', runId: 'r'),
            const ag_ui.RunFinishedEvent(threadId: 'thread-1', runId: 'r'),
          ]),
        );
        await client.runAgent('default');
        expect(agent.state.error, isNull);
      });
    });

    group('stopAgent', () {
      test('stops the turn of a running agent', () async {
        final agent = client.agent('default');
        final events = StreamController<ag_ui.BaseEvent>();
        stubRun(events.stream);
        transport.stubStop();
        final run = client.runAgent('default');
        events.add(
          ag_ui.RunStartedEvent(threadId: agent.state.threadId, runId: 'r'),
        );
        await pumpEventQueue();

        await client.stopAgent('default');
        await run;

        expect(agent.state.isRunning, isFalse);
        verify(
          () => transport.stop(
            agentId: 'default',
            threadId: agent.state.threadId,
            runId: any(named: 'runId'),
            headers: any(named: 'headers'),
          ),
        ).called(1);
      });

      test('does nothing for an agent that was never opened', () async {
        await client.stopAgent('missing');

        expect(client.agents, isEmpty);
        transport.verifyNoStop();
      });
    });

    group('threadEndpoints', () {
      test('reports the routes the runtime says it has', () async {
        when(() => transport.info(headers: any(named: 'headers'))).thenAnswer(
          (_) async => RuntimeInfo.fromJson(const {
            'mode': 'intelligence',
            'threadEndpoints': {'list': true, 'mutations': true},
          }),
        );

        final endpoints = await client.threadEndpoints();

        expect(endpoints, const ThreadEndpoints(list: true, mutations: true));
        verify(() => transport.info(headers: {'Authorization': 'Bearer token'}))
            .called(1);
      });

      test(
        'keeps the routes it last reported when it cannot be asked',
        () async {
          var calls = 0;
          when(() => transport.info(headers: any(named: 'headers')))
              .thenAnswer((_) async {
                if (calls++ == 0) {
                  return RuntimeInfo.fromJson(const {
                    'mode': 'intelligence',
                    'threadEndpoints': {'list': true, 'mutations': true},
                  });
                }
                throw StateError('offline');
              });

          await client.threadEndpoints();
          final endpoints = await client.threadEndpoints();

          expect(endpoints, const ThreadEndpoints(list: true, mutations: true));
          expect(errors.single.$1, isA<StateError>());
        },
      );

      test('reports no route when the runtime cannot be asked', () async {
        when(() => transport.info(headers: any(named: 'headers')))
            .thenThrow(StateError('offline'));

        final endpoints = await client.threadEndpoints();

        expect(endpoints, const ThreadEndpoints());
        expect(errors.single.$1, isA<StateError>());
      });

      test('sends no headers when the client has no builder', () async {
        client = CopilotKitClient(runtimeUrl: runtimeUrl, transport: transport);
        when(() => transport.info(headers: any(named: 'headers')))
            .thenAnswer((_) async => RuntimeInfo.fromJson(const {}));

        await client.threadEndpoints();

        verify(() => transport.info()).called(1);
      });
    });

    group('trajectory', () {
      late _MockTrajectorySession trajectory;

      setUp(() {
        trajectory = _MockTrajectorySession();
        when(() => trajectory.start(trajectoryId: any(named: 'trajectoryId')))
            .thenAnswer((_) async => 't1');
        when(trajectory.stop).thenAnswer((_) async {});
        when(() => trajectory.trajectoryId).thenReturn('t1');
        client = CopilotKitClient(
          runtimeUrl: runtimeUrl,
          transport: transport,
          trajectory: trajectory,
        );
      });

      test('starts, emits, records and stops through the session', () async {
        expect(await client.startTrajectory(trajectoryId: 't1'), 't1');
        expect(client.trajectoryId, 't1');
        client
          ..emitTrajectoryEvent('deal.approved', const {'id': 1})
          ..recordTrajectoryEvent(TrajectoryBuiltInEvent.navigation, const {
            'to': '/a',
          });
        await client.stopTrajectory();

        verify(() => trajectory.start(trajectoryId: 't1')).called(1);
        verify(() => trajectory.emit('deal.approved', const {'id': 1}))
            .called(1);
        verify(
          () => trajectory.record(TrajectoryBuiltInEvent.navigation, const {
            'to': '/a',
          }),
        ).called(1);
        verify(trajectory.stop).called(1);
      });

      test('links the thread of each run', () async {
        stubRun(const Stream.empty());
        final agent = client.agent('default');

        await client.runAgent('default');

        verify(() => trajectory.linkThread(agent.state.threadId)).called(1);
      });

      test('stops the capture on close', () async {
        await client.close();

        verify(trajectory.stop).called(1);
      });

      test('creates no capture for a client that never captures', () async {
        client = CopilotKitClient(runtimeUrl: runtimeUrl, transport: transport);
        stubRun(const Stream.empty());

        await client.runAgent('default');

        expect(client.trajectoryId, isNull);
        await client.close();
      });

      test('reports a failed capture to onError by default', () async {
        client = CopilotKitClient(
          runtimeUrl: Uri.parse('http://127.0.0.1:1/api/copilotkit'),
          onError: (error, stackTrace) => errors.add((error, stackTrace)),
          transport: transport,
        );

        expect(await client.startTrajectory(trajectoryId: 't1'), isNull);

        expect(
          errors.single.$1,
          isA<TrajectoryException>().having(
            (e) => e.code,
            'code',
            'CONNECTION_FAILED',
          ),
        );
      });
    });

    group('watchThreads', () {
      void stubInfo(Map<String, Object?> json) =>
          when(() => transport.info(headers: any(named: 'headers')))
              .thenAnswer((_) async => RuntimeInfo.fromJson(json));

      test('follows the channel on the runtime real-time socket', () async {
        stubInfo(const {
          'mode': 'intelligence',
          'intelligence': {'wsUrl': 'wss://realtime.test/client'},
        });
        final threads = _MockThreadsClient();
        final event = ThreadMetadataEvent(
          operation: ThreadMetadataOperation.deleted,
          threadId: 't1',
          occurredAt: DateTime.utc(2026, 11, 25),
        );
        when(
          () => threads.watch(
            socketUrl: any(named: 'socketUrl'),
            joinCode: any(named: 'joinCode'),
          ),
        ).thenAnswer((_) => Stream.value(event));
        client = CopilotKitClient(
          runtimeUrl: runtimeUrl,
          headers: () async => {'Authorization': 'Bearer token'},
          transport: transport,
          threads: threads,
        );

        expect(await client.watchThreads('code-1').toList(), [event]);
        verify(() => transport.info(headers: {'Authorization': 'Bearer token'}))
            .called(1);
        verify(
          () => threads.watch(
            socketUrl: Uri.parse('wss://realtime.test/client'),
            joinCode: 'code-1',
          ),
        ).called(1);
        expect(client.threads, same(threads));
      });

      test('fails when the runtime has no real-time service', () async {
        for (final info in [
          const {'mode': 'sse'},
          const {'mode': 'intelligence', 'intelligence': <String, Object?>{}},
        ]) {
          stubInfo(info);

          await expectLater(
            client.watchThreads('code-1'),
            emitsError(
              isA<ThreadsException>().having(
                (e) => e.code,
                'code',
                ThreadsErrorCode.realtimeUnavailable,
              ),
            ),
          );
        }
      });
    });

    group('threads', () {
      test('is one client for the runtime, created on first use', () {
        expect(client.threads, same(client.threads));
      });

      test('is closed with the client', () async {
        final threads = client.threads;

        await client.close();

        // A closed client sends nothing more.
        await expectLater(
          threads.list(agentId: 'default'),
          throwsA(isA<ThreadsException>()),
        );
      });
    });

    group('memories', () {
      test('is one client for the runtime, created on first use', () {
        expect(client.memories, isA<MemoriesClient>());
        expect(client.memories, same(client.memories));
      });

      test('is closed with the client', () async {
        final memories = client.memories;

        await client.close();

        // A closed client sends nothing more.
        await expectLater(memories.list(), throwsA(isA<MemoryException>()));
      });

      test('cannot be read once the client is closed', () async {
        await client.close();

        expect(() => client.memories, throwsStateError);
      });
    });

    group('threads after close', () {
      test('cannot be read once the client is closed', () async {
        await client.close();

        expect(() => client.threads, throwsStateError);
      });

      test('closes the threads client even when the transport fails', () async {
        final threads = client.threads;
        when(() => transport.close()).thenThrow(StateError('boom'));

        await expectLater(client.close(), throwsStateError);

        await expectLater(
          threads.list(agentId: 'default'),
          throwsA(isA<ThreadsException>()),
        );
      });
    });

    group('close', () {
      test('closes the transport and the agents', () async {
        final agent = client.agent('default');
        final changesDone = agent.stream.drain<void>();

        await client.close();

        verify(() => transport.close()).called(1);
        await expectLater(changesDone, completes);
        expect(agent.isClosed, isTrue);
      });

      test('cancels active runs', () async {
        var cancelled = false;
        stubRun(
          StreamController<ag_ui.BaseEvent>(onCancel: () => cancelled = true)
              .stream,
        );
        final run = client.runAgent('default');
        await pumpEventQueue();

        await client.close();
        await run;

        expect(cancelled, isTrue);
      });
    });

    group('human-in-the-loop tools', () {
      late ClientHarness harness;
      late CopilotKitClient client;
      late CopilotAgent agent;
      late HumanInTheLoopTool<Map<String, Object?>> tool;
      late Future<void> run;

      setUp(() async {
        harness = ClientHarness();
        client = harness.client;
        agent = harness.agent;
        tool = approvalTool();
        client.registerTool(tool);
        harness.runs
          ..add(Stream.fromIterable(approvalRun(agent.state.threadId)))
          ..add(Stream.fromIterable(replyRun(agent.state.threadId)));
        run = client.runAgent(agent.state.agentId);
        await pumpEventQueue();
      });

      /// The tool messages sent with the last run, by call.
      Map<String, String> sentResults() => {
        for (final message
            in harness.transport
                .sentInputs()
                .last
                .messages
                .whereType<ag_ui.ToolMessage>())
          message.toolCallId: message.content,
      };

      test('respondToToolCall answers the waiting call', () async {
        expect(agent.state.awaitingResponseIds, ['c1']);

        client.respondToToolCall('c1', 'approved');
        await run;

        expect(sentResults(), {'c1': 'approved'});
      });

      test('unregisterTool answers the waiting calls as cancelled', () async {
        client.unregisterTool(tool);
        await run;

        expect(client.tools, isEmpty);
        expect(sentResults(), {'c1': 'Tool call cancelled.'});
      });

      test('keeps the call waiting when the tool was replaced first', () async {
        client
          ..registerTool(
            HumanInTheLoopTool(
              name: tool.name,
              description: 'An updated description',
              parameters: tool.parameters,
              decode: Map<String, Object?>.of,
            ),
          )
          ..unregisterTool(tool);
        await pumpEventQueue();
        final mid = agent.state.awaitingResponseIds;
        client.respondToToolCall('c1', 'still here');
        await run;

        expect(mid, ['c1']);
        expect(sentResults(), {'c1': 'still here'});
      });

      test(
        'keeps the call waiting while the tool is still registered',
        () async {
          client
            ..registerTool(tool)
            ..unregisterTool(tool);
          await pumpEventQueue();
          final mid = agent.state.awaitingResponseIds;
          client.respondToToolCall('c1', 'still here');
          await run;

          expect(mid, ['c1']);
          expect(client.tools, {tool.name: tool});
          expect(sentResults(), {'c1': 'still here'});
        },
      );

      test('unregistering a frontend tool cancels nothing', () async {
        final weather = weatherTool((_, {required signal}) async => '');
        client
          ..registerTool(weather)
          ..unregisterTool(weather);
        await pumpEventQueue();
        final mid = agent.state.awaitingResponseIds;
        client.respondToToolCall('c1', 'ok');
        await run;

        expect(mid, ['c1']);
        expect(sentResults(), {'c1': 'ok'});
      });
    });
  });
}
