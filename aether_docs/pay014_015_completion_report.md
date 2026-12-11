AETHER NETWORK
PAY 014 and PAY 015 completion report
Dec 11 2026, verified on real Bitcoin Core regtest

1 What was built
1 PAY 014, custody architecture and independent key control roles, in pay014_015 custody.py.
2 PAY 015, recovery architecture, encrypted backups, recovery checkpoints, retirement floors and verified restoration, in pay014_015 recovery.py.
3 Full two operator proof orchestrator, in pay014_015 run_pay014_015_proof.py.
4 Unit tests, 24 tests, in pay014_015 test_pay014_015.py.

2 Governing direction
AETHER NETWORK is our own Bitcoin network. Each operator runs a Bitcoin Core node plus an AETHER node. The AETHER node wraps around the Bitcoin Core node. No other node type is used. No central CRYPTOLAB custody or recovery dependency. Every operator controls its own custody and recovery independently. Regtest only. No mainnet funds. No mainnet. No production signing.

3 PAY 014 design
1 Roles. Buyer, merchant, merchant close signer, receipt signer, recovery custodian, recovery approver, recovery broadcaster, independent floor witness, retirement anchor. Each operator owns the recovery roles for its own floor with independent keys, plus its own payment roles. Operator A owns buyer, recovery custodian, recovery approver, recovery broadcaster, independent floor witness, retirement anchor. Operator B owns merchant, merchant close signer, receipt signer, recovery custodian, recovery approver, recovery broadcaster, independent floor witness, retirement anchor. Only cross operator payment roles are exchanged as peer keys. Recovery roles are never exchanged, so no operator can sign for another operator floor.
2 Signing. Each role holds its own secp256k1 keypair, generated with OpenSSL. Public fingerprints are the first 16 hex characters of SHA256 of the PEM public key. All 14 owned role fingerprints across both operators are distinct.
3 Authorization. A record is signed by the acting role and verified against the key of that role only. authorize requires exactly the listed roles, a fresh nonce, and an unexpired record. Replay, expiry, missing signature, wrong role, tampered record, and cross role confusion all fail closed.
4 Spend gate. A spend is only authorized when the buyer role and the merchant close signer role both sign the same spend record. Buyer only and close signer only are both refused. No single role may bypass signing or recovery.
5 Receipt gate. Receipts are signed by the receipt signer role only. An invoice signed by the buyer key and a receipt signed by the merchant role are both refused.
6 Backup approval gate. A backup is only approved when the approver key differs from the custodian key. A custodian cannot approve its own backup.
7 Failure policy. All uncertain states fail closed. No silent fallback. No role may bypass another role.

4 PAY 015 design
1 Encryption. Backups are encrypted with AES 256 CBC through the OpenSSL command line, with PBKDF2 and salt. Each state is encrypted twice, once per independent backup key, and each copy is stored separately with its own digest. Passphrase files are stored with 0600 permissions. Keys are held by independent roles, never by a central server.
2 Checkpoint. A checkpoint records epoch, sequence, state digest, copy digests, previous checkpoint digest, witness acknowledgement, and a timestamp. Registration requires a custodian signature, an approver signature, and a witness acknowledgement, all on the same record, plus the correct sequence and the correct previous digest chain.
3 Recovery floor. The floor records current epoch, next permitted sequence, last checkpoint digest, retired epochs, and applied sequences. It is persisted in floor.json. It verifies the chain before accepting a checkpoint.
4 Retirement. Retiring an epoch requires the retirement anchor signature and a witness acknowledgement. Retirement advances the current epoch by one and resets the next permitted sequence to 1. A checkpoint from a retired epoch can never be registered or restored again.
5 Verified restoration. Restore checks the epoch is not retired, the sequence was not already applied, both backup copies decrypt, both copies agree with each other, both copy digests match the checkpoint, the witness acknowledgement verifies, and the restored state digest matches the checkpoint. Any check that fails refuses the restore. The sequence is marked applied only after a successful restore.
6 Backup rotation. After a restore, the old epoch is retired and a new epoch begins, so a restored checkpoint cannot be replayed.

