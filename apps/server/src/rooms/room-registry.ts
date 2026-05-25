import type { WebSocket } from 'ws';
import type { JoinMessage, PeerRole } from '../protocol/messages.js';

export type Peer = {
  roomId: string;
  peerId: string;
  role: PeerRole;
  displayName?: string;
  homeRoomId?: string;
  socket: WebSocket;
  joinedAt: number;
  lastSeenAt: number;
};

export type RoomSnapshot = {
  roomId: string;
  peers: Array<Pick<Peer, 'peerId' | 'role' | 'displayName' | 'joinedAt' | 'lastSeenAt'>>;
};

export type JoinResult =
  | { ok: true; peer: Peer; room: RoomSnapshot; replaced: boolean }
  | { ok: false; reason: 'room-full' };

export class RoomRegistry {
  private readonly rooms = new Map<string, Map<string, Peer>>();
  private readonly peerIndex = new Map<WebSocket, Peer>();

  join(message: JoinMessage, socket: WebSocket): JoinResult {
    const existingRoom = this.rooms.get(message.roomId) ?? new Map<string, Peer>();
    const existingPeer = existingRoom.get(message.peerId);

    if (!existingPeer && existingRoom.size >= 2) {
      return { ok: false, reason: 'room-full' };
    }

    const now = Date.now();
    const peer: Peer = {
      roomId: message.roomId,
      peerId: message.peerId,
      role: message.role,
      displayName: message.displayName,
      homeRoomId: message.homeRoomId,
      socket,
      joinedAt: existingPeer?.joinedAt ?? now,
      lastSeenAt: now,
    };

    if (existingPeer) {
      this.peerIndex.delete(existingPeer.socket);
    }

    existingRoom.set(message.peerId, peer);
    this.rooms.set(message.roomId, existingRoom);
    this.peerIndex.set(socket, peer);

    return {
      ok: true,
      peer,
      room: this.snapshot(message.roomId),
      replaced: Boolean(existingPeer),
    };
  }

  leave(socket: WebSocket): Peer | undefined {
    const peer = this.peerIndex.get(socket);
    if (!peer) return undefined;

    const room = this.rooms.get(peer.roomId);
    room?.delete(peer.peerId);
    if (room?.size === 0) {
      this.rooms.delete(peer.roomId);
    }

    this.peerIndex.delete(socket);
    return peer;
  }

  touch(socket: WebSocket): Peer | undefined {
    const peer = this.peerIndex.get(socket);
    if (!peer) return undefined;
    peer.lastSeenAt = Date.now();
    return peer;
  }

  getBySocket(socket: WebSocket): Peer | undefined {
    return this.peerIndex.get(socket);
  }

  getPeers(roomId: string): Peer[] {
    return [...(this.rooms.get(roomId)?.values() ?? [])];
  }

  getOtherPeers(roomId: string, peerId: string): Peer[] {
    return this.getPeers(roomId).filter((peer) => peer.peerId !== peerId);
  }

  snapshot(roomId: string): RoomSnapshot {
    return {
      roomId,
      peers: this.getPeers(roomId).map(({ peerId, role, displayName, homeRoomId, joinedAt, lastSeenAt }) => ({
        peerId,
        role,
        displayName,
        homeRoomId,
        joinedAt,
        lastSeenAt,
      })),
    };
  }

  removeStalePeers(maxIdleMs: number): Peer[] {
    const now = Date.now();
    const stale: Peer[] = [];

    for (const room of this.rooms.values()) {
      for (const peer of room.values()) {
        if (now - peer.lastSeenAt > maxIdleMs) {
          stale.push(peer);
        }
      }
    }

    for (const peer of stale) {
      this.leave(peer.socket);
    }

    return stale;
  }
}
