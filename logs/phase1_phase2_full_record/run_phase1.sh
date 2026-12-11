#!/bin/bash
# Phase 1 runner for ANT. Static and unit testing with a full record.
# Every step writes its full stdout and stderr verbatim to its own log file
# under logs/phase1_phase2_full_record, and one line per step is appended
# to 01_master.log with timestamp, exit code, duration, and log file path.
# No step output is truncated or summarised away.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh"
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export CGO_ENABLED=1
R="$HOME/workspace/ant/logs/phase1_phase2_full_record"
MASTER="$R/01_master.log"
mkdir -p "$R"
mkdir -p "$HOME/workspace/ant_build"

run_step() {
  local num="$1"; local name="$2"; local log="$3"; shift 3
  local start end dur code
  start=$(date -u +%s)
  {
    echo "=== STEP $num: $name ==="
    echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Command: $*"
    echo "Working dir: $(pwd)"
    echo "Log file: $log"
    echo ""
  } | tee "$log" > /dev/null
  "$@" >> "$log" 2>&1
  code=$?
  end=$(date -u +%s); dur=$((end-start))
  {
    echo ""
    echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Exit code: $code"
    echo "Duration seconds: $dur"
  } >> "$log"
  {
    echo "STEP $num: $name | Started $(date -u '+%Y-%m-%d %H:%M:%S') | Exit code: $code | Duration seconds: $dur | Log file: $log"
  } >> "$MASTER"
  return 0
}

echo "Phase 1 master log. Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" > "$MASTER"
echo "Tree: ~/workspace/ant" >> "$MASTER"
echo "GitHub repo: https://github.com/novamailinc/ANT branch main" >> "$MASTER"
echo "" >> "$MASTER"

# Step 01: tree identity
run_step 01 "tree identity" "$R/02_tree_identity.log" bash -c '
date -u "+%Y-%m-%d %H:%M:%S UTC"
echo "GitHub head, live list_commits:"
python3 "$HOME/workspace/ant/logs/phase1_phase2_full_record/github_head.py"
echo "Local file count:"; find . -type f | wc -l
echo "Local size:"; du -sh .
echo "Go version:"; go version
echo "Go binary path:"; which go
echo "Protoc version:"; "$HOME/workspace/ant_tools/protoc-31.1/bin/protoc" --version
echo "BOAT files:"; ls -l reports/ANT_BOAT_SPECIFICATION.md reports/ANT_BOAT_INVENTORY.md reports/ANT_BOAT_RENAME_REPORT.md reports/ANT_BOAT_TEST_REPORT.md
echo "ANT identity:"; grep -n "ANT_REGTEST_1" aether/identity.go | head -3
echo "AETHER service:"; grep -n "service AETHER" lnrpc/aether.proto | head -3
echo "Default network:"; grep -n "BitcoinRegTestNetParams" config.go | head -3
'

# Step 02 to 10: go vet per package. bolt12 no longer exists, it was renamed
# to boat12 by the BOAT work. Vet bolt12 is kept as a step so the missing
# package is recorded as evidence, then boat12 is vetted as its successor.
run_step 02 "go vet aether" "$R/03_vet_aether.log" go vet ./aether/
run_step 03 "go vet lnrpc" "$R/04_vet_lnrpc.log" go vet ./lnrpc/
run_step 04 "go vet lnwallet" "$R/05_vet_lnwallet.log" go vet ./lnwallet/
run_step 05 "go vet funding" "$R/06_vet_funding.log" go vet ./funding/
run_step 06 "go vet bolt12, expected missing after BOAT rename" "$R/07_vet_bolt12_missing.log" go vet ./bolt12/
run_step 07 "go vet boat12, successor of bolt12" "$R/08_vet_boat12.log" go vet ./boat12/
run_step 08 "go vet brontide" "$R/09_vet_brontide.log" go vet ./brontide/
run_step 09 "go vet netann" "$R/10_vet_netann.log" go vet ./netann/
run_step 10 "go vet channeldb" "$R/11_vet_channeldb.log" go vet ./channeldb/
run_step 11 "go vet zpay32" "$R/12_vet_zpay32.log" go vet ./zpay32/

