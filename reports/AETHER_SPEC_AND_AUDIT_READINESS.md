# ANT and AETHER revised spec and audit readiness

1. Status and audit claim

1. This document summarises current reality from reports/ANT_BOAT_SPECIFICATION.md, reports/ANT_Four_Task_Report.md, aether/identity.go, the config defaults in config.go, and anttest/run_ant_three_operator.py.
2. No audit claim is made. No independent audit has happened. Nothing in this document may be described as audited, audit passed, or production ready.
3. Purpose is readiness only: state what the spec now says, state what proof exists, state the limits plainly, and list what an independent auditor must verify before any stronger claim.
4. Scope is regtest only. Mainnet is refused at config load and has never been attempted. No real funds have moved.
5. Readiness verdict in one line: ready for a separate hosts regtest trial and ready for auditor scoping, not ready for mainnet, not ready for real funds, and not audited.

2. Current reality in one view

1. BOAT means Basis of AETHER Technology and is the own basis of the AETHER network, replacing the old Lightning basis everywhere AETHER describes its own technology.
2. ANT is a fork of LND used as a template, with Bitcoin Core in the same repo, and ANT nodes talk only to ANT nodes. Wire compatibility with the public Lightning Network is broken on purpose.
3. Network identifier is ANT_REGTEST_1. Peer magic bytes are 0x41 0x4e 0x54 0x01. Peer port is 19735. RPC port is 11009. REST port is 18080. These values live in aether/identity.go and match the config defaults in config.go.
4. Default network is regtest when no network flag is given. Mainnet is refused at config load with a plain error telling the operator to use regtest. The guard refuses mainnet only, so testnet, simnet and signet flags are not refused by that guard and operator discipline still matters.
5. Invoice human readable part is ant plus the network part, giving antbc on mainnet parameters and antbcrt on regtest. The old ln style invoice is refused by Decode with a prefix error. The antbc form names mainnet parameters in the invoice format only and does not mean mainnet is allowed, because the config guard still refuses mainnet.
6. Invoice URI prefix is aether with a colon, as stripped by the command argument parser.
7. Maximum channel size is 100 BTC with wumbo on by default, raised from the old 10 BTC cap. Large channels use 6 confirmations. A 101 BTC channel open was refused live with the cap error.
8. Settlement is Bitcoin Core regtest through the bitcoind backend by RPC plus ZMQ. ANT funds live in the ANT own wallet. The Core wallet is used only for mining in the proofs.
9. Transport handshake prologue is the word aether. Gossip announcement tag is aether. Offer signature tag is aether. Blinded path id key tag reads boat12, slash, path, hyphen character, id. The boat12 offers feature flag name reads protocol, dot, boat12, hyphen character, offers.
10. DNS bootstrap on regtest queries no name by default. An operator may explicitly set a local seed through bitcoin.dnsseed, or join through a static addpeer entry with no DNS at all. Placeholder hosts use the invalid top level domain and cannot resolve on the public internet. No external seed remains in the seed map or sample config, and no seed service is operated.
11. BOAT 06 is reserved with no code and no protocol. The numbering runs 01 to 12 with that gap named on purpose.

3. BOAT numbers and proof state

