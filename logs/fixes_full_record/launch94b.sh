#!/bin/bash
cd "$HOME/workspace/ant/logs/fixes_full_record" || exit 1
nohup bash run_upstream_itest2.sh > /dev/null 2>&1 &
echo "pid $!"
