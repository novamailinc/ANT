AETHER NETWORK Layer 1 foundation: Bitcoin Core

This directory is the Bitcoin Core source, used as the Layer 1
foundation of ANT, which is AETHER NETWORK. Bitcoin Layer 1 is
Bitcoin Core, and everything is in here together with the renamed
Lightning node, in one tool, in one repo. That is ANT.

Source: https://github.com/bitcoin/bitcoin
Head at copy time: f3136990412781b6d7e95ee34d405712fe6559a8
The full history of this repository was fetched before the copy,
so this is the entire Bitcoin Core repository, not a shallow copy.

License: the original MIT license is intact in COPYING, and the
original copyright notices are intact. This code is not claimed as
AETHER code. AETHER advances this foundation in the following ways.
1 Larger amounts: ANT raises the channel and payment limits above
the small amount limits of the public Lightning Network, with a
100 BTC AETHER channel maximum. See the increased functionality
report in the repo root.
2 AETHER identity: ANT nodes use the AETHER network identifier
ANT_REGTEST_1, peer magic 0x41 0x4e 0x54 0x01, and AETHER ports
19735, 11009, and 18080, so AETHER nodes only talk to AETHER
nodes. See aether/identity.go.
3 Custody and recovery: PAY 014 independent key control roles and
PAY 015 encrypted backups, checkpoints, and verified restoration
are preserved in aether_docs.

Settlement is Bitcoin Core, regtest only. No mainnet funds.
No connection to the public Lightning Network is permitted in any
test. The AETHER node wraps around the Bitcoin Core node.
