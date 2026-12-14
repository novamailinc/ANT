#!/usr/bin/env python3
"""Independent BOAT vector check, Python standard library only.

This script derives the BOAT 12 signature digest, the BOAT 12 path
ids, and the zpay32 bech32 checksums without using any Go code and
without importing any AETHER code. It uses only hashlib, hmac, json
and pure Python secp256k1 arithmetic written here from the curve
parameters. Every input byte, every tag string and every expected
output is printed, so the run output is the proof.

Inputs copied from the repo, with provenance:
1. BOAT 12 signature vector file boat12/test-vectors/boat-signature-test.json:
   merkle 59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b,
   signature tag aetherinvoice_requestsignature,
   digest cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3.
2. BOAT 12 path id vectors from boat12handler/path_id_test.go TestPathIDVectors:
   test private key seed bytes 01 02 ... 20, binding 01 followed by 31
   zero bytes, expected offer id 01760ee73dbdfc13a71291b68c1129adeee7a1ff38da1be1b858067497a7aff2,
   reply id 45410ecfeedc8ce77e1d99efcea299e3b016179ecc106372e5fbec75204fd7e7,
   payment id 92ac4ab088d3a9f3c74b13a39d937e231833a7f4cdddbcf6ceb7addf4dfcce23,
   preimage d3bdf3042bd692252cbffb73e466103820c4fb255f3bad8da955798cf57bf4bb.
   Node secret point tag boat12/node-secret-point, path id key tag
   boat12/path-id, both from boat12handler/node_secret.go and
   boat12handler/path_id.go.
3. zpay32 vectors from zpay32/test-vectors/invoice-test.json, first
   three valid invoices, checked with an independent bech32
   implementation written here from BIP 173.
4. Invoice URI prefix from cmd/commands/arg_parse.go: aetherPrefix
   is the literal string "aether:".
"""
import hashlib
import hmac
import json
import sys

FAILURES = []


def check(name, got, want):
    ok = got == want
    print("%s: %s" % ("PASS" if ok else "FAIL", name))
    print("  got:  %s" % got)
    print("  want: %s" % want)
    if not ok:
        FAILURES.append(name)
    return ok


def tagged_hash(tag, msg):
    tag_hash = hashlib.sha256(tag.encode()).digest()
    return hashlib.sha256(tag_hash + tag_hash + msg).digest()


# 1. BOAT 12 signature digest.
print("== 1. BOAT 12 signature tag ==")
merkle = bytes.fromhex(
    "59ea5872bfeb629b925f62e1cee44e68f5b8bb8c7f0d0373edc51ea1bc15f43b")
tag = "aetherinvoice_requestsignature"
print("tag string: %s" % tag)
print("merkle input bytes: %s" % merkle.hex())
digest = tagged_hash(tag, merkle)
check("BOAT12 signature digest, tag aetherinvoice_requestsignature",
      digest.hex(),
      "cf2f5d76ec89b3c14df61ce58a36d738bd2b20515f7e8405257555f8879d3cc3")
old_digest = tagged_hash("lightninginvoice_requestsignature", merkle)
print("old Lightning tag digest (must differ): %s" % old_digest.hex())
if old_digest == digest:
    FAILURES.append("old tag digest must differ from BOAT digest")

# 2. secp256k1 pure Python, then BOAT 12 path ids.
print("== 2. BOAT 12 path id tag ==")
P = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F
N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
Gx = 0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798
Gy = 0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8


def point_add(p1, p2):
    if p1 is None:
        return p2
    if p2 is None:
        return p1
    x1, y1 = p1
    x2, y2 = p2
    if x1 == x2 and (y1 + y2) % P == 0:
        return None
    if p1 == p2:
        lam = (3 * x1 * x1) * pow(2 * y1, P - 2, P) % P
    else:
        lam = (y2 - y1) * pow(x2 - x1, P - 2, P) % P
    x3 = (lam * lam - x1 - x2) % P
    y3 = (lam * (x1 - x3) - y1) % P
    return (x3, y3)


def scalar_mult(k, point):
    result = None
    addend = point
    while k:
        if k & 1:
            result = point_add(result, addend)
        addend = point_add(addend, addend)
        k >>= 1
    return result


