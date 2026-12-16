'use strict';
const api = window.antDesktop;
const M = window.AntMoney;
const $ = (s, r) => (r || document).querySelector(s);
const esc = (v) => String(v === undefined || v === null ? '' : v)
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const btc = (sats) => M.formatBtc(sats || 0);
const btcFixed = (sats) => M.formatBtcFixed(sats || 0);

let screen = 'home';
let status = null;
let activity = null;
let channelsData = null;
let peersData = null;
let seedWords = null;
let receiveAddress = '';
let receiveError = '';
let createdInvoice = '';
let busy = false;
let recData = null;
let addressesData = null;
let qrCache = {};
let openQrAddress = '';
let oneTapError = '';
let oneTapBusy = false;
/* Wallet create and unlock stability. The status poll must never wipe
   the tick box, the password fields, focus, or an error message while
   the person is setting up. Poll renders are skipped on gate screens
   unless the gate itself changes, and every render preserves form
   state as a second line of defence. Passwords live only in the DOM
   fields and in the transient capture object during a render. */
let createErrorMsg = '';
let unlockErrorMsg = '';
let seedConfirmChecked = false;
let generatingSeed = false;
let creatingWallet = false;
let unlockingWallet = false;
let formDirty = false;
let lastGateKey = null;
let walletOpened = false;

const NAV = [
  ['home', '⌂', 'Home'],
  ['activity', '≡', 'Activity'],
  ['channels', '⇄', 'Channels'],
  ['addresses', '✉', 'Addresses'],
  ['advanced', '⚙', 'Advanced'],
  ['settings', '☰', 'Settings']
];

function toast(msg) {
  const el = document.createElement('div');
  el.className = 'toast';
  el.textContent = msg;
  $('#toastRoot').appendChild(el);
  setTimeout(() => el.remove(), 5200);
}
async function call(fn, arg) {
  const r = await fn(arg || {});
  if (!r || !r.ok) throw new Error((r && r.error) || 'Something went wrong.');
  return r.data;
}
function confirmModal(title, body, actionLabel) {
  return new Promise((resolve) => {
    const root = $('#modalRoot');
    root.innerHTML = '<div class="modalBack"><div class="modal"><h1 style="font-size:22px">' + esc(title) +
      '</h1><p class="sub">' + esc(body) + '</p><div class="actions">' +
      '<button class="btn" id="modalYes">' + esc(actionLabel) + '</button>' +
      '<button class="btn secondary" id="modalNo">Cancel</button></div></div></div>';
    $('#modalYes').onclick = () => { root.innerHTML = ''; resolve(true); };
    $('#modalNo').onclick = () => { root.innerHTML = ''; resolve(false); };
  });
}

function balances() {
  const w = (status && status.walletBalance) || {};
  const c = (status && status.channelBalance) || {};
  const onchain = BigInt(w.confirmed_balance || 0);
  const pending = BigInt(w.unconfirmed_balance || 0);
  const chan = BigInt((c.local_balance && c.local_balance.sat) || c.balance || 0);
  return { onchain, pending, chan, total: onchain + chan };
}
function fiat(sats) {
  const price = status && status.price;
  const currency = (status && status.currency) || 'USD';
  if (!price || price.unavailable) return null;
  const rate = currency === 'NGN' ? price.ngn : price.usd;
  if (!(rate > 0)) return null;
  const v = (Number(BigInt(sats || 0)) / 100000000) * rate;
  const sym = currency === 'NGN' ? '₦' : '$';
  return sym + v.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' ' + currency;
}
function fiatLine(sats) {
  const f = fiat(sats);
  if (f) return '<div class="fiatLine">≈ ' + f + '</div>';
  return '<div class="fiatLine muted">Bitcoin price unavailable right now</div>';
}
function priceLine() {
  const price = status && status.price;
  const currency = (status && status.currency) || 'USD';
  if (!price || price.unavailable) return '';
  const rate = currency === 'NGN' ? price.ngn : price.usd;
  if (!(rate > 0)) return '';
  const sym = currency === 'NGN' ? '₦' : '$';
  return '<div class="muted smallText">1 BTC ≈ ' + sym +
    rate.toLocaleString('en-US', { maximumFractionDigits: 0 }) + ' ' + currency +
    ' · ' + esc(price.source || '') + '</div>';
}
async function qrImg(text, cls) {
  if (!text) return '';
  if (!qrCache[text]) {
    try { qrCache[text] = (await call(api.qr, { text })).dataUrl; }
    catch { return '<div class="error">QR code could not be created.</div>'; }
  }
  return '<img class="qrImg ' + (cls || '') + '" alt="QR code" src="' + qrCache[text] + '">';
}
function syncLabel() {
  if (!status) return ['Starting', ''];
  if (status.startupError) return [status.startupError, 'bad'];
  const info = status.info;
  if (info && info.synced_to_chain && info.synced_to_graph) return ['Synced · block ' + info.block_height, 'ok'];
  if (status.antState === 'NON_EXISTING') return ['Create your wallet', ''];
  if (status.antState && status.antState !== 'SERVER_ACTIVE' && status.antState !== 'RPC_ACTIVE') return ['Unlock your wallet', ''];
  if (info) return ['Syncing · block ' + (info.block_height || 0), ''];
  if (status.core) return ['Syncing · block ' + (status.core.blocks || 0), ''];
  return ['Starting', ''];
}
function renderNav() {
  $('#nav').innerHTML = NAV.map(([id, ico, label]) =>
    '<button class="navBtn' + (screen === id ? ' active' : '') + '" data-nav="' + id + '">' +
    '<span class="ico">' + ico + '</span>' + label + '</button>').join('');
  document.querySelectorAll('[data-nav]').forEach((b) => {
    b.onclick = () => show(b.dataset.nav);
  });
  const [label, cls] = syncLabel();
  $('#syncStatus').innerHTML = '<span class="dot ' + cls + '"></span><span>' + esc(label) + '</span>';
}
function activityRows(items, limit) {
  if (!items || !items.length) return '<div class="empty">No activity yet. Send or receive Bitcoin to get started.</div>';
  return items.slice(0, limit || 50).map((it) => {
    const sign = it.amount > 0n ? '+' : '';
    return '<div class="row"><div class="rowMain"><div class="rowTitle">' + esc(it.title) + '</div>' +
      '<div class="rowSub">' + esc(it.sub) + '</div></div>' +
      '<div class="amt' + (it.amount > 0n ? ' pos' : '') + '">' + sign + btc(it.amount) +
      '<small>' + esc(it.when) + '</small></div></div>';
  }).join('');
}
function fmtTime(sec) {
  if (!sec) return '';
  const d = new Date(Number(sec) * 1000);
  return d.toLocaleDateString() + ' ' + d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}
