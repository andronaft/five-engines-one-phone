#!/bin/bash
# Runs the 60 s bench on macOS from a release build (SPEC_V2 output) and writes results_v2/flutter-macos.json.
# usage: ./bench.sh [--no-build]   (SHOT_DIR=dir ./bench.sh --no-build  also saves pictures at 6, 28 and 50 s; not for timing runs)
set -euo pipefail
cd "$(dirname "$0")"
FLUTTER=${FLUTTER:-$HOME/sdk/flutter-3.47.8/bin/flutter}
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
if [ "${1:-}" != "--no-build" ]; then
  "$HEAVY" "$FLUTTER" build macos --release
fi
APP=build/macos/Build/Products/Release/lantern_flutter.app
mkdir -p results_v2
OUT=$(pwd)/results_v2/flutter-macos.json
LOG=$(mktemp -t flutter-bench).log
DEVICE="$(sysctl -n machdep.cpu.brand_string), $(($(sysctl -n hw.memsize) / 1073741824)) GB, macOS $(sw_vers -productVersion)"
rm -f "$OUT"
LOAD_BEFORE=$(sysctl -n vm.loadavg)
# Launch with `open` so the window is activated and on screen: started as a bare binary the window
# stays in the background, macOS reports it occluded and Flutter stops producing frames.
open -n -W --stdout "$LOG" --stderr "$LOG" \
  --env LAUNCH_EPOCH_MS="$(python3 -c 'import time; print(int(time.time()*1000))')" \
  --env BENCH_OUT="$OUT" --env BENCH_DEVICE="$DEVICE" ${SHOT_DIR:+--env SHOT_DIR="$SHOT_DIR"} "$APP" || true
grep -E '^(FIRST_FLUTTER_FRAME|FIRST_FRAME|WORLD|STUDY_)' "$LOG" | cut -c1-200 || true
if [ -s "$OUT" ]; then
  # Record how busy the machine was: other builds running at the same time distort frame times.
  python3 - "$OUT" "$LOAD_BEFORE" "$(sysctl -n vm.loadavg)" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d.setdefault('extra', {})['loadavg_before'] = sys.argv[2].strip('{} ')
d['extra']['loadavg_after'] = sys.argv[3].strip('{} ')
json.dump(d, open(p, 'w'), indent=2); open(p, 'a').write('\n')
PY
  echo "wrote $OUT"
  python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print({k: d[k] for k in ('all','day','night','dig','dig_latency','dig_latency_raster','triangles','build_ms','raster_ms','size','api','tick_matched')})" "$OUT"
else
  echo "no result; log: $LOG"; tail -40 "$LOG"; exit 1
fi
