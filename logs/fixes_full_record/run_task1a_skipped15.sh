#!/bin/bash
# Task 1a driver. Rerun the 15 skipped itest cases on SQLite and Postgres.
# Each case runs alone through splittranches 392. A passed case and backend
# pair is recorded in the state file and never rerun. Relaunch to resume.
set -u
cd "$HOME/workspace/ant" || exit 1
source "$HOME/workspace/ant_tools/go-env.sh" 2>/dev/null
export GOTMPDIR="$HOME/workspace/ant_tmpbuild"
export TMPDIR="$HOME/workspace/ant_tmpbuild/tmp"
mkdir -p "$TMPDIR"
export PATH="$HOME/workspace/aether/bitcoin_core_binary/bitcoin-31.1/bin:$PATH"
R="$HOME/workspace/ant/logs/fixes_full_record"
MASTER="$R/00_master.log"
STATE="$R/skipped15_state.txt"
GO="$HOME/workspace/ant_go/go/bin/go"
touch "$STATE"
echo "" >> "$MASTER"
echo "TASK1A SKIPPED15 DRIVER START UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"

# Postgres for the harness must listen on port 6432. The data dir lives on
# the workspace disk, never on tmp.
PGROOT="$HOME/workspace/pg16"
PGDATA2="$HOME/workspace/pgdata6432"
PGLOG2="$HOME/workspace/pglog/server6432.log"
NS="unshare --user --map-user=1000 --map-group=1000 --"
grep -q pguser /etc/passwd || echo 'pguser:x:1000:1000:pguser:/home/hatch:/bin/bash' >> /etc/passwd
grep -q pguser /etc/group || echo 'pguser:x:1000:' >> /etc/group
if [ ! -d "$PGDATA2" ]; then
  $NS mkdir -p "$PGDATA2" "$HOME/workspace/pglog"
  $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
    "$PGROOT/bin/initdb" -D "$PGDATA2" -U postgres --auth=trust
  printf 'local all all trust\nhost all all 127.0.0.1/32 trust\nhost all all ::1/128 trust\n' > "$PGDATA2/pg_hba.conf"
  printf "listen_addresses = '127.0.0.1'\nport = 6432\nmax_connections = 5000\nunix_socket_directories = '/tmp'\n" >> "$PGDATA2/postgresql.conf"
fi
$NS env LD_LIBRARY_PATH="$PGROOT/lib" \
  "$PGROOT/bin/pg_ctl" -D "$PGDATA2" -l "$PGLOG2" start || true
sleep 2
$NS env LD_LIBRARY_PATH="$PGROOT/lib" \
  "$PGROOT/bin/psql" -h 127.0.0.1 -p 6432 -U postgres -d postgres -tc "SELECT version();" | head -1

# Build the itest binaries from the current tree.
if [ ! -x itest/ant-itest ] || [ ! -x itest/btcd-itest ]; then
  echo "building itest binaries UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
  CGO_ENABLED=0 "$GO" build -tags="integration" -o itest/btcd-itest github.com/btcsuite/btcd || exit 1
  CGO_ENABLED=0 "$GO" build -tags="dev autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc kvdb_sqlite kvdb_postgres integration" -o itest/ant-itest github.com/novamailinc/ant/cmd/ant || exit 1
fi

