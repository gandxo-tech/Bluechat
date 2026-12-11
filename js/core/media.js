// Pièces jointes : jamais sur un serveur. Les morceaux sont chiffrés au repos
// avec une clé de fichier aléatoire, elle-même enveloppée par le coffre.
// Petits fichiers en IndexedDB, gros fichiers en OPFS.
import { b64u, concatBytes, hkdfBytes } from './crypto.js?v=11';
import * as store from './store.js?v=11';
import { unwrapFromVault, wrapForVault } from './vault.js?v=11';

export const CHUNK_BYTES = 1024;
export const SMALL_FILE_BYTES = 256 * 1024;
const OPFS_DIR = 'bluechat-media';
// Débit prudent d'un lien Bluetooth Low Energy réel, en octets utiles par seconde.
export const BLE_BYTES_PER_SECOND = 2600;

const keyCache = new Map();

async function opfsRoot() {
  if (!navigator.storage?.getDirectory) return null;
  try {
    return await navigator.storage.getDirectory();
  } catch {
    return null;
  }
}

async function chunkKey(fileKey, index) {
  const raw = await hkdfBytes(fileKey, new Uint8Array(0), `bluechat/chunk/${index}`);
  return crypto.subtle.importKey('raw', raw, { name: 'AES-GCM' }, false, ['encrypt', 'decrypt']);
}

async function encryptChunk(fileKey, index, bytes) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(
    await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await chunkKey(fileKey, index), bytes),
  );
  return concatBytes(iv, ct);
}

async function decryptChunk(fileKey, index, packed) {
  const iv = packed.slice(0, 12);
  const ct = packed.slice(12);
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, await chunkKey(fileKey, index), ct);
  return new Uint8Array(plain);
}

async function writePacked(record, index, packed) {
  if (record.backend === 'opfs') {
    const root = await opfsRoot();
    if (!root) throw new Error('OPFS indisponible');
    const folder = await root.getDirectoryHandle(OPFS_DIR, { create: true });
    const dir = await folder.getDirectoryHandle(record.id, { create: true });
    const file = await dir.getFileHandle(String(index), { create: true });
    const writable = await file.createWritable();
    await writable.write(packed);
    await writable.close();
    return;
  }
  await store.putBlob({ id: `${record.id}:${index}`, data: packed });
}

async function readPacked(record, index) {
  if (record.backend === 'opfs') {
    const root = await opfsRoot();
    if (!root) return null;
    try {
      const folder = await root.getDirectoryHandle(OPFS_DIR);
      const dir = await folder.getDirectoryHandle(record.id);
      const file = await dir.getFileHandle(String(index));
      return new Uint8Array(await (await file.getFile()).arrayBuffer());
    } catch {
      return null;
    }
  }
  const row = await store.getBlob(`${record.id}:${index}`);
  return row ? new Uint8Array(row.data) : null;
}

export async function fileKeyOf(record) {
  const cached = keyCache.get(record.id);
  if (cached) return cached;
  const raw = await unwrapFromVault(record.key);
  keyCache.set(record.id, raw);
  return raw;
}

export function rememberFileKey(id, fileKey) {
  keyCache.set(id, fileKey);
}

export async function writeChunk(record, index, plaintext) {
  const fileKey = await fileKeyOf(record);
  await writePacked(record, index, await encryptChunk(fileKey, index, plaintext));
}

export async function readChunk(record, index) {
  const packed = await readPacked(record, index);
  if (!packed) return null;
  return decryptChunk(await fileKeyOf(record), index, packed);
}

export async function assemble(record) {
  const parts = [];
  for (let index = 0; index < record.chunks; index += 1) {
    const plain = await readChunk(record, index);
    if (!plain) throw new Error(`morceau ${index + 1} manquant`);
    parts.push(plain);
  }
  const total = parts.reduce((sum, part) => sum + part.length, 0);
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const part of parts) {
    merged.set(part, offset);
    offset += part.length;
  }
  return new Blob([merged], { type: record.mime });
}

export async function createOutgoing(file, conv, meta = {}) {
  const bytes = new Uint8Array(await file.arrayBuffer());
  const id = `f_${crypto.getRandomValues(new Uint8Array(8)).reduce((acc, byte) => acc + byte.toString(16).padStart(2, '0'), '')}`;
  const fileKey = crypto.getRandomValues(new Uint8Array(32));
  const chunks = Math.max(1, Math.ceil(bytes.length / CHUNK_BYTES));
  const useOpfs = bytes.length > SMALL_FILE_BYTES && Boolean(await opfsRoot());

  const record = {
    id,
    conv,
    dir: 'out',
    name: file.name || 'fichier',
    mime: file.type || 'application/octet-stream',
    size: bytes.length,
    chunks,
    at: Date.now(),
    state: 'ready',
    backend: useOpfs ? 'opfs' : 'idb',
    key: await wrapForVault(fileKey),
    have: 0,
    sent: 0,
    ...meta,
  };

  for (let index = 0; index < chunks; index += 1) {
    const slice = bytes.slice(index * CHUNK_BYTES, (index + 1) * CHUNK_BYTES);
    await writePacked(record, index, await encryptChunk(fileKey, index, slice));
  }

  rememberFileKey(id, fileKey);
  record.have = chunks;
  await store.putMedia(record);
  return record;
}

export async function createIncoming(payload, conv) {
  const fileKey = Uint8Array.from(atob(payload.key.replace(/-/g, '+').replace(/_/g, '/')), (c) =>
    c.charCodeAt(0),
  );
  const useOpfs = payload.size > SMALL_FILE_BYTES && Boolean(await opfsRoot());
  const record = {
    id: payload.mid,
    conv,
    dir: 'in',
    name: String(payload.name ?? 'fichier').slice(0, 80),
    mime: String(payload.mime ?? 'application/octet-stream'),
    size: Number(payload.size) || 0,
    chunks: Number(payload.chunks) || 0,
    at: Date.now(),
    state: 'receiving',
    backend: useOpfs ? 'opfs' : 'idb',
    key: await wrapForVault(fileKey),
    have: 0,
    sent: 0,
    duration: Number(payload.duration) || 0,
  };
  rememberFileKey(payload.mid, fileKey);
  await store.putMedia(record);
  return record;
}

export function estimate(sizeBytes) {
  const chunks = Math.max(1, Math.ceil(sizeBytes / CHUNK_BYTES));
  const overhead = 0.35; // enveloppe, signature et accusés : ~35 % du volume utile
  const seconds = Math.ceil((sizeBytes * (1 + overhead)) / BLE_BYTES_PER_SECOND + chunks * 0.05);
  return { chunks, seconds, label: durationLabel(seconds) };
}

export function durationLabel(seconds) {
  if (seconds < 60) return `${seconds} s`;
  const minutes = Math.ceil(seconds / 60);
  if (minutes < 60) return `${minutes} min`;
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return rest ? `${hours} h ${rest} min` : `${hours} h`;
}

export function sizeLabel(bytes) {
  if (bytes < 1024) return `${bytes} o`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(0)} Ko`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} Mo`;
}

export const chunkToBase64 = (bytes) => b64u(bytes);

export async function removeMedia(record) {
  keyCache.delete(record.id);
  if (record.backend === 'opfs') {
    try {
      const root = await opfsRoot();
      const folder = await root?.getDirectoryHandle(OPFS_DIR);
      await folder?.removeEntry(record.id, { recursive: true });
    } catch {
      // Dossier déjà absent : rien à faire.
    }
  } else {
    for (let index = 0; index < record.chunks; index += 1) {
      await store.deleteBlob(`${record.id}:${index}`);
    }
  }
}
