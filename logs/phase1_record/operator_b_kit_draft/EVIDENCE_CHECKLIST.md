# Evidence Checklist, Operator B, Phase 1 ANT Validation

Tick each item only after you have seen the proof on your own screen. Send the ticked list back with the evidence output. Every item here is a public value. Nothing on this list ever asks for seed words, private keys, macaroons, TLS private keys, cookie contents, or your wallet password.

## 1. Machine and downloads

1. [ ] Operating system and version recorded: ____________________
2. [ ] Architecture recorded, x86 64 or ARM64: ____________________
3. [ ] CPU, RAM, and free disk recorded.
4. [ ] Bitcoin Core 31.1 downloaded from the official site only.
5. [ ] Bitcoin Core checksum matched the `SHA256SUMS` entry exactly before unpacking.
6. [ ] Bitcoin Core version output shows 31.1. Exact line: ____________________
7. [ ] Go version output shows 1.27.5, if building from source. Exact line: ____________________
8. [ ] Git version recorded: ____________________

## 2. Source and build

1. [ ] ANT cloned from `novamailinc/ANT` on GitHub.
2. [ ] Checked out commit is exactly `141f8d150564f72987ebf2b9591f3286dafc040a`.
3. [ ] Working tree was clean at build time.
4. [ ] `ant` built with the commit stamp.
5. [ ] `antcli` built with the commit stamp.
6. [ ] `ant` version output contains 0.21.99 beta and the exact commit. Exact line: ____________________
7. [ ] `antcli` version output recorded. Exact line: ____________________

## 3. Directories and config

1. [ ] Prepare script dry run read before the real run.
2. [ ] Fresh base directory created by the prepare script, nothing overwritten.
3. [ ] Bitcoin Core config read by eye: regtest on, no mainnet setting anywhere.
4. [ ] Bitcoin Core RPC, ZMQ, and REST bound to loopback only.
5. [ ] ANT config read by eye: `bitcoin.regtest=true` and `bitcoin.mainnet=false`.
6. [ ] ANT gRPC and REST bound to loopback only.
7. [ ] Every `REPLACE_ME` placeholder replaced with a real value, or listed as still waiting on Nova.
8. [ ] No files copied from Operator A. Wallet, identity, and databases all created fresh on this PC.

## 4. Bitcoin Core regtest

1. [ ] Bitcoin Core started with the kit config.
2. [ ] `getblockchaininfo` shows chain regtest. Block height at start: ____________________
3. [ ] Static peer connection to Operator A added.
4. [ ] Peer count is 1 or more. Peer count: ____________________
5. [ ] Block height matches the height Nova reported for Operator A. Height: ____________________

## 5. ANT wallet and identity

1. [ ] ANT started with the kit config.
2. [ ] Fresh wallet created on this PC.
3. [ ] Seed words written on paper only, stored privately, never typed into chat, email, a document, or a photo.
4. [ ] Wallet password known only to Operator B, never sent anywhere.
5. [ ] `getinfo` version contains 0.21.99.
6. [ ] `getinfo` commit hash equals `141f8d150564f72987ebf2b9591f3286dafc040a`.
7. [ ] Public identity key recorded on the identity exchange form.
8. [ ] ANT connected to Operator A. Peer count from `listpeers`: ____________________
9. [ ] Peer public key matches the Operator A identity Nova supplied.

## 6. Network

1. [ ] Network option chosen with Nova and recorded on the worksheet.
2. [ ] Only ports 18444 and 19735 reachable by Operator A, and only as the chosen option allows.
3. [ ] Ports 18443, 28332, 28333, 11009, and 18080 confirmed loopback only, never forwarded.
4. [ ] Firewall allowances recorded: ____________________

## 7. Evidence sent back

1. [ ] Evidence script output read by eye before sending, no secrets present.
2. [ ] Identity exchange form filled with public values only and read again before sending.
3. [ ] Network decision worksheet filled and sent.
4. [ ] This checklist ticked and sent.
5. [ ] Exact version output lines sent.
6. [ ] Every error hit reported in full, with the step number where it happened.
7. [ ] PC sleep and shutdown plan told to Nova, so a planned stop is never mistaken for a failure.
