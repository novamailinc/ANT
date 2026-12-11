# AETHER Deep Audit Test Report 2

1. Rule. Nothing in this report is claimed unless it ran and the log shows it. Every command, version, count, amount, txid, block height and balance below comes from a log file in logs/ or from a summary.json written by the test itself.

## 1. Tool versions

2. Go: repo go.mod says go 1.27.5. Local Go 1.23.0 at ~/workspace/ant_go/go, toolchain auto switched to go1.27.5 from ~/go/pkg/mod/golang.org/toolchain@v0.0.1-go1.27.5.linux-amd64. go version inside ~/workspace/ant prints go version go1.27.5 linux/amd64.
3. Protoc: libprotoc 31.1. protoc-gen-go v1.36.11, protoc-gen-go-grpc 1.6.2, protoc-gen-grpc-gateway v2.29.0, protoc-gen-openapiv2 v2.29.0. See the rename report section 2.
4. Bitcoin Core binary: Bitcoin Core daemon version v31.1.0, at ~/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind.
5. ANT binary: ant version 0.21.99-beta, built from this tree, at ~/workspace/ant_build/ant, 113M, and antcli at ~/workspace/ant_build/antcli, 95M.

## 2. Go vet and build

6. Command: go vet ./aether/ ./lnrpc/ ./lnwallet/ ./funding/, log logs/build2.log. Result: VET_EXIT 0, no findings.
7. Command: go build -o ~/workspace/ant_build/ant ./cmd/ant, log logs/build3.log and logs/build4.log. Result: BUILD_ANT_EXIT 0. One failure was found and fixed in between: rpcserver.go line 1016 used lnrpc.RegisterAetherHandlerFromEndpoint, but the regenerated gateway function is lnrpc.RegisterAETHERHandlerFromEndpoint. After the fix the build exits 0.
8. Command: go build -o ~/workspace/ant_build/antcli ./cmd/antcli. Result: BUILD_ANTCLI_EXIT 0.
9. First build attempt failed with no space left on device, because the Go build work dir defaults to /tmp, a 512M tmpfs. Fix: GOTMPDIR set to ~/workspace/ant_tmpbuild on the home disk. See the rename report section 4 item 8.

## 3. Unit tests

10. Command: go test -count=1 for each package, log logs/tests1.log, with GOTMPDIR set as above. Results:
    1. ./aether/ ok in 0.076s, 13 tests listed by go test -list
    2. ./lnrpc/ ok in 0.129s, 11 tests listed by go test -list
    3. ./lnwallet/ ok in 190.017s
    4. ./funding/ ok in 36.985s
    5. ./bolt12/ ok in 0.676s
    6. ./netann/ ok in 10.693s
    7. ./brontide/ FAIL on the first run, then ok after the fix, see item 11
    8. ./channeldb/ ok in 151.635s
    9. ./zpay32/ ok in 0.222s
11. brontide failure and fix. The first run failed TestBolt0008TestVectors with act one mismatch, because the AETHER prologue "aether" replaced the BOLT 8 prologue "lightning". The test was renamed to TestAetherHandshakeVectors and the expected act one, act two and act three values were updated to the AETHER values. Rerun: go test -count=1 -run TestAetherHandshakeVectors ./brontide/ ok, and go test -count=1 ./brontide/ ok in 0.087s. The live proof that two ANT nodes handshake is the combined regtest in section 4.
12. Note on test counts. The pass and fail and duration for every package above are from the run. Exact per test counts for lnwallet, funding, channeldb, netann and zpay32 were not listed separately, because listing them requires compiling each test binary again on a loaded host. The aether count 13 and lnrpc count 11 were listed.

## 4. Combined regtest, two operators

