#!/bin/bash
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
export PATH="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin:$PATH"
R="$HOME/workspace/ant/logs/fixes_full_record"
GO="$HOME/workspace/ant_go/go/bin/go"
log="$R/92b_bitcoind_case162_rerun.log"
start=$(date -u +%s)
{
  echo "=== STEP 92b: bitcoind case 162 async_bidirectional_payments rerun ==="
  echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Log file: $log"
  echo ""
} > "$log"
"$GO" test -tags="integration bitcoind kvdb_sqlite kvdb_postgres" \
  -timeout 40m -count=1 -v ./itest/ \
  -run TestAetherNetworkDaemon \
  -antexec=/home/hatch/workspace/ant/itest/ant-itest \
  -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest \
  -splittranches=392 -runtranche=161 \
  -minerbackend=bitcoind >> "$log" 2>&1
code=$?
end=$(date -u +%s); dur=$((end - start))
{
  echo ""
  echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Exit code: $code"
  echo "Duration seconds: $dur"
} >> "$log"
echo "STEP 92b: bitcoind case 162 rerun | Exit code: $code | Duration seconds: $dur | Log file: $log" >> "$R/00_master.log"
echo "case162 rerun exit $code dur $dur"
