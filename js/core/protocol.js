import { hexOf, randomBytes, textOf, utf8 } from './crypto.js?v=11';

// Enveloppe relayée telle quelle par le mesh. Le contenu chiffré est dans `p` ;
// l'en-tête ne transporte que le routage (destinataire, TTL, identifiant), jamais le texte.
export const DEFAULT_TTL = 5;
export const OUTBOX_LIFETIME_MS = 2 * 60 * 60 * 1000;
export const MAX_PAYLOAD_BYTES = 2048;

// `join` est signé mais non chiffré : il ne transporte que des clés publiques,
// ce qui permet d'accueillir un inconnu dans un salon sans le connaître d'avance.
export const ENVELOPE_TYPES = ['msg', 'ack', 'join'];
export const PAYLOAD_KINDS = ['text', 'ack', 'media', 'media-chunk', 'room', 'join', 'delete', 'read'];

export const newId = () => hexOf(randomBytes(8));

export const aadFor = (env) =>
  utf8(`bluechat/1|${env.t}|${env.id}|${env.from}|${env.to}|${env.ts}`);

export const aadForJoin = (env) =>
  utf8(
    `bluechat/1|join|${env.id}|${env.from}|${env.to}|${env.ts}|${env.keys?.dh ?? ''}|${env.keys?.sign ?? ''}`,
  );

export function encodePayload(payload) {
  return utf8(JSON.stringify({ v: 1, ...payload }));
}

export function decodePayload(bytes) {
  try {
    const parsed = JSON.parse(textOf(bytes));
    if (!parsed || typeof parsed !== 'object' || parsed.v !== 1) return null;
    if (!PAYLOAD_KINDS.includes(parsed.k)) return null;
    return parsed;
  } catch {
    return null;
  }
}

const isPeerId = (value) => typeof value === 'string' && /^[0-9a-f]{16}$/.test(value);

export function isEnvelope(value) {
  if (!value || typeof value !== 'object') return false;
  if (!ENVELOPE_TYPES.includes(value.t)) return false;
  if (!isPeerId(value.from) || !isPeerId(value.to)) return false;
  if (typeof value.id !== 'string' || !/^[0-9a-f]{16}$/.test(value.id)) return false;
  if (value.from === value.to) return false;
  if (typeof value.ttl !== 'number' || !Number.isInteger(value.ttl) || value.ttl < 1 || value.ttl > 16) return false;
  if (typeof value.ts !== 'number' || !Number.isFinite(value.ts)) return false;
  if (value.t === 'msg' && !value.p) return false;
  if (value.t === 'ack' && typeof value.ack !== 'string') return false;
  if (value.t === 'join') {
    if (!value.p) return false;
    if (typeof value.sig !== 'string') return false;
    if (!value.keys || typeof value.keys.dh !== 'string' || typeof value.keys.sign !== 'string') return false;
  }
  return true;
}
