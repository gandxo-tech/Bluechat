import {
  b64u,
  fromB64u,
  open as openSealed,
  peerIdFromDhPub,
  seal,
  signBytes,
  textOf,
  utf8,
  verifyBytes,
} from './crypto.js?v=4';
import {
  aadFor,
  aadForJoin,
  DEFAULT_TTL,
  decodePayload,
  encodePayload,
  isEnvelope,
  newId,
  OUTBOX_LIFETIME_MS,
} from './protocol.js?v=4';
import * as media from './media.js?v=4';
import * as store from './store.js?v=4';
import { isUnlocked, unwrapFromVault, wrapForVault } from './vault.js?v=4';

const SEEN_LIMIT = 4000;
const SEEN_TTL_MS = 15 * 60 * 1000;
const FLUSH_INTERVAL_MS = 8000;
const RELAY_JITTER_MS = 340;
const MAX_ATTEMPTS = 8;
const PACE_MS = 5;

const sleep = (ms) => new Promise((resolve) => window.setTimeout(resolve, ms));

export class Mesh {
  constructor(self, transport) {
    this.self = self;
    this.transport = transport;
    this.events = {};
    this.seen = new Map();
    this.decrypted = new Map();
    this.pending = [];
    this.timer = undefined;
    this.busyMedia = false;
  }

  async start() {
    this.transport.onEnvelope((env) => this.ingest(env));
    this.transport.onPeers((peers) => {
      this.events.onPeers?.(peers);
      void this.flushOutbox();
      void this.resumeMedia();
    });
    await this.transport.start();
    this.timer = window.setInterval(() => void this.flushOutbox(), FLUSH_INTERVAL_MS);
    void this.flushOutbox();
  }

  async stop() {
    if (this.timer !== undefined) window.clearInterval(this.timer);
    this.timer = undefined;
    await this.transport.stop();
  }

  convOf(contact, room) {
    return room ? `room:${room.id}` : contact.peerId;
  }

  async sendText(contact, body, room = null, echo = true) {
    const trimmed = body.trim();
    if (!trimmed) return null;
    if (trimmed.length > 2000) throw new Error('message trop long');

    const base = {
      t: 'msg',
      id: newId(),
      from: this.self.peerId,
      to: contact.peerId,
      ttl: DEFAULT_TTL,
      ts: Date.now(),
    };
    const payload = { k: 'text', body: trimmed, ...(room ? { room: room.id } : {}) };
    const sealed = await seal({
      dhPriv: this.self.dhPriv,
      signPriv: this.self.signPriv,
      recipientDhPub: contact.dhPub,
      aad: aadFor(base),
      plaintext: encodePayload(payload),
    });
    const envelope = { ...base, p: sealed };

    const row = {
      id: envelope.id,
      conv: this.convOf(contact, room),
      dir: 'out',
      ts: envelope.ts,
      state: 'sent',
      kind: 'text',
      read: 1,
      env: envelope,
      // Copie chiffrée pour soi : la clé éphémère du message n'existe plus,
      // donc l'expéditeur ne peut relire son texte qu'avec le coffre.
      sealed: await wrapForVault(utf8(trimmed)),
    };
    this.decrypted.set(envelope.id, trimmed);
    if (echo) await store.putMessage(row);
    if (!room && echo) {
      await store.putOutbox({
        id: envelope.id,
        to: contact.peerId,
        env: envelope,
        expiresAt: Date.now() + OUTBOX_LIFETIME_MS,
        attempts: 0,
      });
    }
    if (echo) this.events.onMessage?.(row);
    await this.transport.broadcast(envelope);
    return row;
  }

  async sendRoomText(room, body) {
    const members = await Promise.all(room.members.map((peerId) => store.getContact(peerId)));
    const known = members.filter(Boolean);
    if (!known.length) throw new Error("aucun membre joignable pour l'instant");
    const trimmed = body.trim();
    if (!trimmed) return null;

    // Une seule bulle locale : le reste est un envoi silencieux vers chaque membre.
    let last = null;
    for (let index = 0; index < known.length; index += 1) {
      last = await this.sendText(known[index], trimmed, room, index === 0);
    }
    return last;
  }

