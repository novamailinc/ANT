1. What BOAT is

BOAT is Basis of AETHER Technology. It is the own basis of the AETHER network. It replaces BOLT, Basis of Lightning Technology, everywhere AETHER describes its own technology. AETHER is not Lightning. Its basis is BOAT.

2. Why BOAT exists

ANT is a fork of LND used as a template. The template carried the Lightning basis in its code, its comments, its docs, and its test vectors. A name change alone does not make a separate network. BOAT is the record of what AETHER actually does, written against the real code in this repo. Where a Lightning constant had to change for AETHER to be separate, BOAT names the new constant and the test that proves it.

3. Wire decision

ANT intentionally breaks compatibility with the public Lightning Network. ANT nodes only talk to ANT nodes. A node that speaks the old Lightning wire is refused. The peer magic is 0x41 0x4e 0x54 0x01, the network identifier is ANT_REGTEST_1, the user agent is ANT/0.21.99, the peer port is 19735, the RPC port is 11009, the REST port is 18080, and the default network is regtest. Mainnet is refused at config load. See aether/identity.go and aether/identity_test.go. Negative handshake proof: aether/negative_handshake_test.go refuses the network identifiers testnet, signet, simnet, mainnet, lightning and the peer magics of Bitcoin mainnet, testnet and signet plus the first four bytes of the old Lightning prologue string, and brontide/negative_handshake_test.go proves an initiator speaking the old Lightning Noise prologue "Lightning" fails against an ANT responder with the exact error chacha20poly1305: message authentication failed, in both directions. Log: logs/fixes_full_record/05_negative_handshake_tests.log.

4. BOAT 01, base protocol

BOAT 01 is the AETHER base protocol: message types, feature bits handling, and the peer wire format as implemented in lnwire. AETHER change: message types and feature bits are carried on the AETHER wire with the AETHER peer magic and AETHER network identifier. No Lightning network identifier is accepted. Code: lnwire, lnwire/features.go. Test: go test ./lnwire/ passes, 217 of 217, including TestFeatures, TestFeatureVectorEncodeDecode, TestFeatureNames, TestFeatureVectorUnknownFeatures, TestFeatureVectorRequiresFeature, TestWriteMessage and TestEmptyMessageUnknownType. Log: logs/fixes_full_record/pkgtests/lnwire.log. Proof: the combined regtest opens a real channel between two ANT nodes.

5. BOAT 02, channel

BOAT 02 is the AETHER channel protocol: channel open, funding, commitment, and close, as implemented in lnwallet and funding. AETHER changes: the maximum channel size is 100 BTC, not the old 10 BTC wumbo cap, and wumbo is on by default. Large channels use 6 confirmations, set by confscale safety. Code: lnwallet/channel.go and funding/manager.go, where the cap constant lives. Tests: aether/limits_test.go, 7 of 7 pass, and lnwallet and funding suites pass. Proof: combined regtest opens a 20 BTC channel, and a 101 BTC open is refused live with the error chan size of 101 BTC exceeds maximum chan size of 100 BTC.

6. BOAT 03, transactions

BOAT 03 is the AETHER transaction format for funding, commitment, and close transactions, as implemented in lnwallet and the chain code. AETHER change: transactions settle on Bitcoin Core regtest through the bitcoind backend only, by RPC plus ZMQ. ANT funds live in its own btcwallet. The Core wallet is used only for mining. Code: lnwallet, chainntnfs, bitcoind backend. Test: combined regtest, funding transaction confirmed on Core regtest.

7. BOAT 04, onion routing

BOAT 04 is AETHER onion routing: blinded paths, path ids, and payment routing, as implemented in routing, brontide, and boat12handler. AETHER changes: the path id key tag is boat12/path-id, and blinded path ids are computed under that tag. The old tag values no longer verify. Offers and invoices made before the BOAT change are invalid after it, by design, because ANT nodes only talk to ANT nodes. Code: boat12handler/path_id.go, routing/blindedpath, brontide. Tests: boat12handler, including TestPathIDVectors with the new BOAT values, offer id 01760ee73dbdfc13a71291b68c1129adeee7a1ff38da1be1b858067497a7aff2, reply id 45410ecfeedc8ce77e1d99efcea299e3b016179ecc106372e5fbec75204fd7e7, payment id 92ac4ab088d3a9f3c74b13a39d937e231833a7f4cdddbcf6ceb7addf4dfcce23, preimage d3bdf3042bd692252cbffb73e466103820c4fb255f3bad8da955798cf57bf4bb. The path id key d18919ce2a2bde660426583b03bbe5cf48939875afd79afda5d75154bead8999 and those ids were derived independently of the Go code by scripts/independent_vectors.py, Python standard library only, with its own secp256k1 arithmetic. Log: logs/fixes_full_record/06_independent_vectors.log.

