# doc 06 section twelve: three of the twelve rules shown with a real service
# config in the environment, state outside the process, logs on stdout
import tempfile
import time

import httpx

from procs import start, stop

PORT = 20640
tmp = tempfile.mkdtemp(prefix="d06-twelve-")

print("=== factor III, config in the environment: one program, two settings ===")
for name, delay in (("dev", "0"), ("prod", "0.3")):
    p = start("mini_service.py", PORT, {"NAME": f"svc-{name}", "DELAY": delay}, f"{tmp}/{name}.log")
    t = time.perf_counter()
    r = httpx.get(f"http://127.0.0.1:{PORT}/work")
    print(f"  NAME=svc-{name} DELAY={delay}: answered {r.json()['name']} in {(time.perf_counter() - t) * 1000:.0f} ms")
    stop(p)

print("=== factor VI, stateless processes: a counter kept in memory against one kept in a file, across a real restart ===")
import subprocess
import sys

counter = """
import sqlite3, sys
memory = 0
db = sqlite3.connect(sys.argv[1])
db.execute("create table if not exists c (n integer)")
if db.execute("select count(*) from c").fetchone()[0] == 0:
    db.execute("insert into c values (0)")
for _ in range(int(sys.argv[2])):
    memory += 1
    db.execute("update c set n = n + 1")
db.commit()
print("memory counter", memory, "| file counter", db.execute("select n from c").fetchone()[0])
"""
for label, times in (("first run, 3 requests", "3"), ("restarted, 0 requests", "0")):
    out = subprocess.run([sys.executable, "-c", counter, f"{tmp}/counter.db", times], capture_output=True, text=True).stdout.strip()
    print(f"  {label:24s}: {out}")

print("=== factor XI, logs are a stream: the service only prints, something else decides where lines go ===")
p = start("mini_service.py", PORT, {"NAME": "svc-log"}, f"{tmp}/stdout.log")
httpx.get(f"http://127.0.0.1:{PORT}/work")
stop(p)
print("  the service wrote one line to its standard output, nothing else:")
print("   ", open(f"{tmp}/stdout.log").read().strip().splitlines()[-1])
