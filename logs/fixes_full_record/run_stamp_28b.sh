#!/bin/bash
# Step 28b: rebuild ant and antcli stamped with the push B commit hash
# 9fc910b182d7fdea265552fa8f6a2e5edf1ac0a6 and prove --version shows it.
# Regtest only, no node is started here.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
LOG="$R/28b_build_stamped_binaries_pushB.log"
COMMIT_HASH="9fc910b182d7fdea265552fa8f6a2e5edf1ac0a6"

start=$(date -u +%s)
{
  echo "=== STEP 28b: build stamped ant antcli from push B commit ==="
  echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Commit hash: $COMMIT_HASH"
  echo "Working dir: $(pwd)"
  echo "Log file: $LOG"
  echo ""
} > "$LOG"
{
  set -x
  PKG="github.com/novamailinc/ant"
  COMMIT="$COMMIT_HASH"
  "$HOME/workspace/ant_go/go/bin/go" build -trimpath -ldflags "-X $PKG/build.Commit=$COMMIT -X $PKG/build.CommitHash=$COMMIT" -o "$HOME/workspace/ant_build/ant" ./cmd/ant
  echo "ant build exit: $?"
  "$HOME/workspace/ant_go/go/bin/go" build -trimpath -ldflags "-X $PKG/build.Commit=$COMMIT -X $PKG/build.CommitHash=$COMMIT" -o "$HOME/workspace/ant_build/antcli" ./cmd/antcli
  echo "antcli build exit: $?"
  ls -l "$HOME/workspace/ant_build/ant" "$HOME/workspace/ant_build/antcli"
  echo "--- ant --version ---"
  "$HOME/workspace/ant_build/ant" --version
  echo "--- antcli --version ---"
  "$HOME/workspace/ant_build/antcli" --version
} >> "$LOG" 2>&1
code=$?
end=$(date -u +%s); dur=$((end-start))
{
  echo ""
  echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
  echo "Exit code: $code"
  echo "Duration seconds: $dur"
} >> "$LOG"
echo "STEP 28b: build stamped ant antcli from push B commit | Started $(date -u '+%Y-%m-%d %H:%M:%S') | Exit code: $code | Duration seconds: $dur | Log file: $LOG" >> "$MASTER"
echo "STEP 28b done exit $code"
echo "STAMP28B_DONE"
