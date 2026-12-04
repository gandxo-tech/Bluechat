import { isEnvelope, type Envelope } from '../protocol';
import type { Transport } from './types';

// Le Bluetooth n'existe pas dans un navigateur (pas d'émission périphérique, pas de relayage).
// L'application encapsulée sur Android expose le plugin natif `BleMesh` sous window.Capacitor ;
// ce fichier ne fait que traduire ses appels dans le contrat de transport.
interface NativeListener {
  remove: () => void | Promise<void>;
}

export interface BleMeshBridge {
  start(options: { peerId: string; alias: string }): Promise<void>;
  stop(): Promise<void>;
  broadcast(options: { payload: string }): Promise<void>;
  peers(): Promise<{ peers: string[] }>;
  addListener(event: string, handler: (data: unknown) => void): NativeListener | Promise<NativeListener>;
}

export function bleBridge(): BleMeshBridge | null {
  const host = window as unknown as { Capacitor?: { Plugins?: Record<string, unknown> } };
  const candidate = host.Capacitor?.Plugins?.['BleMesh'];
  return candidate && typeof candidate === 'object' ? (candidate as BleMeshBridge) : null;
}

export class BleTransport implements Transport {
  readonly kind = 'ble' as const;
  readonly label = 'Bluetooth — chaque téléphone relaie';

  private readonly listeners: NativeListener[] = [];
  private envelopeHandler: (env: Envelope) => void = () => {};
  private peersHandler: (peers: string[]) => void = () => {};

  constructor(
    private readonly self: { peerId: string; alias: string },
    private readonly bridge: BleMeshBridge,
  ) {}

  async start(): Promise<void> {
    const onEnvelope = (data: unknown): void => {
      const raw =
        typeof data === 'string'
          ? data
          : (data as { payload?: unknown } | null)?.payload;
      if (typeof raw !== 'string') return;
      try {
        const parsed: unknown = JSON.parse(raw);
        if (isEnvelope(parsed)) this.envelopeHandler(parsed);
      } catch {
        // Trame illisible : on l'ignore plutôt que de propager une erreur.
      }
    };

    const onPeers = (data: unknown): void => {
      const list = (data as { peers?: unknown } | null)?.peers;
      if (!Array.isArray(list)) return;
      this.peersHandler(list.filter((peerId): peerId is string => typeof peerId === 'string'));
    };

    this.listeners.push(await Promise.resolve(this.bridge.addListener('envelope', onEnvelope)));
    this.listeners.push(await Promise.resolve(this.bridge.addListener('peers', onPeers)));

    await this.bridge.start({ peerId: this.self.peerId, alias: this.self.alias });
    const initial = await this.bridge.peers();
    this.peersHandler(initial.peers);
  }

  async stop(): Promise<void> {
    for (const listener of this.listeners) await Promise.resolve(listener.remove());
    this.listeners.length = 0;
    await this.bridge.stop();
  }

  async broadcast(env: Envelope): Promise<void> {
    await this.bridge.broadcast({ payload: JSON.stringify(env) });
  }

  onEnvelope(handler: (env: Envelope) => void): void {
    this.envelopeHandler = handler;
  }

  onPeers(handler: (peers: string[]) => void): void {
    this.peersHandler = handler;
  }
}
