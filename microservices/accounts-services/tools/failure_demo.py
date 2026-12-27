# doc 07: what the caller sees when the accounts service is down or hung, under four policies
# policy none: no timeout. timeout: 1 second. retry: 1 second and 2 retries. breaker: 1 second, 3 failures open the circuit for 5 seconds
import sys
import threading
import time

import httpx

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from localstack import Stack

# one shared client: making a new client per thread costs time, and the demo wants all callers to arrive at once
CLIENT = httpx.Client()
H = {"X-API-Key": "key-made-up-test-value"}
POLICIES = {
    "none": {"CALL_TIMEOUT": "none"},
    "timeout": {"CALL_TIMEOUT": "1"},
    "retry": {"CALL_TIMEOUT": "1", "CALL_RETRIES": "2", "CALL_BACKOFF": "0.1"},
    "breaker": {"CALL_TIMEOUT": "1", "BREAKER_FAILURES": "3", "BREAKER_OPEN_SECONDS": "5"},
}


def ask(stack, patience: float, path="/accounts/1"):
    # the caller: one request through the gateway, giving up after "patience" seconds
    start = time.perf_counter()
    try:
        r = CLIENT.get(stack.url("gateway") + path, headers=H, timeout=patience)
        what = f"{r.status_code} {r.json().get('error', 'ok')}"
    except httpx.TimeoutException:
        what = f"no answer, the caller gave up after {patience:.0f}s"
    return what, time.perf_counter() - start


def make_stack(policy: str) -> Stack:
    s = Stack(per_service={"gateway": POLICIES[policy]})
    s.up()
    httpx.post(s.url("gateway") + "/accounts", json={"holder": "Asha", "balance_cents": 10000}, headers=H)
    return s


def scenario(title: str, how: str) -> None:
    print(f"\n=== {title} ===")
    for policy in POLICIES:
        s = make_stack(policy)
        try:
            getattr(s, how)("accounts")
            line = []
            n = 6 if policy == "breaker" else 1
            for i in range(1, n + 1):
                what, secs = ask(s, 6)
                line.append(f"  request {i}: {what:45s} after {secs:5.2f}s")
            print(f"policy {policy}:")
            print("\n".join(line))
        finally:
            s.down()


def thread_pool_story() -> None:
    print("\n=== the gateway's own health check while 60 callers wait on a frozen accounts service ===")
    for policy in ("none", "timeout"):
        s = make_stack(policy)
        try:
            s.freeze("accounts")
            waiters = [threading.Thread(target=ask, args=(s, 8)) for _ in range(60)]
            for t in waiters:
                t.start()
            time.sleep(0.5)
            start = time.perf_counter()
            try:
                r = CLIENT.get(s.url("gateway") + "/healthz", timeout=4)
                what = f"{r.status_code}"
            except httpx.TimeoutException:
                what = "no answer within 4s"
            print(f"policy {policy}: GET /healthz on the gateway -> {what} after {time.perf_counter() - start:.2f}s")
            s.thaw("accounts")
            for t in waiters:
                t.join()
        finally:
            s.down()


def breaker_recovery() -> None:
    print("\n=== breaker policy: freeze, trip, thaw, recover ===")
    s = make_stack("breaker")
    try:
        s.freeze("accounts")
        for i in range(1, 6):
            what, secs = ask(s, 6)
            print(f"  frozen, request {i}: {what:35s} after {secs:5.2f}s")
        s.thaw("accounts")
        print("  accounts thawed, waiting 5 seconds for the circuit to try again")
        time.sleep(5.2)
        for i in range(6, 8):
            what, secs = ask(s, 6)
            print(f"  request {i}: {what:35s} after {secs:5.2f}s")
        print("  breaker lines in the gateway log:")
        for line in s.log_lines("gateway"):
            if "event=breaker" in line:
                print("   ", line)
    finally:
        s.down()


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    if which in ("kill", "all"):
        scenario("accounts KILLED (the process is gone, the port refuses)", "kill")
    if which in ("freeze", "all"):
        scenario("accounts FROZEN (the process is alive but answers nothing)", "freeze")
    if which in ("pool", "all"):
        thread_pool_story()
    if which in ("recover", "all"):
        breaker_recovery()
