#!/bin/bash
set -u
for p in $(pgrep -f 'run_task1a_skipped15[.]sh'); do kill "$p" 2>/dev/null; done
for p in $(pgrep -f 'go test.*splittranches=39[2]'); do kill "$p" 2>/dev/null; done
sleep 3
for p in $(pgrep -f 'ant-itest|btcd-itest'); do kill "$p" 2>/dev/null; done
STATE="$HOME/workspace/ant/logs/fixes_full_record/skipped15_state.txt"
grep -v " FAIL$" "$STATE" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
cat "$STATE"
bash "$HOME/workspace/ant/logs/fixes_full_record/relaunch1a.sh"
