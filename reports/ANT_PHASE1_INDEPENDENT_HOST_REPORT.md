# ANT Phase 1 independent host inspection report

1. Purpose and plain status

1. Zenas ordered the AETHER milestone for independent host validation and mainnet readiness and said begin with Phase 1.
2. Phase 1 is complete. Physical host validation has not happened yet and nothing in this report claims it has.
3. Mainnet was not activated. No transaction was broadcast. No channel was funded. No real funds moved.
4. No existing operator data was overwritten. Operator A preparation used fresh directories only.

2. Verified baseline

1. GitHub repository novamailinc/ANT head verified live on 2026 12 14 is 383c689b56e52384df2294b7e944c8cf568f4df7, commit date 2026 12 14 08:07:54 UTC.
2. Local stamped ant and antcli both report version 0.21.99 beta at that exact commit.
3. The local tree at workspace/ant has no git directory, so local head identity rests on the stamped binaries and the Phase 1 file inspection, while the remote head was verified live by commit list.
4. Baseline carried forward: 392 integration cases in total, 15 previously skipped cases independently rerun, four operator routing with 120 successful payments on one physical host, DNS bootstrap and static peer joining proven on regtest, gossip and fee accounting and failure recovery proven on regtest.
5. Mainnet is refused. Independent physical host operation is not yet proven.

3. Documents inspected in full

1. ANT_SEPARATE_HOSTS_RUNBOOK.md was read in full and checked against code.
2. ANT_BOAT_SPECIFICATION.md was read in full and checked against code. One gossip claim was corrected in Phase 1, recorded in section 5.
3. AETHER_SPEC_AND_AUDIT_READINESS.md was read in full. Its older head reference is superseded by the verified head in section 2 of this report.
4. Raw inspection evidence is preserved in logs/phase1_record with the part records and evidence logs.

4. Implementation match findings

1. ANT peer port 19735, RPC port 11009 and REST port 18080 match the identity file and config defaults. RPC and REST bind to localhost by default.
2. Bitcoin Core regtest peer port 18444, RPC port 18443 and ZMQ ports 28332 and 28333 match the proven scripts. ANT requires distinct active ZMQ raw block and raw transaction feeds and taproot support from Bitcoin Core.
3. The daemon defaults to regtest. Mainnet refusal is exact in code with the message that ANT is regtest only and mainnet is refused. Testnet, simnet and signet are not refused by that guard, so the kit pins every other network to false in config.
4. Invoice prefix antbcrt on regtest, refusal of old ln style invoices, and aether URI handling match code.
5. Static peer connection through addpeer is permanent and proven. A fresh regtest node queries no DNS name by default. An explicit DNS seed is honored on regtest and malformed values are refused.
6. Gossip trickle epoch default is 1000 milliseconds. The old 90000 millisecond epoch was the measured root cause of the fresh route delay.
7. Channel cap is 100 BTC with wumbo on by default and 6 confirmations for large channels. Cap refusal is inbound only when wumbo is on and happens after initiator coin selection, so an overcap proof needs enough on chain balance to reach the cap check. The runbook funding plan must respect that order.
8. Fee defaults are base fee 1000 millisatoshis, fee rate 1, positive inbound fees not accepted, and timelock delta 80. The load proof used an explicit policy of base fee 2000 millisatoshis plus 100 parts per million.
9. Wallet creation with no seed backup is automatic. TLS files sit in the antdir root. Macaroons and the channel backup file sit under the regtest chain data directory. Every antcli command and flag in the runbook exists, and every antcli call in the kit now passes the regtest network and loopback RPC server explicitly because the antcli default network is mainnet.
10. Backend choice is not forced to Bitcoin Core in code. The default node value is btcd. The kit pins the Bitcoin Core backend explicitly in config, and Phase 2 evidence must show the backend value.

5. Mismatches found and Phase 1 corrections

