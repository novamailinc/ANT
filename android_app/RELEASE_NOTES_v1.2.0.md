ANT Android 1.2.0

Bitcoin on AETHER, in your pocket. This release brings the ANT wallet to Android as a Flutter app with a black and white design in light and dark themes. Balance comes first in BTC, with Send and Receive at the front.

What is inside

Home shows your total balance in BTC with the live price in USD and NGN. If the price source cannot be reached, the app says so plainly and never invents a number.

Receive gives you a fresh address with a QR code you can copy, save as an image, or share. You can also ask for an exact amount, and the QR code carries that amount.

Send lets you scan a QR code or paste an address, then review the amount and fee on a native screen before anything moves.

Addresses keeps your address list with labels stored on the phone, received totals, and a QR code for each address.

Channels keeps channel opening simple. Pick the amount, confirm the amount and fee, and the channel opens. Peers, identity, watchtower, backup and logs sit under Advanced, out of the way.

The app talks to an ANT node you control. That remote node comes first in this release, so you connect your own node and the phone works with it. Your seed and keys stay on the phone in encrypted storage backed by the Android Keystore, and seed screens block screenshots.

A feature host on Cloudflare can order home sections, show or hide feature cards, and update approved copy without an app update. The config is signed and the app verifies it with a pinned key before using it. Money actions, amounts, fees, addresses and confirmations always stay native and reviewed on the phone. The feature host holds no user data and no user money.

Honest limits

Bootstrap peers are empty until public ANT peers exist, so automatic peer connection has nobody to connect to yet. The Channels screen says so plainly and lets you connect a peer by node identity and host.

This APK is signed with the debug signing key for now, so Android may warn you while installing. A release signing key comes before any store release.

There is no independent audit yet. No real funds moved to make or prove this release.

Most phones can use the smaller arm64 APK file below, which saves data. If you are not sure, use the larger universal APK file instead. Check your download against the SHA256SUMS file, then install it on your phone. Screenshots of Home, Receive and Channels in dark and light are attached below as well.
