ANT Android 1.3.0

The node now lives on your phone. This release embeds the ANT node inside the Android app, so the phone runs its own independent node and connects node to node. There is no pairing step, no address to type and nothing to paste. Open the app, create or restore your wallet, and the node starts by itself.

What changed

First run is wallet creation or restore, and nothing else. The fault in 1.2.0 that opened node settings on first run is gone, and the old pairing screens and remote node code are removed from the app.

Wallet creation and unlock are stable. Background refresh no longer wipes the password fields, the recovery words or typed confirm words, and the screen never bounces back while the node is starting.

Home shows your total balance in BTC with the live price in USD and NGN, and never invents a number when the price source cannot be reached. Receive gives a fresh address and QR code from the node on your phone, with copy, save image and share. Channels keeps opening simple with amount and fee confirmed before anything locks. Advanced shows your node identity, sync, peers, battery, node data, watchtower and channel backup.

Your recovery words show once on a secure screen that blocks screenshots. Any seed copy on the phone is encrypted with an Android Keystore key. The node credential is generated and kept inside private app storage. It never reaches the interface, is never shown and is never logged.

The Cloudflare feature host is unchanged and still layout only. Signed config can order sections, show or hide approved cards and update approved copy without an app update. It can never touch money, seed, password, amount or fee review, and it holds no user data and no user money.

Proof before release

The embedded node library is rebuilt from source in GitHub Actions for arm64 and packaged inside the APK. It is not committed to the repository.

Flutter tests cover first run with no pairing fields, wallet create stability under background refresh, feature host safety, money formatting and QR payloads, and render Home, Receive, Channels and Advanced in dark and light.

The Go harness starts the real embedded daemon, creates a wallet, proves identity, balance, address and invoice, proves peer and channel calls fail cleanly with nobody to connect to, checks that recovery words, password and node credential appear in no log, config, status or response, then restarts and unlocks to the same identity.

An emulator installs the same app and the same embedded node built for the emulator architecture, creates a disposable wallet, and captures Home, Receive, Channels and Advanced with the node identity shown, then force stops, relaunches and unlocks back to Home. The shipped arm64 APK is proven by the build job, its native library listing and its size report, because the arm64 emulator runner did not start for this repository. Those emulator screenshots are attached below with the rendered screen screenshots.

Honest limits

This build runs on regtest. The embedded configuration names regtest explicitly and names every other network as off, and the daemon guard refuses mainnet before any listener starts. No real funds can move in this build and none were used to prove it. Mainnet still needs the explicit operator gate, peer discovery, fee policy and independent audit or a waiver with risk accepted.

The default bootstrap peer list is empty until known public ANT peers exist. The Channels screen says so plainly. You can connect a peer you know by node identity and host, and automatic connection has nobody to connect to yet.

Peer connection and payment between two live nodes were proven earlier on regtest with the operator nodes. In this Android pipeline the embedded harness proves identity, wallet, invoice and clean failure with no peer, and the emulator proves the app flow end to end. A live payment from the phone node to another node is not claimed for this release, because the pipeline has no reachable regtest counterparty with funded channels for the emulator to pay.

This APK is signed with the debug signing key, the same limit as before. Android may warn you while installing. Because the signing key is a debug key, an upgrade install over 1.2.0 may be refused if the keys differ. If Android refuses the upgrade, uninstall 1.2.0 first, then install this build and restore from your recovery words. A release signing key comes before any store release.

There is no independent audit yet.

Download

Download only the arm64 APK file below. That is the one file your phone needs, and its exact size is shown in the asset list before you tap, so your data spend is known first. Check it against the SHA256SUMS file attached to this release.
