#!/usr/bin/env python3
"""ANT 101 BTC over cap test: prove a channel above the 100 BTC cap is refused.

Two operators on regtest. Operator A is funded with 150 BTC on chain.
A 101 BTC channel open is attempted and must be refused by the
100 BTC wumbo cap. The exact error is recorded. Then a 100 BTC
channel is NOT opened here; this script only proves the refusal.

Regtest only. No mainnet funds. No connection to the public
Lightning Network. All ports are localhost only.

Usage: python3 run_ant_overcap.py
Exit 0 with ANT OVERCAP REFUSED only when the 101 BTC open is refused
with a cap error.
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
WORK = os.path.join(HOME, "workspace", "ant_regtest_overcap")
BITCOIND = os.path.join(HOME, "workspace", "aether", "bitcoin_core_binary",
                        "bitcoin-31.1", "bin", "bitcoind")
BITCOIN_CLI = os.path.join(HOME, "workspace", "aether",
                           "bitcoin_core_binary", "bitcoin-31.1", "bin",
                           "bitcoin-cli")
ANT = os.path.join(HOME, "workspace", "ant_build", "ant")
ANTCLI = os.path.join(HOME, "workspace", "ant_build", "antcli")

RPC_USER = "ant"
RPC_PASS = "antpass"
OVER_CAP_SATS = 10100000000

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


def btc_cli(datadir, *args, timeout=120):
    cmd = [BITCOIN_CLI, "-datadir=" + datadir, "-regtest",
           "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS] + list(args)
    proc = run(cmd, timeout=timeout)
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
        for name, rpc, p2p, zmq_b, zmq_t, addnode in [
                ("a", 18443, 18444, 28332, 28333, None),
                ("b", 19443, 19444, 29332, 29333, "127.0.0.1:18444")]:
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
        for name in ("a", "b"):
            datadir = os.path.join(WORK, "bitcoind_" + name)
            wait_for(lambda d=datadir: btc_cli(d, "getblockcount"),
                     "bitcoind %s RPC" % name)
            guard_chain(datadir)
        btc_cli(os.path.join(WORK, "bitcoind_a"), "createwallet", "miner")
        addr = btc_cli(os.path.join(WORK, "bitcoind_a"),
                       "getnewaddress", "miner")
        # Coinbase matures after 100 blocks, so at height 101 only
        # the first block is spendable, 50 BTC. Mine 105 blocks so
        # blocks 1 to 5 are mature, 250 BTC, enough to fund 150 BTC.
        mined = btc_cli(os.path.join(WORK, "bitcoind_a"),
                        "generatetoaddress", 105, addr, timeout=600)
        note("mined 105 blocks, last %s" % mined[-1])
        bal = btc_cli(os.path.join(WORK, "bitcoind_a"), "getbalance", "*")
        note("bitcoind A wallet balance %s BTC" % bal)
        assert float(bal) >= 150, "miner balance too low: %s" % bal

        for name, rpc, listen, rest, brpc, zmq_b, zmq_t in [
                ("a", 11009, 19735, 18080, 18443, 28332, 28333),
                ("b", 11010, 19736, 18081, 19443, 29332, 29333)]:
            antdir = os.path.join(WORK, "ant_" + name)
            start_bg([ANT,
                      "--antdir=" + antdir,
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
                      "--noseedbackup"],
                     "ant_%s.log" % name)

        def synced(antdir, rpcport):
            info = antcli(antdir, rpcport, "getinfo")
            return info if info.get("synced_to_chain") else None

        info_a = wait_for(lambda: synced(os.path.join(WORK, "ant_a"), 11009),
                          "ANT A chain sync", timeout=240)
        info_b = wait_for(lambda: synced(os.path.join(WORK, "ant_b"), 11010),
                          "ANT B chain sync", timeout=240)
        note("ANT A identity %s" % info_a["identity_pubkey"])
        note("ANT B identity %s" % info_b["identity_pubkey"])

        newaddr = antcli(os.path.join(WORK, "ant_a"), 11009,
                         "newaddress", "p2wkh")
        txid = btc_cli(os.path.join(WORK, "bitcoind_a"),
                       "sendtoaddress", newaddr["address"], 150)
        note("funded ANT A 150 BTC, txid %s" % txid)
        btc_cli(os.path.join(WORK, "bitcoind_a"), "generatetoaddress", 6, addr)
        # wait_for returns as soon as the RPC call succeeds, so check
        # the balance inside the wait, or the open is attempted before
        # the wallet has synced the funding transaction.
        def wallet_ready():
            wallet = antcli(os.path.join(WORK, "ant_a"), 11009,
                            "walletbalance")
            if int(wallet["confirmed_balance"]) >= 14900000000:
                return wallet
            return None

        wallet = wait_for(wallet_ready, "ANT A wallet balance", timeout=240)
        note("ANT A wallet balance %s" % wallet)

        antcli(os.path.join(WORK, "ant_a"), 11009, "connect",
               "%s@127.0.0.1:19736" % info_b["identity_pubkey"])
        note("ANT A connected to ANT B")

        # Attempt the 101 BTC open. It must be refused. antcli exits
        # non zero, so call it directly and capture the error text.
        # The wallet balance can show the funds before the funding
        # manager reports the wallet fully synced, so retry while
        # the refusal is only the sync check, up to 12 attempts.
        cmd = [ANTCLI, "--antdir=" + os.path.join(WORK, "ant_a"),
               "--network=regtest", "--rpcserver=127.0.0.1:11009",
               "openchannel", "--node_key=" + info_b["identity_pubkey"],
               "--local_amt=%d" % OVER_CAP_SATS, "--sat_per_vbyte=2"]
        proc = None
        for attempt in range(12):
            note("RUN: %s" % " ".join(cmd))
            proc = subprocess.run(cmd, capture_output=True, text=True,
                                  timeout=180)
            note("openchannel 101 BTC exit %d" % proc.returncode)
            note("openchannel 101 BTC stdout %s" % proc.stdout.strip()[:2000])
            note("openchannel 101 BTC stderr %s"
                 % proc.stderr.strip()[:2000])
            if "wallet is fully synced" in proc.stderr and attempt < 11:
                note("wallet not fully synced yet, retry %d" % attempt)
                time.sleep(10)
                continue
            break
        assert proc is not None
        error_text = (proc.stdout + proc.stderr).strip()
        assert proc.returncode != 0, \
            "101 BTC channel open SUCCEEDED, cap is broken"
        assert ("100" in error_text or "max" in error_text.lower()
                or "exceed" in error_text.lower()
                or "too large" in error_text.lower()
                or "wumbo" in error_text.lower()), \
            "refusal error does not mention the cap: %s" % error_text
        chans = antcli(os.path.join(WORK, "ant_a"), 11009, "listchannels")
        note("ANT A channels after refused open: %s" % chans)
        assert not chans.get("channels"), \
            "a channel exists after the refused open: %s" % chans

        summary = {
            "result": "ANT OVERCAP REFUSED",
            "attempted_sats": OVER_CAP_SATS,
            "cap_sats": 10000000000,
            "exit_code": proc.returncode,
            "error_text": error_text[:1000],
            "funding_txid": txid,
            "seconds": round(time.time() - start, 1),
        }
        with open(os.path.join(WORK, "summary.json"), "w") as fh:
            json.dump(summary, fh, indent=2)
        note("ANT OVERCAP REFUSED in %s seconds" % summary["seconds"])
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