1. High. The network identifier, peer magic and user agent constants are not wired into the peer path. Real peer separation is the Noise prologue value aether. The runbook and the BOAT specification were corrected in Phase 1 so no operator treats the unwired constants as protection.
2. High. The BOAT gossip text claimed announcements carry the network identifier and ports 19735, 11009 and 18080. No code supports that claim and it could mislead an operator into opening RPC or REST. Corrected in Phase 1: only peer port 19735 is network facing.
3. High. The runbook overcap step as written cannot prove the cap because the initiator balance after funding is too small to reach the cap check. Phase 2 must fund enough regtest balance first, as the proven script did.
4. High. The runbook firewall steps never enabled the firewall and never required active status. Corrected in Phase 1 with SSH allowed before enabling and active status required in evidence.
5. Medium. The sample config file is stale with old ports 9735, 10009 and 8080, cap 10 BTC and wumbo false. The Operator B kit does not use the sample config. Fixing the sample config is queued as a documentation task and must not be copied by either operator.
6. Medium. The runbook and audit documents named the older head. The runbook now names the verified milestone head. The audit document reference is superseded by this report.
7. Medium. Addpeer to an offline peer can block startup and then fail it. Phase 2 start order must bring Operator B listeners up before Operator A dials.
8. Medium. Runbook gaps recorded for Phase 2 procedure: directory creation before config writing, explicit build steps, second shell for the blocking ANT start, readiness retries, evidence capture commands with log paths, and no RPC password on command lines. The Operator B kit already covers these points for Operator B.
9. Low. Core wallet commands assume one loaded wallet, IPv6 host values need bracket form, and connect without the permanent flag leaves restart reconnection to channel state or manual action. Manual intervention must be recorded as manual.

6. Operator A environment

1. Ubuntu 24.04.5 LTS, kernel Linux 7.0.0 release 56 generic, x86_64 under KVM, 4 cores of AMD EPYC 9D25.
2. Memory 7.8 GiB with about 1.9 GiB available at inspection. Workspace disk 150 GB with 104 GB free.
3. Go module requirement is Go 1.27.5. The stamped binaries carry Go 1.27.5 build marks. No Go toolchain sits on the default path, and the durable toolchain path is recorded in the evidence log.
4. Bitcoin Core 31.1.0 is installed and its binary path and checksums are recorded in the evidence log.
5. Ports 19735, 11009, 18080, 18444, 18443, 28332 and 28333 were free before the dry start, proven by binding. Forwarded loopback ports 28444 and 29735 chosen for the Operator A dial design were also free.
6. Host clock limit stands from earlier work: about 1.44 seconds behind and not fixable from inside. Phase 2 evidence must record clock state on both machines.

7. Network verdict and design

1. Operator B cannot reach Operator A inbound. The only outside facing link on Operator A is private, there is no public interface, and the public address seen outside belongs to the egress proxy and must never be given to Operator B.
2. Raw outbound TCP from Operator A is intercepted by the egress proxy, so raw peer protocol needs a CONNECT handshake. A tested local loopback forwarder on Operator A carries that handshake, with proxy settings read from the environment and no secret written to disk.
3. Firewall state on Operator A could not be read from inside. An outside inbound mapping cannot be disproven from inside, and a CONNECT to the real Operator B address still needs a live test in Phase 2. The design assumes zero inbound reachability for Operator A.
4. Every cross machine connection is dialed by Operator A to Operator B. Traffic then flows both ways. Only Bitcoin Core peer port 18444 and ANT peer port 19735 cross machines.
5. RPC port 18443, ZMQ ports 28332 and 28333, gRPC port 11009 and REST port 18080 stay on loopback on both machines and are never forwarded or exposed.
6. One shared regtest chain with independent state: each operator runs an independent Bitcoin Core with independent data, and the Bitcoin Core peer connection keeps both on one chain. One miner at a time, Operator A primary. The Phase 2 sequence mines 110 blocks, funds Operator B with 1 BTC, mines 6, opens a 0.1 BTC channel, mines 6, pays both ways, closes cooperatively and mines 6.
7. Identity exchange is verified by exact public key readback, peer list match, and signed message challenge checked before any channel funding.
8. Restart order, partition pause and resync rules are recorded in the Phase 1 network record. On partition, payments pause, neither side mines alone beyond the agreed rule, and resync is proven by equal block height and equal best block hash before payments resume.
9. Recommended primary path: Operator B listens inside a Tailscale overlay and Operator A joins as client only after approval from Zenas, then dials out through the forwarder. The overlay on Operator A is currently not connected and its approval link has expired, so fresh approval is needed.
10. Fallback path: Operator B forwards only ports 18444 and 19735 on a router for a bounded test window and Operator A dials out through the egress proxy. Forwarding is removed when the window ends.
11. Last resort: relay tunnel through a third machine. It ranks third because it adds a third machine to transport. Outbound dial from Operator B straight to Operator A is impossible.

