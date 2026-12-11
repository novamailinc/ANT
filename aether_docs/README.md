# AETHER NETWORK custody and recovery reference

This directory is AETHER NETWORK code, not ANT code. It is a reference
copy of the PAY 014 and PAY 015 work, implemented and verified on
real Bitcoin Core regtest on Dec 11 2026, before the ANT template
copy. Do not mix it with the ANT template code in the rest of this
repo. The ANT template code is a fork for ANT. This directory is
our own AETHER work.

1 PAY 014 custody, in custody.py. Nine roles with independent
secp256k1 keys. A spend is authorized only when the buyer role and
the merchant close signer role both sign the same spend record.
Receipts are signed by the receipt signer role only. Backup
approval needs a different key from the custodian key.

2 PAY 015 recovery, in recovery.py. AES 256 CBC encrypted backups
through OpenSSL with PBKDF2, two independent copies per state,
each with its own digest. Checkpoints chained by digest with
custodian, approver, and witness signatures. A recovery floor
records current epoch, state digest, copy digests, previous
checkpoint, next permitted sequence, retirement marker, and
witness acknowledgement. Retirement needs the retirement anchor
plus witness. Verified restoration checks epoch, digests, witness,
and retirement before restoring, and refuses a retired or tampered
checkpoint.

3 Tests, in test_pay014_015.py. Unit tests 24 of 24 passed.
Proof, in run_pay014_015_proof.py. Integration proof 21 steps,
all passed, with two payments on real Core regtest, and 10 of 10
failure cases passed. Full details are in
pay014_015_completion_report.md in this directory.

4 Regtest only. No mainnet funds. No central CRYPTOLAB custody
or recovery dependency. Every operator controls its own custody
and recovery independently.
