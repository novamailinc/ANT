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
1 Lightning Network, before 94, after 8.
2 Bitcoin Lightning, before 0, after 1. The one after is in the README fork notice, naming the template source, and it is counted inside the 8 above.
3 Lightning, capital L, before 3196, after 1452.
4 lightning, lower case, before 8577, after 1535.
5 LND, before 426, after 209.
6 lnd, lower case word, before 9133, after 1106.
7 lncli, before rename, after 652 remaining, mostly in generated protobuf files and in migration history.
8 github.com/lightningnetwork, before 6832, after 134.
9 AETHER, after 1828.
10 ANT as a word, after 236.

4 What remains and why
1 Lightning Network, 8 occurrences. Three are copyright or history: LICENSE, and two lines in channeldb/migration code, one copyright line and one comment in migration code that must not be changed because it records historical data. Three are in new AETHER files: README.md fork notice, aether/identity.go, and aether/identity_test.go, where the name is used to state the prohibition and the test refusal list. The other two are in the scan log itself, which records the count.
2 Lightning, capital L, 1452 occurrences. Most are internal Go type names that must not be renamed without a full refactor: LightningChannel, LightningWallet, LightningNode, LightningClient, LightningAddress, and similar names. Changing those names would break compilation across the tree and break database migration code. Others are in migration history, in generated protobuf files, and in references to Core Lightning, a different implementation named in tests for cross implementation compatibility.
3 lightning, lower case, 1535 occurrences. Most are in external dependency import paths that must stay, such as github.com/lightninglabs/neutrino, in the upstream Tor directory name soa.nodes.lightning.directory where it was kept as an external service name, in protocol comments, and in migration history.
4 LND, 209 occurrences. Most are in comments, in issue templates, in CI files, in generated files, and in the cipher seed banner text in cmd/commands/cmd_walletunlocker.go, where the banner is part of the wallet format and changing it would break seed import. The user facing binary name, log file, config file, and help text are already ANT.
5 lnd, lower case word, 1106 occurrences. Most are internal identifiers, struct fields, variable names, and test helpers that were deliberately left unchanged to keep the code compiling. The user facing defaults are ANT.
6 lncli, 652 occurrences. Most are in generated protobuf files, in migration history, and in old release notes, where changing them would rewrite history. The live command line client is antcli, and the help text in cmd/commands was renamed.
7 github.com/lightningnetwork, 134 occurrences. These are upstream references in comments, in the README fork notice, in license attribution, and in external dependency import paths that still point at the upstream LND submodules through replace directives in go.mod. The live module path for ANT code is github.com/novamailinc/ant.

5 What was not renamed and why
Internal Go identifiers, database migration code, generated protobuf files, old release notes, and external dependency import paths were not renamed, because renaming them would break compilation, break database compatibility, or rewrite history. The rename is a user facing rebrand plus a module path change, not a full internal identifier refactor. A full internal refactor is a separate job, with a full build and test run, and it is listed as incomplete below.

6 Incomplete
1 Full internal identifier refactor, LightningChannel and similar names, is not done.
2 Full build of the ant binary is in progress, see the test log. The aether identity package builds and passes, see below.
3 The cipher seed banner still says LND, because it is part of the wallet format.
