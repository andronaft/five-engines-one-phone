#!/bin/bash
# Records the debug build with the engine's own HTTP recording API (debug builds only) and extracts frames.
# usage: tools/record.sh <seconds-from-start> <duration>   -> out/rec.mp4, out/frames/*.png
set -e
DIR=$(cd "$(dirname "$0")/.." && pwd); cd "$DIR"
AT=${1:-15}; DUR=${2:-25}
IP=$(ipconfig getifaddr en0)
BENCH_SECONDS=$((AT + DUR + 5)) out/macos-debug/LanternDefold.app/Contents/MacOS/LanternDefold > out/rec.log 2>&1 &
sleep "$AT"
INST=$(curl -s http://$IP:8001/recording/capabilities | python3 -c 'import json,sys; print(json.load(sys.stdin)["instance_id"])')
R=$(curl -s -X POST -H "X-Recording-Instance: $INST" -H 'Content-Type: application/json' -d '{}' http://$IP:8001/recording/start); echo "start: $R"
OP=$(echo "$R" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("operation_id",0))')
sleep "$DUR"
curl -s -X POST -H "X-Recording-Instance: $INST" -H 'Content-Type: application/json' -d "{\"operation_id\": $OP}" http://$IP:8001/recording/stop; echo
for i in $(seq 1 20); do S=$(curl -s -H "X-Recording-Instance: $INST" http://$IP:8001/recording/status); echo "$S" | grep -q '"pending":false' && break; sleep 1; done
echo "$S"
URL=$(echo "$S" | python3 -c 'import json,sys; f=json.load(sys.stdin).get("file") or {}; print(f.get("url",""))')
[ -n "$URL" ] && curl -s -o out/rec.mp4 "http://$IP:8001$URL"
wait
ls -l out/rec.mp4
rm -rf out/frames; mkdir -p out/frames
ffmpeg -loglevel error -i out/rec.mp4 -vf "fps=1/3,scale=960:-1" out/frames/f_%02d.png
ls out/frames
