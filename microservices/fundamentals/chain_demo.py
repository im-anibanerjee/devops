# doc 06 sections comm and observe: three services in a row, a real http call chain, then the end of the chain fails
import tempfile
import time

import httpx

from procs import start, stop

logdir = tempfile.mkdtemp(prefix="d06-chain-")
A, B, C = 20611, 20612, 20613
procs = [
    start("mini_service.py", C, {"NAME": "inventory", "DELAY": "0.1"}, f"{logdir}/c.log"),
    start("mini_service.py", B, {"NAME": "orders", "DELAY": "0.1", "NEXT": f"http://127.0.0.1:{C}"}, f"{logdir}/b.log"),
    start("mini_service.py", A, {"NAME": "shop", "DELAY": "0.1", "NEXT": f"http://127.0.0.1:{B}"}, f"{logdir}/a.log"),
]
try:
    print("--- the chain shop -> orders -> inventory, each does 0.1 s of work ---")
    t = time.perf_counter()
    r = httpx.get(f"http://127.0.0.1:{A}/work", headers={"x-correlation-id": "demo-0001"})
    print(r.status_code, r.json(), f"{time.perf_counter() - t:.2f}s")
    print("--- the same request, one log line per service, found by its correlation id ---")
    for f in ("a", "b", "c"):
        for line in open(f"{logdir}/{f}.log"):
            if "cid=demo-0001" in line:
                print(line.rstrip())
    print("--- the last service in the chain stops ---")
    stop(procs[0])
    t = time.perf_counter()
    r = httpx.get(f"http://127.0.0.1:{A}/work")
    print(r.status_code, r.json(), f"{time.perf_counter() - t:.2f}s")
    print("--- shop answers 502 because orders answered 502, because inventory refused the connection ---")
    print("--- metrics of the orders service (hand-written prometheus text format) ---")
    print(httpx.get(f"http://127.0.0.1:{B}/metrics").text, end="")
finally:
    stop(*procs[1:])
print("--- availability arithmetic (computed, not measured) ---")
for each in (0.999, 0.99):
    print(f"each of 3 services up {each * 100:.1f}% of the time -> a request needing all 3 works {each ** 3 * 100:.2f}% of the time")
