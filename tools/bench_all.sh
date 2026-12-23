#!/bin/bash
# The fair desktop re-run: every engine's 60 s bench, one after another, on the same machine state.
# It refuses to start while the screen is locked, and it logs the load average and the CPU idle share before and
# after each run, so a noisy run can be spotted. Keep every bench window in front: macOS stops drawing a covered
# window (Flutter then logs "hidden" lifecycle events and stalls of many seconds).
# Close the emulators, Xcode and other builds first. Results: results/rerun-<date>/<engine>-macos.json + load.txt
# usage: [SKIP_BUILD=1] tools/bench_all.sh [engine ...]
#   default: godot threejs threejs-vsync bevy flutter defold.   SKIP_BUILD=1 reuses the Godot and Flutter apps.
set -uo pipefail
cd "$(dirname "$0")/.."
if ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked | grep -q true; then
  echo "The screen is locked: unlock it and keep it awake (caffeinate) before benching."; exit 1
fi
OUT=results/rerun-$(date +%Y%m%d-%H%M); mkdir -p "$OUT"
ENGINES=("$@"); [ ${#ENGINES[@]} -eq 0 ] && ENGINES=(godot threejs threejs-vsync bevy flutter defold)
state() { echo "load $(uptime | sed 's/.*load averages*: //'), $(top -l 2 -n 0 -s 2 | grep 'CPU usage' | tail -1 | grep -oE '[0-9.]+% idle')"; }
for e in "${ENGINES[@]}"; do
  dir=$e; args=(); json=$e-macos.json
  case "$e" in
  threejs) json=threejs-macos-chrome.json ;;
  threejs-vsync) dir=threejs; args=(vsync); json=threejs-macos-chrome-vsync.json ;;
  flutter) [ "${SKIP_BUILD:-0}" = 1 ] && args=(--no-build) ;;
  esac
  sleep 15   # let the previous run's processes go away
  echo "== $e  before: $(state)" | tee -a "$OUT/load.txt"
  touch "$OUT/.start"
  SKIP_EXPORT=${SKIP_BUILD:-0} caffeinate -d -i "./$dir/bench.sh" ${args[@]+"${args[@]}"} > "$OUT/$e.log" 2>&1
  echo "   exit $?  after: $(state)" | tee -a "$OUT/load.txt"
  # Copy only a result this run wrote, never a stale one.
  if [ "results/$json" -nt "$OUT/.start" ]; then cp "results/$json" "$OUT/"; else echo "   NO NEW RESULT for $e" | tee -a "$OUT/load.txt"; fi
done
rm -f "$OUT/.start"
echo "results in $OUT"
