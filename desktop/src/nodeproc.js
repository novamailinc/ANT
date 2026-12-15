'use strict';
// Settings, binary detection, config writing and process management.
// The app starts Bitcoin Core and ANT together automatically. Network
// safety gates live in the node build, never in interface copy.
const fs = require('fs');
const path = require('path');
const os = require('os');
const { spawn, execFile } = require('child_process');
const net = require('net');

const isWin = process.platform === 'win32';
const exe = (name) => (isWin ? name + '.exe' : name);

function defaultSettings(userDataDir) {
  const home = os.homedir();
  const base = path.join(home, 'ANT');
  return {
    alias: 'ant_operator',
    antBin: '', antcliBin: '', coreBin: '', coreCliBin: '',
    antDir: path.join(base, 'ant'),
    coreDir: path.join(base, 'bitcoin'),
    peerPort: 19735, rpcPort: 11009, restPort: 18080,
    corePeerPort: 18444, coreRpcPort: 18443,
    zmqBlockPort: 28332, zmqTxPort: 28333,
    listenHost: '127.0.0.1',
    externalHost: '',
    bootstrapPeers: [],
    attachOnly: false,
    setupDone: false,
    userDataDir: userDataDir || ''
  };
}


function isPortFree(port, host) {
  return new Promise((resolve) => {
    const srv = net.createServer();
    srv.once('error', () => resolve(false));
    srv.listen(port, host || '127.0.0.1', () => srv.close(() => resolve(true)));
  });
}
async function findFreePort(preferred, used) {
  let port = Number(preferred) || 0;
  for (let i = 0; i < 200; i++) {
    const candidate = port + i;
    if (candidate > 65535) break;
    if (used && used.has(candidate)) continue;
    if (await isPortFree(candidate)) { if (used) used.add(candidate); return candidate; }
  }
  throw new Error('No free local port found near ' + preferred + '. Close other node software and reopen ANT.');
}
// If another node already occupies a configured port, move this app node
// to free ports instead of crash looping on bind errors. Caller checks
// first whether the running node is ours and reusable.
async function allocateFreePorts(settings) {
  const keys = ['peerPort','rpcPort','restPort','corePeerPort','coreRpcPort','zmqBlockPort','zmqTxPort'];
  const used = new Set();
  const changes = {};
  for (const key of keys) {
    const current = Number(settings[key]);
    if (current && !used.has(current) && await isPortFree(current)) { used.add(current); continue; }
    const free = await findFreePort(current || 20000, used);
    changes[key] = { from: current, to: free };
    settings[key] = free;
  }
  return changes;
}

function candidatePaths(name) {
  const home = os.homedir();
  const list = [];
  if (isWin) {
    list.push(path.join('C:\\ant_operator_b\\bin', exe(name)));
    list.push(path.join('C:\\ant_operator_b\\bitcoin\\bin', exe(name)));
    list.push(path.join('C:\\Program Files\\Bitcoin\\daemon', exe(name)));
    list.push(path.join('C:\\Program Files\\ANT', exe(name)));
    list.push(path.join(home, 'ANT', 'bin', exe(name)));
  } else {
    list.push(path.join(home, 'ANT', 'bin', name));
    list.push(path.join('/usr/local/bin', name));
    list.push(path.join('/usr/bin', name));
    list.push(path.join(home, '.local', 'bin', name));
  }
  return list;
}

function which(name) {
  return new Promise((resolve) => {
    const cmd = isWin ? 'where' : 'which';
    execFile(cmd, [name], { timeout: 5000 }, (err, stdout) => {
      if (err) return resolve('');
      const first = String(stdout).split(/\r?\n/).map((s) => s.trim()).filter(Boolean)[0];
      resolve(first || '');
    });
  });
}

async function detectBinaries(settings) {
  const found = {};
  const map = { antBin: 'ant', antcliBin: 'antcli', coreBin: 'bitcoind', coreCliBin: 'bitcoin-cli' };
  for (const [key, name] of Object.entries(map)) {
    if (settings[key] && fs.existsSync(settings[key])) { found[key] = settings[key]; continue; }
    let hit = '';
    for (const p of candidatePaths(name)) { if (fs.existsSync(p)) { hit = p; break; } }
    if (!hit) hit = await which(name);
    found[key] = hit || '';
  }
  return found;
}

function binaryVersion(bin, args) {
  return new Promise((resolve) => {
    if (!bin || !fs.existsSync(bin)) return resolve('');
    execFile(bin, args || ['--version'], { timeout: 10000 }, (err, stdout, stderr) => {
      const text = String(stdout || stderr || '').trim().split(/\r?\n/)[0] || '';
      resolve(text.slice(0, 160));
    });
  });
}

function backupIfExists(file) {
  if (!fs.existsSync(file)) return null;
  const stamp = new Date().toISOString().replace(/[:.]/g, '').slice(0, 15);
  const dest = file + '.backup.' + stamp;
  fs.copyFileSync(file, dest);
  return dest;
}

