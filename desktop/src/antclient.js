'use strict';
// ANT REST client. Runs in the Electron main process only.
// Macaroon bytes are read here and never sent to the renderer or logged.
const https = require('https');
const http = require('http');
const fs = require('fs');
const path = require('path');

function b64(s) { return Buffer.from(String(s), 'utf8').toString('base64'); }

class AntClient {
  constructor(settings) { this.s = settings; }
  macaroonHex() {
    const p = path.join(this.s.antDir, 'data', 'chain', 'bitcoin', 'regtest', 'admin.macaroon');
    try { return fs.readFileSync(p).toString('hex'); } catch { return null; }
  }
  caCert() {
    const p = path.join(this.s.antDir, 'tls.cert');
    try { return fs.readFileSync(p); } catch { return null; }
  }
  request(method, route, body, opts = {}) {
    const s = this.s;
    const payload = body === undefined ? null : Buffer.from(JSON.stringify(body), 'utf8');
    const headers = { 'Content-Type': 'application/json' };
    if (!opts.noMacaroon) {
      const mac = this.macaroonHex();
      if (mac) headers['Grpc-Metadata-macaroon'] = mac;
    }
    if (payload) headers['Content-Length'] = payload.length;
    const ca = this.caCert();
    const options = {
      host: '127.0.0.1', port: s.restPort, path: route, method, headers,
      timeout: opts.timeout || 30000,
      ca: ca || undefined,
      // Loopback only. When the node cert is not on disk yet, the wallet
      // unlocker still needs to answer on the same loopback port.
      rejectUnauthorized: !!ca,
      servername: 'localhost'
    };
    return new Promise((resolve, reject) => {
      const req = https.request(options, (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          const text = Buffer.concat(chunks).toString('utf8');
          let data = null;
          try { data = text ? JSON.parse(text) : {}; } catch {
            const lines = text.split(/\r?\n/).filter(Boolean);
            try { data = JSON.parse(lines[lines.length - 1]); } catch { data = { raw: text }; }
          }
          if (res.statusCode >= 200 && res.statusCode < 300) return resolve(data);
          const msg = (data && (data.message || data.error)) || ('ANT returned status ' + res.statusCode);
          const err = new Error(String(msg));
          err.status = res.statusCode; err.data = data;
          reject(err);
        });
      });
      req.on('timeout', () => req.destroy(new Error('ANT did not answer in time. Give it a moment and try again.')));
      req.on('error', (e) => {
        if (e.code === 'ECONNREFUSED') return reject(new Error('ANT is starting. Give it a moment and try again.'));
        reject(e);
      });
      if (payload) req.write(payload);
      req.end();
    });
  }
  // Wallet unlocker routes. Passwords and seed words pass through memory
  // only. Nothing here is logged or stored.
  state() { return this.request('GET', '/v1/state', undefined, { noMacaroon: true, timeout: 5000 }); }
  genSeed() { return this.request('GET', '/v1/genseed', undefined, { noMacaroon: true }); }
  initWallet(password, seedWords) {
    return this.request('POST', '/v1/initwallet', {
      wallet_password: b64(password),
      cipher_seed_mnemonic: seedWords,
      stateless_init: false
    }, { noMacaroon: true, timeout: 120000 });
  }
  unlockWallet(password) {
    return this.request('POST', '/v1/unlockwallet', { wallet_password: b64(password) }, { noMacaroon: true, timeout: 120000 });
  }
  getInfo() { return this.request('GET', '/v1/getinfo'); }
  walletBalance() { return this.request('GET', '/v1/balance/blockchain'); }
  channelBalance() { return this.request('GET', '/v1/balance/channels'); }
  peers() { return this.request('GET', '/v1/peers'); }
  connectPeer(pubkey, host) {
    return this.request('POST', '/v1/peers', { addr: { pubkey, host }, perm: true, timeout: '30' });
  }
  disconnectPeer(pubkey) { return this.request('DELETE', '/v1/peers/' + encodeURIComponent(pubkey)); }
  channels() { return this.request('GET', '/v1/channels'); }
  pendingChannels() { return this.request('GET', '/v1/channels/pending'); }
  closedChannels() { return this.request('GET', '/v1/channels/closed'); }
  openChannel(pubkey, localSats, pushSats) {
    const body = {
      node_pubkey_string: pubkey,
      local_funding_amount: String(localSats),
      push_sat: String(pushSats || 0),
      private: false
    };
    return this.request('POST', '/v1/channels', body, { timeout: 180000 });
  }
  closeChannel(txid, outputIndex, force) {
    const q = force ? '?force=true' : '?force=false';
    return this.request('DELETE', '/v1/channels/' + txid + '/' + outputIndex + q, undefined, { timeout: 180000 });
  }
  invoices() { return this.request('GET', '/v1/invoices?num_max_invoices=100&reversed=true'); }
  addInvoice(valueSats, memo, expirySeconds) {
    return this.request('POST', '/v1/invoices', {
      value: String(valueSats), memo: memo || '', expiry: String(expirySeconds || 3600), private: false
    }, { timeout: 120000 });
  }
  decodeInvoice(payReq) { return this.request('GET', '/v1/payreq/' + encodeURIComponent(payReq)); }
  async payInvoice(payReq, feeLimitSats) {
    const r = await this.request('POST', '/v2/router/send', {
      payment_request: payReq,
      timeout_seconds: 60,
      fee_limit_sat: String(feeLimitSats || 100),
      allow_self_payment: false,
      no_inflight_updates: true
    }, { timeout: 90000 });
    const p = (r && r.result) || r || {};
    if (!p.status) p.status = p.payment_preimage ? 'SUCCEEDED' : 'FAILED';
    if (p.fee_sat === undefined && p.fee !== undefined) p.fee_sat = p.fee;
    if (p.value_sat === undefined && p.value !== undefined) p.value_sat = p.value;
    return p;
  }
  payments() { return this.request('GET', '/v1/payments?include_incomplete=true&max_payments=100&reversed=true'); }
  transactions() { return this.request('GET', '/v1/transactions'); }
  sendCoins(address, amountSats, feeRate) {
    const body = { addr: address, amount: String(amountSats), send_all: false };
    if (feeRate) body.sat_per_vbyte = String(feeRate);
    return this.request('POST', '/v1/transactions', body, { timeout: 120000 });
  }
  newAddress() { return this.request('GET', '/v1/newaddress?type=WITNESS_PUBKEY_HASH'); }
  exportBackup() { return this.request('GET', '/v1/channels/backup'); }
  watchtowerTowers() { return this.request('GET', '/v2/watchtower/client'); }
  watchtowerStats() { return this.request('GET', '/v2/watchtower/client/stats'); }
  watchtowerPolicy() { return this.request('GET', '/v2/watchtower/client/policy'); }
  addTower(pubkey, host) {
    return this.request('POST', '/v2/watchtower/client', { pubkey: Buffer.from(pubkey, 'hex').toString('base64'), address: host });
  }
  stop() { return this.request('POST', '/v1/stop', {}); }
}

