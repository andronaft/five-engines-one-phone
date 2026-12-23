#!/bin/bash
# Round 3, all of it, in turns of the shared phone (at most 40 minutes each). The screen's rate is put back after every turn.
#   tools/round3.sh <serial>
cd "$(dirname "$0")/.." || exit 1
D=../_tools/device.sh; N=lanternroot-3d; P=$1
MAIN='^(defold|threejs-webgl2|bevy-gles|godot-gles|godot-vulkan|godot-vulkannopacing|flutter-vulkan)-(no)?shadows$'
CTRL='^(godot-glesown-noshadows|bevy-vulkanpatched-.*|flutter-profilevulkan-.*|threejs-webgl2-uncapped-.*)$'
back() { tools/refresh_90.sh "$P" off; $D give phone $N; }
trap 'back; exit 1' INT TERM
turn() {  # runs, builds; 0 when nothing is left
  $D take phone $N || return 1
  tools/refresh_90.sh "$P" on || { back; return 1; }
  python3 tools/phone_v2.py "$P" time --round v3 --hz 90 --seed 20261222 --runs "$1" --minutes 30 --only "$2" 2>&1 | tee /tmp/round3_turn.txt
  back
  grep -q "ASK THE OWNER" /tmp/round3_turn.txt && exit 2
  grep -qE "^time: 0 of" /tmp/round3_turn.txt
}
for set in "5 $MAIN" "3 $CTRL"; do
  for i in 1 2 3 4 5 6 7 8 9; do turn "${set%% *}" "${set#* }" && break; sleep 10; done
done
echo ROUND3 FINISHED
