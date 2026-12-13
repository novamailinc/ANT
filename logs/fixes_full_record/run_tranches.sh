#!/bin/bash
# Tranche driver. Splits the 392 case itest into 8 tranches of 49 cases.
# A tranche that passes is recorded in the state file and never rerun.
# A reboot loses at most one tranche. Relaunch this script to resume.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
STATE="$R/tranche_state.txt"
GO="$HOME/workspace/ant_go/go/bin/go"
touch "$STATE"
echo "" >> "$MASTER"
echo "TRANCHE DRIVER START UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
for i in 0 1 2 3 4 5 6 7; do
  if grep -qx "tranche$i PASS" "$STATE"; then
    echo "tranche $i already PASS, skipping"
    continue
  fi
  step=$((55 + i))
  log="$R/${step}_itest_tranche${i}.log"
  start=$(date -u +%s)
  {
    echo "=== STEP $step: itest tranche $i of 8 ==="
    echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Log file: $log"
    echo ""
  } > "$log"
  "$GO" test -tags=integration -timeout 90m -count=1 -v ./itest/ \
    -run TestAetherNetworkDaemon \
    -antexec=/home/hatch/workspace/ant/itest/ant-itest \
    -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest \
    -splittranches=8 -runtranche=$i >> "$log" 2>&1
  code=$?
  end=$(date -u +%s); dur=$((end-start))
  {
    echo ""
    echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Exit code: $code"
    echo "Duration seconds: $dur"
  } >> "$log"
  echo "STEP $step: itest tranche $i of 8 | Exit code: $code | Duration seconds: $dur | Log file: $log" >> "$MASTER"
  if [ "$code" -eq 0 ]; then
    echo "tranche$i PASS" >> "$STATE"
  else
    echo "TRANCHE $i FAILED exit $code, stopping driver" >> "$MASTER"
    echo "tranche $i FAILED"
    exit 1
  fi
done
echo "ALL 8 TRANCHES PASS UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "ALL_TRANCHES_PASS"
