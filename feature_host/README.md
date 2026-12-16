# ANT feature host

Live config address: https://antfeaturehost.kilomene1960.workers.dev/v1/config

This is the server driven layout service for the ANT Android app. It can change feature cards, card order, card visibility, section order, banner copy, education copy and rollout percentage without an app update. It runs as one Cloudflare Worker with one D1 database holding exactly one config row. D1 was chosen over KV after live testing showed stale KV reads could let an old admin write land under a newer version. D1 primary reads plus a version guard inside the write itself keep the version moving forward only. There is no database of people and there never will be one here.

## The hard boundary

1. No user data lives on this server. No names, no accounts, no device records.
2. No money data lives on this server. No balances, no addresses, no amounts, no fees, no invoices.
3. No seed words, no keys and no passwords for any wallet live on this server.
4. Config cannot inject code, scripts, links, addresses, amounts or fees. The validator refuses those fields and that kind of text anywhere in the document, even nested inside a card.
5. Config can only pick from approved native cards, approved native icons, approved screens and approved actions that already exist in the compiled app. Send review, amount review, fee review, seed handling, unlock and channel confirmation stay native and reviewed forever.
6. The balance section and the actions section can move but can never be hidden by config.

## How trust works

The Worker signs every config with an Ed25519 private key that lives only as a Cloudflare Worker secret. It is never written to this folder and never committed. The matching public key is in `public_key.json` and the app pins that exact public key in compiled code. The app must ignore any public key that arrives inside a response and must verify with the pinned key only.

Every response is one envelope with a payload string and a signature over that exact string. The app verifies the signature first, then parses the payload, then checks the schema, the expiry and the version. Version only ever moves forward, so an old captured config can never be replayed over a newer one. A config that fails any check is thrown away and the last good cached config stays in use. With no good cache, the app uses the safe fallback layout compiled inside the app, so the wallet works fully offline and with this host down.

## Rollout and kill switch

Rollout is a percentage plus a cohort name plus a minimum app version and an optional maximum app version. The app decides its own bucket on the device from a random value stored only on that device, hashed with the cohort name. Nothing about the device is ever sent to this server. Change the cohort name when you want a fresh shuffle.

The global kill switch tells every app to drop back to the compiled fallback layout at once. Each feature also has its own visible flag and enabled flag, so one card can be pulled without touching the rest. Rollback restores the previous stored config under a brand new version number, which keeps the forward only rule intact. A daily freshness pass on the Worker renews the dates under a new version when expiry is near, with the content untouched, so a quiet config never expires under the app by accident.

## Changing config

Edit a copy of `examples/config.example.json`, then send it with the admin client. The client reads the current version, bumps it, refreshes the dates and sends the update. The admin token is read from `.admin_token.local`, which is ignored by git and readable only by its owner. Move that token into a password manager when you take this over, delete the local file, and rotate the token with the deploy script flag shown below.

```
node scripts/admin.mjs get
node scripts/admin.mjs put examples/config.example.json
node scripts/admin.mjs kill on
node scripts/admin.mjs kill off
node scripts/admin.mjs rollback
node scripts/verify_live.mjs
```

Config writes land in D1 at once and reads come from the primary, so a change or a kill switch flip is visible on the next fetch. The config response carries a short cache lifetime of sixty seconds and the app also caches offline, so an app that already holds a config may keep it for up to a minute, or until its next scheduled fetch while offline.

## Deploying again

The deploy script talks only to the Cloudflare API through the connected credential. It reuses the D1 database, keeps the existing signing key and admin token, uploads the Worker, and verifies the live signed config before it reports success. Rotating the signing key means apps pinning the old public key will refuse new config and stay on cache or fallback, so only rotate it together with an app release that pins the new public key.

```
PYTHONPATH=/opt/muse/skills/custom-connector-setup/bin python3 scripts/deploy.py
PYTHONPATH=/opt/muse/skills/custom-connector-setup/bin python3 scripts/deploy.py --rotate-admin-token
```

`wrangler.toml` carries the same Worker name, D1 binding and public values for anyone who prefers Wrangler. Secrets are never in that file. Set them with Wrangler secret commands or through the deploy script.

## App side contract

1. Fetch the config address at app start and at most once every fifteen minutes while running. Send no identifiers, no query values and no account headers. An if none match header with the saved etag is welcome.
2. Verify the signature with the pinned public key before parsing trust into anything.
3. Refuse expired config, refuse a version lower than or equal to the last accepted version, and refuse any field outside the schema in `schema/config.schema.json`.
4. Save the exact envelope bytes as the offline cache only after every check passes.
5. If the kill switch is on, render the compiled fallback layout and ignore the rest of that config.
6. Apply rollout locally. Outside the rollout, render the fallback layout or the last config that did apply, and never tell the server which choice was made.
7. Render cards by approved id, icon and action only. Unknown values mean the whole config is refused, never guessed.
8. Money screens read nothing from config. Amounts, fees, addresses and confirmations come only from native code and the node.

## Files

1. `src/index.js` holds the Worker, the validator and the safe fallback config.
2. `schema/config.schema.json` describes the same shape for tooling. The Worker validator is the authority.
3. `examples/config.example.json` is a valid starting config to copy and edit.
4. `public_key.json` holds the public key the app pins.
5. `deployment.json` holds the live address and the D1 database id. Neither value is secret.
6. `scripts/deploy.py` deploys through the Cloudflare API and verifies live.
7. `scripts/admin.mjs` is the protected update path.
8. `scripts/verify_live.mjs` fetches live config and proves the signature.
9. `test/config.test.mjs` covers validation, signing, admin refusal, version replay, kill switch, rollback and corrupt storage fallback.

## Tests

```
node --test test/config.test.mjs
node scripts/verify_live.mjs
```
