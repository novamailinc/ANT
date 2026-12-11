#!/bin/bash
# Follow up driver after the resumed Phase 1 and Phase 2 rerun.
# 30b: rerun three operator regtest, attempt 1 failed on a startup timing
# race, C never saw the funding confirmation. 32b: proper fresh node on
# regtest with the bitcoind backend, greps the bbolt restore line.
# 27a: build the itest binaries the harness needs. 27b: bounded itest run.
# Regtest only.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
GO="$HOME/workspace/ant_go/go/bin/go"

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
  } > "$log"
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
  echo "STEP $num done exit $code: $name"
  return 0
}

echo "" >> "$MASTER"
echo "FOLLOW UP after resumed rerun, UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"

# 30b: three operator rerun, attempt 2
run_step 30b "three operator regtest rerun attempt 2" "$R/30b_regtest_three_operator_rerun.log" python3 anttest/run_ant_three_operator.py

# 32b: fresh node on regtest with bitcoind backend, bbolt line proof
run_step 32b "fresh node regtest bbolt proof" "$R/32b_fresh_node_bbolt.log" bash -c '
set -x
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
ANT="$HOME/workspace/ant_build/ant"
ANTCLI="$HOME/workspace/ant_build/antcli"
GUARD="$HOME/workspace/ant/scripts/regtest_guard.sh"
WORK="$HOME/workspace/ant_regtest_fresh_fixes"
rm -rf "$WORK"
mkdir -p "$WORK/core" "$WORK/ant"
cat > "$WORK/core/bitcoin.conf" <<EOF
regtest=1
server=1
listen=1
discover=0
dnsseed=0
rpcuser=ant
rpcpassword=antpass
[regtest]
rpcport=18563
port=18564
zmqpubrawblock=tcp://127.0.0.1:29006
zmqpubrawtx=tcp://127.0.0.1:29007
fallbackfee=0.00001
EOF
"$BITCOIND" -datadir="$WORK/core" -daemon
sleep 6
"$GUARD" "$BITCOIN_CLI" "$WORK/core" ant antpass
ADDR=$("$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcuser=ant -rpcpassword=antpass getnewaddress)
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcuser=ant -rpcpassword=antpass generatetoaddress 101 "$ADDR"
"$ANT" --antdir="$WORK/ant" --bitcoin.active --bitcoin.regtest --bitcoin.node=bitcoind --bitcoind.rpchost=127.0.0.1:18563 --bitcoind.rpcuser=ant --bitcoind.rpcpass=antpass --bitcoind.zmqpubrawblock=tcp://127.0.0.1:29006 --bitcoind.zmqpubrawtx=tcp://127.0.0.1:29007 --rpclisten=127.0.0.1:11009 --listen=127.0.0.1:19735 --restlisten=127.0.0.1:18080 --debuglevel=debug --noseedbackup > "$WORK/ant_stdout.log" 2>&1 &
ANT_PID=$!
echo "ANT pid $ANT_PID"
sleep 25
"$ANTCLI" --antdir="$WORK/ant" --network=regtest --rpcserver=127.0.0.1:11009 getinfo
echo "--- bbolt restored log message in the fresh node log ---"
grep -i "Opening bbolt database" "$WORK/ant/logs/bitcoin/regtest/ant.log"
echo "--- network regtest line ---"
grep -i "network=regtest" "$WORK/ant/logs/bitcoin/regtest/ant.log"
echo "--- stop ---"
kill $ANT_PID
sleep 3
kill -9 $ANT_PID 2>/dev/null || true
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcuser=ant -rpcpassword=antpass stop
sleep 4
ps aux | grep -E "bitcoind|ant_build/ant" | grep -v grep || echo "no bitcoind or ant processes running"
'

# 27a: build itest binaries per Makefile build-itest
run_step 27a "build itest binaries ant-itest btcd-itest" "$R/27a_build_itest_binaries.log" bash -c '
set -x
cd "$HOME/workspace/ant"
export CGO_ENABLED=0
TAGS="dev autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc integration btcd"
"$HOME/workspace/ant_go/go/bin/go" build -tags="$TAGS" -o itest/btcd-itest github.com/btcsuite/btcd
echo "btcd-itest build exit: $?"
"$HOME/workspace/ant_go/go/bin/go" build -tags="$TAGS" -o itest/ant-itest github.com/novamailinc/ant/cmd/ant
echo "ant-itest build exit: $?"
ls -l itest/ant-itest itest/btcd-itest
'

# 27b: bounded itest run with the binaries present
run_step 27b "go test itest bounded attempt 2 with binaries" "$R/27b_test_itest.log" "$GO" test -tags=integration -timeout 25m -count=1 ./itest/ -run TestAetherNetworkDaemon

echo "Follow up driver finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "FOLLOWUP_DONE"
