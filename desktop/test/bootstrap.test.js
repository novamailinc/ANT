'use strict';
const assert = require('assert');
const {
  parseBootstrapPeers, backoffMs, PeerConnector, recommendChannel, oneTapOpenChannel
} = require('../src/bootstrap');

const KEY = '02' + 'ab'.repeat(32);
const KEY2 = '03' + 'cd'.repeat(32);
let n = 0;
const eq = (a, b, msg) => { assert.strictEqual(a, b, msg); n++; };

(async () => {
  const peers = parseBootstrapPeers(KEY + '@127.0.0.1:19735\nbad line\n' + KEY + '@dup:1\n' + KEY2 + '@node.example:19735');
  eq(peers.length, 2, 'parse and dedupe');
  eq(peers[0].host, '127.0.0.1:19735');
  eq(parseBootstrapPeers('notakey@host:1').length, 0, 'bad key refused');
  eq(backoffMs(0), 5000); eq(backoffMs(2), 45000); eq(backoffMs(99), 300000, 'backoff capped');

  let attempts = 0;
  const flaky = new PeerConnector({
    peers: [{ pubkey: KEY, host: 'h:19735' }],
    connect: async () => { attempts++; if (attempts < 3) throw new Error('refused'); },
    listConnected: async () => (attempts >= 3 ? [{ pub_key: KEY }] : []),
    now: () => 0
  });
  await flaky.tick();
  eq(flaky.status().connected, 0, 'first attempt fails');
  eq(flaky.status().peers[0].failures, 1);
  flaky.state.get(KEY).nextTryAt = 0;
  await flaky.tick();
  flaky.state.get(KEY).nextTryAt = 0;
  const st = await flaky.tick();
  eq(st.connected, 1, 'reconnect succeeds after backoff');
  eq(st.peers[0].failures, 0, 'failures reset');

  const rec = recommendChannel({
    walletSats: '200000000', channels: [], pendingCount: 0,
    peers: [{ pubkey: KEY, host: 'h:19735', connected: true }], estFeeSats: 1000
  });
  eq(rec.needed, true); eq(rec.canOpen, true); eq(rec.reason, 'none');
  eq(rec.amountSats, '1000000', 'recommended 0.01 BTC in sats');
  eq(rec.sendAfterSats, '1000000'); eq(rec.receiveAfterSats, '0', 'no push gift');
  eq(rec.estFeeSats, '1000');

  const poor = recommendChannel({
    walletSats: '5000', channels: [], pendingCount: 0,
    peers: [{ pubkey: KEY, host: 'h:19735', connected: true }], estFeeSats: 1000
  });
  eq(poor.canOpen, false, 'cannot open without funds');

  const healthy = recommendChannel({
    walletSats: '200000000', pendingCount: 0, estFeeSats: 1000,
    channels: [{ active: true, local_balance: '500000', remote_balance: '500000', capacity: '1000000' }],
    peers: [{ pubkey: KEY, host: 'h:19735', connected: true }]
  });
  eq(healthy.needed, false); eq(healthy.reason, 'healthy');

  const low = recommendChannel({
    walletSats: '200000000', pendingCount: 0, estFeeSats: 1000,
    channels: [{ active: true, local_balance: '990000', remote_balance: '10000', capacity: '1000000' }],
    peers: [{ pubkey: KEY, host: 'h:19735', connected: true }]
  });
  eq(low.reason, 'low_receive'); eq(low.receiveAfterSats, '10000');

  let connectedTo = '';
  let openedWith = '';
  const result = await oneTapOpenChannel({
    amountSats: '1000000', peerPubkey: KEY, peerHost: 'h:19735',
    listConnected: async () => [],
    connect: async (pubkey, host) => { connectedTo = pubkey + '@' + host; },
    openChannel: async (pubkey, local, push) => { openedWith = pubkey + ':' + local + ':' + push; return { funding_txid_str: 'abc' }; }
  });
  eq(connectedTo, KEY + '@h:19735', 'one tap connects peer');
  eq(openedWith, KEY + ':1000000:0', 'one tap opens exact amount, no push');
  eq(result.fundingTxid, 'abc');

  await assert.rejects(
    oneTapOpenChannel({
      amountSats: '100', peerPubkey: KEY, peerHost: 'h:19735',
      listConnected: async () => [{ pub_key: KEY }],
      connect: async () => {}, openChannel: async () => ({})
    }),
    /below the minimum/
  );
  n++;
  console.log('PASS bootstrap tests', n, 'assertions');
})().catch((e) => { console.error('FAIL', e.message); process.exit(1); });
