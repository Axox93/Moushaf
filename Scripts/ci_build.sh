#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build

if [[ "${1:-test}" == "test" ]]; then
  xcrun simctl list devices available -j > build/devices.json
  simulator_id=$(python3 - <<'PY'
import json
with open('build/devices.json') as f:
    devices=json.load(f)['devices']
for runtime in sorted(devices,reverse=True):
    if '.iOS-' not in runtime:
        continue
    for device in devices[runtime]:
        if device.get('isAvailable') and device['name'].startswith('iPhone'):
            print(device['udid'])
            raise SystemExit(0)
raise SystemExit('No available iPhone simulator')
PY
)
  xcrun simctl boot "$simulator_id" || true
  xcrun simctl bootstatus "$simulator_id" -b
  xcodebuild -project Moushaf.xcodeproj -scheme Moushaf \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath build/SimulatorDerivedData \
    -resultBundlePath build/TestResults.xcresult \
    CODE_SIGNING_ALLOWED=NO test 2>&1 | tee build/simulator-tests.log
  ditto -c -k --sequesterRsrc --keepParent \
    build/SimulatorDerivedData/Build/Products/Debug-iphonesimulator/Moushaf.app \
    build/Moushaf-Simulator.zip
elif [[ "$1" == "device" ]]; then
  xcodebuild -project Moushaf.xcodeproj -scheme Moushaf \
    -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath build/DeviceDerivedData \
    CODE_SIGNING_ALLOWED=NO build 2>&1 | tee build/iphone-build.log
  mkdir -p build/Unsigned/Payload
  ditto build/DeviceDerivedData/Build/Products/Release-iphoneos/Moushaf.app \
    build/Unsigned/Payload/Moushaf.app
  (cd build/Unsigned && zip -q -r ../Moushaf-unsigned.ipa Payload)
else
  echo 'Expected test or device' >&2
  exit 2
fi
