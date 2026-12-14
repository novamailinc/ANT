#!/bin/bash
set -u
R="$HOME/workspace/ant/logs/fixes_full_record"
GO="$HOME/workspace/ant_go/go/bin/go"
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
cd "$HOME/workspace/aether/foundations/lnd" || exit 1
log="$R/94d_upstream_itest_control_btcd.log"
start=$(date -u +%s)
{ echo "=== STEP 94d: upstream LND itest control with btcd miner, original waits ==="; echo "Reason: bitcoind miner setup timed out upstream in step 94 and 94b, same root cause ANT fixed by batching. Btcd miner isolates the wait question."; echo "Head: $(git rev-parse HEAD)"; echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; } > "$log"
for case_name in data_loss_protection async_bidirectional_payments; do
  echo "" >> "$log"; echo "Running upstream case $case_name with btcd miner" >> "$log"
  cstart=$(date -u +%s)
  "$GO" test -tags="dev autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc integration kvdb_sqlite kvdb_postgres" -timeout 60m -count=1 -v ./itest/ -run "TestLightningNetworkDaemon/.*/.*/.*/$case_name" -lndexec="$HOME/workspace/ant_build/upstream_lnd_itest" -btcdexec="$HOME/workspace/ant/itest/btcd-itest" >> "$log" 2>&1
  ccode=$?; cend=$(date -u +%s)
  echo "Case $case_name exit code: $ccode duration seconds: $((cend-cstart))" >> "$log"
done
end=$(date -u +%s); dur=$((end-start))
{ echo ""; echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo "Duration seconds: $dur"; echo "Tree status after:"; git status --porcelain; } >> "$log"
echo "STEP 94d: upstream itest control btcd | Duration seconds: $dur | Log file: $log" >> "$R/00_master.log"
echo "done $dur"
