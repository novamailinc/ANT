'use strict';
const assert = require('assert');
const net = require('net');
const { defaultSettings, allocateFreePorts, isPortFree } = require('../src/nodeproc');
function occupy(port) {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.once('error', reject);
    srv.listen(port, '127.0.0.1', () => resolve(srv));
  });
}
(async () => {
  const s = defaultSettings('/tmp');
  Object.assign(s, { peerPort: 29735, rpcPort: 21009, restPort: 28080, corePeerPort: 28444, coreRpcPort: 28443, zmqBlockPort: 29332, zmqTxPort: 29333 });
  const blockers = [];
  for (const p of [s.coreRpcPort, s.corePeerPort, s.restPort, s.peerPort]) blockers.push(await occupy(p));
  const changes = await allocateFreePorts(s);
  assert.ok(changes.coreRpcPort && changes.coreRpcPort.to !== 28443, 'core rpc moved');
  assert.ok(changes.corePeerPort && changes.restPort && changes.peerPort, 'occupied ports moved');
  for (const k of ['peerPort','rpcPort','restPort','corePeerPort','coreRpcPort','zmqBlockPort','zmqTxPort']) {
    assert.ok(await isPortFree(s[k]), k + ' free at ' + s[k]);
  }
  const ports = ['peerPort','rpcPort','restPort','corePeerPort','coreRpcPort','zmqBlockPort','zmqTxPort'].map((k) => s[k]);
  assert.strictEqual(new Set(ports).size, ports.length, 'ports unique');
  console.log('PASS port conflict allocation', JSON.stringify(changes));
  const clean = defaultSettings('/tmp');
  Object.assign(clean, { peerPort: 39735, rpcPort: 31009, restPort: 38080, corePeerPort: 38444, coreRpcPort: 38443, zmqBlockPort: 39332, zmqTxPort: 39333 });
  const none = await allocateFreePorts(clean);
  assert.strictEqual(Object.keys(none).length, 0, 'clean case keeps ports');
  console.log('PASS clean case keeps configured ports');
  blockers.forEach((b) => b.close());
  console.log('ALL PORT TESTS PASS');
})().catch((e) => { console.error('FAIL', e.message); process.exit(1); });
