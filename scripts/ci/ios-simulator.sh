#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
output="$PWD/build/ci/ios/evidence"
derived="$PWD/build/ci/ios/DerivedData"
mkdir -p "$output"
# Source it so the selected preinstalled Xcode remains active for every later
# xcrun/xcodebuild invocation in this process (the workflow also persists it
# through GITHUB_ENV for subsequent steps).
source scripts/ci/check-apple-toolchain.sh

case "$(uname -m)" in
  arm64) kotlin_target=IosSimulatorArm64; kotlin_test=iosSimulatorArm64Test; framework_target=iosSimulatorArm64 ;;
  x86_64) kotlin_target=IosX64; kotlin_test=iosX64Test; framework_target=iosX64 ;;
  *) echo 'Unsupported simulator CPU' >&2; exit 1 ;;
esac

bash ./gradlew ":composeApp:linkDebugFramework$kotlin_target" "$kotlin_test" \
  --console=plain --stacktrace --max-workers=2 2>&1 | tee "$output/gradle-native.txt"
runtime="$(python3 scripts/ci/select-ios-runtime.py)"
simulator="$(xcrun simctl create "Vdvoem-CI-${GITHUB_RUN_ID:-local}-$$" \
  com.apple.CoreSimulator.SimDeviceType.iPhone-16 "$runtime")"
cleanup() {
  xcrun simctl spawn "$simulator" log show --last 30m --style compact \
    --predicate 'process == "Vdvoem"' > "$output/simulator-log.txt" 2>&1 || true
  xcrun simctl shutdown "$simulator" || true
  xcrun simctl delete "$simulator" || true
}
trap cleanup EXIT
xcrun simctl boot "$simulator"
xcrun simctl bootstatus "$simulator" -b
xcrun simctl ui "$simulator" appearance light
xcrun simctl ui "$simulator" content_size large
xcrun simctl status_bar "$simulator" override --time '9:41' --batteryState charged --batteryLevel 100

xcodebuild -project iosApp/Vdvoem.xcodeproj -scheme Vdvoem \
  -configuration Debug -sdk iphonesimulator -destination "id=$simulator" \
  -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  KOTLIN_FRAMEWORK_TARGET="$framework_target" \
  build-for-testing 2>&1 | tee "$output/xcodebuild.txt"

app="$derived/Build/Products/Debug-iphonesimulator/Vdvoem.app"
if [[ ! -d "$app/compose-resources" ]]; then
  echo 'Compose resources are missing from the built iOS app.' >&2
  exit 1
fi

run_test() {
  local label="$1" selector="$2"
  xcodebuild -project iosApp/Vdvoem.xcodeproj -scheme Vdvoem \
    -configuration Debug -destination "id=$simulator" -derivedDataPath "$derived" \
    -resultBundlePath "$output/$label.xcresult" -parallel-testing-enabled NO \
    "-only-testing:$selector" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
    test-without-building 2>&1 | tee "$output/$label.txt"
  xcrun xcresulttool export attachments --path "$output/$label.xcresult" \
    --output-path "$output/$label-attachments" || true
  xcrun simctl io "$simulator" screenshot "$output/$label.png"
}
run_test light VdvoemUITests/AppSmokeTests/testPairKeyboardThemesLargeTextAndRelaunch
xcrun simctl ui "$simulator" appearance dark
run_test dark VdvoemUITests/AppSmokeTests/testCurrentSystemAppearanceAndTextSize
xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
run_test dark-large-text VdvoemUITests/AppSmokeTests/testCurrentSystemAppearanceAndTextSize
xcrun simctl ui "$simulator" appearance light
run_test light-large-text VdvoemUITests/AppSmokeTests/testCurrentSystemAppearanceAndTextSize

ditto -c -k --sequesterRsrc --keepParent "$derived/Build/Products/Debug-iphonesimulator/Vdvoem.app" \
  "$output/Vdvoem-$(uname -m)-simulator.zip"
python3 - <<'PY' > "$output/scope.json"
import json
import platform

print(json.dumps({
    "scope": "local UI and persistence in the real shared app",
    "architecture": platform.machine(),
    "xcode": "26.0.1", "runtime": "26.0",
    "themes": ["light", "dark"], "large_text_requested": True,
    "pixel_diff_or_accessibility_audit": False,
    "real_android_to_ios_sync": False,
    "physical_device_push_background": False,
}, indent=2))
PY
