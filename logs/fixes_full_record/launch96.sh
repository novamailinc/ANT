#!/bin/bash
cd "$HOME/workspace/ant/logs/fixes_full_record" || exit 1
nohup bash run_task4_tests.sh > /dev/null 2>&1 &
echo "pid $!"
