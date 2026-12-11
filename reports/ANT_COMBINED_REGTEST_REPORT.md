ANT Combined Regtest Test Report

1 Purpose
Prove the combined tool works together on regtest: Bitcoin Core as
Layer 1 plus ANT, the renamed Lightning node, in one repo, with two
independent operators, each with its own Bitcoin Core node plus its
own ANT node, a large channel, a large payment, independent
verification, and recovery after restart.

2 What was tested
Script: anttest/run_ant_regtest.py
Binaries: ant 112M and antcli 95M, built from ~/workspace/ant with
go build, exit 0. ant version 0.21.99 beta. Bitcoin Core daemon
version v31.1.0, SHA256 verified, from
~/workspace/aether/bitcoin_core_binary.
Result: ANT REGTEST PASS in 163.9 seconds, exit 0.
Log: logs/ant_combined_regtest.log. Summary: the summary file is in
the regtest work directory, ~/workspace/ant_regtest/summary.json.
Regtest only. No mainnet funds. No connection to the public
Lightning Network was made in any step.

3 Operators
Operator A: bitcoind RPC 18443, P2P 18444, ZMQ 28332 and 28333.
ANT A: RPC 11009, peer 19735, REST 18080, identity
0399c7334dbca9f49c58e87b3611987371dc1490370a78cb638f26745950d10016.
Operator B: bitcoind RPC 19443, P2P 19444, ZMQ 29332 and 29333.
ANT B: RPC 11010, peer 19736, REST 18081, identity
02858c458b3e7a70a93745412f538cea2db4442499394204af57c418fbb8d8bc98.
Both ANT nodes synced to chain, block height 101 at start, 113
after restart.

4 Mining and funding
101 blocks mined to operator A, last block
722f19e5233d7029a8063d0e58c9e12c0d5be6838c6a3b4deeea5bb2dee8bf92.
Bitcoind A wallet balance 50.0 BTC, only the first block coinbase
mature at that point, coinbase maturity is 100 blocks.
ANT A onchain funding: 30 BTC sent to ANT A, funding txid
6b71a94c35eb6e3e0c3b659c82eb508b9b59b5f1fa2dddf56f8f9bddfabcfcf2.
ANT A wallet confirmed balance 3000000000 sats after 6 blocks.

5 Large channel, above the old Lightning cap
Channel: 2000000000 sats, 20 BTC. Old wumbo cap was 10 BTC, so old
Lightning would refuse this channel. New AETHER cap is 100 BTC.
Funding txid:
5a048e3313e454f0173329eb8c0b7d37cda8bcdd4a31721431576b6fc404b17c
Channel capacity 2000000000 sats, local 1999996530 sats, remote 0.
Route check before payment: queryroutes found a route, 1 hop, fee
0 msat, probability 1.

6 Large payment, above the old Lightning cap
Payment: 500000000 sats, 5 BTC. Old non wumbo channel maximum was
0.16777215 BTC, so a 5 BTC payment could never travel on a small
Lightning channel. New AETHER cap allows it inside a 20 BTC channel.
Payment hash:
ed1a432e8d32d46010ff953e5d9749c7e1b28a048f8340601d915f6499417a2f
Payment value 500000000000 msat, fee 0 msat, status SUCCEEDED.
ANT B invoice settled, amount paid 500000000 sats.
Balances after payment: ANT A local 1499996530 remote 500000000.
ANT B local 500000000 remote 1499996530.
The 5 BTC moved exactly, with zero fee on the direct channel.

7 Recovery after restart
All four processes stopped, then restarted from their own data
directories. Both ANT nodes synced again, block height 113, same
identities. Channel still present on both sides. ANT A local
1499996530 remote 500000000, unchanged across the restart. Settled
invoice still present on ANT B, amount paid 500000000 sats.
Recovery passed.

8 Bugs found and fixed during this test
1 Bitcoin Core 31 requires network settings port, rpcport, and
addnode in the regtest section of bitcoin.conf, not at top level.
Fixed by moving them under the regtest section.
2 getnewaddress and sendtoaddress return plain strings, not JSON.
Fixed by falling back to the raw string when JSON parsing fails.
3 generatetoaddress took an integer argument that subprocess
rejected. Fixed by converting all command arguments to strings.
4 getbalance in Core 31 needs the dummy first argument set to
asterisk. Fixed by calling getbalance with asterisk.
5 Miner balance assertion expected 5000 BTC. Only 50 BTC was
mature after 101 blocks because coinbase maturity is 100 blocks.
Fixed the assertion to 30 BTC, which the test needs.
6 openchannel failed with channels cannot be created before the
wallet is fully synced. Fixed with a retry loop that waits for
the wallet scan to finish.
7 The retry loop never triggered at first, because the error
message did not include stderr. Fixed by including stderr in the
error message.
8 queryroutes uses the dest flag, not pubkey. Fixed.
9 payinvoice timeout needs a duration string, 90s, not 90. Fixed.
10 payinvoice waited forever for an interactive confirmation
prompt. Fixed with the force flag, which skips the prompt.
11 payinvoice without the json flag prints a human readable
table, not JSON. Fixed with the json flag.
12 listinvoices ran before settlement landed on ANT B. Fixed by
polling for the settled invoice instead of asserting at once.

9 What this test does not prove
1 Only two operators were tested. A three operator test is not done.
2 Only a direct channel payment was tested. Multi hop routing is
on hold.
3 Only regtest was tested. Mainnet readiness is not established.
4 The full internal identifier refactor is not done. Internal type
names such as LightningChannel remain, and the cipher seed banner
still says LND. See the rename report.
