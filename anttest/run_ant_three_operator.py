#!/usr/bin/env python3
"""ANT three operator regtest: three independent operators.

Each operator runs its own Bitcoin Core regtest node plus its own
ANT node. Operators A and B open a 20 BTC channel, B and C open a
10 BTC channel. Payments: A pays B 5 BTC, B pays C 2 BTC, C pays A
1 BTC routed C to B to A. Then every node restarts and the channels,
balances and settled invoices are verified again.

Regtest only. No mainnet funds. No connection to the public
Lightning Network. All ports are localhost only.

Usage: python3 run_ant_three_operator.py
Exit 0 with ANT THREE OPERATOR PASS only when every step passes.
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
WORK = os.path.join(HOME, "workspace", "ant_regtest3")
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


def note(msg):
    line = "[%s] %s" % (time.strftime("%H:%M:%S", time.gmtime()), msg)
    LOG.append(line)
    print(line, flush=True)


def run(cmd, timeout=120, expect_ok=True):
    cmd = [str(c) for c in cmd]
    note("RUN: %s" % " ".join(cmd))
    proc = subprocess.run(cmd, capture_output=True, text=True,
                          timeout=timeout)
    if proc.stdout.strip():
        note("OUT: %s" % proc.stdout.strip()[:2000])
    if proc.stderr.strip():
        note("ERR: %s" % proc.stderr.strip()[:2000])
    if expect_ok and proc.returncode != 0:
        raise RuntimeError("command failed, exit %d: %s; stderr: %s"
                           % (proc.returncode, " ".join(cmd),
                              proc.stderr.strip()[:500]))
    return proc


def btc_cli(datadir, *args):
    cmd = [BITCOIN_CLI, "-datadir=" + datadir, "-regtest",
           "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS] + list(args)
    proc = run(cmd)
    out = proc.stdout.strip()
    if not out:
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return out




def guard_chain(datadir):
    """Fail at once unless the live bitcoind reports chain regtest.

    Calls bitcoin-cli with no chain flag, so the chain reported is the
    chain the running bitcoind actually serves. A bitcoind started
    without regtest reports chain main and this raises at once.
    """
    cmd = [BITCOIN_CLI, "-datadir=" + datadir,
           "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS,
           "getblockchaininfo"]
    proc = run(cmd)
    info = json.loads(proc.stdout)
    chain = info.get("chain")
    note("REGTEST GUARD: %s chain reported is %s" % (datadir, chain))
    if chain != "regtest":
        raise RuntimeError(
            "REGTEST GUARD FAIL: chain is %s, not regtest, in %s"
            % (chain, datadir))
    note("REGTEST GUARD PASS: chain is regtest in %s" % datadir)

def antcli(antdir, rpcport, *args, timeout=120):
    cmd = [ANTCLI, "--antdir=" + antdir, "--network=regtest",
           "--rpcserver=127.0.0.1:%d" % rpcport] + list(args)
    proc = run(cmd, timeout=timeout)
    return json.loads(proc.stdout) if proc.stdout.strip() else None


def wait_for(fn, desc, timeout=180, interval=2):
    deadline = time.time() + timeout
    last_err = None
    while time.time() < deadline:
        try:
            result = fn()
            if result is not None:
                return result
        except Exception as err:
            last_err = err
        time.sleep(interval)
    raise RuntimeError("timeout waiting for %s: %s" % (desc, last_err))


def wait_ant_synced(antdir, rpcport, name):
    def check():
        info = antcli(antdir, rpcport, "getinfo")
        if info.get("synced_to_chain"):
            return info
        return None
    info = wait_for(check, "%s chain sync" % name, timeout=240)
    note("%s synced, block height %s, identity %s"
         % (name, info.get("block_height"), info.get("identity_pubkey")))
    return info


# name, bitcoind rpc, bitcoind p2p, zmq block, zmq tx, addnode, ant rpc,
# ant listen, ant rest, bitcoind rpc for ant
OPS = [
    ("a", 18443, 18444, 28332, 28333, None, 11009, 19735, 18080),
    ("b", 19443, 19444, 29332, 29333, "127.0.0.1:18444", 11010, 19736, 18081),
    ("c", 20443, 20444, 30332, 30333, "127.0.0.1:18444", 11011, 19737, 18082),
]


def ant_cmd(name, rpc, listen, rest, brpc, zmq_b, zmq_t):
    return [ANT,
            "--antdir=" + os.path.join(WORK, "ant_" + name),
            "--bitcoin.active", "--bitcoin.regtest",
            "--bitcoin.node=bitcoind",
            "--bitcoind.rpchost=127.0.0.1:%d" % brpc,
            "--bitcoind.rpcuser=" + RPC_USER,
            "--bitcoind.rpcpass=" + RPC_PASS,
            "--bitcoind.zmqpubrawblock=tcp://127.0.0.1:%d" % zmq_b,
            "--bitcoind.zmqpubrawtx=tcp://127.0.0.1:%d" % zmq_t,
            "--rpclisten=127.0.0.1:%d" % rpc,
            "--listen=127.0.0.1:%d" % listen,
            "--restlisten=127.0.0.1:%d" % rest,
            "--debuglevel=debug",
            "--noseedbackup"]


def open_channel(antdir, rpc, dest_pubkey, amt_sats):
    opened = None
    for attempt in range(12):
        try:
            opened = antcli(antdir, rpc, "openchannel",
                            "--node_key=" + dest_pubkey,
                            "--local_amt=%d" % amt_sats,
                            "--sat_per_vbyte=2")
            break
        except RuntimeError as err:
            if "wallet is fully synced" in str(err) and attempt < 11:
                note("wallet not fully synced yet, retry %d" % attempt)
                time.sleep(10)
                continue
            raise
    assert opened is not None, "openchannel never succeeded"
    return opened


def pay_invoice(payer_dir, payer_rpc, payee_dir, payee_rpc, amt_sats):
    # The graph edge for a hop two steps away is learned by gossip
    # after the channels become active, so the first pay attempt can
    # report no route. A failed payment is permanent for its invoice
    # hash, so each retry uses a fresh invoice. Retry up to 12 times.
    paid = None
    last_err = None
    for attempt in range(12):
        invoice = antcli(payee_dir, payee_rpc, "addinvoice",
                         "--amt=%d" % amt_sats)
        pay_req = invoice["payment_request"]
        note("invoice %d sats, pay_req %s" % (amt_sats, pay_req[:80]))
        try:
            paid = antcli(payer_dir, payer_rpc, "payinvoice",
                          "--pay_req=" + pay_req, "--fee_limit=100000",
                          "--timeout=90s", "--force", "--json", timeout=300)
            break
        except RuntimeError as err:
            last_err = err
            if attempt < 11:
                note("payment not ready yet, retry %d: %s"
                     % (attempt, str(err)[:200]))
                time.sleep(10)
                continue
            raise
    assert paid is not None, "payinvoice never succeeded: %s" % last_err
    note("payment result %s" % paid)
    assert paid.get("status") in ("SUCCEEDED", None), \
        "payment did not succeed: %s" % paid
    return paid


def main():
    start = time.time()
    if os.path.exists(WORK):
        shutil.rmtree(WORK)
    os.makedirs(WORK)
    procs = []

    def start_bg(cmd, logname):
        logpath = os.path.join(WORK, logname)
        logfile = open(logpath, "w")
        proc = subprocess.Popen(cmd, stdout=logfile, stderr=subprocess.STDOUT)
        procs.append(proc)
        note("STARTED pid %d: %s" % (proc.pid, " ".join(cmd)))
        return proc

    try:
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            datadir = os.path.join(WORK, "bitcoind_" + name)
            os.makedirs(datadir)
            conf = [
                "regtest=1", "server=1", "listen=1", "discover=0",
                "dnsseed=0", "txindex=1", "fallbackfee=0.00001",
                "rpcuser=" + RPC_USER, "rpcpassword=" + RPC_PASS,
                "[regtest]",
                "rpcport=%d" % rpc, "port=%d" % p2p,
                "zmqpubrawblock=tcp://127.0.0.1:%d" % zmq_b,
                "zmqpubrawtx=tcp://127.0.0.1:%d" % zmq_t,
            ]
            if addnode:
                conf.append("addnode=" + addnode)
            with open(os.path.join(datadir, "bitcoin.conf"), "w") as fh:
                fh.write("\n".join(conf) + "\n")
            start_bg([BITCOIND, "-datadir=" + datadir],
                     "bitcoind_%s.log" % name)
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            datadir = os.path.join(WORK, "bitcoind_" + name)
            wait_for(lambda d=datadir: btc_cli(d, "getblockcount"),
                     "bitcoind %s RPC" % name)
            note("bitcoind %s RPC up" % name)
            guard_chain(datadir)
        # B and C already peer with A through addnode in bitcoin.conf,
        # so no explicit addnode call is needed here.

        btc_cli(os.path.join(WORK, "bitcoind_a"), "createwallet", "miner")
        addr = btc_cli(os.path.join(WORK, "bitcoind_a"),
                       "getnewaddress", "miner")
        mined = btc_cli(os.path.join(WORK, "bitcoind_a"),
                        "generatetoaddress", 101, addr)
        note("mined 101 blocks, last %s" % mined[-1])
        bal_a = btc_cli(os.path.join(WORK, "bitcoind_a"), "getbalance", "*")
        note("bitcoind A wallet balance %s BTC" % bal_a)
        assert float(bal_a) >= 30, "miner balance too low: %s" % bal_a

        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            start_bg(ant_cmd(name, arpc, listen, rest, rpc, zmq_b, zmq_t),
                     "ant_%s.log" % name)
        infos = {}
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            infos[name] = wait_ant_synced(os.path.join(WORK, "ant_" + name),
                                          arpc, "ANT " + name.upper())
        assert len({infos[n]["identity_pubkey"] for n in infos}) == 3

        # Fund A with 30 BTC and B with 15 BTC on chain.
        for name, amt in (("a", 30), ("b", 15)):
            antdir = os.path.join(WORK, "ant_" + name)
            rpc = dict((o[0], o[6]) for o in OPS)[name]
            newaddr = antcli(antdir, rpc, "newaddress", "p2wkh")
            txid = btc_cli(os.path.join(WORK, "bitcoind_a"),
                           "sendtoaddress", newaddr["address"], amt)
            note("funded ANT %s %d BTC, txid %s" % (name.upper(), amt, txid))
        btc_cli(os.path.join(WORK, "bitcoind_a"), "generatetoaddress", 6, addr)
        for name in ("a", "b"):
            antdir = os.path.join(WORK, "ant_" + name)
            rpc = dict((o[0], o[6]) for o in OPS)[name]
            wallet = wait_for(lambda d=antdir, r=rpc: antcli(d, r, "walletbalance"),
                              "ANT %s wallet balance" % name.upper())
            note("ANT %s wallet balance %s" % (name.upper(), wallet))

        # Connect A to B and B to C.
        antcli(os.path.join(WORK, "ant_a"), 11009, "connect",
               "%s@127.0.0.1:19736" % infos["b"]["identity_pubkey"])
        antcli(os.path.join(WORK, "ant_b"), 11010, "connect",
               "%s@127.0.0.1:19737" % infos["c"]["identity_pubkey"])
        note("ANT A connected to B, B connected to C")

        # Open channels A-B 20 BTC and B-C 10 BTC.
        opened_ab = open_channel(os.path.join(WORK, "ant_a"), 11009,
                                 infos["b"]["identity_pubkey"], 2000000000)
        chan_ab = opened_ab["funding_txid"]
        note("channel A-B funding txid %s" % chan_ab)
        opened_bc = open_channel(os.path.join(WORK, "ant_b"), 11010,
                                 infos["c"]["identity_pubkey"], 1000000000)
        chan_bc = opened_bc["funding_txid"]
        note("channel B-C funding txid %s" % chan_bc)
        # Give the funding transactions time to propagate to the
        # miner before mining the confirmation blocks, or the
        # blocks can be mined before the second funding transaction
        # arrives and it stays unconfirmed.
        time.sleep(10)
        btc_cli(os.path.join(WORK, "bitcoind_a"), "generatetoaddress", 6, addr)

        def active_channels(name, rpc):
            chans = antcli(os.path.join(WORK, "ant_" + name), rpc,
                           "listchannels")["channels"]
            active = [c for c in chans if c["active"]]
            return active if active else None

        chans_a = wait_for(lambda: active_channels("a", 11009),
                           "ANT A active channel", timeout=180)
        chans_b = wait_for(lambda: active_channels("b", 11010),
                           "ANT B active channels", timeout=180)
        chans_c = wait_for(lambda: active_channels("c", 11011),
                           "ANT C active channel", timeout=180)
        note("active channels A %d B %d C %d"
             % (len(chans_a), len(chans_b), len(chans_c)))
        assert len(chans_a) == 1 and len(chans_b) == 2 and len(chans_c) == 1

        # Payments: A to B 5 BTC, B to C 2 BTC, C to A 1 BTC via B.
        pay_ab = pay_invoice(os.path.join(WORK, "ant_a"), 11009,
                             os.path.join(WORK, "ant_b"), 11010, 500000000)
        pay_bc = pay_invoice(os.path.join(WORK, "ant_b"), 11010,
                             os.path.join(WORK, "ant_c"), 11011, 200000000)
        pay_ca = pay_invoice(os.path.join(WORK, "ant_c"), 11011,
                             os.path.join(WORK, "ant_a"), 11009, 100000000)

        def settled_count(name, rpc):
            invoices = antcli(os.path.join(WORK, "ant_" + name), rpc,
                              "listinvoices")
            settled = [i for i in invoices["invoices"] if i.get("settled")]
            return len(settled) if settled else None

        for name, rpc, want in (("a", 11009, 1), ("b", 11010, 1),
                                ("c", 11011, 1)):
            got = wait_for(lambda n=name, r=rpc: settled_count(n, r),
                           "settled invoice on ANT " + name.upper(), timeout=120)
            note("ANT %s settled invoices %s" % (name.upper(), got))
            assert got >= want

        # Record balances before restart.
        before = {}
        for name, rpc in (("a", 11009), ("b", 11010), ("c", 11011)):
            chans = antcli(os.path.join(WORK, "ant_" + name), rpc,
                           "listchannels")["channels"]
            before[name] = sorted(
                (c["local_balance"], c["remote_balance"]) for c in chans)
            note("before restart ANT %s channels %s" % (name.upper(), before[name]))

        # Recovery: stop everything, restart, verify unchanged.
        note("recovery: stopping all nodes")
        for proc in reversed(procs):
            proc.send_signal(signal.SIGTERM)
        for proc in reversed(procs):
            try:
                proc.wait(timeout=30)
            except subprocess.TimeoutExpired:
                proc.kill()
        procs.clear()
        time.sleep(3)
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            datadir = os.path.join(WORK, "bitcoind_" + name)
            start_bg([BITCOIND, "-datadir=" + datadir],
                     "bitcoind_%s_restart.log" % name)
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            datadir = os.path.join(WORK, "bitcoind_" + name)
            wait_for(lambda d=datadir: btc_cli(d, "getblockcount"),
                     "bitcoind %s RPC after restart" % name)
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            start_bg(ant_cmd(name, arpc, listen, rest, rpc, zmq_b, zmq_t),
                     "ant_%s_restart.log" % name)
        for (name, rpc, p2p, zmq_b, zmq_t, addnode, arpc, listen, rest) in OPS:
            wait_ant_synced(os.path.join(WORK, "ant_" + name), arpc,
                            "ANT " + name.upper() + " after restart")
        for name, rpc in (("a", 11009), ("b", 11010), ("c", 11011)):
            chans = antcli(os.path.join(WORK, "ant_" + name), rpc,
                           "listchannels")["channels"]
            after = sorted((c["local_balance"], c["remote_balance"])
                           for c in chans)
            note("after restart ANT %s channels %s" % (name.upper(), after))
            assert after == before[name], \
                "ANT %s balances changed across restart" % name.upper()
            got = settled_count(name, rpc)
            assert got and got >= 1, "settled invoice missing after restart"

        summary = {
            "result": "ANT THREE OPERATOR PASS",
            "channel_ab_sats": 2000000000,
            "channel_bc_sats": 1000000000,
            "channel_ab_funding_txid": chan_ab,
            "channel_bc_funding_txid": chan_bc,
            "payment_ab_sats": 500000000,
            "payment_bc_sats": 200000000,
            "payment_ca_sats": 100000000,
            "payment_ab_value_msat": pay_ab.get("value_msat"),
            "payment_bc_value_msat": pay_bc.get("value_msat"),
            "payment_ca_value_msat": pay_ca.get("value_msat"),
            "seconds": round(time.time() - start, 1),
        }
        with open(os.path.join(WORK, "summary.json"), "w") as fh:
            json.dump(summary, fh, indent=2)
        note("ANT THREE OPERATOR PASS in %s seconds" % summary["seconds"])
        return 0
    finally:
        for proc in reversed(procs):
            try:
                proc.send_signal(signal.SIGTERM)
            except Exception:
                pass
        for proc in reversed(procs):
            try:
                proc.wait(timeout=30)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
        with open(os.path.join(WORK, "run.log"), "w") as fh:
            fh.write("\n".join(LOG) + "\n")


if __name__ == "__main__":
    sys.exit(main())
