ANT Continuation Report
Date: Dec 14 2026
Repo: https://github.com/novamailinc/ANT
Start head: 5689830554b0eabf4ddc7133b647d80ebfc85e85
Regtest only. Mainnet refused. No public network connection. No test weakened, skipped by us, or deleted.

1. Gossip delay

1. Baseline from a clean start, log 01: channels active at 06:43:55 UTC, first two hop attempt at 06:43:58 UTC failed, success invoice at 06:45:01 UTC, 6 retries, about 66 seconds from channels active to a working two hop route. Fee 101 sats. Payment hash c1a13a5e60b4cba5bee172c0928139c3f12196b2c03c101b008f0218f650ecb7. Exit code 0, duration 209.9 seconds.
2. Root cause: the default gossip trickle epoch was 90000 milliseconds in config.go. Announcements waited for the next epoch even though every peer was local and idle, and the sub batch delay is 5 seconds. The delay was epoch phase, not route computation.
3. Fix: the default trickle epoch is now 1000 milliseconds, with the tradeoff recorded in code and in BOAT 07. Announcement batching remains. Operators can raise the trickledelay setting when a larger network needs stronger timing privacy or lower announcement bandwidth. No wait was widened.
4. After the fix, log 04: channels active at 06:56:08 UTC, two hop invoice at 06:56:11 UTC, first attempt succeeded, zero retries, fee 101 sats, payment hash 73d06275864aaaf0783a293e16f90cb131088bf719d8f52bfadc9c239443f186. Exit code 0, duration 132.5 seconds.
5. The four operator proof repeated the measurement three more times: route discovery 3.793 seconds, 3.891 seconds, 5.101 seconds with 2 attempts, and 3.700 seconds with 1 attempt in the final run, log 09e. First two hop fee there was 3 sats under the explicit fee policy, payment hash b7cf682763cd52b58af77f638315df99e9c2ab73694343ed206e6ddf58b04202.

2. DNS bootstrap on regtest

1. Before this work, a fresh regtest node queried no DNS name, and an operator set bitcoin.dnsseed value was silently ignored for two reasons: the seed list was never stored for regtest, and the DNS bootstrapper was never created on a local network. The seed map also still held one external host for the refused mainnet chain, and the sample config presented it as a default.
2. Now: regtest has no default seed and queries no name by default. An explicit bitcoin.dnsseed value is honored on regtest, parsed by aether/bootstrap.go, and malformed tuples are refused with an error at bootstrapper creation instead of being silently dropped. The global seed map is no longer mutated at startup.
3. The external seed host was removed from chainreg/chainregistry.go and from the sample config. Placeholder hosts use the invalid top level domain. Test fixtures that named the unowned domain were changed to the invalid domain, and the Tor documentation default now matches the code placeholder. A Tor SRV answer with a non SRV record no longer panics on an unchecked type assertion in tor/tor.go.
4. Query shape: the bootstrapper asks for SRV records for the nodes service on tcp under the seed host, then resolves each target host and decodes the first target label as the bech32 identity key. The optional second tuple host is the fallback and Tor resolution host. A local seed operator must publish that SRV record plus an address record for the target, as documented in BOAT 10 and the sample config.
5. Static peer mechanism: the addpeer setting takes an identity key, an at sign, a host and a port, and reconnects as a permanent peer with no DNS and no central infrastructure. The sample config now shows the exact form.
6. Live proof, log 09e: fresh operator D started with an explicit unreachable seed, seed.aether.invalid, synced to chain, held zero peers, and stayed safe. The node log shows the DNS bootstrapper was created with that seed. D then restarted with a static peer entry for operator A, joined with no manual connect call, opened a channel to A, and paid A 10000 sats, payment hash 3a029a02f18cf56de248370727d3d217f6ce33997e3594b43077934186bcd30c.
7. Unit proof: aether bootstrap tests cover seed parsing and the regtest default, discovery tests cover SRV sampling, log 06b. The tor module test suite timed out in an unrelated proxy response test, log 06b, and tor vet passed in log 06c. That timeout is recorded plainly and is not hidden.

3. Fees and routing under load

