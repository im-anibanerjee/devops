# helpers shared by the doc 06 demos: start a python file as a process, wait until it answers, stop it by pid
import os
import signal
import subprocess
import sys
import time

import httpx

HERE = os.path.dirname(os.path.abspath(__file__))


def start(script: str, port: int, env: dict | None = None, log: str | None = None) -> subprocess.Popen:
    e = dict(os.environ, PORT=str(port), PYTHONUNBUFFERED="1")
    e.update(env or {})
    out = open(log, "a") if log else subprocess.DEVNULL
    p = subprocess.Popen([sys.executable, os.path.join(HERE, script)], env=e, stdout=out, stderr=subprocess.STDOUT)
    deadline = time.time() + 15
    while time.time() < deadline:
        try:
            httpx.get(f"http://127.0.0.1:{port}/healthz", timeout=0.5)
            return p
        except httpx.HTTPError:
            time.sleep(0.1)
    p.kill()
    raise RuntimeError(f"{script} on port {port} did not start")


def stop(*procs: subprocess.Popen) -> None:
    for p in procs:
        if p.poll() is None:
            p.send_signal(signal.SIGCONT)
            p.terminate()
            try:
                p.wait(5)
            except subprocess.TimeoutExpired:
                p.kill()
