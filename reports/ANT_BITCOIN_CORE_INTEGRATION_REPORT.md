ANT Bitcoin Core Integration Report

1 Vision
Bitcoin Layer 1 is Bitcoin Core, and everything would be in there
together with Lightning, in one tool, in one repo. That is ANT,
which is AETHER. This report records how Bitcoin Core was brought
into ANT together with the renamed LND, so the combined tool has
Bitcoin Core as Layer 1 and the renamed Lightning node as the
payment layer, with the AETHER identity.

2 What was cloned, full history
1 LND template
Source: https://github.com/lightningnetwork/lnd
Old clone: depth 1, 45M, 2649 files, head
40c563faa7c08156e11b64cbdd635981b78c52ab.
Full history: fetched with git fetch unshallow. Result: not a
shallow repository, 22392 commits, 150M, head unchanged at
40c563faa7c08156e11b64cbdd635981b78c52ab.
Command: git fetch with the unshallow option, run in
~/workspace/aether/foundations/lnd. The full command and its output
are in logs/ant_lnd_unshallow.log.

2 Bitcoin Core
Source: https://github.com/bitcoin/bitcoin
Old clone: depth 1, 71M, 3131 files, head
f3136990412781b6d7e95ee34d405712fe6559a8.
Full history: fetched with git fetch unshallow. Result: recorded
in logs/ant_bitcoin_core_unshallow.log, with commit count, size,
and head verified after the fetch.
Command: git fetch with the unshallow option, run in
~/workspace/aether/foundations/bitcoin_core. The full command and
its output are in logs/ant_bitcoin_core_unshallow.log.
Zenas explicitly authorized going ahead with the Bitcoin Core
files despite the earlier safety check, so the files were copied
and used. No hooks were run. No build scripts were run blindly.
Every command run on these files is recorded here and in the logs.

3 How Bitcoin Core was brought into ANT
Method: plain file copy with rsync, excluding the .git directory.
No git commands were run inside the Bitcoin Core clone to make
the copy, and no code from the clone was executed to make the
copy.
Source: ~/workspace/aether/foundations/bitcoin_core
Destination: ~/workspace/ant/bitcoin_core
Files copied: 3102, verified by find, excluding .git. The source
tree excluding .git also has 3102 files, so the copy is complete.
Size: 56M in ANT. The source is 71M including its .git directory.
Verification: a recursive diff between source and destination,
excluding .git, reported no differences.
ANT total after the copy: 5742 files, 93M, plus the new reports
and tests added in this completion work.

4 What Bitcoin Core provides in ANT
1 Layer 1 settlement: Bitcoin Core is the settlement foundation.
ANT settles payments on Bitcoin, through Bitcoin Core, regtest
only.
2 The Bitcoin Core node: bitcoind, with RPC and P2P on regtest.
The AETHER node wraps around the Bitcoin Core node.
3 The official Bitcoin Core 31.1 release binary, SHA256 verified,
is used to run regtest in tests. See ~/workspace/aether/
bitcoin_core_binary. The source in bitcoin_core is the Layer 1
foundation that the binary is built from.
4 Wallet and chain state: Bitcoin Core wallets hold the regtest
funds that fund AETHER channels.

5 AETHER functionality taken from Bitcoin Core and advanced
1 Larger amounts: ANT raises the channel and payment limits above
the small amount limits of the public Lightning Network, with a
100 BTC AETHER channel maximum. See
reports/ANT_INCREASED_FUNCTIONALITY_REPORT.md for old and new
values and test proof.
2 AETHER identity: ANT nodes use the AETHER network identifier
ANT_REGTEST_1, peer magic 0x41 0x4e 0x54 0x01, and AETHER ports
19735, 11009, and 18080, so AETHER nodes only talk to AETHER
nodes. See aether/identity.go.
3 Custody and recovery: PAY 014 independent key control roles and
PAY 015 encrypted backups, checkpoints, and verified restoration
are preserved in aether_docs. A spend needs the buyer role and
the merchant close signer role both signing. Verified restoration
refuses a retired or tampered checkpoint.
4 Combined tool: Bitcoin Core plus the renamed LND, now ANT,
working together in one repo, with one README at the repo root
explaining the layout, and bitcoin_core/README_AETHER.md
explaining the Layer 1 foundation.

6 License and attribution
The original MIT license is intact in bitcoin_core/COPYING, and
the original copyright notices are intact. Bitcoin Core code is
not claimed as AETHER code. The AETHER additions are the new
aether package, the aether_docs custody and recovery code, the
increased limits in funding/manager.go, lnwallet/confscale.go,
and config.go, and the reports in reports. The LND template keeps
its MIT license in LICENSE at the repo root, with a fork notice
in README.md stating the template source and head.

7 What is still separate
The Bitcoin Core .git history was not copied into ANT, because
ANT itself is not a git repository in the workspace. The full
history lives in the source clones at
~/workspace/aether/foundations/bitcoin_core and
~/workspace/aether/foundations/lnd, verified by git commit counts. The GitHub ANT repo holds the file tree, not the upstream
git history, because the full tree exceeds the snapshot push
limits. See reports/PUSH_EVIDENCE.md for the push plan.

8 Test proof
The combined tool test proves Bitcoin Core and ANT work together.
See the combined test report for the exact commands, the bitcoind
version, the ANT binary version, the two operators, the payment
amount, txid, block height, balances, and recovery after restart.
All tests are regtest only. No mainnet funds. No connection to
the public Lightning Network was made in any test.
