import { BleTransport, bleBridge } from './ble.js?v=11';
import { LoopbackTransport } from './loopback.js?v=11';

export function createTransport(self) {
  const bridge = bleBridge();
  if (bridge) return new BleTransport(self, bridge);
  return new LoopbackTransport(self.peerId);
}
