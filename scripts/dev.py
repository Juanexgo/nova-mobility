#!/usr/bin/env python3
"""Build and serve NOVA's loopback-only web sandbox and API together."""
import atexit
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
API = ROOT / 'services/api'
APP = ROOT / 'apps/rider_mobile'
processes = []
def free(port):
    with socket.socket() as s:
        try: s.bind(('127.0.0.1',port)); return True
        except OSError: return False

def stop(*_):
    for process in reversed(processes):
        if process.poll() is None: process.terminate()
    for process in reversed(processes):
        try: process.wait(timeout=5)
        except subprocess.TimeoutExpired: process.kill()
    sys.exit(0)

for port in (8787,8788):
    if not free(port):
        sys.exit(f'Puerto {port} ocupado. Detén la instancia local anterior antes de ejecutar pnpm dev.')
if not (ROOT/'node_modules').exists():
    subprocess.run(['pnpm','install','--frozen-lockfile'],cwd=ROOT,check=True)
subprocess.run(['npm','--prefix',str(API),'run','build'],cwd=ROOT,check=True)
subprocess.run([sys.executable,str(ROOT/'scripts/build_web.py')],cwd=ROOT,check=True)
env={**os.environ,'APP_ENV':'development','NODE_ENV':'development'}
processes.append(subprocess.Popen(['node','dist/src/main.js'],cwd=API,env=env))
processes.append(subprocess.Popen([sys.executable,str(ROOT/'scripts/serve_web.py'),'8787'],cwd=APP))
signal.signal(signal.SIGINT,stop)
signal.signal(signal.SIGTERM,stop)
print('NOVA local: http://127.0.0.1:8787 · API: http://127.0.0.1:8788/health',flush=True)
try:
    while all(p.poll() is None for p in processes): time.sleep(.5)
finally: stop()
