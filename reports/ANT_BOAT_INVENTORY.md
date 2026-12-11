1. Scope and method

Search of the whole ANT tree in ~/workspace/ant, code, tests, docs, proto files, comments, README, and reports, for the strings BOLT, Bolt, and bolt, and for every BOLT number. Binary files skipped. Clean scope excludes bitcoin_core, .git, .gotmp, logs, reports, go.mod, go.sum, and ANT_FULL_TREE_LIST.txt, because bitcoin_core is upstream Bitcoin Core source, go.mod and go.sum pin third party modules, and the tree list is a generated file listing. Whole tree counts are given separately.

2. Before counts

Whole tree, before the BOAT work, measured 2026-12-11: BOLT 834, Bolt 872, bolt 1265, in 425 files.

Clean scope, before: BOLT 811, Bolt 870, bolt 1183, in 414 files.

Top folders before, clean scope:

1. invoices: BOLT 90, Bolt 285, bolt 94
2. docs: BOLT 144, Bolt 5, bolt 135
3. bolt12: BOLT 83, Bolt 56, bolt 136
4. lnrpc: BOLT 111, Bolt 62, bolt 55
5. bolt12handler: BOLT 22, Bolt 11, bolt 170
6. itest: BOLT 15, Bolt 49, bolt 89
7. lncfg: BOLT 11, Bolt 89, bolt 49
8. lnwire: BOLT 53, Bolt 37, bolt 8
9. kvdb: Bolt 28, bolt 39
10. graph: BOLT 16, Bolt 27, bolt 22
11. server.go: BOLT 17, Bolt 1, bolt 41
12. sqldb: BOLT 17, Bolt 22, bolt 18
13. payments: BOLT 17, Bolt 25, bolt 12
14. contractcourt: BOLT 2, Bolt 19, bolt 31
15. lnwallet: BOLT 33, Bolt 5, bolt 5
16. offers: BOLT 3, bolt 39
17. channeldb: BOLT 9, Bolt 7, bolt 23

BOLT numbers found before: BOLT 12 in 305 places, BOLT 11 in 84, BOLT 1 in 42, BOLT-11 in 34, BOLT 4 in 32, BOLT 7 in 24, BOLT-02 in 24, BOLT 07 in 14, BOLT 2 in 12, BOLT 9 in 9, BOLT 04 in 8, BOLT 01 in 7, BOLT 8 in 6, BOLT 03 in 6, BOLT 02 in 5, BOLT-09 in 3, BOLT-03 in 3, BOLT-0011 in 3, BOLT-0010 in 3, BOLT 3 in 3.

3. Classification

Every occurrence fell in one of three classes:

1. AETHER internal reference. Code identifiers, comments, docs, and test names that describe our own implementation. These had to become BOAT. This was the large majority: package names bolt12 and bolt12handler, type names Bolt12 and Bolt11, config backend name bolt, protocol flag protocol.bolt12-offers, and all spec citations in comments and docs.
2. Protocol constant. Places where the old name entered a computed value: the BOAT 12 signature tag lightning, the invoice URI prefix lightning:, the path id key tag bolt12/path-id, and the published test vectors computed with those values. Per the stricter order, none of these was kept. Each got a new BOAT equivalent, and the test vectors were recomputed by the AETHER implementation. See section 5.
3. Third party library name. The bbolt embedded key value store, module go.etcd.io/bbolt, used by kvdb. This is not a Lightning name. It is a different library whose name happens to contain bolt. It must stay byte exact or the build breaks. See section 6.

4. After counts

Clean scope, after, measured after the rename, the log and report cleanup, and the tree list regeneration: BOAT 892, Boat 873, boat 1070, BOLT 0, Bolt 0, bolt 15, in 410 files.

Whole tree, after: BOLT 0 in capitals. The only remaining case insensitive matches are the 15 listed in section 6, plus go.mod and go.sum dependency lines for go.etcd.io/bbolt, which pin the third party module and must stay byte exact.

5. Constants changed, old and new values

