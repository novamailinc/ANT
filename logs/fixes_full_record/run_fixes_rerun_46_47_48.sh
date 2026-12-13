#!/bin/bash
# Rerun only steps 46, 47 and 48 after the /tmp full fix.
# Postgres data dir moved to ~/workspace/pgdata on the 114 GB disk.
# TMPDIR points at the workspace disk too, so test temp files, migration
# .db files and the btcd miner cert no longer fill the 512 MB /tmp tmpfs.
# Regtest only.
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
  {
    echo "STEP $num: $name | Started $(date -u '+%Y-%m-%d %H:%M:%S') | Exit code: $code | Duration seconds: $dur | Log file: $log"
  } >> "$MASTER"
  echo "STEP $num done exit $code: $name"
  return 0
}

echo "" >> "$MASTER"
echo "RERUN 46 47 48 after /tmp full fix, UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "Postgres data dir now ~/workspace/pgdata, TMPDIR now $TMPDIR" >> "$MASTER"
echo "RERUN_46_47_48_STARTED"

# 46b: migrations
run_step 46b "go test migrations rerun" "$R/46b_test_migrations.log" "$GO" test -v -count=1 ./channeldb/migration13/ ./channeldb/migration23/ ./channeldb/migration_01_to_11/ ./graph/db/migration1/ ./payments/db/migration1/

# 47b: invoices against the local Postgres server on the workspace disk
run_step 47b "go test invoices with local Postgres rerun" "$R/47b_test_invoices_postgres.log" "$GO" test -v -timeout 30m -count=1 ./invoices/

# 48b: full itest, 392 cases, with the fixed maximum_channel_size funding
run_step 48b "go test itest full run rerun" "$R/48b_test_itest_full.log" "$GO" test -tags=integration -timeout 25m -count=1 ./itest/ -run TestAetherNetworkDaemon -antexec=/home/hatch/workspace/ant/itest/ant-itest -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest

echo "RERUN 46 47 48 finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "RERUN_46_47_48_DONE"
