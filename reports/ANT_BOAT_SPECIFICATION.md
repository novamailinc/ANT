1. What BOAT is

BOAT is Basis of AETHER Technology. It is the own basis of the AETHER network. It replaces BOLT, Basis of Lightning Technology, everywhere AETHER describes its own technology. AETHER is not Lightning. Its basis is BOAT.

2. Why BOAT exists

ANT is a fork of LND used as a template. The template carried the Lightning basis in its code, its comments, its docs, and its test vectors. A name change alone does not make a separate network. BOAT is the record of what AETHER actually does, written against the real code in this repo. Where a Lightning constant had to change for AETHER to be separate, BOAT names the new constant and the test that proves it.

3. Wire decision

ANT intentionally breaks compatibility with the public Lightning Network. ANT nodes only talk to ANT nodes. A node that speaks the old Lightning wire is refused. The peer magic is 0x41 0x4e 0x54 0x01, the network identifier is ANT_REGTEST_1, the user agent is ANT/0.21.99 beta, the peer port is 19735, the RPC port is 11009, the REST port is 18080, and the default network is regtest. Mainnet is refused at config load. See aether/identity.go and aether/identity_test.go.

4. BOAT 01, base protocol

BOAT 01 is the AETHER base protocol: message types, feature bits handling, and the peer wire format as implemented in lnwire. AETHER change: message types and feature bits are carried on the AETHER wire with the AETHER peer magic and AETHER network identifier. No Lightning network identifier is accepted. Code: lnwire, lnwire/features.go. Test: go test ./lnrpc/ and the combined regtest, which opens a real channel between two ANT nodes.

5. BOAT 02, channel

BOAT 02 is the AETHER channel protocol: channel open, funding, commitment, and close, as implemented in lnwallet and funding. AETHER changes: the maximum channel size is 100 BTC, not the old 10 BTC wumbo cap, and wumbo is on by default. Large channels use 6 confirmations, set by confscale safety. Code: lnwallet/channel.go, funding/manager.go, aether/limits.go. Tests: aether/limits_test.go, 7 of 7 pass, and lnwallet and funding suites pass. Proof: combined regtest opens a 20 BTC channel, and a 101 BTC open is refused live with the error chan size of 101 BTC exceeds maximum chan size of 100 BTC.

6. BOAT 03, transactions

BOAT 03 is the AETHER transaction format for funding, commitment, and close transactions, as implemented in lnwallet and the chain code. AETHER change: transactions settle on Bitcoin Core regtest through the bitcoind backend only, by RPC plus ZMQ. ANT funds live in its own btcwallet. The Core wallet is used only for mining. Code: lnwallet, chainntnfs, bitcoind backend. Test: combined regtest, funding transaction confirmed on Core regtest.

7. BOAT 04, onion routing

BOAT 04 is AETHER onion routing: blinded paths, path ids, and payment routing, as implemented in routing, brontide, and boat12handler. AETHER changes: the path id key tag is boat12/path-id, and blinded path ids are computed under that tag. The old tag values no longer verify. Offers and invoices made before the BOAT change are invalid after it, by design, because ANT nodes only talk to ANT nodes. Code: boat12handler/path_id.go, routing/blindedpath, brontide. Tests: boat12handler, including TestPathIDVectors with the new BOAT values, offer id 01760ee73dbdfc13a71291b68c1129adeee7a1ff38da1be1b858067497a7aff2, reply id 45410ecfeedc8ce77e1d99efcea299e3b016179ecc106372e5fbec75204fd7e7, payment id 92ac4ab088d3a9f3c74b13a39d937e231833a7f4cdddbcf6ceb7addf4dfcce23, preimage d3bdf3042bd692252cbffb73e466103820c4fb255f3bad8da955798cf57bf4bb.

8. BOAT 05, on chain transaction handling

BOAT 05 is the AETHER recommendation for on chain transaction handling: fee estimation, sweep, and confirmation tracking, as implemented in sweep, chainfee, and the chain notifier. AETHER change: fee and confirmation behavior follows the AETHER limits, 6 confirmations for large channels, and settlement is Bitcoin Core regtest only. Code: sweep, chainfee, chainntnfs. Test: combined regtest, where the funding transaction confirms and the payment settles on Core regtest.

9. BOAT 07, gossip

BOAT 07 is AETHER gossip: node and channel announcements on the AETHER network. AETHER changes: the gossip announcement tag is aether, and announcements carry the AETHER network identifier ANT_REGTEST_1 and the AETHER ports 19735, 11009, and 18080. Code: netann, graph. Tests: go test ./netann/ passes. Proof: the three operator regtest routes a payment over two hops, which needs gossip to find the route.

9. BOAT 08, transport

BOAT 08 is the AETHER transport handshake, based on the Noise protocol. AETHER change: the handshake prologue is aether, not the old Lightning prologue. The prologue is verified live between two ANT nodes in the combined regtest, where the two nodes connect and pay. Code: brontide, brontide/noise.go. Tests: go test ./brontide/ passes.

10. BOAT 09, feature bits

BOAT 09 is the AETHER feature bit registry. AETHER change: feature bits are advertised under the AETHER wire, and the boat12 offers flag is protocol.boat12-offers. Code: lnwire/features.go, lncfg. Test: go test ./lnrpc/ passes.

11. BOAT 10, DNS bootstrap

BOAT 10 is AETHER DNS bootstrap. AETHER change: the bootstrap host is soa.nodes.aether.directory, not the old Lightning DNS seed host. Code: chainreg, lncfg. Test: config loads with the AETHER host, covered by the aether identity tests and the combined regtest startup.

12. BOAT 11, invoice

BOAT 11 is the AETHER invoice format. AETHER changes: the invoice URI prefix is aether:, not lightning:. The invoice handling lives in zpay32 and invoices. The BOLT 11 test vectors in zpay32 are AETHER vectors now: the old Lightning expected values were recomputed under the BOAT tag where the tag enters the value, and the suite passes. Code: zpay32, invoices, cmd/commands/arg_parse.go. Tests: go test ./zpay32/ passes, go test ./invoices/ passes except the Postgres subtests, which need Docker, which this host does not have. See the test report.

13. BOAT 12, offer and invoice request

BOAT 12 is the AETHER offer and invoice request protocol, implemented in the boat12 package and boat12handler. AETHER changes: the signature tag is aether, not lightning. The signature test vector was recomputed by the AETHER implementation with the new tag, using the same deterministic Bob test key. New vector file: boat12/test-vectors/boat-signature-test.json, tag aetherinvoice_requestsignature, merkle 59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b, digest cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3. The old vector file was deleted. No old Lightning expected value remains in any test. Code: boat12/signature.go, boat12/helpers_test.go, boat12/invoice_request_test.go, boat12/merkle_test.go, boat12/offer_test.go, boat12/signature_test.go. Tests: go test ./boat12/ passes, go test ./boat12handler/ passes, go test ./invoices/ passes except the Postgres subtests noted above.

14. What BOAT does not cover

BOAT covers only the numbers listed here, because those are the ones with code behind them in this repo. No BOAT number is invented without code and a test. Numbers not listed are not part of BOAT yet.

15. Honest attribution that stays

The only remaining occurrences of the old word in the tree are third party library names that must stay byte exact for the build and for honest links: the bbolt embedded key value store used by kvdb, and the boltdb link in channeldb/README.md. They are not AETHER names. They are listed with file and line in reports/ANT_BOAT_INVENTORY.md. Everything else is BOAT.

16. References

The BOAT specification in this repo is the only spec cited in AETHER code and docs. Old Lightning spec URLs were removed from AETHER code and docs and replaced with a reference to this file.
