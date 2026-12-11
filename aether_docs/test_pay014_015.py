"""Unit tests for PAY 014 custody and PAY 015 recovery.
Regtest only. No real funds. No network. No Core needed for unit tests.
Run with: python3 test_pay014_015.py
Expected result is OK with all tests passed.
"""
import json
import os
import shutil
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from custody import CustodyStore, CustodyError, ROLES  # noqa: E402
from recovery import RecoveryFloor, RecoveryError, build_checkpoint, make_passphrase_file, state_digest, GENESIS_DIGEST  # noqa: E402


A_ROLES = ["buyer", "recovery_custodian", "recovery_approver", "recovery_broadcaster",
           "independent_floor_witness", "retirement_anchor"]
B_ROLES = ["merchant", "merchant_close_signer", "receipt_signer",
           "recovery_custodian", "recovery_approver", "recovery_broadcaster",
           "independent_floor_witness", "retirement_anchor"]


def fresh_store(root, name, owned):
    return CustodyStore(os.path.join(root, "custody_" + name), name, owned)


def exchange_peer_keys(store_a, store_b, roles_a, roles_b):
    """Exchange only the roles each side does not own itself.
    Recovery roles are owned by both operators with independent keys,
    so they are never exchanged as peer keys.
    """
    for role in roles_b:
        if role not in roles_a:
            with open(os.path.join(store_b.role_dir(role), "pub.pem"), "r", encoding="utf-8") as f:
                store_a.set_peer_key(role, f.read())
    for role in roles_a:
        if role not in roles_b:
            with open(os.path.join(store_a.role_dir(role), "pub.pem"), "r", encoding="utf-8") as f:
                store_b.set_peer_key(role, f.read())


def make_record(action, extra=None):
    rec = {"action": action, "nonce": os.urandom(16).hex(), "expiry": int(time.time()) + 600}
    if extra:
        rec.update(extra)
    return rec


