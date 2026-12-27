# doc 06 section resil: every pattern run against the flaky service
import random
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import httpx

from procs import start, stop
from resilience import Bulkhead, CircuitBreaker, CircuitOpen, call_with_timeout, retry

PORT = 20610
BASE = f"http://127.0.0.1:{PORT}"


def configure(**kw):
    httpx.post(f"{BASE}/config", json=kw)


def timed(fn):
    t = time.perf_counter()
    try:
        out = fn()
    except Exception as exc:
        out = f"{type(exc).__name__}"
    return out, time.perf_counter() - t


def demo_timeout():
    print("the service answers after 3 seconds")
    configure(delay=3)
    for timeout in (None, 0.5):
        out, secs = timed(lambda: call_with_timeout(f"{BASE}/work", timeout).status_code)
        print(f"  timeout={timeout}: result {out} after {secs:.2f}s")
    print("the service is the same, the caller chose how long to wait")


def demo_retry():
    print("the service fails its first 3 calls, then works")
    configure(fail_next=3)

    def once():
        r = httpx.get(f"{BASE}/work", timeout=1)
        if r.status_code >= 500:
            raise RuntimeError(f"status {r.status_code}")
        return r

    print("retry with exponential backoff, no jitter, base 0.2s:")
    retry(once, attempts=5, base=0.2, jitter=False)
    configure(fail_next=3)
    print("retry with full jitter, same base:")
    retry(once, attempts=5, base=0.2, jitter=True, rng=random.Random(7))
    print("calls that reached the service in the second run:", httpx.get(f"{BASE}/stats").json()["calls"])


def demo_jitter():
    print("20 clients all fail at the same moment and all back off, base 1 s: first retry after up to 1 s, second after up to 2 s more")
    rng = random.Random(1)
    for jitter in (False, True):
        first, second = [], []
        for _ in range(20):
            p1 = rng.uniform(0, 1) if jitter else 1.0
            p2 = rng.uniform(0, 2) if jitter else 2.0
            first.append(p1)
            second.append(p1 + p2)
        for label, times in (("first retry", first), ("second retry", second)):
            busiest = max(sum(1 for u in times if t <= u < t + 0.1) for t in times)
            print(f"  jitter={str(jitter):5s} {label:12s}: {len(set(round(t, 3) for t in times)):2d} distinct moments, busiest 0.1 s window gets {busiest:2d} of the 20 requests")


def demo_breaker():
    print("breaker: 3 failures open it for 2 seconds, the service is down, then comes back")
    configure(down=True)
    br = CircuitBreaker(failures=3, open_seconds=2)

    def call():
        r = httpx.get(f"{BASE}/work", timeout=1)
        if r.status_code >= 500:
            raise RuntimeError("503")
        return r

    def attempt(label):
        before = httpx.get(f"{BASE}/stats").json()["calls"]
        try:
            br.call(call)
            res = "ok"
        except CircuitOpen:
            res = "refused by the breaker"
        except RuntimeError:
            res = "service failed"
        after = httpx.get(f"{BASE}/stats").json()["calls"]
        print(f"  {label}: {res:25s} (the service received {after - before} call)")

    for i in range(1, 6):
        attempt(f"call {i}")
    print("  the service is repaired, waiting 2.2 seconds")
    configure(down=False)
    time.sleep(2.2)
    # configure() reset the stats counter, so the next lines count from zero again
    attempt("call 6")
    attempt("call 7")


def demo_idempotency():
    print("a charge call whose answer is slower than the caller's patience, so the caller retries")
    for keyed in (False, True):
        configure(delay=1.0)
        headers = {"Idempotency-Key": "order-1001-charge"} if keyed else {}
        outcome = []
        for attempt in (1, 2):
            try:
                r = httpx.post(f"{BASE}/charge", headers=headers, timeout=0.4)
                outcome.append(f"attempt {attempt}: {r.json()}")
            except httpx.TimeoutException:
                outcome.append(f"attempt {attempt}: timed out")
        time.sleep(1.2)
        r = httpx.post(f"{BASE}/charge", headers=headers, timeout=3)
        outcome.append(f"attempt 3 (after waiting): {r.json()}")
        s = httpx.get(f"{BASE}/stats").json()
        print(f"  idempotency key {'sent' if keyed else 'NOT sent'}:")
        for o in outcome:
            print("   ", o)
        print(f"    charges really made: {s['charges_made']} {s['charge_ids']}")


def run_pool(pool_size, bulkhead):
    pool = ThreadPoolExecutor(pool_size)
    guard = Bulkhead(2) if bulkhead else None

    def slow_call():
        try:
            (guard.call if guard else (lambda f: f()))(lambda: httpx.get(f"{BASE}/slow", timeout=10))
            return "ok"
        except RuntimeError:
            return "refused"

    def fast_call():
        t = time.perf_counter()
        httpx.get(f"{BASE}/fast", timeout=10)
        return time.perf_counter() - t

    slow_futures = [pool.submit(slow_call) for _ in range(8)]
    time.sleep(0.2)
    start_t = time.perf_counter()
    fast_futures = [pool.submit(fast_call) for _ in range(3)]
    for f in fast_futures:
        f.result()
    fast_total = time.perf_counter() - start_t
    slow_results = [f.result() for f in slow_futures]
    pool.shutdown()
    return fast_total, slow_results


def demo_bulkhead():
    print("one worker pool of 4 threads serves two dependencies: /slow (2 s) and /fast. 8 slow calls arrive, then 3 fast ones")
    for bulkhead in (False, True):
        fast_total, slow_results = run_pool(4, bulkhead)
        print(f"  bulkhead={bulkhead}: the 3 fast calls were all done {fast_total:.2f}s after they were asked for; slow calls: {slow_results.count('ok')} ok, {slow_results.count('refused')} refused at once")


DEMOS = {"timeout": demo_timeout, "retry": demo_retry, "jitter": demo_jitter, "breaker": demo_breaker,
         "idempotency": demo_idempotency, "bulkhead": demo_bulkhead}

if __name__ == "__main__":
    p = start("flaky_service.py", PORT)
    try:
        for name in (sys.argv[1:] or DEMOS):
            print(f"\n=== {name} ===")
            configure()
            DEMOS[name]()
    finally:
        stop(p)
