# ANT Deep Audit Inventory

1 Method
1 Scan date Dec 11 2026, before any rename change in this audit. Tool: Python scan of every file under ~/workspace/ant, 5759 files scanned, 1854 files with at least one hit. Patterns counted as plain occurrences, with word boundaries for LND, lnd and ANT. Binary files were read and decoded with errors ignored, so counts include a small number of binary string hits. bitcoin_core is Bitcoin Core source and is counted separately below, because it legitimately contains Bitcoin references and its own release history.
2 Baseline claimed Dec 11 2026, excluding bitcoin_core: Lightning Network 22, Bitcoin Lightning 2, Lightning 3012, lightning 1584, LND 231, lnd 1158, lncli 658, github.com/lightningnetwork 162, AETHER 360, ANT 313, github.com/novamailinc/ant 6778. Fresh scan below does not match those numbers exactly, because the method differs: this scan includes logs, reports and the tree list file, and counts binary string hits. The cleaned comparison, excluding logs, reports and the tree list, is given in section 3, and it is much closer. Do not treat the Dec 11 numbers as wrong; treat the method as different.
3 Totals before this audit
1 Including bitcoin_core, all 5759 files: Lightning Network 31, Bitcoin Lightning 5, Lightning 3042, lightning 1595, LND 198, lnd 1172, lncli 664, github.com/lightningnetwork 165, AETHER 441, ANT 361, github.com/novamailinc/ant 6780.
2 Excluding bitcoin_core: Lightning Network 28, Bitcoin Lightning 5, Lightning 3038, lightning 1595, LND 198, lnd 1172, lncli 664, github.com/lightningnetwork 165, AETHER 430, ANT 357, github.com/novamailinc/ant 6780.
3 Excluding bitcoin_core, logs, reports and ANT_FULL_TREE_LIST.txt, the clean code and docs total: Lightning Network 14, Bitcoin Lightning 0, Lightning 2988, lightning 1561, LND 168, lnd 1127, lncli 650, github.com/lightningnetwork 148, AETHER 340, ANT 266, github.com/novamailinc/ant 6769.
4 bitcoin_core alone: Lightning Network 3, Bitcoin Lightning 0, Lightning 4, lightning 0, LND 0, lnd 0, lncli 0, github.com/lightningnetwork 0, AETHER 11, ANT 4, github.com/novamailinc/ant 0. Two of the 3 Lightning Network hits are in our own bitcoin_core/README_AETHER.md, one of them fixed in this audit to AETHER node, and one is in Bitcoin Core release notes history, left alone.
4 Where the Lightning Network hits were, before
1 lnrpc/lightning.pb.go 2, generated protobuf comments, descriptor must not be hand edited.
2 channeldb/migration/lnwire21/message.go 1 and msat.go 1, copyright and history, left alone.
3 funding/manager.go 2, comparison with the public Lightning Network, kept as a comparison and restored to the correct wording after the rename passes mangled it to public AETHER NETWORK.
4 README.md 2, fork notice attribution, kept on purpose, plus the prohibition sentence.
5 aether/identity.go 1, aether/identity_test.go 1, aether/limits_test.go 1, the prohibition and the refusal list and the old limit comparison, kept on purpose.
6 lnrpc/invoicesrpc/invoices.pb.go 1, lnrpc/routerrpc/router.pb.go 1, lnrpc/lightning.pb.go 2 more in invoice comments, generated, comments only.
7 reports and logs hold the rest, 13 in reports and 1 in logs, as historical records of earlier counts. Reports are history and are not rewritten, except the new reports written by this audit.
5 Where the bulk sits, before, per folder
1 .gemini: ANT_word 1
1 .github: Lightning 2, lightning 28, LND 6, lnd 44, lncli 4, github.com/lightningnetwork 9, github.com/novamailinc/ant 5
1 .gitignore: lnd 5, lncli 5
1 .golangci.yml: lightning 3, lnd 2, github.com/lightningnetwork 2
1 ANT_FULL_TREE_LIST.txt: lightning 7, lnd 3, lncli 5, AETHER 1
1 Dockerfile: github.com/novamailinc/ant 5
1 LICENSE: Lightning Network 1, Lightning 2
1 Makefile: github.com/novamailinc/ant 1
1 README.md: Lightning Network 2, Lightning 3, lightning 3, LND 3, lnd 1, github.com/lightningnetwork 1, AETHER 15, ANT_word 5, github.com/novamailinc/ant 10
1 SECURITY.md: AETHER 1
1 accessman.go: github.com/novamailinc/ant 2
1 accessman_test.go: github.com/novamailinc/ant 1
1 actor: github.com/novamailinc/ant 37
1 aether: Lightning Network 3, Lightning 9, LND 13, AETHER 58, ANT_word 11, github.com/novamailinc/ant 3
1 aether_docs: LND 3, AETHER 31, ANT_word 2
1 aezeed: github.com/novamailinc/ant 3
1 aliasmgr: LND 1, github.com/novamailinc/ant 6
1 amp: github.com/novamailinc/ant 9
1 ant.go: Lightning 1, LND 2, lnd 8, AETHER 1, github.com/novamailinc/ant 20
1 anttest: Lightning 4, AETHER 2, ANT_word 35
1 autopilot: lnd 2, AETHER 5, github.com/novamailinc/ant 23
1 batch: github.com/novamailinc/ant 7
1 bitcoin_core: Lightning Network 3, Lightning 4, AETHER 11, ANT_word 4
1 blockcache: lightning 5, github.com/novamailinc/ant 2
1 bolt12: Lightning 2, lightning 6, AETHER 3, github.com/novamailinc/ant 43
1 bolt12handler: lightning 20, lnd 1, github.com/lightningnetwork 10, github.com/novamailinc/ant 107
1 brontide: lightning 5, lnd 1, AETHER 1, github.com/novamailinc/ant 12
1 buffer: AETHER 1, github.com/novamailinc/ant 3
1 build: LND 1, lnd 1, AETHER 1, github.com/novamailinc/ant 1
1 cert: lnd 5, github.com/novamailinc/ant 2
1 chainio: lnd 3, github.com/novamailinc/ant 9
1 chainntnfs: lightning 9, LND 1, github.com/novamailinc/ant 60
1 chainparams: lnd 4, github.com/novamailinc/ant 5
1 chainreg: Lightning 5, lightning 10, lnd 5, github.com/novamailinc/ant 23
1 chanacceptor: github.com/novamailinc/ant 17
1 chanbackup: github.com/novamailinc/ant 33
1 chanfitness: github.com/novamailinc/ant 24
1 channel_notifier.go: github.com/novamailinc/ant 4
1 channeldb: Lightning Network 2, Lightning 56, lightning 8, LND 1, lnd 10, github.com/lightningnetwork 1, AETHER 2, github.com/novamailinc/ant 361
1 channelnotifier: github.com/novamailinc/ant 4
1 chanrestore.go: lnd 2, github.com/novamailinc/ant 7
1 chanstate: lnd 1, AETHER 1, github.com/novamailinc/ant 75
1 clock: LND 1, github.com/novamailinc/ant 1
1 cluster: LND 1, github.com/novamailinc/ant 4
1 cmd: Lightning 15, lightning 12, LND 7, lnd 73, AETHER 5, github.com/novamailinc/ant 78
1 config.go: lightning 2, LND 1, lnd 13, AETHER 5, github.com/novamailinc/ant 23
1 config_builder.go: lightning 4, lnd 15, github.com/novamailinc/ant 36
1 config_native_sql_test.go: github.com/novamailinc/ant 2
1 config_onion_ratelimit_test.go: github.com/novamailinc/ant 2
1 config_prod.go: github.com/novamailinc/ant 2
1 config_test.go: lnd 1, github.com/novamailinc/ant 7
1 config_test_native_sql.go: github.com/novamailinc/ant 2
1 contractcourt: Lightning 16, lightning 5, LND 2, lnd 4, github.com/lightningnetwork 1, github.com/novamailinc/ant 288
1 contrib: lncli 9, AETHER 1
1 dev.Dockerfile: lightning 1, github.com/novamailinc/ant 2
1 discovery: lightning 26, LND 1, lnd 1, github.com/lightningnetwork 1, AETHER 6, github.com/novamailinc/ant 108
1 docker: lightning 3, lnd 22, AETHER 4
1 docs: lightning 15, AETHER 88, ANT_word 198, github.com/novamailinc/ant 1471
1 feature: LND 2, lnd 1, github.com/novamailinc/ant 7
1 final_htlc_source_test.go: github.com/novamailinc/ant 5
1 fn: AETHER 2, github.com/novamailinc/ant 1
1 funding: Lightning Network 2, Lightning 10, lightning 3, lnd 4, AETHER 10, ANT_word 1, github.com/novamailinc/ant 72
1 go.mod: lightning 15, lnd 7, github.com/lightningnetwork 8, github.com/novamailinc/ant 24
1 go.sum: lightning 28, lnd 14, github.com/lightningnetwork 16
1 graph: Lightning 57, lightning 10, LND 7, lnd 9, AETHER 4, github.com/novamailinc/ant 188
1 healthcheck: lnd 2, github.com/novamailinc/ant 10
1 htlcswitch: Lightning 59, lightning 35, lnd 3, github.com/lightningnetwork 14, AETHER 1, github.com/novamailinc/ant 258
1 input: lightning 2, lnd 1, AETHER 2, github.com/novamailinc/ant 32
1 intercepted_forward.go: github.com/novamailinc/ant 4
1 invoices: LND 1, AETHER 1, github.com/novamailinc/ant 134
1 itest: Lightning 35, lightning 17, LND 20, lnd 58, github.com/lightningnetwork 7, github.com/novamailinc/ant 558
1 keychain: Lightning 13, lightning 8, lnd 1, AETHER 6
1 kvdb: LND 2, lnd 3, github.com/novamailinc/ant 32
1 labels: lnd 3, github.com/novamailinc/ant 1
1 lncfg: lightning 7, LND 3, lnd 37, github.com/novamailinc/ant 35
1 lnencrypt: github.com/novamailinc/ant 2
1 lnmock: github.com/novamailinc/ant 2
1 lnpeer: lightning 1, github.com/novamailinc/ant 4
1 lnrpc: Lightning Network 4, Lightning 2144, lightning 1062, LND 38, lnd 329, lncli 598, github.com/lightningnetwork 40, AETHER 16, github.com/novamailinc/ant 295
1 lntest: Lightning 28, lightning 16, LND 6, lnd 44, AETHER 2, github.com/novamailinc/ant 124
1 lntypes: lightning 2
1 lnutils: github.com/novamailinc/ant 2
1 lnwallet: Lightning 344, lightning 19, LND 1, lnd 41, github.com/lightningnetwork 1, AETHER 21, github.com/novamailinc/ant 417
1 lnwire: Lightning 2, lightning 8, LND 5, lnd 4, github.com/lightningnetwork 1, AETHER 14, github.com/novamailinc/ant 95
1 log.go: lightning 3, lnd 6, github.com/lightningnetwork 1, github.com/novamailinc/ant 58
1 log_test.go: github.com/novamailinc/ant 2
1 logs: Lightning Network 1, Bitcoin Lightning 1, Lightning 3, lightning 10, LND 2, lnd 16, lncli 1, github.com/lightningnetwork 9, AETHER 20, ANT_word 18, github.com/novamailinc/ant 5
1 macaroons: Lightning 1, lnd 12, AETHER 1, github.com/novamailinc/ant 7
1 make: Lightning 1, lightning 1, lnd 5
1 mobile: lightning 19, lnd 11, github.com/lightningnetwork 1, ANT_word 3, github.com/novamailinc/ant 6
1 monitoring: lnd 2, github.com/novamailinc/ant 3
1 msgmux: github.com/novamailinc/ant 4
1 multimutex: github.com/novamailinc/ant 1
1 netann: lightning 3, lnd 2, AETHER 1, github.com/novamailinc/ant 50
1 offer_decode_test.go: github.com/novamailinc/ant 3
1 offers: github.com/novamailinc/ant 18
1 onionmessage: lightning 17, github.com/lightningnetwork 8, github.com/novamailinc/ant 48
1 payments: lightning 8, LND 7, lnd 7, github.com/lightningnetwork 2, AETHER 8, github.com/novamailinc/ant 134
1 peer: Lightning 43, lightning 1, lnd 4, AETHER 2, github.com/novamailinc/ant 132
1 peernotifier: github.com/novamailinc/ant 2
1 pilot.go: lnd 1, github.com/novamailinc/ant 7
1 pool: github.com/novamailinc/ant 9
1 protofsm: github.com/novamailinc/ant 16
1 queue: github.com/novamailinc/ant 11
1 record: github.com/novamailinc/ant 11
1 reports: Lightning Network 13, Bitcoin Lightning 4, Lightning 47, lightning 17, LND 28, lnd 26, lncli 8, github.com/lightningnetwork 8, AETHER 69, ANT_word 73, github.com/novamailinc/ant 6
1 reputation: github.com/novamailinc/ant 14
1 routing: Lightning 38, lightning 33, LND 8, lnd 8, github.com/lightningnetwork 12, AETHER 6, github.com/novamailinc/ant 272
1 rpcperms: Lightning 1, LND 2, lnd 16, github.com/novamailinc/ant 8
1 rpcserver.go: Lightning 86, lightning 1, LND 2, lnd 18, AETHER 1, github.com/novamailinc/ant 52
1 rpcserver_offer_size_test.go: github.com/novamailinc/ant 2
1 rpcserver_offer_test.go: github.com/novamailinc/ant 4
1 rpcserver_test.go: Lightning 2, lnd 2, github.com/novamailinc/ant 15
1 sample-lnd.conf: Lightning 1, lightning 15, LND 8, lnd 101, lncli 6
1 scripts: Lightning 3, lightning 36, lnd 102, lncli 28, github.com/lightningnetwork 4, AETHER 1, ANT_word 7, github.com/novamailinc/ant 2
1 server.go: lightning 2, LND 1, lnd 7, github.com/lightningnetwork 1, AETHER 3, github.com/novamailinc/ant 68
1 server_closed_chan_test.go: github.com/novamailinc/ant 2
1 server_test.go: github.com/novamailinc/ant 16
1 shachain: lightning 4, github.com/lightningnetwork 2, AETHER 1
1 signal: LND 4, lnd 6, AETHER 1
1 sqldb: lightning 4, LND 1, lnd 1, ANT_word 3, github.com/novamailinc/ant 17
1 subrpcserver_config.go: LND 1, lnd 2, AETHER 1, github.com/novamailinc/ant 28
1 subscribe: github.com/novamailinc/ant 2
1 sweep: lightning 1, LND 1, github.com/novamailinc/ant 110
1 sweeper_wallet.go: Lightning 5, github.com/novamailinc/ant 1
1 ticker: github.com/novamailinc/ant 2
1 tls_manager.go: LND 1, lnd 4, github.com/novamailinc/ant 5
1 tls_manager_test.go: lightning 1, lnd 1, github.com/novamailinc/ant 5
1 tlv: github.com/novamailinc/ant 11
1 tools: lightning 1, lnd 1, github.com/lightningnetwork 1, github.com/novamailinc/ant 4
1 tor: LND 1, lnd 6, github.com/novamailinc/ant 2
1 types.go: github.com/novamailinc/ant 1
1 walletunlocker: lnd 15, github.com/novamailinc/ant 21
1 watchtower: lightning 3, github.com/novamailinc/ant 299
1 witness_beacon.go: github.com/novamailinc/ant 9
1 witness_beacon_test.go: github.com/novamailinc/ant 7
1 zpay32: lightning 10, LND 2, lnd 2, github.com/lightningnetwork 4, AETHER 4, github.com/novamailinc/ant 16

