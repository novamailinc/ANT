# ANT Desktop

Bitcoin wallet on the AETHER network. Double click the app and your node
runs itself. Bitcoin Core and ANT start together automatically in the
background, sync quietly, and stop cleanly when you close the app.
There are no start or stop node buttons anywhere.

## What you see

1. Home. Total balance in BTC, Bitcoin wallet balance, channel balance,
   Send, Receive and recent activity.
2. Send. Paste an ANT payment request or a Bitcoin address, review the
   exact BTC amount, then pay.
3. Receive. Your Bitcoin address and payment requests for exact BTC
   amounts.
4. Activity. Payments and Bitcoin transactions in BTC.
5. Channels. ANT peers connect automatically when the app opens. When
   no channel exists or receive capacity is low, a recommended channel
   shows size, estimated fee, send capacity and receive capacity in
   BTC, and opens with one tap after you confirm the exact amount and
   fee. Manual channel opening stays under advanced.
6. Advanced. Node identity, peers, watchtower, channel backup and logs
   for operators.
7. Settings. Node name and program locations. Bootstrap peers live
   under Advanced in Settings only, one per line, and the app connects
   to them automatically with quiet reconnect backoff. Normal users
   never type a host, port or identity.

Wallet creation shows recovery words only inside the app, with paper
backup confirmation. Passwords are never stored or logged. Amounts are
entered and shown in BTC with exact integer math, so 0.001 BTC is
represented exactly.

## Design patterns copied from real desktop software

Zap desktop puts the wallet first, with balance, send, receive and
activity in front and channel management behind settings. Lightning
Terminal visualizes channel balances and recent activity from one
integrated daemon. Bitcoin Core Qt opens to balance and recent
transactions while sync progress sits quietly in the status bar.
Ride The Lightning keeps peers and channels in their own sections away
from the home screen. ANT Desktop follows the same shape.

## Run locally

npm install, then npm start.

Exact BTC denomination tests: npm test

Full disposable two operator proof on the internal engineering harness:
CORE_BIN and ANT_BIN point at release binaries, then npm run test:e2e.

## Safety

Seed words, passwords, macaroons and cookies are never logged, never
stored by the app and never sent anywhere except your own node on
loopback. Network safety gates live in the node build and release
process, not as interface copy.
