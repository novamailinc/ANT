#!/bin/bash
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
R="$HOME/workspace/ant/logs/fixes_full_record"
LOG="$R/99_final_stamped_build_verify.log"
COMMIT="5689830554b0eabf4ddc7133b647d80ebfc85e85"
start=$(date -u +%s)
{ echo "=== STEP 99: final stamped build and push verification ==="; echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo "Commit: $COMMIT"; } > "$LOG"
python3 - >> "$LOG" 2>&1 <<'PY'
import sys, urllib.request, base64
sys.path.insert(0, "/opt/muse/skills/custom-connector-setup/bin")
from dynamic_credentials import add_surrogate_to_request, read_json_response
def api(path):
    req=urllib.request.Request(f"https://api.github.com{path}", headers={"User-Agent":"NovaWorks/1.0","Accept":"application/vnd.github+json"})
    add_surrogate_to_request(req, "custom.github", allowed_hosts=["api.github.com"])
    with urllib.request.urlopen(req, timeout=60) as r:
        return read_json_response(r)
ref=api("/repos/novamailinc/ANT/git/ref/heads/main")
print("remote main head", ref["object"]["sha"])
commits=api("/repos/novamailinc/ANT/commits?per_page=3")
for c in commits:
    print("commit", c["sha"], c["commit"]["message"].split("\n")[0])
for path in ["zpay32/encode.go","reports/ANT_BOAT_SPECIFICATION.md","lntest/miner/bitcoind_miner.go"]:
    data=api(f"/repos/novamailinc/ANT/contents/{path}?ref=main")
    text=base64.b64decode(data["content"]).decode(errors="replace")
    print("readback", path, "bytes", len(text), "ant prefix present", "ant" in text)
PY
echo "verify exit code: $?" >> "$LOG"
PKG="github.com/novamailinc/ant"
"$HOME/workspace/ant_go/go/bin/go" build -trimpath -ldflags "-X $PKG/build.Commit=$COMMIT -X $PKG/build.CommitHash=$COMMIT" -o "$HOME/workspace/ant_build/ant" ./cmd/ant >> "$LOG" 2>&1
echo "ant build exit code: $?" >> "$LOG"
"$HOME/workspace/ant_go/go/bin/go" build -trimpath -ldflags "-X $PKG/build.Commit=$COMMIT -X $PKG/build.CommitHash=$COMMIT" -o "$HOME/workspace/ant_build/antcli" ./cmd/antcli >> "$LOG" 2>&1
echo "antcli build exit code: $?" >> "$LOG"
{ ls -l "$HOME/workspace/ant_build/ant" "$HOME/workspace/ant_build/antcli"; echo "ant version:"; "$HOME/workspace/ant_build/ant" --version; echo "antcli version:"; "$HOME/workspace/ant_build/antcli" --version; } >> "$LOG" 2>&1
end=$(date -u +%s); dur=$((end-start))
{ echo ""; echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"; echo "Duration seconds: $dur"; } >> "$LOG"
echo "STEP 99: final stamped build verify commit $COMMIT | Duration seconds: $dur | Log file: $LOG" >> "$R/00_master.log"
echo "done $dur"
