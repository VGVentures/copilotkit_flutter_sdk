import 'package:copilotkit/copilotkit.dart';
import 'package:copilotkit_flutter/src/agent/agent.dart';
import 'package:copilotkit_flutter/src/client/client.dart';
import 'package:copilotkit_flutter/src/tools/tools.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Marks [child] as the control [name], so a tap on it is recorded as a
/// `click` trajectory event while the nearest `CopilotKit` captures one:
/// the Flutter version of the web's `data-copilotkit-action`.
///
/// It listens to the raw pointer, so [child] handles the tap as usual: a tap
/// on a disabled child is still recorded, while a drag, a long press or a
/// second finger is not. The
/// event is `{target: {tag: 'CopilotAction', action: name, input:
/// 'pointer'}, route}`. Inside a [ToolCallWidget] it also has the call's
/// `toolCallId`, `toolName` and `toolStatus`, and below a
/// [CopilotAgentScope] the agent's `agentId` and `threadId`, so Learning
/// can tie the tap to the tool card it was on.
class const CopilotAction({
  /// The name of the action, e.g. `approve`.
  required final String name,

  /// The control the user taps.
  required final Widget child,
  super.key,
}) extends StatefulWidget {
  /// Creates a widget that records taps on [child] as the action [name].
  this;

  @override
  State<CopilotAction> createState() => _CopilotActionState();
}

class _CopilotActionState extends State<CopilotAction> {
  /// The first pointer down on the control, and where and when it went down;
  /// other pointers are ignored until it is up.
  PointerDownEvent? _down;

  void _onDown(PointerDownEvent event) => _down ??= event;

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer == _down?.pointer) _down = null;
  }

  void _onUp(PointerUpEvent event) {
    final down = _down;
    if (down == null || event.pointer != down.pointer) return;
    _down = null;
    // A drag, a scroll or a long press is not a tap.
    if ((event.position - down.position).distance > kTouchSlop ||
        event.timeStamp - down.timeStamp > kLongPressTimeout) {
      return;
    }
    final client = CopilotKit.maybeRead(context);
    if (client == null) return;
    final call = ToolCallWidget.maybeCallOf(context);
    final agent = CopilotAgentScope.maybeOf(context)?.state;
    client.recordTrajectoryEvent(TrajectoryBuiltInEvent.click, {
      'target': {
        'tag': 'CopilotAction',
        'action': widget.name,
        'input': 'pointer',
      },
      'route': ModalRoute.of(context)?.settings.name,
      if (agent != null) ...{
        'agentId': agent.agentId,
        'threadId': agent.threadId,
      },
      if (call != null) ...{
        'toolCallId': call.id,
        'toolName': call.name,
        'toolStatus': call.status.name,
      },
    });
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onDown,
    onPointerUp: _onUp,
    onPointerCancel: _onCancel,
    child: widget.child,
  );
}
