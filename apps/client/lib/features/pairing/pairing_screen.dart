import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/id_factory.dart';
import '../../core/session_models.dart';
import '../../services/input/input_controller.dart';
import '../../services/rtc/rtc_session_controller.dart';
import '../../services/signaling/signaling_client.dart';
import '../session/session_screen.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final IdFactory _idFactory = IdFactory();
  final TextEditingController _serverUrlController = TextEditingController(
    text: 'ws://127.0.0.1:8787/ws',
  );
  final TextEditingController _remoteCodeController = TextEditingController();
  final MacosInputController _inputController = MacosInputController();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  late final String _ownRoomId;
  late final String _peerId;
  late final RtcSessionController _rtc;

  SignalingClient? _signaling;
  StreamSubscription<SignalingEvent>? _signalingSubscription;
  Timer? _heartbeatTimer;

  ClientRole _role = ClientRole.host;
  SessionPhase _phase = SessionPhase.offline;
  String _statusText = '尚未连接信令服务';
  String? _remotePeerHomeRoomId;
  bool _rtcStarted = false;

  @override
  void initState() {
    super.initState();
    _ownRoomId = _idFactory.roomCode();
    _peerId = _idFactory.peerId();
    _rtc = RtcSessionController();
    _rtc.onIceCandidate = (candidate) =>
        _signaling?.sendIceCandidate(candidate);
    _rtc.onRemoteStream = (stream) {
      _remoteRenderer.srcObject = stream;
      _setPhase(SessionPhase.connected, '远程画面已连接');
    };
    _rtc.onPeerState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _setPhase(SessionPhase.connected, 'WebRTC peer connection 已连接');
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _setPhase(SessionPhase.failed, 'WebRTC 连接失败，请断开后重试');
      } else {
        _setPhase(SessionPhase.negotiating, 'WebRTC 状态：$state');
      }
    };
    _rtc.onControlMessage = (message) {
      if (_role == ClientRole.host) {
        _inputController.handleControlMessage(message);
      }
    };
    unawaited(_remoteRenderer.initialize());
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    _signalingSubscription?.cancel();
    unawaited(_signaling?.dispose());
    unawaited(_rtc.dispose());
    unawaited(_remoteRenderer.dispose());
    _serverUrlController.dispose();
    _remoteCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showSession =
        _phase == SessionPhase.negotiating || _phase == SessionPhase.connected;
    if (showSession) {
      return SessionScreen(
        role: _role,
        phase: _phase,
        statusText: _statusText,
        remoteRenderer: _remoteRenderer,
        onSendControl: _rtc.sendControl,
        onDisconnect: _disconnect,
        onRoleSwitchRequest: _requestRoleSwitch,
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.near_me_outlined,
                        size: 36,
                        color: Color(0xFF60A5FA),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Remote Control',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _localCodePanel(context)),
                      const SizedBox(width: 20),
                      Expanded(child: _connectPanel(context)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _statusPanel(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _localCodePanel(BuildContext context) {
    return DecoratedBox(
      decoration: _panelDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('本机设备码', style: TextStyle(color: Color(0xFF93C5FD))),
            const SizedBox(height: 12),
            SelectableText(
              _ownRoomId,
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                letterSpacing: 4,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _serverUrlController,
              decoration: const InputDecoration(
                labelText: '信令服务',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _phase == SessionPhase.connectingServer
                  ? null
                  : _startHost,
              icon: const Icon(Icons.desktop_windows_outlined),
              label: const Text('上线等待控制'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _connectPanel(BuildContext context) {
    return DecoratedBox(
      decoration: _panelDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('控制远程设备', style: TextStyle(color: Color(0xFF93C5FD))),
            const SizedBox(height: 12),
            TextField(
              controller: _remoteCodeController,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '输入对方 6 位设备码',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _phase == SessionPhase.connectingServer
                  ? null
                  : _connectRemote,
              icon: const Icon(Icons.near_me_outlined),
              label: const Text('连接并控制'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _disconnect,
              icon: const Icon(Icons.link_off),
              label: const Text('断开当前连接'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusPanel(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              _phase == SessionPhase.failed
                  ? Icons.error_outline
                  : Icons.info_outline,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(_statusText)),
          ],
        ),
      ),
    );
  }

  BoxDecoration _panelDecoration() {
    return BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0xFF1E293B)),
    );
  }

  Future<void> _startHost() async {
    await _connectAs(ClientRole.host, _ownRoomId);
  }

  Future<void> _connectRemote() async {
    final remoteRoom = _remoteCodeController.text.trim().toUpperCase();
    if (!RegExp(r'^[0-9A-Z]{6}$').hasMatch(remoteRoom)) {
      _setPhase(SessionPhase.failed, '请输入有效的 6 位设备码');
      return;
    }
    await _connectAs(ClientRole.controller, remoteRoom);
  }

  Future<void> _connectAs(ClientRole role, String roomId) async {
    await _resetTransport();
    _role = role;
    _rtcStarted = false;
    _setPhase(
      SessionPhase.connectingServer,
      '正在连接信令服务 ${_serverUrlController.text}',
    );

    final signaling = SignalingClient(
      serverUrl: _serverUrlController.text.trim(),
      roomId: roomId,
      homeRoomId: _ownRoomId,
      peerId: _peerId,
      role: role,
    );
    _signaling = signaling;
    _signalingSubscription = signaling.events.listen(_handleSignalingEvent);
    await signaling.connect();

    _heartbeatTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _signaling?.sendHeartbeat();
    });
  }

  Future<void> _handleSignalingEvent(SignalingEvent event) async {
    switch (event.type) {
      case 'joined':
        final peers = (event.payload['peers'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>()
            .map(PeerSummary.fromJson)
            .toList();
        if (peers.isNotEmpty) {
          _remotePeerHomeRoomId = peers.first.homeRoomId;
        }
        _setPhase(
          SessionPhase.waitingForPeer,
          _role == ClientRole.host
              ? '已上线，等待控制端连接'
              : '已加入远程房间，等待 Host 发起 WebRTC',
        );
        if (_role == ClientRole.host && peers.isNotEmpty) {
          await _startHostOffer();
        }
        return;
      case 'peer-joined':
        final peer = PeerSummary.fromJson(event.payload);
        _remotePeerHomeRoomId = peer.homeRoomId;
        if (_role == ClientRole.host) {
          await _startHostOffer();
        }
        return;
      case 'offer':
        if (_role != ClientRole.controller) return;
        await _ensureControllerStarted();
        _setPhase(SessionPhase.negotiating, '收到 Offer，正在创建 Answer');
        final answer = await _rtc.handleOffer(event.payload['sdp'] as String);
        _signaling?.sendAnswer(answer);
        return;
      case 'answer':
        if (_role != ClientRole.host) return;
        _setPhase(SessionPhase.negotiating, '收到 Answer，正在完成 WebRTC 协商');
        await _rtc.handleAnswer(event.payload['sdp'] as String);
        return;
      case 'ice-candidate':
        await _rtc.addIceCandidate(event.payload);
        return;
      case 'role-switch-request':
        _setPhase(SessionPhase.negotiating, '对端请求反向控制，正在切换角色');
        _signaling?.sendRoleSwitchAccepted();
        final nextRoom = _remotePeerHomeRoomId;
        if (nextRoom != null) {
          Future<void>.delayed(
            const Duration(milliseconds: 300),
            () => _connectAs(ClientRole.controller, nextRoom),
          );
        }
        return;
      case 'role-switch-accepted':
        _setPhase(SessionPhase.negotiating, '对端已接受反向控制，正在切换为 Host');
        Future<void>.delayed(const Duration(milliseconds: 300), _startHost);
        return;
      case 'peer-left':
        _setPhase(SessionPhase.waitingForPeer, '对端已离开，会话结束');
        await _rtc.dispose();
        _rtcStarted = false;
        return;
      case 'error':
        _setPhase(
          SessionPhase.failed,
          event.payload['message'] as String? ?? '信令错误',
        );
        return;
      case 'closed':
        if (_phase != SessionPhase.offline) {
          _setPhase(SessionPhase.offline, '信令连接已关闭');
        }
        return;
    }
  }

  Future<void> _startHostOffer() async {
    if (_rtcStarted) return;
    _rtcStarted = true;
    _setPhase(SessionPhase.negotiating, '控制端已加入，正在采集屏幕并创建 Offer');
    await _rtc.startAsHost();
    final offer = await _rtc.createOffer();
    _signaling?.sendOffer(offer);
  }

  Future<void> _ensureControllerStarted() async {
    if (_rtcStarted) return;
    _rtcStarted = true;
    await _rtc.startAsController();
  }

  void _requestRoleSwitch() {
    if (_remotePeerHomeRoomId == null) {
      _setPhase(_phase, '还没有对端设备信息，暂时不能反向控制');
      return;
    }
    _signaling?.sendRoleSwitchRequest();
    _setPhase(SessionPhase.negotiating, '已发送反向控制请求');
  }

  Future<void> _disconnect() async {
    await _resetTransport();
    _setPhase(SessionPhase.offline, '已断开连接');
  }

  Future<void> _resetTransport() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _signalingSubscription?.cancel();
    _signalingSubscription = null;
    await _signaling?.dispose();
    _signaling = null;
    await _rtc.dispose();
    _remoteRenderer.srcObject = null;
    _remotePeerHomeRoomId = null;
    _rtcStarted = false;
  }

  void _setPhase(SessionPhase phase, String statusText) {
    if (!mounted) return;
    setState(() {
      _phase = phase;
      _statusText = statusText;
    });
  }
}
