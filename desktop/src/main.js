'use strict';
const { app, BrowserWindow, ipcMain, dialog, clipboard } = require('electron');
const fs = require('fs');
const path = require('path');
const { AntClient, CoreClient } = require('./antclient');
const { defaultSettings, detectBinaries, writeConfigs, NodeProc, tailFile, allocateFreePorts } = require('./nodeproc');
const { parseBootstrapPeers, formatBootstrapPeers, PeerConnector, recommendChannel, oneTapOpenChannel } = require('./bootstrap');
const QRCode = require('qrcode');
const { getPrice } = require('./price');
const { loadAddresses, addAddress, setLabel, receivedByAddress } = require('./addresses');

let win = null;
let settings = null;
let settingsFile = null;
let quitting = false;
const logRing = [];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function pushLog(kind, line) {
  const entry = { kind, line, at: Date.now() };
  logRing.push(entry);
  if (logRing.length > 800) logRing.splice(0, logRing.length - 800);
  if (win && !win.isDestroyed()) win.webContents.send('node:log', entry);
}
let startupError = '';
const procs = new NodeProc((kind, line) => {
  if (/Unable to bind|address already in use|failed to listen|Process exited with code [1-9]/i.test(line)) {
    startupError = kind === 'core'
      ? 'Bitcoin Core could not start on its local port. ANT will move to a free port automatically.'
      : 'ANT could not start on its local port. ANT will move to a free port automatically.';
  }
  pushLog(kind, line);
});

function loadSettings() {
  const override = process.env.ANT_DESKTOP_SETTINGS;
  settingsFile = override || path.join(app.getPath('userData'), 'settings.json');
  const base = defaultSettings(app.getPath('userData'));
  try {
    const raw = JSON.parse(fs.readFileSync(settingsFile, 'utf8'));
    settings = Object.assign(base, raw);
  } catch { settings = base; }
  return settings;
}
function saveSettings() {
  fs.mkdirSync(path.dirname(settingsFile), { recursive: true });
  const copy = Object.assign({}, settings);
  delete copy.userDataDir;
  fs.writeFileSync(settingsFile, JSON.stringify(copy, null, 2), { mode: 0o600 });
}
const ant = () => new AntClient(settings);
const core = () => new CoreClient(settings);

/* Automatic peer connection. Known ANT peers connect on their own when the
   wallet is open, with quiet reconnect backoff. Normal users never type a
   host, port or identity. The bootstrap list lives in Settings, Advanced. */
let peerConnector = null;
function ensurePeerConnector() {
  const peers = parseBootstrapPeers(settings.bootstrapPeers || []);
  if (!peerConnector) {
    peerConnector = new PeerConnector({
      peers,
      connect: (pubkey, host) => ant().connectPeer(pubkey, host),
      listConnected: async () => (await ant().peers()).peers || []
    });
  } else {
    peerConnector.setPeers(peers);
  }
  return peerConnector;
}
async function peerTick() {
  try {
    const st = await ant().state();
    if (st.state !== 'SERVER_ACTIVE' && st.state !== 'RPC_ACTIVE') return;
    await ensurePeerConnector().tick();
  } catch { /* node still starting or wallet locked, next tick retries */ }
}
function peerStatus() {
  return ensurePeerConnector().status();
}
async function channelRecommendation() {
  const [balance, chans, pending, estFeeSats] = await Promise.all([
    ant().walletBalance(),
    ant().channels().catch(() => ({ channels: [] })),
    ant().pendingChannels().catch(() => null),
    core().estimateChannelFeeSats().catch(() => 1000)
  ]);
  const pendingCount = pending
    ? (pending.pending_open_channels || []).length +
      (pending.pending_closing_channels || []).length +
      (pending.pending_force_closing_channels || []).length
    : 0;
  return recommendChannel({
    walletSats: balance.confirmed_balance || 0,
    channels: chans.channels || [],
    pendingCount,
    peers: peerStatus().peers,
    estFeeSats
  });
}
function publicSettings() {
  const s = Object.assign({}, settings);
  delete s.userDataDir;
  delete s.backendNetwork;
  delete s.productNetwork;
  return s;
}

