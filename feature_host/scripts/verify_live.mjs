// Fetch the live config and verify its signature against the pinned public key.
// Usage: node scripts/verify_live.mjs [config url]
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const pinned = JSON.parse(readFileSync(join(root, "public_key.json"), "utf8"));
const url = process.argv[2] || JSON.parse(readFileSync(join(root, "deployment.json"), "utf8")).configUrl;

function b64urlDecode(text) {
  return Buffer.from(text.replace(/-/g, "+").replace(/_/g, "/"), "base64");
}

const res = await fetch(url, { headers: { accept: "application/json" } });
if (!res.ok) {
  console.error("live config HTTP " + res.status);
  process.exit(1);
}
const envelope = await res.json();
if (envelope.publicKey !== pinned.publicKey) {
  console.error("public key in envelope does not match the pinned public key");
  process.exit(1);
}
// Raw Ed25519 public key wrapped in a fixed SPKI prefix for WebCrypto import.
const spkiPrefix = Buffer.from("302a300506032b6570032100", "hex");
const key = await crypto.subtle.importKey(
  "spki", Buffer.concat([spkiPrefix, b64urlDecode(pinned.publicKey)]),
  { name: "Ed25519" }, false, ["verify"],
);
const ok = await crypto.subtle.verify(
  "Ed25519", key, b64urlDecode(envelope.signature),
  new TextEncoder().encode(envelope.payload),
);
if (!ok) {
  console.error("signature verification failed");
  process.exit(1);
}
const cfg = JSON.parse(envelope.payload);
console.log(JSON.stringify({
  verified: true,
  url,
  configVersion: cfg.configVersion,
  killSwitch: cfg.killSwitch,
  rolloutPercent: cfg.rollout.percent,
  minAppVersion: cfg.rollout.minAppVersion,
  features: cfg.features.length,
  homeSubtitle: cfg.copy.homeSubtitle,
  source: res.headers.get("x-config-source"),
}, null, 2));
