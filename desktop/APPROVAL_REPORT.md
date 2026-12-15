# ANT Desktop approval report

Status: rebuilt from scratch per Zenas rejection, wallet first, and
stopped at the approval gate. Nothing was pushed to GitHub. No release
was created or updated. No assets were uploaded. No real funds moved.
No mainnet broadcast. Local build and local testing only.

## Research first

Real desktop software inspected before rebuilding: Zap desktop source,
Ride The Lightning source, Lightning Terminal documentation and
Bitcoin Core Qt documentation.

Patterns copied:

1. Zap desktop. Wallet first. Balance, send, receive and activity in
   front. Channel management removed from the wallet home and placed
   behind settings and its own screen.
2. Lightning Terminal. One integrated daemon, channel balances
   visualized simply, recent activity on the dashboard.
3. Bitcoin Core Qt. Opens to balance and recent transactions. Sync
   progress sits quietly in the status bar. Send, receive and
   transactions are the primary tabs.
4. Ride The Lightning. Peers and channels live in their own sections,
   away from home. Home shows balances first.

## What changed

1. Double click opens straight to wallet home. Bitcoin Core and ANT
   start automatically together in the background. Configuration is
   written automatically if missing. Closing the app stops both
   cleanly. No start or stop node buttons anywhere, and the renderer
   bridge no longer exposes node controls at all.
2. No authorization wording, no activation checklist, no test framing
   and no network framing in the app. It is simply Bitcoin on the
   AETHER network. Safety gates stay in the node build, the gate
   module in code and the release process, invisible in the product.
3. Home shows total balance in BTC large, Bitcoin wallet balance,
   channel balance, Send, Receive and recent activity. Sync status is
   one quiet line in the sidebar.
4. Send accepts an ANT payment request or a Bitcoin address, with an
   exact BTC review step. Receive shows a Bitcoin address and creates
   payment requests for exact BTC amounts. Activity merges payments
   and Bitcoin transactions in BTC.
5. Channels is simple: capacity, send capacity, receive capacity,
   open and close. Peers, node identity, watchtower, channel backup
   and logs live under Advanced. Settings is minimal.
6. Wallet create and unlock are simple. Recovery words show only
   inside the app with paper backup confirmation. Passwords are never
   stored or logged.
7. Every button is wired to real ANT or Bitcoin Core calls, with
   loading, empty and error states. BTC inputs use exact integer math
   and 0.001 BTC is represented exactly.

## Screens, each with a screenshot in this package

Home, Send, Receive, Activity, Channels, Advanced, Settings, wallet
create and wallet unlock. Nine screens, down from fifteen operator
screens.

## Proof it works, run in this environment

1. Exact BTC denomination and gate tests pass, 49 assertions,
   including 0.001 BTC converting exactly both ways and bad input
   rejected without rounding.
2. Automatic startup proof from a clean folder. The app wrote both
   node configurations itself, started Bitcoin Core and ANT together
   with no button pressed, reached wallet creation, and closing the
   app stopped both processes. Zero leftover processes.
3. Screenshots were captured from the real app against the live two
   operator node harness, so balances, channel, activity and height
   are live data. Home shows total 1.94892126 BTC, wallet
   1.89945596 BTC, channels 0.0494653 BTC, synced at block 129.
4. Packaged Linux build was rebuilt and run. It rendered the new
   wallet home from the packaged binary against the live node.
5. Interface copy scan is clean for authorization, activation, test
   framing and node start or stop wording. The only network string
   left in code is an internal log file path, never shown.

## Honest limits

1. The internal engineering harness behind the screenshots is the
   local proof network. The app itself presents no network framing.
   Real mainnet funds still move only under the separate authorized
   mainnet process, which this UI build does not change.
2. Windows executable builds through the prepared workflow, but a
   real Windows run still needs Zenas approval first, then his PC or
   a Windows runner.
3. The app needs ANT and Bitcoin Core programs on the machine. It
   detects known locations automatically and Settings covers custom
   locations.
4. No independent audit yet.

Next step is Zenas approval of these screenshots. Only then push,
release and verify assets live.

## Automatic peer connection and one tap channel, added after approval of the wallet design

1. The app auto connects to known ANT bootstrap peers on open, with
   reconnect backoff of 5, 15, 45 and 120 seconds, capped at 5
   minutes. The bootstrap list is configurable only under Settings,
   Advanced. Quiet peer status shows on Home and Channels. Normal
   users never type a host, port or identity.
2. Channels recommends a channel when none exists or receive
   capacity is below 0.001 BTC. The card shows recommended peer
   connected state, channel size 0.01 BTC, estimated fee from Bitcoin
   Core fee estimation, send capacity after opening and receive
   capacity after opening, all in BTC. No push amount is recommended,
   because pushing gives your Bitcoin to the other side. Receive
   capacity starts at zero and grows as you spend, stated on screen.
3. One tap flow: tap Open channel, confirm exact BTC amount and
   estimated fee in the modal, the app connects the peer if needed,
   opens the channel, shows waiting for confirmations, then active
   state on its own. Errors show on the card with retry by tapping
   again. Money never moves silently.
4. Proof run in this environment against the live two operator
   harness, invisible to the user. Fresh setup had 0 peers and 0
   channels with wallet 2 BTC. Opening the app auto connected 1 ANT
   peer, shown on Home and Channels before screenshots. One tap
   through the real interface opened a 0.01 BTC channel, pending
   screenshot captured, confirmations mined, channel active both
   sides at height 127, then a 0.001 BTC payment succeeded with fee
   0. After screenshots show total 1.99892412 BTC, channels open 1,
   send capacity 0.0089653 BTC and receive capacity 0.001 BTC.
5. Unit tests pass: bootstrap parsing, dedupe, backoff, reconnect
   after failure, recommendation for none, low receive, healthy and
   insufficient funds, one tap connect and exact amount open, minimum
   size refusal. 26 assertions, plus the existing 49 money and gate
   assertions.
6. Screenshots added: home_before, channels_before, channels_confirm,
   channels_pending, home_after and channels_after. Home and Channels
   main screenshots now show the after state.

Honest limit: the default bootstrap peer list is empty until known
public ANT peers exist or the operator adds peers under Settings,
Advanced. Auto connection is proven with a configured bootstrap peer.
Public peer discovery remains a separate mainnet decision.
