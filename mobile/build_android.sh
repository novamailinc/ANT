#!/bin/sh
# Build the embedded ANT node library for Android. Arm64 by default,
# matching phones. Set ANT_MOBILE_TARGET to android/amd64 only for
# the emulator proof build in CI.
#
# The output archive goes inside the APK. The phone then runs its own
# node with the neutrino light client on regtest. No pairing step and
# no credential paste exist in this flow.
#
# Needs Go, a JDK, and the Android NDK. Set ANDROID_NDK_HOME to the
# NDK folder, or ANDROID_HOME to the SDK folder that holds it.
#
# Usage: sh mobile/build_android.sh [output archive path]
set -eu

cd "$(dirname "$0")/.."

OUTPUT="${1:-android_app/android/app/libs/antmobile.aar}"
TARGET="${ANT_MOBILE_TARGET:-android/arm64}"
TAGS="autopilotrpc chainrpc invoicesrpc neutrinorpc peersrpc signrpc switchrpc walletrpc watchtowerrpc"

if [ -z "${ANDROID_NDK_HOME:-}" ] && [ -n "${ANDROID_HOME:-}" ]; then
  for candidate in "$ANDROID_HOME"/ndk/*; do
    if [ -d "$candidate" ]; then
      ANDROID_NDK_HOME="$candidate"
    fi
  done
  export ANDROID_NDK_HOME
fi

if [ -z "${ANDROID_NDK_HOME:-}" ] || [ ! -d "$ANDROID_NDK_HOME" ]; then
  echo "Android NDK not found. Set ANDROID_NDK_HOME and run again." >&2
  exit 1
fi

if ! command -v gomobile >/dev/null 2>&1; then
  go install golang.org/x/mobile/cmd/gomobile@v0.0.0-20261210021432-8278c22f72ca
  PATH="$PATH:$(go env GOPATH)/bin"
  export PATH
fi
# gomobile init would install the newest gobind instead of the pinned
# one, so install the matching gobind directly and skip init.
if ! command -v gobind >/dev/null 2>&1; then
  go install golang.org/x/mobile/cmd/gobind@v0.0.0-20261210021432-8278c22f72ca
  PATH="$PATH:$(go env GOPATH)/bin"
  export PATH
fi

# The bind work directory holds the native library while it links.
# Keep it on the workspace disk, never on a small tmp filesystem.
mkdir -p .gotmp_gomobile
TMPDIR="${TMPDIR:-$PWD/.gotmp_gomobile}"
export TMPDIR

mkdir -p "$(dirname "$OUTPUT")"

# One architecture only, matching the app build. The page size flag
# keeps the native library loadable on phones with 16 KB pages.
gomobile bind \
  -target="$TARGET" \
  -androidapi 24 \
  -tags "$TAGS" \
  -ldflags "-s -w -buildid= -extldflags '-Wl,-z,max-page-size=16384'" \
  -o "$OUTPUT" \
  github.com/novamailinc/ant/mobile

ls -lh "$OUTPUT"
sha256sum "$OUTPUT" || shasum -a 256 "$OUTPUT"