1. Setup, log 09e: four operators, each with its own Bitcoin Core regtest node and ANT node, all bound to loopback. Channels A to B and B to C at 100000000 sats each, D to A at 50000000 sats. Explicit fee policy on B and C: base fee 2000 millisatoshis and fee rate 100 parts per million, so a 10000 sat forward costs 3 sats.
2. Load: 120 routed payments of 10000 sats, 60 from A to C and 60 from C to A, sequential through the command line client. All 120 succeeded, success rate 1.0, load time 231.835 seconds, throughput 0.518 payments per second, mean latency 1.683 seconds, median 1.691 seconds, maximum 2.640 seconds. Throughput here measures the sequential command line harness on this shared host, not a node capacity ceiling.
3. Accounting reconciled to the satoshi: fees A to C 180 sats, fees C to A 180 sats, balance deltas A minus 180, B plus 360, C minus 180, D zero, commitment fee deltas zero in the final run. The script also reconciles commitment fee movement by the channel funder, after an earlier run showed a commitment fee estimate move of about 10430 sats per funded channel during load, log 09.
4. Failure case one: a 200000000 sat payment above available liquidity failed with FAILURE_REASON_INSUFFICIENT_BALANCE, payment hash c5797b17fc448f7d1896ba1ea6efd1666100924c22b62a6a987c78a07eb0600d.
5. Failure case two: operator C stopped, a payment to C failed, payment hash f180eee4032b81ed5386ff0f20c2d835b69d6b00ae107b59f2c0c892e08e7091. C restarted and reconnected. Recovery needed two operator actions, recorded plainly: B republished its fee policy to emit a fresh enabled channel update, because gossip had marked the channel disabled while C was offline and the automatic enable timeout is measured in minutes, and A cleared its mission control failure record. The next payment succeeded on attempt 1, fee 3 sats, payment hash c1dce88c830c41bf670e98e97a2fe1bbc17aa48f0a7f496539102fc43290ec56.
6. Earlier failures on the way, kept in the record: reverse payments failed until direct liquidity was rebalanced above channel reserve, log 05; a funding transaction missed the confirmation blocks when mining ran on a fixed sleep, log 09b, fixed in the script by waiting for each funding transaction in the miner mempool before mining; recovery failed for 30 attempts before the policy republish action was understood, log 09d.

4. Separate hosts readiness

1. Separate hosts were not tested and are not claimed. This environment has one host, boot time Dec 14 2026 at 06:36:34 UTC at probe time.
2. Network namespace isolation was probed, log 07: named namespace entry, virtual ethernet creation and namespace entry all returned operation not permitted. An interconnected namespace proof is therefore not available here, and none is claimed.
3. The complete second operator package is reports/ANT_SEPARATE_HOSTS_RUNBOOK.md: exact commands, Bitcoin Core and ANT config for each host, ports and firewall needs, identity exchange with read back check, funding, channel open, refused over cap check, payments both directions with antbcrt prefix check, clean restart recovery, and an evidence pack with hash list exchange. It needs no CRYPTOLAB infrastructure. Two operators prove direct payment only; multi hop routing across separate hosts needs a third host.

5. Revised specification and audit readiness

1. reports/ANT_BOAT_SPECIFICATION.md now matches current reality: BOAT basis, antbc and antbcrt, 100 BTC cap with the cap constant cited in funding/manager.go, regtest default, mainnet refused, user agent ANT/0.21.99 matching aether/identity.go, gossip epoch and root cause in BOAT 07, DNS and static peer behavior in BOAT 10, and current proof limits.
2. reports/AETHER_SPEC_AND_AUDIT_READINESS.md states current reality, the proof inventory, the limits, and a security audit checklist covering custody, rollback resistance, relay and fee risks, key handling, backup and recovery, and what an independent auditor must still verify.
3. No independent audit has happened. Nothing in these documents may be described as audited or production ready.

6. Regression, build, push and package

1. Regression logs: aether and discovery packages pass in log 06b, tor vet and the trickle delay config test pass in log 06c, netann and zpay32 and chainreg and aether pass in log 10, sample config check exits 0 in log 11 while checking 0 options, which is recorded as a weak check.
2. Push and stamped binary verification are recorded in the final logs of this record and in the package contents list. The final head is named there and in the delivery message, verified live by commit list and read back of changed files.

Still incomplete, stated plainly

1. Separate hosts have still not been tested. Every proof ran on one host.
2. An independent audit has not happened.
3. A public DNS seed service is not operated. Explicit local seed and static peer join are proven; a public seed is not.
4. Real fee market behavior, congestion, adversarial routing and separate hosts load are not proven.
5. The host clock limit from the four task pass stands: about 1.44 seconds behind, not fixable from inside.
6. Mainnet was never attempted and stays refused.
