#!/usr/bin/env python3
"""ANT watchtower breach remedy proof on disposable regtest operators.

Three disposable ANT operators share one Bitcoin Core regtest chain.
Willy runs the watchtower. Dave is the victim and registers Willy as
his tower. Carol is the cheating peer. Dave opens a private channel
to Carol and pays her six times, which revokes her earlier commitment
state. Dave then goes offline. Carol is rolled back to the copied
state from before the payments and force closes with the revoked
commitment. Willy must broadcast the justice transaction while Dave
stays offline, sweeping the channel funds to Dave with no reward to
Willy. Dave restarts last and must find the swept balance in his
wallet and no open channel.

Regtest only. No mainnet funds. Every wallet is disposable and is
created with no seed backup. No seed is printed or recorded. All
ports are on the loopback interface.

Usage: python3 run_ant_watchtower.py
Exit 0 with ANT WATCHTOWER PASS only when every step passes.
"""

import json
import os
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
WORK = os.path.join(HOME, "workspace", "ant_watchtower_proof", "run")
BIN = os.path.join(HOME, "workspace", "ant_watchtower_proof", "bin")
BITCOIND = os.path.join(HOME, "workspace", "aether",
                        "bitcoin_core_binary", "bitcoin-31.1", "bin",
                        "bitcoind")
BITCOIN_CLI = os.path.join(HOME, "workspace", "aether",
                           "bitcoin_core_binary", "bitcoin-31.1",
                           "bin", "bitcoin-cli")
ANT = os.path.join(BIN, "ant")
ANTCLI = os.path.join(BIN, "antcli")

RPC_USER = "ant"
RPC_PASS = "antpass"

BTC_RPC = 31443
BTC_P2P = 31444
ZMQ_BLOCK = 31332
ZMQ_TX = 31333

NODES = {
    "willy": {"rpc": 31109, "listen": 31735, "rest": 31880},
    "dave": {"rpc": 31110, "listen": 31736, "rest": 31881},
    "carol": {"rpc": 31111, "listen": 31737, "rest": 31882},
}
TOWER_LISTEN = 31935

CHANNEL_SATS = 10000000
PUSH_SATS = 2500000
PAYMENT_SATS = 10000
NUM_PAYMENTS = 6

EVIDENCE = {}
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


