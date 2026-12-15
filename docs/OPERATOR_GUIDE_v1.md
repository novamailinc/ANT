# ANT operator guide version 1

This guide is for a new operator running ANT 1.0.0 on regtest with known peers. Mainnet is refused in the default build. Do not try to work around that refusal.

## Before you start

1. Download ant and antcli for your platform from the release page.
2. Verify each SHA256 hash against the release checksum file before running anything.
3. Install Bitcoin Core and confirm its version. ANT needs a chain backend. The proven setup uses Bitcoin Core on regtest.
4. Choose a private data directory that only your user account can read.
5. Decide your ports. The ANT peer port is 19735. RPC is 11009. REST is 18080. The Bitcoin Core regtest peer port is 18444 and its RPC port is 18443.

## Chain backend on regtest

Create a Bitcoin Core config with regtest enabled, server enabled, transaction index enabled, DNS seeds off, fixed seeds off, discovery off, RPC bound to loopback, and ZMQ block and transaction publishers on loopback. Start Bitcoin Core first and confirm it reports the regtest chain and the height your peers report. Never start the backend on another network for this release. The ANT guard does not control a separately started Bitcoin Core.

## ANT config

Set alias, data directory, peer listen address, RPC listen on loopback, REST listen on loopback, bootstrap off for known peer operation, regtest true, and every other network false. Point the bitcoind section at your backend directory, cookie file, RPC host on loopback, and the two ZMQ addresses. Keep the config file private.

## First start and wallet

Start ANT, then create the wallet through antcli. Write the seed words on paper by hand. Check the paper copy word by word. Store the paper offline. Never photograph the seed, never paste it into chat, never upload it, and delete any file that contains it after the paper copy is verified. Set a strong wallet password and keep it in a password manager. Unlock the wallet after each restart through antcli. Record your public identity from getinfo and share only that public identity and your peer address with operators you choose.

## Connect to known peers

There is no public peer discovery service in version 1. Connect by public identity and address through antcli. Verify the identity character by character before opening a channel. Open channels only to operators you have verified through a second channel. Wait for confirmations, then verify channel state, local balance, remote balance, and active status on both sides.

## Daily checks

1. getinfo shows your identity, height, sync state, peer count, and active channel count.
2. listpeers shows only operators you expect.
3. listchannels shows active channels with balances you expect.
4. walletbalance matches your records.
5. Logs show no repeated handshake refusals from unknown peers and no breach or force close events you did not expect.

## Backup and restore

Export a channel backup after every channel open and keep it offline with the seed paper record. Test restore on a disposable machine before you rely on it. A backup restores channel state through peer force close, so never restore a live backup into a clone while the original node is running.

## Watchtower

Run a watchtower or register with a tower operator you trust. Confirm backups are accepted before you rely on the tower. The version 1 proof used an altruist tower on regtest. Reward tower economics are not proven.

## Firewall

Enable the host firewall on every profile. Allow inbound peer traffic only from known operator addresses on the exact peer ports and exact program paths. Keep RPC, REST, ZMQ, and backend RPC on loopback only. Disable broad inbound allow rules for SSH and overlay networks once scoped rules are proven with a fresh login test. Keep a rollback plan ready before each firewall change, such as a timed task that restores the old rule if you lose access.

## Upgrade

All operators upgrade together because the handshake identity binds the user agent. Stop payments, note balances and channel state, stop ANT cleanly, replace binaries, verify hashes and version output, start the backend, start ANT, unlock, and verify identity, peers, channels, height, and sync before resuming payments.

## Stop conditions

Stop and ask for help if identity changes, height disagrees with peers, a channel becomes inactive without explanation, balances do not reconcile, or logs show a breach, a justice transaction, or repeated handshake refusals. Preserve logs and backups before changing anything.