  async sendRoomInvite(room, contact) {
    const base = {
      t: 'msg',
      id: newId(),
      from: this.self.peerId,
      to: contact.peerId,
      ttl: DEFAULT_TTL,
      ts: Date.now(),
    };
    const sealed = await seal({
      dhPriv: this.self.dhPriv,
      signPriv: this.self.signPriv,
      recipientDhPub: contact.dhPub,
      aad: aadFor(base),
      plaintext: encodePayload({ k: 'room', room: room.id, name: room.name, vis: room.visibility }),
    });
    await this.transport.broadcast({ ...base, p: sealed });
  }

  // --- Médias -------------------------------------------------------------
  async sendMedia(contact, record, room = null) {
    const fileKey = await media.fileKeyOf(record);
    const header = await this.sealedEnvelope(contact, {
      k: 'media',
      mid: record.id,
      name: record.name,
      mime: record.mime,
      size: record.size,
      chunks: record.chunks,
      key: b64u(fileKey),
      ...(room ? { room: room.id } : {}),
    });
    const row = {
      id: header.id,
      conv: this.convOf(contact, room),
      dir: 'out',
      ts: header.ts,
      state: 'sending',
      kind: 'media',
      read: 1,
      mediaId: record.id,
      env: header,
    };
    await store.putMessage(row);
    this.events.onMessage?.(row);
    await this.transport.broadcast(header);

    record.state = 'sending';
    record.sent = 0;
    await store.putMedia(record);
    this.events.onMedia?.({ ...record });
    await this.pushChunks(contact, record, row);
    return record;
  }

  async sealedEnvelope(contact, payload) {
    const base = {
      t: 'msg',
      id: newId(),
      from: this.self.peerId,
      to: contact.peerId,
      ttl: DEFAULT_TTL,
      ts: Date.now(),
    };
    const sealed = await seal({
      dhPriv: this.self.dhPriv,
      signPriv: this.self.signPriv,
      recipientDhPub: contact.dhPub,
      aad: aadFor(base),
      plaintext: encodePayload(payload),
    });
    return { ...base, p: sealed };
  }

  async pushChunks(contact, record, row) {
    if (this.busyMedia) return;
    this.busyMedia = true;
    try {
      const pace = this.transport.kind === 'loopback' ? PACE_MS : 0;
      for (let index = record.sent; index < record.chunks; index += 1) {
        const plain = await media.readChunk(record, index);
        if (!plain) throw new Error(`morceau ${index + 1} illisible`);
        const envelope = await this.sealedEnvelope(contact, {
          k: 'media-chunk',
          mid: record.id,
          i: index,
          data: b64u(plain),
        });
        await this.transport.broadcast(envelope);
        record.sent = index + 1;
        if (record.sent % 8 === 0 || record.sent === record.chunks) {
          await store.putMedia({ ...record });
          this.events.onMedia?.({ ...record });
        }
        if (pace) await sleep(pace);
      }
      record.state = 'sent';
      await store.putMedia(record);
      if (row) {
        const stored = await store.getMessage(row.id);
        if (stored) await store.putMessage({ ...stored, state: 'sent' });
      }
      this.events.onMedia?.({ ...record });
    } catch (error) {
      record.state = 'failed';
      await store.putMedia(record);
      this.events.onMedia?.({ ...record });
      this.events.onInfo?.(`envoi interrompu : ${error.message}`);
    } finally {
      this.busyMedia = false;
    }
  }

  async resumeMedia() {
    if (this.busyMedia) return;
    const rows = await store.listAllMedia();
    for (const record of rows) {
      if (record.dir !== 'out') continue;
      if (record.state !== 'sending' && record.state !== 'ready') continue;
      if (record.sent >= record.chunks) continue;
      const contact = await store.getContact(record.conv);
      if (!contact) continue;
      await this.pushChunks(contact, record, null);
      return;
    }
  }

  async queueMedia(payload, from, env) {
    this.pending.push({ payload, from, env, at: Date.now() });
  }

  async flushPending() {
    const queued = this.pending.splice(0);
    for (const item of queued) {
      await this.handlePayload(item.payload, item.from, item.env);
    }
  }

