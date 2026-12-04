import type { Envelope } from '../protocol';

// Le mesh ne sait rien du Bluetooth : il reçoit et diffuse des enveloppes.
// `label` est affiché dans l'interface pour dire quel canal est réellement actif.
export interface Transport {
  readonly kind: 'ble' | 'loopback';
  readonly label: string;
  start(): Promise<void>;
  stop(): Promise<void>;
  broadcast(env: Envelope): Promise<void>;
  onEnvelope(handler: (env: Envelope) => void): void;
  onPeers(handler: (peers: string[]) => void): void;
}
