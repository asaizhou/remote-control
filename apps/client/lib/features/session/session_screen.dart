import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/session_models.dart';

typedef SendControl =
    Future<void> Function(Map<String, dynamic> message, {bool reliable});

class SessionScreen extends StatefulWidget {
  const SessionScreen({
    required this.role,
    required this.phase,
    required this.statusText,
    required this.remoteRenderer,
    required this.onSendControl,
    required this.onDisconnect,
    required this.onRoleSwitchRequest,
    super.key,
  });

  final ClientRole role;
  final SessionPhase phase;
  final String statusText;
  final RTCVideoRenderer remoteRenderer;
  final SendControl onSendControl;
  final VoidCallback onDisconnect;
  final VoidCallback onRoleSwitchRequest;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isController = widget.role == ClientRole.controller;
    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: isController ? _handleKeyEvent : null,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _SessionToolbar(
                role: widget.role,
                phase: widget.phase,
                statusText: widget.statusText,
                onDisconnect: widget.onDisconnect,
                onRoleSwitchRequest: widget.onRoleSwitchRequest,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(color: Color(0xFF020617)),
                      child: isController
                          ? _interactiveRemoteView()
                          : _hostWaitingView(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _interactiveRemoteView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewSize = Size(constraints.maxWidth, constraints.maxHeight);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            _focusNode.requestFocus();
            widget.onSendControl({
              'type': 'mouseDown',
              ..._normalizedPoint(event.localPosition, viewSize),
              'button': _buttonName(event.buttons),
            });
          },
          onPointerMove: (event) {
            widget.onSendControl({
              'type': 'mouseMove',
              ..._normalizedPoint(event.localPosition, viewSize),
            }, reliable: false);
          },
          onPointerUp: (event) {
            widget.onSendControl({
              'type': 'mouseUp',
              ..._normalizedPoint(event.localPosition, viewSize),
              'button': _buttonName(event.buttons),
            });
          },
          onPointerSignal: (signal) {
            if (signal is PointerScrollEvent) {
              widget.onSendControl({
                'type': 'mouseScroll',
                'dx': signal.scrollDelta.dx,
                'dy': signal.scrollDelta.dy,
              }, reliable: false);
            }
          },
          child: RTCVideoView(
            widget.remoteRenderer,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
          ),
        );
      },
    );
  }

  Widget _hostWaitingView() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.desktop_windows_outlined,
              size: 64,
              color: Color(0xFF93C5FD),
            ),
            const SizedBox(height: 20),
            Text('正在共享本机屏幕', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(
              '控制端连接后，画面会通过 WebRTC 发送，鼠标和键盘指令会从 DataChannel 回到本机输入层。',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFFCBD5E1)),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, double> _normalizedPoint(Offset localPosition, Size size) {
    final width = size.width <= 0 ? 1.0 : size.width;
    final height = size.height <= 0 ? 1.0 : size.height;
    return {
      'x': (localPosition.dx / width).clamp(0.0, 1.0),
      'y': (localPosition.dy / height).clamp(0.0, 1.0),
    };
  }

  String _buttonName(int buttons) {
    if ((buttons & kSecondaryMouseButton) != 0) return 'right';
    if ((buttons & kMiddleMouseButton) != 0) return 'middle';
    return 'left';
  }

  void _handleKeyEvent(KeyEvent event) {
    final keyCode = _macKeyCode(event.logicalKey);
    if (keyCode == null) return;
    final type = event is KeyDownEvent
        ? 'keyDown'
        : event is KeyUpEvent
        ? 'keyUp'
        : null;
    if (type == null) return;
    widget.onSendControl({
      'type': type,
      'keyCode': keyCode,
      'modifiers': _modifiers(),
    });
  }

  List<String> _modifiers() {
    final keyboard = HardwareKeyboard.instance;
    return [
      if (keyboard.isShiftPressed) 'shift',
      if (keyboard.isControlPressed) 'control',
      if (keyboard.isAltPressed) 'option',
      if (keyboard.isMetaPressed) 'command',
    ];
  }

  int? _macKeyCode(LogicalKeyboardKey key) => _macKeyCodes[key];
}

class _SessionToolbar extends StatelessWidget {
  const _SessionToolbar({
    required this.role,
    required this.phase,
    required this.statusText,
    required this.onDisconnect,
    required this.onRoleSwitchRequest,
  });