  // --- Réception ----------------------------------------------------------
  async readText(message) {
    if (!isUnlocked()) return null;
    const cached = this.decrypted.get(message.id);
    if (cached !== undefined) return cached;

    if (message.dir === 'out') {
      if (!message.sealed) return null;
      try {
        const body = textOf(await unwrapFromVault(message.sealed));
        this.decrypted.set(message.id, body);
        return body;
      } catch {
        return null;
      }
    }

    if (!message.env?.p) return null;

    const incoming = message.dir === 'in';
    const contact = incoming
      ? await store.getContact(message.sender ?? message.conv)
      : null;
    if (incoming && !contact) return null;
    try {
      const plaintext = await openSealed({
        dhPriv: this.self.dhPriv,
        senderDhPub: incoming ? contact.dhPub : this.self.dhPub,
        senderSignPub: incoming ? contact.signPub : this.self.signPub,
        aad: aadFor(message.env),
        sealed: message.env.p,
      });
      const payload = decodePayload(plaintext);
      if (!payload || payload.k !== 'text') return null;
      this.decrypted.set(message.id, payload.body);
      return payload.body;
    } catch (error) {
      this.events.onInfo?.(`message illisible : ${error.message}`);
      return null;
    }
  }

  ingest(raw) {
    if (!isEnvelope(raw)) return;
    if (this.seen.has(raw.id)) return;
    this.remember(raw.id);

    if (raw.to === this.self.peerId) {
      if (raw.t === 'join') void this.ingestJoin(raw);
      else void this.deliver(raw);
      return;
    }

    if (raw.ttl <= 1) return;
    const relay = { ...raw, ttl: raw.ttl - 1 };
    window.setTimeout(() => {
      void this.transport.broadcast(relay).catch(() => {
        // Sans portée l'enveloppe repart au prochain passage de la file.
      });
    }, 50 + Math.random() * RELAY_JITTER_MS);
  }

  remember(id) {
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

  // Un inconnu peut demander à entrer dans un salon public : il prouve son
  // identité en signant, mais rien n'est chiffré (que des clés publiques).
  async ingestJoin(env) {
    try {
      const dhPub = fromB64u(env.keys.dh);
      const signPub = fromB64u(env.keys.sign);
      if (dhPub.length !== 32 || signPub.length !== 32) return;
      const peerId = await peerIdFromDhPub(dhPub);
      if (peerId !== env.from) return;
      const ok = await verifyBytes(signPub, fromB64u(env.sig), aadForJoin(env));
      if (!ok) return;

      const payload = decodePayload(fromB64u(env.p));
      if (!payload || payload.k !== 'join') return;
      const room = await store.getRoom(payload.room);
      if (!room) return;

      const existing = await store.getContact(peerId);
      const allowed = room.visibility === 'public' || Boolean(existing) || room.owner === this.self.peerId;
      if (!allowed) {
        this.events.onInfo?.(`entrée refusée dans « ${room.name} » : salon privé`);
        return;
      }

      if (!existing) {
        await store.putContact({
          peerId,
          alias: String(payload.alias ?? 'Invité').slice(0, 24),
          dhPub,
          signPub,
          at: Date.now(),
        });
      }
      if (!room.members.includes(peerId)) {
        const next = { ...room, members: [...room.members, peerId] };
        await store.putRoom(next);
        await this.sendRoomInvite(next, { peerId, dhPub, signPub, alias: payload.alias });
      }
      this.events.onRooms?.();
      this.events.onContacts?.();
    } catch {
      // Demande d'entrée mal formée : on ignore.
    }
  }

  async handlePayload(payload, from, env) {
    if (payload.k === 'media') {
      if (!isUnlocked()) return this.queueMedia(payload, from, env);
      const record = await media.createIncoming(payload, from);
      const row = {
        id: env.id,
        conv: payload.room ? `room:${payload.room}` : from,
        sender: from,
        dir: 'in',
        ts: env.ts,
        state: 'receiving',
        kind: 'media',
        mediaId: record.id,
        read: 0,
        env,
      };
      await store.putMessage(row);
      this.events.onMessage?.(row);
      this.notify('Pièce jointe', payload.name ?? 'fichier');
      return;
    }

    if (payload.k === 'media-chunk') {
      if (!isUnlocked()) return this.queueMedia(payload, from, env);
      const record = await store.getMedia(payload.mid);
      if (!record) return;
      if (!this.seen.has(`${payload.mid}:${payload.i}:w`)) {
        this.seen.set(`${payload.mid}:${payload.i}:w`, Date.now());
        const bytes = fromB64u(payload.data);
        await media.writeChunk(record, payload.i, bytes);
        record.have = record.have + 1;
        record.state = record.have >= record.chunks ? 'received' : 'receiving';
        await store.putMedia(record);
        if (record.have === record.chunks) {
          const rows = await store.getMessages(record.conv);
          const row = rows.find((candidate) => candidate.mediaId === record.id);
          if (row) await store.putMessage({ ...row, state: 'received' });
        }
        this.events.onMedia?.({ ...record });
      }
      return;
    }

    if (payload.k === 'room') {
      const existing = await store.getRoom(payload.room);
      if (!existing) {
        await store.putRoom({
          id: payload.room,
          name: String(payload.name ?? 'Salon').slice(0, 40),
          visibility: payload.vis === 'public' ? 'public' : 'private',
          members: [from],
          owner: from,
          at: Date.now(),
        });
        this.events.onRooms?.();
      }
      return;
    }

    if (payload.k === 'ack') {
      const messages = await store.getMessages(from);
      const message = messages.find((row) => row.id === payload.ack && row.dir === 'out');
      if (!message || message.state === 'delivered') return;
      await store.putMessage({ ...message, state: 'delivered' });
      await store.deleteOutbox(message.id);
      this.events.onMessageState?.(message.id, 'delivered');
      return;
    }

    // Texte
    const contact = await store.getContact(from);
    const conv = payload.room ? `room:${payload.room}` : from;
    const row = {
      id: env.id,
      conv,
      sender: from,
      dir: 'in',
      ts: env.ts,
      state: 'received',
      kind: 'text',
      read: 0,
      env,
    };
    this.decrypted.set(env.id, payload.body);
    await store.putMessage(row);
    this.events.onMessage?.(row);
    this.notify(contact?.alias ?? 'Quelqu\'un', payload.body);
    await this.sendAck(env, from);
  }

  notify(title, body) {
    this.events.onNotify?.({
      title,
      body: String(body ?? '').slice(0, 120),
    });
  }

  async deliver(env) {
    const existing = await store.getMessage(env.id);
    if (existing) return;

    const contact = await store.getContact(env.from);
    if (!contact) {
      this.events.onInfo?.(`ignoré : contact inconnu ${env.from}`);
      return;
    }

    if (!isUnlocked()) {
      // Coffre fermé : on garde l'enveloppe, jamais le clair.
      const row = {
        id: env.id,
        conv: env.from,
        sender: env.from,
        dir: 'in',
        ts: env.ts,
        state: 'received',
        kind: 'sealed',
        read: 0,
        env,
      };
      await store.putMessage(row);
      this.events.onMessage?.(row);
      this.notify(contact.alias, 'Nouveau message');
      return;
    }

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
      await this.handlePayload(payload, env.from, env);
    } catch (error) {
      this.events.onInfo?.(`message rejeté : ${error.message}`);
    }
  }

