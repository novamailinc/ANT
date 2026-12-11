1. What was done

The BOAT rename replaced BOLT, Basis of Lightning Technology, with BOAT, Basis of AETHER Technology, everywhere AETHER describes its own technology, in the ANT tree at ~/workspace/ant. The stricter order was followed: zero BOLT remains, except third party library names that must stay byte exact. Every constant that pinned the old Lightning name got a new BOAT equivalent, and every test vector computed with the old tag was recomputed by the AETHER implementation.

2. Inventory before and after

Before, clean scope excluding bitcoin_core, .git, .gotmp, logs, reports, go.mod, go.sum, and ANT_FULL_TREE_LIST.txt: BOLT 811, Bolt 870, bolt 1183, in 414 files. Whole tree before: BOLT 834, Bolt 872, bolt 1265, in 425 files.

After, clean scope: BOAT 892, Boat 873, boat 1070, BOLT 0, Bolt 0, bolt 15, in 410 files. Whole tree after: BOLT 0 in capitals. The 15 remaining case insensitive matches are the bbolt third party library, listed in reports/ANT_BOAT_INVENTORY.md section 6, with file and line. The full inventory is in reports/ANT_BOAT_INVENTORY.md.

3. Directories and files renamed

Directories: bolt12 to boat12, bolt12handler to boat12handler.

Files, 15 in total: invoices/bolt12_invoice_test.go to boat12_invoice_test.go, invoices/bolt12_registry_test.go, invoices/bolt12_sets.go, itest/ant_bolt12_offer_list_test.go, itest/ant_bolt12_receiver_test.go, itest/ant_bolt12_test.go, kvdb/bolt_compact.go, kvdb/bolt_fixture.go, kvdb/bolt_test.go, lnrpc/invoicesrpc/bolt12_backend.go, sqldb/sqlc/bolt12.sql.go, sqldb/sqlc/migrations/000018_bolt12_invoices.down.sql and .up.sql, sqldb/sqlc/queries/bolt12.sql, zpay32/bolt11_vectors_test.go.

409 text files changed by the length preserving rename script: BOLT to BOAT, Bolt to Boat, bolt to boat, with go.etcd.io/bbolt protected.

4. Constants changed

1. BOAT 12 signature tag: lightning to aether. boat12/signature.go.
2. Invoice URI prefix: lightning: to aether:. cmd/commands/arg_parse.go.
3. Path id key tag: bolt12/path-id to boat12/path-id. boat12handler/path_id.go.
4. BOAT 8 handshake prologue: already aether, verified.
5. Gossip announcement tag: already aether, verified.
6. Config backend name: bolt to boat. lncfg/db.go.
7. Protocol flag: protocol.bolt12-offers to protocol.boat12-offers.
8. Spec URLs: lightning/bolts and lightning/blips URLs removed, replaced with a reference to reports/ANT_BOAT_SPECIFICATION.md.
9. New BOAT signature vector: boat12/test-vectors/boat-signature-test.json, tag aetherinvoice_requestsignature, merkle 59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b, digest cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3. Old vector file signature-test.json deleted.
10. New BOAT path id vectors in boat12handler/path_id_test.go, TestPathIDVectors. Old and new values are in reports/ANT_BOAT_INVENTORY.md section 5, item 3.

5. Bugs found and fixed

1. kvdb/boat_compact.go lines 88, 103, 135, 218, 219, 220, 258: the rename changed the Go package qualifier bbolt. to bboat. while the import stayed go.etcd.io/bbolt, so the package did not compile and broke the builds of aether, lnrpc, netann, boat12handler, invoices, and cmd/commands. Fix: restored bboat. to bbolt. in that file only, and restored the falsified header URL to https://github.com/etcd-io/bbolt/blob/master/cmd/bbolt/main.go and the channeldb README link to [boltdb](https://github.com/coreos/bbolt). Test: go test ./boat12/ passes, go vet passes, full build passes.
2. boat12handler/path_id_test.go line 36, TestPathIDVectors: pinned values were computed with the old path id tag, so the test failed after the tag change, expected a154a15c8c4f5cf901d0b9e03622fb97758ed94a1fba1f42dcb1ffdb1a28503f, got 01760ee73dbdfc13a71291b68c1129adeee7a1ff38da1be1b858067497a7aff2. Fix: recomputed all four vectors under the new BOAT tag with a generator test, updated the constants, deleted the generator. Test: go test ./boat12handler/ passes.
3. boat12 signature tests: decoding an invoice request string verifies its signature, so the old hardcoded lnr fixture failed with BOAT 12 signature is invalid. Fix: rewrote TestDecodeInvoiceRequestString to load the new BOAT vector from file and assert its fields, and replaced the hardcoded lnr string in offer_test.go with the loaded BOAT vector. Test: go test ./boat12/ passes.
4. URL replacement mangled 23 files, producing strings like BOAT specification in reports/ANT_BOAT_SPECIFICATION.md/blob/master/03-transactions.md. Fix: cleaned those to the plain BOAT specification reference. Also corrected the wrong hybrid module path github.com/lightningnetwork/ant to github.com/novamailinc/ant in 4 files. Test: full tree scan and go vet pass.

6. What was not renamed, and why

The bbolt embedded key value store, module go.etcd.io/bbolt, used by kvdb. It is a third party library, not a Lightning name. Its import path, package qualifier, and URLs must stay byte exact or the build breaks and the attribution is falsified. Listed with file and line in reports/ANT_BOAT_INVENTORY.md section 6. The go.mod, go.sum, kvdb/go.mod, and kvdb/go.sum dependency lines for go.etcd.io/bbolt also stay, because they pin the module version.

7. Reports written

reports/ANT_BOAT_SPECIFICATION.md, the BOAT specification, one entry per BOAT number with the AETHER change, the code, and the test. reports/ANT_BOAT_INVENTORY.md, the before and after inventory, the classification, the old and new constant values, and the remaining occurrence list. This file, reports/ANT_BOAT_RENAME_REPORT.md. README.md gained a BOAT 12 compliance line and a pointer to the BOAT specification.

8. Still open

The falafel .pb.json.go files are not regenerated. The gossip delay for a fresh two hop route, about 40 seconds and 4 retries in the three operator test, is a test timing property, not fixed here. The V3 specification document still needs a rewrite to match ANT as it really is now. Security gates S1.4, S1.5, and S1.6 remain open. No mainnet work.
