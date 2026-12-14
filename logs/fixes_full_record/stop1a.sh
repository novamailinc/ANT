#!/bin/bash
set -u
for p in $(pgrep -f 'run_task1a_skipped15[.]sh'); do kill "$p" 2>/dev/null; done
for p in $(pgrep -f 'go test.*splittranches=39[2]'); do kill "$p" 2>/dev/null; done
sleep 3
for p in $(pgrep -f 'ant-itest|btcd-itest'); do kill "$p" 2>/dev/null; done
rm -f "$HOME/workspace/ant/logs/fixes_full_record/skipped15_state.txt"
rm -f "$HOME/workspace/ant/itest/ant-itest"
echo stopped
ps aux | grep -E 'skipped15|go test' | grep -v grep | head -3
