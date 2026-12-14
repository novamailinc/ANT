#!/bin/bash
set -u
R="$HOME/workspace/ant/logs/fixes_full_record"
GO="$HOME/workspace/ant_go/go/bin/go"
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
cd "$HOME/workspace/ant" || exit 1
log="$R/96_task4_ant_hrp_tests.log"
start=$(date -u +%s)
{ echo "=== STEP 96: task 4 ant HRP affected package tests ==="; echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; } > "$log"
python3 scripts/independent_vectors.py >> "$log" 2>&1
echo "independent_vectors exit code: $?" >> "$log"
for pkg in ./zpay32/ ./lnrpc/invoicesrpc/ ./lnrpc/routerrpc/ ./invoices/; do
  echo "" >> "$log"; echo "Package $pkg" >> "$log"
  pstart=$(date -u +%s)
  "$GO" test -tags="kvdb_sqlite kvdb_postgres" -count=1 -timeout 30m "$pkg" >> "$log" 2>&1
  pcode=$?; pend=$(date -u +%s)
  echo "Package $pkg exit code: $pcode duration seconds: $((pend-pstart))" >> "$log"
done
end=$(date -u +%s); dur=$((end-start))
{ echo ""; echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo "Duration seconds: $dur"; } >> "$log"
echo "STEP 96: task 4 ant HRP tests | Duration seconds: $dur | Log file: $log" >> "$R/00_master.log"
echo "done $dur"