8. Operator A preparation and dry start

1. Fresh independent directories were created for Operator A Phase 2 with Bitcoin Core and ANT config templates, a start and stop procedure, and the tested loopback forwarder. No existing operator data was touched.
2. Dry start was clean and loopback only. Bitcoin Core reported regtest height 0 with the expected genesis hash and no warnings.
3. ANT created a fresh wallet with no seed exposed under the regtest only choice recorded in the template. Restart recovery works from the data directory. Seed recovery does not exist for this wallet.
4. Operator A public identity from the real dry start is 03a0f915e0abaf86f6b5e86a6672b958cf5f95b94958fb7368b322ef4895a2a657, alias operator_a, zero peers, zero channels, synced to chain false at height 0 as expected.
5. Both programs stopped cleanly and nothing was left listening.
6. Decision needed from Zenas before funding: confirm the no seed wallet choice for regtest only, or order recreation with seed backup and a new identity. The Operator B kit uses seed backup on paper.

9. Operator B kit and script proof

1. Zenas confirmed the physical PC runs Windows, so Windows is the primary Operator B path with exact version, architecture, memory, disk, administrator and network checks, PowerShell helper scripts as the main path, and Windows firewall rules for peer ports 19735 and 18444 only. Linux and macOS instructions remain as secondary reference. The Operator B kit covers Windows, Linux and macOS with architecture checks, Bitcoin Core 31.1 installation and checksum verification, Go 1.27.5 source build at the exact commit with stamp verification, fresh independent directories, loopback private services, regtest start, fresh wallet and identity, evidence collection and clean shutdown.
2. The kit was aligned in Phase 1 to the real ANT ports 19735, 11009 and 18080 and to the measured dial direction where Operator A dials Operator B. An earlier draft carried stale sample config ports and the wrong dial direction. Both defects were caught by inspection and fixed before packaging.
3. POSIX helper scripts were tested in this environment: 39 checks passed with zero failures in the first suite, covering dry run, real run, existing directory refusal, mainnet refusal, other network refusal, evidence collection, planted secret exclusion and mainnet config refusal. After port and direction alignment the scripts were retested for syntax, dry run, real run, generated config values, existing refusal, mainnet refusal and evidence collection, all with expected exit codes.
4. PowerShell scripts mirror the POSIX behavior and were syntax reviewed only. PowerShell does not exist on this host, so the Windows scripts are untested here and need one real run on the physical PC before reliance.
5. No script deletes anything. No script generates or prints a secret. Evidence output contains public values only.

10. Blockers and exact information needed from Zenas

1. Exact Windows version, build number and architecture of the physical PC from the kit checks. Windows is confirmed, architecture is not assumed.
2. CPU architecture from the kit step commands, plus CPU model, RAM size and free disk space.
3. Network type: home broadband, mobile data, office network or other.
4. Whether router port forwarding is possible, and whether carrier grade NAT applies.
5. Whether a Tailscale or WireGuard overlay is acceptable, with preference, and approval for Operator A to join as client if Tailscale is chosen.
6. Preferred network option and fallback: overlay, direct forwarding, or relay tunnel.
7. Public IP address only if Zenas chooses to share it. It is optional under the overlay path.
8. Hours when the PC will normally be awake with time zone, and whether automatic sleep can be turned off during test windows.
9. Confirmation of the Operator A wallet choice in section 8 item 6.
10. After running the kit: evidence script output, filled identity exchange form, filled network worksheet, ticked evidence checklist, exact version output lines, and any error text in full with the step number.
11. Never send seed words, private keys, macaroons, TLS private keys, cookie contents or wallet passwords.

11. What Phase 1 does not claim

1. Separate physical hosts are not tested yet.
2. Mainnet readiness is not claimed. The mainnet readiness engineering and controlled test plan remain later phases, and mainnet stays refused.
3. Independent security audit has not happened.
4. Production readiness is not claimed.
5. Three operator physical validation needs a third independently controlled machine and remains unproven.
