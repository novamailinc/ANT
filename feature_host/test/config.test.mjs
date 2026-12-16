import test from "node:test";
import assert from "node:assert/strict";
import { fallbackConfig, validateConfig, handle, canonical, b64urlEncode, b64urlDecode } from "../src/index.js";

async function makeEnv() {
  const pair = await crypto.subtle.generateKey("Ed25519", true, ["sign", "verify"]);
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  const spki = new Uint8Array(await crypto.subtle.exportKey("spki", pair.publicKey));
  const store = new Map();
  const env = {
    SIGNING_PRIVATE_KEY_PKCS8_B64URL: b64urlEncode(pkcs8),
    PUBLIC_KEY_B64URL: b64urlEncode(spki.slice(-32)),
    KEY_ID: "test key",
    ADMIN_TOKEN: "test admin token value",
    FEATURE_KV: {
      async get(k) { return store.has(k) ? store.get(k) : null; },
      async put(k, v) { store.set(k, v); },
    },
  };
  return { env, pair, store };
}

function clone(v) { return JSON.parse(JSON.stringify(v)); }

test("fallback config is valid", () => {
  assert.deepEqual(validateConfig(fallbackConfig()), []);
});

test("money and identity fields are refused anywhere", () => {
  for (const bad of [
    { amount: 5 }, { feeRate: 2 }, { address: "x" }, { seed: "x" },
    { balance: 1 }, { recipient: "x" }, { invoice: "x" }, { script: "x" },
    { url: "x" }, { apiKey: "x" }, { userId: "x" },
  ]) {
    const cfg = fallbackConfig();
    Object.assign(cfg.features[0], bad);
    assert.ok(validateConfig(cfg).length > 0, JSON.stringify(bad));
  }
});

test("unknown keys, bad actions, links and amounts in copy are refused", () => {
  let cfg = fallbackConfig();
  cfg.extraThing = true;
  assert.ok(validateConfig(cfg).length > 0);

  cfg = fallbackConfig();
  cfg.features[0].action = "openAnything";
  assert.ok(validateConfig(cfg).length > 0);

  cfg = fallbackConfig();
  cfg.copy.banner = { visible: true, title: "Go", body: "Visit https://example.com now", tone: "info" };
  assert.ok(validateConfig(cfg).length > 0);

  cfg = fallbackConfig();
  cfg.copy.banner = { visible: true, title: "Pay", body: "Send 0.001 BTC today", tone: "info" };
  assert.ok(validateConfig(cfg).length > 0);

  cfg = fallbackConfig();
  cfg.layout.sections[0].visible = false;
  assert.ok(validateConfig(cfg).length > 0, "balance section can never be hidden");
});

test("signed config verifies and tampering fails", async () => {
  const { env, pair } = await makeEnv();
  const res = await handle(new Request("https://host.test/v1/config"), env);
  assert.equal(res.status, 200);
  const envelope = await res.json();
  const ok = await crypto.subtle.verify(
    "Ed25519", pair.publicKey,
    b64urlDecode(envelope.signature),
    new TextEncoder().encode(envelope.payload),
  );
  assert.equal(ok, true);
  const tampered = envelope.payload.replace('"percent":100', '"percent":1');
  const bad = await crypto.subtle.verify(
    "Ed25519", pair.publicKey,
    b64urlDecode(envelope.signature),
    new TextEncoder().encode(tampered),
  );
  assert.equal(bad, false);
  assert.equal(canonical(JSON.parse(envelope.payload)), envelope.payload);
});

