import { isEnvelope } from '../protocol.js?v=11';

// Démonstration et développement : deux onglets sur la même machine se voient
// et s'échangent les mêmes enveloppes que le ferait le Bluetooth.
const CHANNEL = 'bluechat.loopback.v1';
const HEARTBEAT_MS = 1500;
const PRESENCE_TIMEOUT_MS = 6000;

export class LoopbackTransport {
  constructor(selfPeerId) {
    this.kind = 'loopback';
    this.label = 'Démo locale — deux onglets';
    this.selfPeerId = selfPeerId;
    this.channel = new BroadcastChannel(CHANNEL);
    this.presence = new Map();
    this.visible = [];
    this.envelopeHandler = () => {};
    this.peersHandler = () => {};
    this.timer = undefined;
  }

  async start() {
    this.channel.addEventListener('message', this.onWire);
    this.announce();
    this.timer = window.setInterval(() => {
      this.announce();
      this.prune();
    }, HEARTBEAT_MS);
  }

  async stop() {
    if (this.timer !== undefined) window.clearInterval(this.timer);
    this.channel.removeEventListener('message', this.onWire);
    this.channel.close();
    this.presence.clear();
    this.visible = [];
    this.peersHandler([]);
  }

  async broadcast(env) {
    this.channel.postMessage({ k: 'env', from: this.selfPeerId, env });
  }

  onEnvelope(handler) {
    this.envelopeHandler = handler;
  }

  onPeers(handler) {
    this.peersHandler = handler;
    handler(this.visible);
  }

  announce = () => {
    this.channel.postMessage({ k: 'hello', from: this.selfPeerId });
  };

  onWire = (event) => {
    const wire = event.data;
    if (!wire || typeof wire.from !== 'string' || wire.from === this.selfPeerId) return;
    this.presence.set(wire.from, Date.now());
    this.emitPeers();
    if (wire.k === 'env' && wire.env && isEnvelope(wire.env)) this.envelopeHandler(wire.env);
  };

  prune() {
    const cutoff = Date.now() - PRESENCE_TIMEOUT_MS;
    let changed = false;
    for (const [peerId, seenAt] of this.presence) {
      if (seenAt < cutoff) {
        this.presence.delete(peerId);
        changed = true;
      }
    }
    if (changed) this.emitPeers();
  }

  emitPeers() {
    const next = [...this.presence.keys()];
    if (next.length === this.visible.length && next.every((peerId, index) => peerId === this.visible[index])) {
      return;
    }
    this.visible = next;
    this.peersHandler(next);
  }
}
