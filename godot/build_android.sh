#!/bin/bash
# Builds the Android APKs of the Godot entry into out/ (no Gradle: Godot's prebuilt templates).
#  - out/godot-study-debug.apk                 debug, armeabi-v7a + arm64-v8a, signed with the editor's debug keystore
#  - out/godot-study-arm64-debug.apk           debug, arm64-v8a only
#  - out/godot-study-release.apk               release template, signed only if a release keystore is configured
#  - out/godot-study-release-unsigned.apk      release template, unsigned (cannot be installed; for size only)
#  - out/godot-study-arm64-release-unsigned.apk
# No signing keys are created or read by this script.
set -uo pipefail
cd "$(dirname "$0")"
if [ -z "${IN_HEAVY:-}" ]; then
  IN_HEAVY=1 exec ../tools/queue.sh "$PWD/build_android.sh" "$@"
fi
mkdir -p out
run() { # preset, mode, path
  local t0=$(python3 -c 'import time; print(time.time())')
  godot --headless --path . "--export-$2" "$1" "$3" > "out/export-$(basename "$3" .apk).log" 2>&1
  local st=$?
  local t1=$(python3 -c 'import time; print(time.time())')
  if [ $st -eq 0 ] && [ -f "$3" ]; then
    printf "%-44s %7.1f MB  %5.1f s\n" "$3" "$(python3 -c "import os; print(os.path.getsize('$3')/1048576)")" "$(python3 -c "print($t1-$t0)")"
  else
    printf "%-44s FAILED (exit %d, see out/export-%s.log)\n" "$3" $st "$(basename "$3" .apk)"
  fi
}
run "Android" debug out/godot-study-debug.apk
run "Android arm64" debug out/godot-study-arm64-debug.apk
run "Android" release out/godot-study-release.apk
run "Android unsigned" release out/godot-study-release-unsigned.apk
run "Android unsigned arm64" release out/godot-study-arm64-release-unsigned.apk
