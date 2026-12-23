#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build

# Build the device app and simulator tests with the same Xcode/SwiftData SDK.
if [[ ! -f build/developer-dir.txt ]]; then
  python3 Scripts/select_simulator.py > build/preselected-simulator-id.txt
fi
export DEVELOPER_DIR="$(cat build/developer-dir.txt)"

if [[ "${1:-test}" == "test" ]]; then
  simulator_id=$(cat build/preselected-simulator-id.txt)
  xcrun simctl boot "$simulator_id" || true
  xcrun simctl bootstatus "$simulator_id" -b
  printf '%s' "$simulator_id" > build/simulator-id.txt
  test_arguments=(test)
  if [[ -n "${XCODE_TEST_FILTER:-}" ]]; then
    test_arguments=()
    IFS=',' read -r -a selected_tests <<< "$XCODE_TEST_FILTER"
    for test_identifier in "${selected_tests[@]}"; do
      test_arguments+=("-only-testing:$test_identifier")
    done
    test_arguments+=(test)
  fi
  xcodebuild -project Moushaf.xcodeproj -scheme Moushaf \
    -destination "platform=iOS Simulator,id=$simulator_id,arch=$(uname -m)" \
    -derivedDataPath build/SimulatorDerivedData \
    -resultBundlePath build/TestResults.xcresult \
    CODE_SIGNING_ALLOWED=NO ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES "${test_arguments[@]}" 2>&1 | tee build/simulator-tests.log
  if [[ -n "${XCODE_TEST_FILTER:-}" ]]; then
    xcrun xcresulttool export attachments --path build/TestResults.xcresult --output-path build/attachments || true
    exit 0
  fi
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
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-sadi-verse
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/As-Sadi-50-36.png
  for page in 2 3 515 516 517 523 604; do
    xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
    xcrun simctl launch "$simulator_id" org.moushaf.ios "--uitest-page-$page"
    sleep 3
    xcrun simctl io "$simulator_id" screenshot "build/Page-$page.png"
  done
  xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-programme
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Programme.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-translation
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Traduction-49-12.png
  xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
  xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-progress
  sleep 3
  xcrun simctl io "$simulator_id" screenshot build/Progres.png
  for screen in Settings Appearance Colors Voice Bilan Bilan-Memorisation Bilan-Revisions Errors Signal Planning; do
    xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
    xcrun simctl launch "$simulator_id" org.moushaf.ios "--uitest-screen-$screen" --uitest-demo-data
    sleep 4
    xcrun simctl io "$simulator_id" screenshot "build/$screen.png"
  done
  for screen in masked annotation validation; do
    xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
    xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-page-2 "--uitest-$screen"
    sleep 4
    xcrun simctl io "$simulator_id" screenshot "build/Reader-$screen.png"
  done
  for stage in 1 2 3 4; do
    xcrun simctl terminate "$simulator_id" org.moushaf.ios || true
    xcrun simctl launch "$simulator_id" org.moushaf.ios --uitest-programme "--uitest-setup-step-$stage"
    sleep 3
    xcrun simctl io "$simulator_id" screenshot "build/Programme-Etape-$stage.png"
  done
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
