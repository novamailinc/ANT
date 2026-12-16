'use strict';
/* Regression test for the wallet create refresh defect.
   The status poll used to rebuild the create screen every 6 seconds,
   wiping the tick box, both password fields and focus, so setup could
   never finish. This harness loads the real renderer with a minimal
   DOM, shows dummy recovery words, ticks the box, types a password,
   fires several polls plus a forced render, and proves the form
   survives and Create wallet succeeds exactly once. Dummy words and
   a dummy password only. Nothing secret is printed. */
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const assert = require('assert');
const money = require('../src/money');

class El {
  constructor(tag, attrs, doc) {
    this.tagName = tag.toUpperCase();
    this.doc = doc;
    this.id = attrs.id || '';
    this.type = attrs.type || (tag === 'input' ? 'text' : '');
    this.className = attrs.class || '';
    this.value = attrs.value || '';
    this.checked = 'checked' in attrs;
    this.disabled = 'disabled' in attrs;
    this.dataset = {};
    for (const [k, v] of Object.entries(attrs)) {
      if (k.startsWith('data-')) {
        const camel = k.slice(5).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
        this.dataset[camel] = v;
      }
    }
    this.children = [];
    this._html = '';
    this._listeners = {};
    this.onclick = null;
    this.onchange = null;
    this.onkeydown = null;
    this.selectionStart = null;
    this.selectionEnd = null;
    this.textContent = '';
  }
  set innerHTML(html) {
    // Browsers drop focus to the body when the focused node is replaced.
    if (this.doc.activeElement && this.contains(this.doc.activeElement)) {
      this.doc.activeElement = null;
    }
    this._html = String(html);
    this.children = parseEls(this._html, this.doc);
    for (const c of this.children) c.parent = this;
  }
  get innerHTML() { return this._html; }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  querySelectorAll(sel) {
    const all = [];
    const walk = (el) => { for (const c of el.children) { all.push(c); walk(c); } };
    walk(this);
    return all.filter((el) => matches(el, sel));
  }
  contains(el) {
    let cur = el;
    while (cur) { if (cur === this) return true; cur = cur.parent; }
    return false;
  }
  addEventListener(name, fn) { (this._listeners[name] = this._listeners[name] || []).push(fn); }
  fire(name) { for (const fn of this._listeners[name] || []) fn({ target: this }); }
  focus() { this.doc.activeElement = this; }
  setSelectionRange(a, b) { this.selectionStart = a; this.selectionEnd = b; }
  click() { if (this.onclick) return this.onclick(); }
  appendChild(el) { el.parent = this; this.children.push(el); return el; }
  remove() {}
}
function matches(el, sel) {
  sel = sel.trim();
  if (sel.startsWith('#')) return el.id === sel.slice(1);
  if (sel.startsWith('.')) return el.className.split(/\s+/).includes(sel.slice(1));
  if (sel.startsWith('[')) {
    const m = sel.match(/^\[data-([a-z-]+)(?:="([^"]*)")?\]$/);
    if (!m) return false;
    const camel = m[1].replace(/-([a-z])/g, (_, c) => c.toUpperCase());
    return m[2] === undefined ? camel in el.dataset : el.dataset[camel] === m[2];
  }
  return sel.split(',').map((s) => s.trim().toUpperCase()).includes(el.tagName);
}
function parseEls(html, doc) {
  const els = [];
  const re = /<(input|button|select|textarea|div|span|label|nav|section|main|aside|details|summary|pre|img|p|h1|small|b)\b([^>]*)>/g;
  let m;
  while ((m = re.exec(html))) {
    const attrs = {};
    const are = /([a-zA-Z-]+)(?:="([^"]*)")?/g;
    let a;
    while ((a = are.exec(m[2]))) attrs[a[1]] = a[2] === undefined ? '' : a[2];
    if (['input', 'button', 'select', 'textarea'].includes(m[1]) || attrs.id || Object.keys(attrs).some((k) => k.startsWith('data-'))) {
      els.push(new El(m[1], attrs, doc));
    }
  }
  return els;
}

const doc = {
  activeElement: null,
  roots: {},
  querySelector(sel) {
    if (this.roots[sel]) return this.roots[sel];
    for (const root of Object.values(this.roots)) {
      const found = root.querySelector(sel);
      if (found) return found;
    }
    return null;
  },
  querySelectorAll(sel) {
    const out = [];
    for (const root of Object.values(this.roots)) out.push(...root.querySelectorAll(sel));
    return out;
  },
  createElement(tag) { return new El(tag, {}, this); }
};
for (const id of ['#nav', '#syncStatus', '#content', '#toastRoot', '#modalRoot']) {
  doc.roots[id] = new El('div', { id: id.slice(1) }, doc);
}

