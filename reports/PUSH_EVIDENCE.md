# ANT Push Evidence

1 Backup before delete
AETHER_NETWORK repo, 2 commits, 27 files, 273862 bytes, was backed up before delete. Local backup at ~/workspace/aether_export, 27 files, 273862 bytes, verified with find and du. Zip backup at ~/workspace/your_files/AETHER_PAY014_PAY015_Package.zip, 33 entries, testzip clean, no bad file. Backup location is recorded here before any delete.

2 Delete of AETHER_NETWORK
Delete was ordered by Zenas. Delete used the GitHub REST API with the custom.github credential, DELETE /repos/novamailinc/AETHER_NETWORK. Result was 204, no content. Verification after delete: GET /repos/novamailinc/AETHER_NETWORK returned 404, and MCP search for AETHER_NETWORK under novamailinc returned total count 0. Local workspace files were not deleted, only the GitHub repo.

3 Copy of LND
Source was ~/workspace/aether/foundations/lnd, 45M, head 40c563faa7c08156e11b64cbdd635981b78c52ab, from https://github.com/lightningnetwork/lnd. Copy destination is ~/workspace/ant, 37M, 2629 files, excluding the source git history. No code was run, built, or executed from the source clone before the copy. The copy is for editing only.

4 ANT repo creation
New public repo ANT was created with the GitHub REST API using the custom.github credential, POST /user/repos. Result was 201. Repo id is 1492245625. Full name is novamailinc/ANT. URL is https://github.com/novamailinc/ANT. Branch is main. The MCP create_repository path was not used, because it failed before with 403 Resource not accessible by integration.

5 Push, core files
MCP push_files failed for ANT. First attempt with a 10.9 MB chunk failed with HTTP 413 request body too large. Second attempt with a 4.0 MB chunk failed with 403 Resource not accessible by integration on POST git/trees. The reason is the Muse GitHub App is not selected for the ANT repo, so the App token cannot create a tree in it. The full 2624 file tree, 31.9 MB of UTF 8 content, cannot be pushed in one MCP snapshot, because the limit is 2000 files and 16 MiB, and the App access is blocked for this repo.
Core files were pushed instead with the GitHub REST API using the custom.github credential, Contents API, one file per commit. Files pushed are README.md, LICENSE, go.mod, aether/identity.go, aether/identity_test.go, aether_docs/README.md, aether_docs/custody.py, aether_docs/recovery.py, aether_docs/test_pay014_015.py, aether_docs/pay014_015_completion_report.md, reports/ANT_RENAME_REPORT.md, reports/ANT_NETWORK_IDENTITY_REPORT.md, config.go, and ant.go. That is 14 files. Latest commit is d55de20134f4297b0d58da3fa7cadb42370dc369, message ANT README with fork notice, date Dec 11 2026. Verification by live read: list_commits on ANT returns commits, and README.md now exists with the fork notice.
Full tree push is incomplete and blocked by the App selection and by the snapshot size limit. The full renamed tree is in the zip package delivered with this work, at ~/workspace/your_files/ANT_Template_Package.zip. To finish the full push, select the ANT repo for the Muse GitHub App, then push in small chunks, or push with the Git Data API in batches.

6 Tests
Go tests in aether/identity_test.go, 5 tests, all passed, with Go 1.23.0. Go vet on ./aether/ passed with exit 0. Python tests in aether_docs/test_pay014_015.py, 24 tests, all passed in 12.324s, OK, with a later rerun in 55.186s, OK. Full ant binary build, go build ./cmd/ant, with GOTMPDIR in the workspace because /tmp is a 512M tmpfs that ran out of space on the first attempt, completed with exit 0, binary 112M at /tmp/ant_test_build, Dec 11 2026 06:18 UTC, log logs/ant_build.log. The first build also completed with exit 0 but the binary panicked at startup in file_lightning_proto_init, slice bounds out of range, because the rename had corrupted the protobuf raw descriptor strings in generated files. The generated files were restored to upstream byte content with only import block paths renamed, and lnrpc.AETHER references in non generated files were reverted to lnrpc.Lightning, and the binary was rebuilt. After the rebuild, the binary runs: /tmp/ant_test_build --version prints ant_test_build version 0.21.99 beta commit=, exit 0, and --help shows antdir, /root/.ant, and ant.conf, exit 0, log logs/ant_version_check.log. No connection to the public Lightning Network was made in any test.

7 Incomplete
1 Full internal identifier refactor is not done.
2 Full tree push to GitHub is not done, core files only, see section 5.
3 Three operator test is not done.
4 Cipher seed banner still says LND, because it is part of the wallet format.
5 Protobuf service name stays Lightning in generated files, see the rename report, because renaming it corrupts the descriptor.

