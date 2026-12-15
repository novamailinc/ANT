# Phase 1 ANT Independent Host Validation Part 2

## 1. Summary

1. Operator A is this agent machine. Operator B is the physical PC of Zenas, operating system still unknown.
2. Repository is novamailinc/ANT at commit 383c689b56e52384df2294b7e944c8cf568f4df7. Local tree is the ant folder in the workspace.
3. Network is regtest only. Mainnet is refused and was not attempted.
4. Verdict on inbound reachability: Operator B cannot reach Operator A inbound. Operator A must dial out to Operator B, or both must join an overlay where Operator B listens and Operator A dials.
5. Recommended primary path: Operator B listens inside a Tailscale overlay, Operator A joins the same overlay as a client only and dials out through a local loopback forwarder.
6. Recommended fallback path: Operator B forwards only the two peer ports on a router with a public address, and Operator A dials out through the egress proxy with the same local forwarder.
7. A dry start on loopback only succeeded. A fresh wallet and a fresh public identity were created, recorded below, and both programs stopped cleanly.
8. Raw evidence is in part2_evidence.log in this same folder.

## 2. Operator A facts

1. Operating system: Ubuntu 24.04.5 LTS, codename Noble Numbat.
2. Kernel: Linux 7.0.0 release 56 generic, build date 7 December 2026.
3. Architecture: x86_64, full virtualization under KVM.
4. CPU: 4 cores visible, AMD EPYC 9D25 126 core processor family, 1 thread per core.
5. Memory: 7.8 GiB total, about 1.9 GiB available at probe time, 1.0 GiB swap.
6. Disk: workspace filesystem 150 GB total, 45 GB used, 104 GB free at probe time.
7. Host name: htch runtime, written here with a space in place of the symbol in the real name.
8. Uptime at probe time: 58 minutes. This machine restarts from time to time, so the live run must tolerate a restart of Operator A and must verify recovery after one.
9. Go: no Go toolchain on the path of this machine. The module file requires Go 1.27.5, and the stamped ANT binary carries Go 1.27.5 build marks. Building from source on Operator A would need a toolchain install first. Running the stamped binary needs no toolchain.
10. Bitcoin Core: version 31.1.0, binary at the bitcoin 31.1 bin folder under aether in the workspace, as given in the task.
11. ANT: version 0.21.99 beta, commit 383c689b56e52384df2294b7e944c8cf568f4df7, binary in the ant_build folder in the workspace.
12. antcli: version 0.21.99 beta, same commit, binary in the same ant_build folder.
13. Checksums of the three binaries are recorded in the evidence log.

## 3. Ports on Operator A

1. No ANT process and no Bitcoin Core process was running before the dry start.
2. The socket listing tool showed no listening sockets in this namespace view. That view is limited, so port freedom was proven by binding, not by listing alone.
3. Port 19735, the ANT peer port, was free on loopback and free on all interfaces in a brief bind test. The test listener was closed at once.
4. Port 11009, the ANT gRPC port, was free on loopback.
5. Port 18080, the ANT REST port, was free on loopback.
6. Port 18444, the Bitcoin Core regtest peer port, was free on loopback.
7. Port 18443, the Bitcoin Core regtest RPC port, was free on loopback.
8. Ports 28332 and 28333, the ZMQ raw block and raw transaction ports, were free on loopback.
9. Ports 28444 and 29735, chosen below as local forwarded ports for the live run, were free on loopback.
10. During the dry start all seven service ports were in use by the fresh instances, as expected. After the clean stop all seven were free again.

## 4. Network position of Operator A

1. Interfaces: loopback, plus one private link with address 198.19.0.2 and a 30 bit mask, plus a private IPv6 address on the same link.
2. Default route goes through 198.19.0.1 on that private link. There is no public interface and no public address on this machine.
3. Outbound web traffic goes through an egress proxy. The public address seen by an outside web service was 104.29.197.139. That address belongs to the egress path, not to this machine, and it must not be given to Operator B as a dial target.
4. Raw outbound TCP is intercepted. A connection attempt to an outside host on port 443, on port 53 and on port 19735 each landed on the egress proxy at 198.19.0.1 port 3128 as the actual peer. Raw ANT protocol bytes and raw Bitcoin Core protocol bytes sent that way would reach the proxy, not Operator B. A CONNECT handshake through the proxy is required.
5. Loopback works normally. A temporary listener on 127.0.0.1 port 19735 accepted a connection and passed data, then closed.
6. Binding on all interfaces works locally, but that proves nothing about reachability from outside, because the only outside facing link is private and proxied.
7. Firewall state could not be read from inside. The packet filter tool reported operation not permitted, and no host firewall tool is installed. No firewall change was attempted.
8. Tailscale on this machine is a built in client only. It makes outgoing TCP connections, accepts none, hosts nothing and routes nothing for other machines. Ordinary networking does not reach the tailnet. Tailnet TCP goes through a proxy port derived from the runtime proxy.
9. Tailscale state at probe time: not connected, and an earlier approval link had expired. Joining again needs approval from Zenas, and the first request to the exact address of Operator B needs its own approval.
10. What cannot be proven from inside: whether some outside mapping forwards inbound traffic to this machine, what the egress public address will be tomorrow, and whether the proxy will accept a CONNECT to the exact address and port of Operator B. Each of those needs a live test with Operator B listening.
11. Plain verdict: there is no address Operator B can dial to reach Operator A, and no listener Operator A can offer to the internet. Design must assume zero inbound reachability for Operator A.

