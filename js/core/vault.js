// Coffre local : un code à 6 chiffres dérive une clé (PBKDF2) qui n'existe
// qu'en mémoire après déverrouillage. Elle protège les clés de fichiers et sert
// de verrou d'affichage : sans elle, l'historique n'est pas déchiffré.
import { b64u, fromB64u, hkdfBytes, textOf, utf8 } from './crypto.js?v=11';
import * as store from './store.js?v=11';

const ITERATIONS = 600000;
const PHRASE_ITERATIONS = 300000;
const VERIFIER = 'bluechat/vault/v1';
const MAX_ATTEMPTS = 5;
const LOCK_MS = 30_000;
const PRF_SALT = utf8('bluechat/passkey/v1');

let sessionSecret = null;
let sessionKey = null;

export const isUnlocked = () => sessionKey !== null;
export const getVaultKey = () => sessionKey;

export function lockNow() {
  sessionSecret = null;
  sessionKey = null;
}

export async function sealWith(key, bytes) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, bytes));
  return { iv: b64u(iv), ct: b64u(ct) };
}

export async function openWith(key, box) {
  const plain = await crypto.subtle.decrypt(
    { name: 'AES-GCM', iv: fromB64u(box.iv) },
    key,
    fromB64u(box.ct),
  );
  return new Uint8Array(plain);
}

async function deriveSecret(secretText, salt, iterations) {
  const base = await crypto.subtle.importKey('raw', utf8(secretText), 'PBKDF2', false, ['deriveBits']);
  const bits = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', salt, iterations, hash: 'SHA-256' },
    base,
    256,
  );
  return new Uint8Array(bits);
}

async function aesFrom(bytes) {
  return crypto.subtle.importKey('raw', bytes, { name: 'AES-GCM' }, false, ['encrypt', 'decrypt']);
}

export async function hasCode() {
  const settings = await store.getSettings();
  return Boolean(settings.code);
}

export async function setCode(code) {
  if (!/^\d{6}$/.test(code)) throw new Error('le code doit faire exactement 6 chiffres');
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const secret = await deriveSecret(code, salt, ITERATIONS);
  const key = await aesFrom(secret);
  sessionSecret = secret;
  sessionKey = key;
  const verifier = await sealWith(key, utf8(VERIFIER));
  await store.patchSettings({
    code: { salt: b64u(salt), iters: ITERATIONS, verifier },
    attempts: 0,
    lockedUntil: 0,
  });
}

export async function unlockWithCode(code) {
  const settings = await store.getSettings();
  if (!settings.code) return { ok: false, error: 'aucun code enregistré' };

  const now = Date.now();
  if (settings.lockedUntil > now) {
    return {
      ok: false,
      error: `trop d'essais, réessaie dans ${Math.ceil((settings.lockedUntil - now) / 1000)} s`,
    };
  }

  const secret = await deriveSecret(code, fromB64u(settings.code.salt), settings.code.iters);
  const key = await aesFrom(secret);
  let plain = null;
  try {
    plain = await openWith(key, settings.code.verifier);
  } catch {
    plain = null;
  }

  if (!plain || textOf(plain) !== VERIFIER) {
    const attempts = settings.attempts + 1;
    const lockedUntil = attempts >= MAX_ATTEMPTS ? now + LOCK_MS : 0;
    await store.patchSettings({ attempts: lockedUntil ? 0 : attempts, lockedUntil });
    return {
      ok: false,
      error: lockedUntil ? 'code faux — verrouillé 30 secondes' : 'code faux',
      attempts: lockedUntil ? 0 : attempts,
    };
  }

  sessionSecret = secret;
  sessionKey = key;
  await store.patchSettings({ attempts: 0, lockedUntil: 0 });
  return { ok: true };
}

export async function wrapForVault(bytes) {
  if (!sessionKey) throw new Error('coffre verrouillé');
  return sealWith(sessionKey, bytes);
}

export async function unwrapFromVault(box) {
  if (!sessionKey) throw new Error('coffre verrouillé');
  return openWith(sessionKey, box);
}

// --- Clés d'identité gardées pour la sauvegarde --------------------------
// Les clés privées ne sont exportables qu'à l'inscription. On en garde une
// copie chiffrée par le coffre : le fichier de secours reste possible ensuite.
export async function sealIdentity(raw) {
  if (!sessionKey) throw new Error('coffre verrouillé');
  const payload = {
    dh: b64u(raw.dh),
    sign: b64u(raw.sign),
    dhPub: b64u(raw.dhPub),
    signPub: b64u(raw.signPub),
  };
  return sealWith(sessionKey, utf8(JSON.stringify(payload)));
}

export async function readIdentityBox() {
  const settings = await store.getSettings();
  if (!settings.keybox) return null;
  if (!sessionKey) throw new Error('coffre verrouillé');
  const payload = JSON.parse(textOf(await openWith(sessionKey, settings.keybox)));
  return {
    dh: fromB64u(payload.dh),
    sign: fromB64u(payload.sign),
    dhPub: fromB64u(payload.dhPub),
    signPub: fromB64u(payload.signPub),
  };
}

