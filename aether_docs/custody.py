"""PAY 014 custody architecture for AETHER NETWORK.
Independent key control roles for the AETHER node wrapping Bitcoin Core.
Regtest only. No real funds. No mainnet. No production signing.
No central custody. Every operator controls its own roles and keys.
No role can bypass another role. All uncertain states fail closed.
Private key material is never written to logs and never sent on the network.
Only public key fingerprints are logged.
Uses only Python standard library plus OpenSSL command line tools,
the same signing pattern as the AETHER node version 2.
"""
import base64
import hashlib
import json
import os
import subprocess
import tempfile
import time

ROLES = [
    "buyer",
    "merchant",
    "merchant_close_signer",
    "receipt_signer",
    "recovery_custodian",
    "recovery_approver",
    "recovery_broadcaster",
    "independent_floor_witness",
    "retirement_anchor",
]

ACTIONS = {
    "request_payment": ["buyer"],
    "sign_invoice": ["merchant"],
    "authorize_spend": ["buyer", "merchant_close_signer"],
    "sign_receipt": ["receipt_signer"],
    "create_backup": ["recovery_custodian"],
    "approve_backup": ["recovery_approver"],
    "acknowledge_floor": ["independent_floor_witness"],
    "broadcast_restore": ["recovery_broadcaster"],
    "retire_epoch": ["retirement_anchor"],
}

SPEND_ACTIONS = {"authorize_spend"}


class CustodyError(Exception):
    pass


def sha256_hex(data):
    if isinstance(data, str):
        data = data.encode("utf-8")
    return hashlib.sha256(data).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"))


def _openssl_sign(priv_path, message_text):
    with tempfile.NamedTemporaryFile("w", delete=False, encoding="utf-8") as mf:
        mf.write(message_text)
        msg_path = mf.name
    sig_path = msg_path + ".sig"
    try:
        r = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", priv_path, "-out", sig_path, msg_path],
            capture_output=True, text=True, timeout=10)
        if r.returncode != 0:
            raise CustodyError("sign failed: " + r.stderr[:200])
        with open(sig_path, "rb") as f:
            sig = f.read()
        return base64.b64encode(sig).decode("ascii")
    finally:
        for p in (msg_path, sig_path):
            try:
                os.unlink(p)
            except OSError:
                pass


def _openssl_verify(pub_path, message_text, sig_b64):
    with tempfile.NamedTemporaryFile("w", delete=False, encoding="utf-8") as mf:
        mf.write(message_text)
        msg_path = mf.name
    sig_path = msg_path + ".sig"
    try:
        with open(sig_path, "wb") as f:
            f.write(base64.b64decode(sig_b64))
        r = subprocess.run(
            ["openssl", "dgst", "-sha256", "-verify", pub_path, "-signature", sig_path, msg_path],
            capture_output=True, text=True, timeout=10)
        return r.returncode == 0 and "Verified OK" in r.stdout
    except Exception:
        return False
    finally:
        for p in (msg_path, sig_path):
            try:
                os.unlink(p)
            except OSError:
                pass


def _make_keypair(role_dir):
    priv_path = os.path.join(role_dir, "priv.pem")
    pub_path = os.path.join(role_dir, "pub.pem")
    if os.path.exists(priv_path) and os.path.exists(pub_path):
        return priv_path, pub_path
    r = subprocess.run(
        ["openssl", "ecparam", "-name", "secp256k1", "-genkey", "-noout", "-out", priv_path],
        capture_output=True, text=True, timeout=10)
    if r.returncode != 0:
        raise CustodyError("keygen failed: " + r.stderr[:200])
    os.chmod(priv_path, 0o600)
    r = subprocess.run(
        ["openssl", "ec", "-in", priv_path, "-pubout", "-out", pub_path],
        capture_output=True, text=True, timeout=10)
    if r.returncode != 0:
        raise CustodyError("pubkey failed: " + r.stderr[:200])
    return priv_path, pub_path


