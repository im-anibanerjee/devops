# doc 06 section mono: the same job as a function call inside one program, and as a call over the network
import time

import httpx

from procs import start, stop

PORT = 20601


def add_interest(balance: int) -> int:
    return balance + balance // 100


# a real fastapi service in its own process does the same job behind http
server = start("mini_service.py", PORT, {"NAME": "interest"})
URL = f"http://127.0.0.1:{PORT}/work"

N_LOCAL, N_HTTP = 100_000, 300
t = time.perf_counter()
for _ in range(N_LOCAL):
    add_interest(1000)
local = (time.perf_counter() - t) / N_LOCAL

with httpx.Client() as c:
    c.get(URL)
    t = time.perf_counter()
    for _ in range(N_HTTP):
        c.get(URL)
    kept = (time.perf_counter() - t) / N_HTTP

stop(server)

print(f"function call inside one program : {local * 1e6:10.2f} microseconds each  ({N_LOCAL} calls)")
print(f"http call, connection kept open   : {kept * 1e6:10.2f} microseconds each  ({N_HTTP} calls, same machine)")
print(f"so the network call on the same machine is about {kept / local:,.0f} times slower; between two machines it is slower again")
