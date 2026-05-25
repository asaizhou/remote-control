import { z } from 'zod';

export const roleSchema = z.enum(['host', 'controller']);

export type PeerRole = z.infer<typeof roleSchema>;

const baseClientMessageSchema = z.object({
  roomId: z.string().regex(/^[0-9A-Z]{6}$/),
  peerId: z.string().min(6).max(64),
});

export const joinMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('join'),
  role: roleSchema,
  displayName: z.string().max(80).optional(),
  homeRoomId: z.string().regex(/^[0-9A-Z]{6}$/).optional(),
});

export const offerMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('offer'),
  sdp: z.string().min(1),
});

export const answerMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('answer'),
  sdp: z.string().min(1),
});

export const iceCandidateMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('ice-candidate'),
  candidate: z.string().nullable(),
  sdpMid: z.string().nullable().optional(),
  sdpMLineIndex: z.number().int().nullable().optional(),
});

export const heartbeatMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('heartbeat'),
  timestamp: z.number().int().optional(),
});

export const roleSwitchRequestMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('role-switch-request'),
});

export const roleSwitchAcceptedMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('role-switch-accepted'),
});

export const leaveMessageSchema = baseClientMessageSchema.extend({
  type: z.literal('leave'),
});

export const clientMessageSchema = z.discriminatedUnion('type', [
  joinMessageSchema,
  offerMessageSchema,
  answerMessageSchema,
  iceCandidateMessageSchema,
  heartbeatMessageSchema,
  roleSwitchRequestMessageSchema,
  roleSwitchAcceptedMessageSchema,
  leaveMessageSchema,
]);

export type ClientMessage = z.infer<typeof clientMessageSchema>;
export type JoinMessage = z.infer<typeof joinMessageSchema>;

export type ServerMessage =
  | {
      type: 'joined';
      roomId: string;
      peerId: string;
      role: PeerRole;
      peers: Array<{ peerId: string; role: PeerRole; displayName?: string; homeRoomId?: string }>;
    }
  | {
      type: 'peer-joined';
      roomId: string;
      peerId: string;
      role: PeerRole;
      displayName?: string;
      homeRoomId?: string;
    }
  | {
      type: 'peer-left';
      roomId: string;
      peerId: string;
    }
  | {
      type: 'offer' | 'answer';
      roomId: string;
      peerId: string;
      sdp: string;
    }
  | {
      type: 'ice-candidate';
      roomId: string;
      peerId: string;
      candidate: string | null;
      sdpMid?: string | null;
      sdpMLineIndex?: number | null;
    }
  | {
      type: 'role-switch-request' | 'role-switch-accepted';
      roomId: string;
      peerId: string;
    }
  | {
      type: 'heartbeat';
      roomId: string;
      peerId: string;
      timestamp: number;
    }
  | {
      type: 'error';
      code: string;
      message: string;
    };

export function parseClientMessage(raw: string): ClientMessage {
  const json = JSON.parse(raw) as unknown;
  return clientMessageSchema.parse(json);
}

export function serializeServerMessage(message: ServerMessage): string {
  return JSON.stringify(message);
}
