#!/bin/bash
set -u
grep -q pguser /etc/passwd || echo 'pguser:x:1000:1000:pguser:/home/hatch:/bin/bash' >> /etc/passwd
grep -q pguser /etc/group || echo 'pguser:x:1000:' >> /etc/group
bash "$HOME/workspace/ant/scripts/local_postgres.sh" start || true
cd "$HOME/workspace/ant/logs/fixes_full_record" || exit 1
nohup bash run_task1b_bitcoind.sh >> 92_bitcoind_driver.log 2>&1 &
echo "driver pid $!"
