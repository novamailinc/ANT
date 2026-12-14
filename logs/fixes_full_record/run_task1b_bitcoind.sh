#!/bin/bash
# Task 1b driver. Full 392 case itest with the bitcoind chain backend and
# a bitcoind miner, split into 8 tranches of 49 cases. A passed tranche is
# recorded in the state file and never rerun. Relaunch to resume.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
export PATH="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin:$PATH"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
STATE="$R/bitcoind_tranche_state.txt"
GO="$HOME/workspace/ant_go/go/bin/go"
touch "$STATE"
echo "" >> "$MASTER"
echo "TASK1B BITCOIND TRANCHE DRIVER START UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
for i in 0 1 2 3 4 5 6 7; do
  if grep -qx "bitcoind_tranche$i PASS" "$STATE"; then
    echo "bitcoind tranche $i already PASS, skipping"
    continue
  fi
  log="$R/92_bitcoind_tranche${i}.log"
  start=$(date -u +%s)
  {
    echo "=== STEP 92: bitcoind itest tranche $i of 8 ==="
    echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Tags: integration bitcoind kvdb_sqlite kvdb_postgres"
    echo "Miner backend: bitcoind"
    echo "Log file: $log"
    echo ""
  } > "$log"
  "$GO" test -tags="integration bitcoind kvdb_sqlite kvdb_postgres" \
    -timeout 120m -count=1 -v ./itest/ \
    -run TestAetherNetworkDaemon \
    -antexec=/home/hatch/workspace/ant/itest/ant-itest \
    -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest \
    -splittranches=8 -runtranche=$i \
    -minerbackend=bitcoind >> "$log" 2>&1
  code=$?
  end=$(date -u +%s); dur=$((end - start))
  {
    echo ""
    echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Exit code: $code"
    echo "Duration seconds: $dur"
  } >> "$log"
  echo "STEP 92: bitcoind itest tranche $i of 8 | Exit code: $code | Duration seconds: $dur | Log file: $log" >> "$MASTER"
  if [ "$code" -eq 0 ]; then
    echo "bitcoind_tranche$i PASS" >> "$STATE"
    echo "bitcoind tranche $i PASS"
  else
    echo "BITCOIND TRANCHE $i FAILED exit $code, stopping driver" >> "$MASTER"
    echo "bitcoind tranche $i FAILED"
    exit 1
  fi
done
echo "ALL 8 BITCOIND TRANCHES PASS UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "ALL_BITCOIND_TRANCHES_PASS"