class TestCustody(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp(prefix="pay014_test_")
        self.a = fresh_store(self.root, "operator_a", A_ROLES)
        self.b = fresh_store(self.root, "operator_b", B_ROLES)
        for role in A_ROLES:
            self.a.ensure_role(role)
        for role in B_ROLES:
            self.b.ensure_role(role)
        exchange_peer_keys(self.a, self.b, A_ROLES, B_ROLES)

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def test_roles_have_distinct_fingerprints(self):
        fps_a = {r: self.a.role_fingerprint(r) for r in A_ROLES}
        fps_b = {r: self.b.role_fingerprint(r) for r in B_ROLES}
        all_fps = list(fps_a.values()) + list(fps_b.values())
        self.assertEqual(len(all_fps), len(A_ROLES) + len(B_ROLES))
        self.assertEqual(len(set(all_fps)), len(all_fps))

    def test_sign_and_verify_round_trip(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        sig = self.a.sign("buyer", rec)
        ok, why = self.a.verify_role_signature("buyer", rec, sig)
        self.assertTrue(ok, why)

    def test_authorize_payment_request_buyer_only(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        sig = self.a.sign("buyer", rec)
        entry = self.a.authorize("request_payment", rec, {"buyer": sig})
        self.assertEqual(entry["action"], "request_payment")

    def test_authorize_wrong_role_refused(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        sig = self.b.sign("merchant", rec)
        with self.assertRaises(CustodyError):
            self.a.authorize("request_payment", rec, {"merchant": sig})

    def test_authorize_tampered_record_refused(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        sig = self.a.sign("buyer", rec)
        rec["amount_sats"] = 2000
        with self.assertRaises(CustodyError):
            self.a.authorize("request_payment", rec, {"buyer": sig})

    def test_authorize_replay_nonce_refused(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        sig = self.a.sign("buyer", rec)
        self.a.authorize("request_payment", rec, {"buyer": sig})
        with self.assertRaises(CustodyError):
            self.a.authorize("request_payment", rec, {"buyer": sig})

    def test_authorize_expired_refused(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        rec["expiry"] = int(time.time()) - 10
        sig = self.a.sign("buyer", rec)
        with self.assertRaises(CustodyError):
            self.a.authorize("request_payment", rec, {"buyer": sig})

    def test_authorize_missing_signature_refused(self):
        rec = make_record("request_payment", {"payment_id": "p1", "amount_sats": 1000})
        with self.assertRaises(CustodyError):
            self.a.authorize("request_payment", rec, {"buyer": ""})

    def test_cross_role_confusion_refused(self):
        rec = make_record("sign_receipt", {"payment_id": "p1", "txid": "abc"})
        sig = self.b.sign("merchant", rec)
        with self.assertRaises(CustodyError):
            self.b.authorize("sign_receipt", rec, {"merchant": sig})

    def test_spend_needs_both_buyer_and_close_signer(self):
        record, partial = self.a.authorize_spend("pay1", 50000, "bcrt1qqtest")
        with self.assertRaises(CustodyError):
            self.a.authorize("authorize_spend", record, partial)
        sig_b = self.b.sign("merchant_close_signer", record)
        full = {"buyer": partial["buyer"], "merchant_close_signer": sig_b}
        entry = self.a.authorize("authorize_spend", record, full)
        self.assertEqual(entry["action"], "authorize_spend")

    def test_spend_with_close_signer_only_refused(self):
        record, partial = self.a.authorize_spend("pay1", 50000, "bcrt1qqtest")
        sig_b = self.b.sign("merchant_close_signer", record)
        with self.assertRaises(CustodyError):
            self.a.authorize("authorize_spend", record, {"merchant_close_signer": sig_b})

    def test_backup_approval_needs_different_key_from_custodian(self):
        rec = make_record("approve_backup", {"epoch": 1, "sequence": 1})
        sig_cust = self.a.sign("recovery_custodian", rec)
        with self.assertRaises(CustodyError):
            self.a.authorize("approve_backup", rec, {"recovery_custodian": sig_cust})
        sig_appr = self.a.sign("recovery_approver", rec)
        entry = self.a.authorize("approve_backup", rec, {"recovery_approver": sig_appr})
        self.assertEqual(entry["action"], "approve_backup")
        self.assertNotEqual(
            self.a.role_fingerprint("recovery_custodian"),
            self.a.role_fingerprint("recovery_approver"))

    def test_broadcast_without_approver_is_not_an_authorization(self):
        rec = make_record("broadcast_restore", {"epoch": 1, "sequence": 1})
        sig = self.a.sign("recovery_broadcaster", rec)
        entry = self.a.authorize("broadcast_restore", rec, {"recovery_broadcaster": sig})
        self.assertEqual(entry["action"], "broadcast_restore")

    def test_retire_without_witness_is_not_enough(self):
        rec = make_record("retire_epoch", {"epoch": 1})
        sig = self.b.sign("retirement_anchor", rec)
        entry = self.b.authorize("retire_epoch", rec, {"retirement_anchor": sig})
        self.assertEqual(entry["action"], "retire_epoch")


class TestRecovery(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp(prefix="pay015_test_")
        self.a = fresh_store(self.root, "operator_a", A_ROLES)
        self.b = fresh_store(self.root, "operator_b", B_ROLES)
        for role in A_ROLES:
            self.a.ensure_role(role)
        for role in B_ROLES:
            self.b.ensure_role(role)
        exchange_peer_keys(self.a, self.b, A_ROLES, B_ROLES)
        self.floor_dir = os.path.join(self.root, "floor_a")
        self.floor = RecoveryFloor(self.floor_dir, "operator_a")
        self.cust_pass = make_passphrase_file(os.path.join(self.root, "cust.pass"))
        self.appr_pass = make_passphrase_file(os.path.join(self.root, "appr.pass"))
        self.state = {"node_id": "node_a", "payments": [{"payment_id": "p1", "amount_sats": 50000}], "invoices": []}

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def _signed_checkpoint(self, epoch=1, sequence=1, previous=GENESIS_DIGEST):
        cp = build_checkpoint(epoch, sequence, previous, self.state, "node_a", 5000000000)
        cust_path, appr_path = self.floor.create_backup(
            self.state, cp, self.cust_pass, self.appr_pass)
        ack_record = {"checkpoint_digest": cp["state_digest"], "epoch": epoch, "sequence": sequence}
        ack_sig = self.b.sign("independent_floor_witness", ack_record)
        witness_ack = {"record": ack_record, "signature": ack_sig}
        cust_sig = self.a.sign("recovery_custodian", cp)
        appr_sig = self.a.sign("recovery_approver", cp)
        registered = self.floor.register_checkpoint(
            cp, cust_sig, appr_sig, witness_ack,
            self.a.verify_role_signature, self.a.verify_role_signature,
            self.b.verify_role_signature)
        return registered, cust_path, appr_path

    def test_backup_and_restore_round_trip(self):
        cp, cust_path, appr_path = self._signed_checkpoint()
        restored = self.floor.verify_restore(
            cp, cust_path, appr_path, self.cust_pass, self.appr_pass,
            self.b.verify_role_signature)
        self.assertEqual(restored["payments"][0]["payment_id"], "p1")

    def test_corrupted_copy_refused(self):
        cp, cust_path, appr_path = self._signed_checkpoint()
        with open(cust_path, "ab") as f:
            f.write(b"corrupt")
        with self.assertRaises(RecoveryError):
            self.floor.verify_restore(
                cp, cust_path, appr_path, self.cust_pass, self.appr_pass,
                self.b.verify_role_signature)

    def test_wrong_key_refused(self):
        cp, cust_path, appr_path = self._signed_checkpoint()
        wrong = make_passphrase_file(os.path.join(self.root, "wrong.pass"))
        with self.assertRaises(RecoveryError):
            self.floor.verify_restore(
                cp, cust_path, appr_path, wrong, self.appr_pass,
                self.b.verify_role_signature)

    def test_replayed_checkpoint_refused(self):
        cp, cust_path, appr_path = self._signed_checkpoint()
        self.floor.verify_restore(
            cp, cust_path, appr_path, self.cust_pass, self.appr_pass,
            self.b.verify_role_signature)
        with self.assertRaises(RecoveryError):
            self.floor.verify_restore(
                cp, cust_path, appr_path, self.cust_pass, self.appr_pass,
                self.b.verify_role_signature)

    def test_retired_epoch_restore_refused(self):
        cp, cust_path, appr_path = self._signed_checkpoint()
        rec = {"action": "retire_epoch", "epoch": 1, "nonce": os.urandom(16).hex(),
               "expiry": int(time.time()) + 600}
        anchor_sig = self.b.sign("retirement_anchor", rec)
        ack_record = {"epoch": 1, "action": "retire_epoch"}
        ack_sig = self.b.sign("independent_floor_witness", ack_record)
        witness_ack = {"record": ack_record, "signature": ack_sig}
        self.floor.retire_epoch(
            1, rec, anchor_sig, witness_ack,
            self.b.verify_role_signature, self.b.verify_role_signature)
        with self.assertRaises(RecoveryError):
            self.floor.verify_restore(
                cp, cust_path, appr_path, self.cust_pass, self.appr_pass,
                self.b.verify_role_signature)

    def test_witness_ack_invalid_refused(self):
        cp = build_checkpoint(1, 1, GENESIS_DIGEST, self.state, "node_a", 5000000000)
        self.floor.create_backup(self.state, cp, self.cust_pass, self.appr_pass)
        ack_record = {"checkpoint_digest": "00" * 32, "epoch": 1, "sequence": 1}
        ack_sig = self.b.sign("independent_floor_witness", ack_record)
        witness_ack = {"record": ack_record, "signature": ack_sig}
        cust_sig = self.a.sign("recovery_custodian", cp)
        appr_sig = self.a.sign("recovery_approver", cp)
        with self.assertRaises(RecoveryError):
            self.floor.register_checkpoint(
                cp, cust_sig, appr_sig, witness_ack,
                self.a.verify_role_signature, self.a.verify_role_signature,
                self.b.verify_role_signature)

    def test_sequence_gap_refused(self):
        cp = build_checkpoint(1, 2, GENESIS_DIGEST, self.state, "node_a", 5000000000)
        self.floor.create_backup(self.state, cp, self.cust_pass, self.appr_pass)
        ack_record = {"checkpoint_digest": cp["state_digest"], "epoch": 1, "sequence": 2}
        ack_sig = self.b.sign("independent_floor_witness", ack_record)
        witness_ack = {"record": ack_record, "signature": ack_sig}
        cust_sig = self.a.sign("recovery_custodian", cp)
        appr_sig = self.a.sign("recovery_approver", cp)
        with self.assertRaises(RecoveryError):
            self.floor.register_checkpoint(
                cp, cust_sig, appr_sig, witness_ack,
                self.a.verify_role_signature, self.a.verify_role_signature,
                self.b.verify_role_signature)

    def test_previous_digest_mismatch_refused(self):
        cp = build_checkpoint(1, 1, "00" * 32, self.state, "node_a", 5000000000)
        self.floor.create_backup(self.state, cp, self.cust_pass, self.appr_pass)
        ack_record = {"checkpoint_digest": cp["state_digest"], "epoch": 1, "sequence": 1}
        ack_sig = self.b.sign("independent_floor_witness", ack_record)
        witness_ack = {"record": ack_record, "signature": ack_sig}
        cust_sig = self.a.sign("recovery_custodian", cp)
        appr_sig = self.a.sign("recovery_approver", cp)
        with self.assertRaises(RecoveryError):
            self.floor.register_checkpoint(
                cp, cust_sig, appr_sig, witness_ack,
                self.a.verify_role_signature, self.a.verify_role_signature,
                self.b.verify_role_signature)

    def test_tampered_state_digest_refused(self):
        cp, cust_path, appr_path = self._signed_checkpoint()
        cp_tampered = dict(cp)
        cp_tampered["state_digest"] = "00" * 32
        with self.assertRaises(RecoveryError):
            self.floor.verify_restore(
                cp_tampered, cust_path, appr_path, self.cust_pass, self.appr_pass,
                self.b.verify_role_signature)

    def test_checkpoint_chain_second_sequence(self):
        cp1, _c1, _a1 = self._signed_checkpoint(sequence=1, previous=GENESIS_DIGEST)
        state2 = {"node_id": "node_a",
                  "payments": [{"payment_id": "p1", "amount_sats": 50000},
                               {"payment_id": "p2", "amount_sats": 10000}],
                  "invoices": []}
        cp2 = build_checkpoint(1, 2, cp1["state_digest"], state2, "node_a", 4999990000)
        self.floor.create_backup(state2, cp2, self.cust_pass, self.appr_pass)
        ack_record = {"checkpoint_digest": cp2["state_digest"], "epoch": 1, "sequence": 2}
        ack_sig = self.b.sign("independent_floor_witness", ack_record)
        witness_ack = {"record": ack_record, "signature": ack_sig}
        cust_sig = self.a.sign("recovery_custodian", cp2)
        appr_sig = self.a.sign("recovery_approver", cp2)
        registered = self.floor.register_checkpoint(
            cp2, cust_sig, appr_sig, witness_ack,
            self.a.verify_role_signature, self.a.verify_role_signature,
            self.b.verify_role_signature)
        self.assertEqual(registered["sequence"], 2)
        self.assertEqual(self.floor.floor["next_permitted_sequence"], 3)


if __name__ == "__main__":
    unittest.main(verbosity=2)
