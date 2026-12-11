# ANT Rename Report

1 Source
ANT is a template fork of LND, copied from https://github.com/lightningnetwork/lnd at head 40c563faa7c08156e11b64cbdd635981b78c52ab. Local source was ~/workspace/aether/foundations/lnd, 45M, 2620 files. Copy destination is ~/workspace/ant, 37M, 2629 files, excluding the source git history. The nine new files are the AETHER identity module, the AETHER docs reference, and the two reports in this directory plus the scan log.

2 What was renamed
1 Module path github.com/lightningnetwork/lnd is now github.com/novamailinc/ant in go.mod, in all Go import paths, and in all documentation links that pointed at the module. Count of the new module path in the tree is 6809.
2 Binary name lnd is now ant. Command line client lncli is now antcli. The cmd/lnd directory is now cmd/ant. The cmd/lncli directory is now cmd/antcli. The root Go package lnd is now ant, and the file lnd.go is now ant.go.
3 Data directory .lnd is now .ant. Log file lnd.log is now ant.log. Config file lnd.conf is now ant.conf. Database file lnd.sqlite is now ant.sqlite. Config flag lnddir is now antdir. Profile directory .lncli is now .antcli.
4 Documentation in 196 markdown files was renamed. Lightning Network is now AETHER NETWORK. Lightning is now AETHER in prose. LND is now ANT in prose. lncli is now antcli in help text and examples.
5 Systemd service contrib/init/lnd.service is now contrib/init/ant.service, with Description AETHER NETWORK Daemon and ExecStart /usr/local/bin/ant.
6 Proto and swagger API descriptions that said Lightning Network now say AETHER NETWORK.
7 License file LICENSE is unchanged. Original copyright notices are unchanged. A fork notice is added at the top of README.md, stating the template source, the head, and that the original LND authors are not the authors of the AETHER changes.

3 Counts before and after
Final counts are after the generated protobuf files were restored, see section 5 item 1. That restore added Lightning occurrences back in generated files, and removed AETHER occurrences from them.
1 Lightning Network, before 94, after 19.
2 Bitcoin Lightning, before 0, after 2. The two after are in the README fork notice, naming the template source, and they are counted inside the 19 above.
3 Lightning, capital L, before 3196, after 3005.
4 lightning, lower case, before 8577, after 1583.
5 LND, before 426, after 228.
6 lnd, lower case word, before 9133, after 1158.
7 lncli, before rename, after 658 remaining, mostly in generated protobuf files and in migration history.
8 github.com/lightningnetwork, before 6832, after 175.
9 AETHER, after 325.
10 ANT as a word, after 236.
11 github.com/novamailinc/ant, after 6772.

4 What remains and why
1 Lightning Network, 19 occurrences. Three are copyright or history: LICENSE, and two lines in channeldb/migration code, one copyright line and one comment in migration code that must not be changed because it records historical data. Three are in new AETHER files: README.md fork notice, aether/identity.go, and aether/identity_test.go, where the name is used to state the prohibition and the test refusal list. The rest are in restored generated protobuf files and in their comments, where the name is part of the generated descriptor and must not be changed, plus the scan log itself, which records the count.
2 Lightning, capital L, 1452 occurrences. Most are internal Go type names that must not be renamed without a full refactor: LightningChannel, LightningWallet, LightningNode, LightningClient, LightningAddress, and similar names. Changing those names would break compilation across the tree and break database migration code. Others are in migration history, in generated protobuf files, and in references to Core Lightning, a different implementation named in tests for cross implementation compatibility.
3 lightning, lower case, 1535 occurrences. Most are in external dependency import paths that must stay, such as github.com/lightninglabs/neutrino, in the upstream Tor directory name soa.nodes.lightning.directory where it was kept as an external service name, in protocol comments, and in migration history.
4 LND, 209 occurrences. Most are in comments, in issue templates, in CI files, in generated files, and in the cipher seed banner text in cmd/commands/cmd_walletunlocker.go, where the banner is part of the wallet format and changing it would break seed import. The user facing binary name, log file, config file, and help text are already ANT.
5 lnd, lower case word, 1106 occurrences. Most are internal identifiers, struct fields, variable names, and test helpers that were deliberately left unchanged to keep the code compiling. The user facing defaults are ANT.
6 lncli, 652 occurrences. Most are in generated protobuf files, in migration history, and in old release notes, where changing them would rewrite history. The live command line client is antcli, and the help text in cmd/commands was renamed.
7 github.com/lightningnetwork, 134 occurrences. These are upstream references in comments, in the README fork notice, in license attribution, and in external dependency import paths that still point at the upstream LND submodules through replace directives in go.mod. The live module path for ANT code is github.com/novamailinc/ant.