13. Command: python3 anttest/run_ant_regtest.py, log logs/regtest_combined2.log. Result: ANT REGTEST PASS in 209.4 seconds. Regtest only. No mainnet funds. No connection to the public Lightning Network was made in any step. All ports are localhost only.
14. Setup. Two independent operators, each with its own Bitcoin Core regtest node plus its own ANT node. ANT A: peer 127.0.0.1:19735, RPC 127.0.0.1:11009, REST 127.0.0.1:18080, bitcoind RPC 18443. ANT B: peer 127.0.0.1:19736, RPC 127.0.0.1:11010, REST 127.0.0.1:18081, bitcoind RPC 19443. Mined 101 blocks to operator A, bitcoind A wallet balance 50.0 BTC. Both ANT nodes synced to block height 101. ANT A identity 038ce2edde14857d720d85e976f3703fcdb4bb2acc1c9e8e8eee52da529cd73b41. ANT B identity 02a8ea5b71d60a92e4a70422e42a89b3f21c5212cfcba7d7707ecfe39d3856ad46.
15. Funding. ANT A on chain address funded with 30 BTC. ANT A wallet confirmed balance 3000000000 sats.
16. Channel. 20 BTC, 2000000000 sats, above the old 10 BTC wumbo cap. Funding txid 742eff9902bcdac9dc450d41ca5eda8338ee96acd0173720bb5a0c623a4a889d. Capacity verified 2000000000 sats on ANT A. Local balance before payment 1999996530 sats, remote 0.
17. Route. queryroutes for the 5 BTC payment first reported insufficient local balance, because the graph bandwidth hint was still 0 one tenth of a second after the channel became active. The script retried after 10 seconds and the route was found. This is the race documented in the Core wiring report finding 1.
18. Payment. 5 BTC, 500000000 sats, 500000000000 msat, above the old 0.16777215 BTC non wumbo maximum. Status SUCCEEDED. Payment hash 259844e669c531bae08a992569a6a831e905793a0cd2cd6b70064a4f24ffd914. Preimage 79e37d69b39af90a6bd8b15f0745f1b1bd180d3b7cdeefb55fc8da452992e8be. Fee 0 sats, 0 msat. Invoice on ANT B settled, amt paid 500000000 sats.
19. Balances after payment. ANT A local 1499996530 sats, remote 500000000 sats. ANT B local 500000000 sats, remote 1499996530 sats.
20. Recovery. All four nodes stopped with SIGTERM, then restarted from the same data directories. After restart both ANT nodes synced to block height 113. Channel present on both sides after restart, 1 channel each, local and remote balances unchanged from item 19. Settled invoice still present on ANT B, amt paid 500000000 sats. Summary written to ~/workspace/ant_regtest/summary.json with result ANT REGTEST PASS.
21. First run failure. The first run of this regtest after the rename, log logs/regtest_combined.log, failed at queryroutes with insufficient local balance and local balance 0 mSAT in the ANT log. Cause: the graph bandwidth race in item 17. Fix: the script now retries queryroutes. No daemon code was changed for this failure. The second run passed, see item 13.

## 5. Three operator test

22. Command: python3 anttest/run_ant_three_operator.py, log logs/regtest_three_operator4.log. Result: ANT THREE OPERATOR PASS in 246.1 seconds. Regtest only. No mainnet funds. No connection to the public Lightning Network was made in any step. All ports are localhost only.
23. Setup. Three independent operators, each with its own Bitcoin Core regtest node plus its own ANT node. ANT A: peer 19735, RPC 11009, REST 18080, bitcoind RPC 18443, identity 03fa6fa52dc580653ef693edf3b41bd05be04954880af5beb5eddc381f4848e21b. ANT B: peer 19736, RPC 11010, REST 18081, bitcoind RPC 19443, identity 03287cdc2e24c9dde897778a67cca4412594cf38bdc06a68b75b94a4ae88febbe0. ANT C: peer 19737, RPC 11011, REST 18082, bitcoind RPC 20443, identity 0318af2687f03c0f08ed2a3d1438269cf498642ea4f8e38b0b131d0e685abee8ec. All three synced to block height 101 before funding. Channels: A to B 20 BTC, 2000000000 sats, funding txid b6bf04593c004a7c43e9226af955655b5cdae9ff44df723ab75de054b758f904, and B to C 10 BTC, 1000000000 sats, funding txid 999367e81de43ca2792aa8a4a54abc479c36ad636e28375d72206b495d6618b2. Active channels: A 1, B 2, C 1.
24. Payments. A pays B 5 BTC, 500000000 sats, 500000000000 msat, status SUCCEEDED, payment hash ecf631f0f1014289075d975c8b44c75497a3206c9d5df7d44fe4965b4ccedc09, fee 0. B pays C 2 BTC, 200000000 sats, 200000000000 msat, status SUCCEEDED, payment hash 4476dd41197b4a91ec2cc9f1e8ac8671057591d17209037540407b09365f6321, fee 0. C pays A 1 BTC, 100000000 sats, 100000000000 msat, status SUCCEEDED, payment hash 085e332c86fa814cdb031d7eb7d134d546b3f3ffc70a2361a39a02456a35a491, fee 101 sats, 101000 msat, route 2 hops, first hop channel 118747255930881 to B, second hop channel 118747255865345 to A. The C to A payment needed 4 retries over about 40 seconds before the route appeared, because C learns the A to B graph edge by gossip after the channels activate. Settled invoices: A 1, B 1, C 1.
25. Balances before restart. ANT A channels local 1599996530 remote 400000000. ANT B channels local 400000000 remote 1599996530 and local 899996631 remote 99999899. ANT C channels local 99999899 remote 899996631.
26. Recovery. All nine nodes stopped with SIGTERM, then restarted from the same data directories. After restart all three ANT nodes synced to block height 113. Channel balances unchanged from item 25 on all three operators. Settled invoices still present, 1 each. Summary written to ~/workspace/ant_regtest3/summary.json with result ANT THREE OPERATOR PASS.
24. Failures on earlier runs and fixes, recorded here so the final run is honest:
    1. First run failed because the script called bitcoin-cli addnode for B and C, but both already peer with A through addnode in bitcoin.conf, so Core returned error -23 Node already added. Fix: the explicit addnode calls were removed.
    2. Second run failed because ANT C never got an active channel. Cause: the 6 confirmation blocks were mined in the same second the B to C funding transaction was created, before it propagated to the miner, so it stayed unconfirmed. Fix: the script now sleeps 10 seconds after the channel opens before mining the confirmation blocks.
    3. Third run failed at the C to A payment with no route, because C had not yet learned the A to B graph edge by gossip. The payment was marked permanently failed for its invoice hash, so a retry with the same invoice cannot work. Fix: pay_invoice now creates a fresh invoice on every retry, up to 12 attempts at 10 second intervals.

