#!/bin/bash
# Round 2 (SPEC_V2): release APKs of the three.js entry, signed with Android's ordinary public debug key (~/.android/debug.keystore),
# not debuggable, WebView debugging off. Four APKs, all WebGL2 in the system WebView, no native libraries, so one APK fits every
# ABI (arm64-v8a, armeabi-v7a, x86, x86_64): there is no separate arm64 build.
#   out/v2/threejs-webgl2-shadows.apk            requestAnimationFrame loop, sun shadows on by day
#   out/v2/threejs-webgl2-noshadows.apk          same, shadow pass compiled out
#   out/v2/threejs-webgl2-uncapped-shadows.apk   MessageChannel loop that waits for the GPU (variant "uncapped")
#   out/v2/threejs-webgl2-uncapped-noshadows.apk
# usage: ./build_v2.sh [variant ...]   (variants: shadows noshadows uncapped-shadows uncapped-noshadows; default all four)
#        ./build_v2.sh culled-shadows culled-noshadows   round 3c: flowers out of view are skipped, patch by patch
set -euo pipefail
cd "$(dirname "$0")"
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
[ -n "${JAVA_HOME:-}" ] || ! [ -d /usr/local/opt/openjdk@17 ] || export JAVA_HOME=/usr/local/opt/openjdk@17
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
KS=$HOME/.android/debug.keystore
[ -f "$KS" ] || { echo "missing $KS"; exit 1; }
[ -d node_modules ] || $HEAVY npm install
[ -d android ] || $HEAVY npx cap add android

# Build setup, appended once to the generated Gradle files (guarded by a marker):
#  - Java 17 for every module (Capacitor 9 asks for 21; only JDK 17 is on this machine and nothing is installed)
#  - the release build signed with the ordinary Android debug key (public password "android"), not debuggable, no lint-vital pass
grep -q "JAVA17_OVERRIDE" android/build.gradle || cat >> android/build.gradle <<'GRADLE'

// JAVA17_OVERRIDE (engine study): build with the JDK 17 on this machine
subprojects {
    afterEvaluate { p ->
        if (p.hasProperty('android')) {
            p.android.compileOptions.sourceCompatibility = JavaVersion.VERSION_17
            p.android.compileOptions.targetCompatibility = JavaVersion.VERSION_17
        }
    }
}
GRADLE
grep -q "STUDY_V2_SIGNING" android/app/build.gradle || cat >> android/app/build.gradle <<'GRADLE'

// STUDY_V2_SIGNING (engine study round 2): release signed with Android's public debug key, nothing else
android {
    signingConfigs {
        studyDebugKey {
            storeFile file(System.getProperty('user.home') + '/.android/debug.keystore')
            storePassword 'android'
            keyAlias 'androiddebugkey'
            keyPassword 'android'
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.studyDebugKey
            debuggable false
        }
    }
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}
GRADLE

mkdir -p out/v2
VARIANTS=("$@"); [ ${#VARIANTS[@]} -gt 0 ] || VARIANTS=(shadows noshadows uncapped-shadows uncapped-noshadows)
for v in "${VARIANTS[@]}"; do
  export STUDY_CULLED=0
  case "$v" in
    shadows)            export STUDY_SHADOWS=1 STUDY_UNCAPPED=0 ;;
    noshadows)          export STUDY_SHADOWS=0 STUDY_UNCAPPED=0 ;;
    culled-shadows)     export STUDY_SHADOWS=1 STUDY_UNCAPPED=0 STUDY_CULLED=1 ;;
    culled-noshadows)   export STUDY_SHADOWS=0 STUDY_UNCAPPED=0 STUDY_CULLED=1 ;;
    uncapped-shadows)   export STUDY_SHADOWS=1 STUDY_UNCAPPED=1 ;;
    uncapped-noshadows) export STUDY_SHADOWS=0 STUDY_UNCAPPED=1 ;;
    *) echo "unknown variant $v"; exit 1 ;;
  esac
  echo "=== $v (shadows=$STUDY_SHADOWS uncapped=$STUDY_UNCAPPED)"
  rm -rf dist
  $HEAVY npm run build
  $HEAVY npx cap sync android
  (cd android && $HEAVY ./gradlew --no-daemon assembleRelease)
  apk=android/app/build/outputs/apk/release/app-release.apk
  out=out/v2/threejs-webgl2-$v.apk
  cp "$apk" "$out"
  "$BT/apksigner" verify --print-certs "$out" | head -3
  if "$BT/aapt2" dump badging "$out" | grep -q "application-debuggable"; then echo "ERROR: $out is debuggable"; exit 1; fi
  echo "native libraries in the APK: $(unzip -l "$out" | grep -c '\.so$' || true)"
  ls -l "$out"
done
