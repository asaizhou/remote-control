import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/session_models.dart';

class SignalingClient {
  SignalingClient({
    required this.serverUrl,
    required this.roomId,
    required this.homeRoomId,
    required this.peerId,
    required this.role,
  });

  final String serverUrl;
  final String roomId;
  final String homeRoomId;
  final String peerId;
  final ClientRole role;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  final StreamController<SignalingEvent> _events = StreamController.broadcast();

  Stream<SignalingEvent> get events => _events.stream;

  Future<void> connect() async {
    final uri = Uri.parse(serverUrl);
    _channel = WebSocketChannel.connect(uri);
    await _channel!.ready;
    _subscription = _channel!.stream.listen(
      _handleRawMessage,
      onError: (Object error) {
        _events.add(
          SignalingEvent('error', {
            'code': 'socket_error',
            'message': error.toString(),
          }),
        );
      },
      onDone: () {
        _events.add(const SignalingEvent('closed', {}));
      },
    );
    send({
      'type': 'join',
      'roomId': roomId,
      'homeRoomId': homeRoomId,
      'peerId': peerId,
      'role': role.wireName,
      'displayName': 'Flutter macOS',
    });
  }

  void send(Map<String, dynamic> message) {
    final channel = _channel;
    if (channel == null) return;
    channel.sink.add(
      jsonEncode({'roomId': roomId, 'peerId': peerId, ...message}),
    );
  }

  void sendOffer(String sdp) {
    send({'type': 'offer', 'sdp': sdp});
  }

  void sendAnswer(String sdp) {
    send({'type': 'answer', 'sdp': sdp});
  }

  void sendIceCandidate(Map<String, dynamic> candidate) {
    send({
      'type': 'ice-candidate',
      'candidate': candidate['candidate'],
      'sdpMid': candidate['sdpMid'],
      'sdpMLineIndex': candidate['sdpMLineIndex'],
    });
  }

  void sendRoleSwitchRequest() {
    send({'type': 'role-switch-request'});
  }

  void sendRoleSwitchAccepted() {
    send({'type': 'role-switch-accepted'});
  }

  void sendHeartbeat() {
    send({
      'type': 'heartbeat',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
    await _events.close();
  }

  void _handleRawMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw as String) as Map<String, dynamic>;
      _events.add(SignalingEvent(decoded['type'] as String, decoded));
    } catch (error) {
      _events.add(
        SignalingEvent('error', {
          'code': 'invalid_server_message',
          'message': error.toString(),
        }),
      );
    }
  }
}
