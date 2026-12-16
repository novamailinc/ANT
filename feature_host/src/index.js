// ANT feature host. Serves signed presentation config only.
// This service never holds user data or money data of any kind.
// Config can order and show approved native cards. Nothing else.

const MAX_BODY_BYTES = 32768;
const CURRENT_KEY = "config:current";
const PREVIOUS_KEY = "config:previous";

export const ALLOWED = {
  top: ["schemaVersion", "configVersion", "issuedAt", "expiresAt", "killSwitch", "rollout", "layout", "copy", "features"],
  rollout: ["percent", "cohort", "minAppVersion", "maxAppVersion"],
  layout: ["sections"],
  section: ["id", "order", "visible"],
  copy: ["homeTitle", "homeSubtitle", "banner"],
  banner: ["visible", "title", "body", "tone"],
  feature: ["id", "kind", "screen", "title", "body", "icon", "order", "visible", "enabled", "action", "minAppVersion"],
};

export const SECTION_IDS = ["balance", "actions", "banner", "features", "education", "channels", "activityPreview"];
export const FEATURE_IDS = ["send", "receive", "activity", "addresses", "channels", "advanced", "settings", "backup", "watchtower", "peers", "help", "learnChannels", "learnBackup", "announcement"];
export const KINDS = ["card", "banner", "education", "announcement"];
export const SCREENS = ["home", "activity", "channels", "advanced", "settings"];
export const ICONS = ["send", "receive", "activity", "addresses", "channels", "advanced", "settings", "backup", "watchtower", "peers", "help", "shield", "bolt", "book", "bell"];
export const ACTIONS = ["none", "openSend", "openReceive", "openActivity", "openAddresses", "openChannels", "openAdvanced", "openSettings", "openHelp"];
export const TONES = ["neutral", "info", "warning"];

// Any key that smells like money, identity or code is refused anywhere.
const FORBIDDEN_KEY_PARTS = [
  "amount", "fee", "address", "seed", "mnemonic", "privatekey", "balance",
  "wallet", "recipient", "destination", "invoice", "payment", "price",
  "satoshi", "sats", "btc", "xpub", "script", "code", "html", "url",
  "link", "deeplink", "redirect", "channelid", "nodeid", "password",
  "secret", "token", "apikey", "key", "account", "user", "email", "phone",
];

const FORBIDDEN_TEXT = [
  /https?:/i, /www\./i, /[<>]/, /javascript:/i, /data:/i, /bitcoin:/i,
  /lightning:/i, /\blnbc/i, /\bantbc/i, /\bbc1[a-z0-9]{8,}/i,
  /\btb1[a-z0-9]{8,}/i, /\bxpub/i, /[0-9a-f]{40,}/i,
  /\d+(\.\d+)?\s*(btc|sats?|satoshis?|usd|ngn)\b/i, /\$\s*\d/,
  /\b(seed phrase|private key|recovery words)\b.*\b(is|are|:)\b/i,
];

export function fallbackConfig(now = new Date()) {
  const issued = new Date(now);
  const expires = new Date(now.getTime() + 7 * 24 * 3600 * 1000);
  return {
    schemaVersion: 1,
    configVersion: 1,
    issuedAt: issued.toISOString(),
    expiresAt: expires.toISOString(),
    killSwitch: false,
    rollout: { percent: 100, cohort: "ant rollout one", minAppVersion: "1.0.0", maxAppVersion: null },
    layout: {
      sections: [
        { id: "balance", order: 10, visible: true },
        { id: "actions", order: 20, visible: true },
        { id: "banner", order: 30, visible: true },
        { id: "features", order: 40, visible: true },
        { id: "education", order: 50, visible: true },
        { id: "channels", order: 60, visible: true },
        { id: "activityPreview", order: 70, visible: true },
      ],
    },
    copy: {
      homeTitle: "ANT",
      homeSubtitle: "Bitcoin on the AETHER network",
      banner: { visible: false, title: "", body: "", tone: "neutral" },
    },
    features: [
      { id: "send", kind: "card", screen: "home", title: "Send", body: "Pay anyone on AETHER", icon: "send", order: 10, visible: true, enabled: true, action: "openSend", minAppVersion: "1.0.0" },
      { id: "receive", kind: "card", screen: "home", title: "Receive", body: "Show your code and get paid", icon: "receive", order: 20, visible: true, enabled: true, action: "openReceive", minAppVersion: "1.0.0" },
      { id: "channels", kind: "card", screen: "home", title: "Channels", body: "Your roads to other people", icon: "channels", order: 30, visible: true, enabled: true, action: "openChannels", minAppVersion: "1.0.0" },
      { id: "activity", kind: "card", screen: "home", title: "Activity", body: "What you sent and received", icon: "activity", order: 40, visible: true, enabled: true, action: "openActivity", minAppVersion: "1.0.0" },
      { id: "addresses", kind: "card", screen: "home", title: "Addresses", body: "Your receiving addresses", icon: "addresses", order: 50, visible: true, enabled: true, action: "openAddresses", minAppVersion: "1.0.0" },
      { id: "advanced", kind: "card", screen: "home", title: "Advanced", body: "Peers, backup and logs", icon: "advanced", order: 60, visible: true, enabled: true, action: "openAdvanced", minAppVersion: "1.0.0" },
      { id: "learnChannels", kind: "education", screen: "home", title: "How channels work", body: "A channel is one road between two people. Payments travel along roads to reach their person.", icon: "book", order: 70, visible: true, enabled: true, action: "openHelp", minAppVersion: "1.0.0" },
      { id: "learnBackup", kind: "education", screen: "home", title: "Keep your backup safe", body: "Your backup words live only with you. ANT never asks for them on a server.", icon: "shield", order: 80, visible: true, enabled: true, action: "openHelp", minAppVersion: "1.0.0" },
    ],
  };
}

