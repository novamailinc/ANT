# ANT and AETHER separate hosts runbook

1. Status

1. This is a runbook only. It has not been run on separate hosts.
2. Plain truth: separate hosts have not yet been tested. Every regtest proof so far ran on one host, including the three operator proof in anttest/run_ant_three_operator.py where all three operators shared one machine and localhost ports.
3. This runbook is the plan for the first true separate hosts trial. Nothing in this runbook may be reported as a separate hosts pass until two operators on two distinct hosts complete it and exchange evidence.
4. Scope is regtest only. Mainnet is refused at config load, and this runbook never uses mainnet, never uses real funds, and never connects to the public Lightning Network.
5. No CRYPTOLAB infrastructure is used. No central server, no CRYPTOLAB relay, no CRYPTOLAB seed, and no shared filesystem. The two operators connect directly to each other.
6. The proven one host values carried into this runbook are the peer port 19735, the RPC port 11009 and the REST port 18080. Phase 1 inspection found that the network identifier, peer magic and user agent constants in aether/identity.go are not wired into the peer path. Real peer separation is the Noise prologue value aether. Operators must not treat the unwired constants as protection and must never open RPC or REST ports to the other operator.
7. The continuation environment had one host only. Interconnected network namespaces were probed and were not permitted: named namespace entry, virtual ethernet creation and namespace entry all returned operation not permitted. That probe is recorded in logs/continuation_record/07_namespace_probe.log and is not a separate hosts proof.

2. Roles and hosts

1. Operator A runs on Host A. Operator B runs on Host B. The hosts must be distinct physical machines or distinct virtual machines with distinct public addresses and distinct disks.
2. Each operator runs one Bitcoin Core regtest node and one ANT node on the operator own host. Neither operator runs any part of the other operator stack.
3. Each operator builds or receives the same ANT commit and records the exact commit in evidence. The verified head for the independent host milestone is 141f8d150564f72987ebf2b9591f3286dafc040a, verified live on GitHub in Phase 1 on 2026 12 14. Both operators must use that exact commit and record it before starting. If a newer head is adopted, both operators must move together and record the change before starting.
4. Each operator records the Bitcoin Core version, the ANT version output, the operating system, the public address of the host, and the clock offset of the host against a trusted time source. The one host trial host clock was about 1.44 seconds behind and could not be fixed from inside that environment, so clock state must be recorded rather than assumed.
5. Each operator generates a unique Bitcoin Core RPC password on the operator own host. The password is never shared with the other operator, never reused from the one host script value, and never written into evidence.
6. The no seed backup setting shown in the config below matches the proven one host script. It is acceptable only because this trial is regtest with worthless coins. It proves nothing about seed custody, and it must never be carried into any real funds setting.

3. Ports and firewall

1. ANT peer port 19735 on each host accepts TCP only from the other operator public address.
2. Bitcoin Core peer port 18444 on each host accepts TCP only from the other operator public address. This link keeps both regtest chains identical without any central server.
3. Bitcoin Core RPC port 18443 binds to 127.0.0.1 only and is never opened in the firewall.
4. ANT RPC port 11009 binds to 127.0.0.1 only and is never opened in the firewall.
5. ANT REST port 18080 binds to 127.0.0.1 only and is never opened in the firewall.
6. Bitcoin Core ZMQ ports 28332 and 28333 bind to 127.0.0.1 only and are never opened in the firewall.
7. Phase 1 measured the Operator A host and found no inbound path. Operator A cannot accept connections from Operator B. Every cross machine connection is therefore dialed by Operator A to Operator B, and traffic then flows both ways on those connections. Operator B listens inside a VPN overlay as the primary path, or forwards TCP 19735 and TCP 18444 on a router for a bounded test window as the fallback. Operator B never dials Operator A. If Operator B also cannot accept inbound connections and no overlay is acceptable, stop and record the trial as blocked pending a relay decision by Zenas. Do not substitute a CRYPTOLAB relay without that decision.
8. Firewall commands for Operator A, with the Operator B public address substituted, are:

