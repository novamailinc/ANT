#!/bin/bash
# Fix every failed test: final verification run.
# Steps 40 to 48 are go vet, go build, and the package tests, including
# invoices against the local Postgres server and the full 392 case itest.
# Steps 49 to 54 are the Phase 2 regtest proofs, same commands as steps 29
# to 34 in the earlier driver. Same run_step helper and same master log.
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
echo "FIX EVERY FAILED TEST verification run, UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "Postgres fixture override in use: ANT_TEST_POSTGRES_DSN points at the local Postgres 16 server" >> "$MASTER"
echo "VERIFY_STARTED"

export ANT_TEST_POSTGRES_DSN="postgres://test:test@127.0.0.1:5432/test?sslmode=disable"

# 40: go vet the whole tree
run_step 40 "go vet all after fixes" "$R/40_vet_all.log" "$GO" vet ./...

# 41: go build the whole tree
run_step 41 "go build all after fixes" "$R/41_build_all.log" "$GO" build ./...

# 42: original 9 packages
run_step 42 "go test original packages" "$R/42_test_original_packages.log" "$GO" test -v -count=1 ./aether/ ./lnrpc/ ./lnwallet/ ./funding/ ./boat12/ ./brontide/ ./netann/ ./channeldb/ ./zpay32/

# 43: widened fast packages
run_step 43 "go test widened fast packages" "$R/43_test_widened_fast.log" "$GO" test -v -count=1 ./lnwire/ ./macaroons/ ./peer/ ./discovery/

# 44: htlcswitch with dev tags
run_step 44 "go test htlcswitch dev tags" "$R/44_test_htlcswitch_dev.log" "$GO" test -tags=dev -timeout 30m -count=1 ./htlcswitch/

# 45: kvdb module
run_step 45 "go test kvdb module" "$R/45_test_kvdb_module.log" bash -c 'cd "$HOME/workspace/ant/kvdb" && "$HOME/workspace/ant_go/go/bin/go" test -v -count=1 ./...'

# 46: migrations
run_step 46 "go test migrations" "$R/46_test_migrations.log" "$GO" test -v -count=1 ./channeldb/migration13/ ./channeldb/migration23/ ./channeldb/migration_01_to_11/ ./graph/db/migration1/ ./payments/db/migration1/

# 47: invoices against the local Postgres server (env override)
run_step 47 "go test invoices with local Postgres" "$R/47_test_invoices_postgres.log" "$GO" test -v -timeout 30m -count=1 ./invoices/

# 48: full itest, 392 cases, with the fixed maximum_channel_size funding
run_step 48 "go test itest full run" "$R/48_test_itest_full.log" "$GO" test -tags=integration -timeout 25m -count=1 ./itest/ -run TestAetherNetworkDaemon -antexec=/home/hatch/workspace/ant/itest/ant-itest -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest

run_step 49 "combined regtest two operators" "$R/49_regtest_combined.log" python3 anttest/run_ant_regtest.py

# 50: three operator regtest
run_step 50 "three operator regtest" "$R/50_regtest_three_operator.log" python3 anttest/run_ant_three_operator.py

# 51: overcap, 101 BTC channel must be refused
run_step 51 "overcap 101 BTC refused" "$R/51_regtest_overcap.log" python3 anttest/run_ant_overcap.py

# 52: fresh node default regtest and mainnet refused, with the stamped binary
run_step 52 "fresh node default regtest and mainnet refused" "$R/52_default_network.log" bash -c '
set -x
WORK="$HOME/workspace/ant_regtest_default_fixes"
rm -rf "$WORK"
mkdir -p "$WORK"
echo "--- binary used ---"
ls -l "$HOME/workspace/ant_build/ant"
"$HOME/workspace/ant_build/ant" --version
echo "--- run 1: no network flag, timeout 25 seconds ---"
timeout 25 "$HOME/workspace/ant_build/ant" --antdir="$WORK/ant" > "$WORK/run1_stdout.log" 2>&1
echo "run 1 exit code: $? (124 means timeout killed it while still running, which is expected for a started node)"
echo "--- run 1 stdout ---"
cat "$WORK/run1_stdout.log"
echo "--- run 1 grep bbolt restored log message ---"
grep -r -i "Opening bbolt database" "$WORK" 2>/dev/null | head -5
echo "--- run 1 grep regtest in logs ---"
grep -r -i "network=regtest" "$WORK" 2>/dev/null | head -5
echo "--- run 2: --bitcoin.mainnet, must be refused ---"
timeout 25 "$HOME/workspace/ant_build/ant" --antdir="$WORK/ant2" --bitcoin.mainnet > "$WORK/run2_stdout.log" 2>&1
echo "run 2 exit code: $? (non zero expected, mainnet refused)"
echo "--- run 2 stdout ---"
cat "$WORK/run2_stdout.log"
'

