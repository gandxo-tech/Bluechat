import { BleTransport, bleBridge } from './ble.js?v=4';
import { LoopbackTransport } from './loopback.js?v=4';

export function createTransport(self) {
  const bridge = bleBridge();
  if (bridge) return new BleTransport(self, bridge);
  return new LoopbackTransport(self.peerId);
}
