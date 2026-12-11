#!/bin/bash
# Phase 2 fixes rerun: Step 26 (fresh node default regtest) and Step 27
# (Bitcoin Core wiring proof live), corrected after two test script bugs.
# Bug in Step 26 first attempt: ant was run with no backend flags at all,
# so it defaulted to btcd and failed on missing /root/.btcd/btcd.conf
# before any network was chosen. That proved nothing about the default
# network. Fix: pass the full bitcoind backend flags, omit only the
# network flag, run against a live bitcoind, and read the node log.
# Bug in Step 27 first attempt: bitcoin.conf put port and rpcport at top
# level with regtest=1, which Core 31 ignores with the error Config
# setting for -port only applied on regtest network when in [regtest]
# section. Bitcoind never started, so every CLI call failed to connect.
# Fix: put network settings under a [regtest] section header.
# Regtest only. No mainnet funds. No connection to the public network.
set -u
cd "$HOME/workspace/ant" || exit 1
R="$HOME/workspace/ant/logs/phase1_phase2_full_record"
MASTER="$R/01_master.log"
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_default2"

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
echo "Phase 2 fixes started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"

# Shared bitcoind for both fixed steps, with [regtest] section conf.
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

run_step 26 "fresh node default regtest and mainnet refused, FIXED" "$R/30_default_network_fixed.log" bash -c '
set -x
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_default2"
echo "--- bitcoind version ---"
"$BITCOIND" --version | head -3
echo "--- start bitcoind ---"
"$BITCOIND" -datadir="$WORK/core" -daemon
sleep 5
echo "--- bitcoind up check ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- binary used ---"
ls -l "$HOME/workspace/ant_build/ant_phase1"
"$HOME/workspace/ant_build/ant_phase1" --version
echo "--- run 1: full bitcoind backend flags, NO network flag, timeout 30 seconds ---"
timeout 30 "$HOME/workspace/ant_build/ant_phase1" --antdir="$WORK/ant" --bitcoin.active --bitcoin.node=bitcoind --bitcoind.rpchost=127.0.0.1:18555 --bitcoind.rpcuser=ant --bitcoind.rpcpass=antpass --bitcoind.zmqpubrawblock=tcp://127.0.0.1:29000 --bitcoind.zmqpubrawtx=tcp://127.0.0.1:29001 --rpclisten=127.0.0.1:11009 --listen=127.0.0.1:19735 --restlisten=127.0.0.1:18080 --noseedbackup > "$WORK/run1_stdout.log" 2>&1
echo "run 1 exit code: $? (124 means timeout killed it while still running, which is expected for a started node)"
echo "--- run 1 stdout ---"
cat "$WORK/run1_stdout.log"
echo "--- run 1 data dirs created ---"
find "$WORK/ant" -type d 2>/dev/null | head -20
echo "--- run 1 ant log file ---"
ls -l "$WORK/ant/logs/bitcoin/regtest/ant.log" 2>&1
echo "--- run 1 grep network lines in ant log ---"
grep -i "network" "$WORK/ant/logs/bitcoin/regtest/ant.log" 2>/dev/null | head -15
echo "--- run 1 grep regtest chain dir ---"
grep -i "regtest" "$WORK/ant/logs/bitcoin/regtest/ant.log" 2>/dev/null | head -10
echo "--- run 1 grep active chain ---"
grep -i "active chain\|chain=bitcoin\|Bitcoin.*regtest" "$WORK/ant/logs/bitcoin/regtest/ant.log" 2>/dev/null | head -10
echo "--- run 2: same flags plus --bitcoin.mainnet, must be refused ---"
timeout 30 "$HOME/workspace/ant_build/ant_phase1" --antdir="$WORK/ant2" --bitcoin.active --bitcoin.mainnet --bitcoin.node=bitcoind --bitcoind.rpchost=127.0.0.1:18555 --bitcoind.rpcuser=ant --bitcoind.rpcpass=antpass --bitcoind.zmqpubrawblock=tcp://127.0.0.1:29000 --bitcoind.zmqpubrawtx=tcp://127.0.0.1:29001 --noseedbackup > "$WORK/run2_stdout.log" 2>&1
echo "run 2 exit code: $? (non zero expected, mainnet refused)"
echo "--- run 2 stdout ---"
cat "$WORK/run2_stdout.log"
'

run_step 27 "bitcoin core wiring proof live, FIXED" "$R/31_core_wiring_fixed.log" bash -c '
set -x
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
WORK="$HOME/workspace/ant_regtest_default2"
echo "--- getblockchaininfo ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockchaininfo
echo "--- getblockcount ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getblockcount
echo "--- getzmqnotifications ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcport=18555 -rpcuser=ant -rpcpassword=antpass getzmqnotifications
echo "--- getnetworkinfo, listen address and version ---"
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

echo "Phase 2 fixes finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "PHASE2_FIXES_DONE"
