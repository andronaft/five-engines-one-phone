#!/bin/bash
# Builds the Capacitor Android debug APK into threejs/out/ (Gradle's own debug key; no signing keys involved).
set -euo pipefail
cd "$(dirname "$0")"
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
[ -n "${JAVA_HOME:-}" ] || ! [ -d /usr/local/opt/openjdk@17 ] || export JAVA_HOME=/usr/local/opt/openjdk@17
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
[ -d node_modules ] || $HEAVY npm install
$HEAVY npm run build
[ -d android ] || $HEAVY npx cap add android
# Capacitor 9 asks for Java 21 (source/target 21); this machine has JDK 17 only and nothing new is downloaded.
# Capacitor's Java code compiles at level 17, so every module is set back to 17 after it is configured.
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
$HEAVY npx cap sync android
(cd android && $HEAVY ./gradlew --no-daemon assembleDebug)
mkdir -p out
cp android/app/build/outputs/apk/debug/app-debug.apk out/lantern-threejs-debug.apk
ls -l out/lantern-threejs-debug.apk
unzip -l out/lantern-threejs-debug.apk | grep -E '\.so$' || echo "no native .so libraries in the APK (pure Java/Kotlin + WebView): any ABI"
