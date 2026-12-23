#!/bin/bash
# 60 s desktop bench of the Godot entry (SPEC.md): exports a macOS release build, runs it at 1280x720 with
# vsync off, samples the process RSS every 0.25 s and writes ../results/godot-macos.json.
# usage: ./bench.sh            (SKIP_EXPORT=1 ./bench.sh reuses out/macos)
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${IN_HEAVY:-}" ]; then
  IN_HEAVY=1 exec ../tools/queue.sh "$PWD/bench.sh" "$@"
fi
APP=out/macos/LanternPlanetGodot.app
mkdir -p out/macos ../results
if [ "${SKIP_EXPORT:-0}" != 1 ]; then
  godot --headless --path . --export-release "macOS" "$APP" > out/export-macos.log 2>&1
fi
BIN=$(ls "$APP"/Contents/MacOS/* | head -1)
RAW=out/bench-macos-raw.json
rm -f "$RAW"
load_start=$(sysctl -n vm.loadavg)
start_ms=$(python3 -c 'import time; print(int(time.time() * 1000))')
"$BIN" -- --out="$PWD/$RAW" --frames="$PWD/out/bench-macos-frames.csv" > out/bench-macos.log 2>&1 &
pid=$!
peak=0; last=0
while kill -0 "$pid" 2>/dev/null; do
  rss=$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ' || true)
  if [ -n "$rss" ]; then
    last=$rss
    [ "$rss" -gt "$peak" ] && peak=$rss
  fi
  sleep 0.25
done
wait "$pid" || true
load_end=$(sysctl -n vm.loadavg)
python3 - "$RAW" "$start_ms" "$peak" "$last" "$load_start" "$load_end" <<'PY'
import json, re, sys
raw, start_ms, peak, last, l0, l1 = sys.argv[1:]
d = json.load(open(raw))
log = open("out/bench-macos.log").read()
m = re.search(r"FIRST_FRAME_UNIX_MS (\d+)", log)
d["mem_mb_engine"] = d["mem_mb"]
d["mem_mb"] = {"peak": round(int(peak) / 1024, 1), "end": round(int(last) / 1024, 1),
               "source": "process RSS (ps), sampled every 0.25 s by bench.sh"}
d["startup_ms_engine_clock"] = d["startup_ms"]
if m:
    d["startup_ms"] = int(m.group(1)) - int(start_ms)
    d["startup_source"] = "bench.sh launch to the first frame drawn (wall clock)"
d["machine_load"] = {"start": l0.strip("{} "), "end": l1.strip("{} ")}
d["build"] = "macOS export, release template, arm64, ad-hoc signed"
json.dump(d, open("../results/godot-macos.json", "w"), indent=2)
print(json.dumps({k: d[k] for k in ("frames", "frame_ms", "startup_ms", "world_mesh_ms", "dig_latency", "mem_mb")}))
PY
