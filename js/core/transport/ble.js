import { isEnvelope } from '../protocol.js?v=11';

// Le Bluetooth n'existe pas dans un navigateur (pas d'émission périphérique, pas de relayage).
// L'application encapsulée sur Android expose le plugin natif `BleMesh` sous window.Capacitor ;
// ce fichier ne fait que traduire ses appels dans le contrat de transport.
export function bleBridge() {
  const host = window;
  const candidate = host.Capacitor?.Plugins?.['BleMesh'];
  return candidate && typeof candidate === 'object' ? candidate : null;
}

export class BleTransport {
  constructor(self, bridge) {
    this.kind = 'ble';
    this.label = 'Bluetooth — chaque téléphone relaie';
    this.self = self;
    this.bridge = bridge;
    this.listeners = [];
    this.envelopeHandler = () => {};
    this.peersHandler = () => {};
  }

  async start() {
    const onEnvelope = (data) => {
      const raw = typeof data === 'string' ? data : data?.payload;
      if (typeof raw !== 'string') return;
      try {
        const parsed = JSON.parse(raw);
        if (isEnvelope(parsed)) this.envelopeHandler(parsed);
      } catch {
        // Trame illisible : on l'ignore plutôt que de propager une erreur.
      }
    };

    const onPeers = (data) => {
      const list = data?.peers;
      if (!Array.isArray(list)) return;
      this.peersHandler(list.filter((peerId) => typeof peerId === 'string'));
    };

    this.listeners.push(await Promise.resolve(this.bridge.addListener('envelope', onEnvelope)));
    this.listeners.push(await Promise.resolve(this.bridge.addListener('peers', onPeers)));

    await this.bridge.start({ peerId: this.self.peerId, alias: this.self.alias });
    const initial = await this.bridge.peers();
    this.peersHandler(initial.peers);
  }

  async stop() {
    for (const listener of this.listeners) await Promise.resolve(listener.remove());
    this.listeners.length = 0;
    await this.bridge.stop();
  }

  async broadcast(env) {
    await this.bridge.broadcast({ payload: JSON.stringify(env) });
  }

  onEnvelope(handler) {
    this.envelopeHandler = handler;
  }

  onPeers(handler) {
    this.peersHandler = handler;
  }
}
