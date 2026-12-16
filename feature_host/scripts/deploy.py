#!/usr/bin/env python3
"""Deploy the ANT feature host to Cloudflare.

Secrets are generated in memory, sent only to api.cloudflare.com as Worker
secrets, and never written to the repo. The admin token is kept in one
local file with owner only permissions so the owner can use the admin
path. Move it to a password manager, then delete that file and rotate.
"""
import argparse
import json
import os
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

sys.path.insert(0, "/opt/muse/skills/custom-connector-setup/bin")
sys.path.insert(0, "/opt/muse/skills/custom-connector-setup/templates/skill/bin")
from dynamic_credentials import add_surrogate_to_request, read_json_response, read_response_body  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
BASE = "https://api.cloudflare.com/client/v4"
ALLOWED = ["api.cloudflare.com"]
CRED = "custom.cloudflare"
WORKER = "antfeaturehost"
DB_NAME = "antfeaturehost"
KEY_ID = "ant feature host key one"


def api(method, path, body=None, raw=None, content_type="application/json"):
    url = BASE + path
    data = raw
    if body is not None:
        data = json.dumps(body).encode()
    req = urllib.request.Request(
        url, data=data, method=method,
        headers={"User-Agent": "ANTFeatureHost/1.0", "Accept": "application/json",
                 "Content-Type": content_type},
    )
    add_surrogate_to_request(req, CRED, allowed_hosts=ALLOWED)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, read_json_response(resp)
    except urllib.error.HTTPError as e:
        try:
            payload = json.loads(read_response_body(e).decode())
        except Exception:
            payload = {"success": False, "errors": [{"message": "unparseable response"}]}
        return e.code, payload


def must(status, payload, what):
    if status >= 400 or not payload.get("success", False):
        errs = payload.get("errors") or []
        detail = "; ".join(str(e.get("message", e)) for e in errs) or "unknown error"
        raise SystemExit(f"BLOCKED {what}: HTTP {status} {detail}")
    return payload.get("result")


def generate_signing_key():
    # Node WebCrypto makes the key pair. Output travels by pipe only.
    code = """
const pair = await crypto.subtle.generateKey("Ed25519", true, ["sign", "verify"]);
const pkcs8 = Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
const spki = Buffer.from(await crypto.subtle.exportKey("spki", pair.publicKey));
const b64url = (b) => b.toString("base64").replace(/\\+/g, "-").replace(/\\//g, "_").replace(/=+$/, "");
process.stdout.write(JSON.stringify({private: b64url(pkcs8), public: b64url(spki.subarray(-32))}));
"""
    out = subprocess.run(
        ["node", "--input-type=module", "-e", code],
        capture_output=True, text=True, check=True,
    )
    return json.loads(out.stdout)


