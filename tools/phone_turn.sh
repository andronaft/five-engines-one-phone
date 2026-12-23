#!/bin/bash
# One turn on the shared phone: waits in the queue, runs phone_v2.py, frees the phone.
# tools/phone_turn.sh <serial> <mode> [phone_v2.py options]
Q=${QUEUE:-$(dirname "$0")/../../_tools/device.sh}
if [ -x "$Q" ]; then "$Q" take phone lanternroot-3d || exit 1; trap '"$Q" give phone lanternroot-3d' EXIT; fi
python3 "$(dirname "$0")/phone_v2.py" "$@"