async function loadActivity() {
  const [payments, invoices, txs] = await Promise.all([
    call(api.payments).catch(() => ({ payments: [] })),
    call(api.invoices).catch(() => ({ invoices: [] })),
    call(api.transactions).catch(() => ({ transactions: [] }))
  ]);
  const items = [];
  for (const p of payments.payments || []) {
    items.push({
      title: p.status === 'SUCCEEDED' ? 'Payment sent' : 'Payment ' + String(p.status || '').toLowerCase(),
      sub: p.payment_request ? 'ANT payment' : 'ANT payment',
      amount: -BigInt(p.value_sat || p.value || 0),
      when: fmtTime(p.creation_time_ns ? Math.floor(Number(p.creation_time_ns) / 1e9) : p.creation_date),
      sort: Number(p.creation_time_ns || 0) / 1e9 || Number(p.creation_date || 0)
    });
  }
  for (const inv of invoices.invoices || []) {
    if (inv.state !== 'SETTLED') continue;
    items.push({
      title: 'Payment received',
      sub: inv.memo || 'ANT payment',
      amount: BigInt(inv.amt_paid_sat || inv.value || 0),
      when: fmtTime(inv.settle_date),
      sort: Number(inv.settle_date || 0)
    });
  }
  for (const tx of txs.transactions || []) {
    const amt = BigInt(tx.amount || 0);
    items.push({
      title: amt >= 0n ? 'Bitcoin received' : 'Bitcoin sent',
      sub: (tx.num_confirmations || 0) + ' confirmations',
      amount: amt,
      when: fmtTime(tx.time_stamp),
      sort: Number(tx.time_stamp || 0)
    });
  }
  items.sort((a, b) => b.sort - a.sort);
  activity = items;
  return items;
}

