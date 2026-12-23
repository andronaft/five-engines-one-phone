#!/bin/bash
# SPEC_V2 release APKs of the Godot entry, no Gradle (Godot's prebuilt android_release.apk template):
#   out/v2/godot-vulkan-shadows.apk      Mobile renderer (Vulkan), armeabi-v7a, sun shadows
#   out/v2/godot-vulkan-noshadows.apk    same, shadow switch off
#   out/v2/godot-gles-shadows.apk        Compatibility renderer (OpenGL ES 3), armeabi-v7a, sun shadows
#   out/v2/godot-gles-noshadows.apk
#   out/v2/godot-arm64.apk               Mobile renderer, arm64-v8a only, shadows (size only)
# Shadows on/off is a custom feature tag of the export preset ("shadows" / "noshadows", read by OS.has_feature).
# The renderer is rendering/renderer/rendering_method.mobile in project.godot: set per build, restored at the end.
# Signing: only Android's ordinary public debug key ~/.android/debug.keystore (androiddebugkey / android).
# usage: ./build_v2.sh   (runs itself through ../tools/queue.sh)
set -uo pipefail
cd "$(dirname "$0")"
if [ -z "${IN_HEAVY:-}" ]; then
  IN_HEAVY=1 exec ../tools/queue.sh "$PWD/build_v2.sh" "$@"
fi
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/.android/debug.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
mkdir -p out/v2
cp project.godot out/v2/project.godot.orig
trap 'cp out/v2/project.godot.orig project.godot' EXIT

set_renderer() { # mobile | gl_compatibility
  python3 - "$1" <<'PY'
import re, sys
p = open("project.godot").read()
p = re.sub(r'(?m)^renderer/rendering_method\.mobile=.*$', 'renderer/rendering_method.mobile="%s"' % sys.argv[1], p)
open("project.godot", "w").write(p)
PY
  grep -n 'rendering_method' project.godot
}
run() { # preset, output
  local t0 t1
  t0=$(python3 -c 'import time; print(time.time())')
  godot --headless --path . --export-release "$1" "$2" > "out/v2/export-$(basename "$2" .apk).log" 2>&1
  local st=$?
  t1=$(python3 -c 'import time; print(time.time())')
  if [ $st -eq 0 ] && [ -f "$2" ]; then
    printf "%-38s %7.2f MB  %5.1f s\n" "$2" "$(python3 -c "import os; print(os.path.getsize('$2')/1048576)")" "$(python3 -c "print($t1-$t0)")"
  else
    printf "%-38s FAILED (exit %d, see out/v2/export-%s.log)\n" "$2" $st "$(basename "$2" .apk)"
  fi
}

if [ "${1:-}" = ownlight ]; then # control variant, own_light.gd
  set_renderer gl_compatibility
  run "v2 ownlight" out/v2/godot-glesown-noshadows.apk
  exit 0
fi
if [ "${1:-}" = culled ]; then # round 3c: the flowers in 96 MultiMeshes, so that Godot skips the ones out of view
  set_renderer gl_compatibility
  run "v2 culled shadows"   out/v2/godot-gles-culled-shadows.apk
  run "v2 culled noshadows" out/v2/godot-gles-culled-noshadows.apk
  run "v2 ownlight culled"  out/v2/godot-glesown-culled-noshadows.apk
  exit 0
fi
if [ "${1:-}" = vulkan-culled ]; then # round 3d: Vulkan with and without frame pacing, flowers out of view skipped; into a folder of its own
  mkdir -p out/v3d
  set_renderer mobile
  run "v2 culled shadows" out/v3d/godot-vulkan-culled-shadows.apk
  python3 - <<'PY'
p = open("project.godot").read()
assert "[display]\n" in p
open("project.godot", "w").write(p.replace("[display]\n", "[display]\n\nwindow/frame_pacing/android/enable_frame_pacing=false\n", 1))
PY
  grep -n frame_pacing project.godot
  run "v2 culled shadows" out/v3d/godot-vulkannopacing-culled-shadows.apk
  exit 0
fi
if [ "${1:-}" = nopacing ]; then # control variant: Vulkan without Android's frame pacing (Swappy), which Godot turns on by itself
  set_renderer mobile
  python3 - <<'PY'
p = open("project.godot").read()
assert "[display]\n" in p
open("project.godot", "w").write(p.replace("[display]\n", "[display]\n\nwindow/frame_pacing/android/enable_frame_pacing=false\n", 1))
PY
  grep -n frame_pacing project.godot
  run "v2 shadows"   out/v2/godot-vulkannopacing-shadows.apk
  run "v2 noshadows" out/v2/godot-vulkannopacing-noshadows.apk
  exit 0
fi
set_renderer mobile
run "v2 shadows"   out/v2/godot-vulkan-shadows.apk
run "v2 noshadows" out/v2/godot-vulkan-noshadows.apk
run "v2 arm64"     out/v2/godot-arm64.apk
set_renderer gl_compatibility
run "v2 shadows"   out/v2/godot-gles-shadows.apk
run "v2 noshadows" out/v2/godot-gles-noshadows.apk
echo "project.godot restored:"; cp out/v2/project.godot.orig project.godot; grep -n 'rendering_method' project.godot