## 5. Two operator regtest design

### 5.1 Shape

1. Each operator runs a fully independent stack: own Bitcoin Core with own data directory, own ANT with own data directory, own wallet, own identity key. No data file is copied between operators. Ever.
2. The two Bitcoin Core instances share one regtest chain through a peer connection. Same genesis, same blocks, independently validated on each machine.
3. The two ANT instances connect directly to each other as peers. No central server, no DNS seed, no gossip seed. Peer discovery is the static peer entry only.
4. Direction of every cross machine connection is Operator A dials Operator B. Once a connection is open, protocol traffic flows both ways on that same connection, so blocks, transactions, channel messages and payments all work in both directions.
5. Private services never cross machines. RPC, ZMQ, gRPC and REST stay on loopback on each machine.

### 5.2 Ports

1. Bitcoin Core peer port 18444 crosses machines. Operator B listens on the overlay address. Operator A dials it through the local forwarder.
2. ANT peer port 19735 crosses machines. Operator B listens on the overlay address. Operator A dials it through the local forwarder.
3. Local forwarded port 28444 on Operator A loopback maps to Operator B port 18444. Bitcoin Core on Operator A dials 127.0.0.1 port 28444.
4. Local forwarded port 29735 on Operator A loopback maps to Operator B port 19735. ANT on Operator A dials 127.0.0.1 port 29735.
5. Bitcoin Core RPC port 18443 stays loopback only on each machine.
6. ZMQ ports 28332 and 28333 stay loopback only on each machine.
7. ANT gRPC port 11009 stays loopback only on each machine.
8. ANT REST port 18080 stays loopback only on each machine. REST may also be switched off entirely if the test plan does not need it.
9. No other port crosses machines. If a step seems to need another port, stop and redesign that step.

### 5.3 Local forwarder on Operator A

1. Reason: ANT and Bitcoin Core speak raw TCP. Operator A egress needs a CONNECT handshake first, through the egress proxy for a public target or through the tailnet proxy port for an overlay target.
2. The forwarder program connect_forwarder.py in the Operator A directory listens on loopback only, accepts a connection, opens a CONNECT tunnel to one fixed target, then pumps bytes both ways.
3. Proxy address and any proxy credential come from the environment at run time. Nothing secret is written to disk.
4. One instance serves the Bitcoin Core peer path and one instance serves the ANT peer path.
5. The forwarder was tested on loopback against a local CONNECT proxy and a local echo server. Data passed both ways and the program stopped cleanly. The test record is in the evidence log.
6. The forwarder is transport plumbing only. It holds no keys, no chain state and no channel state. If it dies, connections drop and reconnect. Nothing is lost.

### 5.4 Mining and confirmation flow

1. One miner at a time, by agreement. Operator A is the primary miner. Operator B mines only when Operator A is down and after checking height and hash, and never while a partition is suspected.
2. Reason: two miners on a split network create competing chains. The longer chain wins on reconnect, and a funding transaction can be reorganized out. One miner keeps the shared chain boring and predictable.
3. Start state: both chains at height 0 with the same genesis hash. The dry start left Operator A exactly there.
4. Step one: connect the Bitcoin Core peers first and confirm both sides report one peer connection.
5. Step two: Operator A mines 110 blocks to a fresh address from the Operator A ANT wallet. Coinbase maturity is 100 blocks, so 110 gives spendable coins with margin.
6. Step three: wait until Operator B reports the same height and the same best block hash as Operator A. Record both values from both machines.
7. Step four: Operator A sends 1 BTC on chain to a fresh address from the Operator B ANT wallet, so Operator B holds its own coins for fees and for a later channel of its own.
8. Step five: Operator A mines 6 blocks. Both operators confirm the funding transaction shows at least 6 confirmations and both wallets show the expected balance.
9. Step six: connect the ANT peers, verify identity as described below, then Operator A opens a channel to Operator B. Suggested first channel size is 0.1 BTC, which is 10000000 sats, well under the non wumbo limit and far under the 100 BTC cap.
10. Step seven: Operator A mines 6 blocks after the funding transaction broadcasts. Both operators wait until the channel shows active on both sides with the same channel point.
11. Step eight: Operator B creates an invoice with the regtest prefix antbcrt, Operator A pays 100000 sats, both record the payment hash and the settled state.
12. Step nine: Operator A creates an invoice, Operator B pays back over the same channel. Liquidity has shifted, so the return payment proves both directions on one channel.
13. Step ten: cooperative close, mine 6 blocks, both confirm the closing transaction and final wallet balances.
14. Fee estimation on regtest has almost no history, so both Bitcoin Core templates set a fallback fee. If a channel open stalls on fee estimation, check that setting first.

