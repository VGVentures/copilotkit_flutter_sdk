// cspell:ignore realtime
import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:copilotkit/src/memories/models/memory_channel_credentials.dart';
import 'package:copilotkit/src/memories/models/memory_error_code.dart';
import 'package:copilotkit/src/memories/models/memory_exception.dart';
import 'package:copilotkit/src/memories/models/memory_metadata_event.dart';
import 'package:meta/meta.dart';
import 'package:phoenix_channels_client/phoenix_channels_client.dart';

/// Follows the memory channels the runtime grants, on its real-time service,
/// and streams their `memory_metadata` events.
///
/// The primary channel is the user's, or the project's when only the project
/// is granted. It decides the connection: `onConnected` is called each time
/// it joins, a primary socket that drops is opened again after a growing
/// delay with fresh credentials, and after `maxFailures` failures in a row
/// [events] emits a [MemoryException] with
/// [MemoryErrorCode.realtimeUnavailable] and ends. The server ending the
/// primary channel (`phx_close`, `phx_error`) counts as a drop, and
/// `onDisconnected` is called on every drop after a join. A connection only
/// resets the failure count once it stayed joined for `stableAfter`, so a
/// socket that joins and drops at once backs off instead of looping. The
/// project's channel, when both are granted, is followed on its own socket
/// as a bonus: a failure there is logged and changes nothing else.
///
/// The service may push the same event more than once, so apply events in a
/// way that repeating one changes nothing.
class MemoryChannelListener({
  required final Uri _socketUrl,
  required final Future<MemoryChannelCredentials> Function() _credentials,
  final void Function()? _onConnected,
  final void Function()? _onDisconnected,
  PhoenixChannelsClient Function(Uri socketUrl, Map<String, String> params)?
  channelFactory,
  final int _maxFailures = 5,
  Duration Function(int failures)? retryDelay,
  final Duration _stableAfter = const Duration(seconds: 5),
  DateTime Function()? clock,
}) {
  /// Creates a listener for the channels `credentials` grants, on the socket
  /// at `socketUrl`.
  ///
  /// `retryDelay` gives the wait before the next attempt after that many
  /// failures in a row: from 100 ms, doubling, up to 10 seconds by default.
  /// `channelFactory` creates the Phoenix client of each socket. `clock`
  /// tells the time, to measure how long a connection stayed up.
  this;

  final PhoenixChannelsClient Function(Uri, Map<String, String>)
  _channelFactory = channelFactory ?? defaultChannelFactory;

  final Duration Function(int) _retryDelay = retryDelay ?? defaultRetryDelay;

  final DateTime Function() _clock = clock ?? DateTime.now;

  /// The events of the channels, from when the stream is listened to until
  /// it is cancelled. Each listen follows the channels on its own sockets.
  Stream<MemoryMetadataEvent> get events {
    late final StreamController<MemoryMetadataEvent> controller;
    final channels = <PhoenixChannelsClient>[];
    var cancelled = false;

    Future<void> closeAll() async {
      final open = [...channels];
      channels.clear();
      await Future.wait(open.map((channel) => channel.close()));
    }

    /// Opens a socket with [token], joins [topic] and passes its events on.
    /// Completes [dropped], if given, when the socket ends.
    Future<void> follow(
      String token,
      String topic, {
      Completer<Object>? dropped,
    }) async {
      final channel = _channelFactory(_socketUrl, {'join_token': token});
      channels.add(channel);
      // Listen before opening: early frames are lost otherwise.
      channel.events.listen(
        (event) {
          // The server ended the primary channel but kept the socket: treat
          // it like a dropped socket, so the loop rejoins.
          if (dropped != null &&
              event.topic == topic &&
              (event.event == 'phx_close' || event.event == 'phx_error')) {
            if (!dropped.isCompleted) {
              dropped.complete(
                PhoenixClosedException(
                  reason: 'The server sent ${event.event}.',
                ),
              );
            }
            return;
          }
          _onEvent(event, controller);
        },
        onError: (Object error) {
          if (dropped != null && !dropped.isCompleted) dropped.complete(error);
        },
        onDone: () {
          if (dropped != null && !dropped.isCompleted) {
            dropped.complete(const PhoenixClosedException());
          }
        },
      );
      await channel.open();
      await channel.join(topic, const {});
    }

    Future<void> run() async {
      var failures = 0;
      Object? lastError;
      while (!cancelled) {
        final dropped = Completer<Object>();
        try {
          final credentials = await _credentials();
          if (cancelled) return;
          final userTopic = credentials.userTopic;
          final projectTopic = credentials.projectTopic;
          await follow(
            userTopic != null
                ? credentials.joinToken!
                : credentials.projectJoinToken!,
            userTopic ?? projectTopic!,
            dropped: dropped,
          );
          if (cancelled) return;
          final joinedAt = _clock();
          _onConnected?.call();
          if (userTopic != null && projectTopic != null) {
            unawaited(
              follow(credentials.projectJoinToken!, projectTopic).catchError(
                (Object error) => developer.log(
                  'The project memory channel failed: $error',
                  name: 'copilotkit',
                  level: 900, // WARNING
                ),
              ),
            );
          }
          lastError = await dropped.future;
          if (!cancelled) _onDisconnected?.call();
          // Only a connection that lasted counts as working.
          if (_clock().difference(joinedAt) >= _stableAfter) failures = 0;
        } on Object catch (error) {
          lastError = error;
        }
        await closeAll();
        if (cancelled) return;
        if (++failures >= _maxFailures) {
          controller.addError(
            MemoryException(
              code: MemoryErrorCode.realtimeUnavailable,
              message:
                  'The memory channel failed $failures times in a row: '
                  '$lastError',
            ),
          );
          await controller.close();
          return;
        }
        await Future<void>.delayed(_retryDelay(failures));
      }
    }

    controller = StreamController(
      onListen: () => unawaited(run()),
      onCancel: () async {
        cancelled = true;
        await closeAll();
      },
    );
    return controller.stream;
  }

  void _onEvent(
    PhoenixEvent event,
    StreamController<MemoryMetadataEvent> controller,
  ) {
    if (event.event != 'memory_metadata') return;
    try {
      controller.add(MemoryMetadataEvent.fromJson(event.payload));
    } on Object catch (error) {
      developer.log(
        'Skipped a memory_metadata event this SDK cannot read: $error',
        name: 'copilotkit',
        level: 900, // WARNING
      );
    }
  }

  /// Creates the Phoenix client of a socket at [url] with [params].
  @visibleForTesting
  static PhoenixChannelsClient defaultChannelFactory(
    Uri url,
    Map<String, String> params,
  ) => PhoenixChannelsClient(clientUrl: url, params: params);

  /// The wait before the next attempt after [failures] failures in a row:
  /// 100 ms, doubling, up to 10 seconds.
  @visibleForTesting
  static Duration defaultRetryDelay(int failures) => Duration(
    milliseconds: math.min(100 * math.pow(2, failures - 1).toInt(), 10000),
  );
}
