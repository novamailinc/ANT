# ANT Android embedded node. Part 3 test and release readiness

Status on 2026 12 16. Parts 1, 2 and 3 have landed. The embedded node runs inside the app, first run is wallet creation or restore, and version 1.3.0 is the embedded release. The sections below keep the original plan and proof gates, with the current state noted where it changed.

## What exists today, verified by inspection

1. The app at `android_app` is Flutter, version 1.3.0 build 3, application id `store.novamail.ant`, minSdk 24.
2. The app runs the ANT node embedded in the app process. Dart talks to the native side over one platform channel, the native side owns the node and its private data folder, and the node credential never reaches Dart or the interface. The old remote node client and pairing screen are deleted.
3. The Go embedded package lives at `mobile/embedded.go`, package `antmobile`. `mobile/build_android.sh` binds it with gomobile for arm64 into `android_app/android/app/libs/antmobile.aar`. The archive is gitignored and rebuilt in CI, never committed.
4. The release workflow `.github/workflows/android-release.yaml` runs the Go harness, rebuilds the embedded library, runs Flutter tests with 8 rendered screenshots, builds the arm64 APK, runs the emulator proof on an arm64 macOS runner, and only then publishes. The dispatch only workflow `.github/workflows/android-embedded-node.yaml` runs the same proof jobs and never publishes.
5. Release signing still uses the debug key. The build file says so plainly. That is fine for a direct download test build and not fine for a store release or for upgrade trust over time.

## Prepared pipeline

A new dispatch only workflow sits at `.github/workflows/android-embedded-node.yaml`. It never runs on push and it never publishes a release. It does the following, in order.

1. Guard step. It checks that the generated mobile bindings exist and that the app references the embedded library. If part 1 or part 2 has not landed, the run stops with a clear message instead of producing a hollow APK.
2. Toolchain. Java 17, Flutter stable, Go from `go.mod`, Android NDK, and gomobile pinned to the version in `go.mod` tooling.
3. Embedded library. `gomobile bind` for `android/arm64` only, output `antmobile.aar`, placed where the Gradle build expects it, with the AAR size and SHA256 printed to the job summary.
4. App build. `flutter analyze`, `flutter test`, then a release APK build for arm64 with split per abi, so the download Zenas pays data for carries one architecture only.
5. Size report. `tooling/apk_size_report.sh` prints total APK size, the embedded library share, the Flutter engine share, and the delta against a baseline size passed in. The report lands in the job summary and as an artifact. Any size jump over 10 MB against baseline fails the run for review, because data cost is a standing constraint.
6. Emulator smoke. An arm64 emulator image boots, the APK installs, the app launches, and logcat is captured as an artifact. The checks are listed in the emulator plan below.
7. Artifacts only. APK, size report, logcat, and screenshots upload as workflow artifacts. No release is created and no tag is touched.

## Emulator test plan

Run on an arm64 system image, API 34 or newer, with hardware acceleration where the runner allows it. Each case records pass or fail plus a screenshot.

1. Cold first run. Fresh install opens to wallet creation or restore. It must never open node settings and never ask for a REST address or a macaroon. This is the exact defect Zenas photographed in v1.2.0.
2. Wallet creation. Create a wallet, confirm the seed words flow completes, and confirm the seed is stored only through the Keystore path.
3. Node start. The embedded node starts inside the app process, reaches ready state, and the home screen shows a real balance state with no fake number.
4. Restart recovery. Force stop, relaunch, unlock, and confirm the node returns to ready and the wallet state survives.
5. Background and foreground. Send the app to background for 5 minutes, return, and confirm the node reconnects without a crash or a duplicate start. The bindings guard against a second start, and the app must honour that error instead of looping.
6. No network. Airplane mode on, relaunch, and confirm the app explains the offline state plainly and recovers when network returns.
7. Upgrade install. Install the new APK over the v1.2.0 APK and confirm wallet data survives. This case will fail while signing keys differ, which is why the signing decision below is a blocker.

## Peer connection proof against the VM node

Goal. Prove the phone node can peer with the known VM operator node on regtest before any mainnet thought.

1. Start the VM node on regtest with its peer port reachable from the test network only. Record its identity public key from `getinfo`. Never print seed words, macaroons, or private keys in logs or evidence.
2. In the emulator or on a test phone, add the VM node as a peer using its public key and address. Confirm the peer appears as connected in the app and in the VM node peer list at the same time. Both sides must agree.
3. Open a regtest channel from the app side with a small amount, mine blocks on regtest, and confirm the channel shows active on both sides with matching capacity.
4. Capture evidence. App screenshot, VM node peer and channel output with secrets removed, timestamps in UTC, and the APK SHA256. Evidence goes in the milestone zip, not in chat alone.

## Payment proof local harness

Goal. Prove a payment moves both ways on regtest with exact amounts, using only local nodes.

1. Harness shape. One VM node as the counterparty, the embedded node in the emulator, and a script that drives the VM side through its CLI while the app side is driven by hand or by an instrumented test. Amounts stay tiny and regtest only.
2. Receive path. The app creates an invoice for a fixed amount, the VM node pays it, and the app balance rises by exactly that amount. Record the payment hash on both sides. They must match.
3. Send path. The VM node creates an invoice, the app pays it after the amount and fee review screen, and the VM side settles. Record hash and fee on both sides.
4. Failure paths. An expired invoice is refused with a plain message. A payment with no route fails without locking funds. A second tap on pay does not double pay.
5. Reconciliation. Starting balance, each payment, each fee, and ending balance must reconcile to the satoshi in the evidence file. Any mismatch stops the release.

## Public signed out release verification

This step exists because a past release looked live while signed in and returned 404 to everyone else. A release counts as live only after all of these pass from a signed out session.

1. Open the release page in a private browser window with no GitHub login. The tag, title, and asset list must be visible.
2. Download the arm64 APK from that signed out page with a plain HTTP request and no token. `tooling/verify_release_signed_out.sh` does this and fails on any 404, any redirect to a login page, or any size mismatch against SHA256SUMS.
3. Verify the downloaded APK hash equals the published SHA256SUMS entry.
4. Confirm the release is not a draft through the public API response, again with no token.
5. Only then tell Zenas the build is ready, naming the one file to download and its exact size in MB, so his data spend is known before he taps.

## Blockers before any release

1. Part 1 must land the embedded node wiring in the app, including start, stop, ready state, and error handling, with no REST address or macaroon wording anywhere in first run.
2. Part 2 must land the generated mobile bindings or the generation step that produces them in CI, so `gomobile bind` succeeds from a clean checkout.
3. Signing. Decide the release keystore and where it lives in CI secrets. Until then every build is debug signed, upgrades over an installed build can fail, and the store path stays closed. Never commit a keystore.
4. The cleartext traffic flag in the manifest must be reviewed once the node is embedded. Local node traffic should not need cleartext to the open internet.
5. Emulator proof, peer proof, and payment proof above must pass with evidence captured. Screenshots of every screen go to Zenas for approval before the APK is offered for download, per the standing APK rule.
6. Mainnet stays refused. This pipeline proves regtest behaviour only. No real funds move without the explicit mainnet gate.

## Size reporting rule

Every embedded build reports four numbers in the job summary and in the release notes draft. Total arm64 APK size. Embedded library size inside the APK. Flutter and app code size. Delta against the previous published arm64 APK. If the total grows by more than 10 MB, the run fails for review before anyone is asked to download it.
