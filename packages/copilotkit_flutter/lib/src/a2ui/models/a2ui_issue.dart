import 'package:equatable/equatable.dart';

/// A problem the runtime's A2UI middleware found in a surface the agent
/// generated, as a retrying or failed status reports it.
class const A2uiIssue({
  /// The kind of problem, like `unknown_component` or `no_root`.
  required final String code,

  /// Where in the generated payload the problem is, like
  /// `components[2].component`.
  required final String path,

  /// What the problem is, in words.
  required final String message,
}) extends Equatable {
  /// Creates an issue with [code] at [path].
  this;

  /// Reads an issue from the middleware's JSON, with an empty string for a
  /// field it leaves out.
  factory fromJson(Map<String, Object?> json) => A2uiIssue(
    code: json['code'] is String ? json['code']! as String : '',
    path: json['path'] is String ? json['path']! as String : '',
    message: json['message'] is String ? json['message']! as String : '',
  );

  @override
  List<Object?> get props => [code, path, message];
}
