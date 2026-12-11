#!/usr/bin/env python3
"""ANT combined regtest test: Bitcoin Core plus ANT, two operators.

Two independent operators, each with its own Bitcoin Core regtest node
plus its own ANT node, connect directly, open a large channel, complete
a large payment, verify it independently, and recover after restart.

Large amounts, above the old AETHER small amount limits:
1 Channel: 20 BTC, 2000000000 sats. Old wumbo cap was 10 BTC, so old
   AETHER would refuse this channel. New AETHER cap is 100 BTC.
2 Payment: 5 BTC, 500000000 sats. Old non wumbo channel maximum was
   0.16777215 BTC, so a 5 BTC payment could never travel on a small
   AETHER channel. New AETHER cap allows it inside a 20 BTC channel.

Regtest only. No mainnet funds. No connection to the public AETHER
Network is made in any step. All ports are localhost only.

Usage: python3 run_ant_regtest.py
Exit 0 with ANT REGTEST PASS only when every step passes.
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
WORK = os.path.join(HOME, "workspace", "ant_regtest")
BITCOIND = os.path.join(HOME, "workspace", "aether", "bitcoin_core_binary",
                        "bitcoin-31.1", "bin", "bitcoind")
BITCOIN_CLI = os.path.join(HOME, "workspace", "aether",
                           "bitcoin_core_binary", "bitcoin-31.1", "bin",
                           "bitcoin-cli")
ANT = os.path.join(HOME, "workspace", "ant_build", "ant")
ANTCLI = os.path.join(HOME, "workspace", "ant_build", "antcli")

RPC_USER = "ant"
RPC_PASS = "antpass"

CHANNEL_SATS = 2000000000
PAYMENT_SATS = 500000000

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
        except Exception as err:  # noqa: BLE001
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
        # 1 Bitcoind nodes.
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
            note("bitcoind %s RPC up" % name)
            guard_chain(datadir)

        # 2 Mine 101 blocks to operator A.
        btc_cli(os.path.join(WORK, "bitcoind_a"), "createwallet", "miner")
        addr = btc_cli(os.path.join(WORK, "bitcoind_a"),
                       "getnewaddress", "miner")
        note("miner address %s" % addr)
        mined = btc_cli(os.path.join(WORK, "bitcoind_a"),
                        "generatetoaddress", 101, addr)
        note("mined 101 blocks, last %s" % mined[-1])
        bal_a = btc_cli(os.path.join(WORK, "bitcoind_a"),
                        "getbalance", "*")
        note("bitcoind A wallet balance %s BTC" % bal_a)
        assert float(bal_a) >= 30, "miner balance too low: %s" % bal_a

        # 3 ANT nodes.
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
                      "--bitcoind.zmqpubrawblock=tcp://127.0.0.1:%d"
                      % zmq_b,
                      "--bitcoind.zmqpubrawtx=tcp://127.0.0.1:%d" % zmq_t,
                      "--rpclisten=127.0.0.1:%d" % rpc,
                      "--listen=127.0.0.1:%d" % listen,
                      "--restlisten=127.0.0.1:%d" % rest,
                      "--debuglevel=debug",
                      "--noseedbackup"],
                     "ant_%s.log" % name)

        info_a = wait_ant_synced(os.path.join(WORK, "ant_a"), 11009, "ANT A")
        info_b = wait_ant_synced(os.path.join(WORK, "ant_b"), 11010, "ANT B")
        assert info_a["identity_pubkey"] != info_b["identity_pubkey"]
        note("ANT A identity %s" % info_a["identity_pubkey"])
        note("ANT B identity %s" % info_b["identity_pubkey"])

        # 4 Fund ANT A on chain with 30 BTC.
        ant_a_dir = os.path.join(WORK, "ant_a")
        ant_b_dir = os.path.join(WORK, "ant_b")
        newaddr = antcli(ant_a_dir, 11009, "newaddress", "p2wkh")
        onchain_addr = newaddr["address"]
        note("ANT A onchain address %s" % onchain_addr)
        txid = btc_cli(os.path.join(WORK, "bitcoind_a"),
                       "sendtoaddress", onchain_addr, 30)
        note("funding txid %s" % txid)
        btc_cli(os.path.join(WORK, "bitcoind_a"),
                "generatetoaddress", 6, addr)
        wallet = wait_for(
            lambda: antcli(ant_a_dir, 11009, "walletbalance"),
            "ANT A wallet balance")
        note("ANT A wallet balance %s" % wallet)
        assert int(wallet["confirmed_balance"]) >= 2900000000, \
            "ANT A confirmed balance too low: %s" % wallet

        # 5 Connect A to B.
        antcli(ant_a_dir, 11009, "connect",
               "%s@127.0.0.1:19736" % info_b["identity_pubkey"])
        note("ANT A connected to ANT B")

        # 6 Open a 20 BTC channel, above the old 10 BTC wumbo cap.
        # The wallet may still be finishing its scan after the chain
        # sync, so retry the open until the wallet is fully synced.
        opened = None
        for attempt in range(12):
            try:
                opened = antcli(ant_a_dir, 11009, "openchannel",
                                "--node_key=" + info_b["identity_pubkey"],
                                "--local_amt=%d" % CHANNEL_SATS,
                                "--sat_per_vbyte=2")
                break
            except RuntimeError as err:
                if "wallet is fully synced" in str(err) and attempt < 11:
                    note("wallet not fully synced yet, retry %d" % attempt)
                    time.sleep(10)
                    continue
                raise
        assert opened is not None, "openchannel never succeeded"
        note("channel open result %s" % opened)
        chan_point = opened["funding_txid"]
        note("channel funding txid %s" % chan_point)
        btc_cli(os.path.join(WORK, "bitcoind_a"),
                "generatetoaddress", 6, addr)
        chans = wait_for(
            lambda: ([c for c in antcli(ant_a_dir, 11009,
                                       "listchannels")["channels"]
                     if c["active"]] or None),
            "ANT A active channel", timeout=180)
        note("ANT A active channels %s" % len(chans))
        chan = chans[0]
        note("channel capacity %s local %s remote %s"
             % (chan["capacity"], chan["local_balance"],
                chan["remote_balance"]))
        assert int(chan["capacity"]) == CHANNEL_SATS, \
            "channel capacity %s != %d" % (chan["capacity"], CHANNEL_SATS)

        # 6b Verify a route exists for the 5 BTC payment before paying.
        # The graph bandwidth hint for a just activated channel is
        # updated asynchronously after the channel announcement is
        # processed, so the first query can report 0 local balance
        # even though listchannels already shows the channel active.
        # Retry until the route appears, up to 120 seconds.
        routes = None
        for attempt in range(12):
            try:
                routes = antcli(ant_a_dir, 11009, "queryroutes",
                                "--dest=" + info_b["identity_pubkey"],
                                "--amt=%d" % PAYMENT_SATS,
                                "--final_cltv_delta=40")
                break
            except RuntimeError as err:
                if "insufficient local balance" in str(err) and attempt < 11:
                    note("route not ready yet, retry %d" % attempt)
                    time.sleep(10)
                    continue
                raise
        assert routes is not None, "queryroutes never succeeded"
        note("queryroutes found %s routes, first route total fees %s msat"
             % (len(routes.get("routes", [])),
                routes["routes"][0]["total_fees_msat"]
                if routes.get("routes") else "none"))
        assert routes.get("routes"), "no route found for 5 BTC payment"

        # 7 Add a 5 BTC invoice on B, above the old 0.16777215 BTC cap.
        invoice = antcli(ant_b_dir, 11010, "addinvoice",
                         "--amt=%d" % PAYMENT_SATS)
        pay_req = invoice["payment_request"]
        note("invoice payment request %s" % pay_req[:80])

        # 8 Pay the invoice from A. --force skips the interactive
        # payment confirmation prompt, which would otherwise wait
        # for input forever in a non interactive run.
        paid = antcli(ant_a_dir, 11009, "payinvoice",
                      "--pay_req=" + pay_req, "--fee_limit=100000",
                      "--timeout=90s", "--force", "--json", timeout=300)
        note("payment result %s" % paid)
        assert paid.get("status") in ("SUCCEEDED", None), \
            "payment did not succeed: %s" % paid

        # 9 Verify independently on both sides.
        payments = antcli(ant_a_dir, 11009, "listpayments")
        done = [p for p in payments["payments"]
                if p.get("status") == "SUCCEEDED"]
        assert done, "no succeeded payment on ANT A"
        pay = done[0]
        note("ANT A payment value %s msat fee %s msat"
             % (pay["value_msat"], pay["fee_msat"]))
        assert int(pay["value_msat"]) == PAYMENT_SATS * 1000, \
            "payment value mismatch: %s" % pay["value_msat"]

        def settled_invoices():
            invoices = antcli(ant_b_dir, 11010, "listinvoices")
            settled = [i for i in invoices["invoices"] if i.get("settled")]
            return settled if settled else None

        settled = wait_for(settled_invoices,
                           "settled invoice on ANT B", timeout=120)
        inv = settled[0]
        note("ANT B invoice settled, amt paid %s sats"
             % inv["amt_paid_sat"])
        assert int(inv["amt_paid_sat"]) == PAYMENT_SATS, \
            "invoice paid amount mismatch: %s" % inv["amt_paid_sat"]

        chans_a = antcli(ant_a_dir, 11009, "listchannels")["channels"][0]
        chans_b = antcli(ant_b_dir, 11010, "listchannels")["channels"][0]
        note("after payment ANT A local %s remote %s"
             % (chans_a["local_balance"], chans_a["remote_balance"]))
        note("after payment ANT B local %s remote %s"
             % (chans_b["local_balance"], chans_b["remote_balance"]))
        assert int(chans_a["remote_balance"]) >= PAYMENT_SATS, \
            "ANT A remote balance did not grow by payment"

        # 10 Recovery: stop everything, restart, verify unchanged.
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

        for name, rpc, p2p in [("a", 18443, 18444), ("b", 19443, 19444)]:
            datadir = os.path.join(WORK, "bitcoind_" + name)
            start_bg([BITCOIND, "-datadir=" + datadir],
                     "bitcoind_%s_restart.log" % name)
        for name in ("a", "b"):
            datadir = os.path.join(WORK, "bitcoind_" + name)
            wait_for(lambda d=datadir: btc_cli(d, "getblockcount"),
                     "bitcoind %s RPC after restart" % name)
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
                      "--bitcoind.zmqpubrawblock=tcp://127.0.0.1:%d"
                      % zmq_b,
                      "--bitcoind.zmqpubrawtx=tcp://127.0.0.1:%d" % zmq_t,
                      "--rpclisten=127.0.0.1:%d" % rpc,
                      "--listen=127.0.0.1:%d" % listen,
                      "--restlisten=127.0.0.1:%d" % rest,
                      "--debuglevel=debug",
                      "--noseedbackup"],
                     "ant_%s_restart.log" % name)
        wait_ant_synced(ant_a_dir, 11009, "ANT A after restart")
        wait_ant_synced(ant_b_dir, 11010, "ANT B after restart")
        chans_a2 = antcli(ant_a_dir, 11009, "listchannels")["channels"]
        chans_b2 = antcli(ant_b_dir, 11010, "listchannels")["channels"]
        assert len(chans_a2) == 1 and len(chans_b2) == 1, \
            "channel missing after restart"
        note("after restart ANT A local %s remote %s"
             % (chans_a2[0]["local_balance"],
                chans_a2[0]["remote_balance"]))
        assert chans_a2[0]["local_balance"] == chans_a["local_balance"], \
            "ANT A local balance changed across restart"
        assert chans_a2[0]["remote_balance"] == chans_a["remote_balance"], \
            "ANT A remote balance changed across restart"
        invoices2 = antcli(ant_b_dir, 11010, "listinvoices")
        settled2 = [i for i in invoices2["invoices"] if i.get("settled")]
        assert len(settled2) == 1, "settled invoice missing after restart"
        note("after restart settled invoice still present, amt paid %s"
             % settled2[0]["amt_paid_sat"])

        summary = {
            "result": "ANT REGTEST PASS",
            "channel_sats": CHANNEL_SATS,
            "payment_sats": PAYMENT_SATS,
            "funding_txid": chan_point,
            "payment_value_msat": pay["value_msat"],
            "invoice_amt_paid_sat": inv["amt_paid_sat"],
            "ant_a_local_after": chans_a["local_balance"],
            "ant_a_remote_after": chans_a["remote_balance"],
            "ant_b_local_after": chans_b["local_balance"],
            "ant_b_remote_after": chans_b["remote_balance"],
            "seconds": round(time.time() - start, 1),
        }
        with open(os.path.join(WORK, "summary.json"), "w") as fh:
            json.dump(summary, fh, indent=2)
        note("ANT REGTEST PASS in %s seconds" % summary["seconds"])
        return 0
    finally:
        for proc in reversed(procs):
            try:
                proc.send_signal(signal.SIGTERM)
            except Exception:  # noqa: BLE001
                pass
        for proc in reversed(procs):
            try:
                proc.wait(timeout=30)
            except Exception:  # noqa: BLE001
                try:
                    proc.kill()
                except Exception:  # noqa: BLE001
                    pass
        with open(os.path.join(WORK, "run.log"), "w") as fh:
            fh.write("\n".join(LOG) + "\n")


if __name__ == "__main__":
    sys.exit(main())
