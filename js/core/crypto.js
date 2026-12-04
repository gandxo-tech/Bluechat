// Identité : Ed25519 (signature) + X25519 (échange de clés). Clés privées non exportables en mémoire.
// Message : clé éphémère X25519 + HKDF-SHA256 -> AES-256-GCM, le tout signé en Ed25519.
// Chaque message a sa propre clé : les messages passés restent illisibles si une clé fuite.

const encoder = new TextEncoder();
const decoder = new TextDecoder();

const X25519 = { name: 'X25519' };
const ED25519 = { name: 'Ed25519' };
const PREFIX = 'bluechat/v1/msg';

const toArrayBuffer = (bytes) => {
  const copy = new Uint8Array(bytes.length);
  copy.set(bytes);
  return copy.buffer;
};

export const utf8 = (value) => encoder.encode(value);
export const textOf = (bytes) => decoder.decode(bytes);
export const randomBytes = (length) => crypto.getRandomValues(new Uint8Array(length));

export function b64u(bytes) {
  const view = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let binary = '';
  for (const byte of view) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function fromB64u(value) {
  const normalized = value.replace(/-/g, '+').replace(/_/g, '/');
  const binary = atob(normalized + '='.repeat((4 - (normalized.length % 4)) % 4));
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) out[i] = binary.charCodeAt(i);
  return out;
}

export const hexOf = (bytes) =>
  Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');

export function concatBytes(...parts) {
  const total = parts.reduce((sum, part) => sum + part.length, 0);
  const out = new Uint8Array(total);
  let offset = 0;
  for (const part of parts) {
    out.set(part, offset);
    offset += part.length;
  }
  return out;
}

export async function sha256(bytes) {
  return new Uint8Array(await crypto.subtle.digest('SHA-256', toArrayBuffer(bytes)));
}

async function lockX25519(key) {
  const pkcs8 = await crypto.subtle.exportKey('pkcs8', key);
  return crypto.subtle.importKey('pkcs8', pkcs8, X25519, false, ['deriveBits']);
}

async function lockEd25519(key) {
  const pkcs8 = await crypto.subtle.exportKey('pkcs8', key);
  return crypto.subtle.importKey('pkcs8', pkcs8, ED25519, false, ['sign']);
}

export async function peerIdFromDhPub(dhPub) {
  const digest = await sha256(dhPub);
  return hexOf(digest.slice(0, 8));
}

export async function createIdentity() {
  const dh = await crypto.subtle.generateKey(X25519, true, ['deriveBits']);
  const signing = await crypto.subtle.generateKey(ED25519, true, ['sign', 'verify']);
  const dhPub = new Uint8Array(await crypto.subtle.exportKey('raw', dh.publicKey));
  const signPub = new Uint8Array(await crypto.subtle.exportKey('raw', signing.publicKey));

  return {
    peerId: await peerIdFromDhPub(dhPub),
    dhPriv: await lockX25519(dh.privateKey),
    dhPub,
    signPriv: await lockEd25519(signing.privateKey),
    signPub,
  };
}

async function messageKey(ikm, salt) {
  const base = await crypto.subtle.importKey('raw', toArrayBuffer(ikm), 'HKDF', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: toArrayBuffer(salt), info: toArrayBuffer(utf8(PREFIX)) },
    base,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
}

async function diffieHellman(privateKey, publicKey) {
  const bits = await crypto.subtle.deriveBits(
    { name: 'X25519', public: publicKey },
    privateKey,
    256,
  );
  return new Uint8Array(bits);
}

export async function seal({ dhPriv, signPriv, recipientDhPub, aad, plaintext }) {
  const ephemeral = await crypto.subtle.generateKey(X25519, true, ['deriveBits']);
  const ephPub = new Uint8Array(await crypto.subtle.exportKey('raw', ephemeral.publicKey));
  const recipient = await crypto.subtle.importKey('raw', toArrayBuffer(recipientDhPub), X25519, false, []);

  const ikm = concatBytes(
    await diffieHellman(ephemeral.privateKey, recipient),
    await diffieHellman(dhPriv, recipient),
  );
  const salt = await sha256(concatBytes(ephPub, recipientDhPub));
  const key = await messageKey(ikm, salt);
  const iv = randomBytes(12);

  const ct = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: 'AES-GCM', iv: toArrayBuffer(iv), additionalData: toArrayBuffer(aad) },
      key,
      toArrayBuffer(plaintext),
    ),
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign(ED25519, signPriv, toArrayBuffer(concatBytes(aad, ct))),
  );

  return { v: 1, eph: b64u(ephPub), iv: b64u(iv), ct: b64u(ct), sig: b64u(sig) };
}

export async function open({ dhPriv, senderDhPub, senderSignPub, aad, sealed }) {
  const ephPub = fromB64u(sealed.eph);
  const ct = fromB64u(sealed.ct);
  const sig = fromB64u(sealed.sig);

  const verifier = await crypto.subtle.importKey(
    'raw',
    toArrayBuffer(senderSignPub),
    ED25519,
    false,
    ['verify'],
  );
  const genuine = await crypto.subtle.verify(
    ED25519,
    verifier,
    toArrayBuffer(sig),
    toArrayBuffer(concatBytes(aad, ct)),
  );
  if (!genuine) throw new Error('signature invalide : expéditeur non authentifié');

  const ephemeral = await crypto.subtle.importKey('raw', toArrayBuffer(ephPub), X25519, false, []);
  const sender = await crypto.subtle.importKey('raw', toArrayBuffer(senderDhPub), X25519, false, []);

  const ikm = concatBytes(
    await diffieHellman(dhPriv, ephemeral),
    await diffieHellman(dhPriv, sender),
  );
  const salt = await sha256(concatBytes(ephPub, senderDhPub));
  const key = await messageKey(ikm, salt);

  return new Uint8Array(
    await crypto.subtle.decrypt(
      {
        name: 'AES-GCM',
        iv: toArrayBuffer(fromB64u(sealed.iv)),
        additionalData: toArrayBuffer(aad),
      },
      key,
      toArrayBuffer(ct),
    ),
  );
}
