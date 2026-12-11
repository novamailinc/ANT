#!/bin/bash
# Regtest guard for ANT.
# Fails at once when getblockchaininfo does not report regtest.
# Usage: regtest_guard.sh <bitcoin-cli path> <datadir> [rpcuser] [rpcpassword]
# This script calls bitcoin-cli with no chain flag, so the chain it reports
# is the chain the running bitcoind actually serves. A bitcoind started
# without regtest reports chain main and this guard exits 1.
set -u
CLI="${1:?usage: regtest_guard.sh <bitcoin-cli> <datadir> [rpcuser] [rpcpassword]}"
DATADIR="${2:?usage: regtest_guard.sh <bitcoin-cli> <datadir> [rpcuser] [rpcpassword]}"
RPCUSER="${3:-ant}"
RPCPASS="${4:-antpass}"
INFO=$("$CLI" -datadir="$DATADIR" -rpcuser="$RPCUSER" -rpcpassword="$RPCPASS" getblockchaininfo 2>&1)
CODE=$?
if [ "$CODE" -ne 0 ]; then
  echo "REGTEST GUARD FAIL: getblockchaininfo failed, exit $CODE: $INFO"
  exit 1
fi
CHAIN=$(printf '%s' "$INFO" | python3 -c "import json,sys; print(json.load(sys.stdin).get('chain',''))")
echo "REGTEST GUARD: chain reported is $CHAIN"
if [ "$CHAIN" != "regtest" ]; then
  echo "REGTEST GUARD FAIL: chain is $CHAIN, not regtest. Refusing to continue."
  exit 1
fi
echo "REGTEST GUARD PASS: chain is regtest."
exit 0