```
sudo ufw default deny incoming
sudo ufw allow from HOST_B_PUBLIC_IP to any port 19735 proto tcp
sudo ufw allow from HOST_B_PUBLIC_IP to any port 18444 proto tcp
sudo ufw allow OpenSSH
sudo ufw enable
sudo ufw status verbose
```

9. Firewall commands for Operator B, with the Operator A public address substituted, are:

```
sudo ufw default deny incoming
sudo ufw allow from HOST_A_PUBLIC_IP to any port 19735 proto tcp
sudo ufw allow from HOST_A_PUBLIC_IP to any port 18444 proto tcp
sudo ufw allow OpenSSH
sudo ufw enable
sudo ufw status verbose
```

10. Each operator saves the firewall status output into evidence, confirms the firewall status reads active, and confirms that ports 11009, 18080, 18443, 28332 and 28333 show no public allow rule. The SSH allow rule comes before enabling so a remote operator is not locked out. On the Operator B physical PC, use the operating system firewall for the chosen network option and allow only ports 19735 and 18444, restricted to the overlay where the overlay option is chosen.

4. Bitcoin Core config

1. Operator A writes this file as bitcoin.conf inside the Operator A Bitcoin Core data directory. The RPC password value is the unique Operator A secret.

```
regtest=1
server=1
listen=1
discover=0
dnsseed=0
txindex=1
fallbackfee=0.00001
rpcuser=ant
rpcpassword=OPERATOR_A_UNIQUE_SECRET
[regtest]
rpcbind=127.0.0.1
rpcallowip=127.0.0.1
rpcport=18443
port=18444
zmqpubrawblock=tcp://127.0.0.1:28332
zmqpubrawtx=tcp://127.0.0.1:28333
```

2. Operator B writes this file as bitcoin.conf inside the Operator B Bitcoin Core data directory. The only structural difference is the addnode line pointing at Host A, plus the unique Operator B secret.

```
regtest=1
server=1
listen=1
discover=0
dnsseed=0
txindex=1
fallbackfee=0.00001
rpcuser=ant
rpcpassword=OPERATOR_B_UNIQUE_SECRET
[regtest]
rpcbind=127.0.0.1
rpcallowip=127.0.0.1
rpcport=18443
port=18444
zmqpubrawblock=tcp://127.0.0.1:28332
zmqpubrawtx=tcp://127.0.0.1:28333
addnode=HOST_A_PUBLIC_IP:18444
```

3. DNS seed stays off. The BOAT 10 seed values in code are placeholders in the invalid top level domain and cannot resolve, and this trial must not depend on them.
4. Each operator restricts the config file to owner read and write only, using the command shown in the startup section below.

5. ANT config

1. Operator A writes this file as ant.conf inside the Operator A ANT data directory. The RPC password value must match the Operator A Bitcoin Core password exactly.

```
[Application Options]
alias=operator_a
listen=0.0.0.0:19735
rpclisten=127.0.0.1:11009
restlisten=127.0.0.1:18080
externalip=HOST_A_PUBLIC_IP:19735
debuglevel=debug
noseedbackup=true

[Bitcoin]
bitcoin.active=true
bitcoin.regtest=true
bitcoin.node=bitcoind

[Bitcoind]
bitcoind.rpchost=127.0.0.1:18443
bitcoind.rpcuser=ant
bitcoind.rpcpass=OPERATOR_A_UNIQUE_SECRET
bitcoind.zmqpubrawblock=tcp://127.0.0.1:28332
bitcoind.zmqpubrawtx=tcp://127.0.0.1:28333
```

2. Operator B writes this file as ant.conf inside the Operator B ANT data directory, with the Operator B public address, alias and secret substituted.

```
[Application Options]
alias=operator_b
listen=0.0.0.0:19735
rpclisten=127.0.0.1:11009
restlisten=127.0.0.1:18080
externalip=HOST_B_PUBLIC_IP:19735
debuglevel=debug
noseedbackup=true

[Bitcoin]
bitcoin.active=true
bitcoin.regtest=true
bitcoin.node=bitcoind

[Bitcoind]
bitcoind.rpchost=127.0.0.1:18443
bitcoind.rpcuser=ant
bitcoind.rpcpass=OPERATOR_B_UNIQUE_SECRET
bitcoind.zmqpubrawblock=tcp://127.0.0.1:28332
bitcoind.zmqpubrawtx=tcp://127.0.0.1:28333
```