1. BOAT 01 base protocol: message types, feature bits and peer wire format in lnwire, carried with AETHER magic and network identifier. Proof state: lnwire suite passes 217 of 217 and a real channel opens between two ANT nodes on regtest.
2. BOAT 02 channel: open, funding, commitment and close in lnwallet and funding, with the 100 BTC cap and 6 confirmations for large channels. Proof state: limits tests pass 7 of 7, a 20 BTC channel opened live, and a 101 BTC open was refused live.
3. BOAT 03 transactions: funding, commitment and close transaction formats settling on Bitcoin Core regtest through the bitcoind backend. Proof state: funding transaction confirmed on Core regtest in the combined proof.
4. BOAT 04 onion routing: blinded paths, path ids and payment routing, with the boat12 path id key tag named in section 2. Proof state: boat12handler tests pass including path id vectors derived independently of the Go code by scripts/independent_vectors.py using Python standard library only.
5. BOAT 05 on chain transaction handling: fee estimation, sweep and confirmation tracking following AETHER limits. Proof state: funding confirms and payment settles on Core regtest. Fee behaviour under real fee market conditions is not proven, because regtest has no fee market.
6. BOAT 06 reserved: no code, no protocol, no proof. Any future use of the number must name code and test first.
7. BOAT 07 gossip: node and channel announcements with the aether tag, the ANT_REGTEST_1 identifier and the AETHER ports. Proof state: netann suite passes and the three operator one host proof routed a payment over two hops, which needs gossip. Gossip across separate hosts is not proven.
8. BOAT 08 transport: Noise based handshake with the aether prologue. Proof state: brontide suite passes, two ANT nodes connect and pay live, and the old Lightning prologue is refused with the exact authentication failure error in both directions.
9. BOAT 09 feature bits: registry advertised under the AETHER wire with the boat12 offers flag name named in section 2. Proof state: lnwire suite passes 217 of 217 including the feature tests.
10. BOAT 10 DNS bootstrap: regtest default queries no name, explicit local seed config is honored, malformed seed tuples are refused, and static peer join is proven live in the continuation record. A public seed service is not operated and remains unproven.
11. BOAT 11 invoice: antbc and antbcrt prefixes, aether URI prefix, old ln style refused. Proof state: zpay32 suite passes, vectors regenerated and resigned with 31 entries and 16 valid, and a pinned vector is asserted in code and recomputed independently.
12. BOAT 12 offer and invoice request: aether signature tag with a new signature vector file and the old vector file deleted. Proof state: boat12 and boat12handler suites pass, the digest was derived independently of the Go code, and the old tag gives a different digest as recorded in the spec.

4. Pinned invoice vector

1. The pinned BOAT 11 vector below is asserted in zpay32/boat11_pinned_vector_test.go and recomputed by scripts/independent_vectors.py with its own bech32 implementation. An auditor must recompute it independently rather than trusting this document.

```
antbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgqw46f94z3j9pnftfs06anknc557vmr7gnpraexmwlzj2csckjch5x3lpvgdwhgk24gsqgfe507wh2eln3z0s0a0pupql5x8lg95afgaspyap7sl
```

2. Tradeoff recorded in the spec: every existing decoder that only knows the old prefix will refuse ANT invoices. That break is accepted because ANT nodes only talk to ANT nodes and wire compatibility is already broken by design.

5. Proof inventory

1. Integration suite with bitcoind miner: all 392 cases in 8 tranches of 49 passed with exit code 0 each, on one host.
2. Skipped case rerun: the 15 previously skipped cases reran alone on SQLite and on Postgres with 29 pass and 1 skip. The one skip was case 223 on SQLite by design, and case 223 passed on Postgres.
3. Case 133 submit_package root cause was a miner timeout from generating 150 blocks in one RPC call. The fix batches generation by 10 blocks with assertions unchanged, and the case then passed on both backends.
4. Upstream control: untouched upstream LND failed the watchtower client test with original waits on the same host, with breach hints landing 46 of 50, 8 of 200 and 9 of 100 inside the wait. Upstream integration control cases also failed in setup for the same miner timeout root cause and for a macaroon wait. Conclusion recorded: widened ANT waits are a host timing fix, not a cover up. An auditor must still review every widened wait value and confirm no assertion was weakened.
5. Negative handshake proof: foreign network identifiers and foreign peer magics are refused, and the old Lightning Noise prologue fails against an ANT responder in both directions with the exact recorded error.
6. Three operator proof: three independent operator stacks on one host, channels of 20 BTC and 10 BTC, payments of 5 BTC and 2 BTC and a routed 1 BTC payment over two hops, then full restart with balances and settled invoices verified unchanged. All ports were localhost. This proves operator separation in software, not separate hosts.
7. Final head in the four task report is 5689830554b0eabf4ddc7133b647d80ebfc85e85, with stamped binary version output recorded in the final verification log.
8. Host clock proof is negative: the host clock was about 1.44 seconds behind, NTP was blocked, and the clock could not be fixed from inside the environment. Timelock sensitive behaviour under clock error is therefore a named audit item, not a settled fact.

6. Limits stated plainly

