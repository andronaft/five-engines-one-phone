#!/bin/bash
# Round 2 builds (SPEC_V2.md). Everything is built offline with bob.jar; no native extensions, no build server.
# usage: ./build_v2.sh [android|vulkan|macos|web] ...      default: android vulkan
#   android  out/v2/defold-{shadows,noshadows}.apk (armeabi-v7a), out/v2/defold-arm64.apk (arm64-v8a, shadows)
#   vulkan   out/v2/defold-vulkan-{shadows,noshadows}.apk (armeabi-v7a): the same with an empty VkQuality database
#   allflowers  out/v2/defold-allflowers-{shadows,noshadows}.apk (armeabi-v7a): a control that draws the flowers out of view too
#   macos    out/v2/macos-{shadows,noshadows}/LanternDefold.app (release, for bench.sh)
#   web      out/v2/web-{shadows,noshadows}/ (debug, WebGL2: the OpenGL ES code path, for tools/shots.mjs)
# All APKs are release builds, not debuggable, signed with the debug key bob makes (debug.keystore, git-ignored).
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
DEFOLD=${DEFOLD_HOME:-$HOME/dev-tools/defold-1.14.2}
JAVA=${DEFOLD_JAVA:-$DEFOLD/Defold.app/Contents/Resources/packages/jdk-25.0.4.1+1/bin/java}
WORK="$DIR/build/v2"
OUT="$DIR/out/v2"
mkdir -p "$WORK" "$OUT"
cd "$DIR"

# A staging copy of the project per variant; only the switches differ.
stage() { # <variant> <api>  -> prints the folder
  local shadows=1 s="$WORK/$1-$2"
  [ "$1" = noshadows ] && shadows=0
  mkdir -p "$s"
  rsync -a --delete --exclude /build --exclude /out --exclude /.internal --exclude /tools --exclude '*.md' --exclude '*.sh' "$DIR/" "$s/"
  sed -i '' "s/^#define SHADOWS .*/#define SHADOWS $shadows/" "$s/materials/variant.glsl"
  sed -i '' "s/^shadows = .*/shadows = $shadows/" "$s/game.project"
  if [ $shadows = 0 ]; then # the shader has no shadow_map then, so the materials must not name one
    for m in terrain keeper flower; do perl -0pi -e 's/samplers \{.*?\n\}\n//s' "$s/materials/$m.material"; done
  fi
  if [ "$2" = vulkan ]; then
    # The engine asks Google's VkQuality library whether this phone should use Vulkan. With an unreadable database the
    # library fails to start and the engine then allows Vulkan ("VkQuality initialization failed, allowing Vulkan").
    printf 'none' > "$s/none.vkq"
    sed -i '' 's#^\[android\]#[android]\nvkquality_database = /none.vkq#' "$s/game.project"
  fi
  if [ "$2" = allflowers ]; then
    sed -i '' 's/render.draw(self.p_flower, { frustum = frustum, constants = self.cb })/render.draw(self.p_flower, { constants = self.cb })/' "$s/render/bench.render_script"
    grep -q 'p_flower, { constants' "$s/render/bench.render_script" || { echo "the flowers are still culled" >&2; exit 1; }
  fi
  echo "$s"
}

bob() { # <stage folder> <log name> <bob arguments...>
  local s=$1 log="$WORK/$2.log"; shift 2
  "$JAVA" -jar "$DEFOLD/bob.jar" --root "$s" "$@" build bundle > "$log" 2>&1 || { tail -40 "$log"; exit 1; }
}

apk() { # <variant> <api> <architecture> <name>
  local s b
  s=$(stage "$1" "$2"); b="$WORK/bundle-$4"
  rm -rf "$b"; mkdir -p "$b"
  # one debug key for all APKs (bob makes debug.keystore when there is none), so they install over each other
  bob "$s" "$4" --platform arm64-android --architectures "$3" --variant release --bundle-format apk --bundle-output "$b"
  [ -f "$DIR/debug.keystore" ] || cp "$s/debug.keystore" "$s/debug.keystore.pass.txt" "$DIR/"
  cp "$(find "$b" -name '*.apk' | head -1)" "$OUT/$4.apk"
  echo "APK out/v2/$4.apk $(stat -f %z "$OUT/$4.apk") bytes"
}

[ $# -eq 0 ] && set -- android vulkan
for what in "$@"; do
  case "$what" in
  android)
    apk shadows gles armv7-android defold-shadows
    apk noshadows gles armv7-android defold-noshadows
    apk shadows gles arm64-android defold-arm64 ;;
  vulkan)
    apk shadows vulkan armv7-android defold-vulkan-shadows
    apk noshadows vulkan armv7-android defold-vulkan-noshadows ;;
  allflowers)
    apk shadows allflowers armv7-android defold-allflowers-shadows
    apk noshadows allflowers armv7-android defold-allflowers-noshadows ;;
  macos)
    for v in shadows noshadows; do
      mkdir -p "$OUT/macos-$v"
      bob "$(stage $v gles)" "macos-$v" --platform arm64-macos --architectures arm64-macos --variant release --bundle-output "$OUT/macos-$v"
    done ;;
  web)
    for v in shadows noshadows; do
      mkdir -p "$OUT/web-$v"
      bob "$(stage $v gles)" "web-$v" --platform wasm-web --architectures wasm-web --variant debug --bundle-output "$OUT/web-$v"
    done ;;
  *) echo "unknown target $what"; exit 1 ;;
  esac
done
