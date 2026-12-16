#!/usr/bin/env bash
# Emulator proof driver for CI.
#
# First the release x86_64 variant is installed and launched on the
# emulator and a launch screenshot is captured. Then data is cleared
# and the Flutter integration test drives the real app in process:
# create wallet, Home, Receive, Channels, Advanced identity, node
# stop and restart, wrong password, Diagnostics and unlock. That
# visibility comes from the widget tree, never from uiautomator,
# whose empty text tree timed out while the app was running.
#
# The shipped APK is arm64. This emulator proof uses the same app
# and the same embedded node built for x86_64, profile mode for the
# integration driver, and the arm64 release APK is proven by the
# build job and its native library listing.
set -uo pipefail

cd "$GITHUB_WORKSPACE"
mkdir -p emulator_screenshots

capture_failure() {
  status=$?
  if [ "$status" -ne 0 ]; then
    cd "$GITHUB_WORKSPACE" || true
    mkdir -p emulator_screenshots
    echo "emulator proof failed with status $status, capturing evidence"
    adb exec-out screencap -p > emulator_screenshots/emulator_failure.png || true
    adb logcat -d > emulator_screenshots/emulator_logcat.txt || true
    tail -n 120 emulator_screenshots/emulator_logcat.txt || true
  fi
  exit "$status"
}
trap capture_failure EXIT
set -e

echo "install release x86_64 variant"
adb install -r android_app/build/app/outputs/flutter-apk/app-x86_64-release.apk
adb shell pm clear store.novamail.ant
adb shell am start -n store.novamail.ant/.MainActivity
sleep 25
pid="$(adb shell pidof store.novamail.ant | tr -d '\r')"
echo "app pid after launch: $pid"
test -n "$pid"
adb exec-out screencap -p > emulator_screenshots/emulator_install_launch.png
ls -lh emulator_screenshots/emulator_install_launch.png
adb shell am force-stop store.novamail.ant
# Uninstall, not only clear. The split release variant carries a
# higher version code than the profile driver build, and Android
# would refuse the driver install as a downgrade.
adb uninstall store.novamail.ant

echo "integration driver proof, profile build, fresh data"
cd android_app
ANT_EMULATOR_SHOTS="$GITHUB_WORKSPACE/emulator_screenshots" \
  timeout 1500 flutter drive --profile \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/emulator_proof_test.dart \
  -d emulator-5554
cd "$GITHUB_WORKSPACE"

ls -lh emulator_screenshots
for shot in emulator_install_launch emulator_first_run emulator_home \
  emulator_receive emulator_channels emulator_advanced emulator_unlock \
  emulator_diagnostics emulator_home_after_unlock; do
  test -s "emulator_screenshots/$shot.png"
  python3 -c "import sys; data=open(sys.argv[1],'rb').read(); assert data[:4]==bytes([137,80,78,71]) and len(data)>10000, sys.argv[1]; print(sys.argv[1], len(data), 'bytes')" \
    "emulator_screenshots/$shot.png"
done
test ! -f emulator_screenshots/emulator_failure.png
echo "emulator integration proof passed"
trap - EXIT