5 Integration proof on real Core regtest
The proof was run from a clean start with the official Bitcoin Core 31.1 binary, version v31.1.0, SHA256 verified. Two independent operators, each with its own Bitcoin Core regtest node and its own AETHER node. Core A RPC 18453 P2P 18454. Core B RPC 19453 P2P 19454. AETHER peer 17011 and 17012, control 18011 and 18012. The full log is logs pay014_015_proof_full.log. The summary is logs pay014_015_summary.json.
1 Step 1. Custody stores created, 14 owned role fingerprints distinct of 14.
2 Step 2 to 4. Core nodes started and RPC ready, block counts A 0 B 0.
3 Step 5. Wallets operator_a and operator_b created.
4 Step 6. 101 blocks mined to operator A in batches of 20. Block heights A 101 B 101. Core balances before payments A 5000000000 sats B 0 sats.
5 Step 7. AETHER node processes started. Node ids A 9f3a55656b465071 B b41deca28ea81db2.
6 Step 8. Hello exchange both ways, ok.
7 Step 9. PAY 014 negative tests, all failed closed. Buyer only spend refused. Invoice signed by buyer key refused as merchant. Receipt signed by merchant role refused.
8 Step 10. PAY 014 gated payment 1, 50000 sats A to B. Buyer request, merchant invoice, spend authorized by buyer plus merchant close signer, sent on Core, receipt signed by receipt signer after Core verification. Payment verified by both operators. Txid 6a89e289b2d4cfdce3f780574fa9aa54800fff0b9cbe369ea3ff64c9e24277f4. Block 102. Block hash 6b789ca245bc2f43f421794811f612ad7f6725305c4af18a799efc61a7e00ba8. Balances after payment 1 A 9999949859 sats B 50000 sats.
9 Step 11. PAY 015 checkpoint epoch 1 sequence 1 for both operators. A state digest 8d3da6e83cefdc21. B state digest af582e912d630d98.
10 Step 12. PAY 014 gated payment 2, 10000 sats A to B. Same gate as payment 1. Txid a9d34068fc55cb4122131aa54c03efdaaf87da2326b513e58d4186ed0cca6f61. Block 103. Block hash 6c66abf866625eb3a628443d546ea29d14f90bfd47450e4f1915570d7ab05814. Balances after payment 2 A 14999939718 sats B 60000 sats.
11 Step 13. PAY 015 checkpoint epoch 1 sequence 2 for both operators. A state digest 25aa4b729ae466cb. B state digest fc68602c0da9cd36.
12 Step 14. Corrupted checkpoint refused. Custodian copy digest mismatch, corrupted backup refused.
13 Step 15. Wrong key refused. Backup decryption failed, wrong key or corrupted backup.
14 Step 16. Node stop, restart, state persists. A restarted, hello ok again.
15 Step 17. Data loss, delete state, restore from encrypted backups. Restored state has payments 2 and balance 14999939718 sats. Node restarted, state call shows both payments.
16 Step 18. Replayed checkpoint refused. Replay of the checkpoint already applied was refused.
17 Step 19. Retire epoch 1, then retired epoch reuse refused. Checkpoint epoch retired, restore refused.
18 Step 20. New epoch 2 checkpoint after retirement, floor continues. Epoch 2 sequence 1 registered, state digest 448ababe3644a541.
19 Step 21. Full restart, stop both Core and AETHER nodes, restart, reverify. Block heights after restart A 103 B 103. Both payments reverified from Core. Balances after restart A 14999939718 sats B 60000 sats.
20 Result. PAY 014 PAY 015 PROOF PASS. Exit 0.

6 Unit tests
File pay014_015 test_pay014_015.py, 24 tests, all passed.
1 14 custody tests. Distinct fingerprints, sign and verify round trip, buyer only authorization, wrong role refused, tampered record refused, replay nonce refused, expired refused, missing signature refused, cross role confusion refused, spend needs both buyer and close signer, close signer only refused, backup approval needs a different key from the custodian, broadcast, and retire.
2 10 recovery tests. Backup and restore round trip, corrupted copy refused, wrong key refused, replayed checkpoint refused, retired epoch restore refused, invalid witness acknowledgement refused, sequence gap refused, previous digest mismatch refused, tampered state digest refused, and checkpoint chain second sequence.
Command. python3 test_pay014_015.py
Result. Ran 24 tests in 9.629 seconds. OK.
Log. logs test_pay014_015.log.

