// cspell:ignore realtime
import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;

import 'package:copilotkit/src/agent/agent.dart';
import 'package:copilotkit/src/context/context.dart';
import 'package:copilotkit/src/memories/memories.dart';
import 'package:copilotkit/src/messages/messages.dart';
import 'package:copilotkit/src/run/run.dart';
import 'package:copilotkit/src/threads/threads.dart';
import 'package:copilotkit/src/tools/tools.dart';
import 'package:copilotkit/src/trajectory/trajectory.dart';
import 'package:copilotkit/src/transport/transport.dart';
import 'package:meta/meta.dart';

/// Connects an app to a Copilot Runtime.
///
/// Owns the agents it opened, the registered client tools and the context
/// entries, and attaches the tools and context to every run.
///
/// Agents, tools and context come and go while the app runs, so this is
/// mutable: a documented exception to the immutability rule. Each agent's
/// state lives in its [CopilotAgent].
class CopilotKitClient({
  required Uri runtimeUrl,
  final HeadersBuilder? _headers,
  Map<String, Object?>? properties,
  final CopilotErrorHandler? _onError,
  @visibleForTesting AgentTransport? transport,
  @visibleForTesting ThreadsClient? threads,
  @visibleForTesting TrajectorySession? trajectory,
}) {
  /// Creates a client for the runtime at [runtimeUrl], e.g.
  /// `https://host/api/copilotkit`.
  ///
  /// `headers` builds the headers sent with each run, e.g. for auth.
  /// [properties] are sent with every run as its forwarded props, e.g. a
  /// model's `toJson()`; [setProperty] and [removeProperty] change them
  /// later.
  /// `onError` is called with errors instead of throwing them; without it
  /// they are logged. [transport] replaces the transport to
  /// [runtimeUrl] in tests, [threads] the client of its thread routes, and
  /// [trajectory] the capture of trajectories.
  this;

  final Uri _runtimeUrl = runtimeUrl;
  final AgentTransport? _givenTransport = transport;

  /// The transport given to the constructor, or one that works out from the
  /// runtime's `GET /info` whether it speaks SSE or Intelligence.
  late final AgentTransport _transport =
      _givenTransport ??
      RuntimeSelectingTransport(
        sse: AgUiTransport(runtimeUrl: _runtimeUrl),
        intelligence: IntelligenceTransport(runtimeUrl: _runtimeUrl),
        onInfoError: _report,
      );

  final _agents = <String, CopilotAgent>{};

  final _tools = ToolRegistry();

  final _context = AgentContextStore();

  final Map<String, Object?> _properties = {...?properties};

  late final _runner = AgentRunner(
    transport: _transport,
    onError: _report,
    streamer: RunStreamer(
      transport: _transport,
      tools: _tools,
      context: _context,
      onError: _report,
      headers: _headers,
      // A copy per run, so a later change never reaches a run already built.
      properties: () =>
          _properties.isEmpty ? null : Map.unmodifiable(_properties),
    ),
    toolCalls: ToolCallRunner(tools: _tools, onError: _report),
    connector: ThreadConnector(
      transport: _transport,
      onError: _report,
      headers: _headers,
    ),
  );

  ThreadsClient? _threads = threads;

  /// Captures trajectories for Automatic Learning; see [startTrajectory].
  TrajectorySession? _trajectorySession = trajectory;

  /// The trajectory session, created on first use, so a client that never
  /// captures has nothing to stop on [close].
  TrajectorySession get _trajectory => _trajectorySession ??= TrajectorySession(
    client: TrajectoryClient(runtimeUrl: _runtimeUrl, headers: _headers),
    onError: (error) => _report(error, StackTrace.current),
  );
  bool _closed = false;

  /// The client for the thread routes of this client's runtime.
  ///
  /// It sends the same headers as this client and is closed with it. It is
  /// created on first use, and throws a [StateError] after [close].
  ThreadsClient get threads {
    if (_closed) throw StateError('CopilotKitClient is closed.');
    return _threads ??= ThreadsClient(
      runtimeUrl: _runtimeUrl,
      headers: _headers,
    );
  }

  /// Follows changes to the user's threads live, from any device: the
  /// events of the thread metadata channel [joinCode], which
  /// [ThreadPage.joinCode] gives.
  ///
  /// Reads the real-time socket from the runtime's `GET /info` first. The
  /// stream emits a [ThreadsException] with
  /// [ThreadsErrorCode.realtimeUnavailable] and ends when the runtime has no
  /// real-time service, or when the socket fails 5 times in a row; see
  /// [ThreadsClient.watch]. Cancel the subscription to stop following.
  Stream<ThreadMetadataEvent> watchThreads(String joinCode) async* {
    final info = await _transport.info(
      headers: await _headers?.call() ?? const {},
    );
    final socketUrl = info.intelligence?.wsUrl ?? '';
    if (socketUrl.isEmpty) {
      throw const ThreadsException(
        code: ThreadsErrorCode.realtimeUnavailable,
        message: 'The runtime has no real-time service.',
      );
    }
    yield* threads.watch(socketUrl: Uri.parse(socketUrl), joinCode: joinCode);
  }

  ThreadEndpoints? _lastEndpoints;

  /// Reads which thread routes the runtime has, from its `GET /info`.
  ///
  /// Never throws: when the runtime can't be asked, the error goes to
  /// `onError`, and the routes it last reported are returned, or none if it
  /// never answered. A network blip then doesn't make a runtime that has
  /// threads look like one without.
  Future<ThreadEndpoints> threadEndpoints() async {
    try {
      final info = await _transport.info(
        headers: await _headers?.call() ?? const {},
      );
      return _lastEndpoints = info.threadEndpoints;
    } on Object catch (error, stackTrace) {
      _report(error, stackTrace);
      return _lastEndpoints ?? const ThreadEndpoints();
    }
  }

  MemoriesClient? _memories;

  /// Lists, recalls, saves, supersedes and retires the user's memories on
  /// the runtime, with the same `headers` as the runs.
  ///
  /// It is created on first use, closed with this client, and throws a
  /// [StateError] after [close].
  MemoriesClient get memories {
    if (_closed) throw StateError('CopilotKitClient is closed.');
    return _memories ??= MemoriesClient(
      runtimeUrl: _runtimeUrl,
      headers: _headers,
    );
  }

  /// The open agents, by agent id. A read-only view.
  Map<String, CopilotAgent> get agents => UnmodifiableMapView(_agents);

  /// The registered client tools, by name. A read-only view.
  Map<String, ClientTool<Object?>> get tools => _tools.tools;

  /// The context entries shared with the agent, oldest first.
  List<AgentContextEntry> get context => _context.entries;

  /// Returns the agent [agentId], opening it the first time.
  ///
  /// [threadId] is the thread every run and stop of the agent uses; without
  /// one, a random id is generated. It only applies when the agent is
  /// opened: for an agent that is already open it is ignored, and
  /// [switchAgentThread] moves it to another thread.
  ///
  /// Keep a thread across launches by saving [CopilotAgentState.threadId] in
  /// the app and passing it here the next time. An agent opened on a given
  /// [threadId] connects to it right away, as [connectAgent] does, so its
  /// conversation is restored when the runtime keeps the thread's history.
  /// A thread that already has a run going answers a new run with a
  /// `ThreadLockedException`.
  CopilotAgent agent(String agentId, {String? threadId}) {
    final open = _agents[agentId];
    if (open != null) return open;
    final created = _agents[agentId] = CopilotAgent(
      agentId: agentId,
      threadId: threadId,
    );
    if (threadId != null) unawaited(_runner.connect(created));
    return created;
  }

  /// Moves the agent [agentId] to the thread [threadId], opening it there if
  /// it isn't open.
  ///
  /// Stops the agent's turn first, as [stopAgent] does, then clears its
  /// messages, shared state, tool calls and error: the agent is on the new
  /// thread, empty, as soon as the turn has ended locally. No event of the
  /// old turn is applied to the new thread. The agent then connects to the
  /// new thread, as [connectAgent] does, without the returned future waiting
  /// for it. The returned future completes once the runtime has answered the
  /// request to stop the old run; a failure of that request goes to
  /// `onError`. Does nothing when the agent is on that thread already.
  Future<void> switchAgentThread(String agentId, String threadId) async {
    final open = _agents[agentId];
    if (open == null) {
      agent(agentId, threadId: threadId);
      return;
    }
    await _runner.switchThread(open, threadId);
  }

  /// Restores the conversation of the agent [agentId], opening it if needed,
  /// from the history its runtime keeps for the agent's thread.
  ///
  /// Replaces the agent's messages and shared state with the replay, and
  /// keeps [CopilotAgentState.isRunning] `true` until it ends, which is when a
  /// run still going on the thread ends. A thread with no history leaves
  /// the agent empty. It needs a runtime whose runner keeps history, such as
  /// the in-memory or SQLite runners.
  ///
  /// Completes when the replay ends and never throws: errors go to `onError`
  /// and to [CopilotAgentState.error], and the agent stays usable. Tool calls
  /// the replay leaves without a result are closed as cancelled. While the
  /// agent's replay is already running, for example the one `agent` started
  /// for a given thread, it returns that replay's future. Does nothing while
  /// the agent is running anything else.
  ///
  /// [stopAgent] during a replay ends it on the device only: a run still
  /// going on the runtime keeps going, and a new run on the thread answers
  /// with a `ThreadLockedException` until it ends.
  Future<void> connectAgent(String agentId) => _runner.connect(agent(agentId));

  /// Registers [tool]; every run sends it to the agent.
  ///
  /// Calls to a [FrontendTool] run its handler on the device, and calls to a
  /// [HumanInTheLoopTool] wait for [respondToToolCall]. Replaces the tool in
  /// use under the same name. Registering a tool equal to one already
  /// registered counts as another registration of it, which [unregisterTool]
  /// undoes.
  void registerTool(ClientTool<Object?> tool) => _tools.register(tool);

  /// Undoes one registration of [tool].
  ///
  /// Each distinct tool under a name counts its own registrations, so code
  /// that registered a tool twice, like a widget and its remounted copy,
  /// keeps it until both unregister it, even if one of them registered a
  /// different tool under the same name in between. Once a tool's
  /// registrations are all undone, the tool registered before it under that
  /// name is used again. When none is left, the name is removed, and calls
  /// of a removed [HumanInTheLoopTool] that wait for the user are answered
  /// as cancelled: with the tool gone, nothing can answer them anymore. To
  /// swap a tool for an updated one, register the new tool first (it
  /// replaces the old one), then unregister the old one, so the name is
  /// never left empty and no call is cancelled.
  void unregisterTool(ClientTool<Object?> tool) {
    if (_tools.unregister(tool) && tool is HumanInTheLoopTool) {
      _runner.cancelAwaiting(tool.name);
    }
  }

  /// Answers the call [toolCallId] of a [HumanInTheLoopTool] with [result],
  /// and the turn that waits for it continues with it as the tool result.
  ///
  /// A [String] [result] is sent to the agent as it is; any other value is
  /// JSON-encoded (an app model with `toJson` works), and a value that can't
  /// be encoded goes to `onError` and leaves the call waiting.
  ///
  /// Call it whenever the user decides. An answer that arrives before the
  /// client starts waiting for the call (its arguments are complete but its
  /// run has not finished streaming) is kept until it does. Does nothing when
  /// the call is unknown, belongs to no running turn, already has a result
  /// or was answered already, or when its tool is not a registered
  /// [HumanInTheLoopTool].
  void respondToToolCall(String toolCallId, Object? result) =>
      _runner.respond(toolCallId, result);

  /// The forwarded props sent with every run, by key. A read-only view.
  ///
  /// They start as the `properties` given to [CopilotKitClient.new].
  Map<String, Object?> get properties => UnmodifiableMapView(_properties);

  /// Sets the forwarded prop [key] to [value]; every run that starts after
  /// this sends it.
  ///
  /// [value] must be JSON. Use it for a prop that something set up after the
  /// client, like a widget that turns a runtime feature on while it is
  /// mounted, needs on every run. A prop for one run only belongs in
  /// [runAgent]'s `forwardedProps`.
  void setProperty(String key, Object? value) => _properties[key] = value;

  /// Removes the forwarded prop [key]. Does nothing if there is none.
  void removeProperty(String key) => _properties.remove(key);

  /// Adds [entry]; every run sends it to the agent.
  void addContext(AgentContextEntry entry) => _context.add(entry);

  /// Replaces the value of the context entry [id].
  void updateContext(String id, Map<String, Object?> value) =>
      _context.update(id, value);

  /// Removes the context entry [id].
  void removeContext(String id) => _context.remove(id);

  /// Runs a turn of the agent [agentId], opening it if needed, after
  /// appending [message] if given.
  ///
  /// Completes with `true` when the turn ends, whatever its outcome, and
  /// never throws: errors go to `onError` and to [CopilotAgentState.error].
  /// Completes with `false` at once when nothing ran because the agent is
  /// already running; [message] was not appended then, so the caller still
  /// owns it.
  ///
  /// [forwardedProps] are sent with the first run of this turn only, merged
  /// over the client's `properties` key by key, the run's value winning.
  /// The runs that follow tool calls in the same turn, and later turns, don't
  /// send them, and a call that returns `false` discards them. Use them for
  /// data that belongs to one run, like an action the user took.
  Future<bool> runAgent(
    String agentId, {
    Message? message,
    Map<String, Object?> forwardedProps = const {},
  }) {
    final agent = this.agent(agentId);
    // A capture links each thread it sees run, once.
    // No session is created for a client that never captures.
    _trajectorySession?.linkThread(agent.state.threadId);
    return _runner.run(agent, message: message, forwardedProps: forwardedProps);
  }

  /// Starts capturing what the user does as the trajectory [trajectoryId], a
  /// UUID, or a new one, for Automatic Learning.
  ///
  /// Completes with the id once capturing, or with `null` when it couldn't
  /// start; the reason, a [TrajectoryException], goes to `onError`. The
  /// runtime needs Intelligence and the project needs trajectories. Starting
  /// the same trajectory again changes nothing; starting another stops this
  /// one. Each thread an agent runs on while capturing is linked to the
  /// trajectory.
  ///
  /// Experimental: trajectories are in early access on Intelligence, and
  /// this API may change once it is tested against a live project.
  Future<String?> startTrajectory({String? trajectoryId}) =>
      _trajectory.start(trajectoryId: trajectoryId);

  /// Captures the developer event [name] with [value], e.g. an outcome like
  /// `deal.approved` with `{'dealId': 'd-1'}`.
  ///
  /// [value] must be JSON. Names of [TrajectoryBuiltInEvent]s, empty names
  /// and names over 200 characters are refused with `INVALID_EVENT`, even
  /// while no trajectory is being captured. Otherwise it does nothing while
  /// no trajectory is being captured.
  void emitTrajectoryEvent(String name, Object? value) =>
      _trajectory.emit(name, value);

  /// Captures the built-in [event] with [value], as the Flutter collectors
  /// (navigation, taps) do.
  void recordTrajectoryEvent(
    TrajectoryBuiltInEvent event,
    Map<String, Object?> value,
  ) => _trajectory.record(event, value);

  /// Sends what is left of the trajectory being captured and stops.
  Future<void> stopTrajectory() => _trajectory.stop();

  /// The trajectory being captured or started, or `null`.
  String? get trajectoryId => _trajectorySession?.trajectoryId;

  /// Stops the turn of the agent [agentId], if it is running.
  Future<void> stopAgent(String agentId) async {
    final agent = _agents[agentId];
    if (agent != null) await _runner.stop(agent);
  }

  /// Stops all runs, closes the agents and releases the transport.
  ///
  /// The client and its agents can't be used afterwards.
  Future<void> close() async {
    _closed = true;
    // First: closing it is synchronous, and a failure below must not skip it.
    _threads?.close();
    _memories?.close();
    // No await without a session: close() must not gain an async gap for
    // clients that never capture (widget tests close them in fake async).
    if (_trajectorySession case final trajectory?) await trajectory.stop();
    await _runner.close();
    for (final agent in _agents.values) {
      await agent.close();
    }
    await _transport.close();
  }

  void _report(Object error, StackTrace stackTrace) {
    if (_onError case final onError?) return onError(error, stackTrace);
    developer.log(
      'CopilotKit error',
      name: 'copilotkit',
      level: 1000, // SEVERE
      error: error,
      stackTrace: stackTrace,
    );
  }
}
