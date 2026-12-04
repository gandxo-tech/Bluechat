import { hexOf, randomBytes, textOf, utf8 } from './crypto.js';

// Enveloppe relayée telle quelle par le mesh. Le contenu chiffré est dans `p` ;
// l'en-tête ne transporte que le routage (destinataire, TTL, identifiant), jamais le texte.
export const DEFAULT_TTL = 5;
export const OUTBOX_LIFETIME_MS = 2 * 60 * 60 * 1000;
export const MAX_PAYLOAD_BYTES = 2048;

export const newId = () => hexOf(randomBytes(8));

export const aadFor = (env) =>
  utf8(`bluechat/1|${env.t}|${env.id}|${env.from}|${env.to}|${env.ts}`);

export function encodePayload(body) {
  return utf8(JSON.stringify({ v: 1, k: 'text', body }));
}

export function decodePayload(bytes) {
  try {
    const parsed = JSON.parse(textOf(bytes));
    if (!parsed || typeof parsed !== 'object') return null;
    if (parsed.v !== 1 || parsed.k !== 'text' || typeof parsed.body !== 'string') return null;
    return { v: 1, k: 'text', body: parsed.body };
  } catch {
    return null;
  }
}

const isPeerId = (value) => typeof value === 'string' && /^[0-9a-f]{16}$/.test(value);

export function isEnvelope(value) {
  if (!value || typeof value !== 'object') return false;
  if (value.t !== 'msg' && value.t !== 'ack') return false;
  if (!isPeerId(value.from) || !isPeerId(value.to)) return false;
  if (typeof value.id !== 'string' || !/^[0-9a-f]{16}$/.test(value.id)) return false;
  if (value.from === value.to) return false;
  if (typeof value.ttl !== 'number' || !Number.isInteger(value.ttl) || value.ttl < 1 || value.ttl > 16) return false;
  if (typeof value.ts !== 'number' || !Number.isFinite(value.ts)) return false;
  if (value.t === 'msg' && !value.p) return false;
  if (value.t === 'ack' && typeof value.ack !== 'string') return false;
  return true;
}
