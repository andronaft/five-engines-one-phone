#!/bin/bash
# Round 3b (SPEC_V3.md, "The flowers, and the second start"), in turns of the shared phone. The screen's rate is put back after every turn.
#   tools/round3b.sh <serial>
cd "$(dirname "$0")/.." || exit 1
D=../_tools/device.sh; N=lanternroot-3d; P=$1; LOG=$(mktemp)
back() { tools/refresh_90.sh "$P" off; $D give phone $N; }
trap 'back; exit 1' INT TERM
turn() {  # arguments for phone_v2.py; 0 when nothing is left
  $D take phone $N || return 1
  tools/refresh_90.sh "$P" on || { back; return 1; }
  python3 tools/phone_v2.py "$P" "$@" --round v3b --minutes 33 2>&1 | tee "$LOG"
  back
  grep -q "ASK THE OWNER" "$LOG" && exit 2
  grep -qE "^[a-z]+: 0 of" "$LOG"
}
repeat() { for i in 1 2 3 4 5 6 7; do turn "$@" && return; sleep 10; done; }
FLOWERS='^(defold|defold-allflowers|bevy-gles|bevy-gles-allflowers)-(no)?shadows$'
MAIN='^(defold|threejs-webgl2|bevy-gles|godot-gles|godot-vulkannopacing|flutter-vulkan)-shadows$'
repeat shots --only '^(defold|bevy-gles)-allflowers-shadows$'
repeat time --hz 90 --seed 20261223 --runs 5 --only "$FLOWERS"
repeat start --seed 20261223 --runs 2 --only "$MAIN"
echo ROUND3B FINISHED