function peerLine() {
  const ps = (status && status.peerStatus) || { known: 0, connected: 0, connecting: false };
  if (!ps.known) return 'No ANT peers known yet';
  if (ps.connected > 0) return ps.connected + (ps.connected === 1 ? ' ANT peer connected' : ' ANT peers connected');
  if (ps.connecting) return 'Connecting to ANT peers';
  return 'Reconnecting to ANT peers';
}
function homeHtml() {
  const b = balances();
  const info = (status && status.info) || {};
  return '<div class="wrap">' +
    '<div class="card balanceCard"><div class="balanceLabel">Total balance</div>' +
    '<div class="balanceBig">' + M.satsToBtc(b.total) + ' <small>BTC</small></div>' +
    fiatLine(b.total) + priceLine() +
    '<div class="currencyRow"><label class="inlineLabel">Currency</label>' +
    '<select id="currencySelect"><option value="USD"' + (((status && status.currency) || 'USD') === 'USD' ? ' selected' : '') + '>USD</option>' +
    '<option value="NGN"' + (((status && status.currency) || 'USD') === 'NGN' ? ' selected' : '') + '>NGN</option></select></div>' +
    '<div class="balanceSplit"><div>Bitcoin wallet<b>' + btc(b.onchain) + '</b></div>' +
    '<div>Channels<b>' + btc(b.chan) + '</b></div>' +
    (b.pending !== 0n ? '<div>Pending<b>' + btc(b.pending) + '</b></div>' : '') +
    '<div>Channels open<b>' + (info.num_active_channels || 0) + '</b></div>' +
    '<div>Network<b>' + esc(peerLine()) + '</b></div></div>' +
    '<div class="actions"><button class="btn" id="goSend">Send</button>' +
    '<button class="btn secondary" id="goReceive">Receive</button></div></div>' +
    '<div class="card"><div class="flexBetween"><p class="sectionTitle">Recent activity</p>' +
    '<button class="btn ghost" id="goActivity">View all</button></div>' +
    '<div id="homeActivity">' + (activity ? activityRows(activity, 6) : '<div class="empty">Loading activity</div>') + '</div></div></div>';
}
function sendHtml() {
  return '<div class="wrap"><h1>Send</h1><p class="sub">Pay an ANT payment request or send Bitcoin to an address.</p>' +
    '<div class="card"><div id="sendError"></div>' +
    '<label>Payment request or Bitcoin address</label><textarea id="sendDest" placeholder="Paste a payment request or a Bitcoin address"></textarea>' +
    '<label>Amount in BTC, for Bitcoin address payments</label><input id="sendAmount" inputmode="decimal" placeholder="0.001">' +
    '<div class="actions"><button class="btn" id="sendReview">Review payment</button>' +
    '<button class="btn secondary" id="sendBack">Back</button></div>' +
    '<div id="sendReviewBox"></div></div></div>';
}
function receiveHtml() {
  return '<div class="wrap"><h1>Receive</h1><p class="sub">Share your Bitcoin address, or create a payment request for an exact amount.</p>' +
    '<div class="card"><p class="sectionTitle">Bitcoin address</p><div id="recvError"></div>' +
    (receiveAddress
      ? '<div class="qrBox" id="recvQr"></div><p class="mono" id="recvAddress">' + esc(receiveAddress) + '</p>'
      : receiveError
        ? '<div class="error">' + esc(receiveError) + '</div><p class="muted">Your wallet may still be starting, locked, or not created yet. Use Home to create or unlock it, then return here.</p>'
        : '<p class="mono" id="recvAddress">Loading address</p>') +
    '<div class="actions"><button class="btn small" id="copyAddress">Copy address</button>' +
    '<button class="btn ghost" id="saveAddressQr">Save QR image</button>' +
    '<button class="btn ghost" id="newAddress">New address</button>' +
    '<button class="btn ghost" id="goAddresses">All addresses</button></div></div>' +
    '<div class="card"><p class="sectionTitle">Payment request</p>' +
    '<label>Amount in BTC</label><input id="invAmount" inputmode="decimal" placeholder="0.001">' +
    '<label>Note, optional</label><input id="invMemo" placeholder="What is this for">' +
    '<div class="actions"><button class="btn" id="createInvoice">Create payment request</button></div>' +
    (createdInvoice ? '<div class="qrBox" id="invQr"></div><p class="mono">' + esc(createdInvoice) + '</p><div class="actions"><button class="btn small" id="copyInvoice">Copy payment request</button><button class="btn ghost" id="saveInvoiceQr">Save QR image</button></div>' : '') +
    '</div></div>';
}
function addressesHtml() {
  const list = addressesData || [];
  const rows = list.length ? list.map((a, i) =>
    '<div class="addrRow"><div class="rowMain">' +
    '<div class="rowTitle">' + esc(a.label || ('Address ' + (i + 1))) + '</div>' +
    '<div class="rowSub mono">' + esc(a.address) + '</div>' +
    '<div class="rowSub">Received ' + btc(a.receivedSats || 0) +
    (fiat(a.receivedSats || 0) ? ' · ≈ ' + fiat(a.receivedSats || 0) : '') + '</div>' +
    '<div class="addrTools"><input class="labelInput" data-label-for="' + esc(a.address) + '" placeholder="Label, for example Shop" value="' + esc(a.label || '') + '">' +
    '<button class="btn ghost" data-save-label="' + esc(a.address) + '">Save label</button>' +
    '<button class="btn ghost" data-copy-addr="' + esc(a.address) + '">Copy</button>' +
    '<button class="btn ghost" data-qr-addr="' + esc(a.address) + '">' + (openQrAddress === a.address ? 'Hide QR' : 'QR') + '</button></div>' +
    (openQrAddress === a.address ? '<div class="qrBox" id="addrQr"></div>' : '') +
    '</div></div>').join('')
    : '<div class="empty">No addresses yet. Create your first address below.</div>';
  return '<div class="wrap"><h1>Addresses</h1>' +
    '<p class="sub">Many Bitcoin addresses, one wallet, one seed. Use a fresh address for each payment so people cannot link your payments together.</p>' +
    '<div class="card"><div id="addrError"></div>' + rows +
    '<div class="actions"><button class="btn" id="createAddress">Create new address</button></div></div></div>';
}
function channelsHtml() {
  const chans = (channelsData && channelsData.channels && channelsData.channels.channels) || [];
  const pending = (channelsData && channelsData.pending) || {};
  const pendingRows = [].concat(pending.pending_open_channels || [], pending.pending_closing_channels || [], pending.pending_force_closing_channels || []);
  let rows = '';
  if (!chans.length && !pendingRows.length) {
    rows = '<div class="empty">No channels yet. Open a channel to send and receive instantly on ANT.</div>';
  }
  rows += chans.map((c) => {
    const local = BigInt(c.local_balance || 0);
    const remote = BigInt(c.remote_balance || 0);
    const cap = BigInt(c.capacity || 0);
    const pct = cap > 0n ? Number(local * 100n / cap) : 0;
    const parts = String(c.channel_point || '').split(':');
    return '<div class="row"><div class="rowMain"><div class="rowTitle">' + btc(cap) + ' channel</div>' +
      '<div class="rowSub">You can send ' + btc(local) + ' · You can receive ' + btc(remote) + '</div>' +
      '<div class="bar"><div class="barFill" style="width:' + pct + '%"></div></div></div>' +
      '<span class="pill ' + (c.active ? 'ok' : 'warn') + '">' + (c.active ? 'Active' : 'Inactive') + '</span>' +
      '<button class="btn ghost" data-close="' + esc(parts[0]) + ':' + esc(parts[1] || 0) + '">Close</button></div>';
  }).join('');
  rows += pendingRows.map((p) => {
    const c = p.channel || p;
    return '<div class="row"><div class="rowMain"><div class="rowTitle">' + btc(c.capacity || 0) + ' channel</div>' +
      '<div class="rowSub">Waiting for confirmations</div></div><span class="pill warn">Pending</span></div>';
  }).join('');
  let recCard = '';
  if (!recData) {
    recCard = '<div class="card"><p class="sectionTitle">Recommended channel</p>' +
      '<div class="empty">Checking your wallet and peers</div></div>';
  } else if (recData.reason === 'pending') {
    recCard = '<div class="card"><p class="sectionTitle">' + esc(recData.headline) + '</p>' +
      '<p class="muted">' + esc(recData.detail) + '</p>' +
      '<p class="muted smallText">' + esc(peerLine()) + '</p></div>';
  } else if (recData.needed) {
    recCard = '<div class="card"><p class="sectionTitle">' + esc(recData.headline) + '</p>' +
      '<p class="muted">' + esc(recData.detail) + '</p><div id="oneTapError">' +
      (oneTapError ? '<div class="error">' + esc(oneTapError) + '</div>' : '') + '</div>' +
      '<div class="balanceSplit">' +
      '<div>Channel size<b>' + btcFixed(recData.amountSats) + '</b></div>' +
      '<div>Estimated fee<b>' + btcFixed(recData.estFeeSats) + '</b></div>' +
      '<div>You can send<b>' + btc(recData.sendAfterSats) + '</b></div>' +
      '<div>You can receive<b>' + btc(recData.receiveAfterSats) + '</b></div></div>' +
      '<p class="muted smallText">' + esc(peerLine()) +
      (recData.peerConnected ? ' · Recommended peer is connected.' : ' · The app connects for you.') + '</p>' +
      (recData.canOpen
        ? '<div class="actions"><button class="btn" id="oneTapChannel"' + (oneTapBusy ? ' disabled' : '') + '>' +
          (oneTapBusy ? 'Opening channel' : 'Open channel · ' + btc(recData.amountSats)) + '</button></div>'
        : '<div class="notice">Add Bitcoin to your wallet first, then your recommended channel appears here ready to open.</div>') +
      '</div>';
  } else {
    recCard = '<div class="card"><p class="sectionTitle">' + esc(recData.headline) + '</p>' +
      '<p class="muted">' + esc(recData.detail) + '</p>' +
      '<p class="muted smallText">' + esc(peerLine()) + '</p></div>';
  }
  return '<div class="wrap"><h1>Channels</h1><p class="sub">Channels hold Bitcoin for instant ANT payments. ' +
    esc(peerLine()) + '.</p>' +
    recCard +
    '<div class="card">' + rows + '</div>' +
    '<div class="card"><details><summary>Open a channel manually, advanced</summary>' +
    '<div id="chanError"></div>' +
    '<label>Node address, public key at host</label><input id="chanPeer" placeholder="Public key, or public key at host and port">' +
    '<div class="grid2"><div><label>Channel size in BTC</label><input id="chanAmount" inputmode="decimal" placeholder="0.01"></div>' +
    '<div><label>Send to the other side at open, in BTC, optional</label><input id="chanPush" inputmode="decimal" placeholder="0"></div></div>' +
    '<div class="actions"><button class="btn secondary" id="openChannel">Open channel</button></div></details></div></div>';
}
function advancedHtml() {
  const info = (status && status.info) || {};
  const peers = (peersData && peersData.peers) || [];
  return '<div class="wrap"><h1>Advanced</h1><p class="sub">Node details for operators. You do not need this screen for everyday payments.</p>' +
    '<div class="card"><p class="sectionTitle">Your node</p>' +
    '<div class="row"><div class="rowMain"><div class="rowTitle">Identity</div><div class="rowSub mono">' + esc(info.identity_pubkey || 'Loading') + '</div></div>' +
    '<button class="btn ghost" id="copyIdentity">Copy</button></div>' +
    '<div class="row"><div class="rowMain"><div class="rowTitle">Block height</div></div><div class="amt">' + esc(info.block_height || 0) + '</div></div>' +
    '<div class="row"><div class="rowMain"><div class="rowTitle">Version</div></div><div class="amt">' + esc(info.version || '') + '</div></div>' +
    '<div class="actions"><button class="btn ghost" id="exportBackup">Export channel backup</button></div></div>' +
    '<div class="card"><p class="sectionTitle">Peers</p><div id="peerError"></div>' +
    (peers.length ? peers.map((p) => '<div class="row"><div class="rowMain"><div class="rowTitle mono">' + esc(String(p.pub_key || '').slice(0, 24)) + '…</div>' +
      '<div class="rowSub">' + esc(p.address || '') + '</div></div>' +
      '<button class="btn ghost" data-disconnect="' + esc(p.pub_key) + '">Disconnect</button></div>').join('')
      : '<div class="empty">No peers connected yet.</div>') +
    '<label>Connect to a peer, public key at host and port</label><input id="peerAddr" placeholder="Public key at host and port">' +
    '<div class="actions"><button class="btn small" id="connectPeer">Connect</button></div></div>' +
    '<div class="card"><p class="sectionTitle">Watchtower</p><div id="towerBox" class="muted">Loading watchtower state</div>' +
    '<label>Add a watchtower, public key at host and port</label><input id="towerAddr" placeholder="Public key at host and port">' +
    '<div class="actions"><button class="btn small" id="addTower">Add watchtower</button></div></div>' +
    '<div class="card"><p class="sectionTitle">Logs</p><pre class="log" id="logBox">Loading logs</pre></div></div>';
}
function settingsHtml() {
  const s = (status && status.settings) || {};
  const field = (id, label, value) => '<label>' + label + '</label><input id="' + id + '" value="' + esc(value || '') + '">';
  return '<div class="wrap"><h1>Settings</h1><p class="sub">ANT runs itself. These settings only matter if your software lives in a custom place.</p>' +
    '<div class="card"><div id="settingsError"></div>' +
    '<label>Currency for balance value</label><select id="setCurrency">' +
    '<option value="USD"' + ((s.currency || 'USD') === 'USD' ? ' selected' : '') + '>USD</option>' +
    '<option value="NGN"' + ((s.currency || 'USD') === 'NGN' ? ' selected' : '') + '>NGN</option></select>' +
    field('setAlias', 'Node name', s.alias) +
    field('setAntBin', 'ANT program', s.antBin) +
    field('setCoreBin', 'Bitcoin Core program', s.coreBin) +
    field('setAntDir', 'ANT data folder', s.antDir) +
    field('setCoreDir', 'Bitcoin data folder', s.coreDir) +
    '<details><summary>Advanced · ANT peers</summary>' +
    '<label>Bootstrap peers, one per line as public key at host and port. The app connects to these automatically.</label>' +
    '<textarea id="setBootstrapPeers" placeholder="Public key at host and port">' +
    esc((s.bootstrapPeers || []).join('\n')) + '</textarea></details>' +
    '<details><summary>Ports</summary><div class="grid2">' +
    '<div>' + field('setPeerPort', 'ANT peer port', s.peerPort) + '</div>' +
    '<div>' + field('setRestPort', 'ANT local port', s.restPort) + '</div>' +
    '<div>' + field('setCorePeerPort', 'Bitcoin peer port', s.corePeerPort) + '</div>' +
    '<div>' + field('setCoreRpcPort', 'Bitcoin local port', s.coreRpcPort) + '</div></div></details>' +
    '<div class="actions"><button class="btn" id="saveSettings">Save settings</button></div>' +
    '<p class="muted smallText">Saved settings apply the next time you open ANT.</p></div></div>';
}
function createHtml() {
  return '<div class="centerCol"><div class="card"><h1>Create your wallet</h1>' +
    '<p class="sub">Your recovery words are the only way back into this wallet. Write them on paper and keep them offline. Never share them with anyone.</p>' +
    '<div id="createError">' + (createErrorMsg ? '<div class="error">' + esc(createErrorMsg) + '</div>' : '') + '</div><div id="seedBox">' +
    (seedWords ? '<div class="seedGrid">' + seedWords.map((w, i) =>
      '<div class="seedWord"><span>' + (i + 1) + '</span>' + esc(w) + '</div>').join('') + '</div>'
      : '<div class="actions"><button class="btn" id="genSeed"' + (generatingSeed ? ' disabled' : '') + '>' +
        (generatingSeed ? 'Preparing your recovery words' : 'Show my recovery words') + '</button></div>') +
    '</div>' +
    (seedWords ? '<label class="check"><input type="checkbox" id="seedConfirm"' + (seedConfirmChecked ? ' checked' : '') + '><span>I wrote my recovery words on paper and stored them safely offline.</span></label>' +
      '<label>Wallet password</label><input type="password" id="createPassword" autocomplete="new-password">' +
      '<label>Repeat password</label><input type="password" id="createPassword2" autocomplete="new-password">' +
      '<div class="actions"><button class="btn" id="createWallet"' + (creatingWallet ? ' disabled' : '') + '>' +
      (creatingWallet ? 'Creating wallet' : 'Create wallet') + '</button></div>' : '') +
    '</div></div>';
}
function unlockHtml() {
  return '<div class="centerCol"><div class="card"><h1>Welcome back</h1>' +
    '<p class="sub">Enter your wallet password to open ANT.</p><div id="unlockError">' +
    (unlockErrorMsg ? '<div class="error">' + esc(unlockErrorMsg) + '</div>' : '') + '</div>' +
    '<label>Wallet password</label><input type="password" id="unlockPassword" autocomplete="current-password">' +
    '<div class="actions"><button class="btn" id="unlockWallet"' + (unlockingWallet ? ' disabled' : '') + '>' +
    (unlockingWallet ? 'Unlocking' : 'Unlock') + '</button></div></div></div>';
}
function startingHtml() {
  const err = status && (status.antError || status.coreError);
  return '<div class="centerCol"><div class="card"><h1>ANT</h1>' +
    '<p class="sub">' + (walletOpened
      ? 'Wallet open. Syncing with the network, your balance appears here in a moment.'
      : 'Starting your node. Bitcoin and ANT run together automatically.') + '</p>' +
    (err ? '<div class="notice">' + esc(err) + '</div>' +
      '<p class="muted smallText">If this does not clear, check the program locations in Settings.</p>' +
      '<div class="actions"><button class="btn secondary" id="goSettings">Open Settings</button></div>'
      : '<div class="empty">Syncing with the network</div>') +
    '</div></div>';
}

