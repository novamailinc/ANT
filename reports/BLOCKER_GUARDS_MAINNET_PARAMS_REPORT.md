# ANT Blocker Closure Part 3 Report

## Scope

This report covers code guards, mainnet parameters, invoice encoding, fee paths, public peer exposure, rate limiting and gossip spam protection. No mainnet connection was made. No real funds moved. The local tree has no git metadata, so changed files are listed by path at the end of this report and no commit is claimed.

## Verdict

1. The network guard gap is closed in code. A default build now refuses mainnet, testnet, testnet4, simnet and signet in the daemon and in the command line client. Regtest stays the default when no network flag is given.
2. The future mainnet path is designed and documented below. It is not enabled. A default build cannot start on mainnet even when the operator acknowledgement value is set.
3. The mainnet parameter set is the Bitcoin mainnet parameter set unchanged, because ANT settlement is Bitcoin. The AETHER layer values are the ANT peer port and the antbc invoice prefix. This is now pinned by tests so it cannot drift silently.
4. Fee estimation paths exist for every chain backend, with floors, caps and fallbacks. Live fee market behavior on mainnet is still unproven and stays a blocker until a named fee policy and a small value trial window exist.
5. Public peer exposure is bounded for RPC and REST, which default to localhost. The peer listener defaults to all interfaces on port 19735 by design, so operator firewall guidance stays a blocker for any public deployment.
6. Gossip and onion message rate limits exist with sane defaults and ban scoring for invalid gossip. Sustained public network load is still unproven and stays a blocker.

## Network Guard

The shared guard lives in the aether package. The daemon calls it at the top of config validation, before any directory is created and before any listener or chain backend starts. The command line client calls the same guard in both places that read the network flag, and its default network value changed from mainnet to regtest. That default was a real gap, because the client pointed at mainnet macaroon paths unless the operator remembered to override it.

Exact refusal messages are preserved and extended in the same form. The mainnet message is unchanged from the earlier guard.

```text
ANT is regtest only: mainnet is refused, use --bitcoin.regtest
ANT is regtest only: testnet is refused, use --bitcoin.regtest
ANT is regtest only: testnet4 is refused, use --bitcoin.regtest
ANT is regtest only: simnet is refused, use --bitcoin.regtest
ANT is regtest only: signet is refused, use --bitcoin.regtest
```

Selecting a refused network together with regtest still refuses. An unknown network name still errors as unknown. An empty selection is accepted by the guard only because config validation then applies the regtest default, and the default config already carries regtest parameters.

## Future Mainnet Path, Documented And Not Enabled

Mainnet would need both gates below at the same time. Either gate alone still refuses mainnet. Testnet, testnet4, simnet and signet stay refused even with both gates present, because no operator decision has approved those networks for ANT.

1. A recorded operator authorization that names the amount cap, the operators, the window and the stop conditions, given before any build is made.
2. A separate build made with the explicit build tag shown below, after that authorization exists. Default builds compile the false form of the gate.
3. The exact operator acknowledgement value set in the environment at run time. It is an acknowledgement gate, not a secret and not a substitute for the recorded authorization.
4. A fresh data directory for mainnet, never a regtest directory reused, with seed backup verified before funding.
5. A named fee policy, a peer discovery decision and an independent audit result recorded before the window opens.
6. The same tagged build for the daemon and the command line client, so both enforce the same gate.

```text
go build -tags ant_mainnet_authorized ./cmd/ant
ANT_MAINNET_AUTHORIZATION
```

None of these steps was taken in this part. The acknowledgement value alone was tested in a default build and mainnet was still refused.

## Mainnet Parameters Review

Evidence comes from the chain parameter values the code actually loads, pinned in `aether/chain_params_review_test.go`, plus the bundled Bitcoin Core parameter source in `bitcoin_core/src/kernel/chainparams.cpp`.

1. Genesis. Mainnet genesis hash is `000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f`. Regtest genesis hash is `0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206`. ANT creates no new genesis block. Settlement identity is Bitcoin.
2. Ports. The Bitcoin chain peer port is 8333 on mainnet and 18444 on regtest. The ANT peer port is 19735, the RPC port is 11009 and the REST port is 18080. Chain traffic and ANT peer traffic are separate ports with separate protocols.
3. Address prefixes. Mainnet bech32 part is bc, pubkey address byte is 0x00, script address byte is 0x05 and private key byte is 0x80. Regtest bech32 part is bcrt, pubkey address byte is 111 and script address byte is 196. On chain addresses on a future mainnet build would be ordinary Bitcoin addresses. Operators must never be told they are a distinct AETHER address form.
4. Coin type and keys. Mainnet uses the Bitcoin coin type in the registry. Regtest uses the testnet coin type. A mainnet wallet and a regtest wallet therefore derive different paths from the same seed words, which is one more reason a fresh data directory is required in the future path above.
5. DNS seeds for chain data. The mainnet chain parameters carry Bitcoin DNS seeds, and the bundled Bitcoin Core carries its own Bitcoin seed list. A future mainnet chain backend would join the Bitcoin network for chain data. The ANT guard does not stop a separately started Bitcoin Core from joining mainnet, so operator guidance must cover the chain backend process as well as the ANT process.
6. DNS seeds for ANT peers. The ANT peer seed map holds placeholder names under the invalid top level domain for mainnet, testnet, testnet4 and signet, and regtest queries no name by default. No public ANT peer discovery service exists. Public mainnet peer discovery is therefore an open blocker, not a solved feature.

