#!/bin/bash
# Bundles debug APKs with bob.jar into out/: arm64 only, and arm64 + armv7 (32-bit).
# No keystore is passed, so bob signs with a generated debug key. Usage: ./build_android.sh [debug|release]
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
DEFOLD=${DEFOLD_HOME:-$HOME/dev-tools/defold-1.14.2}
JAVA=${DEFOLD_JAVA:-$DEFOLD/Defold.app/Contents/Resources/packages/jdk-25.0.4.1+1/bin/java}
VARIANT=${1:-debug}
cd "$DIR"
build() { # <name> <architectures>
  local name=$1 archs=$2 start
  rm -rf "out/android-$name"; mkdir -p "out/android-$name"
  start=$(python3 -c 'import time; print(time.time())')
  "$JAVA" -jar "$DEFOLD/bob.jar" --root "$DIR" --platform arm64-android --architectures "$archs" \
    --variant "$VARIANT" --bundle-format apk --bundle-output "out/android-$name" build bundle \
    > "out/build-android-$name.log" 2>&1 || { tail -40 "out/build-android-$name.log"; return 1; }
  local apk; apk=$(find "out/android-$name" -name '*.apk' | head -1)
  cp "$apk" "out/lantern-defold-$name-$VARIANT.apk"
  echo "APK $name $(stat -f %z "out/lantern-defold-$name-$VARIANT.apk") bytes, $(python3 -c "import time; print(round(time.time()-$start,1))") s"
}
build arm64 arm64-android
build arm64-armv7 arm64-android,armv7-android
