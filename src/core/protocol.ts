import { hexOf, randomBytes, textOf, utf8, type Sealed } from './crypto';

// Enveloppe relayée telle quelle par le mesh. Le contenu chiffré est dans `p` ;
// l'en-tête ne transporte que le routage (destinataire, TTL, identifiant), jamais le texte.
export const DEFAULT_TTL = 5;
export const OUTBOX_LIFETIME_MS = 2 * 60 * 60 * 1000;
export const MAX_PAYLOAD_BYTES = 2048;

export type EnvelopeKind = 'msg' | 'ack';

export interface Envelope {
  t: EnvelopeKind;
  id: string;
  from: string;
  to: string;
  ttl: number;
  ts: number;
  p?: Sealed;
  ack?: string;
}

export const newId = (): string => hexOf(randomBytes(8));

export const aadFor = (env: Envelope): Uint8Array =>
  utf8(`bluechat/1|${env.t}|${env.id}|${env.from}|${env.to}|${env.ts}`);

export interface Payload {
  v: 1;
  k: 'text';
  body: string;
}

export function encodePayload(body: string): Uint8Array {
  const payload: Payload = { v: 1, k: 'text', body };
  return utf8(JSON.stringify(payload));
}

export function decodePayload(bytes: Uint8Array): Payload | null {
  try {
    const parsed: unknown = JSON.parse(textOf(bytes));
    if (!parsed || typeof parsed !== 'object') return null;
    const payload = parsed as Partial<Payload>;
    if (payload.v !== 1 || payload.k !== 'text' || typeof payload.body !== 'string') return null;
    return { v: 1, k: 'text', body: payload.body };
  } catch {
    return null;
  }
}

const isPeerId = (value: unknown): value is string =>
  typeof value === 'string' && /^[0-9a-f]{16}$/.test(value);

export function isEnvelope(value: unknown): value is Envelope {
  if (!value || typeof value !== 'object') return false;
  const env = value as Record<string, unknown>;
  if (env.t !== 'msg' && env.t !== 'ack') return false;
  if (!isPeerId(env.from) || !isPeerId(env.to)) return false;
  if (typeof env.id !== 'string' || !/^[0-9a-f]{16}$/.test(env.id)) return false;
  if (env.from === env.to) return false;
  if (typeof env.ttl !== 'number' || !Number.isInteger(env.ttl) || env.ttl < 1 || env.ttl > 16) return false;
  if (typeof env.ts !== 'number' || !Number.isFinite(env.ts)) return false;
  if (env.t === 'msg' && !env.p) return false;
  if (env.t === 'ack' && typeof env.ack !== 'string') return false;
  return true;
}