// Bitcoin Core JSON RPC over loopback with cookie auth.
class CoreClient {
  constructor(settings) { this.s = settings; }
  cookie() {
    const p = path.join(this.s.coreDir, 'regtest', '.cookie');
    try { return fs.readFileSync(p, 'utf8').trim(); } catch { return null; }
  }
  call(method, params = [], walletName) {
    const cookie = this.cookie();
    const payload = Buffer.from(JSON.stringify({ jsonrpc: '1.0', id: 'antdesktop', method, params }), 'utf8');
    const headers = { 'Content-Type': 'application/json', 'Content-Length': payload.length };
    if (cookie) headers.Authorization = 'Basic ' + Buffer.from(cookie, 'utf8').toString('base64');
    return new Promise((resolve, reject) => {
      const req = http.request({ host: '127.0.0.1', port: this.s.coreRpcPort, path: walletName ? '/wallet/' + encodeURIComponent(walletName) : '/', method: 'POST', headers, timeout: 15000 }, (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          let data = null;
          try { data = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { /* handled below */ }
          if (data && data.error) return reject(new Error(data.error.message || 'Bitcoin Core returned an error.'));
          if (!data) return reject(new Error('Bitcoin Core did not answer cleanly.'));
          resolve(data.result);
        });
      });
      req.on('timeout', () => req.destroy(new Error('Bitcoin Core did not answer in time.')));
      req.on('error', (e) => {
        if (e.code === 'ECONNREFUSED') return reject(new Error('Bitcoin Core is starting. Give it a moment and try again.'));
        reject(e);
      });
      req.write(payload); req.end();
    });
  }
  chainInfo() { return this.call('getblockchaininfo'); }
  async estimateChannelFeeSats() {
    try {
      const r = await this.call('estimatesmartfee', [6]);
      const btcPerKvb = Number(r && r.feerate);
      if (btcPerKvb > 0) {
        const satPerVb = btcPerKvb * 100000;
        return Math.max(300, Math.round(satPerVb * 250));
      }
    } catch { /* fall through to the quiet default */ }
    return 1000;
  }
  networkInfo() { return this.call('getnetworkinfo'); }
  peerInfo() { return this.call('getpeerinfo'); }
  stop() { return this.call('stop'); }
  walletCall(method, params = []) { return this.call(method, params, 'miner'); }
}

module.exports = { AntClient, CoreClient };