function errBox(id, e) {
  const el = $(id);
  if (el) el.innerHTML = '<div class="error">' + esc(e.message || e) + '</div>';
}
function formFieldKey(el) {
  if (el.id) return 'id:' + el.id;
  if (el.dataset && el.dataset.labelFor) return 'label:' + el.dataset.labelFor;
  return null;
}
function captureFormState() {
  const state = { fields: {}, focusKey: null, selStart: null, selEnd: null };
  const root = $('#content');
  if (!root) return state;
  root.querySelectorAll('input, textarea, select').forEach((el) => {
    const key = formFieldKey(el);
    if (!key) return;
    state.fields[key] = { value: el.value, checked: !!el.checked };
    if (document.activeElement === el) {
      state.focusKey = key;
      try { state.selStart = el.selectionStart; state.selEnd = el.selectionEnd; } catch { /* select or checkbox */ }
    }
  });
  return state;
}
function restoreFormState(state) {
  if (!state) return;
  const root = $('#content');
  if (!root) return;
  root.querySelectorAll('input, textarea, select').forEach((el) => {
    const key = formFieldKey(el);
    const saved = key && state.fields[key];
    if (!saved) return;
    if (el.type === 'checkbox' || el.type === 'radio') el.checked = saved.checked;
    else if (el.value !== saved.value) el.value = saved.value;
  });
  if (state.focusKey) {
    const target = Array.from(root.querySelectorAll('input, textarea, select'))
      .find((el) => formFieldKey(el) === state.focusKey);
    if (target) {
      target.focus();
      if (state.selStart !== null && state.selStart !== undefined) {
        try { target.setSelectionRange(state.selStart, state.selEnd); } catch { /* not a text field */ }
      }
    }
  }
}
function gateKey() {
  if (!status) return 'starting';
  const active = status.antState === 'SERVER_ACTIVE' || status.antState === 'RPC_ACTIVE';
  if (active) return 'active';
  if (walletOpened && status.antState !== 'LOCKED' && status.antState !== 'NON_EXISTING') return 'opened';
  if (status.antState === 'NON_EXISTING') return 'create';
  if (status.antState) return 'unlock';
  return (status.antError || status.coreError) ? 'starting-error' : 'starting';
}
function userInteracting() {
  if (formDirty) return true;
  const el = document.activeElement;
  return !!(el && el.isConnected !== false && $('#content') && $('#content').contains(el) &&
    /^(INPUT|TEXTAREA|SELECT)$/.test(el.tagName || ''));
}
function parsePeerInput(text) {
  const t = String(text || '').trim();
  const at = t.lastIndexOf('@');
  if (at > 0) return { pubkey: t.slice(0, at), host: t.slice(at + 1) };
  return { pubkey: t, host: '' };
}