# Step 12 to 20: go test -count=1 -v per package, full verbose output
run_step 12 "go test aether" "$R/13_test_aether.log" go test -count=1 -v ./aether/
run_step 13 "go test lnrpc" "$R/14_test_lnrpc.log" go test -count=1 -v ./lnrpc/
run_step 14 "go test lnwallet" "$R/15_test_lnwallet.log" go test -count=1 -v ./lnwallet/
run_step 15 "go test funding" "$R/16_test_funding.log" go test -count=1 -v ./funding/
run_step 16 "go test boat12" "$R/17_test_boat12.log" go test -count=1 -v ./boat12/
run_step 17 "go test brontide" "$R/18_test_brontide.log" go test -count=1 -v ./brontide/
run_step 18 "go test netann" "$R/19_test_netann.log" go test -count=1 -v ./netann/
run_step 19 "go test channeldb" "$R/20_test_channeldb.log" go test -count=1 -v ./channeldb/
run_step 20 "go test zpay32" "$R/21_test_zpay32.log" go test -count=1 -v ./zpay32/

# Step 21: build ant and antcli, record sizes and hashes, version and help
run_step 21 "go build ant and antcli" "$R/22_build.log" bash -c '
go build -o "$HOME/workspace/ant_build/ant_phase1" ./cmd/ant
echo "build ant exit code: $?"
go build -o "$HOME/workspace/ant_build/antcli_phase1" ./cmd/antcli
echo "build antcli exit code: $?"
ls -l "$HOME/workspace/ant_build/ant_phase1" "$HOME/workspace/ant_build/antcli_phase1"
sha256sum "$HOME/workspace/ant_build/ant_phase1" "$HOME/workspace/ant_build/antcli_phase1"
echo "--- ant --version ---"
"$HOME/workspace/ant_build/ant_phase1" --version
echo "ant --version exit code: $?"
echo "--- ant --help, first 40 lines ---"
"$HOME/workspace/ant_build/ant_phase1" --help 2>&1 | head -40
echo "--- antcli --help, first 40 lines ---"
"$HOME/workspace/ant_build/antcli_phase1" --help 2>&1 | head -40
'

# Step 22: scan counts, clean scope and full scope
run_step 22 "scan counts clean scope and full scope" "$R/23_scan_counts.log" bash -c '
echo "Clean scope excludes: bitcoin_core, logs, reports, ANT_FULL_TREE_LIST.txt, .gotmp"
echo "Full scope excludes: .gotmp and logs/phase1_phase2_full_record, my own new logs, to avoid counting my own words"
echo ""
echo "=== CLEAN SCOPE ==="
for pat in "Lightning Network" "Bitcoin Lightning" "Lightning" "lightning" "LND" "lnd" "lncli" "BOLT" "Bolt" "bolt" "BOAT" "Boat" "boat" "AETHER" "ANT" "github.com/lightningnetwork" "github.com/novamailinc/ant"; do
  n=$(grep -r -o -I --exclude-dir=bitcoin_core --exclude-dir=logs --exclude-dir=reports --exclude-dir=.gotmp --exclude=ANT_FULL_TREE_LIST.txt -e "$pat" . 2>/dev/null | wc -l)
  echo "clean | $pat | $n"
done
echo ""
echo "=== FULL SCOPE ==="
for pat in "Lightning Network" "Bitcoin Lightning" "Lightning" "lightning" "LND" "lnd" "lncli" "BOLT" "Bolt" "bolt" "BOAT" "Boat" "boat" "AETHER" "ANT" "github.com/lightningnetwork" "github.com/novamailinc/ant"; do
  n=$(grep -r -o -I --exclude-dir=.gotmp --exclude-dir=phase1_phase2_full_record -e "$pat" . 2>/dev/null | wc -l)
  echo "full | $pat | $n"
done
echo ""
echo "=== BOLT remaining files, clean scope, first 50 ==="
grep -r -l -I --exclude-dir=bitcoin_core --exclude-dir=logs --exclude-dir=reports --exclude-dir=.gotmp --exclude=ANT_FULL_TREE_LIST.txt -e "BOLT" -e "Bolt" -e "bolt" . 2>/dev/null | head -50
echo "=== BOLT remaining count of files, clean scope ==="
grep -r -l -I --exclude-dir=bitcoin_core --exclude-dir=logs --exclude-dir=reports --exclude-dir=.gotmp --exclude=ANT_FULL_TREE_LIST.txt -e "BOLT" -e "Bolt" -e "bolt" . 2>/dev/null | wc -l
'

echo "Phase 1 runner finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
echo "PHASE1_RUNNER_DONE"