1. Separate hosts have not been tested. Every regtest proof ran on one host.
2. Relay fee earning now has a one host regtest proof with exact accounting in the continuation record. Regtest fee estimation and sweep fee behaviour still have no real fee market evidence.
3. Routing under load now has a one host regtest proof in the continuation record. Congestion, adversarial routing and separate hosts load remain unproven.
4. DNS bootstrap default and explicit seed behavior are proven on regtest. A public seed service is not operated.
5. An independent audit has not happened.
6. Mainnet has never been attempted and stays refused.
7. Seed custody is not proven. The three operator proof used the no seed backup setting, which exposes no seed and encrypts the wallet with a default passphrase. That setting is for testing only.
8. Channel backup restore, disk loss recovery and fresh host recovery are not proven by the operator proofs.
9. Watchtower behaviour across separate hosts is not proven. The watchtower timing evidence comes from one host tests with widened waits.
10. The invoices package Postgres subtests could not run in the four task environment because embedded Postgres initdb cannot run as root there. That is recorded as an environment limit, and an auditor should rerun them in a clean environment.
11. Spec accuracy gap one is closed: the BOAT specification now cites funding/manager.go for the channel cap constant, with tests in aether/limits_test.go.
12. Spec accuracy gap two is closed: the BOAT specification and aether/identity.go both state the user agent ANT/0.21.99.
13. Spec accuracy gap three: the config guard refuses mainnet only. Any sentence claiming all non regtest networks are refused would be false today and must not appear in auditor facing material.
14. Honest attribution that stays: bbolt is a third party embedded key value store library name, restored byte exact in kvdb, with the boltdb link in channeldb/README.md also staying. These are the only remaining old word occurrences and they are library names, not AETHER names. An auditor must confirm the inventory rather than taking this sentence on trust.

7. Security audit checklist: custody

1. Auditor verifies who holds the seed phrase in every supported setup, how it is generated, how entropy is sourced, and that the no seed backup setting can never be combined with real funds by accident or by config drift.
2. Auditor verifies wallet unlock flow, passphrase handling, and what an attacker with the data directory but no passphrase can and cannot do.
3. Auditor verifies macaroon creation, scoping, revocation and storage, including admin, readonly and invoice macaroon separation in the default data directory layout.
4. Auditor verifies TLS certificate and key generation, storage permissions, expiry handling at the default duration, and rotation procedure.
5. Auditor verifies Bitcoin Core RPC credential handling, including that credentials stay local, config files carry owner only permissions, and secrets never appear in logs or evidence packs.
6. Auditor verifies whether remote signer mode is supported, tested, or merely present in config defaults, and that no custody claim exceeds the tested reality.
7. Auditor verifies channel backup creation, encryption, storage location, and restore on a fresh host with a fresh data directory.
8. Auditor verifies watchtower custody model: what data the tower holds, what the tower can learn, and what happens when the tower is offline or hostile.
9. Auditor verifies key derivation paths for identity key, channel keys and invoice keys, and that identity pubkey exchange in the separate hosts runbook resists substitution.
10. Auditor verifies that regtest coins, test keys and vector keys can never be mistaken for production keys, including the resigned invoice test vectors.

8. Security audit checklist: rollback and breach

1. Auditor verifies revoked commitment handling: a peer publishing an old state is detected, the penalty transaction is built and broadcast in time, and the result is measured on regtest with separate hosts.
2. Auditor verifies data loss protection behaviour when one side restarts with stale channel state, beyond the one host suite pass.
3. Auditor verifies watchtower breach hint delivery timing without widened waits masking a real delay, and states the timing margin in blocks and seconds.
4. Auditor verifies behaviour under host clock error of at least the observed 1.44 seconds and under larger error, for timelocks, invoice expiry and channel timeouts.
5. Auditor verifies force close paths, sweep of timelocked outputs, and fee bumping when the fee market moves, with the regtest limit named in the finding.
6. Auditor verifies database rollback and crash consistency for every supported backend, including bbolt, SQLite and Postgres, with kill during write tests.
7. Auditor verifies that restart recovery preserves balances exactly, as the three operator proof showed on one host, and repeats the check across separate hosts and after host reboot.
8. Auditor verifies that a restored channel backup cannot resurrect a revoked state or double spend a channel.
9. Auditor verifies gossip and graph state rollback: stale announcements, false capacity claims and eclipse attempts against a fresh node with no DNS bootstrap.
10. Auditor verifies upgrade and downgrade safety between the audited commit and the previous commit, including database migration cases 206, 207 and 208 rerun evidence.

