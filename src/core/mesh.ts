import { open as openSealed, seal } from './crypto';
import {
  aadFor,
  DEFAULT_TTL,
  decodePayload,
  encodePayload,
  isEnvelope,
  newId,
  OUTBOX_LIFETIME_MS,
  type Envelope,
} from './protocol';
import * as store from './store';
import type { Transport } from './transport/types';

export interface MeshEvents {
  onPeers?: (peers: string[]) => void;
  onMessage?: (message: store.MessageRow) => void;
  onMessageState?: (id: string, state: store.MessageState) => void;
  onInfo?: (line: string) => void;
}

const SEEN_LIMIT = 4000;
const SEEN_TTL_MS = 15 * 60 * 1000;
const FLUSH_INTERVAL_MS = 8000;
const RELAY_JITTER_MS = 340;

export class Mesh {
  events: MeshEvents = {};

  private readonly seen = new Map<string, number>();
  private readonly decrypted = new Map<string, string>();
  private timer: number | undefined;

  constructor(
    private readonly self: store.SelfRow,
    private readonly transport: Transport,
  ) {}

  async start(): Promise<void> {
    this.transport.onEnvelope((env) => this.ingest(env));
    this.transport.onPeers((peers) => {
      this.events.onPeers?.(peers);
      void this.flushOutbox();
    });
    await this.transport.start();
    this.timer = window.setInterval(() => void this.flushOutbox(), FLUSH_INTERVAL_MS);
    void this.flushOutbox();
  }

  async stop(): Promise<void> {
    if (this.timer !== undefined) window.clearInterval(this.timer);
    this.timer = undefined;
    await this.transport.stop();
  }

  async sendText(contact: store.ContactRow, body: string): Promise<store.MessageRow | null> {
    const trimmed = body.trim();
    if (!trimmed) return null;
    if (trimmed.length > 2000) throw new Error('message trop long');

    const base: Envelope = {
      t: 'msg',
      id: newId(),
      from: this.self.peerId,
      to: contact.peerId,
      ttl: DEFAULT_TTL,
      ts: Date.now(),
    };
    const plaintext = encodePayload(trimmed);
    const sealed = await seal({
      dhPriv: this.self.dhPriv,
      signPriv: this.self.signPriv,
      recipientDhPub: contact.dhPub,
      aad: aadFor(base),
      plaintext,
    });
    const envelope: Envelope = { ...base, p: sealed };

    const row: store.MessageRow = {
      id: envelope.id,
      conv: contact.peerId,
      dir: 'out',
      ts: envelope.ts,
      state: 'sent',
      env: envelope,
    };
    this.decrypted.set(envelope.id, trimmed);
    await store.putMessage(row);
    await store.putOutbox({
      id: envelope.id,
      to: contact.peerId,
      env: envelope,
      expiresAt: Date.now() + OUTBOX_LIFETIME_MS,
      attempts: 0,
    });
    this.events.onMessage?.(row);
    await this.transport.broadcast(envelope);
    return row;
  }

  async readText(message: store.MessageRow): Promise<string | null> {
    const cached = this.decrypted.get(message.id);
    if (cached !== undefined) return cached;
    if (!message.env.p) return null;

    const contact = await store.getContact(message.conv);
    if (!contact) return null;

    const incoming = message.dir === 'in';
    try {
      const plaintext = await openSealed({
        dhPriv: this.self.dhPriv,
        senderDhPub: incoming ? contact.dhPub : this.self.dhPub,
        senderSignPub: incoming ? contact.signPub : this.self.signPub,
        aad: aadFor(message.env),
        sealed: message.env.p,
      });
      const payload = decodePayload(plaintext);
      if (!payload) return null;
      this.decrypted.set(message.id, payload.body);
      return payload.body;
    } catch (error) {
      this.events.onInfo?.(`message illisible : ${(error as Error).message}`);
      return null;
    }
  }

  private ingest(raw: Envelope): void {
    if (!isEnvelope(raw)) return;
    if (this.seen.has(raw.id)) return;
    this.remember(raw.id);

    if (raw.to === this.self.peerId) {
      void this.deliver(raw);
      return;
    }

    if (raw.ttl <= 1) return;
    const relay: Envelope = { ...raw, ttl: raw.ttl - 1 };
    window.setTimeout(() => {
      void this.transport.broadcast(relay).catch(() => {
        // Sans portée l'enveloppe repart au prochain passage de la file.
      });
    }, 50 + Math.random() * RELAY_JITTER_MS);
  }

  private remember(id: string): void {
    this.seen.set(id, Date.now());
    if (this.seen.size <= SEEN_LIMIT) return;
    const cutoff = Date.now() - SEEN_TTL_MS;
    for (const [key, seenAt] of this.seen) {
      if (seenAt < cutoff) this.seen.delete(key);
    }
    while (this.seen.size > SEEN_LIMIT) {
      const oldest = this.seen.keys().next();
      if (oldest.done) break;
      this.seen.delete(oldest.value);
    }
  }

  private async deliver(env: Envelope): Promise<void> {
    const contact = await store.getContact(env.from);
    if (!contact) {
      this.events.onInfo?.(`ignoré : contact inconnu ${env.from}`);
      return;
    }

    if (env.t === 'ack') {
      if (!env.ack) return;
      const messages = await store.getMessages(env.from);
      const message = messages.find((row) => row.id === env.ack && row.dir === 'out');
      if (!message || message.state === 'delivered') return;
      await store.putMessage({ ...message, state: 'delivered' });
      await store.deleteOutbox(message.id);
      this.events.onMessageState?.(message.id, 'delivered');
      return;
    }

    if (!env.p) return;
    try {
      const plaintext = await openSealed({
        dhPriv: this.self.dhPriv,
        senderDhPub: contact.dhPub,
        senderSignPub: contact.signPub,
        aad: aadFor(env),
        sealed: env.p,
      });
      const payload = decodePayload(plaintext);
      if (!payload) {
        this.events.onInfo?.(`charge utile refusée (${env.from})`);
        return;
      }

      const row: store.MessageRow = {
        id: env.id,
        conv: env.from,
        dir: 'in',
        ts: env.ts,
        state: 'received',
        env,
      };
      this.decrypted.set(env.id, payload.body);
      await store.putMessage(row);
      this.events.onMessage?.(row);
      await this.sendAck(env);
    } catch (error) {
      this.events.onInfo?.(`message rejeté : ${(error as Error).message}`);
    }
  }

  private async sendAck(original: Envelope): Promise<void> {
    const ack: Envelope = {
      t: 'ack',
      id: newId(),
      from: this.self.peerId,
      to: original.from,
      ttl: DEFAULT_TTL,
      ts: Date.now(),
      ack: original.id,
    };
    await this.transport.broadcast(ack);
  }

  private async flushOutbox(): Promise<void> {
    const rows = await store.listOutbox();
    if (!rows.length) return;
    const now = Date.now();
    for (const row of rows) {
      if (row.expiresAt <= now) {
        await store.deleteOutbox(row.id);
        const messages = await store.getMessages(row.to);
        const message = messages.find((candidate) => candidate.id === row.id);
        if (message && message.state !== 'delivered') {
          await store.putMessage({ ...message, state: 'sent' });
        }
        continue;
      }
      // L'en-tête ne change jamais : l'AAD et la signature restent valides.
      await store.putOutbox({ ...row, attempts: row.attempts + 1 });
      await this.transport.broadcast(row.env).catch(() => {
        // Pas encore de portée : la prochaine passe réessaiera.
      });
    }
  }
}
