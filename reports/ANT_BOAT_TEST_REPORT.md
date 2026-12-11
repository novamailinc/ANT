1. Environment

Go 1.23.0, toolchain go1.27.5, from ~/workspace/ant_go/go. Protoc not needed for this work. GOTMPDIR ~/workspace/ant_tmpbuild, because /tmp is a 512M tmpfs and the full build writes more than 512M of temp files. Bitcoin Core 31.1.0 binary from ~/workspace/aether/bitcoin_core_binary. All work regtest only. No mainnet funds. No connection to the public Lightning Network in any test.

2. Go vet

Command: go vet ./aether/ ./lnrpc/ ./lnwallet/ ./funding/
Result: exit 0. Log: logs/boat_tests1.log.

3. Go tests, batch 1

Command: go test -count=1 ./aether/ ./lnrpc/ ./boat12/ ./brontide/ ./netann/
Results, all pass:
1. aether, ok, 0.375s
2. lnrpc, ok, 1.043s
3. boat12, ok, 2.101s
4. brontide, ok, 0.830s
5. netann, ok, 10.772s
Log: logs/boat_tests1.log.

4. Go tests, batch 2, first run

Command: go test -count=1 ./zpay32/ ./boat12handler/ ./invoices/ ./cmd/commands/
Results:
1. zpay32, ok, 0.385s
2. boat12handler, FAIL, 1.986s, one failure: TestPathIDVectors. Cause: the test pinned path id values computed with the old bolt12/path-id tag. Fix: recomputed the four vectors under the new boat12/path-id tag. See reports/ANT_BOAT_RENAME_REPORT.md section 5, item 2. Rerun after the fix: ok, 0.350s.
3. invoices, FAIL, 600.712s, test timed out after 10m0s. Three Postgres subtests failed for an environment reason, not the rename: TestMigrateLegacyAMPInvoice, TestMigrateSingleInvoiceRapid/Postgres, TestBoat12SQLStore/Postgres, all with error dial unix /var/run/docker.sock: connect: no such file or directory, at sqldb/postgres_fixture.go line 70. This host has no Docker, so Postgres fixtures cannot start. The test then timed out while TestInvoiceRegistry/MppPaymentWithOverpayment_SQLite was still running at 3m48s. The package is slow on this host. Rerun with a 30 minute timeout and Postgres subtests skipped: see section 5.
4. cmd/commands, ok, 1.101s
Log: logs/boat_tests1.log.

5. Go tests, batch 2, reruns

1. boat12handler after the PathIDVectors fix: go test ./boat12handler/ -count=1, ok, 0.350s.
2. invoices with Postgres skipped: go test -count=1 -timeout 30m -skip Postgres ./invoices/, log logs/boat_invoices2.log. Result: FAIL in 782.436s. Every failure in the log traces to sqldb/postgres_fixture.go line 70, dial unix /var/run/docker.sock: connect: no such file or directory. This host has no Docker, so no Postgres fixture can start. No SQLite subtest failed in that run. A targeted run, go test -count=1 -timeout 25m -run 'TestInvoiceRegistry/.*SQLite|TestMigrateSingleInvoiceRapid/SQLite|TestMigrateLegacyAMPInvoice/SQLite|TestInvoices/SQLite' ./invoices/, log logs/boat_invoices_sqlite2.log, failed in 504.010s only on TestMigrateLegacyAMPInvoice and TestInvoices, which call the Postgres fixture directly in the test body, so no -run pattern can skip them. The SQLite subtests in that run produced no failure. A direct run of the BOAT 12 store on SQLite, go test -count=1 -run 'TestBoat12SQLStore/SQLite' ./invoices/, passed: ok, 8.927s, log logs/boat_invoices_sqlite1.log. Conclusion: the invoices package fails only where it needs Docker and Postgres, which this host does not have. The SQLite side, which is what runs here, passes, including the BOAT 12 store.
3. lnwallet and funding: go test -count=1 -timeout 30m ./lnwallet/ ./funding/, lnwallet ok 159.762s, funding ok 31.894s. Log: logs/boat_lnwallet_funding.log.

6. Full builds

Commands: go build -o /tmp/ant_boat_test ./cmd/ant, go build -o /tmp/antcli_boat_test ./cmd/antcli.
Results: ant build exit 0, binary 113M. antcli build exit 0, binary 95M. Version check: ant_boat_test version 0.21.99-beta, exit 0. Logs: logs/boat_build_ant.log, logs/boat_build_antcli.log. The same binaries were copied to ~/workspace/ant_build/ant and ~/workspace/ant_build/antcli for the regtest.

