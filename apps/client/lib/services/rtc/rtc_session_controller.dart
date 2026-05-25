import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../capture/screen_capture_service.dart';

typedef IceCandidateCallback = void Function(Map<String, dynamic> candidate);
typedef RemoteStreamCallback = void Function(MediaStream stream);
typedef ControlMessageCallback = void Function(Map<String, dynamic> message);
typedef PeerStateCallback = void Function(RTCPeerConnectionState state);

class RtcSessionController {
  RtcSessionController({ScreenCaptureService? screenCapture})
    : _screenCapture = screenCapture ?? WebRtcScreenCaptureService();

  final ScreenCaptureService _screenCapture;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  RTCDataChannel? _reliableChannel;
  RTCDataChannel? _fastChannel;
  bool _remoteDescriptionSet = false;
  final List<Map<String, dynamic>> _pendingCandidates = [];

  IceCandidateCallback? onIceCandidate;
  RemoteStreamCallback? onRemoteStream;
  ControlMessageCallback? onControlMessage;
  PeerStateCallback? onPeerState;

  static const Map<String, dynamic> _configuration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  Future<void> startAsHost() async {
    await _createPeerConnection();
    _localStream = await _screenCapture.capturePrimaryScreen();

    for (final track in _localStream!.getVideoTracks()) {
      await _peerConnection!.addTransceiver(
        track: track,
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(
          direction: TransceiverDirection.SendOnly,
          streams: [_localStream!],
          sendEncodings: [
            RTCRtpEncoding(
              maxBitrate: 2 * 1000 * 1000,
              maxFramerate: 30,
              scaleResolutionDownBy: 2,
            ),
          ],
        ),
      );
    }

    _reliableChannel = await _peerConnection!.createDataChannel(
      'control-reliable',
      RTCDataChannelInit()
        ..ordered = true
        ..id = 1,
    );
    _wireDataChannel(_reliableChannel!);

    _fastChannel = await _peerConnection!.createDataChannel(
      'control-fast',
      RTCDataChannelInit()
        ..ordered = false
        ..maxRetransmits = 1
        ..id = 2,
    );
    _wireDataChannel(_fastChannel!);
  }

  Future<void> startAsController() async {
    await _createPeerConnection();
    _peerConnection!.onDataChannel = (channel) {
      if (channel.label == 'control-fast') {
        _fastChannel = channel;
      } else {
        _reliableChannel = channel;
      }
      _wireDataChannel(channel);
    };
  }

  Future<String> createOffer() async {
    final offer = await _peerConnection!.createOffer({});
    await _peerConnection!.setLocalDescription(offer);
    return offer.sdp ?? '';
  }

  Future<String> handleOffer(String sdp) async {
    await _peerConnection!.setRemoteDescription(
      RTCSessionDescription(sdp, 'offer'),
    );
    _remoteDescriptionSet = true;
    await _flushPendingCandidates();
    final answer = await _peerConnection!.createAnswer({});
    await _peerConnection!.setLocalDescription(answer);
    return answer.sdp ?? '';
  }

  Future<void> handleAnswer(String sdp) async {
    await _peerConnection!.setRemoteDescription(
      RTCSessionDescription(sdp, 'answer'),
    );
    _remoteDescriptionSet = true;
    await _flushPendingCandidates();
  }

  Future<void> addIceCandidate(Map<String, dynamic> data) async {
    if (_peerConnection == null || !_remoteDescriptionSet) {
      _pendingCandidates.add(data);
      return;
    }
    await _addIceCandidateNow(data);
  }

  Future<void> sendControl(
    Map<String, dynamic> message, {
    bool reliable = true,
  }) async {
    final channel = reliable ? _reliableChannel : _fastChannel;
    if (channel?.state != RTCDataChannelState.RTCDataChannelOpen) return;
    await channel!.send(
      RTCDataChannelMessage(
        jsonEncode({...message, 'ts': DateTime.now().millisecondsSinceEpoch}),
      ),
    );
  }

  Future<void> dispose() async {
    await _reliableChannel?.close();
    await _fastChannel?.close();
    for (final track in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _localStream?.dispose();
    await _peerConnection?.close();
    _peerConnection = null;
    _localStream = null;
    _reliableChannel = null;
    _fastChannel = null;
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
  }

  Future<void> _createPeerConnection() async {
    await dispose();
    _peerConnection = await createPeerConnection(_configuration);

    _peerConnection!.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      onIceCandidate?.call({
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    _peerConnection!.onTrack = (event) {
      if (event.streams.isEmpty) return;
      onRemoteStream?.call(event.streams.first);
    };

    _peerConnection!.onConnectionState = (state) {
      debugPrint('[rtc] connection state: $state');
      onPeerState?.call(state);
    };
  }

  void _wireDataChannel(RTCDataChannel channel) {
    channel.onDataChannelState = (state) {
      debugPrint('[rtc] data channel ${channel.label}: $state');
    };
    channel.onMessage = (message) {
      if (message.isBinary) return;
      try {
        onControlMessage?.call(
          jsonDecode(message.text) as Map<String, dynamic>,
        );
      } catch (error) {
        debugPrint('[rtc] invalid control message: $error');
      }
    };
  }

  Future<void> _flushPendingCandidates() async {
    final pending = List<Map<String, dynamic>>.from(_pendingCandidates);
    _pendingCandidates.clear();
    for (final candidate in pending) {
      await _addIceCandidateNow(candidate);
    }
  }

  Future<void> _addIceCandidateNow(Map<String, dynamic> data) async {
    final candidate = data['candidate'] as String?;
    if (candidate == null || candidate.isEmpty) return;
    await _peerConnection!.addCandidate(
      RTCIceCandidate(
        candidate,
        data['sdpMid'] as String?,
        data['sdpMLineIndex'] as int?,
      ),
    );
  }
}