class CustodyStore:
    """One custody store per operator. Each role has its own keypair.
    The store directory holds role keys only. No key is shared between roles.
    """

    def __init__(self, base_dir, operator_name, owned_roles=None):
        self.base_dir = base_dir
        self.operator_name = operator_name
        self.owned_roles = list(owned_roles) if owned_roles else list(ROLES)
        for role in self.owned_roles:
            if role not in ROLES:
                raise CustodyError("unknown role " + role)
        os.makedirs(base_dir, exist_ok=True)
        self.state_path = os.path.join(base_dir, "custody_state.json")
        self.state = {"operator": operator_name, "seen_nonces": [], "authorizations": [], "peer_keys": {}}
        if os.path.exists(self.state_path):
            with open(self.state_path, "r", encoding="utf-8") as f:
                loaded = json.load(f)
            if loaded.get("operator") == operator_name:
                self.state = loaded
                self.state.setdefault("seen_nonces", [])
                self.state.setdefault("authorizations", [])
                self.state.setdefault("peer_keys", {})

    def _save(self):
        tmp = self.state_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(self.state, f, indent=2, sort_keys=True)
        os.replace(tmp, self.state_path)

    def role_dir(self, role):
        if role not in ROLES:
            raise CustodyError("unknown role " + role)
        d = os.path.join(self.base_dir, role)
        os.makedirs(d, exist_ok=True)
        return d

    def ensure_role(self, role):
        if role not in self.owned_roles:
            raise CustodyError("role " + role + " is not owned by " + self.operator_name)
        d = self.role_dir(role)
        return _make_keypair(d)

    def role_fingerprint(self, role):
        if role not in self.owned_roles:
            raise CustodyError("role " + role + " is not owned by " + self.operator_name)
        d = self.role_dir(role)
        priv_path, pub_path = _make_keypair(d)
        with open(pub_path, "rb") as f:
            pub_bytes = f.read()
        return sha256_hex(pub_bytes)

    def set_peer_key(self, role, pub_pem_text):
        """Register a counterparty public key for a role, as received over
        the authenticated peer hello exchange. Signatures from that role
        are then verified against the counterparty key, not a local key.
        """
        if role not in ROLES:
            raise CustodyError("unknown role " + role)
        if role in self.owned_roles:
            raise CustodyError("role " + role + " is owned locally, a peer key cannot replace it")
        path = os.path.join(self.base_dir, "peer_" + role + "_pub.pem")
        with open(path, "w", encoding="utf-8") as f:
            f.write(pub_pem_text)
        with open(path, "rb") as f:
            self.state["peer_keys"][role] = sha256_hex(f.read())
        self._save()
        return path

    def peer_pub_path(self, role):
        path = os.path.join(self.base_dir, "peer_" + role + "_pub.pem")
        return path if os.path.exists(path) else None

    def fingerprint_for(self, role):
        if role in self.owned_roles:
            return self.role_fingerprint(role)
        peer = self.peer_pub_path(role)
        if peer:
            with open(peer, "rb") as f:
                return sha256_hex(f.read())
        raise CustodyError("no key for role " + role)

    def sign(self, role, record):
        if role not in self.owned_roles:
            raise CustodyError("role " + role + " is not owned by " + self.operator_name)
        if role not in ROLES:
            raise CustodyError("unknown role " + role)
        d = self.role_dir(role)
        priv_path, pub_path = _make_keypair(d)
        return _openssl_sign(priv_path, canonical(record))

    def verify_role_signature(self, role, record, signature):
        if role not in ROLES:
            return False, "unknown role"
        if role in self.owned_roles:
            d = self.role_dir(role)
            _priv, pub_path = _make_keypair(d)
        else:
            peer = self.peer_pub_path(role)
            if not peer:
                return False, "role is not owned here and no peer key registered"
            pub_path = peer
        if not os.path.exists(pub_path):
            return False, "no public key for role"
        if not signature:
            return False, "missing signature"
        ok = _openssl_verify(pub_path, canonical(record), signature)
        if not ok:
            return False, "signature invalid for role"
        return True, "ok"

    def check_nonce(self, nonce):
        seen = self.state["seen_nonces"]
        if not nonce:
            return False, "missing nonce"
        if nonce in seen:
            return False, "replay nonce"
        seen.append(nonce)
        if len(seen) > 2000:
            self.state["seen_nonces"] = seen[-1000:]
        self._save()
        return True, "ok"

    def authorize(self, action, record, signatures):
        """Verify a complete authorization for one action.
        signatures is a dict of role to signature over the same record.
        Every role listed for the action must sign. Extra roles are refused.
        The record must carry action, nonce, and expiry, and must not be expired.
        Returns the authorization entry on success, raises CustodyError otherwise.
        Fail closed: any failure refuses the whole authorization.
        """
        if action not in ACTIONS:
            raise CustodyError("unknown action " + action)
        required = ACTIONS[action]
        if set(signatures.keys()) != set(required):
            raise CustodyError(
                "action " + action + " requires exactly roles " + ",".join(required))
        if record.get("action") != action:
            raise CustodyError("record action mismatch")
        nonce = record.get("nonce", "")
        ok, reason = self.check_nonce(nonce)
        if not ok:
            raise CustodyError(reason)
        expiry = int(record.get("expiry", 0))
        if expiry <= int(time.time()):
            raise CustodyError("authorization expired")
        for role in required:
            good, why = self.verify_role_signature(role, record, signatures.get(role, ""))
            if not good:
                raise CustodyError("role " + role + " " + why)
        entry = {
            "action": action,
            "record": record,
            "roles": sorted(required),
            "fingerprints": {r: self.fingerprint_for(r)[:16] for r in required},
        }
        self.state["authorizations"].append(entry)
        self._save()
        return entry

    def authorize_spend(self, payment_id, amount_sats, address, tx_hint=""):
        """Build a spend authorization record and sign it with the buyer role.
        The caller must also collect the merchant close signer signature
        from the counterparty operator before the spend is authorized.
        This method alone never authorizes a spend.
        """
        record = {
            "action": "authorize_spend",
            "payment_id": payment_id,
            "amount_sats": int(amount_sats),
            "address": address,
            "tx_hint": tx_hint,
            "nonce": os.urandom(16).hex(),
            "expiry": int(time.time()) + 600,
        }
        sig = self.sign("buyer", record)
        return record, {"buyer": sig}

    def verify_spend_authorization(self, record, signatures):
        """Verify a spend authorization signed by buyer and merchant close signer.
        The merchant close signer signature must come from the counterparty
        custody store, verified here against the registered peer key.
        """
        return self.authorize("authorize_spend", record, signatures)

    def public_fingerprints(self):
        out = {}
        for role in ROLES:
            try:
                out[role] = self.fingerprint_for(role)
            except CustodyError:
                continue
        return out
