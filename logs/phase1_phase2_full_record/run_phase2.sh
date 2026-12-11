#!/bin/bash
# Phase 2 runner for ANT. Live regtest testing with a full record.
# Every step writes its full stdout and stderr verbatim to its own log file
# under logs/phase1_phase2_full_record, and one line per step is appended
# to 01_master.log with timestamp, exit code, duration, and log file path.
# Regtest only. No mainnet funds. No connection to the public network.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh"
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
R="$HOME/workspace/ant/logs/phase1_phase2_full_record"
MASTER="$R/01_master.log"

run_step() {
  local num="$1"; local name="$2"; local log="$3"; shift 3
  local start end dur code
  start=$(date -u +%s)
  {
    echo "=== STEP $num: $name ==="
    echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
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
    echo "STEP $num: $name | Started $(date -u '+%Y-%m-%d %H:%M:%S') | Exit code: $code | Duration seconds: $dur | Log file: $log"
  } >> "$MASTER"
  return 0
}

echo "" >> "$MASTER"
echo "Phase 2 started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"

# Step 23: combined regtest, two operators, 20 BTC channel, 5 BTC payment
run_step 23 "combined regtest two operators" "$R/24_regtest_combined.log" python3 anttest/run_ant_regtest.py

# Step 24: three operator regtest
run_step 24 "three operator regtest" "$R/25_regtest_three_operator.log" python3 anttest/run_ant_three_operator.py

# Step 25: overcap, 101 BTC channel must be refused
run_step 25 "overcap 101 BTC refused" "$R/26_regtest_overcap.log" python3 anttest/run_ant_overcap.py

# Step 26: fresh node, no network flag must default to regtest, mainnet refused
run_step 26 "fresh node default regtest and mainnet refused" "$R/27_default_network.log" bash -c '
set -x
WORK="$HOME/workspace/ant_regtest_default"
rm -rf "$WORK"
mkdir -p "$WORK"
echo "--- binary used ---"
ls -l "$HOME/workspace/ant_build/ant_phase1"
"$HOME/workspace/ant_build/ant_phase1" --version
echo "--- run 1: no network flag, timeout 25 seconds ---"
timeout 25 "$HOME/workspace/ant_build/ant_phase1" --antdir="$WORK/ant" > "$WORK/run1_stdout.log" 2>&1
echo "run 1 exit code: $? (124 means timeout killed it while still running, which is expected for a started node)"
echo "--- run 1 stdout ---"
cat "$WORK/run1_stdout.log"
echo "--- run 1 data dirs created ---"
find "$WORK" -type d | head -20
echo "--- run 1 log files ---"
find "$WORK" -name "*.log" | head -10
echo "--- run 1 grep network regtest in logs ---"
grep -r -i "network=regtest\|active_chain=Bitcoin" "$WORK" 2>/dev/null | head -10
grep -r -i "regtest" "$WORK/ant/logs" 2>/dev/null | head -10
echo "--- run 2: --bitcoin.mainnet, must be refused ---"
timeout 25 "$HOME/workspace/ant_build/ant_phase1" --antdir="$WORK/ant2" --bitcoin.mainnet > "$WORK/run2_stdout.log" 2>&1
echo "run 2 exit code: $? (non zero expected, mainnet refused)"
echo "--- run 2 stdout ---"
cat "$WORK/run2_stdout.log"
echo "--- run 2 grep mainnet refused ---"
grep -r -i "mainnet is refused\|mainnet" "$WORK/run2_stdout.log" 2>/dev/null | head -10
'

# Step 27: Bitcoin Core wiring proof live, standalone bitcoind regtest
run_step 27 "bitcoin core wiring proof live" "$R/28_core_wiring.log" bash -c '
set -x
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_corewire"
rm -rf "$WORK"
mkdir -p "$WORK"
cat > "$WORK/bitcoin.conf" <<EOF
regtest=1
server=1
listen=1
rpcuser=ant
rpcpassword=antpass
rpcport=18555
port=18556
zmqpubrawblock=tcp://127.0.0.1:29000
zmqpubrawtx=tcp://127.0.0.1:29001
fallbackfee=0.00001
EOF
echo "--- bitcoind version ---"
"$BITCOIND" --version | head -3
echo "--- start bitcoind ---"
"$BITCOIND" -datadir="$WORK" -daemon
sleep 5
echo "--- getblockchaininfo ---"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getblockchaininfo
echo "--- getblockcount ---"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- getzmqnotifications ---"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getzmqnotifications
echo "--- getnewaddress and mine 1 block ---"
ADDR=$("$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getnewaddress)
echo "new address: $ADDR"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass generatetoaddress 1 "$ADDR"
echo "--- getblockcount after mining ---"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- getbalance ---"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getbalance
echo "--- stop bitcoind ---"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass stop
sleep 3
echo "--- bitcoind processes after stop ---"
ps aux | grep bitcoind | grep -v grep || echo "no bitcoind processes running"
'

echo "Phase 2 runner finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "PHASE2_RUNNER_DONE"
