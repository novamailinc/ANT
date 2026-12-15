#!/bin/sh
# Collect public evidence for Operator B, Phase 1 ANT validation.
# Regtest only. This script prints public values only: operating
# system, architecture, version output, a redacted config summary,
# peer count, block height, and the public identity key.
# It never reads or prints seed words, private keys, macaroons,
# TLS private keys, cookie contents, or wallet passwords.
# It refuses to run if a mainnet setting is found in the config.
# It deletes nothing and changes nothing.
set -eu

BASE=""
ANTCLI=""
BITCOIN_CLI=""
NETWORK="regtest"

usage() {
    echo "Usage: collect_evidence.sh --base DIR [--antcli PATH] [--bitcoin-cli PATH] [--network regtest]"
    echo "Prints public evidence only. Refuses mainnet. Deletes nothing."
}

while [ $# -gt 0 ]; do
    case "$1" in
        --base)
            [ $# -ge 2 ] || { echo "REFUSED: --base needs a value." >&2; exit 2; }
            BASE="$2"; shift 2 ;;
        --antcli)
            [ $# -ge 2 ] || { echo "REFUSED: --antcli needs a value." >&2; exit 2; }
            ANTCLI="$2"; shift 2 ;;
        --bitcoin-cli)
            [ $# -ge 2 ] || { echo "REFUSED: --bitcoin-cli needs a value." >&2; exit 2; }
            BITCOIN_CLI="$2"; shift 2 ;;
        --network)
            [ $# -ge 2 ] || { echo "REFUSED: --network needs a value." >&2; exit 2; }
            NETWORK="$2"; shift 2 ;;
        --help|-h)
            usage; exit 0 ;;
        *)
            echo "REFUSED: unknown argument: $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

if [ "$NETWORK" = "mainnet" ] || [ "$NETWORK" = "main" ]; then
    echo "REFUSED: mainnet is never allowed in Phase 1. Regtest only." >&2
    exit 2
fi
if [ "$NETWORK" != "regtest" ]; then
    echo "REFUSED: network '$NETWORK' is not allowed. Regtest only." >&2
    exit 2
fi

if [ -z "$BASE" ]; then
    echo "REFUSED: --base DIR is required." >&2
    usage >&2
    exit 2
fi

BTC_CONF="$BASE/bitcoin/bitcoin.conf"
ANT_CONF="$BASE/ant/ant.conf"

for conf in "$BTC_CONF" "$ANT_CONF"; do
    if [ ! -f "$conf" ]; then
        echo "REFUSED: config file not found: $conf" >&2
        echo "Run prepare_operator_b.sh first, then collect evidence." >&2
        exit 4
    fi
done

# Refuse loudly if any mainnet setting slipped into either config.
if grep -Eq 'bitcoin\.mainnet[[:space:]]*=[[:space:]]*true' "$ANT_CONF" \
   || grep -Eq '^[[:space:]]*chain[[:space:]]*=[[:space:]]*main' "$BTC_CONF" \
   || grep -Eq '^[[:space:]]*mainnet[[:space:]]*=[[:space:]]*1' "$BTC_CONF"; then
    echo "REFUSED: a mainnet setting was found in the config files." >&2
    echo "Stop the nodes, do not continue, and report this to Nova." >&2
    exit 3
fi

echo "Operator B evidence, Phase 1 ANT independent host validation"
echo "Collected at UTC: $(date -u '+%Y-%m-%d %H:%M:%S')"
echo "Operating system: $(uname -s)"
echo "Kernel release: $(uname -r)"
echo "Architecture: $(uname -m)"
echo "Base directory: $BASE"
echo "Network: regtest only"
echo ""

echo "Directory check, names only, no file contents:"
for dir in "$BASE/bitcoin" "$BASE/ant" "$BASE/bin" "$BASE/evidence"; do
    if [ -d "$dir" ]; then
        echo "Present: $dir"
    else
        echo "Missing: $dir"
    fi
done
echo ""

# Redacted config summary. Any line that could carry a secret value
# is dropped before printing. Cookie paths are fine to show because
# a path is not a secret. Cookie contents are never read.
echo "Bitcoin Core config summary, secret lines removed:"
grep -Ev 'password|macaroon|seedwords|seed_words|private|tlskey|rpcuser|rpcpass' "$BTC_CONF" \
    | grep -Ev '^[[:space:]]*#' | grep -Ev '^[[:space:]]*$' || true
echo ""
echo "ANT config summary, secret lines removed:"
grep -Ev 'password|macaroon|seedwords|seed_words|private|tlskey|rpcuser|rpcpass' "$ANT_CONF" \
    | grep -Ev '^[[:space:]]*;' | grep -Ev '^[[:space:]]*$' || true
echo ""

echo "Leftover placeholders needing real values:"
grep -n "REPLACE_ME" "$BTC_CONF" "$ANT_CONF" || echo "None."
echo ""

if [ -n "$BITCOIN_CLI" ] && [ -x "$BITCOIN_CLI" ]; then
    echo "Bitcoin Core version:"
    "$BITCOIN_CLI" --version 2>/dev/null | head -n 2 || echo "Version command failed."
    echo "Bitcoin Core chain and height:"
    "$BITCOIN_CLI" -datadir="$BASE/bitcoin" -regtest getblockchaininfo 2>/dev/null \
        | grep -E '"chain"|"blocks"|"headers"' || echo "Bitcoin Core not reachable on loopback RPC yet."
    echo "Bitcoin Core peer count:"
    peer_count=$("$BITCOIN_CLI" -datadir="$BASE/bitcoin" -regtest getpeerinfo 2>/dev/null \
        | grep -c '"id"' || true)
    echo "$peer_count"
    echo ""
fi

if [ -n "$ANTCLI" ] && [ -x "$ANTCLI" ]; then
    echo "ANT version:"
    "$ANTCLI" --version 2>/dev/null | head -n 2 || echo "Version command failed."
    echo "ANT public identity and state, public values only:"
    getinfo_out=$("$ANTCLI" --antdir="$BASE/ant" --network=regtest --rpcserver=127.0.0.1:11009 getinfo 2>/dev/null || true)
    if [ -n "$getinfo_out" ]; then
        echo "$getinfo_out" | grep -E '"version"|"commit_hash"|"identity_pubkey"|"alias"|"block_height"|"synced_to_chain"|"num_peers"|"num_active_channels"' || true
    else
        echo "ANT not reachable on loopback gRPC yet, or wallet still locked."
    fi
    echo ""
fi

echo "Evidence complete. This output contains public values only."
echo "Read it yourself before sending. It must never contain seed"
echo "words, private keys, macaroons, TLS private keys, cookie"
echo "contents, or your wallet password."