# 53: live negative handshake test
run_step 53 "live negative handshake" "$R/53_live_negative_handshake.log" bash -c '
set -x
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
ANT="$HOME/workspace/ant_build/ant"
ANTCLI="$HOME/workspace/ant_build/antcli"
GUARD="$HOME/workspace/ant/scripts/regtest_guard.sh"
WORK="$HOME/workspace/ant_regtest_neghs"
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
rpcport=18559
port=18560
zmqpubrawblock=tcp://127.0.0.1:29002
zmqpubrawtx=tcp://127.0.0.1:29003
fallbackfee=0.00001
EOF
echo "--- start bitcoind regtest ---"
"$BITCOIND" -datadir="$WORK/core" -daemon
sleep 6
"$GUARD" "$BITCOIN_CLI" "$WORK/core" ant antpass
ADDR=$("$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcuser=ant -rpcpassword=antpass getnewaddress)
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcuser=ant -rpcpassword=antpass generatetoaddress 101 "$ADDR"
echo "--- start ANT node ---"
"$ANT" --antdir="$WORK/ant" --bitcoin.active --bitcoin.regtest --bitcoin.node=bitcoind --bitcoind.rpchost=127.0.0.1:18559 --bitcoind.rpcuser=ant --bitcoind.rpcpass=antpass --bitcoind.zmqpubrawblock=tcp://127.0.0.1:29002 --bitcoind.zmqpubrawtx=tcp://127.0.0.1:29003 --rpclisten=127.0.0.1:11009 --listen=127.0.0.1:19735 --restlisten=127.0.0.1:18080 --debuglevel=debug --noseedbackup > "$WORK/ant_stdout.log" 2>&1 &
ANT_PID=$!
echo "ANT pid $ANT_PID"
sleep 25
echo "--- ANT getinfo ---"
"$ANTCLI" --antdir="$WORK/ant" --network=regtest --rpcserver=127.0.0.1:11009 getinfo
echo "--- listchannels before, must be empty ---"
"$ANTCLI" --antdir="$WORK/ant" --network=regtest --rpcserver=127.0.0.1:11009 listchannels
echo "--- live negative handshake test, old Lightning prologue ---"
cd "$HOME/workspace/ant"
ANT_LIVE_PEER_ADDR=127.0.0.1:19735 "$HOME/workspace/ant_go/go/bin/go" test -tags=live -v -count=1 ./brontide/ -run TestNegativeHandshakeLive
echo "live test exit code: $?"
echo "--- ANT log handshake failure lines ---"
grep -i -n "handshake\|brontide\|unable to\|failed" "$WORK/ant/logs/ant.log" 2>/dev/null | tail -15
grep -i -n "handshake" "$WORK/ant_stdout.log" 2>/dev/null | tail -10
echo "--- listchannels after, must still be empty, no channel opened ---"
"$ANTCLI" --antdir="$WORK/ant" --network=regtest --rpcserver=127.0.0.1:11009 listchannels
echo "--- stop ANT ---"
kill $ANT_PID
sleep 3
kill -9 $ANT_PID 2>/dev/null || true
echo "--- stop bitcoind ---"
"$BITCOIN_CLI" -datadir="$WORK/core" -regtest -rpcuser=ant -rpcpassword=antpass stop
sleep 4
ps aux | grep -E "bitcoind|ant_build/ant" | grep -v grep || echo "no bitcoind or ant processes running"
'

# 54: core wiring proof with guard
run_step 54 "bitcoin core wiring proof with guard" "$R/54_core_wiring.log" bash -c '
set -x
BITCOIND="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoind"
BITCOIN_CLI="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin/bitcoin-cli"
GUARD="$HOME/workspace/ant/scripts/regtest_guard.sh"
WORK="$HOME/workspace/ant_regtest_corewire_fixes"
rm -rf "$WORK"
mkdir -p "$WORK"
cat > "$WORK/bitcoin.conf" <<EOF
regtest=1
server=1
listen=1
discover=0
dnsseed=0
rpcuser=ant
rpcpassword=antpass
rpcport=18561
port=18562
zmqpubrawblock=tcp://127.0.0.1:29004
zmqpubrawtx=tcp://127.0.0.1:29005
fallbackfee=0.00001
EOF
"$BITCOIND" --version | head -3
"$BITCOIND" -datadir="$WORK" -daemon
sleep 5
"$GUARD" "$BITCOIN_CLI" "$WORK" ant antpass
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getblockchaininfo
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getzmqnotifications
ADDR=$("$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getnewaddress)
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass generatetoaddress 1 "$ADDR"
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getblockcount
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass getbalance
"$BITCOIN_CLI" -datadir="$WORK" -regtest -rpcuser=ant -rpcpassword=antpass stop
sleep 3
ps aux | grep bitcoind | grep -v grep || echo "no bitcoind processes running"
'


echo "FIX EVERY FAILED TEST verification finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "VERIFY_DONE"