  // Accusé chiffré et signé : un relais ne peut pas en fabriquer un.
  async sendAck(original, to) {
    const contact = await store.getContact(to);
    if (!contact) return;
    const envelope = await this.sealedEnvelope(contact, { k: 'ack', ack: original.id });
    await this.transport.broadcast(envelope);
  }

  async sendJoinRequest(room) {
    const owner = await store.getContact(room.owner);
    if (!owner) return false;
    const base = {
      t: 'join',
      id: newId(),
      from: this.self.peerId,
      to: owner.peerId,
      ttl: DEFAULT_TTL,
      ts: Date.now(),
      keys: { dh: b64u(this.self.dhPub), sign: b64u(this.self.signPub) },
    };
    const payload = encodePayload({ k: 'join', room: room.id, alias: this.self.alias });
    const body = { ...base, p: b64u(payload) };
    body.sig = b64u(await signBytes(this.self.signPriv, aadForJoin(body)));
    await this.transport.broadcast(body);
    return true;
  }

  async markRead(conv) {
    const rows = await store.getMessages(conv);
    const pending = rows.filter((row) => row.dir === 'in' && !row.read);
    if (!pending.length) return;
    await store.markConvRead(conv);
    this.events.onUnread?.(await store.unreadCounts());
  }

  async flushOutbox() {
    const rows = await store.listOutbox();
    if (!rows.length) return;
    const now = Date.now();
    for (const row of rows) {
      if (row.expiresAt <= now || row.attempts >= MAX_ATTEMPTS) {
        await store.deleteOutbox(row.id);
        const stored = await store.getMessage(row.id);
        if (stored && stored.state !== 'delivered') {
          await store.putMessage({ ...stored, state: 'failed' });
          this.events.onMessageState?.(stored.id, 'failed');
        }
        continue;
      }
      await store.putOutbox({ ...row, attempts: row.attempts + 1 });
      await this.transport.broadcast(row.env).catch(() => {
        // Pas encore de portée : la prochaine passe réessaiera.
      });
    }
  }
}
