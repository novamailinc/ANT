'use strict';
/* Live proof for automatic peer connection and one tap channel.
   Mode setup: two disposable operators, funded, no peer connection and no
   channel. The desktop app must connect the bootstrap peer by itself.
   Mode finish: verify the app connected the peer, mine confirmations for
   the one tap channel, wait for active both sides, pay an invoice.
   Seed words and passwords stay in memory and are never printed. */
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const { AntClient, CoreClient } = require('../src/antclient');
const { writeConfigs } = require('../src/nodeproc');
const { spawn } = require('child_process');
function startDetached(bin, args) {
  const child = spawn(bin, args, { detached: true, stdio: 'ignore' });
  child.unref();
  return child;
}
const money = require('../src/money');

const ROOT = process.env.ANT_DESKTOP_ONETAP_ROOT || '/tmp/ant_desktop_onetap';
const CORE_BIN = process.env.CORE_BIN;
const ANT_BIN = process.env.ANT_BIN;
const MODE = process.argv[2] || 'setup';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function settingsFor(n, base) {
  return {
    alias: 'desktop_onetap_' + n,
    antBin: ANT_BIN, antcliBin: '', coreBin: CORE_BIN, coreCliBin: '',
    antDir: path.join(ROOT, 'node' + n, 'ant'),
    coreDir: path.join(ROOT, 'node' + n, 'bitcoin'),
    peerPort: base + 35, rpcPort: base + 9, restPort: base + 80,
    corePeerPort: base + 444, coreRpcPort: base + 443,
    zmqBlockPort: base + 932, zmqTxPort: base + 933,
    listenHost: '127.0.0.1', externalHost: '', attachOnly: false,
    setupDone: true, bootstrapPeers: []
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
function loadState() {
  return JSON.parse(fs.readFileSync(path.join(ROOT, 'state.json'), 'utf8'));
}

async function setup() {
  fs.mkdirSync(ROOT, { recursive: true });
  const s1 = settingsFor(1, 21000);
  const s2 = settingsFor(2, 22000);
  writeConfigs(s1); writeConfigs(s2);
  for (const s of [s1, s2]) {
    const f = path.join(s.coreDir, 'bitcoin.conf');
    fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('disablewallet=1', 'disablewallet=0'));
  }
  const procs = {}; const procs2 = {};
  const core1 = new CoreClient(s1); const core2 = new CoreClient(s2);
  const ant1 = new AntClient(s1); const ant2 = new AntClient(s2);
  procs.core = startDetached(CORE_BIN, ['-conf=' + path.join(s1.coreDir, 'bitcoin.conf')]);
  procs2.core = startDetached(CORE_BIN, ['-conf=' + path.join(s2.coreDir, 'bitcoin.conf')]);
  await waitFor('core1', async () => (await core1.chainInfo()).chain === 'regtest', 60000);
  await waitFor('core2', async () => (await core2.chainInfo()).chain === 'regtest', 60000);
  await core2.call('addnode', ['127.0.0.1:' + s1.corePeerPort, 'add']);
  await core1.call('createwallet', ['miner']).catch(() => {});
  const mineAddr = await core1.walletCall('getnewaddress', ['', 'bech32']);
  await core1.call('generatetoaddress', [115, mineAddr]);
  await waitFor('core sync', async () => (await core2.chainInfo()).blocks >= 115, 60000);
  console.log('PASS cores synced height', (await core1.chainInfo()).blocks);

  procs.ant = startDetached(ANT_BIN, ['--configfile=' + path.join(s1.antDir, 'ant.conf')]);
  procs2.ant = startDetached(ANT_BIN, ['--configfile=' + path.join(s2.antDir, 'ant.conf')]);
  await waitFor('ant1 wallet state', async () => (await ant1.state()).state === 'NON_EXISTING', 90000);
  await waitFor('ant2 wallet state', async () => (await ant2.state()).state === 'NON_EXISTING', 90000);
  for (const [label, ant] of [['node1', ant1], ['node2', ant2]]) {
    const seed = await ant.genSeed();
    assert.strictEqual((seed.cipher_seed_mnemonic || []).length, 24);
    await ant.initWallet('desktop onetap password ' + label, seed.cipher_seed_mnemonic);
  }
  await waitFor('ant1 active', async () => ['SERVER_ACTIVE', 'RPC_ACTIVE'].includes((await ant1.state()).state), 120000);
  await waitFor('ant2 active', async () => ['SERVER_ACTIVE', 'RPC_ACTIVE'].includes((await ant2.state()).state), 120000);
  const info1 = await ant1.getInfo(); const info2 = await ant2.getInfo();
  for (const ant of [ant1, ant2]) {
    const addr = (await ant.newAddress()).address;
    await core1.walletCall('sendtoaddress', [addr, 2]);
  }
  await core1.call('generatetoaddress', [6, mineAddr]);
  await waitFor('funding', async () => Number((await ant1.walletBalance()).confirmed_balance) > 0 &&
    Number((await ant2.walletBalance()).confirmed_balance) > 0, 90000);
  await waitFor('wallet sync', async () => (await ant1.getInfo()).wallet_synced && (await ant2.getInfo()).wallet_synced, 180000);
  const peersBefore = ((await ant1.peers()).peers || []).length;
  const chansBefore = ((await ant1.channels()).channels || []).length;
  assert.strictEqual(peersBefore, 0, 'no peer before app opens');
  assert.strictEqual(chansBefore, 0, 'no channel before one tap');
  console.log('PASS funded, peers', peersBefore, 'channels', chansBefore,
    'wallet', money.formatBtc((await ant1.walletBalance()).confirmed_balance));

  const bootstrap = [info2.identity_pubkey + '@127.0.0.1:' + s2.peerPort];
  fs.writeFileSync(path.join(ROOT, 'settings_node1.json'), JSON.stringify(
    Object.assign({}, s1, { attachOnly: true, bootstrapPeers: bootstrap }), null, 2));
  fs.writeFileSync(path.join(ROOT, 'state.json'), JSON.stringify({
    s1, s2, mineAddr,
    pubkey1: info1.identity_pubkey, pubkey2: info2.identity_pubkey,
    pids: {
      core1: procs.core && procs.core.pid,
      ant1: procs.ant && procs.ant.pid,
      core2: procs2.core && procs2.core.pid,
      ant2: procs2.ant && procs2.ant.pid
    }
  }, null, 2));
  console.log('PASS setup complete, app settings written with bootstrap peer');
  process.exit(0);
}

async function finish() {
  const state = loadState();
  const core1 = new CoreClient(state.s1);
  const ant1 = new AntClient(state.s1); const ant2 = new AntClient(state.s2);
  const peers = (await ant1.peers()).peers || [];
  assert.ok(peers.length >= 1, 'app auto connected bootstrap peer');
  assert.strictEqual(peers[0].pub_key, state.pubkey2);
  console.log('PASS app auto connected peer', peers.length);
  const pending = await ant1.pendingChannels();
  const chans = (await ant1.channels()).channels || [];
  const pendingOpen = (pending.pending_open_channels || []).length;
  assert.ok(pendingOpen >= 1 || chans.length >= 1, 'one tap channel submitted');
  console.log('PASS one tap channel submitted, pending', pendingOpen, 'channels', chans.length);
  await core1.call('generatetoaddress', [6, state.mineAddr]);
  await waitFor('channel active both sides', async () => {
    const x = await ant1.getInfo(); const y = await ant2.getInfo();
    return x.num_active_channels >= 1 && y.num_active_channels >= 1;
  }, 180000);
  console.log('PASS channel active both sides');
  await waitFor('graph synced', async () => {
    const x = await ant1.getInfo(); const y = await ant2.getInfo();
    return x.synced_to_graph && y.synced_to_graph && x.synced_to_chain && y.synced_to_chain;
  }, 180000);
  await sleep(5000);
  const inv = await ant2.addInvoice(money.parseBtcToSatsNumber('0.001'), 'ANT Desktop one tap payment', 3600);
  const paid = await ant1.payInvoice(inv.payment_request, 1000);
  assert.strictEqual(paid.status, 'SUCCEEDED', JSON.stringify(paid).slice(0, 300));
  console.log('PASS payment succeeded amount', money.formatBtc(100000), 'fee sats', paid.fee_sat);
  const finalChans = (await ant1.channels()).channels || [];
  const info = await ant1.getInfo();
  console.log('FINAL height', info.block_height, 'peers', info.num_peers,
    'active channels', info.num_active_channels,
    'capacity', money.formatBtc(finalChans[0] && finalChans[0].capacity),
    'send capacity', money.formatBtc(finalChans[0] && finalChans[0].local_balance),
    'receive capacity', money.formatBtc(finalChans[0] && finalChans[0].remote_balance),
    'wallet', money.formatBtc((await ant1.walletBalance()).confirmed_balance));
  console.log('ALL ONE TAP TESTS PASS');
}

(MODE === 'finish' ? finish() : setup()).catch((e) => {
  console.error('FAIL', e.message);
  process.exit(1);
});
