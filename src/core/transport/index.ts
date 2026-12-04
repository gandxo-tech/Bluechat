import { BleTransport, bleBridge } from './ble';
import { LoopbackTransport } from './loopback';
import type { Transport } from './types';

export type { Transport } from './types';

export function createTransport(self: { peerId: string; alias: string }): Transport {
  const bridge = bleBridge();
  if (bridge) return new BleTransport(self, bridge);
  return new LoopbackTransport(self.peerId);
}
