#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
output="$PWD/build/ci/android/device"
mkdir -p "$output"

collect() {
  adb logcat -d -v threadtime > "$output/logcat.txt" || true
  adb shell dumpsys activity activities > "$output/activities.txt" || true
  adb pull /sdcard/Android/data/app.vdvoem/files/ci "$output/screenshots" || true
  adb shell settings put system font_scale 1.0 || true
  adb shell cmd uimode night auto || true
  adb shell settings put system accelerometer_rotation 1 || true
}
trap collect EXIT
adb logcat -c
adb shell settings put secure show_ime_with_hard_keyboard 1
bash ./gradlew :app:connectedDebugAndroidTest --console=plain --stacktrace --max-workers=2 \
  -Pandroid.injected.androidTest.leaveApksInstalledAfterRun=true \
  -Pandroid.testInstrumentationRunnerArguments.class=app.vdvoem.ci.AppSmokeTest

# A separate process launch verifies the pair written by the UI test survived process death.
adb shell am force-stop app.vdvoem
adb shell am start -W -n app.vdvoem/.MainActivity
python3 scripts/ci/verify-android-saved-state.py "$output"
adb logcat -d -v threadtime > "$output/logcat.txt"
if grep -E 'FATAL EXCEPTION|ANR in app\.vdvoem|Process: app\.vdvoem.*has died' "$output/logcat.txt"; then
  echo '::error::Crash or ANR detected during Android smoke.'
  exit 1
fi
