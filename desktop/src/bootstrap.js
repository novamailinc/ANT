'use strict';
/* Automatic peer connection and one tap channel logic.
   Pure and testable. The Electron main process owns the timer and the
   node clients, the renderer only shows quiet status and one confirm tap.
   Money is never moved silently: opening a channel always needs the user
   to confirm the exact BTC amount and estimated fee first. */

const MIN_CHANNEL_SATS = 20000n;
const RECOMMENDED_CHANNEL_SATS = 1000000n; // 0.01 BTC
const LOW_RECEIVE_SATS = 100000n; // 0.001 BTC
const FEE_RESERVE_SATS = 10000n;

function parseBootstrapPeers(input) {
  const lines = Array.isArray(input) ? input : String(input || '').split(/[\n,]+/);
  const peers = [];
  const seen = new Set();
  for (const raw of lines) {
    const text = String(raw || '').trim();
    if (!text) continue;
    const at = text.lastIndexOf('@');
    if (at <= 0) continue;
    const pubkey = text.slice(0, at).trim().toLowerCase();
    const host = text.slice(at + 1).trim();
    if (!/^(02|03)[0-9a-f]{64}$/.test(pubkey)) continue;
    if (!host || /\s/.test(host)) continue;
    if (seen.has(pubkey)) continue;
    seen.add(pubkey);
    peers.push({ pubkey, host });
  }
  return peers;
}

function formatBootstrapPeers(peers) {
  return (peers || []).map((p) => p.pubkey + '@' + p.host).join('\n');
}

/* Reconnect backoff per peer: 5s, 15s, 45s, then capped at 5 minutes. */
function backoffMs(failures) {
  const steps = [5000, 15000, 45000, 120000, 300000];
  return steps[Math.min(Math.max(failures, 0), steps.length - 1)];
}

class PeerConnector {
  constructor(opts) {
    this.peers = opts.peers || [];
    this.connect = opts.connect;
    this.listConnected = opts.listConnected;
    this.now = opts.now || (() => Date.now());
    this.state = new Map();
    for (const p of this.peers) {
      this.state.set(p.pubkey, { failures: 0, nextTryAt: 0, connecting: false, lastError: '', connected: false });
    }
  }
  setPeers(peers) {
    this.peers = peers || [];
    for (const p of this.peers) {
      if (!this.state.has(p.pubkey)) {
        this.state.set(p.pubkey, { failures: 0, nextTryAt: 0, connecting: false, lastError: '', connected: false });
      }
    }
  }
  async tick() {
    let connectedKeys = new Set();
    try {
      const list = await this.listConnected();
      connectedKeys = new Set((list || []).map((p) => String(p.pub_key || p.pubkey || '').toLowerCase()));
    } catch { /* node still starting, try again next tick */ }
    for (const peer of this.peers) {
      const st = this.state.get(peer.pubkey);
      st.connected = connectedKeys.has(peer.pubkey);
      if (st.connected) { st.failures = 0; st.lastError = ''; continue; }
      if (st.connecting || this.now() < st.nextTryAt) continue;
      st.connecting = true;
      try {
        await this.connect(peer.pubkey, peer.host);
        st.connected = true;
        st.failures = 0;
        st.lastError = '';
      } catch (e) {
        const msg = String((e && e.message) || e);
        if (/already connected/i.test(msg)) {
          st.connected = true; st.failures = 0; st.lastError = '';
        } else {
          st.failures += 1;
          st.lastError = msg;
          st.nextTryAt = this.now() + backoffMs(st.failures - 1);
        }
      } finally {
        st.connecting = false;
      }
    }
    return this.status();
  }
  status() {
    const peers = this.peers.map((p) => {
      const st = this.state.get(p.pubkey) || {};
      return {
        pubkey: p.pubkey, host: p.host,
        connected: !!st.connected, connecting: !!st.connecting,
        failures: st.failures || 0, lastError: st.lastError || ''
      };
    });
    return {
      known: peers.length,
      connected: peers.filter((p) => p.connected).length,
      connecting: peers.some((p) => p.connecting),
      peers
    };
  }
}

/* Channel recommendation. Amounts are satoshis as BigInt internally and
   strings at the edges, displayed in BTC by the renderer. No push amount
   is recommended: pushing gives your Bitcoin to the other side, so receive
   capacity starts at zero and grows as you spend. That is stated plainly. */
