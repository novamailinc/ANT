#!/bin/bash
# Step 27d: rerun only the maximum_channel_size itest subtest after the fix.
# The fix, itest/ant_max_channel_size_test.go, funds the wumbo node with
# 102 BTC instead of 11 BTC. The AETHER wumbo cap is 100 BTC, funding 100
# BTC, so 11 BTC could never fund the test channel and the wallet error
# fired before the size check. Regtest only.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
GO="$HOME/workspace/ant_go/go/bin/go"
LOG="$R/27d_test_itest_maxchansize.log"

start=$(date -u +%s)
{
  echo "=== STEP 27d: go test itest maximum_channel_size subtest only ==="
  echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Command: $GO test -tags=integration -timeout 25m -count=1 -v ./itest/ -run TestAetherNetworkDaemon/tranche00/66-of-392/btcd/maximum_channel_size -antexec=$HOME/workspace/ant/itest/ant-itest -btcdexec=$HOME/workspace/ant/itest/btcd-itest"
  echo "Working dir: $(pwd)"
  echo "Log file: $LOG"
  echo ""
} > "$LOG"
"$GO" test -tags=integration -timeout 25m -count=1 -v ./itest/ -run 'TestAetherNetworkDaemon/tranche00/66-of-392/btcd/maximum_channel_size' -antexec="$HOME/workspace/ant/itest/ant-itest" -btcdexec="$HOME/workspace/ant/itest/btcd-itest" >> "$LOG" 2>&1
code=$?
end=$(date -u +%s); dur=$((end-start))
{
  echo ""
  echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Exit code: $code"
  echo "Duration seconds: $dur"
} >> "$LOG"
echo "STEP 27d: go test itest maximum_channel_size subtest only | Started $(date -u '+%Y-%m-%d %H:%M:%S') | Exit code: $code | Duration seconds: $dur | Log file: $LOG" >> "$MASTER"
echo "STEP 27d done exit $code"
echo "ITEST27D_DONE"
