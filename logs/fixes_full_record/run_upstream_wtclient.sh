#!/bin/bash
set -u
R="$HOME/workspace/ant/logs/fixes_full_record"
GO="$HOME/workspace/ant_go/go/bin/go"
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
cd "$HOME/workspace/aether/foundations/lnd" || exit 1
log="$R/93_upstream_wtclient.log"
start=$(date -u +%s)
{ echo "=== STEP 93: upstream LND wtclient control, original waits ==="; echo "Head: $(git rev-parse HEAD)"; echo "waitTime line:"; grep -n "waitTime =" watchtower/wtclient/client_test.go; echo "Command: go test -count=1 -timeout 30m -v ./watchtower/wtclient/"; echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo ""; } > "$log"
"$GO" test -count=1 -timeout 30m -v ./watchtower/wtclient/ >> "$log" 2>&1
code=$?; end=$(date -u +%s); dur=$((end-start))
{ echo ""; echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo "Exit code: $code"; echo "Duration seconds: $dur"; } >> "$log"
echo "STEP 93: upstream wtclient control | Exit code: $code | Duration seconds: $dur | Log file: $log" >> "$R/00_master.log"
echo "upstream wtclient exit $code dur $dur"