8. BOAT 05, on chain transaction handling

BOAT 05 is the AETHER recommendation for on chain transaction handling: fee estimation, sweep, and confirmation tracking, as implemented in sweep, chainfee, and the chain notifier. AETHER change: fee and confirmation behavior follows the AETHER limits, 6 confirmations for large channels, and settlement is Bitcoin Core regtest only. Code: sweep, chainfee, chainntnfs. Test: combined regtest, where the funding transaction confirms and the payment settles on Core regtest.

9. BOAT 06, reserved

BOAT 06 is reserved and has no code yet. There is no BOAT 06 protocol in this repo. It is listed here so the BOAT numbering runs 01 to 12 with no gap, and so no reader mistakes the jump from BOAT 05 to BOAT 07 for a missing section. If a BOAT 06 protocol is ever written, this section must name its code and its test before the number is used anywhere else.

10. BOAT 07, gossip

BOAT 07 is AETHER gossip: node and channel announcements on the AETHER network. AETHER changes: the gossip announcement tag is aether. Phase 1 inspection corrected an earlier claim in this section. Announcements do not carry a network identifier, and they must never advertise the RPC port 11009 or the REST port 18080. Only the peer port 19735 is a network facing port. The identity constants in aether/identity.go are not wired into the peer path, and real peer separation is the Noise prologue value aether. Code: netann, graph, discovery. Tests: go test ./netann/ passes. The default gossip trickle epoch is 1000 milliseconds, set in config.go. The old 90000 millisecond epoch was the root cause of the fresh two hop route delay: announcements waited for the next epoch even on an idle local network. Operators can raise the trickledelay setting when a larger network needs stronger timing privacy or lower announcement bandwidth. Proof: the three operator regtest routes a payment over two hops, and the continuation record measures route discovery before and after the epoch change.

11. BOAT 08, transport

BOAT 08 is the AETHER transport handshake, based on the Noise protocol. AETHER change: the handshake prologue is aether, not the old Lightning prologue. The prologue is verified live between two ANT nodes in the combined regtest, where the two nodes connect and pay. Code: brontide, brontide/noise.go. Tests: go test ./brontide/ passes, including TestNegativeHandshakeOldLightningPrologueRefused, which proves the old Lightning prologue is refused with the exact error chacha20poly1305: message authentication failed. Log: logs/fixes_full_record/05_negative_handshake_tests.log.

12. BOAT 09, feature bits

BOAT 09 is the AETHER feature bit registry. AETHER change: feature bits are advertised under the AETHER wire, and the boat12 offers flag is protocol.boat12-offers. Code: lnwire/features.go, lncfg. Test: go test ./lnwire/ passes, 217 of 217, including TestFeatures, TestFeatureNames, TestFeatureVectorEncodeDecode, TestFeatureVectorUnknownFeatures and TestFeatureVectorRequiresFeature. Log: logs/fixes_full_record/pkgtests/lnwire.log.

13. BOAT 10, DNS bootstrap

BOAT 10 is AETHER DNS bootstrap. A fresh regtest node queries no DNS name by default: regtest has no default seed in chainreg/chainregistry.go, and the DNS bootstrapper is created on a local network only when the operator explicitly sets bitcoin.dnsseed. That explicit seed may be a local seed run by an independent operator. The seed must publish an SRV record for the nodes service on tcp under the seed host, whose target first label is the bech32 identity key of a reachable ANT node, plus an address record for that target. The optional second tuple host is the fallback and Tor resolution host. A static peer needs no DNS at all: the addpeer setting takes an identity key, an at sign, a host and a port, and reconnects as a permanent peer. The domain aether.directory was removed because ownership was not established and no seed service stood behind it. Placeholder hosts use the invalid top level domain and cannot resolve on the public internet. No external seed remains in the seed map or the sample config. Code: aether/bootstrap.go, discovery/bootstrapper.go, server.go, chainreg/chainregistry.go. Tests: aether bootstrap tests cover seed parsing and the regtest default, discovery tests cover SRV sampling with a stub resolver, and the continuation regtest proof starts a fresh operator with an unreachable explicit seed, then joins it through a static peer and pays over its channel.

