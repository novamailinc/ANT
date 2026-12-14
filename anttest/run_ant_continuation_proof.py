#!/usr/bin/env python3
"""ANT continuation proof on regtest.

Four operators, each with its own Bitcoin Core regtest node and ANT
node, all bound to loopback. Proves static peer join for a fresh
operator, safe start with an unreachable explicit DNS seed, two hop
route discovery timing, explicit fee policy, many routed payments
with exact accounting, insufficient liquidity failure, peer offline
failure, and recovery after the peer returns.

Regtest only. Mainnet refused. No public network connection.
"""

import json
import os
import shutil
import signal
import statistics
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
WORK = os.path.join(HOME, "workspace", "ant_continuation_regtest")
BITCOIND = os.path.join(HOME, "workspace", "aether", "bitcoin_core_binary",
                        "bitcoin-31.1", "bin", "bitcoind")
BITCOIN_CLI = os.path.join(HOME, "workspace", "aether",
                           "bitcoin_core_binary", "bitcoin-31.1", "bin",
                           "bitcoin-cli")
ANT = os.path.join(HOME, "workspace", "ant_build", "ant")
ANTCLI = os.path.join(HOME, "workspace", "ant_build", "antcli")
RPC_USER = "ant"
RPC_PASS = "antpass"
LOG = []
PROCS = {}


def note(msg):
    line = "[%s] %s" % (time.strftime("%H:%M:%S", time.gmtime()), msg)
    LOG.append(line)
    print(line, flush=True)


def run(cmd, timeout=180, expect_ok=True):
    cmd = [str(c) for c in cmd]
    proc = subprocess.run(cmd, capture_output=True, text=True,
                          timeout=timeout)
    if expect_ok and proc.returncode != 0:
        raise RuntimeError("command failed exit %d: %s stderr %s stdout %s"
                           % (proc.returncode, " ".join(cmd),
                              proc.stderr.strip()[:800],
                              proc.stdout.strip()[:800]))
    return proc


def btc(datadir, *args):
    proc = run([BITCOIN_CLI, "-datadir=" + datadir, "-regtest",
                "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS]
               + list(args))
    out = proc.stdout.strip()
    if not out:
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return out


def guard(datadir):
    proc = run([BITCOIN_CLI, "-datadir=" + datadir,
                "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS,
                "getblockchaininfo"])
    chain = json.loads(proc.stdout).get("chain")
    note("REGTEST GUARD %s chain %s" % (datadir, chain))
    if chain != "regtest":
        raise RuntimeError("chain is not regtest: %s" % chain)


def cli(name, *args, timeout=180, expect_ok=True):
    op = OPS[name]
    proc = run([ANTCLI, "--antdir=" + op["antdir"], "--network=regtest",
                "--rpcserver=127.0.0.1:%d" % op["arpc"]] + list(args),
               timeout=timeout, expect_ok=expect_ok)
    if not expect_ok:
        return proc
    return json.loads(proc.stdout) if proc.stdout.strip() else None


def wait_for(fn, desc, timeout=240, interval=2):
    deadline = time.time() + timeout
    last = None
    while time.time() < deadline:
        try:
            value = fn()
            if value is not None:
                return value
        except Exception as err:
            last = err
        time.sleep(interval)
    raise RuntimeError("timeout waiting for %s: %s" % (desc, last))


# name: bitcoind rpc, p2p, zmq block, zmq tx, ant rpc, listen, rest
RAW = {
    "a": (22443, 22444, 32332, 32333, 11019, 19745, 18090),
    "b": (23443, 23444, 33332, 33333, 11020, 19746, 18091),
    "c": (24443, 24444, 34332, 34333, 11021, 19747, 18092),
    "d": (25443, 25444, 35332, 35333, 11022, 19748, 18093),
}
OPS = {}
for name, vals in RAW.items():
    OPS[name] = {
        "name": name, "brpc": vals[0], "bp2p": vals[1],
        "zmqb": vals[2], "zmqt": vals[3], "arpc": vals[4],
        "listen": vals[5], "rest": vals[6],
        "datadir": os.path.join(WORK, "bitcoind_" + name),
        "antdir": os.path.join(WORK, "ant_" + name),
    }


def start_bg(key, cmd, logname):
    logpath = os.path.join(WORK, logname)
    fh = open(logpath, "ab")
    proc = subprocess.Popen(cmd, stdout=fh, stderr=subprocess.STDOUT)
    PROCS[key] = proc
    note("STARTED %s pid %d" % (key, proc.pid))
    return proc


def stop_one(key):
    proc = PROCS.pop(key, None)
    if proc is None:
        return
    proc.send_signal(signal.SIGTERM)
    try:
        proc.wait(timeout=30)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=30)
    note("STOPPED %s exit %s" % (key, proc.returncode))


