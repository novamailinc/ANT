'use strict';
/* QR encode and decode proof, price math, unavailable state, address book. */
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const QRCode = require('qrcode');
const jsQR = require('jsqr');
const { PNG } = require('pngjs');
const { fiatValue, formatFiat, getPrice } = require('../src/price');
const { loadAddresses, addAddress, setLabel, receivedByAddress } = require('../src/addresses');

let n = 0;
function ok(cond, msg) { assert.ok(cond, msg); n++; }

async function decodeQr(text) {
  const png = await QRCode.toBuffer(text, { errorCorrectionLevel: 'M', margin: 2, width: 640, type: 'png' });
  const img = PNG.sync.read(png);
  const decoded = jsQR(new Uint8ClampedArray(img.data), img.width, img.height);
  return decoded && decoded.data;
}

(async () => {
  const address = 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh';
  ok(await decodeQr(address) === address, 'address QR decodes to exact address');
  const invoice = 'antbc10u1pexamplepaymentrequest000000000000000000000000000000';
  ok(await decodeQr(invoice) === invoice, 'payment request QR decodes exactly');

  const price = { usd: 100000, ngn: 150000000, source: 'Test', at: Date.now() };
  ok(fiatValue(100000000, price, 'USD') === 100000, 'one BTC in USD');
  ok(fiatValue(100000, price, 'USD') === 100, '0.001 BTC in USD');
  ok(fiatValue(100000, price, 'NGN') === 150000, '0.001 BTC in NGN');
  ok(formatFiat(100000, price, 'USD') === '$100.00 USD', 'USD format');
  ok(formatFiat(100000, price, 'NGN').includes('NGN'), 'NGN format');
  ok(fiatValue(100000, { unavailable: true }, 'USD') === null, 'unavailable gives null, never fake');
  ok(formatFiat(100000, null, 'USD') === null, 'no price gives null');

  process.env.ANT_DESKTOP_PRICE_OFF = '1';
  const off = await getPrice(true);
  ok(off.unavailable === true, 'price off state is honest unavailable');
  delete process.env.ANT_DESKTOP_PRICE_OFF;

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'antaddr'));
  const settingsFile = path.join(dir, 'settings.json');
  addAddress(settingsFile, address);
  addAddress(settingsFile, address);
  ok(loadAddresses(settingsFile).length === 1, 'address dedupe');
  addAddress(settingsFile, 'bc1qsecondaddress000000000000000000000000', 'Savings');
  ok(loadAddresses(settingsFile).length === 2, 'second address added');
  setLabel(settingsFile, address, 'Main');
  ok(loadAddresses(settingsFile).find((a) => a.address === address).label === 'Main', 'label saved');
  const totals = receivedByAddress([
    { output_details: [{ address, amount: 50000 }, { address, amount: 25000 }] },
    { output_details: [{ address: 'bc1qother', amount: 1000 }] }
  ]);
  ok(totals[address] === 75000n, 'received total per address exact');
  fs.rmSync(dir, { recursive: true, force: true });

  console.log('qrprice tests passed: ' + n + ' assertions');
})().catch((e) => { console.error(e); process.exit(1); });