function writeConfigs(s) {
  fs.mkdirSync(s.antDir, { recursive: true });
  fs.mkdirSync(s.coreDir, { recursive: true });
  const antConf = path.join(s.antDir, 'ant.conf');
  const coreConf = path.join(s.coreDir, 'bitcoin.conf');
  const backups = [backupIfExists(antConf), backupIfExists(coreConf)].filter(Boolean);
  const listen = s.listenHost + ':' + s.peerPort;
  const external = s.externalHost ? '\nexternalip=' + s.externalHost + ':' + s.peerPort : '';
  const antText = [
    '; ANT Desktop node configuration. Written automatically.',
    '[Application Options]',
    'alias=' + s.alias,
    'antdir=' + s.antDir,
    'listen=' + listen + external,
    'rpclisten=127.0.0.1:' + s.rpcPort,
    'restlisten=127.0.0.1:' + s.restPort,
    'noseedbackup=false',
    'debuglevel=info',
    'nobootstrap=true',
    '',
    '[Bitcoin]',
    'bitcoin.regtest=true',
    'bitcoin.mainnet=false',
    'bitcoin.testnet=false',
    'bitcoin.simnet=false',
    'bitcoin.signet=false',
    'bitcoin.node=bitcoind',
    '',
    '[Bitcoind]',
    'bitcoind.dir=' + s.coreDir,
    'bitcoind.rpccookie=' + path.join(s.coreDir, 'regtest', '.cookie'),
    'bitcoind.rpchost=127.0.0.1:' + s.coreRpcPort,
    'bitcoind.zmqpubrawblock=tcp://127.0.0.1:' + s.zmqBlockPort,
    'bitcoind.zmqpubrawtx=tcp://127.0.0.1:' + s.zmqTxPort,
    ''
  ].join('\n');
  const coreText = [
    '# Bitcoin Core configuration written by ANT Desktop automatically.',
    'server=1',
    'regtest=1',
    'txindex=1',
    'disablewallet=1',
    'datadir=' + s.coreDir,
    'dbcache=128',
    'maxmempool=64',
    'maxconnections=32',
    '',
    '[regtest]',
    'port=' + s.corePeerPort,
    'listen=1',
    'bind=' + s.listenHost + ':' + s.corePeerPort,
    'dnsseed=0',
    'fixedseeds=0',
    'discover=0',
    'rpcbind=127.0.0.1',
    'rpcallowip=127.0.0.1',
    'rpcport=' + s.coreRpcPort,
    'rest=0',
    'zmqpubrawblock=tcp://127.0.0.1:' + s.zmqBlockPort,
    'zmqpubrawtx=tcp://127.0.0.1:' + s.zmqTxPort,
    'fallbackfee=0.0001',
    'debug=0',
    ''
  ].join('\n');
  fs.writeFileSync(antConf, antText, { mode: 0o600 });
  fs.writeFileSync(coreConf, coreText, { mode: 0o600 });
  return { antConf, coreConf, backups };
}

class NodeProc {
  constructor(onLog) {
    this.children = { core: null, ant: null };
    this.onLog = onLog || (() => {});
  }
  running(kind) { return !!(this.children[kind] && !this.children[kind].killed && this.children[kind].exitCode === null); }
  start(kind, bin, args) {
    if (this.running(kind)) return { already: true, pid: this.children[kind].pid };
    if (!bin || !fs.existsSync(bin)) throw new Error('Program not found. Check the program locations in Settings.');
    const child = spawn(bin, args, { detached: false, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
    this.children[kind] = child;
    const pipe = (stream) => stream.on('data', (d) => {
      String(d).split(/\r?\n/).filter(Boolean).forEach((line) => this.onLog(kind, line.slice(0, 500)));
    });
    pipe(child.stdout); pipe(child.stderr);
    child.on('exit', (code) => { this.onLog(kind, 'Process exited with code ' + code + '.'); this.children[kind] = null; });
    child.on('error', (e) => this.onLog(kind, 'Process error. ' + e.message));
    return { pid: child.pid };
  }
  kill(kind) {
    const child = this.children[kind];
    if (child && child.exitCode === null) { try { child.kill('SIGTERM'); } catch { /* already gone */ } }
    this.children[kind] = null;
  }
}

function tailFile(file, lines) {
  try {
    const stat = fs.statSync(file);
    const size = Math.min(stat.size, 256 * 1024);
    const fd = fs.openSync(file, 'r');
    const buf = Buffer.alloc(size);
    fs.readSync(fd, buf, 0, size, stat.size - size);
    fs.closeSync(fd);
    return buf.toString('utf8').split(/\r?\n/).slice(-(lines || 200)).join('\n');
  } catch { return ''; }
}

module.exports = { defaultSettings, detectBinaries, binaryVersion, writeConfigs, NodeProc, tailFile, isWin, isPortFree, findFreePort, allocateFreePorts };
