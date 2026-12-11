"""PAY 015 recovery architecture for AETHER NETWORK.
Encrypted backups, recovery checkpoints, retirement floors, verified restoration.
Regtest only. No real funds. No mainnet. No production signing.
No central custody or recovery dependency. Every operator controls its own
custody and recovery independently, with independent roles and independent keys.
All uncertain states fail closed. A retired or tampered checkpoint is refused.
Uses only Python standard library plus OpenSSL command line tools for
AES 256 CBC encryption with PBKDF2, and for secp256k1 signatures through
the custody store. Private key material and backup passphrases are never
written to logs and never sent on the network.
"""
import hashlib
import json
import os
import secrets
import subprocess
import time

GENESIS_DIGEST = "genesis"


class RecoveryError(Exception):
    pass


def sha256_hex(data):
    if isinstance(data, str):
        data = data.encode("utf-8")
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"))


def make_passphrase_file(path):
    if os.path.exists(path):
        return path
    with open(path, "w", encoding="utf-8") as f:
        f.write(secrets.token_hex(32))
    os.chmod(path, 0o600)
    return path


def encrypt_file(plain_path, cipher_path, passphrase_path):
    r = subprocess.run(
        ["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-salt",
         "-in", plain_path, "-out", cipher_path, "-pass", "file:" + passphrase_path],
        capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise RecoveryError("backup encryption failed: " + r.stderr[:200])


def decrypt_file(cipher_path, plain_path, passphrase_path):
    r = subprocess.run(
        ["openssl", "enc", "-d", "-aes-256-cbc", "-pbkdf2",
         "-in", cipher_path, "-out", plain_path, "-pass", "file:" + passphrase_path],
        capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise RecoveryError("backup decryption failed, wrong key or corrupted backup")
    return plain_path


def state_digest(state):
    return sha256_hex(canonical(state))


def build_checkpoint(epoch, sequence, previous_digest, state, node_id, balance_sats):
    digest = state_digest(state)
    return {
        "epoch": int(epoch),
        "sequence": int(sequence),
        "previous_digest": previous_digest,
        "state_digest": digest,
        "copy_digest_custodian": "",
        "copy_digest_approver": "",
        "created_utc": time.strftime("%Y %m %d %H %M %S UTC", time.gmtime()),
        "node_id": node_id,
        "payments_count": len(state.get("payments", [])),
        "balance_sats": int(balance_sats),
        "retirement_marker": False,
        "witness_ack": None,
    }


class RecoveryFloor:
    """The recovery floor for one operator. Persisted in floor.json.
    It records the current epoch, the next permitted sequence, the last
    checkpoint digest, retired epochs, applied sequences, and all checkpoints.
    A checkpoint is only trusted when it is registered here with custodian,
    approver, and witness signatures, and when its chain links correctly.
    """

    def __init__(self, base_dir, operator_name):
        self.base_dir = base_dir
        self.operator_name = operator_name
        os.makedirs(base_dir, exist_ok=True)
        self.floor_path = os.path.join(base_dir, "floor.json")
        self.floor = {
            "operator": operator_name,
            "current_epoch": 1,
            "next_permitted_sequence": 1,
            "last_checkpoint_digest": GENESIS_DIGEST,
            "retired_epochs": [],
            "applied_sequences": [],
            "checkpoints": [],
        }
        if os.path.exists(self.floor_path):
            with open(self.floor_path, "r", encoding="utf-8") as f:
                loaded = json.load(f)
            if loaded.get("operator") == operator_name:
                self.floor = loaded
                for k in ("retired_epochs", "applied_sequences", "checkpoints"):
                    self.floor.setdefault(k, [])

    def _save(self):
        tmp = self.floor_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(self.floor, f, indent=2, sort_keys=True)
        os.replace(tmp, self.floor_path)

    def create_backup(self, state, checkpoint, custodian_pass_path, approver_pass_path):
        """Encrypt the state twice, once per independent backup key.
        Writes two cipher files and fills in the copy digests on the checkpoint.
        Returns the paths of the two cipher files.
        """
        plain_path = os.path.join(self.base_dir, "plain_tmp.json")
        with open(plain_path, "w", encoding="utf-8") as f:
            f.write(canonical(state))
        tag = "epoch_" + str(checkpoint["epoch"]) + "_seq_" + str(checkpoint["sequence"])
        cust_path = os.path.join(self.base_dir, "backup_" + tag + ".custodian.enc")
        appr_path = os.path.join(self.base_dir, "backup_" + tag + ".approver.enc")
        try:
            encrypt_file(plain_path, cust_path, custodian_pass_path)
            encrypt_file(plain_path, appr_path, approver_pass_path)
        finally:
            try:
                os.unlink(plain_path)
            except OSError:
                pass
        with open(cust_path, "rb") as f:
            checkpoint["copy_digest_custodian"] = sha256_hex(f.read())
        with open(appr_path, "rb") as f:
            checkpoint["copy_digest_approver"] = sha256_hex(f.read())
        return cust_path, appr_path

    def register_checkpoint(self, checkpoint, custodian_sig, approver_sig, witness_ack,
                            custodian_verifier, approver_verifier, witness_verifier):
        """Register a checkpoint on the floor. All checks must pass.
        custodian_verifier, approver_verifier, and witness_verifier are
        callables of the form verify(role, record, signature) returning
        a pair of ok and reason. Fail closed on any failure.
        """
        if checkpoint.get("retirement_marker"):
            raise RecoveryError("checkpoint carries a retirement marker, refused")
        if int(checkpoint.get("epoch", 0)) != int(self.floor["current_epoch"]):
            raise RecoveryError("checkpoint epoch does not match current epoch")
        if int(checkpoint["epoch"]) in self.floor["retired_epochs"]:
            raise RecoveryError("checkpoint epoch is retired, refused")
        if int(checkpoint.get("sequence", 0)) != int(self.floor["next_permitted_sequence"]):
            raise RecoveryError("checkpoint sequence is not the next permitted sequence")
        if checkpoint.get("previous_digest") != self.floor["last_checkpoint_digest"]:
            raise RecoveryError("checkpoint previous digest does not match floor chain")
        if not checkpoint.get("state_digest"):
            raise RecoveryError("checkpoint has no state digest")
        if not checkpoint.get("copy_digest_custodian") or not checkpoint.get("copy_digest_approver"):
            raise RecoveryError("checkpoint has no copy digests")
        ok, why = custodian_verifier("recovery_custodian", checkpoint, custodian_sig)
        if not ok:
            raise RecoveryError("custodian signature invalid: " + why)
        ok, why = approver_verifier("recovery_approver", checkpoint, approver_sig)
        if not ok:
            raise RecoveryError("approver signature invalid: " + why)
        if not witness_ack:
            raise RecoveryError("missing witness acknowledgement")
        ack_record = witness_ack.get("record", {})
        if ack_record.get("checkpoint_digest") != checkpoint["state_digest"]:
            raise RecoveryError("witness ack does not match checkpoint digest")
        if ack_record.get("epoch") != checkpoint["epoch"]:
            raise RecoveryError("witness ack epoch mismatch")
        ok, why = witness_verifier("independent_floor_witness", ack_record, witness_ack.get("signature", ""))
        if not ok:
            raise RecoveryError("witness ack signature invalid: " + why)
        checkpoint = dict(checkpoint)
        checkpoint["witness_ack"] = witness_ack
        self.floor["checkpoints"].append(checkpoint)
        self.floor["last_checkpoint_digest"] = checkpoint["state_digest"]
        self.floor["next_permitted_sequence"] = int(checkpoint["sequence"]) + 1
        self._save()
        return checkpoint

    def retire_epoch(self, epoch, retirement_record, anchor_sig, witness_ack,
                     anchor_verifier, witness_verifier):
        """Retire an epoch. Requires the retirement anchor signature and a
        witness acknowledgement. Once retired, no checkpoint from that epoch
        can ever be restored. The current epoch advances by one.
        """
        epoch = int(epoch)
        if epoch in self.floor["retired_epochs"]:
            raise RecoveryError("epoch already retired")
        if epoch > int(self.floor["current_epoch"]):
            raise RecoveryError("cannot retire a future epoch")
        if retirement_record.get("epoch") != epoch:
            raise RecoveryError("retirement record epoch mismatch")
        if retirement_record.get("action") != "retire_epoch":
            raise RecoveryError("retirement record action mismatch")
        ok, why = anchor_verifier("retirement_anchor", retirement_record, anchor_sig)
        if not ok:
            raise RecoveryError("retirement anchor signature invalid: " + why)
        if not witness_ack:
            raise RecoveryError("missing witness acknowledgement for retirement")
        ack_record = witness_ack.get("record", {})
        if ack_record.get("epoch") != epoch:
            raise RecoveryError("retirement witness ack epoch mismatch")
        ok, why = witness_verifier("independent_floor_witness", ack_record, witness_ack.get("signature", ""))
        if not ok:
            raise RecoveryError("retirement witness ack signature invalid: " + why)
        self.floor["retired_epochs"].append(epoch)
        self.floor["current_epoch"] = epoch + 1
        self.floor["next_permitted_sequence"] = 1
        self._save()
        return {"retired_epoch": epoch, "current_epoch": self.floor["current_epoch"]}

    def verify_restore(self, checkpoint, custodian_cipher, approver_cipher,
                       custodian_pass_path, approver_pass_path, witness_verifier):
        """Verify and perform a restoration from two encrypted backup copies.
        Returns the restored state dict on success. Raises RecoveryError
        and changes nothing on any failure. Fail closed.
        """
        epoch = int(checkpoint.get("epoch", 0))
        sequence = int(checkpoint.get("sequence", 0))
        if epoch in self.floor["retired_epochs"]:
            raise RecoveryError("checkpoint epoch is retired, restore refused")
        if checkpoint.get("retirement_marker"):
            raise RecoveryError("checkpoint carries a retirement marker, restore refused")
        key = str(epoch) + ":" + str(sequence)
        if key in self.floor["applied_sequences"]:
            raise RecoveryError("checkpoint sequence already applied, replay refused")
        if not os.path.exists(custodian_cipher) or not os.path.exists(approver_cipher):
            raise RecoveryError("backup copy missing, restore refused")
        with open(custodian_cipher, "rb") as f:
            if sha256_hex(f.read()) != checkpoint.get("copy_digest_custodian"):
                raise RecoveryError("custodian copy digest mismatch, corrupted backup refused")
        with open(approver_cipher, "rb") as f:
            if sha256_hex(f.read()) != checkpoint.get("copy_digest_approver"):
                raise RecoveryError("approver copy digest mismatch, corrupted backup refused")
        witness_ack = checkpoint.get("witness_ack")
        if not witness_ack:
            raise RecoveryError("checkpoint has no witness acknowledgement")
        ack_record = witness_ack.get("record", {})
        if ack_record.get("checkpoint_digest") != checkpoint["state_digest"]:
            raise RecoveryError("witness ack does not match checkpoint digest")
        ok, why = witness_verifier("independent_floor_witness", ack_record, witness_ack.get("signature", ""))
        if not ok:
            raise RecoveryError("witness ack signature invalid: " + why)
        plain_c = os.path.join(self.base_dir, "restore_tmp_c.json")
        plain_a = os.path.join(self.base_dir, "restore_tmp_a.json")
        try:
            decrypt_file(custodian_cipher, plain_c, custodian_pass_path)
            decrypt_file(approver_cipher, plain_a, approver_pass_path)
            with open(plain_c, "r", encoding="utf-8") as f:
                text_c = f.read()
            with open(plain_a, "r", encoding="utf-8") as f:
                text_a = f.read()
            if text_c != text_a:
                raise RecoveryError("backup copies disagree, restore refused")
            state = json.loads(text_c)
            if state_digest(state) != checkpoint.get("state_digest"):
                raise RecoveryError("restored state digest mismatch, restore refused")
        except json.JSONDecodeError:
            raise RecoveryError("restored backup is not valid state, restore refused")
        finally:
            for p in (plain_c, plain_a):
                try:
                    os.unlink(p)
                except OSError:
                    pass
        self.floor["applied_sequences"].append(key)
        self._save()
        return state
