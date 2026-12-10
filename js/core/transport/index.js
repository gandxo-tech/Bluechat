import { BleTransport, bleBridge } from './ble.js?v=8';
import { LoopbackTransport } from './loopback.js?v=8';

export function createTransport(self) {
  const bridge = bleBridge();
  if (bridge) return new BleTransport(self, bridge);
  return new LoopbackTransport(self.peerId);
}
