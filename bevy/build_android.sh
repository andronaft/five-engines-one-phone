#!/bin/bash
# Round 1 script; the round 2 (SPEC_V2) APKs come from build_v2.sh.
# Android APK with cargo-apk (NativeActivity, no Gradle). Output: out/lantern_bevy-<abi>.apk
# Signed with the tool's debug key (~/.android/debug.keystore); no release keys involved.
# usage: ./build_android.sh            -> arm64-v8a and armeabi-v7a, one APK each
#        TARGETS="aarch64-linux-android" ./build_android.sh
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/.cargo/bin:$PATH"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_NDK_ROOT="${ANDROID_NDK_ROOT:-$ANDROID_HOME/ndk/28.2.13676358}"
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
command -v cargo-apk >/dev/null || cargo install cargo-apk --locked
TARGETS="${TARGETS:-aarch64-linux-android armv7-linux-androideabi}"
mkdir -p out
for t in $TARGETS; do
  rustup target add "$t" >/dev/null
  case $t in aarch64*) abi=arm64-v8a ;; armv7*) abi=armeabi-v7a ;; *) abi=$t ;; esac
  start=$(date +%s)
  # dev profile with release flags (they were in Cargo.toml in round 1); cargo-apk signs it with the debug key.
  CARGO_PROFILE_DEV_OPT_LEVEL=3 CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_DEV_DEBUG_ASSERTIONS=false \
    CARGO_PROFILE_DEV_OVERFLOW_CHECKS=false CARGO_PROFILE_DEV_INCREMENTAL=false CARGO_PROFILE_DEV_LTO=fat \
    CARGO_PROFILE_DEV_CODEGEN_UNITS=1 CARGO_PROFILE_DEV_STRIP=true $HEAVY cargo apk build --lib --target "$t"
  end=$(date +%s)
  cp target/debug/apk/lantern_bevy.apk "out/lantern_bevy-$abi.apk"
  echo "$abi: $((end - start)) s, $(du -h "out/lantern_bevy-$abi.apk" | cut -f1)"
done
ls -la out/