6 After counts, same scan script, clean scope excluding bitcoin_core, logs, reports and ANT_FULL_TREE_LIST.txt
1 Lightning Network 18, was 14. Bitcoin Lightning 0, was 0. Lightning 911, was 2988. lightning 1382, was 1561. LND 30, was 168. lnd 277, was 1127. lncli 602, was 650. github.com/lightningnetwork 149, was 148. AETHER 445, was 340. ANT 411, was 266. github.com/novamailinc/ant 6778, was 6769.
2 Full totals after, including bitcoin_core, logs and reports: Lightning Network 109, Bitcoin Lightning 26, Lightning 1261, lightning 2163, LND 201, lnd 616, lncli 724, github.com/lightningnetwork 429, AETHER 863, ANT 513, github.com/novamailinc/ant 8889. The full totals are inflated by logs and reports recording the old counts as text. Use the clean scope in item 1 for the before and after comparison.
3 The full rename report with the bug list and the remaining occurrences is in reports/ANT_DEEP_AUDIT_RENAME_REPORT.md, section 3, and the regtest report is in reports/ANT_DEEP_AUDIT_REGTEST_REPORT.md.
7 Files with the most hits, before, top 20 by Lightning capital
1 lnrpc/lightning.pb.gw.go: Lightning 1001, lightning 1, lnd 0, lncli 0, LND 0
1 lnrpc/lightning_grpc.pb.go: Lightning 557, lightning 148, lnd 16, lncli 108, LND 2
1 lnrpc/lightning.pb.go: Lightning 196, lightning 822, lnd 29, lncli 0, LND 5
1 lnrpc/lightning.swagger.json: Lightning 151, lightning 4, lnd 33, lncli 55, LND 6
1 lnrpc/lightning.pb.json.go: Lightning 131, lightning 1, lnd 0, lncli 0, LND 0
1 lnwallet/channel.go: Lightning 131, lightning 8, lnd 1, lncli 0, LND 1
1 rpcserver.go: Lightning 86, lightning 1, lnd 18, lncli 0, LND 2
1 lnrpc/lightning.yaml: Lightning 67, lightning 0, lnd 0, lncli 0, LND 0
1 lnwallet/channel_test.go: Lightning 51, lightning 1, lnd 1, lncli 0, LND 0
1 lnwallet/wallet.go: Lightning 44, lightning 0, lnd 1, lncli 0, LND 0
1 lnwallet/test/test_interface.go: Lightning 42, lightning 1, lnd 0, lncli 0, LND 0
1 channeldb/migration_01_to_11/graph.go: Lightning 37, lightning 1, lnd 0, lncli 0, LND 0
1 graph/db/kv_store.go: Lightning 34, lightning 2, lnd 0, lncli 0, LND 0
1 htlcswitch/test_utils.go: Lightning 28, lightning 5, lnd 0, lncli 0, LND 0
1 reports/ANT_RENAME_REPORT.md: Lightning 24, lightning 12, lnd 15, lncli 7, LND 11
1 peer/brontide.go: Lightning 23, lightning 1, lnd 1, lncli 0, LND 0
1 htlcswitch/link_test.go: Lightning 22, lightning 2, lnd 1, lncli 0, LND 0
1 graph/db/migration1/kv_store.go: Lightning 18, lightning 1, lnd 0, lncli 0, LND 0
1 routing/router_test.go: Lightning 18, lightning 2, lnd 0, lncli 0, LND 0
1 itest/lnd_macaroons_test.go: Lightning 16, lightning 0, lnd 0, lncli 0, LND 2
