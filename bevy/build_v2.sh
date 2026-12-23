#!/bin/bash
# Round 2 (SPEC_V2) APKs: release profile, not debuggable, one ABI each. Output: out/v2/
#   bevy-vulkan-shadows.apk  bevy-vulkan-noshadows.apk  bevy-gles-shadows.apk  bevy-gles-noshadows.apk   (armeabi-v7a)
#   bevy-arm64.apk   (arm64-v8a, Vulkan, shadows; for its size)
# Not in the default list, not stock Bevy (wgpu-hal with the upstream descriptor pool fix, see patched/NOTICE):
#   bevy-vulkanpatched-shadows.apk  bevy-vulkanpatched-noshadows.apk   (armeabi-v7a)
#   ./build_v2.sh vulkanpatched-shadows vulkanpatched-noshadows
#   bevy-gles-allflowers-shadows.apk  bevy-gles-allflowers-noshadows.apk   a control that draws the flowers out of view too
#   ./build_v2.sh gles-allflowers-shadows gles-allflowers-noshadows
# Signed with Android's ordinary public debug key (~/.android/debug.keystore, password "android"); no other key.
# usage: ./build_v2.sh                          all five
#        ./build_v2.sh gles-shadows arm64 ...   only these
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/.cargo/bin:$PATH"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_NDK_ROOT="${ANDROID_NDK_ROOT:-$ANDROID_HOME/ndk/28.2.13676358}"
export CARGO_APK_RELEASE_KEYSTORE="$HOME/.android/debug.keystore"
export CARGO_APK_RELEASE_KEYSTORE_PASSWORD=android
# The APKs are built for size and speed; the desktop build keeps the quicker settings of Cargo.toml.
export CARGO_PROFILE_RELEASE_LTO=fat CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 CARGO_PROFILE_RELEASE_STRIP=true
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
[ $# -gt 0 ] || set -- vulkan-shadows vulkan-noshadows gles-shadows gles-noshadows arm64
mkdir -p out/v2
cargo metadata --locked --format-version 1 >/dev/null   # stops if Cargo.lock would change (cargo apk has no --locked)
for v in "$@"; do
  triple=armv7-linux-androideabi; dir=target; features=; flags=; crate=.
  case $v in
    vulkan-shadows) features=shadows ;;
    vulkan-noshadows) ;;
    # --cfg gles: see [features] in Cargo.toml. Its own target folder, because the flag recompiles every crate.
    gles-shadows) features=gles,shadows; flags="--cfg gles"; dir=target/gles ;;
    gles-noshadows) features=gles; flags="--cfg gles"; dir=target/gles ;;
    gles-allflowers-shadows) features=gles,shadows,allflowers; flags="--cfg gles"; dir=target/gles ;;
    gles-allflowers-noshadows) features=gles,allflowers; flags="--cfg gles"; dir=target/gles ;;
    arm64) features=shadows; triple=aarch64-linux-android ;;
    vulkanpatched-shadows) features=shadows; crate=patched; dir=target/patched ;;
    vulkanpatched-noshadows) crate=patched; dir=target/patched ;;
    *) echo "unknown variant $v"; exit 2 ;;
  esac
  if [ $crate = patched ]; then
    # Its own package (Cargo.toml and Cargo.lock in patched/), so that the stock builds cannot pick up the patch. Same sources;
    # only the variant name in the result differs.
    rm -rf patched/src patched/res; cp -R src res patched/
    sed -i '' 's/\\"variant\\":\\"{api}-{}\\"/\\"variant\\":\\"{api}patched-{}\\"/; s/"Bevy default features\. V-sync/"NOT STOCK: wgpu-hal 30.0.2 with wgpu PR 11397. Bevy default features. V-sync/' patched/src/lib.rs
    [ "$(diff src/lib.rs patched/src/lib.rs | grep -c '^>')" = 2 ] || { echo "the variant name was not set"; exit 1; }
    (cd patched; cargo metadata --locked --format-version 1 >/dev/null)
  fi
  start=$(date +%s)
  (cd $crate; env CARGO_TARGET_DIR="$OLDPWD/$dir" ${flags:+RUSTFLAGS="$flags"} \
    "$HEAVY" cargo apk build --lib --release --target "$triple" --no-default-features ${features:+--features "$features"})
  cp "$dir/release/apk/lantern_bevy.apk" "out/v2/bevy-$v.apk"
  echo "bevy-$v: $(($(date +%s) - start)) s, $(stat -f %z "out/v2/bevy-$v.apk") bytes"
done