9. Security audit checklist: relay fee and routing

1. Auditor verifies forwarding fee policy defaults wired in config, base fee and fee rate values, inbound fee handling, and that the accept positive inbound fees setting defaults to the documented value.
2. Auditor verifies that a relay node earns the advertised fee, that the sender fee limit is enforced, and that fee accounting matches channel balance movement to the millisatoshi.
3. Auditor verifies routing under load: many payments, large payments near the 100 BTC cap, concurrent payments, and payments during channel open and close.
4. Auditor verifies onion routing privacy claims, blinded path handling under the boat12 path id tag named in section 2, and that old tag values no longer verify.
5. Auditor verifies offer and invoice request flows under BOAT 12 across separate hosts, including signature tag rejection for the old tag.
6. Auditor verifies payment failure handling: fresh invoice per retry, no double payment on retry, timeout behaviour, and stuck HTLC resolution. The letters HTLC name the conditional payment contract used by the channel protocol.
7. Auditor verifies denial of service surface on peer port 19735: connection floods, gossip floods, invoice floods and slow peer behaviour, with the firewall model from the runbook in place.
8. Auditor verifies that RPC port 11009 and REST port 18080 stay bound to localhost in the runbook config and that public binding triggers the safe authentication enforcement in code.
9. Auditor verifies feature bit negotiation cannot be downgraded by a peer into old Lightning behaviour, and that unknown required features cause refusal.
10. Auditor verifies negative handshake coverage is complete: foreign identifiers, foreign magics and the old prologue all refused, with logs an operator can read.

10. Security audit checklist: key backup and recovery

1. Auditor verifies seed restore on a fresh host recovers on chain funds and states clearly what it does not recover without channel backups.
2. Auditor verifies channel backup restore recovers channel funds through the peer, including the case where the peer is offline or hostile.
3. Auditor verifies backup file encryption, passphrase loss outcome, and backup age limits.
4. Auditor verifies macaroon rebake and revocation after suspected leak, and TLS key rotation after suspected leak, with old credentials refused after rotation.
5. Auditor verifies Bitcoin Core RPC credential rotation and ZMQ endpoint exposure, confirming ZMQ stays on localhost in every documented config.
6. Auditor verifies disaster recovery runbook completeness: disk loss, host loss, config loss, and clock failure, each with timed recovery on regtest.
7. Auditor verifies that evidence packs and logs never contain seeds, passphrases, macaroons, TLS keys or RPC passwords, including debug level logs used in the proofs.
8. Auditor verifies dependency inventory and supply chain: Go module list, Bitcoin Core binary provenance and hash, bbolt attribution, and build reproducibility from the audited commit.
9. Auditor verifies config default safety as a whole: regtest default, mainnet refusal, ports, alias, debug level guidance, and every default an operator inherits without asking.
10. Auditor verifies documentation truth: every spec sentence maps to code and test, the spec accuracy gaps in section 6 stay closed, and no document claims audit, mainnet readiness, separate hosts proof, fee proof, load proof or DNS proof beyond the evidence.

11. Auditor handoff pack

1. Exact commit hash and stamped binary version output for both ant and antcli.
2. BOAT specification with the section 6 accuracy gaps corrected.
3. Four task report with tranche logs, skipped case state file, upstream control logs and clock check log.
4. Separate hosts evidence packs from both operators once the runbook trial has run, or a plain statement that it has not run yet.
5. Independent vector script and its outputs for path id, signature digest and pinned invoice vector.
6. Config samples with secrets redacted, firewall model, and port exposure statement.
7. Known limits list from section 6 with no item removed or softened.
8. A named contact and a rule that findings are reported with severity, affected commit, reproduction steps on regtest, and a fix verification test.

12. Closing statement

1. Current reality is a regtest only AETHER network with BOAT as its basis, antbc and antbcrt invoices, a 100 BTC channel cap, mainnet refused, strong one host proof, and named limits.
2. The next honest milestones are the separate hosts trial and an independent audit against the checklist above.
3. Until those milestones land with evidence, the correct claim stays narrow: proven on regtest on one host, ready to test on separate hosts, not audited, mainnet refused.