function bind() {
  const content = $('#content');
  if (content) {
    content.querySelectorAll('input, textarea, select').forEach((el) => {
      el.addEventListener('input', () => { formDirty = true; });
      el.addEventListener('change', () => { formDirty = true; });
    });
  }
  const on = (id, fn) => { const el = $(id); if (el) el.onclick = fn; };
  on('#goSend', () => show('send'));
  on('#goReceive', () => show('receive'));
  on('#goActivity', () => show('activity'));
  on('#sendBack', () => show('home'));
  on('#goSettings', () => show('settings'));
  on('#copyAddress', async () => { await call(api.copy, { text: receiveAddress }); toast('Address copied.'); });
  on('#copyInvoice', async () => { await call(api.copy, { text: createdInvoice }); toast('Payment request copied.'); });
  on('#goAddresses', () => show('addresses'));
  const currencySelect = $('#currencySelect');
  if (currencySelect) currencySelect.onchange = async () => {
    await call(api.saveSettings, { currency: currencySelect.value });
    status.currency = currencySelect.value;
    formDirty = false;
    render();
  };
  on('#saveAddressQr', async () => {
    try {
      const r = await call(api.saveQr, { text: receiveAddress, name: 'ant-bitcoin-address-qr.png' });
      toast(r.saved ? 'QR image saved.' : 'Save cancelled.');
    } catch (e) { toast(e.message); }
  });
  on('#saveInvoiceQr', async () => {
    try {
      const r = await call(api.saveQr, { text: createdInvoice, name: 'ant-payment-request-qr.png' });
      toast(r.saved ? 'QR image saved.' : 'Save cancelled.');
    } catch (e) { toast(e.message); }
  });
  on('#createAddress', async () => {
    try {
      const r = await call(api.newAddress);
      receiveAddress = r.address;
      addressesData = null;
      await refresh();
      render();
      toast('New address created.');
    } catch (e) { errBox('#addrError', e); }
  });
  document.querySelectorAll('[data-copy-addr]').forEach((b) => {
    b.onclick = async () => { await call(api.copy, { text: b.dataset.copyAddr }); toast('Address copied.'); };
  });
  document.querySelectorAll('[data-qr-addr]').forEach((b) => {
    b.onclick = () => {
      openQrAddress = openQrAddress === b.dataset.qrAddr ? '' : b.dataset.qrAddr;
      render();
    };
  });
  document.querySelectorAll('[data-save-label]').forEach((b) => {
    b.onclick = async () => {
      try {
        const input = document.querySelector('[data-label-for="' + b.dataset.saveLabel + '"]');
        await call(api.addressLabel, { address: b.dataset.saveLabel, label: input ? input.value : '' });
        addressesData = null;
        formDirty = false;
        await refresh();
        render();
        toast('Label saved.');
      } catch (e) { errBox('#addrError', e); }
    };
  });
  on('#copyIdentity', async () => {
    await call(api.copy, { text: (status.info || {}).identity_pubkey || '' });
    toast('Node identity copied.');
  });
  on('#newAddress', async () => {
    try { receiveAddress = (await call(api.newAddress)).address; receiveError = ''; render(); }
    catch (e) { receiveError = e.message; render(); }
  });
  on('#createInvoice', async () => {
    try {
      const sats = M.parseBtcToSatsNumber($('#invAmount').value);
      if (sats <= 0) throw new Error('Enter an amount above zero BTC.');
      const inv = await call(api.addInvoice, { valueSats: sats, memo: $('#invMemo').value, expirySeconds: 3600 });
      createdInvoice = inv.payment_request;
      formDirty = false;
      render();
      toast('Payment request created for ' + btc(sats) + '.');
    } catch (e) { errBox('#recvError', e); }
  });
  on('#sendReview', async () => {
    const dest = $('#sendDest').value.trim();
    const box = $('#sendReviewBox');
    try {
      if (!dest) throw new Error('Paste a payment request or a Bitcoin address first.');
      if (dest.toLowerCase().startsWith('antbc')) {
        const decoded = await call(api.decodeInvoice, { payReq: dest });
        const sats = decoded.num_satoshis || 0;
        box.innerHTML = '<div class="notice">Pay ' + btcFixed(sats) +
          (decoded.description ? ' for ' + esc(decoded.description) : '') + '?</div>' +
          '<div class="actions"><button class="btn" id="payNow">Pay ' + btc(sats) + '</button></div>';
        $('#payNow').onclick = async () => {
          try {
            busy = true;
            const paid = await call(api.payInvoice, { payReq: dest, feeLimitSats: 1000 });
            if (paid.status !== 'SUCCEEDED') throw new Error('Payment did not succeed. Status ' + paid.status + '.');
            toast('Paid ' + btc(sats) + '.');
            activity = null;
            await refresh();
            show('home');
          } catch (e) { errBox('#sendError', e); } finally { busy = false; }
        };
      } else {
        const sats = M.parseBtcToSatsNumber($('#sendAmount').value);
        if (sats <= 0) throw new Error('Enter an amount above zero BTC.');
        box.innerHTML = '<div class="notice">Send ' + btcFixed(sats) + ' to <span class="mono">' + esc(dest) + '</span>?</div>' +
          '<div class="actions"><button class="btn" id="payNow">Send ' + btc(sats) + '</button></div>';
        $('#payNow').onclick = async () => {
          try {
            busy = true;
            await call(api.sendCoins, { address: dest, amountSats: sats });
            toast('Sent ' + btc(sats) + '.');
            activity = null;
            await refresh();
            show('home');
          } catch (e) { errBox('#sendError', e); } finally { busy = false; }
        };
      }
    } catch (e) { errBox('#sendError', e); }
  });
  on('#oneTapChannel', async () => {
    if (!recData || oneTapBusy) return;
    const ok = await confirmModal('Open this channel?',
      'Channel size ' + btcFixed(recData.amountSats) + '. Estimated fee ' + btcFixed(recData.estFeeSats) +
      '. After opening you can send ' + btc(recData.sendAfterSats) +
      ' and receive ' + btc(recData.receiveAfterSats) +
      '. Your Bitcoin stays yours and returns to your wallet when you close the channel.',
      'Open channel');
    if (!ok) return;
    oneTapBusy = true;
    oneTapError = '';
    render();
    try {
      await call(api.oneTapChannel, { amountSats: recData.amountSats });
      toast('Channel opening submitted for ' + btc(recData.amountSats) + '. Waiting for confirmations.');
      channelsData = null;
      recData = null;
      await refresh();
      render();
    } catch (e) {
      oneTapError = e.message + ' Tap Open channel to retry.';
      render();
    } finally {
      oneTapBusy = false;
      if (screen === 'channels') render();
    }
  });
  on('#openChannel', async () => {
    try {
      const peer = parsePeerInput($('#chanPeer').value);
      if (!peer.pubkey) throw new Error('Enter the node public key first.');
      const sats = M.parseBtcToSatsNumber($('#chanAmount').value);
      const pushText = $('#chanPush').value.trim();
      const push = pushText ? M.parseBtcToSatsNumber(pushText) : 0;
      if (sats <= 0) throw new Error('Enter a channel size above zero BTC.');
      if (push < 0 || push >= sats) throw new Error('The amount sent at open must be smaller than the channel size.');
      if (peer.host) await call(api.connectPeer, peer).catch(() => {});
      await call(api.openChannel, { pubkey: peer.pubkey, localSats: sats, pushSats: push });
      toast('Channel opening submitted for ' + btc(sats) + '.');
      channelsData = null;
      await refresh();
      render();
    } catch (e) { errBox('#chanError', e); }
  });
  document.querySelectorAll('[data-close]').forEach((b) => {
    b.onclick = async () => {
      const [txid, idx] = b.dataset.close.split(':');
      const ok = await confirmModal('Close this channel?',
        'Your Bitcoin returns to your wallet after the closing transaction confirms.', 'Close channel');
      if (!ok) return;
      try {
        await call(api.closeChannel, { txid, outputIndex: Number(idx), force: false });
        toast('Channel closing submitted.');
        channelsData = null;
        await refresh();
        render();
      } catch (e) { toast(e.message); }
    };
  });
  on('#connectPeer', async () => {
    try {
      const peer = parsePeerInput($('#peerAddr').value);
      if (!peer.pubkey || !peer.host) throw new Error('Enter the peer as public key at host and port.');
      await call(api.connectPeer, peer);
      toast('Peer connected.');
      peersData = null;
      await refresh();
      render();
    } catch (e) { errBox('#peerError', e); }
  });
  document.querySelectorAll('[data-disconnect]').forEach((b) => {
    b.onclick = async () => {
      try {
        await call(api.disconnectPeer, { pubkey: b.dataset.disconnect });
        peersData = null;
        await refresh();
        render();
      } catch (e) { toast(e.message); }
    };
  });
  on('#addTower', async () => {
    try {
      const peer = parsePeerInput($('#towerAddr').value);
      if (!peer.pubkey || !peer.host) throw new Error('Enter the watchtower as public key at host and port.');
      await call(api.addTower, peer);
      toast('Watchtower added.');
      render();
    } catch (e) { toast(e.message); }
  });
  on('#exportBackup', async () => {
    try {
      const r = await call(api.exportBackup);
      toast(r.saved ? 'Channel backup saved.' : 'Backup export cancelled.');
    } catch (e) { toast(e.message); }
  });
  on('#saveSettings', async () => {
    try {
      await call(api.saveSettings, {
        alias: $('#setAlias').value.trim(),
        antBin: $('#setAntBin').value.trim(),
        coreBin: $('#setCoreBin').value.trim(),
        antDir: $('#setAntDir').value.trim(),
        coreDir: $('#setCoreDir').value.trim(),
        peerPort: Number($('#setPeerPort').value),
        restPort: Number($('#setRestPort').value),
        corePeerPort: Number($('#setCorePeerPort').value),
        coreRpcPort: Number($('#setCoreRpcPort').value),
        bootstrapPeers: $('#setBootstrapPeers').value,
        currency: $('#setCurrency').value
      });
      toast('Settings saved. They apply the next time you open ANT.');
      await refresh();
    } catch (e) { errBox('#settingsError', e); }
  });
  on('#genSeed', async () => {
    if (seedWords || generatingSeed) return;
    generatingSeed = true;
    createErrorMsg = '';
    render();
    try {
      const seed = await call(api.genSeed);
      seedWords = seed.cipher_seed_mnemonic;
      seedConfirmChecked = false;
    } catch (e) { createErrorMsg = e.message; }
    finally { generatingSeed = false; render(); }
  });
  const seedConfirm = $('#seedConfirm');
  if (seedConfirm) seedConfirm.onchange = () => { seedConfirmChecked = seedConfirm.checked; formDirty = true; };
  const doCreate = async () => {
    if (creatingWallet) return;
    try {
      seedConfirmChecked = !!($('#seedConfirm') && $('#seedConfirm').checked);
      if (!seedConfirmChecked) throw new Error('Confirm you wrote your recovery words on paper first.');
      const pw = $('#createPassword').value;
      if (pw.length < 8) throw new Error('Use a password of at least 8 characters.');
      if (pw !== $('#createPassword2').value) throw new Error('Passwords do not match.');
      creatingWallet = true;
      createErrorMsg = '';
      render();
      await call(api.initWallet, { password: pw, seedWords });
      seedWords = null;
      seedConfirmChecked = false;
      formDirty = false;
      const p1 = $('#createPassword'); if (p1) p1.value = '';
      const p2 = $('#createPassword2'); if (p2) p2.value = '';
      creatingWallet = false;
      walletOpened = true;
      toast('Wallet created. Welcome to ANT.');
      await refresh();
      show('home');
    } catch (e) {
      creatingWallet = false;
      createErrorMsg = e.message;
      render();
    } finally { creatingWallet = false; }
  };
  on('#createWallet', doCreate);
  const doUnlock = async () => {
    if (unlockingWallet) return;
    try {
      const pw = $('#unlockPassword').value;
      if (!pw) throw new Error('Enter your wallet password first.');
      unlockingWallet = true;
      unlockErrorMsg = '';
      render();
      await call(api.unlockWallet, { password: pw });
      formDirty = false;
      const up = $('#unlockPassword'); if (up) up.value = '';
      unlockingWallet = false;
      walletOpened = true;
      toast('Wallet unlocked.');
      await refresh();
      show('home');
    } catch (e) {
      unlockingWallet = false;
      unlockErrorMsg = e.message;
      render();
    } finally { unlockingWallet = false; }
  };
  on('#unlockWallet', doUnlock);
  [['#createPassword2', doCreate], ['#unlockPassword', doUnlock]].forEach(([id, fn]) => {
    const el = $(id);
    if (el) el.onkeydown = (ev) => { if (ev.key === 'Enter') fn(); };
  });
}

