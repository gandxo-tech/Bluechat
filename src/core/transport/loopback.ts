import { isEnvelope, type Envelope } from '../protocol';
import type { Transport } from './types';

interface Wire {
  k: 'hello' | 'env';
  from: string;
  env?: Envelope;
}

// Démonstration et développement : deux onglets sur la même machine se voient
// et s'échangent les mêmes enveloppes que le ferait le Bluetooth.
const CHANNEL = 'bluechat.loopback.v1';
const HEARTBEAT_MS = 1500;
const PRESENCE_TIMEOUT_MS = 6000;

export class LoopbackTransport implements Transport {
  readonly kind = 'loopback' as const;
  readonly label = 'Démo locale — deux onglets';

  private readonly channel = new BroadcastChannel(CHANNEL);
  private readonly presence = new Map<string, number>();
  private visible: string[] = [];
  private envelopeHandler: (env: Envelope) => void = () => {};
  private peersHandler: (peers: string[]) => void = () => {};
  private timer: number | undefined;

  constructor(private readonly selfPeerId: string) {}

  async start(): Promise<void> {
    this.channel.addEventListener('message', this.onWire);
    this.announce();
    this.timer = window.setInterval(() => {
      this.announce();
      this.prune();
    }, HEARTBEAT_MS);
  }

  async stop(): Promise<void> {
    if (this.timer !== undefined) window.clearInterval(this.timer);
    this.channel.removeEventListener('message', this.onWire);
    this.channel.close();
    this.presence.clear();
    this.visible = [];
    this.peersHandler([]);
  }

  async broadcast(env: Envelope): Promise<void> {
    this.channel.postMessage({ k: 'env', from: this.selfPeerId, env } satisfies Wire);
  }

  onEnvelope(handler: (env: Envelope) => void): void {
    this.envelopeHandler = handler;
  }

  onPeers(handler: (peers: string[]) => void): void {
    this.peersHandler = handler;
    handler(this.visible);
  }

  private readonly announce = (): void => {
    this.channel.postMessage({ k: 'hello', from: this.selfPeerId } satisfies Wire);
  };

  private readonly onWire = (event: MessageEvent<Wire>): void => {
    const wire = event.data;
    if (!wire || typeof wire.from !== 'string' || wire.from === this.selfPeerId) return;
    this.presence.set(wire.from, Date.now());
    this.emitPeers();
    if (wire.k === 'env' && wire.env && isEnvelope(wire.env)) this.envelopeHandler(wire.env);
  };

  private prune(): void {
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

  private emitPeers(): void {
    this.visible = [...this.presence.keys()];
    this.peersHandler(this.visible);
  }
}
