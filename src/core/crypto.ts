// Identité : Ed25519 (signature) + X25519 (échange de clés). Clés privées non exportables en mémoire.
// Message : clé éphémère X25519 + HKDF-SHA256 -> AES-256-GCM, le tout signé en Ed25519.
// Chaque message a sa propre clé : les messages passés restent illisibles si une clé fuite.

const encoder = new TextEncoder();
const decoder = new TextDecoder();

const X25519 = { name: 'X25519' } as Algorithm;
const ED25519 = { name: 'Ed25519' } as Algorithm;

const PREFIX = 'bluechat/v1/msg';

const toArrayBuffer = (bytes: Uint8Array): ArrayBuffer => {
  const copy = new Uint8Array(bytes.length);
  copy.set(bytes);
  return copy.buffer;
};

export const utf8 = (value: string): Uint8Array => encoder.encode(value);
export const textOf = (bytes: Uint8Array | ArrayBuffer): string => decoder.decode(bytes);
export const randomBytes = (length: number): Uint8Array => crypto.getRandomValues(new Uint8Array(length));

export function b64u(bytes: Uint8Array | ArrayBuffer): string {
  const view = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let binary = '';
  for (const byte of view) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function fromB64u(value: string): Uint8Array {
  const normalized = value.replace(/-/g, '+').replace(/_/g, '/');
  const binary = atob(normalized + '='.repeat((4 - (normalized.length % 4)) % 4));
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) out[i] = binary.charCodeAt(i);
  return out;
}

export const hexOf = (bytes: Uint8Array): string =>
  Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');

export function concatBytes(...parts: Uint8Array[]): Uint8Array {
  const total = parts.reduce((sum, part) => sum + part.length, 0);
  const out = new Uint8Array(total);
  let offset = 0;
  for (const part of parts) {
    out.set(part, offset);
    offset += part.length;
  }
  return out;
}

export async function sha256(bytes: Uint8Array): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest('SHA-256', toArrayBuffer(bytes)));
}

async function lockX25519(key: CryptoKey): Promise<CryptoKey> {
  const pkcs8 = await crypto.subtle.exportKey('pkcs8', key);
  return crypto.subtle.importKey('pkcs8', pkcs8, X25519, false, ['deriveBits']);
}

async function lockEd25519(key: CryptoKey): Promise<CryptoKey> {
  const pkcs8 = await crypto.subtle.exportKey('pkcs8', key);
  return crypto.subtle.importKey('pkcs8', pkcs8, ED25519, false, ['sign']);
}

export interface Identity {
  peerId: string;
  dhPriv: CryptoKey;
  dhPub: Uint8Array;
  signPriv: CryptoKey;
  signPub: Uint8Array;
}

export async function peerIdFromDhPub(dhPub: Uint8Array): Promise<string> {
  const digest = await sha256(dhPub);
  return hexOf(digest.slice(0, 8));
}

export async function createIdentity(): Promise<Identity> {
  const dh = (await crypto.subtle.generateKey(X25519, true, ['deriveBits'])) as CryptoKeyPair;
  const signing = (await crypto.subtle.generateKey(ED25519, true, ['sign', 'verify'])) as CryptoKeyPair;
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

export interface Sealed {
  v: 1;
  eph: string;
  iv: string;
  ct: string;
  sig: string;
}

async function messageKey(ikm: Uint8Array, salt: Uint8Array): Promise<CryptoKey> {
  const base = await crypto.subtle.importKey('raw', toArrayBuffer(ikm), 'HKDF', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: toArrayBuffer(salt), info: toArrayBuffer(utf8(PREFIX)) },
    base,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
}

async function diffieHellman(privateKey: CryptoKey, publicKey: CryptoKey): Promise<Uint8Array> {
  const bits = await crypto.subtle.deriveBits(
    { name: 'X25519', public: publicKey } as Algorithm,
    privateKey,
    256,
  );
  return new Uint8Array(bits);
}

export async function seal(args: {
  dhPriv: CryptoKey;
  signPriv: CryptoKey;
  recipientDhPub: Uint8Array;
  aad: Uint8Array;
  plaintext: Uint8Array;
}): Promise<Sealed> {
  const ephemeral = (await crypto.subtle.generateKey(X25519, true, ['deriveBits'])) as CryptoKeyPair;
  const ephPub = new Uint8Array(await crypto.subtle.exportKey('raw', ephemeral.publicKey));
  const recipient = await crypto.subtle.importKey('raw', toArrayBuffer(args.recipientDhPub), X25519, false, []);

  const ikm = concatBytes(
    await diffieHellman(ephemeral.privateKey, recipient),
    await diffieHellman(args.dhPriv, recipient),
  );
  const salt = await sha256(concatBytes(ephPub, args.recipientDhPub));
  const key = await messageKey(ikm, salt);
  const iv = randomBytes(12);

  const ct = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: 'AES-GCM', iv: toArrayBuffer(iv), additionalData: toArrayBuffer(args.aad) },
      key,
      toArrayBuffer(args.plaintext),
    ),
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign(ED25519, args.signPriv, toArrayBuffer(concatBytes(args.aad, ct))),
  );

  return { v: 1, eph: b64u(ephPub), iv: b64u(iv), ct: b64u(ct), sig: b64u(sig) };
}

export async function open(args: {
  dhPriv: CryptoKey;
  senderDhPub: Uint8Array;
  senderSignPub: Uint8Array;
  aad: Uint8Array;
  sealed: Sealed;
}): Promise<Uint8Array> {
  const ephPub = fromB64u(args.sealed.eph);
  const ct = fromB64u(args.sealed.ct);
  const sig = fromB64u(args.sealed.sig);

  const verifier = await crypto.subtle.importKey(
    'raw',
    toArrayBuffer(args.senderSignPub),
    ED25519,
    false,
    ['verify'],
  );
  const genuine = await crypto.subtle.verify(
    ED25519,
    verifier,
    toArrayBuffer(sig),
    toArrayBuffer(concatBytes(args.aad, ct)),
  );
  if (!genuine) throw new Error('signature invalide : expéditeur non authentifié');

  const ephemeral = await crypto.subtle.importKey('raw', toArrayBuffer(ephPub), X25519, false, []);
  const sender = await crypto.subtle.importKey('raw', toArrayBuffer(args.senderDhPub), X25519, false, []);

  const ikm = concatBytes(
    await diffieHellman(args.dhPriv, ephemeral),
    await diffieHellman(args.dhPriv, sender),
  );
  const salt = await sha256(concatBytes(ephPub, args.senderDhPub));
  const key = await messageKey(ikm, salt);

  return new Uint8Array(
    await crypto.subtle.decrypt(
      {
        name: 'AES-GCM',
        iv: toArrayBuffer(fromB64u(args.sealed.iv)),
        additionalData: toArrayBuffer(args.aad),
      },
      key,
      toArrayBuffer(ct),
    ),
  );
}
