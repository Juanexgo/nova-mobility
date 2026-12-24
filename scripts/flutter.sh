#!/bin/sh
set -eu
if command -v flutter >/dev/null 2>&1; then exec flutter "$@"; fi
sdk="${NOVA_FLUTTER_SDK:-$HOME/.local/share/fieldpulse/flutter}"
exec "$sdk/bin/flutter" "$@"