function recommendChannel(input) {
  const walletSats = BigInt(input.walletSats || 0);
  const channels = input.channels || [];
  const pending = input.pendingCount || 0;
  const peers = input.peers || [];
  const estFeeSats = BigInt(input.estFeeSats || 1000);
  const active = channels.filter((c) => c.active);
  const receiveSats = channels.reduce((sum, c) => sum + BigInt(c.remote_balance || 0), 0n);
  const sendSats = channels.reduce((sum, c) => sum + BigInt(c.local_balance || 0), 0n);

  let reason = '';
  if (pending > 0) reason = 'pending';
  else if (!channels.length) reason = 'none';
  else if (receiveSats < LOW_RECEIVE_SATS) reason = 'low_receive';
  else reason = 'healthy';

  const peer = peers.find((p) => p.connected) || peers[0] || null;
  const spendable = walletSats > estFeeSats + FEE_RESERVE_SATS
    ? walletSats - estFeeSats - FEE_RESERVE_SATS : 0n;
  let amountSats = RECOMMENDED_CHANNEL_SATS;
  if (spendable < amountSats) amountSats = spendable / 2n;
  if (amountSats > RECOMMENDED_CHANNEL_SATS) amountSats = RECOMMENDED_CHANNEL_SATS;

  const needed = reason === 'none' || reason === 'low_receive';
  const canOpen = needed && !!peer && amountSats >= MIN_CHANNEL_SATS;
  return {
    needed,
    canOpen,
    reason,
    peerPubkey: peer ? peer.pubkey : '',
    peerHost: peer ? peer.host : '',
    peerConnected: !!(peer && peer.connected),
    amountSats: amountSats.toString(),
    estFeeSats: estFeeSats.toString(),
    sendAfterSats: (sendSats + amountSats).toString(),
    receiveAfterSats: receiveSats.toString(),
    walletSats: walletSats.toString(),
    minChannelSats: MIN_CHANNEL_SATS.toString(),
    headline: reason === 'none'
      ? 'Open your first channel'
      : reason === 'low_receive'
        ? 'Add receive capacity'
        : reason === 'pending'
          ? 'Channel opening'
          : 'Channels look healthy',
    detail: reason === 'none'
      ? 'One tap connects you and opens a channel so you can send instantly on ANT. Receive capacity grows as you spend.'
      : reason === 'low_receive'
        ? 'Your receive capacity is low. A new channel adds send capacity now, and receive capacity grows as you spend.'
        : reason === 'pending'
          ? 'Waiting for confirmations. Your channel becomes active on its own.'
          : 'You have send and receive capacity ready.'
  };
}

/* One tap open: connect the recommended peer if needed, then open the
   channel for the exact amount the user confirmed. */
async function oneTapOpenChannel(opts) {
  const amountSats = BigInt(opts.amountSats || 0);
  if (amountSats < MIN_CHANNEL_SATS) {
    throw new Error('Channel size is below the minimum. Add Bitcoin to your wallet first.');
  }
  if (!opts.peerPubkey) throw new Error('No ANT peer is known yet. Add a bootstrap peer in Settings, Advanced.');
  let connected = false;
  try {
    const list = await opts.listConnected();
    connected = (list || []).some((p) =>
      String(p.pub_key || p.pubkey || '').toLowerCase() === opts.peerPubkey.toLowerCase());
  } catch { connected = false; }
  if (!connected) {
    if (!opts.peerHost) throw new Error('That peer is not connected and no address is known for it.');
    try {
      await opts.connect(opts.peerPubkey, opts.peerHost);
    } catch (e) {
      if (!/already connected/i.test(String((e && e.message) || e))) throw e;
    }
  }
  const opened = await opts.openChannel(opts.peerPubkey, amountSats.toString(), '0');
  return {
    fundingTxid: opened.funding_txid_str || opened.funding_txid || '',
    amountSats: amountSats.toString(),
    peerPubkey: opts.peerPubkey
  };
}

module.exports = {
  MIN_CHANNEL_SATS, RECOMMENDED_CHANNEL_SATS, LOW_RECEIVE_SATS,
  parseBootstrapPeers, formatBootstrapPeers, backoffMs,
  PeerConnector, recommendChannel, oneTapOpenChannel
};