## Invoice Review

Invoice encoding builds the human readable part as ant plus the network bech32 part, with a special signet form. Mainnet parameters give antbc. Regtest parameters give antbcrt. Decoding refuses any invoice whose prefix is not ant, so old ln style invoices are refused, and it refuses an invoice whose network part does not match the active network. Invoice size is capped before bech32 decoding as a denial of service guard.

Pinned vectors already in the tree prove the antbc form on mainnet parameters, the amount forms and the refusal of an old ln style invoice with the same body. The new parameter tests pin the prefix derivation for antbc and antbcrt. No invoice code changed in this part, because no gap was found. One caution stays open. An antbc invoice is only as safe as the node that issued it, so wallet software must still check amount, expiry and destination before paying, exactly as on regtest.

## Fee Estimation Review

1. Bitcoind backend. Fee estimates come from the backend smart fee call in the configured estimate mode. A zero or missing estimate returns the fallback rate of 25 sat per vbyte instead of a zero fee. The relay floor uses the larger of the backend mempool minimum and the median peer fee filter, capped by the one block estimate so a peer majority cannot force an extreme floor.
2. Btcd backend. The same shape applies, with the backend estimate call, the same 25 sat per vbyte fallback and the same floor logic.
3. Neutrino backend. Mainnet neutrino mode already requires an external fee service URL at startup. That requirement stays correct and must not be relaxed.
4. External fee service. When a fee URL is set it replaces the backend estimator. Responses are cached except on regtest, with bounded update timeouts and connection timeouts. The operator chooses that service, so its trust and availability belong in the fee policy.
5. Static fallback. Before a backend estimator is installed the node carries a static estimator at 50 sat per vbyte with the standard relay floor. It must never be the estimator that prices a real mainnet channel open, so the future fee policy must name which estimator is authoritative and how the operator verifies it at startup.
6. Floors and caps. The fee floor is 253 sat per kiloweight, the absolute floor is 250 sat per kiloweight and the ceiling is 2500000 sat per kiloweight. Anchor commitment fee rate defaults to a cap of 10 sat per vbyte and is clamped in config validation. Sweeper fee rate has its own configured maximum.
7. Channel cap. Wumbo channels are on by default and the channel maximum is 100 BTC, as recorded in earlier parts. A large channel makes fee mistakes expensive in absolute terms, so the first mainnet trial must use a small amount cap well below the channel maximum.

Fee market readiness verdict. The code paths are complete and defensive. Readiness is still blocked on evidence, because regtest fees prove nothing about a live fee market. The blockers are a named fee policy with maximum acceptable rates for open, close and sweep, a decision on the external fee service, and observed behavior during a small value window with a stop rule when estimates disagree.

## Public Peer Exposure Review

1. RPC defaults to localhost on port 11009. REST defaults to localhost on port 18080. Safe authentication is enforced for both, and disabling macaroons is refused on a public interface.
2. The peer listener defaults to all interfaces on port 19735. That is the correct shape for a peer network and the wrong shape for a private two operator test on an untrusted network. Operators must bind it to a private interface or disable listening and dial out only, and a firewall must cover port 19735 before any public window.
3. External address advertisement is opt in through external IP or external host settings, or NAT traversal. Nothing advertises a public address by default. Previously advertised addresses persist until removed through the peers command, which the sample config now states with the correct ANT port.
4. Tor mode binds the peer listener to localhost for hidden service use unless clearnet targets are explicitly allowed.
5. The sample config was stale. It showed old peer, RPC and REST ports and mainnet macaroon paths. It now shows ANT ports, regtest paths and a plain note on each refused network line. This was a safe documentation fix with no behavior change.
6. Remaining exposure blockers are operator guidance for firewall rules on both operator machines, a decision on public advertisement, and a check that no RPC or REST listener is ever bound publicly without macaroons and TLS.

## Rate Limiting And Gossip Spam Review

