#!/bin/bash
# Start the local Postgres 16 server used by the Postgres backed tests.
# The server runs as uid 1000 inside a user namespace, because Postgres
# refuses to run as root, and the workspace filesystem only allows the
# workspace owner to traverse it. Inside the namespace the process sees
# itself as uid 1000, while on the host it keeps the workspace owner uid,
# so it can use the data dir on the workspace disk.
# The install lives in ~/workspace/pg16, the data dir in ~/workspace/pgdata.
# Usage: local_postgres.sh start|stop|status
# The test fixture uses it when ANT_TEST_POSTGRES_DSN is set to
# postgres://test:test@127.0.0.1:5432/test?sslmode=disable
set -u
PGROOT="$HOME/workspace/pg16"
PGDATA="$HOME/workspace/pgdata"
PGLOG="$HOME/workspace/pglog/server.log"
NS="unshare --user --map-user=1000 --map-group=1000 --"
export LD_LIBRARY_PATH="$PGROOT/lib"

case "${1:-status}" in
  start)
    if [ ! -d "$PGDATA" ]; then
      $NS mkdir -p "$PGDATA" "$HOME/workspace/pglog"
      $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
        "$PGROOT/bin/initdb" -D "$PGDATA" -U postgres --auth=trust
      printf 'local all all trust\nhost all all 127.0.0.1/32 trust\nhost all all ::1/128 trust\n' > "$PGDATA/pg_hba.conf"
      printf "listen_addresses = '127.0.0.1'\nport = 5432\nmax_connections = 5000\nunix_socket_directories = '/tmp'\n" >> "$PGDATA/postgresql.conf"
    fi
    $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
      "$PGROOT/bin/pg_ctl" -D "$PGDATA" -l "$PGLOG" start
    sleep 2
    $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
      "$PGROOT/bin/psql" -h 127.0.0.1 -U postgres -d postgres -tc "SELECT 1 FROM pg_roles WHERE rolname='test'" | grep -q 1 \
      || $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
      "$PGROOT/bin/psql" -h 127.0.0.1 -U postgres -d postgres \
      -c "CREATE ROLE test LOGIN PASSWORD 'test' CREATEDB;" \
      -c "CREATE DATABASE test OWNER test;"
    $NS env LD_LIBRARY_PATH="$PGROOT/lib" PGPASSWORD=test \
      "$PGROOT/bin/psql" -h 127.0.0.1 -U test -d test -tc "SELECT version();" | head -1
    ;;
  stop)
    $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
      "$PGROOT/bin/pg_ctl" -D "$PGDATA" stop || true
    ;;
  status)
    $NS env LD_LIBRARY_PATH="$PGROOT/lib" \
      "$PGROOT/bin/pg_ctl" -D "$PGDATA" status || echo "server not running"
    ;;
esac
