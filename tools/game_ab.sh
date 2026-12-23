#!/bin/bash
# Lanternroot 3D itself, three debug builds of one commit, three runs each in turns, screen held at 90 Hz.
#   tools/game_ab.sh <serial> <folder with gl.apk, vk.apk, vknp.apk> <out folder>
# Stops at any question of Play Protect: the owner's permission is for the study's apps only, not for the game.
cd "$(dirname "$0")/.." || exit 1
P=$1 IN=$2 OUT=$3 D=../_tools/device.sh N=lanternroot-3d ADB=$HOME/Library/Android/sdk/platform-tools/adb
back() { tools/refresh_90.sh "$P" off; $D give phone $N; }
trap 'back; exit 1' INT TERM
hz() { "$ADB" -s "$P" shell dumpsys display | grep -m1 mActiveSfDisplayMode= | grep -oE "(peakR|r)efreshRate=[0-9.]+" | head -1; }
for r in 1 2 3; do
  $D take phone $N || exit 1
  tools/refresh_90.sh "$P" on || { back; exit 1; }
  for v in gl vk vknp; do
    grep -q 'BENCH done' "$OUT/$v$r/log.txt" 2>/dev/null && continue
    echo "== $v $r $(date +%T) $(hz)"
    APK=$IN/$v.apk ../lanternroot-3d/tools/phone_bench.sh "$P" "$OUT/$v$r" & B=$!
    while kill -0 $B 2>/dev/null; do
      if "$ADB" -s "$P" shell dumpsys window 2>/dev/null | grep mCurrentFocus | grep -q PlayProtectDialogs; then
        echo "ASK THE OWNER: Play Protect asks about the game"; pkill -P $B; kill $B; back; exit 2
      fi
      grep -q 'BENCH start' "$OUT/$v$r/log.txt" 2>/dev/null && break   # installed and running: leave the phone alone
      sleep 4
    done
    while kill -0 $B 2>/dev/null && ! grep -q 'BENCH done' "$OUT/$v$r/log.txt" 2>/dev/null; do sleep 1; done
    echo "at the end: $(hz)"
    wait $B
  done
  back; sleep 10
done
echo GAME AB FINISHED