async function status() {
  const out = {
    settings: publicSettings(),
    core: null, coreError: '', antState: '', antError: '', info: null,
    walletBalance: null, channelBalance: null, peerStatus: peerStatus(), startupError, price: await getPrice(), currency: settings.currency || 'USD'
  };
  try { out.core = await core().chainInfo(); } catch (e) { out.coreError = e.message; }
  try { const st = await ant().state(); out.antState = st.state || ''; } catch (e) { out.antError = e.message; }
  if (out.antState === 'SERVER_ACTIVE' || out.antState === 'RPC_ACTIVE') {
    try { out.info = await ant().getInfo(); } catch (e) { out.antError = e.message; }
    try { out.walletBalance = await ant().walletBalance(); } catch { /* shown as empty */ }
    try { out.channelBalance = await ant().channelBalance(); } catch { /* shown as empty */ }
  }
  return out;
}
function wrap(fn) {
  return async (_event, arg) => {
    try { return { ok: true, data: await fn(arg || {}) }; }
    catch (e) { return { ok: false, error: e.message || String(e) }; }
  };
}

/* ANT runs itself. On launch the app finds the programs, writes the node
   configuration if it is missing, starts Bitcoin Core, waits for it to
   answer, then starts ANT. The user never starts or stops a node.
   Safety gates live in the node build and release process, not in UI copy. */
async function autoStart() {
  if (settings.attachOnly) {
    pushLog('app', 'Node already running. ANT attached to it.');
    return;
  }
  try {
    const found = await detectBinaries(settings);
    let changed = false;
    for (const k of ['antBin', 'antcliBin', 'coreBin', 'coreCliBin']) {
      if (!settings[k] && found[k]) { settings[k] = found[k]; changed = true; }
    }
    if (changed) saveSettings();
    if (!settings.coreBin || !settings.antBin) {
      pushLog('app', 'ANT or Bitcoin Core program not found yet. Check Settings.');
      return;
    }
    const coreConf = path.join(settings.coreDir, 'bitcoin.conf');
    const antConf = path.join(settings.antDir, 'ant.conf');
    // Reuse our already running node when it answers with our cookie and
    // macaroon paths. If ports are occupied by other node software, move
    // this app node to free ports and rewrite matching configs.
    let coreUp = false;
    try { await core().chainInfo(); coreUp = true; } catch { coreUp = false; }
    let antUp = false;
    try { await ant().state(); antUp = true; } catch { antUp = false; }
    if (!coreUp || !antUp) {
      const changes = await allocateFreePorts(settings);
      const moved = Object.keys(changes);
      if (moved.length) {
        saveSettings();
        writeConfigs(settings);
        startupError = '';
        pushLog('app', 'Another node is using the usual ports. ANT moved to free ports automatically: ' +
          moved.map((k) => k + ' ' + changes[k].from + ' to ' + changes[k].to).join(', ') + '.');
      } else if (!fs.existsSync(coreConf) || !fs.existsSync(antConf)) {
        writeConfigs(settings);
      }
    }
    for (let attempt = 0; attempt < 2 && !coreUp; attempt++) {
      procs.start('core', settings.coreBin, ['-conf=' + coreConf]);
      pushLog('app', 'Bitcoin Core starting.');
      for (let i = 0; i < 40 && !coreUp; i++) {
        await sleep(1500);
        try { await core().chainInfo(); coreUp = true; } catch { /* still starting */ }
        if (!procs.running('core')) break;
      }
      if (!coreUp && attempt === 0) {
        const changes = await allocateFreePorts(settings);
        if (!Object.keys(changes).length) break;
        saveSettings(); writeConfigs(settings); startupError = '';
        pushLog('app', 'Bitcoin Core port was busy. ANT moved to free ports and is retrying automatically.');
      }
    }
    if (!coreUp) {
      startupError = 'Bitcoin Core did not start. Open Advanced logs, then reopen ANT. Your wallet files are untouched.';
      pushLog('app', startupError);
      return;
    }
    startupError = '';
    try { await ant().state(); antUp = true; } catch { antUp = false; }
    if (!antUp) {
      procs.start('ant', settings.antBin, ['--configfile=' + antConf]);
      pushLog('app', 'ANT starting.');
      for (let i = 0; i < 40; i++) {
        await sleep(1500);
        try { await ant().state(); antUp = true; break; } catch { /* still starting */ }
        if (!procs.running('ant')) break;
      }
      if (!antUp) {
        startupError = 'ANT did not start. Open Advanced logs, then reopen ANT. Your wallet files are untouched.';
        pushLog('app', startupError);
      }
    }
  } catch (e) {
    pushLog('app', 'Automatic start needs attention. ' + e.message);
  }
}
async function gracefulShutdown() {
  if (settings.attachOnly) return;
  if (procs.running('ant')) {
    try { await ant().stop(); } catch { procs.kill('ant'); }
    await sleep(1200);
  }
  if (procs.running('core')) {
    try { await core().stop(); } catch { procs.kill('core'); }
    await sleep(800);
  }
}

