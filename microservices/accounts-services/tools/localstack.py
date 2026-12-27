# starts the four services as plain processes on ports 20700 to 20703, for the demos and the practice file
# each service gets its own sqlite file in one temp folder, and its own log file
import os
import signal
import subprocess
import sys
import tempfile
import time

import httpx

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PORTS = {"gateway": 20700, "accounts": 20701, "transfers": 20702, "notifications": 20703}


class Stack:
    def __init__(self, env: dict | None = None, per_service: dict | None = None):
        self.dir = tempfile.mkdtemp(prefix="d07-stack-")
        self.env = env or {}
        self.per_service = per_service or {}
        self.procs: dict[str, subprocess.Popen] = {}

    def url(self, name: str) -> str:
        return f"http://127.0.0.1:{PORTS[name]}"

    def start(self, name: str, extra: dict | None = None) -> None:
        # refuse to start when something already answers on the port, otherwise the wait below would be fooled by it
        try:
            httpx.get(self.url(name) + "/healthz", timeout=0.5)
            raise RuntimeError(f"port {PORTS[name]} is already in use, stop what is running there first")
        except httpx.HTTPError:
            pass
        env = dict(os.environ)
        env.update({
            "PYTHONPATH": HERE, "PYTHONUNBUFFERED": "1", "SERVICE_NAME": name, "DB_PATH": f"{self.dir}/{name}.db",
            "API_KEY": "key-made-up-test-value", "WEBHOOK_SECRET": "whsec-made-up-test-value",
            "ACCOUNTS_URL": self.url("accounts"), "TRANSFERS_URL": self.url("transfers"),
            "NOTIFICATIONS_URL": self.url("notifications"),
        })
        env.update(self.env)
        env.update(self.per_service.get(name, {}))
        env.update(extra or {})
        log = open(f"{self.dir}/{name}.log", "a")
        self.procs[name] = subprocess.Popen(
            [sys.executable, "-m", "uvicorn", "--app-dir", f"{HERE}/{name}", "main:app",
             "--host", "127.0.0.1", "--port", str(PORTS[name]), "--log-level", "warning"],
            cwd=HERE, env=env, stdout=log, stderr=subprocess.STDOUT)
        self.wait(name)

    def wait(self, name: str, seconds: float = 15) -> None:
        end = time.time() + seconds
        while time.time() < end:
            try:
                if httpx.get(self.url(name) + "/healthz", timeout=1).status_code == 200:
                    return
            except httpx.HTTPError:
                time.sleep(0.1)
        raise RuntimeError(f"{name} did not start, see {self.dir}/{name}.log")

    def up(self) -> "Stack":
        for name in ("accounts", "notifications", "transfers", "gateway"):
            self.start(name)
        return self

    def stop(self, name: str) -> None:
        p = self.procs.pop(name, None)
        if p and p.poll() is None:
            p.send_signal(signal.SIGTERM)
            try:
                p.wait(5)
            except subprocess.TimeoutExpired:
                p.kill()

    def freeze(self, name: str) -> None:
        # SIGSTOP: the process stays alive but does nothing, like a hung service
        self.procs[name].send_signal(signal.SIGSTOP)

    def thaw(self, name: str) -> None:
        self.procs[name].send_signal(signal.SIGCONT)

    def kill(self, name: str) -> None:
        # SIGKILL and wait: the port stops answering at once
        p = self.procs.pop(name)
        p.kill()
        p.wait()

    def log_lines(self, name: str) -> list[str]:
        try:
            return open(f"{self.dir}/{name}.log").read().splitlines()
        except FileNotFoundError:
            return []

    def down(self) -> None:
        for name in list(self.procs):
            p = self.procs[name]
            try:
                p.send_signal(signal.SIGCONT)
            except ProcessLookupError:
                pass
            self.stop(name)

    def __enter__(self):
        return self.up()

    def __exit__(self, *a):
        self.down()


if __name__ == "__main__":
    # python3 tools/localstack.py   starts the stack and waits, stop it with ctrl+c
    # a plain kill (SIGTERM) must also stop the four services, so turn it into the same exit as ctrl+c
    signal.signal(signal.SIGTERM, lambda *a: (_ for _ in ()).throw(KeyboardInterrupt()))
    with Stack() as s:
        print("stack up, logs and databases in", s.dir, flush=True)
        try:
            while True:
                time.sleep(1)
        except KeyboardInterrupt:
            pass
