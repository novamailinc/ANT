# ANT security checklist version 1

Use this list before first run, before every upgrade, and before any future authorization window.

## Identity and secrets

1. Seed words exist only on paper stored offline. No seed file remains on disk. The recycle bin or trash was emptied after deletion.
2. Wallet password is strong, unique, and stored in a password manager. It is never printed, logged, or sent.
3. Macaroons, TLS private keys, and cookie files stay in the private data directory with restrictive permissions. They are never shared.
4. Public identity was verified character by character with each peer through a second channel.

## Network and firewall

1. Host firewall is enabled on every profile.
2. Inbound rules are scoped by program, port, local address, remote address, interface, and profile.
3. Broad inbound allow rules are disabled after scoped rules pass a fresh connection test, with a timed rollback ready during the change.
4. RPC, REST, ZMQ, and backend RPC listen on loopback only. A connection attempt from another host to each private port fails.
5. Peer listener binds only where the operator intends. Public advertisement is off unless a reviewed decision turns it on.

## Software and version

1. Binary SHA256 hashes match the release checksum file.
2. Version output reports 1.0.0 on every operator.
3. All operators run the same handshake identity. Mixed builds refuse each other by design.
4. Default build is in use. Mainnet, testnet, testnet4, simnet, and signet are refused and regtest is the default.
5. Bitcoin Core itself is confirmed on regtest before ANT starts.

## Channels and funds

1. Channel capacity, push amount, and peer identity were checked before opening.
2. Balances reconcile after open, payment, close, and restart.
3. Channel backup was exported after open and stored offline.
4. Watchtower backups show accepted counts before reliance.
5. Fee policy is written down with maximum acceptable rates for open, close, and sweep before any future live window.

## Decisions still required before mainnet

1. Recorded authorization naming amount cap, operators, window, and stop conditions.
2. Independent audit decision and result.
3. Fee policy decision, including the authoritative estimator and disagreement stop rule.
4. Peer discovery decision, known peer dialing or a seed service.
5. Seed paper copy verified and seed file deleted on every operator machine.
6. Separate tagged build and runtime acknowledgement, only after the items above exist. Either gate alone must still refuse mainnet.
