enum ClientRole {
  host,
  controller;

  String get wireName => switch (this) {
    ClientRole.host => 'host',
    ClientRole.controller => 'controller',
  };

  static ClientRole fromWireName(String value) {
    return value == 'controller' ? ClientRole.controller : ClientRole.host;
  }
}

enum SessionPhase {
  offline,
  connectingServer,
  waitingForPeer,
  negotiating,
  connected,
  failed,
}

class PeerSummary {
  const PeerSummary({
    required this.peerId,
    required this.role,
    this.displayName,
    this.homeRoomId,
  });

  final String peerId;
  final ClientRole role;
  final String? displayName;
  final String? homeRoomId;

  factory PeerSummary.fromJson(Map<String, dynamic> json) {
    return PeerSummary(
      peerId: json['peerId'] as String,
      role: ClientRole.fromWireName(json['role'] as String),
      displayName: json['displayName'] as String?,
      homeRoomId: json['homeRoomId'] as String?,
    );
  }
}

class SignalingEvent {
  const SignalingEvent(this.type, this.payload);

  final String type;
  final Map<String, dynamic> payload;
}