function registerIpc() {
  ipcMain.handle('app:status', wrap(() => status()));
  ipcMain.handle('app:settings', wrap(() => publicSettings()));
  ipcMain.handle('app:saveSettings', wrap(async (arg) => {
    const allowed = ['alias', 'antBin', 'antcliBin', 'coreBin', 'coreCliBin', 'antDir', 'coreDir',
      'peerPort', 'rpcPort', 'restPort', 'corePeerPort', 'coreRpcPort', 'zmqBlockPort', 'zmqTxPort',
      'listenHost', 'externalHost', 'currency'];
    for (const k of allowed) if (k in arg) settings[k] = arg[k];
    if ('bootstrapPeers' in arg) {
      settings.bootstrapPeers = parseBootstrapPeers(arg.bootstrapPeers)
        .map((p) => p.pubkey + '@' + p.host);
      ensurePeerConnector();
      peerTick();
    }
    saveSettings();
    return publicSettings();
  }));
  ipcMain.handle('app:detect', wrap(() => detectBinaries(settings)));
  ipcMain.handle('app:pickFile', wrap(async (arg) => {
    const r = await dialog.showOpenDialog(win, { title: arg.title || 'Choose file', properties: ['openFile'] });
    return r.canceled ? '' : r.filePaths[0];
  }));
  ipcMain.handle('app:pickDir', wrap(async (arg) => {
    const r = await dialog.showOpenDialog(win, { title: arg.title || 'Choose folder', properties: ['openDirectory', 'createDirectory'] });
    return r.canceled ? '' : r.filePaths[0];
  }));
  // Wallet flows. Secrets move through IPC once and are never logged or saved.
  ipcMain.handle('wallet:genSeed', wrap(() => ant().genSeed()));
  ipcMain.handle('wallet:init', wrap((a) => ant().initWallet(a.password, a.seedWords)));
  ipcMain.handle('wallet:unlock', wrap((a) => ant().unlockWallet(a.password)));
  ipcMain.handle('ant:peers', wrap(() => ant().peers()));
  ipcMain.handle('ant:connectPeer', wrap((a) => ant().connectPeer(a.pubkey, a.host)));
  ipcMain.handle('ant:disconnectPeer', wrap((a) => ant().disconnectPeer(a.pubkey)));
  ipcMain.handle('ant:channels', wrap(async () => ({
    channels: await ant().channels(),
    pending: await ant().pendingChannels().catch(() => null),
    closed: await ant().closedChannels().catch(() => null)
  })));
  ipcMain.handle('ant:openChannel', wrap((a) => ant().openChannel(a.pubkey, a.localSats, a.pushSats)));
  ipcMain.handle('ant:channelRecommendation', wrap(() => channelRecommendation()));
  ipcMain.handle('ant:oneTapChannel', wrap(async (a) => {
    const rec = await channelRecommendation();
    if (!rec.peerPubkey) throw new Error('No ANT peer is known yet. Add a bootstrap peer in Settings, Advanced.');
    const amountSats = a.amountSats ? String(a.amountSats) : rec.amountSats;
    if (BigInt(amountSats) > BigInt(rec.walletSats)) {
      throw new Error('That channel size is more than your Bitcoin wallet balance.');
    }
    const result = await oneTapOpenChannel({
      amountSats,
      peerPubkey: rec.peerPubkey,
      peerHost: rec.peerHost,
      connect: (pubkey, host) => ant().connectPeer(pubkey, host),
      listConnected: async () => (await ant().peers()).peers || [],
      openChannel: (pubkey, localSats, pushSats) => ant().openChannel(pubkey, localSats, pushSats)
    });
    peerTick();
    return result;
  }));
  ipcMain.handle('ant:closeChannel', wrap((a) => ant().closeChannel(a.txid, a.outputIndex, a.force)));
  ipcMain.handle('ant:invoices', wrap(() => ant().invoices()));
  ipcMain.handle('ant:addInvoice', wrap((a) => ant().addInvoice(a.valueSats, a.memo, a.expirySeconds)));
  ipcMain.handle('ant:decodeInvoice', wrap((a) => ant().decodeInvoice(a.payReq)));
  ipcMain.handle('ant:payInvoice', wrap((a) => ant().payInvoice(a.payReq, a.feeLimitSats)));
  ipcMain.handle('ant:payments', wrap(() => ant().payments()));
  ipcMain.handle('ant:transactions', wrap(() => ant().transactions()));
  ipcMain.handle('ant:sendCoins', wrap((a) => ant().sendCoins(a.address, a.amountSats, a.feeRate)));
  ipcMain.handle('ant:newAddress', wrap(async () => {
    const r = await ant().newAddress();
    if (r && r.address) addAddress(settingsFile, r.address);
    return r;
  }));
  ipcMain.handle('app:price', wrap((a) => getPrice(!!a.force)));
  ipcMain.handle('app:qr', wrap(async (a) => {
    const text = String(a.text || '');
    if (!text) throw new Error('Nothing to put in a QR code yet.');
    return { dataUrl: await QRCode.toDataURL(text, { errorCorrectionLevel: 'M', margin: 2, width: 320 }) };
  }));
  ipcMain.handle('app:saveQr', wrap(async (a) => {
    const text = String(a.text || '');
    if (!text) throw new Error('Nothing to put in a QR code yet.');
    const png = await QRCode.toBuffer(text, { errorCorrectionLevel: 'M', margin: 2, width: 640, type: 'png' });
    const r = await dialog.showSaveDialog(win, {
      title: 'Save QR image',
      defaultPath: a.name || 'ant-qr.png',
      filters: [{ name: 'PNG image', extensions: ['png'] }]
    });
    if (r.canceled) return { saved: false };
    fs.writeFileSync(r.filePath, png);
    return { saved: true, path: r.filePath };
  }));
  ipcMain.handle('ant:addresses', wrap(async () => {
    const list = loadAddresses(settingsFile);
    let received = {};
    try {
      const txs = await ant().transactions();
      received = receivedByAddress(txs.transactions || []);
    } catch { /* address list still shows without totals */ }
    return list.map((a) => ({
      address: a.address, label: a.label || '', createdAt: a.createdAt || 0,
      receivedSats: String(received[a.address] || 0n)
    }));
  }));
  ipcMain.handle('ant:addressLabel', wrap((a) => setLabel(settingsFile, a.address, a.label)));
  ipcMain.handle('ant:watchtower', wrap(async () => ({
    towers: await ant().watchtowerTowers().catch((e) => ({ error: e.message })),
    stats: await ant().watchtowerStats().catch((e) => ({ error: e.message })),
    policy: await ant().watchtowerPolicy().catch((e) => ({ error: e.message }))
  })));
  ipcMain.handle('ant:addTower', wrap((a) => ant().addTower(a.pubkey, a.host)));
  ipcMain.handle('ant:exportBackup', wrap(async () => {
    const data = await ant().exportBackup();
    const r = await dialog.showSaveDialog(win, {
      title: 'Save channel backup',
      defaultPath: 'ant-channel-backup.json',
      filters: [{ name: 'JSON', extensions: ['json'] }]
    });
    if (r.canceled) return { saved: false };
    fs.writeFileSync(r.filePath, JSON.stringify(data, null, 2), { mode: 0o600 });
    return { saved: true, path: r.filePath };
  }));
  ipcMain.handle('app:logs', wrap(() => {
    const antLog = tailFile(path.join(settings.antDir, 'logs', 'bitcoin', 'regtest', 'ant.log'), 220);
    const coreLog = tailFile(path.join(settings.coreDir, 'regtest', 'debug.log'), 220);
    return { ring: logRing.slice(-220), antLog, coreLog };
  }));
  ipcMain.handle('app:copy', wrap((a) => { clipboard.writeText(String(a.text || '')); return { copied: true }; }));
}