let antState = 'NON_EXISTING';
let initCalls = 0;
let genCalls = 0;
const dummyWords = Array.from({ length: 24 }, (_, i) => 'dummy' + (i + 1));
const ok = (data) => Promise.resolve({ ok: true, data });
const api = {
  status: () => ok({
    antState, antError: '', coreError: '', info: null, core: null,
    walletBalance: null, channelBalance: null, peerStatus: { known: 0, connected: 0 },
    price: { unavailable: true }, currency: 'USD', settings: {}, startupError: ''
  }),
  genSeed: () => { genCalls++; return ok({ cipher_seed_mnemonic: dummyWords }); },
  initWallet: (arg) => {
    initCalls++;
    assert.strictEqual(arg.seedWords.length, 24);
    assert.ok(arg.password.length >= 8);
    antState = 'WAITING_TO_START';
    return ok({});
  },
  unlockWallet: () => { antState = 'SERVER_ACTIVE'; return ok({}); },
  payments: () => ok({ payments: [] }),
  invoices: () => ok({ invoices: [] }),
  transactions: () => ok({ transactions: [] }),
  qr: () => ok({ dataUrl: 'data:image/png;base64,x' })
};
const intervals = [];
const sandbox = {
  console, setTimeout, clearTimeout, BigInt, Promise, Array, Object, String, Number, JSON, Math, Date,
  document: doc,
  window: { antDesktop: api, AntMoney: money },
  setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; }
};
sandbox.window.document = doc;
vm.createContext(sandbox);
const src = fs.readFileSync(path.join(__dirname, '..', 'src', 'renderer', 'app.js'), 'utf8');
vm.runInContext(src, sandbox);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const $ = (sel) => doc.querySelector(sel);

(async () => {
  await sleep(30);
  assert.ok($('#genSeed'), 'create screen shows Show my recovery words');
  await $('#genSeed').click();
  await sleep(30);
  assert.strictEqual(genCalls, 1);
  assert.ok($('#seedConfirm'), 'tick box present after words shown');
  assert.ok($('#createPassword') && $('#createPassword2'), 'password fields present');

  // Person ticks the box and types the password.
  const tick = $('#seedConfirm');
  tick.checked = true;
  tick.fire('change');
  if (tick.onchange) tick.onchange();
  const pw = $('#createPassword');
  pw.value = 'dummy password 123';
  pw.fire('input');
  const pw2 = $('#createPassword2');
  pw2.value = 'dummy password 123';
  pw2.fire('input');
  pw2.focus();
  pw2.selectionStart = 5; pw2.selectionEnd = 5;

  // Several status polls with the same gate. None may rebuild the form.
  assert.strictEqual(intervals.length, 1, 'one poll interval registered');
  for (let i = 0; i < 4; i++) { await intervals[0].fn(); await sleep(10); }
  assert.strictEqual($('#seedConfirm'), tick, 'tick box element not rebuilt by polls');
  assert.strictEqual($('#seedConfirm').checked, true, 'tick survives polls');
  assert.strictEqual($('#createPassword').value, 'dummy password 123', 'password survives polls');
  assert.strictEqual($('#createPassword2').value, 'dummy password 123', 'repeat password survives polls');
  assert.strictEqual(doc.activeElement, pw2, 'focus survives polls');
  console.log('PASS polls during create preserve tick, passwords and focus');

  // Even a forced render preserves the form.
  sandbox.window.__antShow('create');
  assert.strictEqual($('#seedConfirm').checked, true, 'tick survives forced render');
  assert.strictEqual($('#createPassword').value, 'dummy password 123', 'password survives forced render');
  console.log('PASS forced render preserves create form state');

  // Create succeeds exactly once even if clicked twice.
  const btn = $('#createWallet');
  const first = btn.click();
  const second = btn.click();
  await Promise.all([first, second]);
  await sleep(30);
  assert.strictEqual(initCalls, 1, 'initWallet called exactly once');
  assert.ok(doc.roots['#content'].innerHTML.includes('Wallet open'),
    'syncing screen after create, not the create form again');
  assert.ok(!doc.roots['#content'].innerHTML.includes('genSeed'),
    'create form does not come back after success');
  antState = 'SERVER_ACTIVE';
  await intervals[0].fn();
  await sleep(10);
  assert.ok(doc.roots['#content'].innerHTML.includes('Total balance'), 'Home loads after create');
  console.log('PASS create wallet succeeds once, syncing screen, then Home loads');

  // Polls on Home with no typing still refresh the balance screen.
  await intervals[0].fn();
  await sleep(10);
  assert.ok(doc.roots['#content'].innerHTML.includes('Total balance'), 'Home still loads after poll');
  console.log('PASS home poll refresh still works');
  console.log('ALL CREATE STABILITY TESTS PASSED');
})().catch((e) => { console.error('FAIL', e.message); process.exit(1); });
