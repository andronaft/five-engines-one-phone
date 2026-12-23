#!/bin/bash
# Runs a heavy command. On the machine this was made on, builds from several projects share a queue (../../_tools/heavy.sh);
# anywhere else the command just runs.
Q="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/_tools/heavy.sh"
if [ -x "$Q" ]; then exec "$Q" "$@"; fi
exec "$@"
