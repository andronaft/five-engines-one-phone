#!/bin/bash
# Round 3c (SPEC_V3.md): three.js, Godot and Flutter skip the flowers out of view too. Same turns as tools/round3b.sh.
#   tools/round3c.sh <serial>
cd "$(dirname "$0")/.." || exit 1
D=../_tools/device.sh; N=lanternroot-3d; P=$1; LOG=$(mktemp)
back() { tools/refresh_90.sh "$P" off; $D give phone $N; }
trap 'back; exit 1' INT TERM
turn() {
  $D take phone $N || return 1
  tools/refresh_90.sh "$P" on || { back; return 1; }
  python3 tools/phone_v2.py "$P" "$@" --round v3c --minutes 33 2>&1 | tee "$LOG"
  back
  grep -q "ASK THE OWNER" "$LOG" && exit 2
  grep -qE "^[a-z]+: 0 of" "$LOG"
}
repeat() { for i in 1 2 3 4 5 6 7; do turn "$@" && return; sleep 10; done; }
repeat shots --only 'culled-shadows$|glesown-culled'
repeat time --hz 90 --seed 20261224 --runs 5 --only 'culled-(no)?shadows$'
echo ROUND3C FINISHED
