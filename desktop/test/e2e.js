'use strict';
// Full local regtest proof with two disposable operators.
// Seed words and passwords stay in memory and are never printed.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const { AntClient, CoreClient } = require('../src/antclient');
const { writeConfigs, NodeProc } = require('../src/nodeproc');
const money = require('../src/money');

const ROOT = process.env.ANT_DESKTOP_E2E_ROOT || '/tmp/ant_desktop_e2e';
const CORE_BIN = process.env.CORE_BIN;
const ANT_BIN = process.env.ANT_BIN;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function settingsFor(n, base) {
  return {
    alias: 'desktop_e2e_' + n,
    antBin: ANT_BIN, antcliBin: '', coreBin: CORE_BIN, coreCliBin: '',
    antDir: path.join(ROOT, 'node' + n, 'ant'),
    coreDir: path.join(ROOT, 'node' + n, 'bitcoin'),
    peerPort: base + 35, rpcPort: base + 9, restPort: base + 80,
    corePeerPort: base + 444, coreRpcPort: base + 443,
    zmqBlockPort: base + 932, zmqTxPort: base + 933,
    listenHost: '127.0.0.1', externalHost: '', attachOnly: false, setupDone: true
  };
}
async function waitFor(label, fn, timeoutMs) {
  const start = Date.now();
  let last = '';
  while (Date.now() - start < timeoutMs) {
    try { const v = await fn(); if (v) return v; } catch (e) { last = e.message; }
    await sleep(1500);
  }
  throw new Error(label + ' timed out. ' + last);
}