def btc_cli(*args):
    datadir = os.path.join(WORK, "bitcoind")
    cmd = [BITCOIN_CLI, "-datadir=" + datadir, "-regtest",
           "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS]
    cmd += [("true" if a is True else "false" if a is False
             else str(a)) for a in args]
    proc = run(cmd)
    out = proc.stdout.strip()
    if not out:
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return out


def guard_chain():
    datadir = os.path.join(WORK, "bitcoind")
    cmd = [BITCOIN_CLI, "-datadir=" + datadir,
           "-rpcuser=" + RPC_USER, "-rpcpassword=" + RPC_PASS,
           "getblockchaininfo"]
    proc = run(cmd)
    chain = json.loads(proc.stdout).get("chain")
    note("REGTEST GUARD: chain reported is %s" % chain)
    if chain != "regtest":
        raise RuntimeError("REGTEST GUARD FAIL: chain is %s" % chain)
    note("REGTEST GUARD PASS: chain is regtest")


def antcli(name, *args, timeout=120):
    antdir = os.path.join(WORK, "ant_" + name)
    cmd = [ANTCLI, "--antdir=" + antdir, "--network=regtest",
           "--rpcserver=127.0.0.1:%d" % NODES[name]["rpc"]]
    cmd += [str(a) for a in args]
    proc = run(cmd, timeout=timeout)
    out = proc.stdout.strip()
    if not out:
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return out


def wait_for(fn, desc, timeout=240, interval=2):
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


def wait_synced(name):
    def check():
        info = antcli(name, "getinfo")
        if info and info.get("synced_to_chain"):
            return info
        return None
    info = wait_for(check, "%s chain sync" % name)
    note("%s synced, block height %s, identity %s"
         % (name, info.get("block_height"),
            info.get("identity_pubkey")))
    return info


def channel_of(name):
    chans = antcli(name, "listchannels").get("channels", [])
    return chans[0] if chans else None


def main():
    start = time.time()
    if os.path.exists(WORK):
        shutil.rmtree(WORK)
    os.makedirs(WORK)

    procs = {}

    def start_bg(key, cmd, logname):
        logpath = os.path.join(WORK, logname)
        logfile = open(logpath, "a")
        proc = subprocess.Popen(cmd, stdout=logfile,
                                stderr=subprocess.STDOUT)
        procs[key] = proc
        note("STARTED %s pid %d: %s" % (key, proc.pid, " ".join(cmd)))
        return proc

    def stop(key):
        proc = procs.pop(key, None)
        if proc is None:
            return
        proc.terminate()
        try:
            proc.wait(timeout=60)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=30)
        note("STOPPED %s exit %s" % (key, proc.returncode))

    def start_ant(name, extra):
        cfg = NODES[name]
        cmd = [ANT,
               "--antdir=" + os.path.join(WORK, "ant_" + name),
               "--bitcoin.active", "--bitcoin.regtest",
               "--bitcoin.node=bitcoind",
               "--bitcoind.rpchost=127.0.0.1:%d" % BTC_RPC,
               "--bitcoind.rpcuser=" + RPC_USER,
               "--bitcoind.rpcpass=" + RPC_PASS,
               "--bitcoind.zmqpubrawblock=tcp://127.0.0.1:%d"
               % ZMQ_BLOCK,
               "--bitcoind.zmqpubrawtx=tcp://127.0.0.1:%d" % ZMQ_TX,
               "--rpclisten=127.0.0.1:%d" % cfg["rpc"],
               "--listen=127.0.0.1:%d" % cfg["listen"],
               "--restlisten=127.0.0.1:%d" % cfg["rest"],
               "--debuglevel=debug",
               "--noseedbackup"] + extra
        return start_bg(name, cmd, "ant_%s.log" % name)

    try:
        # One Bitcoin Core regtest chain for all three operators.
        datadir = os.path.join(WORK, "bitcoind")
        os.makedirs(datadir)
        conf = [
            "regtest=1", "server=1", "listen=1", "discover=0",
            "dnsseed=0", "txindex=1", "fallbackfee=0.00001",
            "rpcuser=" + RPC_USER, "rpcpassword=" + RPC_PASS,
            "[regtest]",
            "rpcport=%d" % BTC_RPC, "port=%d" % BTC_P2P,
            "zmqpubrawblock=tcp://127.0.0.1:%d" % ZMQ_BLOCK,
            "zmqpubrawtx=tcp://127.0.0.1:%d" % ZMQ_TX,
        ]
        with open(os.path.join(datadir, "bitcoin.conf"), "w") as fh:
            fh.write("\n".join(conf) + "\n")
        start_bg("bitcoind", [BITCOIND, "-datadir=" + datadir],
                 "bitcoind.log")
        wait_for(lambda: btc_cli("getblockcount"), "bitcoind RPC")
        guard_chain()

        btc_cli("createwallet", "miner")
        miner_addr = btc_cli("getnewaddress", "miner")
        mined = btc_cli("generatetoaddress", 101, miner_addr)
        note("mined 101 blocks, last %s" % mined[-1])
        EVIDENCE["height_after_mining"] = btc_cli("getblockcount")

        # Willy the tower, Dave the victim, Carol the cheating peer.
        start_ant("willy", [
            "--watchtower.active",
            "--watchtower.externalip=127.0.0.1:%d" % TOWER_LISTEN,
            "--watchtower.listen=127.0.0.1:%d" % TOWER_LISTEN,
        ])
        start_ant("dave", ["--nolisten", "--wtclient.active"])
        start_ant("carol", [])

        info = {name: wait_synced(name) for name in NODES}
        EVIDENCE["identities"] = {
            name: info[name]["identity_pubkey"] for name in NODES}
        assert len(set(EVIDENCE["identities"].values())) == 3

        tower = antcli("willy", "tower", "info")
        note("tower info %s" % tower)
        tower_pubkey = tower["pubkey"]
        tower_listener = tower["listeners"][0]
        assert tower_listener == "127.0.0.1:%d" % TOWER_LISTEN, tower
        EVIDENCE["tower_pubkey"] = tower_pubkey
        EVIDENCE["tower_listener"] = tower_listener
        EVIDENCE["tower_uris"] = tower.get("uris")

        added = antcli("dave", "wtclient", "add",
                       "%s@%s" % (tower_pubkey, tower_listener))
        note("dave added tower %s" % added)

        # Fund Dave on chain and open the channel to Carol.
        dave_addr = antcli("dave", "newaddress", "p2wkh")["address"]
        fund_txid = btc_cli("sendtoaddress", dave_addr, "0.2")
        note("dave funding txid %s" % fund_txid)
        btc_cli("generatetoaddress", 6, miner_addr)
        wallet = wait_for(
            lambda: (lambda w: w if int(
                w["confirmed_balance"]) >= 19000000 else None)(
                antcli("dave", "walletbalance")),
            "dave wallet balance")
        note("dave wallet balance %s" % wallet)

        antcli("dave", "connect", "%s@127.0.0.1:%d"
               % (info["carol"]["identity_pubkey"],
                  NODES["carol"]["listen"]))
        note("dave connected to carol")

        opened = None
        for attempt in range(12):
            try:
                opened = antcli(
                    "dave", "openchannel",
                    "--node_key=" + info["carol"]["identity_pubkey"],
                    "--local_amt=%d" % CHANNEL_SATS,
                    "--push_amt=%d" % PUSH_SATS,
                    "--private",
                    "--sat_per_vbyte=2")
                break
            except RuntimeError as err:
                if "wallet is fully synced" in str(err) \
                        and attempt < 11:
                    note("wallet not fully synced yet, retry %d"
                         % attempt)
                    time.sleep(10)
                    continue
                raise
        assert opened is not None
        note("channel open result %s" % opened)
        funding_txid = opened["funding_txid"]
        EVIDENCE["funding_txid"] = funding_txid
        btc_cli("generatetoaddress", 6, miner_addr)

        def active_channel(name):
            chan = channel_of(name)
            if chan and chan.get("active"):
                return chan
            return None

        dave_chan = wait_for(lambda: active_channel("dave"),
                             "dave active channel")
        carol_chan = wait_for(lambda: active_channel("carol"),
                              "carol active channel")
        chan_point = dave_chan["channel_point"]
        EVIDENCE["channel_point"] = chan_point
        EVIDENCE["channel_capacity_sats"] = int(dave_chan["capacity"])
        assert int(dave_chan["capacity"]) == CHANNEL_SATS
        baseline_updates = int(carol_chan["num_updates"])
        EVIDENCE["carol_updates_before_payments"] = baseline_updates
        note("channel %s active, carol updates %d, carol local %s"
             % (chan_point, baseline_updates,
                carol_chan["local_balance"]))

        # Copy Carol state before the payments. This copied state is
        # the revoked state she will later broadcast.
        stop("carol")
        backup_dir = os.path.join(WORK, "carol_state_before_payments")
        shutil.copytree(os.path.join(WORK, "ant_carol"), backup_dir)
        note("carol state copied before payments")
        start_ant("carol", [])
        wait_synced("carol")
        antcli("dave", "connect", "%s@127.0.0.1:%d"
               % (info["carol"]["identity_pubkey"],
                  NODES["carol"]["listen"]))
        wait_for(lambda: active_channel("dave"),
                 "dave channel active after carol restart")
        wait_for(lambda: active_channel("carol"),
                 "carol channel active after restart")
        note("carol restarted from current state and reconnected")

        # Six payments revoke the copied commitment state.
        for index in range(NUM_PAYMENTS):
            invoice = antcli("carol", "addinvoice",
                             "--amt=%d" % PAYMENT_SATS)
            paid = antcli("dave", "payinvoice",
                          "--pay_req=" + invoice["payment_request"],
                          "--fee_limit=1000", "--timeout=90s",
                          "--force", "--json", timeout=300)
            note("payment %d result %s" % (index + 1, paid))
            assert paid.get("status") in ("SUCCEEDED", None), paid

        carol_chan = channel_of("carol")
        latest_updates = int(carol_chan["num_updates"])
        EVIDENCE["carol_updates_after_payments"] = latest_updates
        EVIDENCE["carol_local_after_payments"] = int(
            carol_chan["local_balance"])
        assert latest_updates > baseline_updates, carol_chan
        note("carol updates now %d, local balance %s"
             % (latest_updates, carol_chan["local_balance"]))

        # The tower must hold accepted backups before Dave goes
        # offline. Without this the proof would prove nothing.
        def backups_ready():
            stats = antcli("dave", "wtclient", "stats")
            count = int(stats.get("num_backups", 0)) if stats else 0
            note("wtclient stats %s" % stats)
            return count if count >= NUM_PAYMENTS else None

        num_backups = wait_for(backups_ready,
                               "watchtower backups accepted",
                               timeout=300, interval=5)
        EVIDENCE["backups_accepted_before_offline"] = num_backups
        note("tower accepted %d backups" % num_backups)

        dave_pre = int(antcli("dave", "walletbalance")
                       ["confirmed_balance"])
        EVIDENCE["dave_wallet_before_breach_sats"] = dave_pre
        willy_pre = int(antcli("willy", "walletbalance")
                        ["confirmed_balance"])
        EVIDENCE["willy_wallet_before_breach_sats"] = willy_pre
        assert willy_pre == 0, willy_pre

        # Dave goes offline. Carol rolls back and breaches.
        stop("dave")
        note("dave offline")
        stop("carol")
        shutil.rmtree(os.path.join(WORK, "ant_carol"))
        shutil.copytree(backup_dir, os.path.join(WORK, "ant_carol"))
        note("carol rolled back to copied state")
        start_ant("carol", [])
        wait_synced("carol")
        rolled = channel_of("carol")
        assert rolled is not None, "carol channel missing after rollback"
        rolled_updates = int(rolled["num_updates"])
        EVIDENCE["carol_updates_after_rollback"] = rolled_updates
        note("carol rolled back updates %d, latest was %d"
             % (rolled_updates, latest_updates))
        assert rolled_updates == baseline_updates, rolled
        assert rolled_updates < latest_updates

        close_out = antcli("carol", "closechannel",
                           "--chan_point=" + chan_point, "--force")
        note("carol force close output %s" % close_out)

        def breach_in_mempool():
            for txid in btc_cli("getrawmempool") or []:
                tx = btc_cli("getrawtransaction", txid, True)
                for vin in tx.get("vin", []):
                    if vin.get("txid") == funding_txid:
                        return txid
            return None

        breach_txid = wait_for(breach_in_mempool,
                               "revoked commitment in mempool")
        EVIDENCE["breach_txid"] = breach_txid
        note("revoked commitment txid %s" % breach_txid)
        btc_cli("generatetoaddress", 1, miner_addr)
        breach_height = btc_cli("getblockcount")
        EVIDENCE["breach_confirmed_height"] = breach_height
        note("breach confirmed at height %s" % breach_height)

        # Willy alone must answer with the justice transaction while
        # Dave stays offline.
        def justice_in_mempool():
            for txid in btc_cli("getrawmempool") or []:
                tx = btc_cli("getrawtransaction", txid, True)
                spends = [vin.get("txid") for vin in tx.get("vin", [])]
                if spends and all(s == breach_txid for s in spends):
                    return txid
            return None

        justice_txid = wait_for(justice_in_mempool,
                                "justice transaction in mempool",
                                timeout=300, interval=5)
        justice_tx = btc_cli("getrawtransaction", justice_txid, True)
        EVIDENCE["justice_txid"] = justice_txid
        EVIDENCE["justice_inputs"] = [
            {"txid": vin.get("txid"), "vout": vin.get("vout")}
            for vin in justice_tx.get("vin", [])]
        EVIDENCE["justice_outputs_sats"] = [
            round(float(vout["value"]) * 100000000)
            for vout in justice_tx.get("vout", [])]
        assert EVIDENCE["justice_inputs"], justice_tx
        assert all(i["txid"] == breach_txid
                   for i in EVIDENCE["justice_inputs"])
        note("justice txid %s spends breach outputs %s"
             % (justice_txid, EVIDENCE["justice_inputs"]))

        btc_cli("generatetoaddress", 1, miner_addr)
        justice_height = btc_cli("getblockcount")
        block_hash = btc_cli("getblockhash", justice_height)
        block = btc_cli("getblock", block_hash)
        assert justice_txid in block.get("tx", []), block
        EVIDENCE["justice_confirmed_height"] = justice_height
        note("justice confirmed at height %s" % justice_height)

        willy_post = int(antcli("willy", "walletbalance")
                         ["confirmed_balance"])
        EVIDENCE["willy_wallet_after_justice_sats"] = willy_post
        assert willy_post == 0, willy_post
        note("willy balance stays 0, altruist tower took no reward")

        # Dave returns last and finds the swept funds.
        stop("carol")
        start_ant("dave", ["--nolisten", "--wtclient.active"])
        wait_synced("dave")

        def dave_swept():
            balance = int(antcli("dave", "walletbalance")
                          ["confirmed_balance"])
            return balance if balance > dave_pre else None

        dave_post = wait_for(dave_swept, "dave swept wallet balance",
                             timeout=300, interval=5)
        EVIDENCE["dave_wallet_after_justice_sats"] = dave_post
        EVIDENCE["dave_wallet_gain_sats"] = dave_post - dave_pre
        note("dave wallet %d before breach, %d after justice, "
             "gain %d sats" % (dave_pre, dave_post,
                               dave_post - dave_pre))

        # Mine while Dave processes the breach and the justice sweep
        # so his channel record clears without any outside help.
        btc_cli("generatetoaddress", 6, miner_addr)

        def no_channels():
            chans = antcli("dave", "listchannels").get("channels", [])
            return True if not chans else None

        wait_for(no_channels, "dave channel closed", timeout=300,
                 interval=5)
        EVIDENCE["dave_open_channels_after"] = 0
        EVIDENCE["final_height"] = btc_cli("getblockcount")
        EVIDENCE["elapsed_seconds"] = round(time.time() - start, 1)

        with open(os.path.join(WORK, "evidence.json"), "w") as fh:
            json.dump(EVIDENCE, fh, indent=2, sort_keys=True)
        note("EVIDENCE %s" % json.dumps(EVIDENCE, sort_keys=True))
        note("ANT WATCHTOWER PASS")
        return 0
    finally:
        for key in list(procs.keys()):
            try:
                stop(key)
            except Exception as err:
                note("cleanup stop %s failed: %s" % (key, err))
        with open(os.path.join(WORK, "run.log"), "w") as fh:
            fh.write("\n".join(LOG) + "\n")


if __name__ == "__main__":
    sys.exit(main())
