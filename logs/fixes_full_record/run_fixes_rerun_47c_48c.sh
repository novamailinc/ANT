#!/bin/bash
# Rerun steps 47 and 48 after the host reboot that killed 48b.
# 47b proved three of the six invoice tests PASS on real Postgres, then the
# 30m go test timeout killed the run mid TestInvoiceRegistry. Rerun 47c with
# a 90m timeout, a runner parameter only, no test changed.
# 48b was killed by the host reboot at about 00:52 UTC. Rerun 48c with a 40m
# timeout, because the known full itest run takes about 1540s, more than 25m.
# TMPDIR stays on the workspace disk. Regtest only.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
export ANT_TEST_POSTGRES_DSN="postgres://test:test@127.0.0.1:5432/test?sslmode=disable"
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
  echo "STEP $num: $name | Exit code: $code | Duration seconds: $dur | Log file: $log" >> "$MASTER"
  echo "STEP $num done exit $code: $name"
  return 0
}

echo "" >> "$MASTER"
echo "RERUN 47c 48c after host reboot, UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "Postgres recovered from the unclean shutdown, data dir ~/workspace/pgdata" >> "$MASTER"
echo "RERUN_47C_48C_STARTED"

run_step 47c "go test invoices with local Postgres rerun 90m timeout" "$R/47c_test_invoices_postgres.log" "$GO" test -v -timeout 90m -count=1 ./invoices/

run_step 48c "go test itest full run rerun 40m timeout" "$R/48c_test_itest_full.log" "$GO" test -tags=integration -timeout 40m -count=1 ./itest/ -run TestAetherNetworkDaemon -antexec=/home/hatch/workspace/ant/itest/ant-itest -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest

echo "RERUN 47c 48c finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "RERUN_47C_48C_DONE"