def ant_cmd(name, extra=None):
    op = OPS[name]
    cmd = [ANT, "--antdir=" + op["antdir"],
           "--bitcoin.active", "--bitcoin.regtest",
           "--bitcoin.node=bitcoind",
           "--bitcoind.rpchost=127.0.0.1:%d" % op["brpc"],
           "--bitcoind.rpcuser=" + RPC_USER,
           "--bitcoind.rpcpass=" + RPC_PASS,
           "--bitcoind.zmqpubrawblock=tcp://127.0.0.1:%d" % op["zmqb"],
           "--bitcoind.zmqpubrawtx=tcp://127.0.0.1:%d" % op["zmqt"],
           "--rpclisten=127.0.0.1:%d" % op["arpc"],
           "--listen=127.0.0.1:%d" % op["listen"],
           "--restlisten=127.0.0.1:%d" % op["rest"],
           "--debuglevel=debug", "--noseedbackup"]
    if extra:
        cmd += extra
    return cmd


def wait_synced(name):
    def check():
        info = cli(name, "getinfo")
        return info if info.get("synced_to_chain") else None
    info = wait_for(check, name + " sync")
    note("%s synced height %s identity %s peers %s"
         % (name.upper(), info.get("block_height"),
            info.get("identity_pubkey"), info.get("num_peers")))
    return info


def peers(name):
    return cli(name, "listpeers").get("peers", [])


def channels(name):
    return cli(name, "listchannels").get("channels", [])


def active(name):
    chans = [c for c in channels(name) if c.get("active")]
    return chans if chans else None


def balances():
    result = {}
    for name in OPS:
        result[name] = {
            c["chan_id"]: int(c["local_balance"])
            for c in channels(name)
        }
        result[name + "_total"] = sum(result[name].values())
        result[name + "_commit"] = {
            c["chan_id"]: int(c.get("commit_fee", 0))
            for c in channels(name)
        }
    return result


def pay(sender, receiver, amt, timeout=90):
    invoice = cli(receiver, "addinvoice", "--amt=%d" % amt)
    started = time.time()
    proc = cli(sender, "payinvoice",
               "--pay_req=" + invoice["payment_request"],
               "--fee_limit=100000", "--timeout=%ds" % timeout,
               "--force", "--json", timeout=timeout + 60,
               expect_ok=False)
    elapsed = time.time() - started
    if proc.returncode != 0:
        return {"ok": False, "seconds": elapsed,
                "error": (proc.stderr + proc.stdout).strip()[:1000],
                "invoice": invoice["payment_request"]}
    paid = json.loads(proc.stdout)
    return {"ok": paid.get("status") == "SUCCEEDED",
            "seconds": elapsed, "fee_sat": int(paid.get("fee_sat", 0)),
            "payment_hash": paid.get("payment_hash"),
            "invoice": invoice["payment_request"], "raw": paid}