3. Regtest is also the config default when no network flag is given, and mainnet is refused at config load. The explicit regtest line stays in the config anyway so the trial intent is visible in evidence.
4. No mainnet line, no testnet line, no simnet line and no signet line may appear in either config. The config guard refuses mainnet only, so operator discipline plus the chain guard in section 6 carry the rest.

6. Startup and chain guard

1. Each operator creates fresh data directories for this trial. Old one host data directories must not be copied across, because copied state would weaken the separate hosts claim.
2. Operator A startup commands are:

```
mkdir -p $HOME/ant_trial/bitcoind $HOME/ant_trial/ant $HOME/ant_trial/evidence
chmod 600 $HOME/ant_trial/bitcoind/bitcoin.conf $HOME/ant_trial/ant/ant.conf
$HOME/bitcoin/bin/bitcoind -datadir=$HOME/ant_trial/bitcoind -daemon
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind getblockchaininfo
```

3. Operator B runs the same four commands on Host B with the Operator B config files in place.
4. Chain guard: each operator runs the getblockchaininfo command with no chain selection flag, exactly as shown, so the answer reports the chain the running daemon actually serves. The chain value must read regtest on both hosts. If either host reports any other chain value, both operators stop at once and record the failure. This guard is copied from the proven one host script.
5. Each operator confirms the Bitcoin Core peer link before any mining. Operator B must show one peer at the Host A address on port 18444, and Operator A must show one peer at the Host B address.

```
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind getpeerinfo
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind getblockcount
```

6. Operator A creates the miner wallet and mines the first 101 blocks in batches of 10, because generating 150 blocks in one call timed out in the integration suite and the batch fix is recorded in reports/ANT_Four_Task_Report.md.

```
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET createwallet miner
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET getnewaddress miner
```

7. Operator A saves the returned miner address as MINER_ADDRESS_A, then mines in batches and waits for Operator B to reach the same block height and the same best block hash.

```
for n in 10 10 10 10 10 10 10 10 10 10 1; do $HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET generatetoaddress $n MINER_ADDRESS_A; done
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind getblockchaininfo
```

8. Pass condition for this section: both hosts report chain regtest, equal block height, and equal best block hash, with the values saved into evidence on both sides.

7. ANT startup and identity exchange

1. Each operator starts ANT on the operator own host after the chain guard passes.

```
$HOME/ant_build/ant --antdir=$HOME/ant_trial/ant
```

2. Each operator reads the node identity from the local RPC port only.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 getinfo
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 version
```

3. Identity exchange: Operator A sends the Operator A identity pubkey and the Host A public address to Operator B over a channel outside ANT, and Operator B sends the Operator B identity pubkey and the Host B public address to Operator A the same way. Each operator reads the received pubkey back to the sender in full, or compares a hash of it, before connecting. A pubkey accepted without this check proves nothing about which host was reached.
4. Each operator records in evidence the own identity pubkey, the peer identity pubkey as received, the peer public address, the getinfo output, and the version output.
5. Each operator waits until getinfo reports synced to chain as true and block height equal to the Bitcoin Core height on the same host. If sync never completes, stop and save both ANT logs and both Bitcoin Core logs as failure evidence.
6. Operator A connects to Operator B using the exchanged identity. Operator B then confirms the peer count in getinfo, and Operator A does the same.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 connect OPERATOR_B_IDENTITY_PUBKEY@HOST_B_PUBLIC_IP:19735
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 getinfo
```

7. Pass condition for this section: each side shows one peer, the peer identity on each side equals the exchanged identity for that side, and both nodes report synced to chain. A connection to any other identity is a failure, not a pass with a note.

8. Funding

