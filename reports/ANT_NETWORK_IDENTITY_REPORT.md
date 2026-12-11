# ANT Network Identity Report

1 Identity
ANT is AETHER NETWORK, repo name ANT. Network name is AETHER NETWORK. Short name is AETHER. Binary name is ant. Command line client name is antcli. User agent is ANT/0.21.99. Network identifier is ANT_REGTEST_1. Peer magic is four bytes 0x41 0x4e 0x54 0x01, which spells ANT plus 0x01. Settlement is Bitcoin Core regtest. Mainnet is not allowed.

2 Changes from LND, old value and new value
1 Peer port, old 9735, new 19735.
2 RPC port, old 10009, new 11009.
3 REST port, old 8080, new 18080.
4 Data directory, old .lnd, new .ant.
5 Log file, old lnd.log, new ant.log.
6 Config file, old lnd.conf, new ant.conf.
7 Database file, old lnd.sqlite, new ant.sqlite.
8 Config flag, old lnddir, new antdir.
9 Binary name, old lnd, new ant.
10 Command line client, old lncli, new antcli.
11 Module path, old github.com/lightningnetwork/lnd, new github.com/novamailinc/ant.
12 Network identifier, old none, new ANT_REGTEST_1, defined in aether/identity.go.
13 Peer magic, old none in LND, new 0x41 0x4e 0x54 0x01, defined in aether/identity.go.
14 User agent, old LND default, new ANT/0.21.99, defined in aether/identity.go.
15 Tor directory host, old soa.nodes.lightning.directory, new soa.nodes.aether.network, in config.go.

3 How separation works
An ANT node only talks to another ANT node. The check is in aether/identity.go. ValidatePeer returns true only when the peer presents exactly ANT_REGTEST_1. Any other value, including an empty value, LND, Lightning, Lightning Network, mainnet, and any ANT mainnet value, is refused. ValidateMagic returns true only when the peer magic matches 0x41 0x4e 0x54 0x01 exactly. IsAETHERPort returns true only for 19735, 11009, and 18080, and refuses 9735, 10009, and 8080.

4 Why LND had no simple magic to change
LND peer transport is BOLT 8 Noise, with no single network magic byte like Bitcoin P2P. The network identity in LND is the chain hash, which is the genesis block hash of the chain in use. ANT keeps Bitcoin Core as the settlement foundation, regtest only, so the chain hash is the regtest chain hash. Separation therefore comes from the new AETHER network identifier, the new peer magic, the new ports, and the new user agent, not from changing the Bitcoin regtest genesis, which must stay as Bitcoin Core defines it.

5 Chain parameters
Chain is regtest only. No mainnet funds. No testnet funds. MainnetAllowed is false in aether/identity.go. A full three operator test with CRYPTOLAB infrastructure disabled is not done yet, and it is listed as incomplete below.

6 Tests for identity
Go tests in aether/identity_test.go, 5 tests, all passed. Command was go test ./aether/ with Go 1.23.0, toolchain go1.27.5 downloaded by Go. Result was PASS, ok github.com/novamailinc/ant/aether, 0.007s. The 5 tests are TestNetworkIDIsSet, TestValidatePeerAcceptsOnlyAETHER, TestValidateMagic, TestPortsAreDistinctFromLND, and TestNamesAndFiles. Go vet on ./aether/ passed with exit 0.

7 Incomplete
1 Full ant binary build is in progress with go mod tidy, see the test log. The aether package builds and passes, the full binary build has not finished yet.
2 Three operator test is not done.
3 No connection to the public Lightning Network was made in any test in this work.
