#!/bin/bash
# Step 27c: itest attempt 3, the correct way.
# Attempts 1 and 2 failed with fork/exec ../ant-itest: no such file or
# directory. Root cause found in itest/ant_test.go line 37: the default
# binary path ../ant-itest resolves against the test process working dir,
# which is the itest package dir, so it means the repo root, while the
# Makefile build-itest target writes the binary to itest/ant-itest.
# scripts/itest_part.sh passes -lndexec, but no such flag exists in the
# code, the flag is -antexec, itest/ant_test.go line 90, and -btcdexec,
# lntest/node/config.go line 48. So run go test directly with absolute
# -antexec and -btcdexec paths. Regtest only.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
GO="$HOME/workspace/ant_go/go/bin/go"
LOG="$R/27c_test_itest.log"

start=$(date -u +%s)
{
  echo "=== STEP 27c: go test itest bounded attempt 3 with antexec btcdexec ==="
  echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Command: $GO test -tags=integration -timeout 25m -count=1 ./itest/ -run TestAetherNetworkDaemon -antexec=$HOME/workspace/ant/itest/ant-itest -btcdexec=$HOME/workspace/ant/itest/btcd-itest"
  echo "Working dir: $(pwd)"
  echo "Log file: $LOG"
  echo ""
} > "$LOG"
"$GO" test -tags=integration -timeout 25m -count=1 ./itest/ -run TestAetherNetworkDaemon -antexec="$HOME/workspace/ant/itest/ant-itest" -btcdexec="$HOME/workspace/ant/itest/btcd-itest" >> "$LOG" 2>&1
code=$?
end=$(date -u +%s); dur=$((end-start))
{
  echo ""
  echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Exit code: $code"
  echo "Duration seconds: $dur"
} >> "$LOG"
echo "STEP 27c: go test itest bounded attempt 3 with antexec btcdexec | Started $(date -u '+%Y-%m-%d %H:%M:%S') | Exit code: $code | Duration seconds: $dur | Log file: $LOG" >> "$MASTER"
echo "STEP 27c done exit $code"
echo "ITEST27C_DONE"
