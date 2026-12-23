#!/bin/bash
# Runs each engine's arm64 APK on one Android emulator, one after another, and writes to results/emulator/<label>/:
#   <engine>.txt   APK, cold start (am start -W), PSS every 10 s, first frame, and the bench line from logcat
#   <engine>_t{6,28,50}.png   screenshots 6, 28 and 50 s after the first frame: the same moments in every engine
# "First frame" and "world complete" are logcat times minus the launch time, on the device clock, for every engine.
# The emulator draws with SwiftShader (no GPU): it is a slow device, not a phone. All apps are landscape.
# usage: tools/emu_run.sh <emulator-serial> <label> [engine ...]   (take the emulator with _tools/emulator.sh first)
set -uo pipefail
SER=${1:?emulator serial, e.g. emulator-5556}; LABEL=${2:?label, e.g. run2}; shift 2
# ABI=32 installs the 32-bit (armeabi-v7a) builds: for the moto e15, taken with _tools/device.sh first.
ABI=${ABI:-64}
case "$SER" in emulator-*) ;; *) [ "$ABI" = 32 ] || { echo "a phone needs ABI=32"; exit 2; } ;; esac
cd "$(dirname "$0")/.."
OUT=results/${KIND:-emulator}/$LABEL; mkdir -p "$OUT"
ADB=~/Library/Android/sdk/platform-tools/adb
# Other sessions on this machine sometimes restart the adb server in the middle of a run: try again.
a() { local i; for i in 1 2 3 4; do "$ADB" -s "$SER" "$@" && return 0; "$ADB" -s "$SER" get-state >/dev/null 2>&1 && return 1; sleep 2; done; return 1; }
info() {   # engine -> "apk package" (bash 3 on macOS has no associative arrays)
  if [ "$ABI" = 32 ]; then case "$1" in
    godot) echo "godot/out/godot-study-debug.apk com.dredev.enginestudy.godot"; return ;;
    godotgl) echo "godot/out/godot-study-gl-debug.apk com.dredev.enginestudy.godot"; return ;;   # the same demo with --rendering-method gl_compatibility
    bevy) echo "bevy/out/lantern_bevy-armeabi-v7a.apk com.lanternroot.enginestudy.bevy"; return ;;
    flutter) echo "flutter/out/lantern_flutter-armeabi-v7a.apk dev.lanternroot.lantern_flutter"; return ;;
    defold) echo "defold/out/lantern-defold-arm64-armv7-debug.apk com.dredev.enginestudy.defold"; return ;;
  esac; fi
  case "$1" in
    godot) echo "godot/out/godot-study-arm64-debug.apk com.dredev.enginestudy.godot" ;;
    threejs) echo "threejs/out/lantern-threejs-debug.apk study.lanternplanet.threejs" ;;
    bevy) echo "bevy/out/lantern_bevy-arm64-v8a.apk com.lanternroot.enginestudy.bevy" ;;
    flutter) echo "flutter/out/lantern_flutter-arm64-v8a.apk dev.lanternroot.lantern_flutter" ;;
    defold) echo "defold/out/lantern-defold-arm64-debug.apk com.dredev.enginestudy.defold" ;;
  esac
}
ENGINES=("$@"); [ ${#ENGINES[@]} -eq 0 ] && ENGINES=(godot threejs bevy flutter defold)
for e in "${ENGINES[@]}"; do
  f="$OUT/$e.txt"; set -- $(info "$e"); apk=$1; pkg=$2
  echo "apk $apk $(stat -f %z "$apk") bytes" > "$f"
  for i in 1 2 3; do a install -r --no-streaming "$apk" >> "$f" 2>&1; a shell pm path "$pkg" | grep -q package && break; sleep 3; done; a shell pm path "$pkg" | grep -q package || { echo "install failed" | tee -a "$f"; continue; }
  act=$(a shell cmd package resolve-activity --brief "$pkg" | tail -1 | tr -d '\r')
  a shell input keyevent KEYCODE_HOME; sleep 3
  a logcat -c
  launch=$(a shell date +%s.%N | tr -d '\r' | cut -c1-14)
  echo "host load $(uptime | sed 's/.*averages*: //')" >> "$f"
  a shell am start -W -n "$act" >> "$f" 2>&1
  first=
  for i in $(seq 1 60); do
    first=$(a logcat -d -v epoch | grep -E 'FIRST_FRAME( |_SINCE_INIT)' | head -1 | awk '{print $1}')
    [ -n "$first" ] && break; sleep 0.5
  done
  host0=$(date +%s)
  [ -z "$first" ] && echo "no FIRST_FRAME line in 30 s" >> "$f"
  shots=" 6 28 50 "
  while :; do
    t=$(( $(date +%s) - host0 ))
    [ -z "$(a shell pidof "$pkg" | tr -d '\r')" ] && { echo "process ended at $t s" >> "$f"; break; }
    for s in $shots; do if [ "$t" -ge "$s" ]; then a exec-out screencap -p > "$OUT/${e}_t$s.png"; shots=${shots/ $s / }; echo "shot $s at $t" >> "$f"; fi; done
    if [ $((t % 10)) -eq 9 ]; then echo "t=${t}s $(a shell dumpsys meminfo "$pkg" | grep -E 'TOTAL PSS' | head -1 | tr -s ' ')" >> "$f"; fi
    [ "$t" -ge 40 ] && a logcat -d | grep -qE 'BENCH_JSON|BENCH_RESULT|RESULT_JSON|BENCH_PART_END' && break
    [ "$t" -ge 85 ] && { echo "no result line in 85 s" >> "$f"; break; }
    [ -z "$(a shell pidof "$pkg" | tr -d '\r')" ] && { echo "process ended at $t s" >> "$f"; break; }
    sleep 1
  done
  { echo "launch $launch"; a logcat -d -v epoch | grep -E 'BENCH_JSON|BENCH_RESULT|RESULT_JSON|BENCH_PART|FIRST_FRAME|WORLD|FATAL|SIGSEGV|panicked|flutter *:.*(Error|Exception)' | head -60; } >> "$f"
  # Defold writes its result into its own folder; on the phone its prints do not reach logcat.
  [ "$e" = defold ] && a shell "run-as $pkg sh -c 'find . -name \"defold-*.json\" | head -1 | xargs cat'" | sed 's/^/RESULT_JSON /' >> "$f"
  # Nothing found: keep the app's own last log lines, they say why.
  grep -qE 'BENCH_JSON|BENCH_RESULT|RESULT_JSON|BENCH_PART_END' "$f" || { echo "--- log of $pkg"; a logcat -d -v epoch | grep -iE "$pkg|panicked|wgpu|vulkan|mali|defold|RustStd|AndroidRuntime|DEBUG *:" | tail -120; } | cut -c1-600 >> "$f"
  a shell am force-stop "$pkg"; a uninstall "$pkg" >/dev/null 2>&1
  echo "done $e"
done
