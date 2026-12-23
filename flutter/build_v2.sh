#!/bin/bash
# SPEC_V2 Android builds for the Flutter port (flutter_scene on Impeller), into out/v2/.
#   flutter-vulkan-shadows.apk / flutter-vulkan-noshadows.apk   armeabi-v7a, RELEASE, signed with Flutter's default debug key
#   flutter-opengles-shadows.apk / flutter-opengles-noshadows.apk armeabi-v7a, PROFILE (see below)
#   flutter-arm64.apk                                           arm64-v8a, RELEASE, Vulkan, shadows
# Why OpenGLES is a PROFILE build: the manifest key io.flutter.embedding.android.ImpellerBackend ("vulkan" | "opengles") is
# read by the engine only when FLUTTER_RELEASE is not defined (engine/src/flutter/shell/platform/android/flutter_main.cc,
# SelectedRenderingAPI: "Debug/Profile only functionality"). A release APK always autoselects (Vulkan, falling back to
# OpenGLES when Vulkan is unusable), so the only way to FORCE OpenGLES is a profile (AOT, no JIT) build.
# Shadows are a compile-time switch (--dart-define=SHADOWS); the backend goes into the manifest through env IMPELLER_BACKEND
# (android/app/build.gradle.kts manifestPlaceholders). Run: ./build_v2.sh
set -euo pipefail
cd "$(dirname "$0")"
FLUTTER=${FLUTTER:-$HOME/sdk/flutter-3.47.8/bin/flutter}
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
OUT=out/v2
mkdir -p "$OUT"

build() { # name mode(release|profile) abi(android-arm|android-arm64) backend shadows(true|false)
  local name=$1 mode=$2 abi=$3 backend=$4 shadows=$5
  IMPELLER_BACKEND=$backend "$HEAVY" "$FLUTTER" build apk --$mode --target-platform $abi \
    --dart-define=SHADOWS=$shadows --dart-define=VARIANT=${name%.apk} --dart-define=BACKEND_REQUESTED=$backend --dart-define=CULLED=${CULLED:-false}
  local src=build/app/outputs/flutter-apk/app-$mode.apk
  cp "$src" "$OUT/$name"
}

if [ "${1:-}" = culled ]; then # round 3c: flowers out of view are skipped, one by one
  CULLED=true build flutter-vulkan-culled-shadows.apk   release android-arm vulkan true
  CULLED=true build flutter-vulkan-culled-noshadows.apk release android-arm vulkan false
  exit 0
fi
build flutter-vulkan-shadows.apk    release android-arm   vulkan   true
build flutter-vulkan-noshadows.apk  release android-arm   vulkan   false
# Round 2b: forced Vulkan needs a profile build too. (flutter-release-*.apk are copies of the former flutter-vulkan-*.apk: they are
# release builds that autoselect, and on a Mali-G52 phone they fall back to OpenGLES; the copy is done by hand, not rebuilt.)
build flutter-profilevulkan-shadows.apk   profile android-arm vulkan   true
build flutter-profilevulkan-noshadows.apk profile android-arm vulkan   false
build flutter-opengles-shadows.apk  profile android-arm   opengles true
build flutter-opengles-noshadows.apk profile android-arm  opengles false
build flutter-arm64.apk             release android-arm64 vulkan   true
ls -l "$OUT"/*.apk | awk '{printf "%s %d bytes %.2f MiB\n", $NF, $5, $5/1048576}'
