ANT Android 1.3.1

This patch fixes the unlock failure seen on a real phone with 1.3.0, where the screen showed only that the node was not running and hid the real reason.

What was broken

When the embedded node failed or was slow to start, the app killed a healthy slow start after a fixed wait, then unlock reported a generic node is not running message. The exact daemon reason and the node log were unreachable from the phone, and retrying in the same app session could collide with the previous daemon still releasing its lock.

What is fixed

The emulator proof found the deeper first start failure. Certificate generation enumerated network interfaces, Android denies the netlink access that needs, and the node exited before wallet creation with a TLS certificate error. The embedded node now generates a loopback only certificate with interface autofill off, which is all its loopback RPC and REST listeners need, so first start no longer touches interface enumeration at all. A slow first start is kept running and the app polls the wallet state for up to three minutes with a plain starting message. A failed start retries automatically with short waits, and a daemon that died while the app thought it was running is restarted in the same call. Unlock restarts the node first when needed, so it either works or shows the exact start reason. Wrong password says so plainly.

Every start failure now carries the exact reason, including the last scrubbed node log lines when the daemon exits during start. Free storage and data folder problems are named before start. A native library that cannot load on the phone architecture reports that exact fact instead of hanging.

A Diagnostics screen is reachable from the unlock screen and from Advanced. It shows the exact last start error, attempt count, wallet state, device model, Android version, architecture, free storage, which node files exist, and scrubbed log lines, with one Copy diagnostics button. Recovery words, password and credentials are removed by the native side and again before display or copy, so the report is safe to send for support.

Old 1.2.0 pairing values saved on the phone are deleted on load and never block the embedded node.

Proof before release

Flutter tests prove gate retry recovery, exact reason after every retry fails, slow start polling, unlock restarting a dead node, diagnostics scrubbing, and old pairing settings deletion. The Go harness, with a real regtest chain peer, proves wrong password exact failure, diagnostics with no secret, restart unlock to the same identity, balance, address, invoice creation and decode, and clean refusal for peer connection to a dead peer, channel open with no peer and payment with no channels, with no money moved. The emulator run installs and launches the release variant, then a Flutter integration test driver inside the app process, with cleared data, creates a wallet, reaches Home and Receive with a real regtest address, shows the honest empty bootstrap state in Channels, shows node identity in Advanced, stops the node and starts it again in the same app session, proves wrong password exact reason, opens Diagnostics, then unlocks back to Home with the same identity. Screenshots of first run, Home, Receive, Channels, Advanced, unlock, Diagnostics and Home after unlock are attached. The emulator build is the same app and embedded node for the emulator architecture in profile mode, because the shipped arm64 APK cannot run on the x86_64 emulator. The arm64 APK itself is proven by its build, native library listing and size report.

Honest limits

This build still runs on regtest. No real funds can move in this build and none were used to prove it. Mainnet still needs the explicit operator gate, peer discovery, fee policy and independent audit or a waiver with risk accepted. The default bootstrap peer list is empty until known public ANT peers exist. This APK is signed with the debug signing key, so Android may warn while installing, and an upgrade install may be refused if signing keys differ. There is no independent audit yet.

Download

Download only the arm64 APK file below. That is the one file your phone needs, and its exact size is shown in the asset list before you tap, so your data spend is known first. Check it against the SHA256SUMS file attached to this release.