async function screenshotRun() {
  const dir = process.env.ANT_DESKTOP_SHOT_DIR;
  if (!dir) return;
  fs.mkdirSync(dir, { recursive: true });
  const screens = (process.env.ANT_DESKTOP_SCREENS || 'home,send,receive,activity,channels,advanced,settings,create,unlock').split(',');
  await new Promise((r) => setTimeout(r, 3500));
  for (const name of screens) {
    await win.webContents.executeJavaScript('window.__antShow && window.__antShow(' + JSON.stringify(name) + ')');
    await new Promise((r) => setTimeout(r, 1600));
    const img = await win.webContents.capturePage();
    fs.writeFileSync(path.join(dir, name + '.png'), img.toPNG());
    console.log('SHOT ' + name);
  }
  if (process.env.ANT_DESKTOP_ACTION === 'onetap') {
    await win.webContents.executeJavaScript(
      'window.__antShow && window.__antShow("channels")');
    await new Promise((r) => setTimeout(r, 2500));
    await win.webContents.executeJavaScript(
      'document.querySelector("#oneTapChannel") && document.querySelector("#oneTapChannel").click()');
    await new Promise((r) => setTimeout(r, 1200));
    const confirmImg = await win.webContents.capturePage();
    fs.writeFileSync(path.join(dir, 'channels_confirm.png'), confirmImg.toPNG());
    console.log('SHOT channels_confirm');
    await win.webContents.executeJavaScript(
      'document.querySelector("#modalYes") && document.querySelector("#modalYes").click()');
    await new Promise((r) => setTimeout(r, 6000));
    const pendingImg = await win.webContents.capturePage();
    fs.writeFileSync(path.join(dir, 'channels_pending.png'), pendingImg.toPNG());
    console.log('SHOT channels_pending');
  }
  console.log('SHOTS DONE');
  app.quit();
}

function createWindow() {
  win = new BrowserWindow({
    width: 1280, height: 860, minWidth: 1020, minHeight: 680,
    backgroundColor: '#0a0e1a',
    title: 'ANT',
    icon: path.join(__dirname, '..', 'assets', 'icon.png'),
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });
  win.setMenuBarVisibility(false);
  win.loadFile(path.join(__dirname, 'renderer', 'index.html'));
  win.webContents.on('did-finish-load', () => { screenshotRun().catch((e) => { console.error(e); app.quit(); }); });
}

app.whenReady().then(() => {
  loadSettings();
  registerIpc();
  createWindow();
  autoStart();
  peerTick();
  setInterval(peerTick, 10000);
  app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
});
app.on('before-quit', (event) => {
  if (quitting || !settings || settings.attachOnly) return;
  if (!procs.running('ant') && !procs.running('core')) return;
  event.preventDefault();
  quitting = true;
  gracefulShutdown().finally(() => app.quit());
});
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