8 Full tree push, Dec 11 2026
Live head before the push was 4fa80dba97c2b021083ac16a81fe7ab533d71a48, message ANT update reports/PUSH_EVIDENCE.md, date Dec 11 2026 06:19:13 UTC, read live with list_commits before any write.
Push used the Git Data API with the custom.github credential through the surrogate helpers, restricted to api.github.com. No MCP push_files call was used.
Local tree inventoried at 5757 files, 83512838 bytes, excluding __pycache__, *.pyc, and .git. One directory on disk, aether_docs/__pycache__, holds only excluded files, so the push created 470 trees, not 471.
Blobs were created first for 150 files larger than 100 KB, including the two files larger than 1 MB, bitcoin_core/src/node/data/ip_asn.dat at 1582208 bytes and bitcoin_core/src/secp256k1/src/precomputed_ecmult.c at 2409168 bytes. Each directory became one tree call, bottom up, parents referencing child trees by sha. Any tree request that would have exceeded 3 MB was shrunk by converting its largest inline files to blobs first.
New commit b337e49a70bf29acde57a0fff81f2131f04d4d1a, message ANT full tree with Bitcoin Core Layer 1 and large amount limits, parent 4fa80dba97c2b021083ac16a81fe7ab533d71a48, created Dec 11 2026 09:20:16 UTC. Main ref updated to the new commit, HTTP 200.
Total API calls 619, rate limit remaining 4375 at the end, well inside the 5000 per hour budget.
Interruptions during the push, all recovered by resume from saved state, no work repeated: 1 a remote end closed connection without response at call 347, 2 a depth ordering bug that tried to build the root tree before its top level child trees, fixed by sorting directories by component count, 3 the host service restart at about 09:17 UTC killed the background process at call 562 with no error, relaunched and resumed.
Verification live after the push: 1 list_commits on main returns head b337e49a70bf29acde57a0fff81f2131f04d4d1a with the commit message above. 2 Recursive tree read of the head returns 5757 blobs and 469 subtrees, not truncated, 0 files missing, 0 extra files, exact match with the local inventory. 3 Blob shas for both files larger than 1 MB match the blobs created during the push. 4 Content read back by sha256 matches the local file for README.md size 6144, aether/identity.go size 2681, bitcoin_core/README_AETHER.md size 1516, ant.go size 44159, config.go size 107909.
URL is https://github.com/novamailinc/ANT, commit URL is https://github.com/novamailinc/ANT/commit/b337e49a70bf29acde57a0fff81f2131f04d4d1a.
Push script and logs are kept outside the pushed tree at ~/workspace/ant_push/push_ant.py, push.log, state.json, inventory.json, verify_ant.py, verify.json.
Note: the version of this file on GitHub at the main commit above is the version before this section was added. This section was pushed as a followup commit, see section 9.

9 Followup commit for this evidence file, Dec 11 2026
The evidence file with section 8 was pushed as one small followup commit using base_tree, so only this file changed. New commit 5b98417586170ea27a5c1de0d72a2e2fcc2a89e5, message ANT push evidence for full tree commit, parent b337e49a70bf29acde57a0fff81f2131f04d4d1a, created Dec 11 2026 09:21:35 UTC. Main ref updated to the new commit, HTTP 200. Live check after the push: list_commits on main returns head 5b98417586170ea27a5c1de0d72a2e2fcc2a89e5, and the evidence file read back from GitHub is 7546 bytes and contains section 8 and the main commit hash.
This section 9 was written after the followup push, so it exists only in the local copy of this file. The copy on GitHub ends at section 8. Both commit hashes for the full push are b337e49a70bf29acde57a0fff81f2131f04d4d1a for the tree and 5b98417586170ea27a5c1de0d72a2e2fcc2a89e5 for this evidence file.

10 Deep audit full tree push, Dec 11 2026
Deep audit ordered by Zenas: full internal rename, settlement safety fixes, mainnet guard, regtest proof. Push uses the same Git Data API path with the custom.github credential, fresh state in ~/workspace/ant_push_deep, script push_ant_deep.py. The previous state in ~/workspace/ant_push was not reused, because it would have returned stale blob and tree shas for changed files. The .gotmp build cache directory is excluded from the inventory. Commit message: ANT deep audit full rename, AETHER identity, settlement safety fixes and regtest proof. Parent is the live main head at push time. New commit hash, file count and live verification are recorded here after the push completes.