def main():
    started_all = time.time()
    if os.path.exists(WORK):
        shutil.rmtree(WORK)
    os.makedirs(WORK)
    summary = {"result": "RUNNING"}
    try:
        for name, op in OPS.items():
            os.makedirs(op["datadir"])
            conf = ["regtest=1", "server=1", "listen=1", "discover=0",
                    "dnsseed=0", "txindex=1", "fallbackfee=0.00001",
                    "rpcuser=" + RPC_USER, "rpcpassword=" + RPC_PASS,
                    "[regtest]", "rpcport=%d" % op["brpc"],
                    "port=%d" % op["bp2p"],
                    "zmqpubrawblock=tcp://127.0.0.1:%d" % op["zmqb"],
                    "zmqpubrawtx=tcp://127.0.0.1:%d" % op["zmqt"]]
            if name != "a":
                conf.append("addnode=127.0.0.1:%d" % OPS["a"]["bp2p"])
            with open(os.path.join(op["datadir"], "bitcoin.conf"), "w") as fh:
                fh.write("\n".join(conf) + "\n")
            start_bg("bitcoind_" + name,
                     [BITCOIND, "-datadir=" + op["datadir"]],
                     "bitcoind_%s.log" % name)
        for name, op in OPS.items():
            wait_for(lambda d=op["datadir"]: btc(d, "getblockcount"),
                     name + " bitcoind rpc")
            guard(op["datadir"])

        btc(OPS["a"]["datadir"], "createwallet", "miner")
        miner_addr = btc(OPS["a"]["datadir"], "getnewaddress", "miner")
        mined = btc(OPS["a"]["datadir"], "generatetoaddress", 101,
                    miner_addr)
        note("mined 101 blocks last %s" % mined[-1])
        time.sleep(5)

        infos = {}
        for name in ("a", "b", "c"):
            start_bg("ant_" + name, ant_cmd(name), "ant_%s.log" % name)
        for name in ("a", "b", "c"):
            infos[name] = wait_synced(name)

        # Fresh D first starts with an explicit unreachable DNS seed.
        # It must start safely, sync to chain, and hold zero peers.
        dns_extra = ["--bitcoin.dnsseed=seed.aether.invalid,"
                     "soa.seed.aether.invalid"]
        start_bg("ant_d", ant_cmd("d", dns_extra), "ant_d.log")
        infos["d"] = wait_synced("d")
        time.sleep(8)
        d_peers_before = peers("d")
        note("fresh D with unreachable explicit DNS seed peers %d"
             % len(d_peers_before))
        assert len(d_peers_before) == 0
        with open(os.path.join(WORK, "ant_d.log"),
                  errors="replace") as fh:
            d_log = fh.read()
        assert "Creating DNS peer bootstrapper" in d_log, \
            "explicit regtest DNS seed was not wired"
        assert "seed.aether.invalid" in d_log
        summary["dns_unreachable_seed_safe_start"] = True
        summary["dns_seed_queried"] = "seed.aether.invalid"
        stop_one("ant_d")

        # Restart D with a static peer. No manual connect call follows.
        addpeer = "%s@127.0.0.1:%d" % (infos["a"]["identity_pubkey"],
                                       OPS["a"]["listen"])
        start_bg("ant_d", ant_cmd("d", ["--addpeer=" + addpeer]),
                 "ant_d.log")
        infos["d"] = wait_synced("d")
        joined = wait_for(lambda: peers("d") or None,
                          "D static peer join", timeout=120)
        note("fresh D joined by static peer, peers %s"
             % [p.get("pub_key") for p in joined])
        assert any(p.get("pub_key") == infos["a"]["identity_pubkey"]
                   for p in joined)
        summary["static_peer_join"] = True

        # Fund channel openers.
        for name, amt in (("a", 3), ("b", 2), ("d", 1)):
            addr = cli(name, "newaddress", "p2wkh")["address"]
            txid = btc(OPS["a"]["datadir"], "sendtoaddress", addr, amt)
            note("funded %s %d BTC txid %s" % (name.upper(), amt, txid))
        btc(OPS["a"]["datadir"], "generatetoaddress", 6, miner_addr)
        time.sleep(5)
        for name in ("a", "b", "d"):
            note("%s wallet %s" % (name.upper(), cli(name, "walletbalance")))

        # A connects B and B connects C manually. D is already joined
        # to A by static peer config.
        cli("a", "connect", "%s@127.0.0.1:%d"
            % (infos["b"]["identity_pubkey"], OPS["b"]["listen"]))
        cli("b", "connect", "%s@127.0.0.1:%d"
            % (infos["c"]["identity_pubkey"], OPS["c"]["listen"]))

        def open_channel(sender, receiver, amt):
            for attempt in range(12):
                proc = cli(sender, "openchannel",
                           "--node_key=" + infos[receiver]["identity_pubkey"],
                           "--local_amt=%d" % amt, "--sat_per_vbyte=2",
                           expect_ok=False)
                if proc.returncode == 0:
                    opened = json.loads(proc.stdout)
                    note("channel %s to %s %d sats funding %s"
                         % (sender.upper(), receiver.upper(), amt,
                            opened.get("funding_txid")))
                    return opened
                if "wallet is fully synced" not in proc.stderr:
                    raise RuntimeError(proc.stderr[:800])
                note("wallet sync retry %d" % attempt)
                time.sleep(5)
            raise RuntimeError("openchannel never succeeded")

        opened = [
            open_channel("a", "b", 100000000),
            open_channel("b", "c", 100000000),
            open_channel("d", "a", 50000000),
        ]
        # Wait until the miner actually holds every funding
        # transaction before mining confirmations. Mining on a fixed
        # sleep can leave a late funding transaction unconfirmed.
        for item in opened:
            txid = item["funding_txid"]
            def in_mempool(t=txid):
                proc = run([BITCOIN_CLI,
                            "-datadir=" + OPS["a"]["datadir"],
                            "-regtest", "-rpcuser=" + RPC_USER,
                            "-rpcpassword=" + RPC_PASS,
                            "getmempoolentry", t], expect_ok=False)
                return True if proc.returncode == 0 else None
            wait_for(in_mempool, "funding tx in miner mempool " + txid,
                     timeout=180, interval=2)
            note("funding tx in miner mempool %s" % txid)
        btc(OPS["a"]["datadir"], "generatetoaddress", 6, miner_addr)
        active_at = {}
        for name, want in (("a", 2), ("b", 2), ("c", 1), ("d", 1)):
            chans = wait_for(
                lambda n=name, w=want: active(n)
                if active(n) and len(active(n)) >= w else None,
                name + " active channels", timeout=240)
            active_at[name] = time.time()
            note("%s active channels %d at %s"
                 % (name.upper(), len(chans),
                    time.strftime("%H:%M:%S", time.gmtime())))
        channels_active_time = max(active_at.values())

        # Explicit routing fee policy on B and C. Base fee 2 sats and
        # 100 parts per million. A 10000 sat forward should cost
        # 2 sats plus 1 sat, total 3 sats, subject to msat rounding.
        for name in ("b", "c"):
            result = cli(name, "updatechanpolicy",
                         "--base_fee_msat=2000", "--fee_rate_ppm=100",
                         "--time_lock_delta=40")
            note("%s fee policy updated %s" % (name.upper(), result))

        # Measure route discovery from channels active to first
        # successful two hop payment, with no sleep before attempts.
        route_started = time.time()
        attempts = 0
        first = None
        while time.time() - route_started < 180:
            attempts += 1
            first = pay("a", "c", 10000, timeout=30)
            note("route attempt %d ok %s seconds %.3f fee %s error %s"
                 % (attempts, first["ok"], first["seconds"],
                    first.get("fee_sat"), first.get("error", "")[:200]))
            if first["ok"]:
                break
            time.sleep(1)
        assert first and first["ok"], "two hop route never appeared"
        route_seconds = time.time() - channels_active_time
        summary["route_discovery_seconds_from_active"] = round(
            route_seconds, 3)
        summary["route_attempts"] = attempts
        summary["first_two_hop_fee_sat"] = first["fee_sat"]
        summary["first_two_hop_payment_hash"] = first["payment_hash"]
        note("ROUTE DISCOVERY seconds %.3f attempts %d fee %d hash %s"
             % (route_seconds, attempts, first["fee_sat"],
                first["payment_hash"]))

        # Rebalance direct liquidity so every forwarding side holds
        # well above the channel reserve. Without this, a side that
        # only received a small first payment cannot forward back.
        for sender, receiver in (("a", "b"), ("b", "c")):
            moved = pay(sender, receiver, 2000000, timeout=60)
            note("rebalance %s to %s ok %s fee %s hash %s"
                 % (sender.upper(), receiver.upper(), moved["ok"],
                    moved.get("fee_sat"), moved.get("payment_hash")))
            assert moved["ok"]
        # Let fee policy gossip settle, then snapshot and load.
        time.sleep(5)
        before = balances()
        note("balances before load %s" % before)
        payments = []
        load_started = time.time()
        count_each = 60
        amt = 10000
        for idx in range(count_each):
            for sender, receiver in (("a", "c"), ("c", "a")):
                result = None
                for retry in range(6):
                    result = pay(sender, receiver, amt, timeout=60)
                    if result["ok"]:
                        break
                    note("load retry %d %s to %s error %s"
                         % (retry, sender.upper(), receiver.upper(),
                            result.get("error", "")[:200]))
                    time.sleep(2)
                payments.append({
                    "direction": sender + "to" + receiver,
                    "ok": result["ok"], "seconds": result["seconds"],
                    "fee_sat": result.get("fee_sat"),
                    "payment_hash": result.get("payment_hash"),
                    "error": result.get("error"),
                })
                if not result["ok"]:
                    raise RuntimeError("load payment failed %s" % result)
            if (idx + 1) % 20 == 0:
                note("load progress %d of %d pairs"
                     % (idx + 1, count_each))
        load_seconds = time.time() - load_started
        time.sleep(5)
        after = balances()
        note("balances after load %s" % after)
        fees_ac = sum(p["fee_sat"] for p in payments
                      if p["direction"] == "atoc")
        fees_ca = sum(p["fee_sat"] for p in payments
                      if p["direction"] == "ctoa")
        total_amt = count_each * amt
        # A pays total plus fees one way and receives total back.
        expected_a_delta = -fees_ac
        # C receives total and pays total plus reverse fees.
        expected_c_delta = -fees_ca
        # B earns both fee streams. D is untouched during load.
        expected_b_delta = fees_ac + fees_ca
        deltas = {n: after[n + "_total"] - before[n + "_total"]
                  for n in OPS}
        # Commitment fee is paid by the channel funder and is held
        # out of local balance. It can move during the load as the
        # fee estimate moves, so reconcile it explicitly instead of
        # hiding it in routing fees. Shared channel keys identify
        # each channel: A with B, B with C, and D with A.
        ab_key = (set(before["a"]) & set(before["b"])).pop()
        bc_key = (set(before["b"]) & set(before["c"])).pop()
        da_key = (set(before["d"]) & set(before["a"])).pop()
        commit_deltas = {
            "a": after["a_commit"][ab_key] - before["a_commit"][ab_key],
            "b": after["b_commit"][bc_key] - before["b_commit"][bc_key],
            "c": 0,
            "d": after["d_commit"][da_key] - before["d_commit"][da_key],
        }
        note("load deltas %s commit fee deltas %s fees_ac %d fees_ca %d"
             % (deltas, commit_deltas, fees_ac, fees_ca))
        assert deltas["a"] == expected_a_delta - commit_deltas["a"], deltas
        assert deltas["c"] == expected_c_delta, deltas
        assert deltas["b"] == expected_b_delta - commit_deltas["b"], deltas
        assert deltas["d"] == -commit_deltas["d"], deltas
        latencies = [p["seconds"] for p in payments]
        summary.update({
            "load_payments": len(payments),
            "load_amount_each_sat": amt,
            "load_seconds": round(load_seconds, 3),
            "load_throughput_per_second": round(
                len(payments) / load_seconds, 3),
            "load_latency_mean_seconds": round(
                statistics.mean(latencies), 3),
            "load_latency_median_seconds": round(
                statistics.median(latencies), 3),
            "load_latency_max_seconds": round(max(latencies), 3),
            "load_success_rate": 1.0,
            "fees_a_to_c_sat": fees_ac,
            "fees_c_to_a_sat": fees_ca,
            "balance_deltas_sat": deltas,
            "commit_fee_deltas_sat": commit_deltas,
            "accounting_reconciled": True,
            "payment_hashes": [p["payment_hash"] for p in payments],
        })

        # D pays A directly over the channel opened after static join.
        d_pay = pay("d", "a", 10000, timeout=60)
        note("D to A payment %s" % d_pay)
        assert d_pay["ok"]
        summary["static_peer_operator_payment_hash"] = d_pay["payment_hash"]

        # Failure case one: amount above available liquidity.
        too_big = pay("a", "c", 200000000, timeout=30)
        note("insufficient liquidity result %s" % too_big)
        assert not too_big["ok"]
        summary["insufficient_liquidity_failure"] = too_big["error"][:500]

        # Failure case two: C goes offline, payment fails, C returns,
        # payment succeeds again.
        offline_invoice = cli("c", "addinvoice", "--amt=10000")
        stop_one("ant_c")
        time.sleep(3)
        offline_proc = cli("a", "payinvoice",
                           "--pay_req=" + offline_invoice["payment_request"],
                           "--fee_limit=100000", "--timeout=30s",
                           "--force", "--json", timeout=90,
                           expect_ok=False)
        offline = {"ok": offline_proc.returncode == 0,
                   "error": (offline_proc.stderr
                             + offline_proc.stdout).strip()[:1000]}
        note("peer offline result %s" % offline)
        assert not offline["ok"]
        summary["peer_offline_failure"] = offline["error"][:500]
        start_bg("ant_c", ant_cmd("c"), "ant_c.log")
        wait_synced("c")
        # Reconnect B to C if automatic reconnect has not done it.
        def c_peer():
            return peers("c") or None
        try:
            wait_for(c_peer, "C peer after restart", timeout=30)
        except RuntimeError:
            cli("b", "connect", "%s@127.0.0.1:%d"
                % (infos["c"]["identity_pubkey"], OPS["c"]["listen"]))
            wait_for(c_peer, "C peer after manual reconnect", timeout=60)
        # B marked the channel disabled in gossip while C was
        # offline, and the automatic enable timeout is measured in
        # minutes. The operator recovery action is to republish the
        # fee policy, which emits a fresh enabled channel update,
        # and to clear the sender mission control failure record.
        cli("b", "updatechanpolicy", "--base_fee_msat=2000",
            "--fee_rate_ppm=100", "--time_lock_delta=40")
        cli("a", "resetmc")
        note("recovery actions: B republished fee policy, A resetmc")
        time.sleep(5)
        recovered = None
        for attempt in range(30):
            recovered = pay("a", "c", 10000, timeout=30)
            note("recovery attempt %d ok %s fee %s"
                 % (attempt + 1, recovered["ok"],
                    recovered.get("fee_sat")))
            if recovered["ok"]:
                break
            time.sleep(2)
        assert recovered and recovered["ok"]
        summary["recovery_payment_hash"] = recovered["payment_hash"]
        summary["recovery_fee_sat"] = recovered["fee_sat"]
        summary["result"] = "ANT CONTINUATION PROOF PASS"
        summary["seconds"] = round(time.time() - started_all, 1)
        note("ANT CONTINUATION PROOF PASS in %s seconds"
             % summary["seconds"])
        return 0
    finally:
        with open(os.path.join(WORK, "summary.json"), "w") as fh:
            json.dump(summary, fh, indent=2)
        for key in list(PROCS.keys()):
            try:
                stop_one(key)
            except Exception as err:
                note("stop %s failed %s" % (key, err))
        with open(os.path.join(WORK, "run.log"), "w") as fh:
            fh.write("\n".join(LOG) + "\n")


if __name__ == "__main__":
    sys.exit(main())
