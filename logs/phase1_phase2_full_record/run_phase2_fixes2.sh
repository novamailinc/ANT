#!/bin/bash
# Phase 2 fixes round 2: Step 26 run 1 clean rerun and Step 27 Core wiring
# proof, corrected after a third test script bug.
# Bug in fixes round 1: bitcoind was started with -datadir only, no
# -regtest on the command line, and regtest=1 had been removed from the
# conf when settings moved under the [regtest] section. The [regtest]
# section settings were therefore ignored, bitcoind started on the
# default network, listened on no 18555 port, and every CLI call failed
# to connect. That bitcoind was stopped at once when found. No mainnet
# funds were involved, no mainnet payment was made, and no connection to
# any real peer succeeded on this host. Fix: pass -regtest on the
# bitcoind command line, verify getblockchaininfo reports chain regtest
# before any other step, and keep everything on regtest only.
# Step 26 run 1 proof from round 1 still stands on its own: the node
# logged Network Info active_chain=Bitcoin network=regtest with no
# network flag, and created data under logs/bitcoin/regtest. Round 2
# reruns run 1 against a live regtest bitcoind so the node stays up.
# Regtest only. No mainnet funds. No connection to the public network.
set -u
cd "$HOME/workspace/ant" || exit 1
R="$HOME/workspace/ant/logs/phase1_phase2_full_record"
MASTER="$R/01_master.log"
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_default3"

run_step() {
  local num="$1"; local name="$2"; local log="$3"; shift 3
  local start_ts start end dur code
  start_ts=$(date -u '+%Y-%m-%d %H:%M:%S')
  start=$(date -u +%s)
  {
    echo "=== STEP $num: $name ==="
    echo "Started UTC: $start_ts"
    echo "Command: $*"
    echo "Working dir: $(pwd)"
    echo "Log file: $log"
    echo ""
  } | tee "$log" > /dev/null
  "$@" >> "$log" 2>&1
  code=$?
  end=$(date -u +%s); dur=$((end-start))
  {
    echo ""
    echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Exit code: $code"
    echo "Duration seconds: $dur"
  } >> "$log"
  {
    echo "STEP $num: $name | Started $start_ts | Exit code: $code | Duration seconds: $dur | Log file: $log"
  } >> "$MASTER"
  return 0
}

echo "" >> "$MASTER"
echo "Phase 2 fixes round 2 started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"

rm -rf "$WORK"
mkdir -p "$WORK/core"
cat > "$WORK/core/bitcoin.conf" <<EOF
server=1
listen=1
rpcuser=ant
rpcpassword=antpass
fallbackfee=0.00001
[regtest]
port=18556
rpcport=18555
zmqpubrawblock=tcp://127.0.0.1:29000
zmqpubrawtx=tcp://127.0.0.1:29001
EOF

run_step 26 "fresh node default regtest, round 2, live regtest bitcoind" "$R/32_default_network_round2.log" bash -c '
set -x
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_default3"
echo "--- bitcoind version ---"
"$BITCOIND" --version | head -3
echo "--- start bitcoind WITH -regtest ---"
"$BITCOIND" -datadir="$WORK/core" -regtest -daemon
sleep 5
echo "--- verify chain is regtest before anything else ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockchaininfo
echo "--- getblockcount ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- run fresh node: full bitcoind backend flags, NO network flag, timeout 30 ---"
timeout 30 "$HOME/workspace/ant_build/ant_phase1" --antdir="$WORK/ant" --bitcoin.active --bitcoin.node=bitcoind --bitcoind.rpchost=127.0.0.1:18555 --bitcoind.rpcuser=ant --bitcoind.rpcpass=antpass --bitcoind.zmqpubrawblock=tcp://127.0.0.1:29000 --bitcoind.zmqpubrawtx=tcp://127.0.0.1:29001 --rpclisten=127.0.0.1:11009 --listen=127.0.0.1:19735 --restlisten=127.0.0.1:18080 --noseedbackup > "$WORK/run1_stdout.log" 2>&1
echo "run exit code: $? (124 means timeout killed it while still running, which is expected for a healthy started node)"
echo "--- run stdout ---"
cat "$WORK/run1_stdout.log"
echo "--- grep network=regtest in ant log ---"
grep -i "network=regtest" "$WORK/ant/logs/bitcoin/regtest/ant.log" 2>/dev/null
echo "--- ant log tail ---"
tail -5 "$WORK/ant/logs/bitcoin/regtest/ant.log" 2>/dev/null
'

run_step 27 "bitcoin core wiring proof live, round 2" "$R/33_core_wiring_round2.log" bash -c '
set -x
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_default3"
echo "--- getblockchaininfo ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockchaininfo
echo "--- getblockcount ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- getzmqnotifications ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getzmqnotifications
echo "--- getnetworkinfo first 20 lines ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getnetworkinfo | head -20
echo "--- getnewaddress and mine 1 block ---"
ADDR=$("$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getnewaddress)
echo "new address: $ADDR"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass generatetoaddress 1 "$ADDR"
echo "--- getblockcount after mining ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- getbalance ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getbalance
echo "--- getbestblockhash ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getbestblockhash
echo "--- stop bitcoind ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass stop
sleep 3
echo "--- bitcoind processes after stop ---"
ps aux | grep bitcoind | grep -v grep || echo "no bitcoind processes running"
echo "--- ant processes after stop ---"
ps aux | grep ant_build | grep -v grep || echo "no ant processes running"
'

echo "Phase 2 fixes round 2 finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "PHASE2_FIXES2_DONE"
