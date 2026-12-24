#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 "$root/scripts/build_web.py"
exec python3 "$root/scripts/serve_web.py" "${NOVA_PORT:-8787}"