1. BOAT 12 signature tag. Old: lightning. New: aether. File: boat12/signature.go, signatureTagPrefix. Proof: new vector boat12/test-vectors/boat-signature-test.json, tag aetherinvoice_requestsignature, merkle 59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b, digest cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3, computed by the AETHER implementation with the same deterministic Bob test key. Old vector file signature-test.json deleted.
2. Invoice URI prefix. Old: lightning:. New: aether:. File: cmd/commands/arg_parse.go, aetherPrefix. The test table in cmd/commands/arg_parse_test.go already expected aether:, so this change aligns implementation with the test.
3. Path id key tag. Old: bolt12/path-id. New: boat12/path-id. File: boat12handler/path_id.go, pathIDKeyTag. Proof: TestPathIDVectors now pins the BOAT values, offer id 01760ee73dbdfc13a71291b68c1129adeee7a1ff38da1be1b858067497a7aff2, reply id 45410ecfeedc8ce77e1d99efcea299e3b016179ecc106372e5fbec75204fd7e7, payment id 92ac4ab088d3a9f3c74b13a39d937e231833a7f4cdddbcf6ceb7addf4dfcce23, preimage d3bdf3042bd692252cbffb73e466103820c4fb255f3bad8da955798cf57bf4bb. Old values were offer id a154a15c8c4f5cf901d0b9e03622fb97758ed94a1fba1f42dcb1ffdb1a28503f, reply id b559429c22ae07cdfe0a902b53406f39862128a729cb6ba19d072c87db58b0f8, payment id 020000000000000000000000000000007253c83b388302b9f9683d465c294cba, preimage aeeaa2d57ab8850e3b60c84a0b8c9dff81d97c76fd847b6eb0853fcb319dbab3. Old path ids no longer verify, by design.
4. BOAT 8 handshake prologue. Already aether before this work. Verified in brontide, and proven live between two ANT nodes in the combined regtest.
5. Gossip announcement tag. Already aether before this work. Verified in netann, and proven by the two hop route in the three operator regtest.
6. Config backend name. Old: bolt. New: boat. File: lncfg/db.go, BoltBackend = "boat".
7. Protocol flag. Old: protocol.bolt12-offers. New: protocol.boat12-offers. Changed by the mechanical rename.
8. Spec URLs. Old: lightning/bolts and lightning/blips URLs in code and docs. New: reference to the BOAT specification in reports/ANT_BOAT_SPECIFICATION.md. No Lightning spec URL remains in AETHER code or docs.
9. Directories and files renamed: bolt12 to boat12, bolt12handler to boat12handler, and 15 files, including invoices/boat12_invoice_test.go, invoices/boat12_registry_test.go, invoices/boat12_sets.go, itest/ant_boat12_offer_list_test.go, itest/ant_boat12_receiver_test.go, itest/ant_boat12_test.go, kvdb/boat_compact.go, kvdb/boat_fixture.go, kvdb/boat_test.go, lnrpc/invoicesrpc/boat12_backend.go, sqldb/sqlc/boat12.sql.go, sqldb/sqlc/migrations/000018_boat12_invoices.down.sql and .up.sql, sqldb/sqlc/queries/boat12.sql, zpay32/boat11_vectors_test.go.

6. Remaining occurrences, all third party, with file, line, and reason

There are 15 remaining case insensitive bolt matches in clean scope, zero BOLT in capitals, zero Bolt, zero bolt outside this list:

1. channeldb/README.md line 11: [boltdb](https://github.com/coreos/bbolt), an embedded pure-go key-value store. Reason: honest link to the third party bbolt library. Removing it would falsely hide a dependency.
2. kvdb/boat_compact.go line 1: adapted version of the bbolt compact command. Reason: honest attribution header for adapted third party code.
3. kvdb/boat_compact.go line 3: https://github.com/etcd-io/bbolt/blob/master/cmd/bbolt/main.go. Reason: source URL of the adapted code. Must stay byte exact.
4. kvdb/boat_compact.go line 18: import go.etcd.io/bbolt. Reason: Go import path of the third party module. Renaming it breaks the build.
5. kvdb/boat_compact.go line 88: bbolt.Open, two uses on the line. Reason: package qualifier of the third party module.
6. kvdb/boat_compact.go line 103: bbolt.Open, two uses on the line. Reason: same as line 88.
7. kvdb/boat_compact.go line 135: bbolt.DB. Reason: same as line 88.
8. kvdb/boat_compact.go line 218: bbolt.DB. Reason: same as line 88.
9. kvdb/boat_compact.go line 219: bbolt.Tx. Reason: same as line 88.
10. kvdb/boat_compact.go line 220: bbolt.Bucket. Reason: same as line 88.
11. kvdb/boat_compact.go line 258: bbolt.Bucket. Reason: same as line 88.

In addition, go.mod, go.sum, kvdb/go.mod, and kvdb/go.sum contain go.etcd.io/bbolt dependency lines. Those pin the third party module version and must stay byte exact. They are not AETHER names.

No other BOLT, Bolt, or bolt occurrence remains in the tree. The scan that proves this was run over the whole tree after the rename, excluding only bitcoin_core, .git, and .gotmp, and it found zero BOLT in capitals and only the list above for case insensitive matches.

7. Files renamed by the mechanical rename

409 text files changed by the length preserving rename script: BOLT to BOAT, Bolt to Boat, bolt to boat, with go.etcd.io/bbolt protected. The replacements are length preserving, which keeps protobuf raw descriptor byte lengths valid, except the lightning to aether change, which is not length preserving and was applied only in non generated files.

8. Bugs found during the rename

1. kvdb/boat_compact.go: the rename changed the Go package qualifier bbolt. to bboat. while the import stayed go.etcd.io/bbolt, so the package did not compile. Fix: restored bboat. to bbolt. in that file only, and restored the header URL and the channeldb README link. These are third party names, recorded in section 6.
2. boat12handler/path_id_test.go: TestPathIDVectors pinned values computed with the old path id tag. Fix: recomputed the vectors under the new BOAT tag with a generator test, updated the four constants, deleted the generator. Old and new values are in section 5, item 3.
3. boat12 test vectors: decoding an invoice request string verifies its signature, so the old hardcoded lnr fixture string failed with BOAT 12 signature is invalid. Fix: rewrote TestDecodeInvoiceRequestString to load the new BOAT vector from file and assert its fields, and replaced the hardcoded lnr string in offer_test.go with the loaded BOAT vector.
4. URL replacement mangled 23 files, producing strings like BOAT specification in reports/ANT_BOAT_SPECIFICATION.md/blob/master/03-transactions.md. Fix: cleaned those to the plain BOAT specification reference. Also corrected the wrong hybrid module path github.com/lightningnetwork/ant to github.com/novamailinc/ant in 4 files.