1. Each operator creates a fresh ANT wallet address on the operator own host and sends that address to the other operator over the outside channel. Operator A is the regtest miner, so Operator A funds both ANT wallets from the miner wallet, exactly as the one host script funded operators A and B.
2. Address command on each host:

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 newaddress p2wkh
```

3. Operator A sends 30 BTC to the Operator A ANT address and 15 BTC to the Operator B ANT address, then mines 6 blocks in one batch and both operators wait for equal height and equal best block hash again.

```
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET sendtoaddress OPERATOR_A_ANT_ADDRESS 30
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET sendtoaddress OPERATOR_B_ANT_ADDRESS 15
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET generatetoaddress 6 MINER_ADDRESS_A
```

4. Each operator checks the wallet balance on the operator own host and saves the output plus both funding transaction identifiers into evidence.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 walletbalance
```

5. Pass condition for this section: Operator A wallet shows at least 30 BTC confirmed, Operator B wallet shows at least 15 BTC confirmed, and both chains still agree on height and best block hash.

9. Channel open

1. Operator A opens a 20 BTC channel to Operator B. The amount is 2000000000 sats, above the old 10 BTC cap and below the AETHER 100 BTC cap, matching the proven one host channel size.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 openchannel --node_key=OPERATOR_B_IDENTITY_PUBKEY --local_amt=2000000000 --sat_per_vbyte=2
```

2. Operator A records the funding transaction identifier from the output. Both operators wait for the funding transaction to appear on both Bitcoin Core nodes, then Operator A mines 6 blocks, because large channels use 6 confirmations under the confscale safety rule recorded in the BOAT specification.

```
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind -regtest -rpcuser=ant -rpcpassword=OPERATOR_A_UNIQUE_SECRET generatetoaddress 6 MINER_ADDRESS_A
```

3. Each operator lists channels until the channel shows active on both sides, and saves the full output.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 listchannels
```

4. Negative cap check, run once by Operator A after the good channel is active: an attempt to open a 101 BTC channel must be refused with the cap error recorded in the BOAT specification. The attempt must fail and must not create a pending channel. Save the exact error text into evidence. If the attempt succeeds, the trial fails and both operators stop.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 openchannel --node_key=OPERATOR_B_IDENTITY_PUBKEY --local_amt=10100000000 --sat_per_vbyte=2
```

5. Pass condition for this section: one active 20 BTC channel visible on both hosts with matching channel point, local balance on Operator A near 20 BTC before payments, remote balance matching on Operator B, and the 101 BTC attempt refused.

10. Payments

1. Payment one: Operator B creates a fresh invoice for 500000000 sats, which is 5 BTC, and sends the payment request to Operator A over the outside channel. Operator A checks that the payment request begins with antbcrt before paying. Any other prefix is a failure and must not be paid.
2. Invoice command on Host B:

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 addinvoice --amt=500000000
```

3. Payment command on Host A, with the exact payment request substituted:

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 payinvoice --pay_req=PAYMENT_REQUEST_FROM_B --fee_limit=100000 --timeout=90s --force --json
```

4. Payment two: Operator A creates a fresh invoice for 100000000 sats, which is 1 BTC, and Operator B pays it the same way after checking the antbcrt prefix. This direction works because payment one moved balance to Operator B.
5. A failed payment attempt burns that invoice hash, so every retry uses a fresh invoice. This rule is copied from the proven one host script. Record every attempt, including failures, with the reason shown.
6. Each operator lists invoices and channels after both payments and saves the outputs. Settled invoice count must be at least one on each side, and channel balances must show Operator A down 4 BTC net and Operator B up 4 BTC net, allowing only for channel reserve and fee dust that each operator names in evidence.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 listinvoices
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 listchannels
```

7. Routing limit stated plainly: two operators prove a direct channel payment in both directions. They do not prove multi hop routing, gossip route finding across separate hosts, relay fees, or routing under load. The three operator one host proof covered a two hop route on one machine only. A separate hosts routing claim needs a third host and a later runbook revision.

11. Recovery

1. Before shutdown, each operator saves getinfo, listchannels, listinvoices and walletbalance outputs with a UTC timestamp. These are the before values.
2. Operator B stops ANT first, then Operator A stops ANT, then each operator stops Bitcoin Core on the operator own host.

