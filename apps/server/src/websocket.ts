import type { Server as HttpServer } from 'node:http';
import { WebSocket, WebSocketServer } from 'ws';
import { ZodError } from 'zod';
import { logger } from './observability/logger.js';
import {
  type ClientMessage,
  type ServerMessage,
  parseClientMessage,
  serializeServerMessage,
} from './protocol/messages.js';
import { RoomRegistry } from './rooms/room-registry.js';

const HEARTBEAT_INTERVAL_MS = 10_000;
const PEER_IDLE_TIMEOUT_MS = 35_000;

export type SignalingServer = {
  wss: WebSocketServer;
  rooms: RoomRegistry;
  close: () => Promise<void>;
};

export function createSignalingServer(server: HttpServer): SignalingServer {
  const rooms = new RoomRegistry();
  const wss = new WebSocketServer({ server, path: '/ws' });

  wss.on('connection', (socket) => {
    logger.info('websocket connected');

    socket.on('message', (data) => {
      try {
        const message = parseClientMessage(data.toString());
        handleMessage(rooms, socket, message);
      } catch (error) {
        handleParseError(socket, error);
      }
    });

    socket.on('close', () => {
      const leftPeer = rooms.leave(socket);
      if (leftPeer) {
        broadcastToRoom(rooms, leftPeer.roomId, {
          type: 'peer-left',
          roomId: leftPeer.roomId,
          peerId: leftPeer.peerId,
        });
      }
    });

    socket.on('error', (error) => {
      logger.warn({ error }, 'websocket error');
    });
  });

  const heartbeatTimer = setInterval(() => {
    const stalePeers = rooms.removeStalePeers(PEER_IDLE_TIMEOUT_MS);
    for (const peer of stalePeers) {
      closeSocket(peer.socket, 4004, 'Heartbeat timeout');
      broadcastToRoom(rooms, peer.roomId, {
        type: 'peer-left',
        roomId: peer.roomId,
        peerId: peer.peerId,
      });
    }
  }, HEARTBEAT_INTERVAL_MS);

  return {
    wss,
    rooms,
    close: async () => {
      clearInterval(heartbeatTimer);
      await new Promise<void>((resolve, reject) => {
        wss.close((error) => (error ? reject(error) : resolve()));
      });
    },
  };
}

function handleMessage(rooms: RoomRegistry, socket: WebSocket, message: ClientMessage) {
  if (message.type === 'join') {
    const result = rooms.join(message, socket);
    if (!result.ok) {
      send(socket, {
        type: 'error',
        code: 'room_full',
        message: 'Room already has two peers.',
      });
      closeSocket(socket, 4002, 'Room full');
      return;
    }

    const peers = result.room.peers.filter((peer) => peer.peerId !== message.peerId);
    send(socket, {
      type: 'joined',
      roomId: message.roomId,
      peerId: message.peerId,
      role: message.role,
      peers,
    });

    if (!result.replaced) {
      relayToOthers(rooms, message.roomId, message.peerId, {
        type: 'peer-joined',
        roomId: message.roomId,
        peerId: message.peerId,
        role: message.role,
        displayName: message.displayName,
        homeRoomId: message.homeRoomId,
      });
    }

    logger.info({ roomId: message.roomId, peerId: message.peerId, role: message.role }, 'peer joined');
    return;
  }

  const peer = rooms.touch(socket);
  if (!peer || peer.roomId !== message.roomId || peer.peerId !== message.peerId) {
    send(socket, {
      type: 'error',
      code: 'not_joined',
      message: 'Join a room before sending signaling messages.',
    });
    return;
  }

  if (message.type === 'heartbeat') {
    send(socket, {
      type: 'heartbeat',
      roomId: message.roomId,
      peerId: message.peerId,
      timestamp: Date.now(),
    });
    return;
  }

  if (message.type === 'leave') {
    handleLeave(rooms, socket);
    return;
  }

  relayToOthers(rooms, message.roomId, message.peerId, {
    ...message,
    peerId: message.peerId,
  });
}

function handleLeave(rooms: RoomRegistry, socket: WebSocket) {
  const leftPeer = rooms.leave(socket);
  if (!leftPeer) return;
  broadcastToRoom(rooms, leftPeer.roomId, {
    type: 'peer-left',
    roomId: leftPeer.roomId,
    peerId: leftPeer.peerId,
  });
  closeSocket(socket, 1000, 'Peer left');
}

function handleParseError(socket: WebSocket, error: unknown) {
  logger.warn({ error }, 'invalid signaling message');
  send(socket, {
    type: 'error',
    code: 'invalid_message',
    message: error instanceof ZodError ? 'Message schema validation failed.' : 'Invalid JSON payload.',
  });
}

function relayToOthers(rooms: RoomRegistry, roomId: string, peerId: string, message: ServerMessage) {
  for (const peer of rooms.getOtherPeers(roomId, peerId)) {
    send(peer.socket, message);
  }
}

function broadcastToRoom(rooms: RoomRegistry, roomId: string, message: ServerMessage) {
  for (const peer of rooms.getPeers(roomId)) {
    send(peer.socket, message);
  }
}

function send(socket: WebSocket, message: ServerMessage) {
  if (socket.readyState !== WebSocket.OPEN) return;
  socket.send(serializeServerMessage(message));
}

function closeSocket(socket: WebSocket, code: number, reason: string) {
  if (socket.readyState === WebSocket.CLOSING || socket.readyState === WebSocket.CLOSED) return;
  socket.close(code, reason);
}
