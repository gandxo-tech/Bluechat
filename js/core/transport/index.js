import { BleTransport, bleBridge } from './ble.js';
import { LoopbackTransport } from './loopback.js';

export function createTransport(self) {
  const bridge = bleBridge();
  if (bridge) return new BleTransport(self, bridge);
  return new LoopbackTransport(self.peerId);
}