```
$HOME/ant_build/antcli --antdir=$HOME/ant_trial/ant --network=regtest --rpcserver=127.0.0.1:11009 stop
$HOME/bitcoin/bin/bitcoin-cli -datadir=$HOME/ant_trial/bitcoind stop
```

3. Both operators wait at least 60 seconds with everything stopped. Host reboot during this window is a stronger variant and may be recorded as such, but a plain process restart is the required minimum for this runbook.
4. Each operator restarts Bitcoin Core, reruns the chain guard with no chain selection flag, confirms chain regtest and equal height and best block hash across hosts, then restarts ANT and waits for synced to chain.
5. Operator A reconnects to Operator B with the same exchanged identity if the peer link does not return on its own, and records whether manual reconnect was needed.
6. Each operator saves getinfo, listchannels, listinvoices and walletbalance outputs again as the after values.
7. Pass condition for this section: identity pubkeys unchanged, channel still active with balances equal to the before values, settled invoices still present on both sides, and no balance change across the restart. Any balance change is a failure and both operators preserve full logs before touching anything else.
8. Recovery limit stated plainly: this section proves clean restart recovery only. It does not prove seed restore, channel backup restore, disk loss recovery, revoked state handling, or watchtower behaviour across separate hosts. Those belong in the audit checklist.

12. Evidence pack

1. Each operator assembles an evidence folder on the operator own host containing the items in this section, then the operators exchange copies and each operator verifies the other operator pack against the operator own records.
2. Host facts: public address, operating system, clock offset reading, firewall status output, and a statement that the host is distinct from the other host with no shared disk.
3. Version facts: ANT version output, Bitcoin Core version output, and the exact ANT commit both operators used.
4. Config facts: bitcoin.conf and ant.conf with every secret value replaced by the word REDACTED before exchange. The redaction must be visible, and the unredacted files never leave the operator host.
5. Chain facts: getblockchaininfo outputs from startup, after mining, after funding, after channel confirmation, and after restart, showing chain regtest, height and best block hash each time.
6. Identity facts: own identity pubkey, peer identity pubkey as exchanged, getinfo outputs before and after restart.
7. Money facts: funding transaction identifiers, channel funding transaction identifier, the refused 101 BTC error text, both payment requests, both payment results, listchannels and listinvoices outputs before and after restart.
8. Log facts: full ANT log and full Bitcoin Core log from each host for the whole trial window.
9. Each operator computes a hash list over the evidence folder and sends the hash list to the other operator over the outside channel before sending the folder itself, so later edits are detectable.

```
cd $HOME/ant_trial/evidence && sha256sum * > SHA256SUMS.txt && cat SHA256SUMS.txt
```

10. Trial verdict rule: the trial passes only if every pass condition in sections 6, 7, 8, 9, 10 and 11 holds on both hosts and both evidence packs agree on heights, hashes, identities, channel point and balances. One side reporting success while the other side records differ is a failure to investigate, not a pass.
11. The verdict, pass or fail, is written with the date in UTC, both operator names, both host public addresses, and the exact commit. The words separate hosts may be used in a success claim only after this verdict exists.

13. Known gaps this runbook does not close

1. Separate hosts remain unproven until this runbook is executed. This runbook alone changes nothing.
2. Multi hop routing and gossip across separate hosts remain unproven. Two operators cannot prove them.
3. Relay fees and routing under load now have a one host regtest proof in the continuation record. Separate hosts relay behavior remains unproven.
4. DNS bootstrap on regtest is now explicit seed only, with no default name queried. A public seed service remains unproven and no seed is operated.
5. Seed custody, channel backup restore and disk loss recovery remain unproven, and the no seed backup setting in this runbook must never reach real funds.
6. Host clock error remains a recorded risk. The one host environment clock was about 1.44 seconds behind with no fix available from inside.
7. An independent audit has not happened. This runbook is operator evidence, not an audit.
8. Mainnet stays refused. Nothing in this runbook authorises mainnet, real funds, or connection to the public Lightning Network.
