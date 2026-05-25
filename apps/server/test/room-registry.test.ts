import { describe, expect, it } from 'vitest';
import { WebSocket } from 'ws';
import { RoomRegistry } from '../src/rooms/room-registry.js';

function peerSocket() {
  return {} as WebSocket;
}

describe('RoomRegistry', () => {
  it('allows two peers in a room and rejects the third', () => {
    const registry = new RoomRegistry();

    const first = registry.join(
      { type: 'join', roomId: '123456', peerId: 'peer-a', role: 'host' },
      peerSocket(),
    );
    const second = registry.join(
      { type: 'join', roomId: '123456', peerId: 'peer-b', role: 'controller' },
      peerSocket(),
    );
    const third = registry.join(
      { type: 'join', roomId: '123456', peerId: 'peer-c', role: 'controller' },
      peerSocket(),
    );

    expect(first.ok).toBe(true);
    expect(second.ok).toBe(true);
    expect(third.ok).toBe(false);
  });

  it('replaces the same peer id when reconnecting', () => {
    const registry = new RoomRegistry();
    const firstSocket = peerSocket();
    const secondSocket = peerSocket();

    registry.join({ type: 'join', roomId: 'ABC123', peerId: 'peer-a', role: 'host' }, firstSocket);
    const replaced = registry.join(
      { type: 'join', roomId: 'ABC123', peerId: 'peer-a', role: 'controller' },
      secondSocket,
    );

    expect(replaced.ok).toBe(true);
    expect(replaced.ok && replaced.replaced).toBe(true);
    expect(registry.getBySocket(firstSocket)).toBeUndefined();
    expect(registry.getBySocket(secondSocket)?.role).toBe('controller');
  });
});
