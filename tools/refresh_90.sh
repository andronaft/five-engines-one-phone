#!/bin/bash
# Holds the phone's screen at 90 Hz for the runs, and puts back exactly what was there before.
#   tools/refresh_90.sh <serial> on|off|show
# "on" remembers the old values in results/v3/.refresh_before (once); "off" writes them back, a value that was not set is deleted.
set -u
cd "$(dirname "$0")/.." || exit 1
ADB="$HOME/Library/Android/sdk/platform-tools/adb -s $1"; F=results/v3/.refresh_before; mkdir -p results/v3
show() { for k in peak_refresh_rate min_refresh_rate; do echo "$k=$($ADB shell settings get system $k | tr -d '\r')"; done; }
case $2 in
  on) [ -s "$F" ] || show > "$F"
      grep -c = "$F" | grep -qx 2 || { echo "could not read the old values"; rm -f "$F"; exit 1; }
      for k in peak_refresh_rate min_refresh_rate; do $ADB shell settings put system $k 90.0; done; show ;;
  off) [ -s "$F" ] || { echo "nothing to put back"; exit 0; }
      while IFS='=' read -r k v <&3; do
        if [ "$v" = null ]; then $ADB shell settings delete system "$k" >/dev/null; else $ADB shell settings put system "$k" "$v"; fi
      done 3< "$F"
      if [ "$(show)" = "$(cat "$F")" ]; then rm "$F"; echo "put back:"; show; else echo "NOT PUT BACK"; show; exit 1; fi ;;
  show) show ;;
esac
