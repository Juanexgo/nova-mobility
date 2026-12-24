#!/usr/bin/env python3
"""Build web after invalidating stale generated plugin metadata when deps change."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
APP=ROOT/'apps/rider_mobile'
FLUTTER=str(ROOT/'scripts/flutter.sh')
subprocess.run([FLUTTER,'pub','get'],cwd=APP,check=True)
lock=APP/'pubspec.lock'
marker=ROOT/'work/web-dependencies.sha256'
fingerprint=hashlib.sha256(lock.read_bytes()).hexdigest()
if not marker.exists() or marker.read_text()!=fingerprint:
    shutil.rmtree(APP/'.dart_tool/flutter_build',ignore_errors=True)
command=[FLUTTER,'build','web','--debug','--no-wasm-dry-run','--dart-define=APP_ENV=development','--dart-define=DEMO_MODE=true']
token=os.environ.get('NOVA_MAPBOX_PUBLIC_TOKEN','')
if token:
    if not token.startswith('pk.'):
        sys.exit('Usa únicamente un token público Mapbox pk.; nunca un secreto sk.')
    command.append('--dart-define=MAPBOX_ACCESS_TOKEN='+token)
subprocess.run(command,cwd=APP,check=True)
marker.parent.mkdir(exist_ok=True)
marker.write_text(fingerprint)
