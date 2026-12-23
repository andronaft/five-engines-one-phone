#!/bin/bash
# 60 s desktop bench of the production build in Google Chrome (1280x720, vsync off).
# Writes ../results/threejs-macos-chrome.json. With "vsync" as the first argument it runs with vsync on and
# writes ../results/threejs-macos-chrome-vsync.json instead.
set -euo pipefail
cd "$(dirname "$0")"
HEAVY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/queue.sh"
[ -d node_modules ] || $HEAVY npm install
$HEAVY npm run build
mkdir -p ../results out
if [ "${1:-}" = "vsync" ]; then
  $HEAVY node tools/bench.mjs ../results/threejs-macos-chrome-vsync.json vsync
else
  $HEAVY node tools/bench.mjs ../results/threejs-macos-chrome.json novsync
fi
