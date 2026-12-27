# four small tools for calling a service that may fail, written out so every line can be read
# the same ideas, with more care, are in accounts-services/common/resilient.py of doc 07
import random
import threading
import time

import httpx


def call_with_timeout(url: str, timeout: float | None):
    '''
    timeout is seconds, or None for "wait for ever" (the httpx default is 5 seconds, so None has to be asked for on purpose)
    '''
    return httpx.get(url, timeout=timeout)


def retry(fn, attempts: int, base: float, jitter: bool, show=print, rng=random):
    '''
    try fn up to "attempts" times
    wait base * 2^n between tries (exponential backoff), or a random time up to that (full jitter)
    '''
    for n in range(1, attempts + 1):
        try:
            result = fn()
            show(f"  attempt {n}: ok")
            return result
        except Exception as exc:
            show(f"  attempt {n}: failed ({exc})")
            if n == attempts:
                raise
            ceiling = base * 2 ** (n - 1)
            pause = rng.uniform(0, ceiling) if jitter else ceiling
            show(f"  waiting {pause:.2f}s before attempt {n + 1}  (ceiling {ceiling:.2f}s)")
            time.sleep(pause)


class CircuitOpen(Exception):
    pass


class CircuitBreaker:
    def __init__(self, failures: int, open_seconds: float, show=print):
        self.limit, self.open_seconds, self.show = failures, open_seconds, show
        self.state, self.count, self.opened_at = "closed", 0, 0.0
        self.t0 = time.monotonic()

    def _to(self, new: str) -> None:
        self.show(f"  [{time.monotonic() - self.t0:5.1f}s] breaker {self.state} -> {new}")
        self.state = new

    def call(self, fn):
        if self.state == "open":
            if time.monotonic() - self.opened_at < self.open_seconds:
                raise CircuitOpen("circuit open, call refused without touching the network")
            self._to("half_open")
        try:
            result = fn()
        except Exception:
            self.count += 1
            if self.state == "half_open" or self.count >= self.limit:
                self.opened_at = time.monotonic()
                self._to("open")
            raise
        self.count = 0
        if self.state != "closed":
            self._to("closed")
        return result


class Bulkhead:
    '''
    at most "size" calls to one dependency at the same time, the rest are refused at once
    '''

    def __init__(self, size: int):
        self.sem = threading.BoundedSemaphore(size)

    def call(self, fn):
        if not self.sem.acquire(blocking=False):
            raise RuntimeError("bulkhead full")
        try:
            return fn()
        finally:
            self.sem.release()
