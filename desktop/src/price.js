'use strict';
/* Live Bitcoin price. Real source or honest unavailable, never fake.
   Primary CoinGecko, fallback Coinbase spot for USD and NGN. */
const https = require('https');

let cache = { at: 0, data: null };

function fetchJson(url, timeoutMs) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { headers: { Accept: 'application/json', 'User-Agent': 'ANT-Desktop' }, timeout: timeoutMs || 8000 }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        if (res.statusCode < 200 || res.statusCode >= 300) return reject(new Error('Price source returned status ' + res.statusCode));
        try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
        catch { reject(new Error('Price source returned unreadable data.')); }
      });
    });
    req.on('timeout', () => req.destroy(new Error('Price source did not answer in time.')));
    req.on('error', reject);
  });
}

async function fetchPrice() {
  if (process.env.ANT_DESKTOP_PRICE_OFF === '1') throw new Error('Price unavailable.');
  const override = process.env.ANT_DESKTOP_PRICE_URL;
  if (override) {
    const d = await fetchJson(override);
    const b = d && d.bitcoin;
    if (!b || !(Number(b.usd) > 0)) throw new Error('Price unavailable.');
    return { usd: Number(b.usd), ngn: Number(b.ngn) > 0 ? Number(b.ngn) : null, source: 'CoinGecko', at: Date.now() };
  }
  try {
    const d = await fetchJson('https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd,ngn');
    const b = d && d.bitcoin;
    if (!b || !(Number(b.usd) > 0)) throw new Error('Price unavailable.');
    return { usd: Number(b.usd), ngn: Number(b.ngn) > 0 ? Number(b.ngn) : null, source: 'CoinGecko', at: Date.now() };
  } catch (e1) {
    const [usd, ngn] = await Promise.all([
      fetchJson('https://api.coinbase.com/v2/prices/BTC-USD/spot'),
      fetchJson('https://api.coinbase.com/v2/prices/BTC-NGN/spot').catch(() => null)
    ]);
    const u = Number(usd && usd.data && usd.data.amount);
    if (!(u > 0)) throw e1;
    const n = Number(ngn && ngn.data && ngn.data.amount);
    return { usd: u, ngn: n > 0 ? n : null, source: 'Coinbase', at: Date.now() };
  }
}

async function getPrice(force) {
  if (!force && cache.data && Date.now() - cache.at < 60000) return cache.data;
  try {
    const data = await fetchPrice();
    cache = { at: Date.now(), data };
    return data;
  } catch (e) {
    return { unavailable: true, error: 'Bitcoin price unavailable right now.', at: Date.now() };
  }
}

function fiatValue(sats, price, currency) {
  if (!price || price.unavailable) return null;
  const rate = currency === 'NGN' ? price.ngn : price.usd;
  if (!(rate > 0)) return null;
  return (Number(BigInt(sats || 0)) / 100000000) * rate;
}
function formatFiat(sats, price, currency) {
  const v = fiatValue(sats, price, currency);
  if (v === null) return null;
  const sym = currency === 'NGN' ? '₦' : '$';
  return sym + v.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' ' + currency;
}

module.exports = { getPrice, fetchPrice, fiatValue, formatFiat };