1. Channel update rate. Each channel and direction may burst 10 updates per minute by default. Excess updates are rate limited per channel.
2. Outbound gossip rate. Global outbound gossip defaults to 1000 times 1024 bytes per second with a burst of 2 times 1000 times 1024 bytes. Per peer outbound gossip defaults to 50 times 1024 bytes per second. Config validation refuses a burst that is not above the rate and a global rate that is not above the per peer rate.
3. Gossip query replies share the global limiter, and filter concurrency defaults to 5, so query spam queues instead of consuming unbounded work.
4. Ban scoring. Invalid gossip raises a peer ban score. The default ban threshold is 100, bans last 48 hours, scores reset after 48 hours and at most 10000 banned peers are stored. Setting the threshold to zero disables banning and must not be used on a public node.
5. Bounded caches. Premature channel updates, future messages and rejected updates all have fixed caps, so memory stays bounded under spam.
6. Onion messages. Ingress defaults to 512 kilobits per second per peer and 5120 kilobits per second globally, each with a bounded burst. Config validation refuses a half configured limiter that would silently disable protection.
7. Announcement maturity. Channel announcements need 6 confirmations by default and config refuses fewer than 3, which raises the cost of announcement spam.

Verdict. Protections exist at every layer reviewed. Public load behavior, ban tuning under real attack and gossip bandwidth cost at scale remain unproven and stay blockers for a public launch, though they do not block a small private trial between known operators with firewall rules in place.

## Remaining Blockers With Evidence

1. Public ANT peer discovery does not exist. Evidence is the placeholder invalid seed names in the peer seed map. Owner decision needed on operating a seed service or staying with known peer dialing.
2. Live fee market behavior is unproven. Evidence is that every fee path above was reviewed in code and tested only on regtest or unit tests. Owner decision needed on fee policy, maximum rates and the external fee service question.
3. Peer listener exposure depends on operator setup. Evidence is the all interfaces default on port 19735. Owner decision needed on bind address and firewall rules for each operator machine.
4. The chain backend process is outside the ANT guard. Evidence is that bundled Bitcoin Core mainnet parameters and seeds are unchanged. Owner guidance must cover backend startup flags, not only ANT flags.
5. Gossip and ban tuning under public load is unproven. Evidence is the default values above with no public network measurement. This blocks public launch, not a private known operator trial.
6. Independent audit and the recorded authorization window are still required before the future mainnet path may be used. Evidence is the guard design above, which keeps both gates off until then.

## Changed Files

1. `aether/network_guard.go` holds the shared guard, the future gate logic and the exact refusal messages.
2. `aether/network_guard_default.go` holds the false build gate for default builds.
3. `aether/network_guard_mainnet.go` holds the true build gate only under the explicit build tag.
4. `aether/network_guard_test.go` proves each refusal, regtest acceptance and the two gate rule.
5. `aether/chain_params_review_test.go` pins mainnet and regtest parameter values as review evidence.
6. `aether/identity.go` clarifies that the mainnet allowed constant is the default posture and names the live gate.
7. `network_guard.go` maps daemon chain flags to the shared guard.
8. `network_guard_test.go` proves daemon refusals, config entry point refusals and the regtest default.
9. `config.go` runs the guard first in config validation and removes the old mainnet only block.
10. `cmd/commands/main.go` defaults the client network to regtest and enforces the shared guard.
11. `cmd/commands/network_guard_test.go` proves client refusals and regtest acceptance.
12. `sample-ant.conf` now shows ANT ports, regtest paths and refused network notes.
13. `reports/BLOCKER_GUARDS_MAINNET_PARAMS_REPORT.md` is this report.

## Tests Run

All commands below ran in the local tree with the workspace Go toolchain. Build temporary files were placed on the main disk after the small temporary filesystem filled during the first root package link. That first attempt failed at link time with a space error and no test ran. The retry with build temporary files on the main disk passed.

1. Aether guard and parameter tests passed, including each refusal, regtest acceptance, the two gate rule and the pinned parameter values.
2. The full aether package test suite passed.
3. Root daemon guard tests passed, including config entry point refusals for mainnet, testnet, testnet4, simnet and signet, plus the regtest default proof.
4. Command line client guard tests passed for each refused network and for regtest.
5. Invoice pinned vector tests passed for the antbc form and the old ln style refusal.
6. Chain fee estimator package tests passed.
7. Discovery ban purge test passed.
8. A tagged build test run passed with the acknowledgement cleared, proving the build tag alone still refuses mainnet. The default build acknowledgement test skipped in that run by design, because it covers the default build.
9. Vet on the aether package passed with no findings.
10. A symbol scan of the report and the new Go files found no hyphen, en dash or em dash in human text outside code syntax. A scan of every changed file found zero occurrences of the forbidden old specification word.

```text
go test ./aether/ -count=1
go test . -run TestValidateNetworkSelection -count=1
go test ./cmd/commands/ -run TestCLINetworkGuard -count=1
go test ./zpay32/ -run TestBOAT11PinnedAntVector -count=1
go test ./lnwallet/chainfee/ -count=1
go test ./discovery/ -run TestPurgeBanEntries -count=1
go test -tags ant_mainnet_authorized ./aether/ -count=1
```

## Closing Note

The guard gap from phase 1 is closed, the parameter set is pinned and understood, and the remaining items are evidence and operator decisions rather than missing code. Mainnet stays refused in every default build until the recorded authorization, the tagged build, the acknowledgement, the fee policy, the peer discovery decision and the audit all exist together.