## 6. 101 BTC over cap test

25. Command: python3 anttest/run_ant_overcap.py, log logs/regtest_overcap6.log. Result: ANT OVERCAP REFUSED in 95.1 seconds. Regtest only. No mainnet funds. No connection to the public Lightning Network was made in any step. All ports are localhost only.
26. Setup. Two operators on regtest. ANT A identity 027575e15c27ffd095fc6c54781687e7d43728e0ecd7bcca2d8dee77b117fffac2, ANT B identity 02361de0cc62f218cdd263b4ae393b7b29a07851f5e9ff28aaff6f349a9b6d1fe8. Operator A funded with 150 BTC on chain, funding txid 063068a7e0c03920acc7ab4005a4095f4fb9d584d44efaa0bf5483268c796343, wallet confirmed balance 15000000000 sats.
27. Refusal. A 101 BTC channel open, 10100000000 sats, was attempted. antcli exit code 1. Exact error: "[antcli] rpc error: code = Unknown desc = received funding error from 02361de0cc62f218cdd263b4ae393b7b29a07851f5e9ff28aaff6f349a9b6d1fe8: chan_id=d6a20c5bbd5c170941cc319d5b20efac4aaf74bc3229a8c72e40562361f9310b, err=chan size of 101 BTC exceeds maximum chan size of 100 BTC". listchannels on ANT A after the refusal returned an empty channels list, so no channel exists. The first attempt in this run returned "channels cannot be created before the wallet is fully synced" and was retried after 10 seconds, so the recorded refusal is the cap error, not the sync error. Summary written to ~/workspace/ant_regtest_overcap/summary.json with result ANT OVERCAP REFUSED.
28. Failures on earlier runs and fixes, recorded here so the final run is honest:
    1. First run failed because the miner balance after 101 blocks was only 50 BTC, not 150 BTC, because coinbase matures after 100 blocks. Fix: the script now mines 105 blocks, so 250 BTC is mature.
    2. Second run failed because the 101 BTC open was refused with "channels cannot be created before the wallet is fully synced", not a cap error, because the wallet balance check returned as soon as the RPC call succeeded. Fix: the script now waits until the confirmed balance is at least 14900000000 sats.
    3. Third run failed the same way, because the balance can show the funds before the funding manager reports the wallet fully synced. Fix: the script now retries the open while the error is only the sync check, up to 12 attempts.
    4. Fourth run was killed by a host reboot at about 13:14 UTC, uptime 1 minute after. No code change. Rerun after the reboot passed, see item 25.

## 7. Default network and mainnet refusal

27. Default network proof. A fresh node started with no network flag logged "Network Info rev=\"\" active_chain=Bitcoin network=regtest", created data dirs under data/chain/bitcoin/regtest and logs/bitcoin/regtest, and listened on RPC 127.0.0.1:11009 and REST 127.0.0.1:18080. Log prefix is now ANT, not LTND.
28. Mainnet refusal proof. A fresh node started with --bitcoin.mainnet failed with "failed to load config: ValidateConfig: ANT is regtest only: mainnet is refused, use --bitcoin.regtest".
29. Old and new default. Old: config.go line 932, ActiveNetParams was chainreg.BitcoinTestNetParams, and no network flag was an error. New: config.go line 932, ActiveNetParams is chainreg.BitcoinRegTestNetParams, and no network flag selects regtest.
