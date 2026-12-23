#!/bin/bash
# Release APKs (debug-signed: no signing config, as Flutter does by default) into flutter/out/.
# Builds one APK per ABI (armeabi-v7a, arm64-v8a) and one fat APK with both.
set -euo pipefail
cd "$(dirname "$0")"
FLUTTER=${FLUTTER:-$HOME/sdk/flutter-3.47.8/bin/flutter}
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
mkdir -p out
"$HEAVY" "$FLUTTER" build apk --release --split-per-abi --target-platform android-arm,android-arm64
cp build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk out/lantern_flutter-armeabi-v7a.apk
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk out/lantern_flutter-arm64-v8a.apk
"$HEAVY" "$FLUTTER" build apk --release --target-platform android-arm,android-arm64
cp build/app/outputs/flutter-apk/app-release.apk out/lantern_flutter-arm32+arm64.apk
ls -l out/*.apk | awk '{printf "%s %.2f MB\n", $NF, $5/1048576}'