function isObject(v) {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function checkKeys(obj, allowed, path, errors) {
  for (const k of Object.keys(obj)) {
    if (!allowed.includes(k)) errors.push(path + "." + k + " is not allowed");
  }
  for (const k of allowed) {
    if (!(k in obj)) errors.push(path + "." + k + " is required");
  }
}

function scanForbidden(value, path, errors) {
  if (Array.isArray(value)) {
    value.forEach((v, i) => scanForbidden(v, path + "[" + i + "]", errors));
    return;
  }
  if (!isObject(value)) return;
  for (const [k, v] of Object.entries(value)) {
    const norm = k.toLowerCase().replace(/[^a-z]/g, "");
    if (FORBIDDEN_KEY_PARTS.some((p) => norm.includes(p))) {
      errors.push(path + "." + k + " is forbidden");
    }
    scanForbidden(v, path + "." + k, errors);
  }
}

function checkText(value, path, max, errors, allowEmpty = false) {
  if (typeof value !== "string") { errors.push(path + " must be text"); return; }
  if (!allowEmpty && value.trim().length === 0) errors.push(path + " must not be empty");
  if (value.length > max) errors.push(path + " is too long");
  for (const re of FORBIDDEN_TEXT) {
    if (re.test(value)) { errors.push(path + " contains forbidden content"); break; }
  }
}

function checkVersion(value, path, errors, nullable = false) {
  if (value === null && nullable) return;
  if (typeof value !== "string" || !/^\d+\.\d+\.\d+$/.test(value)) {
    errors.push(path + " must look like 1.0.0");
  }
}

function checkInt(value, path, min, max, errors) {
  if (!Number.isInteger(value) || value < min || value > max) {
    errors.push(path + " must be a whole number from " + min + " to " + max);
  }
}

export function validateConfig(cfg) {
  const errors = [];
  if (!isObject(cfg)) return ["config must be an object"];
  scanForbidden(cfg, "config", errors);
  checkKeys(cfg, ALLOWED.top, "config", errors);
  if (errors.length) return errors;

  if (cfg.schemaVersion !== 1) errors.push("config.schemaVersion must be 1");
  checkInt(cfg.configVersion, "config.configVersion", 1, 1000000000, errors);
  if (typeof cfg.killSwitch !== "boolean") errors.push("config.killSwitch must be true or false");

  const issued = Date.parse(cfg.issuedAt);
  const expires = Date.parse(cfg.expiresAt);
  if (!Number.isFinite(issued)) errors.push("config.issuedAt must be a date");
  if (!Number.isFinite(expires)) errors.push("config.expiresAt must be a date");
  if (Number.isFinite(issued) && Number.isFinite(expires)) {
    if (expires <= issued) errors.push("config.expiresAt must be after issuedAt");
    if (expires - issued > 30 * 24 * 3600 * 1000) errors.push("config lifetime must be 30 days or less");
  }

  if (!isObject(cfg.rollout)) errors.push("config.rollout must be an object");
  else {
    checkKeys(cfg.rollout, ALLOWED.rollout, "config.rollout", errors);
    checkInt(cfg.rollout.percent, "config.rollout.percent", 0, 100, errors);
    checkText(cfg.rollout.cohort, "config.rollout.cohort", 64, errors);
    checkVersion(cfg.rollout.minAppVersion, "config.rollout.minAppVersion", errors);
    checkVersion(cfg.rollout.maxAppVersion, "config.rollout.maxAppVersion", errors, true);
  }

  if (!isObject(cfg.layout)) errors.push("config.layout must be an object");
  else {
    checkKeys(cfg.layout, ALLOWED.layout, "config.layout", errors);
    if (!Array.isArray(cfg.layout.sections) || cfg.layout.sections.length < 1 || cfg.layout.sections.length > SECTION_IDS.length) {
      errors.push("config.layout.sections has a bad size");
    } else {
      const seen = new Set();
      cfg.layout.sections.forEach((s, i) => {
        const p = "config.layout.sections[" + i + "]";
        if (!isObject(s)) { errors.push(p + " must be an object"); return; }
        checkKeys(s, ALLOWED.section, p, errors);
        if (!SECTION_IDS.includes(s.id)) errors.push(p + ".id is not approved");
        if (seen.has(s.id)) errors.push(p + ".id is repeated");
        seen.add(s.id);
        checkInt(s.order, p + ".order", 0, 1000, errors);
        if (typeof s.visible !== "boolean") errors.push(p + ".visible must be true or false");
        // Balance and actions are the wallet itself. Config may move them, never hide them.
        if ((s.id === "balance" || s.id === "actions") && s.visible !== true) {
          errors.push(p + ".visible must stay true");
        }
      });
      if (!seen.has("balance") || !seen.has("actions")) {
        errors.push("config.layout.sections must include balance and actions");
      }
    }
  }

  if (!isObject(cfg.copy)) errors.push("config.copy must be an object");
  else {
    checkKeys(cfg.copy, ALLOWED.copy, "config.copy", errors);
    checkText(cfg.copy.homeTitle, "config.copy.homeTitle", 40, errors);
    checkText(cfg.copy.homeSubtitle, "config.copy.homeSubtitle", 90, errors);
    if (!isObject(cfg.copy.banner)) errors.push("config.copy.banner must be an object");
    else {
      checkKeys(cfg.copy.banner, ALLOWED.banner, "config.copy.banner", errors);
      if (typeof cfg.copy.banner.visible !== "boolean") errors.push("config.copy.banner.visible must be true or false");
      checkText(cfg.copy.banner.title, "config.copy.banner.title", 60, errors, true);
      checkText(cfg.copy.banner.body, "config.copy.banner.body", 180, errors, true);
      if (!TONES.includes(cfg.copy.banner.tone)) errors.push("config.copy.banner.tone is not approved");
      if (cfg.copy.banner.visible && (!cfg.copy.banner.title.trim() || !cfg.copy.banner.body.trim())) {
        errors.push("a visible banner needs a title and a body");
      }
    }
  }

  if (!Array.isArray(cfg.features) || cfg.features.length > 24) {
    errors.push("config.features must be a list of 24 or fewer");
  } else {
    const seen = new Set();
    cfg.features.forEach((f, i) => {
      const p = "config.features[" + i + "]";
      if (!isObject(f)) { errors.push(p + " must be an object"); return; }
      checkKeys(f, ALLOWED.feature, p, errors);
      if (!FEATURE_IDS.includes(f.id)) errors.push(p + ".id is not approved");
      const combo = f.screen + ":" + f.id;
      if (seen.has(combo)) errors.push(p + " repeats a feature on one screen");
      seen.add(combo);
      if (!KINDS.includes(f.kind)) errors.push(p + ".kind is not approved");
      if (!SCREENS.includes(f.screen)) errors.push(p + ".screen is not approved");
      checkText(f.title, p + ".title", 60, errors);
      checkText(f.body, p + ".body", 220, errors, true);
      if (!ICONS.includes(f.icon)) errors.push(p + ".icon is not in the approved native set");
      checkInt(f.order, p + ".order", 0, 1000, errors);
      if (typeof f.visible !== "boolean") errors.push(p + ".visible must be true or false");
      if (typeof f.enabled !== "boolean") errors.push(p + ".enabled must be true or false");
      if (!ACTIONS.includes(f.action)) errors.push(p + ".action is not approved");
      checkVersion(f.minAppVersion, p + ".minAppVersion", errors);
    });
  }
  return errors;
}

export function canonical(value) {
  if (value === null || typeof value !== "object") return JSON.stringify(value);
  if (Array.isArray(value)) return "[" + value.map(canonical).join(",") + "]";
  const keys = Object.keys(value).sort();
  return "{" + keys.map((k) => JSON.stringify(k) + ":" + canonical(value[k])).join(",") + "}";
}

export function b64urlEncode(bytes) {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function b64urlDecode(text) {
  const pad = text.length % 4 === 0 ? "" : "=".repeat(4 - (text.length % 4));
  const bin = atob(text.replace(/-/g, "+").replace(/_/g, "/") + pad);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function signPayload(env, payloadText) {
  if (!env.SIGNING_PRIVATE_KEY_PKCS8_B64URL) throw new Error("signing key missing");
  const key = await crypto.subtle.importKey(
    "pkcs8", b64urlDecode(env.SIGNING_PRIVATE_KEY_PKCS8_B64URL),
    { name: "Ed25519" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("Ed25519", key, new TextEncoder().encode(payloadText));
  return b64urlEncode(new Uint8Array(sig));
}

export async function signedEnvelope(env, cfg) {
  const payload = canonical(cfg);
  return {
    payload,
    signature: await signPayload(env, payload),
    algorithm: "Ed25519",
    keyId: env.KEY_ID || "ant feature host key one",
    publicKey: env.PUBLIC_KEY_B64URL || "",
  };
}

function jsonResponse(body, status = 200, extra = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", ...extra },
  });
}

// Storage is D1 in production. One row, primary reads, and a version
// guard inside the write itself, so two admin writes can never move
// the version backward or silently overwrite each other. KV support
// stays only as a local test double, because KV reads can be stale
// across locations and that breaks the forward only version rule.
async function readRow(env) {
  if (env.FEATURE_DB) {
    const row = await env.FEATURE_DB
      .prepare("SELECT current, previous FROM config_state WHERE id = 1")
      .first();
    return row || null;
  }
  if (env.FEATURE_KV) {
    const current = await env.FEATURE_KV.get(CURRENT_KEY);
    if (!current) return null;
    return { current, previous: await env.FEATURE_KV.get(PREVIOUS_KEY) };
  }
  return null;
}

function parseValid(raw) {
  if (!raw) return null;
  try {
    const cfg = JSON.parse(raw);
    return validateConfig(cfg).length === 0 ? cfg : null;
  } catch {
    return null;
  }
}

export async function readStored(env) {
  try {
    const row = await readRow(env);
    return row ? parseValid(row.current) : null;
  } catch {
    return null;
  }
}

export async function readPrevious(env) {
  try {
    const row = await readRow(env);
    return row ? parseValid(row.previous) : null;
  } catch {
    return null;
  }
}

async function sha256(text) {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
}

async function adminOk(request, env) {
  if (!env.ADMIN_TOKEN) return false;
  const header = request.headers.get("authorization") || "";
  if (!header.startsWith("Bearer ")) return false;
  const given = await sha256(header.slice(7));
  const wanted = await sha256(env.ADMIN_TOKEN);
  let diff = 0;
  for (let i = 0; i < given.length; i++) diff |= given[i] ^ wanted[i];
  return diff === 0;
}

async function readJsonBody(request) {
  const raw = await request.text();
  if (raw.length > MAX_BODY_BYTES) throw new Error("body too large");
  return JSON.parse(raw);
}

export async function storeConfig(env, cfg) {
  const current = await readStored(env);
  const previousText = current ? canonical(current) : null;
  if (env.FEATURE_DB) {
    const result = await env.FEATURE_DB
      .prepare(
        "INSERT INTO config_state (id, version, current, previous) VALUES (1, ?, ?, ?) " +
        "ON CONFLICT(id) DO UPDATE SET version = excluded.version, " +
        "current = excluded.current, previous = excluded.previous " +
        "WHERE excluded.version > config_state.version",
      )
      .bind(cfg.configVersion, canonical(cfg), previousText)
      .run();
    return Boolean(result && result.meta && result.meta.changes > 0);
  }
  if (current) await env.FEATURE_KV.put(PREVIOUS_KEY, previousText);
  await env.FEATURE_KV.put(CURRENT_KEY, canonical(cfg));
  return true;
}

function freshDates(cfg, now = new Date()) {
  cfg.issuedAt = now.toISOString();
  cfg.expiresAt = new Date(now.getTime() + 7 * 24 * 3600 * 1000).toISOString();
  return cfg;
}

export async function handle(request, env) {
  const url = new URL(request.url);
  const path = url.pathname;

  if (request.method === "GET" && (path === "/" || path === "/health")) {
    return jsonResponse({
      service: "ANT feature host",
      purpose: "Signed presentation config for the ANT app. No user data and no money data live here.",
      configPath: "/v1/config",
      keyId: env.KEY_ID || "ant feature host key one",
      publicKey: env.PUBLIC_KEY_B64URL || "",
    });
  }

  if (request.method === "GET" && path === "/v1/config") {
    const stored = await readStored(env);
    const cfg = stored || fallbackConfig();
    try {
      const envelope = await signedEnvelope(env, cfg);
      const digest = b64urlEncode(await sha256(envelope.payload + "." + envelope.signature));
      if (request.headers.get("if-none-match") === '"' + digest + '"') {
        return new Response(null, { status: 304, headers: { etag: '"' + digest + '"' } });
      }
      return jsonResponse(envelope, 200, {
        "cache-control": "public, max-age=60",
        etag: '"' + digest + '"',
        "access-control-allow-origin": "*",
        "x-config-source": stored ? "stored" : "fallback",
        "x-config-version": String(cfg.configVersion),
      });
    } catch {
      return jsonResponse({ error: "config signing is not ready" }, 503);
    }
  }

  if (path.startsWith("/admin/")) {
    if (!(await adminOk(request, env))) {
      return jsonResponse({ error: "not authorized" }, 401);
    }
    if (!env.FEATURE_DB && !env.FEATURE_KV) return jsonResponse({ error: "storage is not bound" }, 503);

    if (request.method === "GET" && path === "/admin/config") {
      const stored = await readStored(env);
      return jsonResponse({ stored: Boolean(stored), config: stored || fallbackConfig() });
    }

    if (request.method === "PUT" && path === "/admin/config") {
      let cfg;
      try { cfg = await readJsonBody(request); }
      catch { return jsonResponse({ error: "body must be valid JSON under the size limit" }, 400); }
      const errors = validateConfig(cfg);
      if (errors.length) return jsonResponse({ error: "config refused", details: errors }, 422);
      const current = await readStored(env);
      const floor = current ? current.configVersion : 1;
      if (cfg.configVersion <= floor) {
        return jsonResponse({ error: "configVersion must be greater than " + floor }, 409);
      }
      if (!(await storeConfig(env, cfg))) {
        return jsonResponse({ error: "a newer config already exists" }, 409);
      }
      return jsonResponse({ ok: true, configVersion: cfg.configVersion, killSwitch: cfg.killSwitch });
    }

    if (request.method === "POST" && path === "/admin/kill-switch") {
      let body;
      try { body = await readJsonBody(request); }
      catch { return jsonResponse({ error: "body must be valid JSON" }, 400); }
      if (!isObject(body) || typeof body.enabled !== "boolean" || Object.keys(body).length !== 1) {
        return jsonResponse({ error: "send exactly one field named enabled with true or false" }, 422);
      }
      const current = (await readStored(env)) || fallbackConfig();
      const next = freshDates({ ...current, killSwitch: body.enabled, configVersion: current.configVersion + 1 });
      const errors = validateConfig(next);
      if (errors.length) return jsonResponse({ error: "config refused", details: errors }, 422);
      if (!(await storeConfig(env, next))) {
        return jsonResponse({ error: "a newer config already exists, read current and retry" }, 409);
      }
      return jsonResponse({ ok: true, configVersion: next.configVersion, killSwitch: next.killSwitch });
    }

    if (request.method === "POST" && path === "/admin/rollback") {
      const current = await readStored(env);
      const prev = await readPrevious(env);
      if (!current || !prev) return jsonResponse({ error: "nothing to roll back to" }, 409);
      // Version only ever moves forward, so apps never accept an old replay.
      const next = freshDates({ ...prev, configVersion: current.configVersion + 1 });
      const errors = validateConfig(next);
      if (errors.length) return jsonResponse({ error: "config refused", details: errors }, 422);
      if (!(await storeConfig(env, next))) {
        return jsonResponse({ error: "a newer config already exists, read current and retry" }, 409);
      }
      return jsonResponse({ ok: true, configVersion: next.configVersion, killSwitch: next.killSwitch });
    }

    return jsonResponse({ error: "unknown admin path" }, 404);
  }

  return jsonResponse({ error: "not found" }, 404);
}

// A daily freshness pass keeps a quiet config from expiring under
// the app. Content never changes here. Only the dates and the
// version move, and only when expiry is near.
export async function refreshIfExpiring(env, now = new Date()) {
  const current = await readStored(env);
  if (!current) return false;
  if (Date.parse(current.expiresAt) - now.getTime() > 48 * 3600 * 1000) return false;
  const next = freshDates({ ...current, configVersion: current.configVersion + 1 }, now);
  if (validateConfig(next).length) return false;
  return storeConfig(env, next);
}

export default {
  fetch(request, env) {
    return handle(request, env);
  },
  async scheduled(event, env) {
    await refreshIfExpiring(env);
  },
};
