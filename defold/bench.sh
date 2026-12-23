#!/bin/bash
# Round 2 desktop check: runs the macOS release build (Metal) for one or more scene minutes and joins the STUDY_RESULT parts.
# usage: ./bench.sh [shadows|noshadows] [minutes]    (SKIP_BUILD=1 reuses the app)
# -> out/v2/macos-<variant>.log and out/v2/macos-<variant>-minute<n>.json. The phone numbers are the ones that count.
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
V=${1:-shadows}; MIN=${2:-1}
cd "$DIR"
[ "${SKIP_BUILD:-0}" = 1 ] || ./build_v2.sh macos
LOG="$DIR/out/v2/macos-$V.log"
rm -f "$LOG"
cd out/v2 # not from the project folder: the engine prefers a build/default/ in the current folder to its own bundle
STUDY_LOG="$LOG" STUDY_MINUTES=$MIN "./macos-$V/LanternDefold.app/Contents/MacOS/LanternDefold"
python3 - "$LOG" "$DIR/out/v2/macos-$V" <<'PY'
import json, re, sys
minutes = {}
for line in open(sys.argv[1]):
    m = re.match(r"STUDY_RESULT (\d+) (\d+)/(\d+) (.*)", line.rstrip("\n"))
    if m: minutes.setdefault(int(m[1]), []).append(m[4])
    assert len(line) < 900, len(line)
for n, parts in minutes.items():
    d = json.loads("".join(parts))
    json.dump(d, open(f"{sys.argv[2]}-minute{n}.json", "w"), indent=1)
    print(json.dumps({k: v for k, v in d.items() if k != "notes"}))
PY