7. Combined regtest

Command: python3 anttest/run_ant_regtest.py. Log: logs/boat_regtest.log.
Result: ANT REGTEST PASS in 199.4 seconds.
1. Two independent operators, A and B, each with its own Bitcoin Core regtest node and its own ANT node. A identity 0381ec4190ce9964f997ce1996bd6f42cb829a99c623574664054c8dd0254ab51c. B identity 029cde693c9af65bc5a7f171bd58ca3a49359baff8b1ba28ffeb9c55cb7fea8686.
2. Mined 101 blocks. Block 101 hash 44874827f35e86626c0728dd96592e59510861643b7bee93cde0df7bc3e21000.
3. ANT A on chain funded with 30 BTC, wallet balance 3000000000 sats.
4. Channel open: 20 BTC channel, capacity 2000000000 sats, funding txid 667a4fdb1ac0725e1598f74a8bee398378f3b9fa6794458593990eb4f2aa2172. Local 1999996530 sats, remote 0 sats before payment.
5. Payment: 5 BTC, 500000000 sats, A to B, status SUCCEEDED, fee 0 sats. Payment hash 712def4ba58104396dfb21d4df4c1107fea61f90c56c4382a681cd3264a9aa82. Preimage f6d7e9fd7d025d2ae6d99e7fce8929b5f7f25c1357a8b87108feb9e67fac1e03. Invoice settled on B, amt paid 500000000 sats.
6. Recovery: both nodes stopped, both restarted from their own data. After restart both synced at block height 113, same identities. ANT A local 1499996530 sats, remote 500000000 sats. The settled invoice was still present, amt paid 500000000 sats. Balances unchanged across the restart.
7. No connection to the public Lightning Network was made in any test. Regtest only, localhost only.

8. Three operator regtest, extra proof with the new BOAT constants

Command: python3 anttest/run_ant_three_operator.py. Log: logs/boat_regtest_threeop.log.
Result: ANT THREE OPERATOR PASS in 228.5 seconds.
1. Three independent operators, A, B, and C, each with its own Bitcoin Core regtest node and its own ANT node. A identity 03719358a61420d902392a5d6dc5e54ec5cbfd8e6942e954deaeb8180af160bf3f. B identity 02f966f0087958e6babc2e83d1d90c3595cc98ad68d5b644083b9684f513656986. C identity 02e654dab8d60146eadfb170ed5d91c8b89a3204ed3e0ac0fc00ee7f72a58c9faf.
2. Channel A-B funding txid 94792a792921ea6b4aa23ea8ec8a670b23ef05295d2b13bfa190a653829445fe. Channel B-C funding txid 433b0b2b3a98fd24848f958b88b9d8249b017670eac6c4f4781cdc0a1b9426dc.
3. Payment A to B: 5 BTC, 500000000 sats, status SUCCEEDED, fee 0 sats, hash f0552495d70562ac25c29c62fc40da55dc0bb095ff658847abb1dd44ad358c7c.
4. Payment B to C: 2 BTC, 200000000 sats, status SUCCEEDED, fee 0 sats, hash 29687ca0f53f2d4e53244c3b3b9655462c357fef1e0fde91022a529b216b298e.
5. Payment C to A: 1 BTC, 100000000 sats, over 2 hops, status SUCCEEDED, fee 101 sats, hash 6907fe967ead6b43c93f5138704bdeee902d900476f9e94eaa5b05b5d63bb1d9. The first C to A attempt needed a retry while gossip found the route, the known gossip delay, then it succeeded.
6. Recovery: all three nodes restarted, all synced at block height 113, same identities. ANT A channels after restart: local 1599996530, remote 400000000. ANT B channels: 400000000 and 1599996530, and 899996631 and 99999899. ANT C channels: 99999899 and 899996631.

9. Test counts summary

Pass: aether, lnrpc, boat12, brontide, netann, zpay32, boat12handler after fix, cmd/commands, lnwallet, funding, plus the combined regtest. Fail, environment only: the three invoices Postgres subtests, which need Docker, which this host does not have. The invoices SQLite tests are covered by the rerun in section 5, item 2. No test failure caused by the BOAT rename remains.