async function loadScreenData() {
  const active = status && (status.antState === 'SERVER_ACTIVE' || status.antState === 'RPC_ACTIVE');
  if (!active) return;
  if ((screen === 'home' || screen === 'activity') && !activity) {
    loadActivity().then(() => { if (screen === 'home' || screen === 'activity') render(); }).catch(() => {});
  }
  if (screen === 'channels' && !channelsData) {
    call(api.channels).then((d) => { channelsData = d; if (screen === 'channels') render(); }).catch(() => {});
  }
  if (screen === 'channels' && !recData) {
    call(api.channelRecommendation).then((d) => { recData = d; if (screen === 'channels') render(); })
      .catch((e) => { oneTapError = e.message; recData = { needed: false, headline: 'Channel check needs attention', detail: e.message }; if (screen === 'channels') render(); });
  }
  if (screen === 'advanced' && !peersData) {
    call(api.peers).then((d) => { peersData = d; if (screen === 'advanced') render(); }).catch(() => {});
  }
  if (screen === 'receive' && !receiveAddress && !receiveError) {
    call(api.newAddress).then((d) => { receiveAddress = d.address; receiveError = ''; if (screen === 'receive') render(); })
      .catch((e) => { receiveError = e.message; if (screen === 'receive') render(); });
  }
  if (screen === 'addresses' && !addressesData) {
    call(api.addresses).then((d) => { addressesData = d; if (screen === 'addresses') render(); })
      .catch((e) => { addressesData = []; if (screen === 'addresses') render(); toast(e.message); });
  }
  if (screen === 'receive' && receiveAddress) {
    qrImg(receiveAddress).then((html) => { const el = $('#recvQr'); if (el) el.innerHTML = html; });
  }
  if (screen === 'receive' && createdInvoice) {
    qrImg(createdInvoice).then((html) => { const el = $('#invQr'); if (el) el.innerHTML = html; });
  }
  if (screen === 'addresses' && openQrAddress) {
    qrImg(openQrAddress).then((html) => { const el = $('#addrQr'); if (el) el.innerHTML = html; });
  }
  if (screen === 'advanced') {
    call(api.watchtower).then((d) => {
      const el = $('#towerBox');
      if (!el) return;
      const towers = (d.towers && d.towers.towers) || [];
      const stats = d.stats || {};
      el.textContent = towers.length + ' watchtowers registered · ' + (stats.num_backups || 0) + ' channel backups sent';
    }).catch(() => {});
    call(api.logs).then((d) => {
      const el = $('#logBox');
      if (!el) return;
      const lines = (d.ring || []).map((e) => e.line).slice(-60).join('\n');
      el.textContent = lines || d.antLog || 'No log lines yet.';
    }).catch(() => {});
  }
}

