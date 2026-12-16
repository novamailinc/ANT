// Admin client for the ANT feature host.
// Reads the token from .admin_token.local and never prints it.
// Commands: get, put FILE, kill on, kill off, rollback
// Put refreshes the version and dates for you, so an edited example
// file can be sent as it stands.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const base = JSON.parse(readFileSync(join(root, "deployment.json"), "utf8")).url;
const token = readFileSync(join(root, ".admin_token.local"), "utf8").trim();

async function call(method, path, body) {
  const res = await fetch(base + path, {
    method,
    headers: { authorization: "Bearer " + token, "content-type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, body: await res.json() };
}

const cmd = process.argv[2];
let result;
if (cmd === "get") {
  result = await call("GET", "/admin/config");
} else if (cmd === "put") {
  const cfg = JSON.parse(readFileSync(process.argv[3], "utf8"));
  const current = await call("GET", "/admin/config");
  if (current.status !== 200) {
    console.log(JSON.stringify(current.body, null, 2));
    process.exit(1);
  }
  const now = new Date();
  cfg.configVersion = current.body.config.configVersion + 1;
  cfg.issuedAt = now.toISOString();
  cfg.expiresAt = new Date(now.getTime() + 7 * 24 * 3600 * 1000).toISOString();
  result = await call("PUT", "/admin/config", cfg);
} else if (cmd === "kill") {
  result = await call("POST", "/admin/kill-switch", { enabled: process.argv[3] === "on" });
} else if (cmd === "rollback") {
  result = await call("POST", "/admin/rollback", {});
} else {
  console.error("usage: node scripts/admin.mjs get | put FILE | kill on | kill off | rollback");
  process.exit(2);
}
console.log(JSON.stringify(result.body, null, 2));
process.exit(result.status === 200 ? 0 : 1);
