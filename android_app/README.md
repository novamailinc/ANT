# ANT Android

Bitcoin on AETHER. Wallet first Android app built with Flutter, matching the approved black and white design in `../android_design_v2`.

## What is inside

Home with BTC balance and live USD and NGN price, Send with QR scan and native review sheet, Receive with QR save and share, Addresses with labels stored on the phone, Activity, Channels with one tap opening, Advanced, Settings, wallet create with recovery words on a secure screen, and wallet unlock with fingerprint support. Light and dark themes are black and white only. Icons are Cupertino style. The tab bar floats.

The ANT node runs embedded inside the app on the phone and starts by itself. There is no pairing step, no address to type and no credential to paste, in the normal flow or in Settings. Dart talks to the native side over the platform channel `store.novamail.ant/node`, whose contract is written at the top of `lib/services/embedded_node.dart`. Node logs show only on the Advanced screen. Any seed copy is encrypted with an Android Keystore key. Seed screens block screenshots. Older pairing values saved by earlier builds are deleted at start.

## Feature host

Signed versioned config from the live ANT feature host at `https://antfeaturehost.kilomene1960.workers.dev/v1/config` can order home sections, show or hide approved feature cards, change approved copy, run a rollout and pull the global kill switch. Layout only. It can never touch money, seed or the node, and there is no host address field in Settings. The fetch sends no identifiers and no query values.

Config is verified with the pinned production Ed25519 public key in `lib/services/feature_host.dart`, the same key published in `../feature_host/public_key.json`. Any public key inside a response is ignored. The parser matches the Worker schema exactly: sections, feature cards, copy, rollout, kill switch and expiry. Expired config, config that is not newer than the one already held, and config carrying anything money shaped such as an address, amount, fee, seed, macaroon, invoice or link are all rejected whole. Balance and actions can move but can never be hidden. A card action only opens a native screen. Amounts, fees, addresses and confirmations stay native and reviewed. With the host down or the phone offline, the last verified cached config or the built in fallback layout keeps the wallet fully working. The kill switch renders that fallback layout at once while the version still moves forward.

Envelope shape, exactly as the Worker sends it:

```json
{
  "payload": "canonical JSON text of the config",
  "signature": "base64url Ed25519 signature over the payload bytes",
  "algorithm": "Ed25519",
  "keyId": "ant feature host key one",
  "publicKey": "ignored by the app, the pinned key is the authority"
}
```

`test/fixtures/live_envelope.json` is a captured live envelope. The tests verify it against the pinned key and cover tamper, kill switch, rollout, expiry, money injection and offline cache behaviour.

## Build

Flutter SDK 3.24 or newer, Java 17.

```bash
sh ../mobile/build_android.sh
flutter pub get
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64
```

The APK lands at `build/app/outputs/flutter-apk/app-release.apk`.

GitHub Actions workflow lives at `.github/workflows/build_apk.yml`. It expects the repo root to contain this folder as `android_app`. If this folder becomes the repo root, remove the `android_app` path parts from the workflow. The workflow generates the Gradle wrapper when the wrapper jar is missing, runs tests, builds the release APK and uploads it as an artifact.

Release builds currently sign with the debug key so CI always produces an installable APK. Add the real release keystore through CI secrets before any store release. Never commit a keystore.

## Honest limits

Bootstrap peers are empty until public ANT peers exist, so automatic peer connection has nobody to connect to yet. The Channels screen says so and supports connecting a peer by node identity and host. The feature host is live and the app pins its production key and fetches its config by default. No independent audit yet. This build runs on regtest and the daemon guard refuses mainnet, so no real funds can move. Mainnet still needs the explicit operator gate.
