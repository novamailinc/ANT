# Identity Exchange Form, Operator B, Phase 1 ANT Validation

Fill in public values only. Read the whole form once more before sending. This form must never contain seed words, private keys, macaroons, TLS private keys, cookie contents, or your wallet password. If any line seems to ask for a secret, stop and ask Nova. No line here does.

## 1. Operator B public identity

1. Node alias: ____________________
2. Public identity key from `getinfo`, the `identity_pubkey` value: ____________________
3. ANT version from `getinfo`: ____________________
4. Commit hash from `getinfo`, must equal `141f8d150564f72987ebf2b9591f3286dafc040a`: ____________________
5. Chains shown by `getinfo`, must show bitcoin regtest: ____________________
6. Block height from `getinfo`: ____________________
7. Synced to chain, true or false: ____________________
8. Peer count from `listpeers`: ____________________
9. Active channel count: ____________________

## 2. Operator B reachable address

1. Network option chosen, VPN overlay, direct address, or relay tunnel: ____________________
2. Reachable ANT address in the form `identity_pubkey@host:19735`: ____________________
3. Reachable Bitcoin Core peer address in the form `host:18444`: ____________________
4. Public IP address, only if you choose to share it, otherwise write not shared: ____________________
5. Overlay address, if the VPN overlay option was chosen: ____________________
6. Hours when the PC will normally be awake and the nodes running, with time zone: ____________________

## 3. Operator B machine, public facts

1. Operating system and version: ____________________
2. Architecture, x86 64 or ARM64: ____________________
3. CPU model: ____________________
4. RAM size: ____________________
5. Free disk space: ____________________
6. Bitcoin Core version line: ____________________
7. Go version line, if built from source: ____________________
8. `ant` version line: ____________________
9. `antcli` version line: ____________________

## 4. Operator A values as received, for cross check

Nova fills this section when sending the form, and Operator B confirms the values match what the node actually connected to.

1. Operator A public identity key: ____________________
2. Operator A ANT address: ____________________
3. Operator A Bitcoin Core peer address: ____________________
4. Operator A block height at handover: ____________________
5. Operator B confirms the connected peer public key matches line 1 of this section, yes or no: ____________________
6. Operator B confirms the block height matches line 4 of this section, or explains the difference: ____________________

## 5. Safety confirmation

1. My wallet was created fresh on my PC and nowhere else, yes or no: ____________________
2. My seed words exist on paper only and were never sent anywhere, yes or no: ____________________
3. No identity files, wallet files, or database files were copied from Operator A, yes or no: ____________________
4. Private ports 18443, 28332, 28333, 11009, and 18080 are loopback only on my PC, yes or no: ____________________
5. This form contains public values only, yes or no: ____________________
