#!/bin/bash
# Desktop bench (macOS, Metal): release build, one 60 s run at 1280x720, vsync off.
# Writes out/v2/bevy-macos.json (override with BENCH_OUT; round 1 is in ../results/bevy-macos.json). Run from anywhere.
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/.cargo/bin:$PATH"
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
$HEAVY cargo build --release
./target/release/lantern_bevy --noise-check | diff - ../common/vectors.txt && echo "noise port matches common/vectors.txt"

# A locked screen or a hidden window makes macOS throttle presentation; record it in the result.
LOCKED=$(swift -e 'import CoreGraphics
let d = CGSessionCopyCurrentDictionary() as? [String: Any]
print((d?["CGSSessionScreenIsLocked"] as? Int ?? 0) == 1 ? "yes" : "no")' 2>/dev/null || echo unknown)
echo "screen locked: $LOCKED"
export BENCH_NOTE="Screen locked during the run: $LOCKED."
export BENCH_OUT="${BENCH_OUT:-$PWD/out/v2/bevy-macos.json}"
mkdir -p out/v2
$HEAVY ./target/release/lantern_bevy
echo "wrote $BENCH_OUT"