def write_private_file(path, text):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.chmod(path, 0o600)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rotate-signing-key", action="store_true",
                    help="make a new signing key. Apps pinning the old public key will refuse new config until updated")
    ap.add_argument("--rotate-admin-token", action="store_true")
    args = ap.parse_args()

    status, payload = api("GET", "/accounts")
    accounts = must(status, payload, "list accounts")
    if not accounts:
        raise SystemExit("BLOCKED no Cloudflare account is visible to this credential")
    account = accounts[0]["id"]
    print(f"account ok ({len(accounts)} visible)")

    # D1, not KV. Config version must only move forward, and KV reads
    # can be stale across locations, which allowed a stale admin write
    # to land under a newer version during live testing. D1 primary
    # reads plus a version guard inside the write close that hole.
    status, payload = api("GET", f"/accounts/{account}/d1/database")
    databases = must(status, payload, "list D1 databases") or []
    db = next((d for d in databases if d.get("name") == DB_NAME), None)
    if db is None:
        status, payload = api("POST", f"/accounts/{account}/d1/database", {"name": DB_NAME})
        db = must(status, payload, "create D1 database")
        print("D1 database created")
    else:
        print("D1 database reused")
    database_id = db["uuid"]
    status, payload = api(
        "POST", f"/accounts/{account}/d1/database/{database_id}/query",
        {"sql": "CREATE TABLE IF NOT EXISTS config_state (id INTEGER PRIMARY KEY, version INTEGER NOT NULL, current TEXT NOT NULL, previous TEXT)"},
    )
    must(status, payload, "create config table")
    print("config table ready")

    status, payload = api("GET", f"/accounts/{account}/workers/subdomain")
    subdomain = must(status, payload, "read workers subdomain")["subdomain"]
    live_url = f"https://{WORKER}.{subdomain}.workers.dev"

    # What secrets already exist on the deployed script, names only.
    status, payload = api("GET", f"/accounts/{account}/workers/scripts/{WORKER}/secrets")
    existing_secrets = set()
    if status < 400 and payload.get("success"):
        existing_secrets = {s.get("name") for s in (payload.get("result") or [])}

    public_path = ROOT / "public_key.json"
    public_key = None
    if public_path.exists():
        public_key = json.loads(public_path.read_text()).get("publicKey")

    signing_private = None
    if args.rotate_signing_key or not public_key or "SIGNING_PRIVATE_KEY_PKCS8_B64URL" not in existing_secrets:
        if public_key and not args.rotate_signing_key and existing_secrets:
            print("note: signing secret was missing, so a fresh key pair was made")
        pair = generate_signing_key()
        signing_private = pair["private"]
        public_key = pair["public"]
        public_path.write_text(json.dumps({
            "keyId": KEY_ID,
            "algorithm": "Ed25519",
            "publicKey": public_key,
            "note": "Pin this public key in the ANT app. The private key lives only as a Cloudflare Worker secret.",
        }, indent=2) + "\n")
        print("signing key pair generated, public key written to public_key.json")
    else:
        print("existing signing key kept")

    token_path = ROOT / ".admin_token.local"
    admin_token = None
    set_admin = False
    if args.rotate_admin_token or not token_path.exists():
        admin_token = secrets.token_urlsafe(32)
        write_private_file(token_path, admin_token + "\n")
        set_admin = True
        print("admin token generated into .admin_token.local with owner only permissions")
    elif "ADMIN_TOKEN" not in existing_secrets:
        admin_token = token_path.read_text().strip()
        set_admin = True
        print("admin token restored from local file to Worker secret")
    else:
        print("existing admin token kept")

    metadata = {
        "main_module": "index.js",
        "compatibility_date": "2025-01-01",
        "bindings": [
            {"type": "d1", "name": "FEATURE_DB", "id": database_id},
            {"type": "plain_text", "name": "PUBLIC_KEY_B64URL", "text": public_key},
            {"type": "plain_text", "name": "KEY_ID", "text": KEY_ID},
        ],
    }
    boundary = "ant" + uuid.uuid4().hex
    source = (ROOT / "src" / "index.js").read_bytes()
    parts = []
    parts.append(f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n"
                 "Content-Type: application/json\r\n\r\n".encode()
                 + json.dumps(metadata).encode() + b"\r\n")
    parts.append(f"--{boundary}\r\nContent-Disposition: form-data; name=\"index.js\"; filename=\"index.js\"\r\n"
                 "Content-Type: application/javascript+module\r\n\r\n".encode()
                 + source + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    status, payload = api(
        "PUT", f"/accounts/{account}/workers/scripts/{WORKER}",
        raw=b"".join(parts), content_type=f"multipart/form-data; boundary={boundary}",
    )
    must(status, payload, "upload Worker script")
    print("worker uploaded")

    def set_secret(name, value):
        s, p = api("PUT", f"/accounts/{account}/workers/scripts/{WORKER}/secrets",
                   {"name": name, "text": value, "type": "secret_text"})
        must(s, p, f"set secret {name}")
        print(f"secret set: {name}")

    if signing_private:
        set_secret("SIGNING_PRIVATE_KEY_PKCS8_B64URL", signing_private)
        signing_private = None
    if set_admin:
        set_secret("ADMIN_TOKEN", admin_token)
        admin_token = None

    status, payload = api("PUT", f"/accounts/{account}/workers/scripts/{WORKER}/schedules",
                          [{"cron": "17 3 * * *"}])
    must(status, payload, "set daily freshness schedule")
    print("daily freshness schedule set")

    status, payload = api("POST", f"/accounts/{account}/workers/scripts/{WORKER}/subdomain",
                          {"enabled": True, "previews_enabled": False})
    must(status, payload, "enable workers.dev subdomain")
    print("workers.dev route enabled")

    (ROOT / "deployment.json").write_text(json.dumps({
        "worker": WORKER,
        "url": live_url,
        "configUrl": live_url + "/v1/config",
        "d1DatabaseName": DB_NAME,
        "d1DatabaseId": database_id,
        "keyId": KEY_ID,
        "publicKey": public_key,
    }, indent=2) + "\n")

    (ROOT / "wrangler.toml").write_text(
        'name = "antfeaturehost"\n'
        'main = "src/index.js"\n'
        'compatibility_date = "2025-01-01"\n'
        "workers_dev = true\n\n"
        "[triggers]\n"
        'crons = ["17 3 * * *"]\n\n'
        "[[d1_databases]]\n"
        'binding = "FEATURE_DB"\n'
        f'database_name = "{DB_NAME}"\n'
        f'database_id = "{database_id}"\n\n'
        "[vars]\n"
        f'PUBLIC_KEY_B64URL = "{public_key}"\n'
        f'KEY_ID = "{KEY_ID}"\n'
    )

    # Verify live, allowing a short propagation window.
    last = None
    for attempt in range(10):
        time.sleep(3 if attempt else 1)
        proc = subprocess.run(
            ["node", str(ROOT / "scripts" / "verify_live.mjs"), live_url + "/v1/config"],
            capture_output=True, text=True,
        )
        last = proc
        if proc.returncode == 0:
            print(proc.stdout.strip())
            break
        print(f"live check attempt {attempt + 1} not ready yet")
    else:
        print(last.stdout)
        print(last.stderr, file=sys.stderr)
        raise SystemExit("BLOCKED worker deployed but live config did not verify")

    print(f"LIVE {live_url}")
    print(f"CONFIG {live_url}/v1/config")


if __name__ == "__main__":
    main()