// Change le code sans perdre l'historique : tout ce qui était scellé par
// l'ancienne clé est rouvert puis rescellé par la nouvelle.
export async function rekeyTo(newCode) {
  if (!sessionKey) throw new Error('coffre verrouillé');
  const oldKey = sessionKey;
  const messages = await store.listAllMessages();
  const mediaRows = await store.listAllMedia();
  const current = await store.getSettings();
  const texts = new Map();
  const keys = new Map();
  let identity = null;

  for (const row of messages) {
    if (!row.sealed) continue;
    try {
      texts.set(row.id, await openWith(oldKey, row.sealed));
    } catch {
      // Déjà illisible : on ne peut pas le sauver, on le laisse tel quel.
    }
  }
  for (const record of mediaRows) {
    if (!record.key) continue;
    try {
      keys.set(record.id, await openWith(oldKey, record.key));
    } catch {
      // Même chose pour une clé de fichier abîmée.
    }
  }
  if (current.keybox) {
    try {
      identity = await openWith(oldKey, current.keybox);
    } catch {
      identity = null;
    }
  }

  await setCode(newCode);
  const fresh = sessionKey;

  for (const row of messages) {
    const plain = texts.get(row.id);
    if (plain) await store.putMessage({ ...row, sealed: await sealWith(fresh, plain) });
  }
  for (const record of mediaRows) {
    const key = keys.get(record.id);
    if (key) await store.putMedia({ ...record, key: await sealWith(fresh, key) });
  }
  if (identity) await store.patchSettings({ keybox: await sealWith(fresh, identity) });
  return true;
}

// --- Sauvegarde par phrase choisie ---------------------------------------
export async function wrapWithPhrase(bytes, phrase) {
  if (!phrase || phrase.trim().length < 8) throw new Error('la phrase doit faire au moins 8 caractères');
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const key = await aesFrom(await deriveSecret(phrase.trim(), salt, PHRASE_ITERATIONS));
  const box = await sealWith(key, bytes);
  return { v: 1, kind: 'bluechat-backup', salt: b64u(salt), iters: PHRASE_ITERATIONS, ...box };
}

export async function unwrapWithPhrase(box, phrase) {
  const key = await aesFrom(await deriveSecret(phrase.trim(), fromB64u(box.salt), box.iters ?? PHRASE_ITERATIONS));
  return openWith(key, { iv: box.iv, ct: box.ct });
}

// --- Empreinte / passkey --------------------------------------------------
// On n'enregistre l'empreinte que si l'authentificateur accepte l'extension PRF :
// c'est elle qui fournit un secret, donc une clé, sans repasser par le code.
export async function passkeySupported() {
  try {
    if (!('PublicKeyCredential' in window)) return false;
    return await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
  } catch {
    return false;
  }
}

const prfFirst = (credential) => {
  try {
    return credential?.getClientExtensionResults?.()?.prf?.results?.first ?? null;
  } catch {
    return null;
  }
};

async function passkeyKey(prfOutput) {
  const raw = await hkdfBytes(new Uint8Array(prfOutput), PRF_SALT, 'bluechat/passkey/v1');
  return aesFrom(raw);
}

export async function enrollPasskey(label) {
  if (!sessionSecret) throw new Error('coffre verrouillé');
  if (!(await passkeySupported())) return { ok: false, error: 'aucune empreinte disponible sur cet appareil' };
  try {
    return await createPasskey(label);
  } catch {
    // L'invite du téléphone a expiré ou a été refusée.
    return { ok: false, error: 'empreinte non enregistrée : l’invite du téléphone a été refusée ou a expiré' };
  }
}

async function createPasskey(label) {
  const created = await navigator.credentials.create({
    publicKey: {
      challenge: crypto.getRandomValues(new Uint8Array(32)),
      rp: { name: 'Bluechat' },
      user: { id: crypto.getRandomValues(new Uint8Array(16)), name: label || 'bluechat', displayName: label || 'Bluechat' },
      pubKeyCredParams: [
        { type: 'public-key', alg: -7 },
        { type: 'public-key', alg: -257 },
      ],
      authenticatorSelection: {
        authenticatorAttachment: 'platform',
        residentKey: 'required',
        userVerification: 'required',
      },
      timeout: 60000,
      extensions: { prf: { eval: { first: PRF_SALT } } },
    },
  });
  if (!created) return { ok: false, error: "aucune clé créée" };

  const asserted = await navigator.credentials.get({
    publicKey: {
      challenge: crypto.getRandomValues(new Uint8Array(32)),
      allowCredentials: [{ type: 'public-key', id: new Uint8Array(created.rawId) }],
      userVerification: 'required',
      timeout: 60000,
      extensions: { prf: { eval: { first: PRF_SALT } } },
    },
  });
  const first = prfFirst(asserted);
  if (!first) return { ok: false, error: "cette empreinte ne fournit pas de secret (PRF absent)" };

  const box = await sealWith(await passkeyKey(first), sessionSecret);
  await store.patchSettings({
    passkey: { id: b64u(new Uint8Array(created.rawId)), ...box },
  });
  return { ok: true };
}

export async function unlockWithPasskey() {
  const settings = await store.getSettings();
  if (!settings.passkey) return { ok: false, error: 'aucune empreinte enregistrée' };
  try {
    return await assertPasskey(settings.passkey);
  } catch {
    return { ok: false, error: 'empreinte refusée ou expirée' };
  }
}

async function assertPasskey(stored) {
  const asserted = await navigator.credentials.get({
    publicKey: {
      challenge: crypto.getRandomValues(new Uint8Array(32)),
      allowCredentials: [{ type: 'public-key', id: fromB64u(stored.id) }],
      userVerification: 'required',
      timeout: 60000,
      extensions: { prf: { eval: { first: PRF_SALT } } },
    },
  });
  const first = prfFirst(asserted);
  if (!first) return { ok: false, error: 'empreinte refusée' };

  try {
    const secret = await openWith(await passkeyKey(first), {
      iv: stored.iv,
      ct: stored.ct,
    });
    sessionSecret = secret;
    sessionKey = await aesFrom(secret);
    return { ok: true };
  } catch {
    return { ok: false, error: 'empreinte invalide pour ce coffre' };
  }
}