### 5.5 Identity exchange and verification

1. Each operator reads the public identity key from the info query on the own machine. Only public values travel: identity key, alias, version, commit and reachable address.
2. Values are exchanged in chat and read back character for character before any peer entry is written.
3. Operator A writes the static peer entry with the exact identity key of Operator B and the local forwarded address. Operator B needs no dial entry for Operator A, because Operator B accepts the inbound peer connection inside the overlay.
4. After connection, each side lists peers and confirms the peer identity key matches the exchanged value exactly.
5. Proof of ownership: each operator signs a fresh agreed phrase with the signmessage command, and the other operator checks it with the verifymessage command against the exchanged identity key. A mismatch stops the run.
6. The same check applies to the Bitcoin Core side by height and hash equality. A peer that shows a different genesis hash is on a different chain and the run stops.

### 5.6 Restart, partition and resync

1. Restart order on each machine: Bitcoin Core first, forwarder second where present, ANT last. Stop order is the reverse.
2. The Bitcoin Core peer entry and the ANT static peer entry are persistent, so reconnect happens on its own after a restart, with backoff. The forwarder must be running before reconnect can succeed on Operator A.
3. After any restart, both operators compare height, best hash, peer list and channel list before any new funding, channel or payment step.
4. Partition behaviour: if the connection drops, both chains keep their last shared state. Mining pauses by agreement. Channel payments pause, because the peer is unreachable. Nothing is forced closed for a short partition.
5. Resync on reconnect: Bitcoin Core syncs headers and blocks from the peer and settles on the longer valid chain. ANT then syncs to the chain through the local Bitcoin Core. Wait for synced to chain true on both sides before resuming.
6. If both sides mined during a partition despite the agreement, expect a reorganization on the shorter side. Record heights and hashes before and after, check whether any funding or closing transaction was reorganized, and do not open new channels until both sides agree on height and hash for at least 6 fresh blocks.
7. Host restart of Operator A is a normal event to test, not an accident. Data under the workspace survives. The recovery test is: restart, start in order, reconnect, compare state, pay again.
8. Never delete a data directory to fix a sync problem during the validation. Copy it aside, record the fault, and decide with evidence.

### 5.7 Firewall rules

1. Operator B overlay interface: allow inbound TCP 18444 and TCP 19735 from the overlay identity or overlay address of Operator A only. Deny both ports from every other source.
2. Operator B public interface: deny inbound 18444, 19735, 18443, 28332, 28333, 11009 and 18080. Under the primary path nothing peer facing is public.
3. Operator B loopback: allow the private ports for local programs only.
4. Operator A: no inbound rule is needed or possible. The forwarder listens on loopback only. ANT and Bitcoin Core peer listeners on Operator A stay bound to loopback in the templates, so nothing on Operator A is offered to any network.
5. Both machines: outbound connections for the peer paths are allowed. No rule may expose RPC, ZMQ, REST or gRPC beyond loopback, under any option, at any time.

## 6. Network options in order

### 6.1 Option one, VPN overlay, recommended primary

1. Operator B installs Tailscale, joins the tailnet of Zenas, and binds the two peer listeners to the overlay address or to all interfaces with firewall rules that only allow the overlay.
2. Operator A joins the same tailnet with the built in client, after approval from Zenas. Operator A accepts nothing inbound and dials out through the tailnet proxy port with the local forwarder.
3. Safety: peer ports exist only inside a private authenticated overlay. Nothing is scanned from the internet. No public address is shared.
4. Practicality: Operator B needs one install and one sign in. Operator A needs one approval and one approval for the first request to the exact address of Operator B. No router change. Works behind home NAT and behind carrier grade NAT.
5. Limits: the overlay is a transport helper, not a central server for ANT. ANT peer traffic is still direct between the two ANT instances in protocol terms, carried inside the overlay tunnel. If strict proof with no third party transport is wanted later, that is a separate phase with a public listener on Operator B.
6. WireGuard by hand is the same shape but harder here: no WireGuard tool is installed on Operator A, UDP egress is unproven, and Operator A cannot accept the handshake inbound. Tailscale fits the limits of this machine. WireGuard stays a variant for Operator B to a relay, not a direct path to Operator A.