14. BOAT 11, invoice

BOAT 11 is the AETHER invoice format. AETHER change: the invoice URI prefix is aether:, not lightning:. The aether: string is the URI scheme prefix stripped by StripPrefix in cmd/commands/arg_parse.go. The bech32 invoice human readable part is ant plus the network human readable part, for example antbc on mainnet parameters and antbcrt on regtest. Decision recorded Dec 13 2026: the old ln prefix is retired. Reasoning: ANT already breaks wire compatibility by design through its own magic, Noise prologue, identity, ports and BOAT tags, so an external Lightning decoder cannot pay an ANT invoice in any case and keeping lnbc bought almost no real compatibility. Keeping lnbc made an ANT invoice look like a Lightning invoice and invited cross network confusion. A distinct ant prefix matches the strict ownership direction and fails clearly in foreign tools. Tradeoff: every existing decoder and wallet that only knows lnbc will refuse ANT invoices, and old ln style invoices are refused by ANT Decode with a prefix error. That break is accepted because ANT nodes only talk to ANT nodes. The invoice handling lives in zpay32 and invoices. The zpay32 test vectors in zpay32/test-vectors/invoice-test.json were regenerated under the ant prefix and resigned with the vector key, 31 entries, 16 valid. Pinned vector, asserted in zpay32/boat11_pinned_vector_test.go and recomputed by scripts/independent_vectors.py with Python standard library only and its own BIP 173 bech32 implementation: antbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgqw46f94z3j9pnftfs06anknc557vmr7gnpraexmwlzj2csckjch5x3lpvgdwhgk24gsqgfe507wh2eln3z0s0a0pupql5x8lg95afgaspyap7sl. Code: zpay32, invoices, cmd/commands/arg_parse.go. Tests: go test ./zpay32/ passes, including TestIndependentBech32Vectors, TestBOAT11Vectors and TestBOAT11PinnedAntVector.

15. BOAT 12, offer and invoice request

BOAT 12 is the AETHER offer and invoice request protocol, implemented in the boat12 package and boat12handler. AETHER changes: the signature tag is aether, not lightning. The signature test vector uses the new tag with the same deterministic Bob test key. New vector file: boat12/test-vectors/boat-signature-test.json, tag aetherinvoice_requestsignature, merkle 59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b, digest cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3. The old vector file was deleted. No old Lightning expected value remains in any test. The digest was derived independently of the Go code by scripts/independent_vectors.py, Python standard library only, using hashlib tagged hashing, and the Go test TestIndependentSignatureDigest asserts that independent value. The old Lightning tag gives a different digest, 01d50c9ca205c766bb7d862ea1959c9ee98338380bcde9b76643ea33de6e0576. Code: boat12/signature.go, boat12/helpers_test.go, boat12/invoice_request_test.go, boat12/merkle_test.go, boat12/offer_test.go, boat12/signature_test.go. Tests: go test ./boat12/ passes, go test ./boat12handler/ passes, go test ./invoices/ passes except the Postgres subtests noted above.

16. What BOAT does not cover

BOAT covers only the numbers listed here, because those are the ones with code behind them in this repo. No BOAT number is invented without code and a test. Numbers not listed are not part of BOAT yet. Not proven, and kept listed as not proven: independent hosts and an independent audit. Fees and routing under load now have a one host regtest proof in the continuation record, which does not prove a real fee market or separate hosts behavior.

17. Honest attribution that stays

The bbolt embedded key value store used by kvdb is a third party library, not a Lightning name. Its import path go.etcd.io/bbolt, its package qualifier bbolt., its file names, and its log messages were restored in kvdb on Dec 11 2026, exactly as upstream, after the BOAT rename had changed them to bboat. Before the restore the node log said Opening bboat database; after the restore it says Opening bbolt database. The only remaining occurrences of the old word bolt in the tree are third party library names that must stay byte exact for the build and for honest links: the bbolt embedded key value store used by kvdb, and the boltdb link in channeldb/README.md. They are not AETHER names. They are listed with file and line in reports/ANT_BOAT_INVENTORY.md. Everything else is BOAT.

18. References

The BOAT specification in this repo is the only spec cited in AETHER code and docs. Old Lightning spec URLs were removed from AETHER code and docs and replaced with a reference to this file.
