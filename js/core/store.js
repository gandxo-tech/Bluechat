// Tout reste sur l'appareil. Les messages sont stockés sous forme d'enveloppes chiffrées,
// jamais en clair : le texte n'existe qu'en mémoire pendant l'affichage.
// `?ns=` isole le stockage (deux onglets = deux téléphones pour la démo locale).
const NS = (() => {
  try {
    return new URLSearchParams(location.search).get('ns') ?? '';
  } catch {
    return '';
  }
})();

const DB_NAME = NS ? `bluechat:${NS}` : 'bluechat';
const DB_VERSION = 2;

let database = null;

function openDatabase() {
  if (database) return database;
  database = new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, DB_VERSION);

    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains('identity')) db.createObjectStore('identity', { keyPath: 'id' });
      if (!db.objectStoreNames.contains('contacts')) db.createObjectStore('contacts', { keyPath: 'peerId' });
      if (!db.objectStoreNames.contains('messages')) {
        const messages = db.createObjectStore('messages', { keyPath: 'id' });
        messages.createIndex('byConv', 'conv');
      }
      if (!db.objectStoreNames.contains('outbox')) db.createObjectStore('outbox', { keyPath: 'id' });
      if (!db.objectStoreNames.contains('rooms')) db.createObjectStore('rooms', { keyPath: 'id' });
      if (!db.objectStoreNames.contains('media')) {
        const media = db.createObjectStore('media', { keyPath: 'id' });
        media.createIndex('byConv', 'conv');
      }
      if (!db.objectStoreNames.contains('blobs')) db.createObjectStore('blobs', { keyPath: 'id' });
      if (!db.objectStoreNames.contains('settings')) db.createObjectStore('settings', { keyPath: 'id' });
    };

    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error('IndexedDB indisponible'));
    request.onblocked = () => reject(new Error('IndexedDB bloquée par un autre onglet'));
  });
  return database;
}

function run(storeName, mode, work) {
  return openDatabase().then(
    (db) =>
      new Promise((resolve, reject) => {
        const transaction = db.transaction(storeName, mode);
        const request = work(transaction.objectStore(storeName));
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error ?? new Error(`IndexedDB ${storeName}`));
        transaction.onabort = () => reject(transaction.error ?? new Error(`IndexedDB ${storeName} annulée`));
      }),
  );
}

export const getSelf = () => run('identity', 'readonly', (store) => store.get('self'));

export const putSelf = (row) => run('identity', 'readwrite', (store) => store.put(row));

export const listContacts = () => run('contacts', 'readonly', (store) => store.getAll());

export const getContact = (peerId) => run('contacts', 'readonly', (store) => store.get(peerId));

export const putContact = (row) => run('contacts', 'readwrite', (store) => store.put(row));

export const deleteContact = (peerId) => run('contacts', 'readwrite', (store) => store.delete(peerId));

export const putMessage = (row) => run('messages', 'readwrite', (store) => store.put(row));

export async function getMessages(conv) {
  const rows = await run('messages', 'readonly', (store) => store.index('byConv').getAll(conv));
  return rows.sort((left, right) => left.ts - right.ts);
}

export const getMessage = (id) => run('messages', 'readonly', (store) => store.get(id));

export const deleteMessage = (id) => run('messages', 'readwrite', (store) => store.delete(id));

export async function listAllMessages() {
  return run('messages', 'readonly', (store) => store.getAll());
}

export async function unreadCounts() {
  const rows = await listAllMessages();
  const counts = new Map();
  for (const row of rows) {
    if (row.dir !== 'in' || row.read) continue;
    counts.set(row.conv, (counts.get(row.conv) ?? 0) + 1);
  }
  return counts;
}

export async function markConvRead(conv) {
  const rows = await getMessages(conv);
  await Promise.all(
    rows
      .filter((row) => row.dir === 'in' && !row.read)
      .map((row) => putMessage({ ...row, read: 1 })),
  );
}

export const putOutbox = (row) => run('outbox', 'readwrite', (store) => store.put(row));

export const listOutbox = () => run('outbox', 'readonly', (store) => store.getAll());

export const deleteOutbox = (id) => run('outbox', 'readwrite', (store) => store.delete(id));

export const listRooms = () => run('rooms', 'readonly', (store) => store.getAll());

export const getRoom = (id) => run('rooms', 'readonly', (store) => store.get(id));

export const putRoom = (row) => run('rooms', 'readwrite', (store) => store.put(row));

export const deleteRoom = (id) => run('rooms', 'readwrite', (store) => store.delete(id));

export const putMedia = (row) => run('media', 'readwrite', (store) => store.put(row));

export const getMedia = (id) => run('media', 'readonly', (store) => store.get(id));

export async function listMedia(conv) {
  const rows = await run('media', 'readonly', (store) => store.index('byConv').getAll(conv));
  return rows.sort((left, right) => left.at - right.at);
}

export async function listAllMedia() {
  return run('media', 'readonly', (store) => store.getAll());
}

export const putBlob = (row) => run('blobs', 'readwrite', (store) => store.put(row));

export const getBlob = (id) => run('blobs', 'readonly', (store) => store.get(id));

export const deleteBlob = (id) => run('blobs', 'readwrite', (store) => store.delete(id));

const DEFAULT_SETTINGS = {
  id: 'app',
  onboarded: false,
  code: null,
  attempts: 0,
  lockedUntil: 0,
  passkey: null,
  backup: false,
  keybox: null,
  visibility: 'visible',
  notifications: true,
};

export async function getSettings() {
  const row = await run('settings', 'readonly', (store) => store.get('app'));
  return { ...DEFAULT_SETTINGS, ...(row ?? {}) };
}

export async function patchSettings(patch) {
  const current = await getSettings();
  const next = { ...current, ...patch, id: 'app' };
  await run('settings', 'readwrite', (store) => store.put(next));
  return next;
}

export async function wipe() {
  for (const name of ['identity', 'contacts', 'messages', 'outbox', 'rooms', 'media', 'blobs', 'settings']) {
    await run(name, 'readwrite', (store) => store.clear());
  }
}
