// Tout reste sur l'appareil. Les messages sont stockés sous forme d'enveloppes chiffrées,
// jamais en clair : le texte n'existe qu'en mémoire pendant l'affichage.
const DB_NAME = 'bluechat';
const DB_VERSION = 1;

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

export const putOutbox = (row) => run('outbox', 'readwrite', (store) => store.put(row));

export const listOutbox = () => run('outbox', 'readonly', (store) => store.getAll());

export const deleteOutbox = (id) => run('outbox', 'readwrite', (store) => store.delete(id));