def lift_x(x):
    # BIP 340 lift: the point with even y for this x, or None.
    y_sq = (pow(x, 3, P) + 7) % P
    y = pow(y_sq, (P + 1) // 4, P)
    if (y * y) % P != y_sq:
        return None
    if y % 2 != 0:
        y = P - y
    return (x, y)


def compressed(point):
    x, y = point
    return bytes([0x02 + (y & 1)]) + x.to_bytes(32, "big")


counter = 0
node_secret_point = None
while node_secret_point is None:
    x_bytes = tagged_hash("boat12/node-secret-point",
                          counter.to_bytes(4, "big"))
    node_secret_point = lift_x(int.from_bytes(x_bytes, "big"))
    counter += 1
print("node secret point found at counter %d" % (counter - 1))
print("node secret point compressed: %s" % compressed(node_secret_point).hex())

priv = bytes(range(1, 33))
priv_int = int.from_bytes(priv, "big")
print("test private key seed bytes: %s" % priv.hex())
shared_point = scalar_mult(priv_int, node_secret_point)
shared = hashlib.sha256(compressed(shared_point)).digest()
print("ECDH shared secret, sha256 of compressed shared point: %s" % shared.hex())
path_key = tagged_hash("boat12/path-id", shared)
print("path id key, tagged hash of tag boat12/path-id: %s" % path_key.hex())


def path_mac(label, ctx, data):
    msg = bytes([label, len(ctx)]) + ctx.encode() + data
    return hmac.new(path_key, msg, hashlib.sha256).digest()


def path_id(ctx, binding):
    nonce = path_mac(ord("n"), ctx, binding)[:16]
    tag = path_mac(ord("t"), ctx, nonce)[:16]
    return nonce + tag


binding = bytes([1]) + bytes(31)
print("binding bytes: %s" % binding.hex())
check("BOAT12 path id, offer", path_id("offer", binding).hex(),
      "01760ee73dbdfc13a71291b68c1129adeee7a1ff38da1be1b858067497a7aff2")
check("BOAT12 path id, reply", path_id("reply", binding).hex(),
      "45410ecfeedc8ce77e1d99efcea299e3b016179ecc106372e5fbec75204fd7e7")
payment_id = bytes.fromhex(
    "92ac4ab088d3a9f3c74b13a39d937e231833a7f4cdddbcf6ceb7addf4dfcce23")
nonce = payment_id[:16]
# paymentInput is the nonce followed by the binding, per
# boat12handler/path_id.go paymentInput.
pay_input = nonce + binding
pay_tag = path_mac(ord("t"), "payment", pay_input)[:16]
print("payment id tag recomputed: %s" % pay_tag.hex())
print("payment id tag in vector:  %s" % payment_id[16:].hex())
check("BOAT12 payment path id tag", pay_tag.hex(), payment_id[16:].hex())
# Preimage is the full HMAC sum with label p over the same input,
# per checkPaymentPathID.
preimage = hmac.new(path_key, bytes([ord("p"), len("payment")]) +
                    b"payment" + pay_input, hashlib.sha256).digest()
check("BOAT12 payment preimage", preimage.hex(),
      "d3bdf3042bd692252cbffb73e466103820c4fb255f3bad8da955798cf57bf4bb")

# 3. zpay32 bech32, independent BIP 173 implementation.
print("== 3. zpay32 bech32 vectors ==")
CHARSET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"


def bech32_polymod(values):
    chk = 1
    gen = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3]
    for v in values:
        top = chk >> 25
        chk = ((chk & 0x1ffffff) << 5) ^ v
        for i in range(5):
            if (top >> i) & 1:
                chk ^= gen[i]
    return chk


def bech32_hrp_expand(hrp):
    return [ord(x) >> 5 for x in hrp] + [0] + [ord(x) & 31 for x in hrp]


def bech32_verify(hrp, data):
    return bech32_polymod(bech32_hrp_expand(hrp) + data) == 1


with open("zpay32/test-vectors/invoice-test.json") as fh:
    vectors = json.load(fh)
print("invoice-test.json entries: %d" % len(vectors))
valid = [v for v in vectors if v.get("valid")]
print("valid entries: %d" % len(valid))
for v in valid[:3]:
    inv = v["invoice"]
    pos = inv.rfind("1")
    hrp, data_part = inv[:pos], inv[pos + 1:]
    data = [CHARSET.index(c) for c in data_part]
    print("invoice: %s" % inv[:60])
    print("  hrp: %s" % hrp)
    check("bech32 checksum valid for %s" % v["description"][:40],
          bech32_verify(hrp, data), True)
    check("invoice hrp starts with ant for %s" % v["description"][:40],
          hrp[:3], "ant")

# 4. Invoice URI prefix.
print("== 4. invoice URI prefix ==")
with open("cmd/commands/arg_parse.go") as fh:
    arg_parse = fh.read()
check("aether URI prefix literal present in arg_parse.go",
      'aetherPrefix = "aether:"' in arg_parse, True)
pinned = ("antbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3"
          "zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypq"
          "dpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfj"
          "kxaq9qrsgqw46f94z3j9pnftfs06anknc557vmr7gnpraexmwlzj2csckjch5x"
          "3lpvgdwhgk24gsqgfe507wh2eln3z0s0a0pupql5x8lg95afgaspyap7sl")
check("pinned BOAT 11 ant vector matches first vector",
      vectors[0]["invoice"], pinned)
print("NOTE: the bech32 invoice HRP is ant plus the network HRP, "
      "for example antbc. The aether: string is the URI scheme prefix "
      "stripped by StripPrefix, not the bech32 HRP. The zpay32 vectors "
      "were regenerated under the ant prefix and resigned with the "
      "vector key. Old ln style invoices are refused by Decode.")

print()
if FAILURES:
    print("INDEPENDENT VECTOR CHECK FAILED: %d failures: %s" % (len(FAILURES), FAILURES))
    sys.exit(1)
print("INDEPENDENT VECTOR CHECK PASSED: all values agree.")
