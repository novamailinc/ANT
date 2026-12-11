# ANT Deep Audit Combined Regtest Report

1 Result
1 ANT REGTEST PASS in 109.3 seconds, Dec 11 2026, run with python3 anttest/run_ant_regtest.py, log logs/ant_deep_regtest2.log. A first run failed and is recorded in section 5, with the fix that made the second run pass.
2 Regtest only. No mainnet funds. No connection to the public Lightning Network was made in any step. All ports are localhost only.

2 Setup
1 Two independent operators, each with its own Bitcoin Core regtest node plus its own ANT node. Bitcoind from ~/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind. ANT and antcli from ~/workspace/ant_build/ant and ~/workspace/ant_build/antcli, built from this audited tree with go 1.27.5.
2 ANT A: peer 127.0.0.1:19735, RPC 127.0.0.1:11009, REST 127.0.0.1:18080, bitcoind RPC 18443. ANT B: peer 127.0.0.1:19736, RPC 127.0.0.1:11010, REST 127.0.0.1:18081, bitcoind RPC 19443.
3 Mined 101 blocks to operator A, wallet balance 30 BTC or more.

3 Channel and payment
1 Channel: 20 BTC, 2000000000 sats, above the old 10 BTC wumbo cap. Funding txid 69b63f848244494b4bf77d8e3378685e0cc1af5dfc4f44c2727ead421c233d7e, channel point 69b63f848244494b4bf77d8e3378685e0cc1af5dfc4f44c2727ead421c233d7e:1. Capacity verified 2000000000 sats on ANT A. Local balance before payment 1999996530 sats, remote 0.
2 Confirmation rule proven live: the funding flow log records remote party proposes num_confs=6 for the 20 BTC channel, which is the corrected confirmation rule from the deep audit, see the rename report section 4 item 1. Six blocks were mined after the channel open, and the channel became active after them.
3 Route check: queryroutes found a route for the 5 BTC payment before paying.
4 Payment: 5 BTC, 500000000 sats, 500000000000 msat, above the old 0.16777215 BTC non wumbo maximum. Status SUCCEEDED. Payment hash 9232034a991ab9df110be72c83417600821ce7792fcb389e7b092c8b8bf7b738. Preimage 719f87404d0743fdfff27106f5bba4e3eb236d533c80e797b3ca7309f91d9ffd. Fee 0 sats, 0 msat. Invoice on ANT B settled, amt paid 500000000 sats.
5 Balances after payment: ANT A local 1499996530 sats, remote 500000000 sats. ANT B local 500000000 sats, remote 1499996530 sats.

4 Recovery
1 All four nodes stopped with SIGTERM, then restarted from the same data directories.
2 After restart both ANT nodes synced to block height 113. ANT A identity 030b17d94f585dbea5366df35bb615a4f8b6ecdfa333bc5215095da9c53bd9ddde. ANT B identity 028d0fdc4b461186c3fe47bac4c17ac0a44199d22002034424fdc4b05cd3246fa0.
3 Channel present on both sides after restart, 1 channel each, local and remote balances unchanged from section 3 item 5. Settled invoice still present on ANT B, amt paid 500000000 sats.
4 Summary written to ~/workspace/ant_regtest/summary.json with result ANT REGTEST PASS.

5 First run failure and fix
1 The first run, log logs/ant_deep_regtest.log, failed at the active channel wait with IndexError: list index out of range. The channel open had succeeded, funding txid adf85b58a87576b95a7749bff629d82eefb0115eb81ff98b790eef75b322bf8e, and 6 blocks were mined, but listchannels returned an empty list on the first check and the script treated the empty list as success.
2 Cause: wait_for in run_ant_regtest.py returns as soon as the result is not None, and an empty list is not None. The script never waited. It only passed before because the old weakened confirmation rule made the channel active after 1 confirmation, before the first check.
3 Fix: the active channel wait lambda now returns the list or None when empty, so wait_for retries for up to 180 seconds. The second run passed. No daemon code was changed for this failure; the daemon behaved correctly and was still confirming the channel.
