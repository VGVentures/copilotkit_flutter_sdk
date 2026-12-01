/// A client of the Phoenix channels protocol, version 2, over
/// `web_socket_channel`.
///
/// It opens one socket, joins one topic, pushes events and waits for their
/// replies, and streams what the server pushes. It does not reconnect: a
/// dropped connection is reported as an error and the caller decides what to
/// do, because only the caller knows how to get new credentials.
library;

export 'models/phoenix_closed_exception.dart';
export 'models/phoenix_event.dart';
export 'models/phoenix_reply_exception.dart';
export 'phoenix_channels_client.dart';