  final ClientRole role;
  final SessionPhase phase;
  final String statusText;
  final VoidCallback onDisconnect;
  final VoidCallback onRoleSwitchRequest;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Icon(
            role == ClientRole.controller
                ? Icons.near_me_outlined
                : Icons.desktop_windows_outlined,
          ),
          const SizedBox(width: 10),
          Text(role == ClientRole.controller ? 'Controller' : 'Host'),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF172554),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(_phaseLabel(phase)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              statusText,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFCBD5E1)),
            ),
          ),
          IconButton(
            tooltip: '请求反向控制',
            onPressed: onRoleSwitchRequest,
            icon: const Icon(Icons.swap_horiz),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: onDisconnect,
            icon: const Icon(Icons.call_end),
            label: const Text('断开'),
          ),
        ],
      ),
    );
  }

  String _phaseLabel(SessionPhase phase) => switch (phase) {
    SessionPhase.offline => 'Offline',
    SessionPhase.connectingServer => 'Connecting',
    SessionPhase.waitingForPeer => 'Waiting',
    SessionPhase.negotiating => 'Negotiating',
    SessionPhase.connected => 'Connected',
    SessionPhase.failed => 'Failed',
  };
}

final Map<LogicalKeyboardKey, int> _macKeyCodes = {
  LogicalKeyboardKey.keyA: 0,
  LogicalKeyboardKey.keyS: 1,
  LogicalKeyboardKey.keyD: 2,
  LogicalKeyboardKey.keyF: 3,
  LogicalKeyboardKey.keyH: 4,
  LogicalKeyboardKey.keyG: 5,
  LogicalKeyboardKey.keyZ: 6,
  LogicalKeyboardKey.keyX: 7,
  LogicalKeyboardKey.keyC: 8,
  LogicalKeyboardKey.keyV: 9,
  LogicalKeyboardKey.keyB: 11,
  LogicalKeyboardKey.keyQ: 12,
  LogicalKeyboardKey.keyW: 13,
  LogicalKeyboardKey.keyE: 14,
  LogicalKeyboardKey.keyR: 15,
  LogicalKeyboardKey.keyY: 16,
  LogicalKeyboardKey.keyT: 17,
  LogicalKeyboardKey.digit1: 18,
  LogicalKeyboardKey.digit2: 19,
  LogicalKeyboardKey.digit3: 20,
  LogicalKeyboardKey.digit4: 21,
  LogicalKeyboardKey.digit6: 22,
  LogicalKeyboardKey.digit5: 23,
  LogicalKeyboardKey.equal: 24,
  LogicalKeyboardKey.digit9: 25,
  LogicalKeyboardKey.digit7: 26,
  LogicalKeyboardKey.minus: 27,
  LogicalKeyboardKey.digit8: 28,
  LogicalKeyboardKey.digit0: 29,
  LogicalKeyboardKey.bracketRight: 30,
  LogicalKeyboardKey.keyO: 31,
  LogicalKeyboardKey.keyU: 32,
  LogicalKeyboardKey.bracketLeft: 33,
  LogicalKeyboardKey.keyI: 34,
  LogicalKeyboardKey.keyP: 35,
  LogicalKeyboardKey.enter: 36,
  LogicalKeyboardKey.keyL: 37,
  LogicalKeyboardKey.keyJ: 38,
  LogicalKeyboardKey.quote: 39,
  LogicalKeyboardKey.keyK: 40,
  LogicalKeyboardKey.semicolon: 41,
  LogicalKeyboardKey.backslash: 42,
  LogicalKeyboardKey.comma: 43,
  LogicalKeyboardKey.slash: 44,
  LogicalKeyboardKey.keyN: 45,
  LogicalKeyboardKey.keyM: 46,
  LogicalKeyboardKey.period: 47,
  LogicalKeyboardKey.tab: 48,
  LogicalKeyboardKey.space: 49,
  LogicalKeyboardKey.backspace: 51,
  LogicalKeyboardKey.escape: 53,
  LogicalKeyboardKey.arrowLeft: 123,
  LogicalKeyboardKey.arrowRight: 124,
  LogicalKeyboardKey.arrowDown: 125,
  LogicalKeyboardKey.arrowUp: 126,
};