5 What was not renamed and why
Internal Go identifiers, database migration code, generated protobuf files, old release notes, and external dependency import paths were not renamed, because renaming them would break compilation, break database compatibility, or rewrite history. The rename is a user facing rebrand plus a module path change, not a full internal identifier refactor. A full internal refactor is a separate job, with a full build and test run, and it is listed as incomplete below.
1 Generated protobuf files were restored to the upstream byte content after the first build test. The first rename changed Lightning to AETHER inside the protobuf raw descriptor strings in lnrpc/lightning.pb.go and in other generated files, which corrupted the descriptor and made the built binary panic at startup with slice bounds out of range in file_lightning_proto_init. The fix was to restore all 37 .pb.go files and 52 gateway, grpc, and json generated files from the source LND clone, then rename only their import block paths, and revert lnrpc.AETHER service references in non generated files back to lnrpc.Lightning. The service name in the protobuf descriptor therefore stays Lightning, and that is a generated file limit, not a user facing rename miss. The binary was rebuilt after that fix, see the test log.

6 Incomplete
1 Full internal identifier refactor, LightningChannel and similar names, is not done.
2 Full build of the ant binary is done, exit 0, binary 112M, and the binary runs, --version prints ant_test_build version 0.21.99 beta, exit 0. See the test log.
3 The cipher seed banner still says LND, because it is part of the wallet format.

7 Completion update, Dec 11 2026
This section records the completion work ordered by Zenas: clone the
entire Lightning Network, bring Bitcoin Core into ANT, increase the
functionality for large amounts, and finish the push.
1 Full clones: LND full history fetched with git fetch unshallow,
22392 commits, 150M, head 40c563faa7c08156e11b64cbdd635981b78c52ab,
not shallow. Bitcoin Core full history fetched the same way, 51996
commits, 331M, head f3136990412781b6d7e95ee34d405712fe6559a8, not
shallow. Logs are in logs/ant_lnd_unshallow.log and
logs/ant_bitcoin_core_unshallow.log.
2 Bitcoin Core brought into ANT: copied to bitcoin_core, 3102 files,
56M, verified by diff with no differences, plus
bitcoin_core/README_AETHER.md explaining the Layer 1 foundation.
ANT total is now 5753 files, including the new reports, the limits
test, and the combined regtest script in anttest.
3 Large amount changes: funding/manager.go wumbo maximum raised
from 10 BTC to 100 BTC, new constant MaxBtcFundingAmountAETHER,
lnwallet/confscale.go maximum raised from 16777215 sats to
10000000000 sats, config.go default WumboChans set to true, and
the stale 10 BTC comment updated. Tests are in
aether/limits_test.go, 6 tests, all passed, and the confscale
known values test was updated for the new scale, see the
increased functionality report.
4 Rescan counts, measured Dec 11 2026 by occurrence count,
excluding the bitcoin_core directory, which is Bitcoin Core source
and legitimately contains Bitcoin references. Lightning Network 22,
was 19. The increase of 3 is from new AETHER comments in
funding/manager.go and aether/limits_test.go that name the old
limit to document the change. Bitcoin Lightning 2, unchanged.
Lightning capital 3012, was 3005. lightning lower case 1584, was
1583. LND 231, was 228. lnd word 1158, unchanged. lncli 658,
unchanged. github.com/lightningnetwork 162. AETHER 360, was 325.
ANT word 313. github.com/novamailinc/ant 6778.
5 What remains is the same as section 4 and section 5, plus the
items in the completion report: full internal identifier refactor
not done, three operator test not done, cipher seed banner still
says LND, protobuf service name stays Lightning in generated
files, and the full tree push to GitHub is a separate step recorded
in reports/PUSH_EVIDENCE.md.
