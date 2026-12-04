import type { Envelope } from './protocol';

// Tout reste sur l'appareil. Les messages sont stockés sous forme d'enveloppes chiffrées,
// jamais en clair : le texte n'existe qu'en mémoire pendant l'affichage.
const DB_NAME = 'bluechat';
const DB_VERSION = 1;

export interface SelfRow {
  id: 'self';
  peerId: string;
  alias: string;
  dhPriv: CryptoKey;
  dhPub: Uint8Array;
  signPriv: CryptoKey;
  signPub: Uint8Array;
}

export interface ContactRow {
  peerId: string;
  alias: string;
  dhPub: Uint8Array;
  signPub: Uint8Array;
  at: number;
}

export type MessageState = 'sending' | 'sent' | 'delivered' | 'received';

export interface MessageRow {
  id: string;
  conv: string;
  dir: 'in' | 'out';
  ts: number;
  state: MessageState;
  env: Envelope;
}

export interface OutboxRow {
  id: string;
  to: string;
  env: Envelope;
  expiresAt: number;
  attempts: number;
}

let database: Promise<IDBDatabase> | null = null;

function openDatabase(): Promise<IDBDatabase> {
  if (database) return database;
  database = new Promise<IDBDatabase>((resolve, reject) => {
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

function run<T>(
  storeName: string,
  mode: IDBTransactionMode,
  work: (store: IDBObjectStore) => IDBRequest,
): Promise<T> {
  return openDatabase().then(
    (db) =>
      new Promise<T>((resolve, reject) => {
        const transaction = db.transaction(storeName, mode);
        const request = work(transaction.objectStore(storeName));
        request.onsuccess = () => resolve(request.result as T);
        request.onerror = () => reject(request.error ?? new Error(`IndexedDB ${storeName}`));
        transaction.onabort = () => reject(transaction.error ?? new Error(`IndexedDB ${storeName} annulée`));
      }),
  );
}

export const getSelf = (): Promise<SelfRow | undefined> =>
  run<SelfRow | undefined>('identity', 'readonly', (store) => store.get('self'));

export const putSelf = (row: SelfRow): Promise<IDBValidKey> =>
  run<IDBValidKey>('identity', 'readwrite', (store) => store.put(row));

export const listContacts = (): Promise<ContactRow[]> =>
  run<ContactRow[]>('contacts', 'readonly', (store) => store.getAll());

export const getContact = (peerId: string): Promise<ContactRow | undefined> =>
  run<ContactRow | undefined>('contacts', 'readonly', (store) => store.get(peerId));

export const putContact = (row: ContactRow): Promise<IDBValidKey> =>
  run<IDBValidKey>('contacts', 'readwrite', (store) => store.put(row));

export const deleteContact = (peerId: string): Promise<undefined> =>
  run<undefined>('contacts', 'readwrite', (store) => store.delete(peerId));

export const putMessage = (row: MessageRow): Promise<IDBValidKey> =>
  run<IDBValidKey>('messages', 'readwrite', (store) => store.put(row));

export async function getMessages(conv: string): Promise<MessageRow[]> {
  const rows = await run<MessageRow[]>('messages', 'readonly', (store) =>
    store.index('byConv').getAll(conv),
  );
  return rows.sort((left, right) => left.ts - right.ts);
}

export const putOutbox = (row: OutboxRow): Promise<IDBValidKey> =>
  run<IDBValidKey>('outbox', 'readwrite', (store) => store.put(row));

export const listOutbox = (): Promise<OutboxRow[]> =>
  run<OutboxRow[]>('outbox', 'readonly', (store) => store.getAll());

export const deleteOutbox = (id: string): Promise<undefined> =>
  run<undefined>('outbox', 'readwrite', (store) => store.delete(id));
