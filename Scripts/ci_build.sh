#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build

if [[ "${1:-test}" == "test" ]]; then
  xcodebuild -project Moushaf.xcodeproj -scheme Moushaf -showdestinations \
    > build/destinations.log 2>&1
  simulator_id=$(python3 - <<'PY'
import re
with open('build/destinations.log') as f:
    destinations=f.read().split('Ineligible destinations')[0]
for line in destinations.splitlines():
    if re.search(r'platform:\s*iOS Simulator',line) and re.search(r'name:\s*iPhone',line):
        match=re.search(r'id:\s*([0-9A-Fa-f-]{36})',line)
        if match:
            print(match[1])
            raise SystemExit(0)
raise SystemExit('No iPhone simulator supported by the active Xcode; see destinations.log')
PY
)
  xcrun simctl boot "$simulator_id" || true
  xcrun simctl bootstatus "$simulator_id" -b
  printf '%s' "$simulator_id" > build/simulator-id.txt
  xcodebuild -project Moushaf.xcodeproj -scheme Moushaf \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath build/SimulatorDerivedData \
    -resultBundlePath build/TestResults.xcresult \
    CODE_SIGNING_ALLOWED=NO test 2>&1 | tee build/simulator-tests.log
  ditto -c -k --sequesterRsrc --keepParent \
    build/SimulatorDerivedData/Build/Products/Debug-iphonesimulator/Moushaf.app \
    build/Moushaf-Simulator.zip
  xcrun simctl install "$simulator_id" build/SimulatorDerivedData/Build/Products/Debug-iphonesimulator/Moushaf.app
  xcrun simctl launch "$simulator_id" org.moushaf.ios
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Accueil.png
  if [[ -f Moushaf/Resources/Corpus/corpus.sqlite && -f Moushaf/Resources/Library/library.sqlite ]]; then
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-reader
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Coran.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-hizb
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Hizb-Qaf.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-fatiha
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Al-Fatiha.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-dhariyat
  sleep 3
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-fatiha
  sleep 2
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-library
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Bibliotheque.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-tafsir
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Tafsir.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-qurtubi
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Al-Qurtubi.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-sadi-verse
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/As-Sadi-50-36.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-qurtubi-verse
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Al-Qurtubi-50-36.png
  fi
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