function render() {
  renderNav();
  const active = status && (status.antState === 'SERVER_ACTIVE' || status.antState === 'RPC_ACTIVE');
  let html;
  if (screen === 'create') html = createHtml();
  else if (screen === 'unlock') html = unlockHtml();
  else if (!active && screen !== 'settings') {
    if (walletOpened && status && status.antState !== 'LOCKED' && status.antState !== 'NON_EXISTING') html = startingHtml();
    else if (status && status.antState === 'NON_EXISTING') html = createHtml();
    else if (status && status.antState) html = unlockHtml();
    else html = startingHtml();
  } else if (screen === 'home') html = homeHtml();
  else if (screen === 'send') html = sendHtml();
  else if (screen === 'receive') html = receiveHtml();
  else if (screen === 'activity') {
    html = '<div class="wrap"><h1>Activity</h1><p class="sub">Payments and Bitcoin transactions.</p>' +
      '<div class="card">' + (activity ? activityRows(activity, 100) : '<div class="empty">Loading activity</div>') + '</div></div>';
  } else if (screen === 'channels') html = channelsHtml();
  else if (screen === 'addresses') html = addressesHtml();
  else if (screen === 'advanced') html = advancedHtml();
  else if (screen === 'settings') html = settingsHtml();
  else html = homeHtml();
  const preserved = captureFormState();
  $('#content').innerHTML = html;
  bind();
  restoreFormState(preserved);
  lastGateKey = gateKey();
  loadScreenData();
}
function show(name) {
  screen = name;
  formDirty = false;
  render();
}
async function refresh() {
  try {
    status = await call(api.status);
  } catch (e) {
    status = status || {};
    status.antError = e.message;
  }
  if (status && (status.antState === 'LOCKED' || status.antState === 'NON_EXISTING')) walletOpened = false;
  renderNav();
  const active = status && (status.antState === 'SERVER_ACTIVE' || status.antState === 'RPC_ACTIVE');
  const gate = gateKey();
  /* Gate screens (create, unlock, starting) re-render only when the
     gate itself changes. A status poll with the same gate must never
     rebuild the form, so the tick box, passwords and focus survive. */
  if (gate !== 'active') {
    if (gate !== lastGateKey) render();
    return;
  }
  if (active && receiveError && !receiveAddress) receiveError = '';
  /* While the person is typing anywhere, a poll updates the sidebar
     only. The form on screen is left exactly as it is. */
  if (userInteracting() || creatingWallet || unlockingWallet || generatingSeed) return;
  if (screen === 'channels' && !oneTapBusy &&
      (!recData || recData.reason === 'pending' || !channelsData)) {
    channelsData = null;
    recData = null;
    render();
    return;
  }
  if (!busy && (screen === 'home' || screen === 'activity' || screen === 'receive' || screen === 'channels' || screen === 'addresses')) render();
}
window.__antShow = (name) => { show(name); };
render();
refresh();
setInterval(refresh, 6000);