(async () => {
  fs.mkdirSync(ROOT, { recursive: true });
  const s1 = settingsFor(1, 19000);
  const s2 = settingsFor(2, 20000);
  // Core peer ports must let the two cores connect. Node 2 core dials node 1.
  writeConfigs(s1); writeConfigs(s2);
  for (const s of [s1, s2]) {
    const f = path.join(s.coreDir, 'bitcoin.conf');
    fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('disablewallet=1', 'disablewallet=0'));
  }
  const procs = new NodeProc(() => {});
  const core1 = new CoreClient(s1); const core2 = new CoreClient(s2);
  const ant1 = new AntClient(s1); const ant2 = new AntClient(s2);
  procs.start('core', CORE_BIN, ['-conf=' + path.join(s1.coreDir, 'bitcoin.conf')]);
  const procs2 = new NodeProc(() => {});
  procs2.start('core', CORE_BIN, ['-conf=' + path.join(s2.coreDir, 'bitcoin.conf')]);
  await waitFor('core1', async () => (await core1.chainInfo()).chain === 'regtest', 60000);
  await waitFor('core2', async () => (await core2.chainInfo()).chain === 'regtest', 60000);
  console.log('PASS both Bitcoin Core regtest nodes up');
  await core2.call('addnode', ['127.0.0.1:' + s1.corePeerPort, 'add']);
  // Mining wallet on core 1 only, regtest disposable.
  await core1.call('createwallet', ['miner']).catch(() => {});
  const mineAddr = await core1.walletCall('getnewaddress', ['', 'bech32']);
  await core1.call('generatetoaddress', [115, mineAddr]);
  await waitFor('core sync', async () => (await core2.chainInfo()).blocks >= 115, 60000);
  console.log('PASS mined and synced height', (await core1.chainInfo()).blocks);

  procs.start('ant', ANT_BIN, ['--configfile=' + path.join(s1.antDir, 'ant.conf')]);
  procs2.start('ant', ANT_BIN, ['--configfile=' + path.join(s2.antDir, 'ant.conf')]);
  await waitFor('ant1 wallet state', async () => (await ant1.state()).state === 'NON_EXISTING', 90000);
  await waitFor('ant2 wallet state', async () => (await ant2.state()).state === 'NON_EXISTING', 90000);
  console.log('PASS both ANT nodes reached wallet creation state');
  for (const [label, ant] of [['node1', ant1], ['node2', ant2]]) {
    const seed = await ant.genSeed();
    assert.strictEqual((seed.cipher_seed_mnemonic || []).length, 24);
    await ant.initWallet('desktop e2e password ' + label, seed.cipher_seed_mnemonic);
  }
  console.log('PASS wallets created with 24 word seeds, words never printed');
  await waitFor('ant1 active', async () => ['SERVER_ACTIVE', 'RPC_ACTIVE'].includes((await ant1.state()).state), 120000);
  await waitFor('ant2 active', async () => ['SERVER_ACTIVE', 'RPC_ACTIVE'].includes((await ant2.state()).state), 120000);
  const info1 = await ant1.getInfo(); const info2 = await ant2.getInfo();
  console.log('PASS identities', info1.identity_pubkey.slice(0, 12), info2.identity_pubkey.slice(0, 12));

  for (const ant of [ant1, ant2]) {
    const addr = (await ant.newAddress()).address;
    await core1.walletCall('sendtoaddress', [addr, 2]);
  }
  await core1.call('generatetoaddress', [6, mineAddr]);
  await waitFor('funding', async () => Number((await ant1.walletBalance()).confirmed_balance) > 0 &&
    Number((await ant2.walletBalance()).confirmed_balance) > 0, 90000);
  console.log('PASS wallets funded', (await ant1.walletBalance()).confirmed_balance, (await ant2.walletBalance()).confirmed_balance);

  await waitFor('wallet sync', async () => (await ant1.getInfo()).wallet_synced && (await ant2.getInfo()).wallet_synced, 180000);
  console.log('PASS wallets fully synced');
  await ant1.connectPeer(info2.identity_pubkey, '127.0.0.1:' + s2.peerPort);
  await waitFor('peer', async () => ((await ant1.peers()).peers || []).length >= 1, 60000);
  console.log('PASS peer connected');
  const opened = await ant1.openChannel(info2.identity_pubkey, 10000000, 5000000);
  console.log('PASS channel funding submitted', String(opened.funding_txid_str || '').slice(0, 16));
  await core1.call('generatetoaddress', [6, mineAddr]);
  await waitFor('channel active both sides', async () => {
    const x = await ant1.getInfo(); const y = await ant2.getInfo();
    return x.num_peers >= 1 && y.num_peers >= 1 &&
      x.num_active_channels >= 1 && y.num_active_channels >= 1;
  }, 180000);
  console.log('PASS channel active');
  await waitFor('graph synced both sides', async () => {
    const x = await ant1.getInfo(); const y = await ant2.getInfo();
    return x.synced_to_graph && y.synced_to_graph && x.synced_to_chain && y.synced_to_chain;
  }, 180000);
  await sleep(5000);
  console.log('PASS graph synced both sides');

  const inv = await ant2.addInvoice(money.parseBtcToSatsNumber('0.001'), 'ANT Desktop e2e payment', 3600);
  assert.ok(inv.payment_request.startsWith('antbcrt'));
  const decoded = await ant1.decodeInvoice(inv.payment_request);
  assert.strictEqual(String(decoded.num_satoshis), '100000');
  assert.strictEqual(money.formatBtc(decoded.num_satoshis), '0.001 BTC');
  console.log('PASS invoice amount displays as', money.formatBtc(decoded.num_satoshis));
  const paid = await ant1.payInvoice(inv.payment_request, 100);
  assert.strictEqual(paid.status, 'SUCCEEDED', JSON.stringify(paid).slice(0, 300));
  console.log('PASS invoice paid amount 100000 fee', paid.fee_sat);
  const inv2 = await ant1.addInvoice(money.parseBtcToSatsNumber('0.0005'), 'ANT Desktop e2e return payment', 3600);
  const paid2 = await ant2.payInvoice(inv2.payment_request, 100);
  assert.strictEqual(paid2.status, 'SUCCEEDED');
  console.log('PASS return payment succeeded fee', paid2.fee_sat);

  const backup = await ant1.exportBackup();
  assert.ok(backup.multi_chan_backup);
  const towers = await ant1.watchtowerTowers().catch((e) => ({ error: e.message }));
  const stats = await ant1.watchtowerStats().catch((e) => ({ error: e.message }));
  console.log('PASS backup export, watchtower towers', (towers.towers || []).length, 'stats backups', stats.num_backups);
  const sendAddr = (await ant2.newAddress()).address;
  const sent = await ant1.sendCoins(sendAddr, 50000, 2);
  assert.ok(sent.txid);
  await core1.call('generatetoaddress', [2, mineAddr]);
  console.log('PASS onchain send broadcast', String(sent.txid).slice(0, 16));

  const finalInfo = await ant1.getInfo();
  const finalChans = (await ant1.channels()).channels || [];
  console.log('FINAL height', finalInfo.block_height, 'peers', finalInfo.num_peers,
    'channels', finalChans.length,
    'local', money.formatBtc(finalChans[0] && finalChans[0].local_balance),
    'remote', money.formatBtc(finalChans[0] && finalChans[0].remote_balance),
    'capacity', money.formatBtc(finalChans[0] && finalChans[0].capacity));
  fs.writeFileSync(path.join(ROOT, 'settings_node1.json'), JSON.stringify(
    Object.assign({}, s1, { attachOnly: true }), null, 2));
  fs.writeFileSync(path.join(ROOT, 'pids.json'), JSON.stringify({
    core1: procs.children.core && procs.children.core.pid,
    ant1: procs.children.ant && procs.children.ant.pid,
    core2: procs2.children.core && procs2.children.core.pid,
    ant2: procs2.children.ant && procs2.children.ant.pid
  }));
  console.log('ALL E2E TESTS PASS');
  process.exit(0);
})().catch((e) => { console.error('FAIL', e.message); process.exit(1); });
