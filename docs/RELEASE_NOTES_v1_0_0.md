# ANT version 1.0.0 release notes

Date: Dec 15 2026. Network: regtest. This is the first numbered ANT release for AETHER NETWORK.

## What ANT is

ANT is the AETHER NETWORK daemon. Bitcoin Core provides settlement. ANT provides channels, routing, invoices, offers, watchtower client and server support, and operator tooling through antcli. The basis is BOAT, Basis of AETHER Technology.

## What is proven in this release

1. Three operators on separate machines and local hosts opened channels, paid in both directions, routed through a third operator, restarted, and recovered with identities and balances exact.
2. Cooperative close, force close, revoked commitment justice, channel backup export, and backup restore were proven on regtest with exact balance reconciliation.
3. A real watchtower deployment paid a justice transaction while the victim operator stayed offline.
4. Network separation is wired into the peer handshake. The network identifier, the peer magic, and the user agent are bound into the handshake prologue. A peer with a different identity is refused before gossip or channel traffic.
5. Default builds refuse mainnet, testnet, testnet4, simnet, and signet in the daemon and in antcli. Regtest is the default network.
6. Invoices use the antbc form on mainnet parameters and the antbcrt form on regtest parameters. Old invoice prefixes are refused.

## Upgrade warning

The handshake identity changed during blocker closure and the user agent is now ANT/1.0.0. Every operator must upgrade together. A node built before the identity wiring will refuse a version 1.0.0 node, and a version 1.0.0 node will refuse it back. That refusal is by design. Plan one upgrade window for all operators, stop all nodes, replace binaries, verify hashes, start the chain backend first, start ANT, unlock, then verify identity, peers, channels, height, and sync state on every operator before any payment.

## Known limits, stated plainly

1. No independent audit has been completed. Do not treat this release as audited.
2. Mainnet is refused in the default version 1.0.0 build. A future mainnet path needs a recorded authorization, a separate tagged build, a runtime acknowledgement, a fee policy, a peer discovery decision, and an audit decision. None of that is enabled here.
3. There is no public ANT peer discovery service. Operators connect to known peers by identity and address.
4. Live fee market behavior is unproven. Regtest fees prove nothing about a real fee market.
5. Public load, gossip spam tuning under attack, and watchtower behavior under load are unproven.
6. The chain backend process sits outside the ANT guard. Operators must keep Bitcoin Core itself on regtest for this release.
7. The peer listener binds by operator choice. RPC and REST must stay on loopback unless the operator has a reviewed reason and full authentication and TLS in place.

## Binaries

Linux amd64 and Windows amd64 builds of ant and antcli are published with SHA256 hashes in the release checksum file. Verify the hash before first run. The Linux binaries report version 1.0.0. The Windows binaries are PE executables for amd64.

## Safety

Never send seed words, wallet passwords, macaroons, TLS private keys, or cookie files to anyone. Copy seed words to paper by hand, verify the paper copy, store it offline, then delete any seed file and empty the recycle bin or trash. Treat every demo amount as real money when judging risk.