### 6.2 Option two, direct public address with port forward, recommended fallback

1. Operator B forwards TCP 18444 and TCP 19735 on the router to the PC, allows both in the PC firewall, and shares the public address.
2. Operator A dials out through the egress proxy with the local forwarder. Direction still works, because Operator A is the dialer.
3. Safety: two peer ports face the whole internet for the duration. Regtest coins have no value and the peer protocols authenticate by identity key and by chain rules, but scanning and junk connections must be expected. Firewall allowlisting by source address is weak here, because Operator A egress uses a shared proxy address that may change.
4. Practicality: no overlay install, but it needs router control, a public address that is not behind carrier grade NAT, and care to remove the forwards after the run.
5. Use this only if the overlay is refused or fails, and only for a bounded test window with logs kept.

### 6.3 Option three, reverse tunnel through a relay

1. Operator B dials out to a relay host and holds a tunnel open. Operator A dials the relay. Peer traffic passes through the relay.
2. Safety: peer ports stay off the public internet if the relay is locked down, but a third machine now sits in the transport path and must be trusted for availability and for metadata.
3. Practicality: needs a relay host that neither operator has named yet, plus tunnel software on Operator B. Most moving parts of all options.
4. This option weakens the no central server story of the phase, even though ANT itself still has no central server. Keep it as a last resort. An onion service on Operator B is a variant of this shape with slower transport and extra software on both sides.

### 6.4 Option four, outbound only from Operator B to Operator A

1. Not possible. Operator A has no public address, no inbound listener path and a client only overlay. There is nothing for Operator B to dial.
2. The workable outbound only direction is the reverse: Operator A dials out, Operator B listens. Options one and two both use that direction.

## 7. Dry start result

1. Fresh directories were created under ant_operator_a_phase2 in the workspace. No existing operator data was read, copied or overwritten.
2. Templates written there: bitcoin.conf, ant.conf, START_STOP_PROCEDURE.md and connect_forwarder.py.
3. Both templates bind every private service to loopback and bind both peer listeners to loopback for the dry start. Regtest is on, mainnet is off, DNS seed and fixed seeds are off, discovery is off.
4. Bitcoin Core started cleanly, reported chain regtest, height 0, genesis hash 0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206, zero peer connections and no warnings.
5. ANT started cleanly, reported version 0.21.99 beta with the expected commit, network regtest, RPC listening on 127.0.0.1 port 11009 and REST proxy on 127.0.0.1 port 18080.
6. A fresh wallet was created on this machine during the start. No seed was exposed, by the regtest only choice recorded in the template. Restart recovery works from the data directory. Seed recovery does not exist for this wallet, and that limit is recorded in the procedure document.
7. Public identity from the real start: 03a0f915e0abaf86f6b5e86a6672b958cf5f95b94958fb7368b322ef4895a2a657, alias operator_a, zero peers, zero channels, block height 0, synced to chain false because a fresh regtest chain at height 0 has no blocks yet. That last point is expected and clears once mining starts.
8. ANT stopped through the stop command with shutdown complete and exit code 0 in the log. Bitcoin Core stopped through its stop command. All seven service ports were free again after the stop.
9. Nothing was left listening. No public listener was opened at any point. The only all interfaces bind was the brief port freedom test in section 3, closed at once.

## 8. Open items before the live run

1. Operating system and architecture of Operator B are still unknown. The Operator B kit must match them.
2. Port alignment: an earlier Operator B draft in the phase record uses peer port 9735, gRPC port 10009 and REST port 8080. This design uses 19735, 11009 and 18080, matching the stamped binary defaults and the task. The Operator B kit must be aligned to 19735, 11009 and 18080 before any live start, or the peer connection will dial a port nobody listens on.
3. Zenas approval is needed to join Operator A to the tailnet again, and again for the first request to the exact address of Operator B.
4. Operator B must confirm overlay install is acceptable, or choose the fallback with router forwards.
5. Wallet choice for Operator A must be confirmed before funding: keep the dry start wallet with no seed recovery, or recreate with a seed backed wallet and a new identity. Either is workable on regtest. The choice must be explicit and recorded.
6. Mining duty, channel size and payment amounts in section 5.4 are a proposal for approval, not yet agreed with Operator B.
7. A live CONNECT test to the real address of Operator B is still required. Loopback tests prove the forwarder logic, not the proxy path to Operator B.

## 9. Files produced

1. This record: part2_operator_a_network.md in the phase1_record folder under ant logs in the workspace.
2. Raw evidence: part2_evidence.log in the same folder.
3. Operator A templates and procedure: the ant_operator_a_phase2 folder in the workspace, holding bitcoin.conf, ant.conf, START_STOP_PROCEDURE.md and connect_forwarder.py, plus the fresh bitcoin and ant data folders and the logs folder.