test("admin needs the token, updates move forward only, kill switch works", async () => {
  const { env } = await makeEnv();
  const cfg = fallbackConfig();
  cfg.configVersion = 2;
  cfg.copy.homeSubtitle = "Bitcoin for everyone on AETHER";

  let res = await handle(new Request("https://host.test/admin/config", {
    method: "PUT", body: JSON.stringify(cfg),
  }), env);
  assert.equal(res.status, 401);

  const auth = { authorization: "Bearer test admin token value", "content-type": "application/json" };
  res = await handle(new Request("https://host.test/admin/config", {
    method: "PUT", headers: auth, body: JSON.stringify(cfg),
  }), env);
  assert.equal(res.status, 200);

  res = await handle(new Request("https://host.test/admin/config", {
    method: "PUT", headers: auth, body: JSON.stringify(cfg),
  }), env);
  assert.equal(res.status, 409, "replay of the same version is refused");

  const poisoned = clone(cfg);
  poisoned.configVersion = 3;
  poisoned.features[0].amount = 10;
  res = await handle(new Request("https://host.test/admin/config", {
    method: "PUT", headers: auth, body: JSON.stringify(poisoned),
  }), env);
  assert.equal(res.status, 422);

  res = await handle(new Request("https://host.test/admin/kill-switch", {
    method: "POST", headers: auth, body: JSON.stringify({ enabled: true }),
  }), env);
  assert.equal(res.status, 200);
  let body = await res.json();
  assert.equal(body.killSwitch, true);
  assert.equal(body.configVersion, 3);

  res = await handle(new Request("https://host.test/v1/config"), env);
  let envelope = await res.json();
  assert.equal(JSON.parse(envelope.payload).killSwitch, true);

  res = await handle(new Request("https://host.test/admin/kill-switch", {
    method: "POST", headers: auth, body: JSON.stringify({ enabled: false }),
  }), env);
  body = await res.json();
  assert.equal(body.killSwitch, false);
  assert.equal(body.configVersion, 4);

  res = await handle(new Request("https://host.test/admin/rollback", {
    method: "POST", headers: auth, body: "{}",
  }), env);
  assert.equal(res.status, 200);
  body = await res.json();
  assert.equal(body.configVersion, 5);
  assert.equal(body.killSwitch, true, "rollback restores prior content at a new version");
});

test("corrupt stored config falls back safely", async () => {
  const { env, store } = await makeEnv();
  store.set("config:current", "{broken json");
  const res = await handle(new Request("https://host.test/v1/config"), env);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("x-config-source"), "fallback");
});

test("D1 storage refuses a version that does not move forward", async () => {
  const { env } = await makeEnv();
  let row = null;
  env.FEATURE_DB = {
    prepare(sql) {
      return {
        bind(version, current, previous) {
          this.args = { version, current, previous };
          return this;
        },
        async first() { return row; },
        async run() {
          const a = this.args;
          if (row && !(a.version > row.version)) return { meta: { changes: 0 } };
          row = { version: a.version, current: a.current, previous: a.previous };
          return { meta: { changes: 1 } };
        },
      };
    },
  };
  delete env.FEATURE_KV;
  const auth = { authorization: "Bearer test admin token value", "content-type": "application/json" };
  const cfg = fallbackConfig();
  cfg.configVersion = 7;
  let res = await handle(new Request("https://host.test/admin/config", {
    method: "PUT", headers: auth, body: JSON.stringify(cfg),
  }), env);
  assert.equal(res.status, 200);
  // Simulate a racing writer that read stale state: row is newer than the write.
  row = { version: 9, current: row.current, previous: null };
  const stale = fallbackConfig();
  stale.configVersion = 8;
  res = await handle(new Request("https://host.test/admin/config", {
    method: "PUT", headers: auth, body: JSON.stringify(stale),
  }), env);
  assert.equal(res.status, 409);
});

test("freshness pass renews only near expiry and never changes content", async () => {
  const { refreshIfExpiring } = await import("../src/index.js");
  const { env, store } = await makeEnv();
  const auth = { authorization: "Bearer test admin token value", "content-type": "application/json" };
  const cfg = fallbackConfig();
  cfg.configVersion = 3;
  await handle(new Request("https://host.test/admin/config", {
    method: "PUT", headers: auth, body: JSON.stringify(cfg),
  }), env);
  assert.equal(await refreshIfExpiring(env, new Date()), false, "fresh config is left alone");
  const nearExpiry = new Date(Date.parse(cfg.expiresAt) - 3600 * 1000);
  assert.equal(await refreshIfExpiring(env, nearExpiry), true);
  const stored = JSON.parse(store.get("config:current"));
  assert.equal(stored.configVersion, 4);
  assert.deepEqual(stored.features, cfg.features);
  assert.equal(stored.killSwitch, cfg.killSwitch);
});
