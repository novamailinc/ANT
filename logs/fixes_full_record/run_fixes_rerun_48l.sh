#!/bin/bash
# Rerun the full itest after the wumbo_channels fix.
# Step 48c ran all 392 cases with only wumbo_channels failing, because
# AETHER turns wumbo on by default and the opt out flag could not be set
# to false. The parser now accepts explicit boolean values and the test
# mini node opts out. Single subtest pass is logged in 56c. This full
# run is the proof. TMPDIR stays on the workspace disk. Regtest only.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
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
echo "RERUN 48l full itest after wumbo fix, UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "RERUN_48L_STARTED"

run_step 48l "go test itest full run rerun after wumbo fix" "$R/48l_test_itest_full.log" "$GO" test -tags=integration -timeout 180m -count=1 ./itest/ -run TestAetherNetworkDaemon -antexec=/home/hatch/workspace/ant/itest/ant-itest -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest

echo "RERUN 48l finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "RERUN_48L_DONE"