run_case() {
  local idx="$1"; local name="$2"; local backend="$3"; local tags="$4"; shift 4
  local key="case${idx}_${name}_${backend}"
  if grep -qx "$key PASS" "$STATE"; then
    echo "$key already PASS, skipping"
    return 0
  fi
  local log="$R/91_skipped15_${key}.log"
  local start end dur code
  start=$(date -u +%s)
  {
    echo "=== TASK1A skipped case $idx $name backend $backend ==="
    echo "Started UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Tags: $tags"
    echo "Extra flags: $*"
    echo "Log file: $log"
    echo ""
  } > "$log"
  "$GO" test -tags="$tags" -timeout 30m -count=1 -v ./itest/ \
    -run TestAetherNetworkDaemon \
    -antexec=/home/hatch/workspace/ant/itest/ant-itest \
    -btcdexec=/home/hatch/workspace/ant/itest/btcd-itest \
    -splittranches=392 -runtranche=$((idx - 1)) "$@" >> "$log" 2>&1
  code=$?
  end=$(date -u +%s); dur=$((end - start))
  {
    echo ""
    echo "Finished UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Exit code: $code"
    echo "Duration seconds: $dur"
  } >> "$log"
  echo "STEP 91: skipped15 case $idx $name $backend | Exit code: $code | Duration seconds: $dur | Log file: $log" >> "$MASTER"
  if [ "$code" -eq 0 ]; then
    if grep -q -- "--- SKIP" "$log"; then
      echo "$key SKIP" >> "$STATE"
      echo "$key result SKIP recorded"
    else
      echo "$key PASS" >> "$STATE"
      echo "$key PASS"
    fi
  else
    echo "$key FAIL" >> "$STATE"
    echo "$key FAIL exit $code"
  fi
  return 0
}

# Neutrino chain backend cases. Database backend still applies to nodes.
run_case 60 neutrino_kit sqlite "integration neutrino kvdb_sqlite kvdb_postgres" -dbbackend=sqlite
run_case 60 neutrino_kit postgres "integration neutrino kvdb_sqlite kvdb_postgres" -dbbackend=postgres
run_case 61 neutrino_headers_import sqlite "integration neutrino kvdb_sqlite kvdb_postgres" -dbbackend=sqlite
run_case 61 neutrino_headers_import postgres "integration neutrino kvdb_sqlite kvdb_postgres" -dbbackend=postgres

# Submit package needs the bitcoind chain backend and a bitcoind miner.
run_case 133 submit_package sqlite "integration bitcoind kvdb_sqlite kvdb_postgres" -dbbackend=sqlite -minerbackend=bitcoind
run_case 133 submit_package postgres "integration bitcoind kvdb_sqlite kvdb_postgres" -dbbackend=postgres -minerbackend=bitcoind

# BOAT 12 cases need native SQL on SQLite or Postgres.
for pair in "152 boat12_create_offer" "153 boat12_invoice_request" \
  "154 boat12_receive_and_settle" "155 boat12_receive_over_multi-hop_paths" \
  "156 boat12_receive_with_a_blinded_offer" "157 boat12_offer_management" \
  "158 boat12_multi-part_settle" "159 boat12_cancel_held_set"; do
  set -- $pair
  run_case "$1" "$2" sqlite "integration kvdb_sqlite kvdb_postgres" -dbbackend=sqlite -nativesql
  run_case "$1" "$2" postgres "integration kvdb_sqlite kvdb_postgres" -dbbackend=postgres -nativesql
done

# Migration cases need SQLite or Postgres without native SQL at start.
for pair in "206 invoice_migration" "207 graph_migration" "208 payment_migration"; do
  set -- $pair
  run_case "$1" "$2" sqlite "integration kvdb_sqlite kvdb_postgres" -dbbackend=sqlite
  run_case "$1" "$2" postgres "integration kvdb_sqlite kvdb_postgres" -dbbackend=postgres
done

# Postgres network separation is Postgres only by design. The SQLite run
# records the skip plainly.
run_case 223 postgres_network_separation postgres "integration kvdb_sqlite kvdb_postgres" -dbbackend=postgres -nativesql
run_case 223 postgres_network_separation sqlite "integration kvdb_sqlite kvdb_postgres" -dbbackend=sqlite -nativesql

echo "TASK1A SKIPPED15 DRIVER DONE UTC: $(date -u '+%Y-%m-%d %H:%M:%S')" >> "$MASTER"
cat "$STATE"
echo "TASK1A_DONE"