7 Failure tests in the proof
10 failure cases, all passed.
1 Buyer only spend refused.
2 Invoice signed by buyer refused.
3 Receipt signed by merchant refused.
4 Corrupted checkpoint refused.
5 Wrong key refused.
6 Node stop restart.
7 Data loss restore.
8 Replayed checkpoint refused.
9 Retired epoch reuse refused.
10 Full restart reverify.

8 Environment and versions
1 Python 3.12.3.
2 OpenSSL 3.0.13.
3 Bitcoin Core daemon version v31.1.0, official release binary, downloaded from bitcoincore.org, SHA256 verified OK, digest b80d9c3e04da78fb6f0569685673418cf686fadba9042d926d13fb87ff503f9e.
4 Binary stored in the workspace at bitcoin_core_binary, so a host reboot cannot wipe it. Earlier the binary was in tmp and a host reboot at 01:19 UTC wiped it. It was downloaded again and verified again before the proof ran.
5 GPG verification could not be completed. The keyserver did not return the signing key. Signing key is F2CFC4ABD0B99D837EEBB7D09B79B45691DB4173, issuer seb.kung@gmail.com. Keyserver receive failed with server indicated a failure. This limit is the same as in Milestone 2.
6 No cryptography module and no pycryptodome module in this environment, so encrypted backups use the OpenSSL command line, AES 256 CBC with PBKDF2.

9 Bugs found and fixed during the run
1 Cross operator signature verification. The first design verified every signature against a local key, so a merchant signature failed on operator A. Fixed by adding owned roles, peer key registration that refuses to replace a locally owned role, and verification that uses the local key for owned roles and the registered peer key for peer roles.
2 Role ownership split. The first split gave operator B no recovery custodian or recovery approver, so operator B could not register its own floor. Fixed by giving both operators their own recovery custodian, recovery approver, recovery broadcaster, independent floor witness, and retirement anchor, each with independent keys. Peer key exchange now skips any role the receiving store owns itself.
3 State response shape. The proof checked the control state call for type ok, but the node returns type state for that call. Fixed to check type state and read payments directly.
4 Binary wiped by host reboot. The host rebooted at 01:19 UTC during the proof rerun and wiped tmp, including the Bitcoin Core binary. Fixed by moving the binary to a persistent workspace location and updating both proof scripts to use it.

10 What is not done
1 Revised V3 specification document. The addendum in reports v3_specification_correction.md states the new direction, but the 16 page V3 specification PDF itself is not yet rewritten.
2 Security gates S1.4, S1.5, and S1.6 are still open. They need independent verification, building on PAY 014 and PAY 015.
3 L402, MPP, x402 adapter, and pi402 concepts are not implemented yet.
4 Agent economy and spending firewall are not implemented yet.
5 Liquidity and routing intelligence beyond direct payment are not implemented yet.
6 Multihop routing is on hold.
7 Independent audit is required before production use of the new signing.
8 GPG verification of the Bitcoin Core release is uncompleted. SHA256 is verified.
9 Mainnet readiness is not established. Everything so far is regtest only.
10 GitHub repo push. The repo AETHER_NETWORK does not exist yet. Creation was attempted Dec 11 2026 and the approval card timed out with approval expired, so no repo was created and no commit was pushed. The push waits on Zenas approval of the GitHub create repository card. The export tree is ready in the workspace and the push evidence file in the package records the attempt and the retry path.

11 Evidence
1 Code. pay014_015 custody.py, pay014_015 recovery.py, pay014_015 run_pay014_015_proof.py, pay014_015 test_pay014_015.py.
2 Unit test log. logs test_pay014_015.log, 24 of 24 passed.
3 Proof log. logs pay014_015_proof_full.log, PAY 014 PAY 015 PROOF PASS, exit 0.
4 Proof summary. logs pay014_015_summary.json, result PASS, both payment txids, block heights, balances, and all 10 failure cases.
5 Package. AETHER PAY014 PAY015 Package zip in your files, containing this report, the corrected readme, the code and tests, the proof logs, and the push evidence.
