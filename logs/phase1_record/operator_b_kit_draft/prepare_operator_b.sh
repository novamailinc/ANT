#!/bin/sh
# Prepare fresh independent data directories and config files for
# Operator B, Phase 1 ANT validation. Regtest only.
# Safety rules built into this script:
# 1. Any network other than regtest is refused, mainnet included.
# 2. An existing base directory is refused. Nothing is overwritten.
# 3. Nothing is ever deleted by this script.
# 4. Private services bind to loopback only in the generated config.
# 5. No secret is generated, printed, or stored by this script.
#    Bitcoin Core cookie authentication is used instead of a password.
set -eu

BASE=""
NETWORK="regtest"
DRY_RUN=0

usage() {
    echo "Usage: prepare_operator_b.sh --base DIR [--network regtest] [--dry-run]"
    echo "Creates fresh bitcoin, ant, bin and evidence directories under DIR"
    echo "and writes loopback only regtest config files into them."
    echo "Refuses mainnet. Refuses an existing DIR. Deletes nothing."
}

while [ $# -gt 0 ]; do
    case "$1" in
        --base)
            [ $# -ge 2 ] || { echo "REFUSED: --base needs a value." >&2; exit 2; }
            BASE="$2"; shift 2 ;;
        --network)
            [ $# -ge 2 ] || { echo "REFUSED: --network needs a value." >&2; exit 2; }
            NETWORK="$2"; shift 2 ;;
        --dry-run)
            DRY_RUN=1; shift ;;
        --help|-h)
            usage; exit 0 ;;
        *)
            echo "REFUSED: unknown argument: $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

# Rule 1: regtest only, mainnet refused by name.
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

# Rule 2: never overwrite. An existing base path stops the script,
# whether it is a directory or a file, dry run included.
if [ -e "$BASE" ]; then
    echo "REFUSED: base path already exists: $BASE" >&2
    echo "Nothing was changed. Pick a new empty base path, or report" >&2
    echo "this refusal to Nova. Do not delete an existing wallet." >&2
    exit 3
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BTC_TEMPLATE="$SCRIPT_DIR/bitcoin_regtest_operator_b.conf"
ANT_TEMPLATE="$SCRIPT_DIR/ant_operator_b.conf"

for template in "$BTC_TEMPLATE" "$ANT_TEMPLATE"; do
    if [ ! -f "$template" ]; then
        echo "REFUSED: config template not found beside this script: $template" >&2
        echo "Keep the kit files together in one folder and run again." >&2
        exit 4
    fi
done

# Resolve the base to an absolute path for config substitution,
# without creating anything yet.
case "$BASE" in
    /*) BASE_ABS="$BASE" ;;
    *)  BASE_ABS="$(pwd)/$BASE" ;;
esac

echo "Operator B preparation plan"
echo "Network: regtest only"
echo "Base directory: $BASE_ABS"
echo "Will create: $BASE_ABS/bitcoin"
echo "Will create: $BASE_ABS/ant"
echo "Will create: $BASE_ABS/bin"
echo "Will create: $BASE_ABS/evidence"
echo "Will write: $BASE_ABS/bitcoin/bitcoin.conf"
echo "Will write: $BASE_ABS/ant/ant.conf"
echo "Private services in generated config: loopback only"
echo "Bitcoin Core RPC 127.0.0.1:18443, ZMQ 127.0.0.1:28332 and 127.0.0.1:28333"
echo "ANT gRPC 127.0.0.1:11009, ANT REST 127.0.0.1:18080"
echo "Peer ports for the other operator, chosen network option only:"
echo "Bitcoin Core peer 18444, ANT peer 19735"

if [ "$DRY_RUN" -eq 1 ]; then
    echo "Dry run only. Nothing was created."
    exit 0
fi

mkdir -p "$BASE_ABS/bitcoin" "$BASE_ABS/ant" "$BASE_ABS/bin" "$BASE_ABS/evidence"

# Copy templates, substituting the base path placeholder. The sed
# delimiter is a pipe so slashes in the path need no escaping.
sed "s|REPLACE_ME_BASE|$BASE_ABS|g" "$BTC_TEMPLATE" > "$BASE_ABS/bitcoin/bitcoin.conf"
sed "s|REPLACE_ME_BASE|$BASE_ABS|g" "$ANT_TEMPLATE" > "$BASE_ABS/ant/ant.conf"

echo "Created fresh directories and config files under $BASE_ABS"
echo ""
echo "Placeholders still needing real values from Nova:"
grep -n "REPLACE_ME" "$BASE_ABS/bitcoin/bitcoin.conf" "$BASE_ABS/ant/ant.conf" || echo "None."
echo ""
echo "Next steps:"
echo "1. Read both config files and confirm regtest and loopback bindings."
echo "2. Replace every REPLACE_ME placeholder with the value Nova gives you."
echo "3. Start Bitcoin Core, then start ANT, then Operator A dials your PC."
echo "4. Create your fresh wallet on this PC. Seed words go on paper only."
echo "5. Run collect_evidence.sh and send the output to Nova."
echo "Never send seed words, private keys, macaroons, TLS private keys,"
echo "or your wallet password to anyone."
