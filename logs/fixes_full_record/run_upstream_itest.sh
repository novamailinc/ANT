#!/bin/bash
set -u
R="$HOME/workspace/ant/logs/fixes_full_record"
GO="$HOME/workspace/ant_go/go/bin/go"
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR" "$HOME/workspace/ant_build"
export PATH="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin:$PATH"
cd "$HOME/workspace/aether/foundations/lnd" || exit 1
log="$R/94_upstream_itest_control.log"
start=$(date -u +%s)
{ echo "=== STEP 94: upstream LND itest control cases, original waits ==="; echo "Head: $(git rev-parse HEAD)"; echo "Waits file:"; grep -E "Timeout.*=" lntest/wait/timeouts.go; echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo ""; echo "Building upstream lnd itest binary outside the tree"; } > "$log"
CGO_ENABLED=0 "$GO" build -tags="dev autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc kvdb_sqlite kvdb_postgres" -o "$HOME/workspace/ant_build/upstream_lnd_itest" ./cmd/lnd >> "$log" 2>&1
code=$?
echo "Build exit code: $code" >> "$log"
if [ "$code" -ne 0 ]; then echo "STEP 94: upstream itest control build failed | Exit code: $code | Log file: $log" >> "$R/00_master.log"; exit "$code"; fi
for case_name in data_loss_protection async_bidirectional_payments; do
  echo "" >> "$log"
  echo "Running upstream case $case_name with bitcoind miner" >> "$log"
  cstart=$(date -u +%s)
  "$GO" test -tags="dev autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc integration bitcoind kvdb_sqlite kvdb_postgres" -timeout 60m -count=1 -v ./itest/ -run "TestLightningNetworkDaemon/.*/$case_name" -lndexec="$HOME/workspace/ant_build/upstream_lnd_itest" -minerbackend=bitcoind >> "$log" 2>&1
  ccode=$?; cend=$(date -u +%s)
  echo "Case $case_name exit code: $ccode duration seconds: $((cend-cstart))" >> "$log"
done
end=$(date -u +%s); dur=$((end-start))
{ echo ""; echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo "Duration seconds: $dur"; echo "Tree status after:"; git status --porcelain; } >> "$log"
echo "STEP 94: upstream itest control | Duration seconds: $dur | Log file: $log" >> "$R/00_master.log"
echo "upstream itest control done dur $dur"
