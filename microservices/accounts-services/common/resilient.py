# the safe way for one service to call another: timeout, retries with backoff and jitter, circuit breaker
# every number comes from environment variables, so one image can run with or without each protection
import os
import random
import threading
import time

import httpx

from common.logs import correlation_id, log
from common.middleware import HEADER


class UpstreamError(Exception):
    '''
    kind is one of: timeout, unreachable, server_error, circuit_open
    '''

    def __init__(self, kind: str, target: str, detail: str = ""):
        self.kind, self.target, self.detail = kind, target, detail
        super().__init__(f"{target}: {kind} {detail}".strip())


class Breaker:
    '''
    closed: calls go through, failures are counted
    open: calls are refused at once, no network used
    half_open: after the pause one trial call is allowed, its result decides
    '''

    def __init__(self, name: str, failures: int, open_seconds: float):
        self.name, self.limit, self.open_seconds = name, failures, open_seconds
        self.state, self.fail_count, self.opened_at = "closed", 0, 0.0
        self.lock = threading.Lock()

    def _move(self, new: str) -> None:
        log("breaker", target=self.name, state=f"{self.state}->{new}")
        self.state = new

    def before_call(self) -> None:
        with self.lock:
            if self.state == "open":
                if time.monotonic() - self.opened_at >= self.open_seconds:
                    self._move("half_open")
                else:
                    raise UpstreamError("circuit_open", self.name)

    def success(self) -> None:
        with self.lock:
            self.fail_count = 0
            if self.state != "closed":
                self._move("closed")

    def failure(self) -> None:
        with self.lock:
            self.fail_count += 1
            if self.state == "half_open" or self.fail_count >= self.limit:
                self.opened_at = time.monotonic()
                if self.state != "open":
                    self._move("open")


class ResilientClient:
    def __init__(self, name: str, base_url: str):
        self.name, self.base_url = name, base_url.rstrip("/")
        raw = os.environ.get("CALL_TIMEOUT", "2")
        self.timeout = None if raw == "none" else float(raw)
        self.retries = int(os.environ.get("CALL_RETRIES", "0"))
        self.backoff = float(os.environ.get("CALL_BACKOFF", "0.2"))
        failures = int(os.environ.get("BREAKER_FAILURES", "0"))
        self.breaker = Breaker(name, failures, float(os.environ.get("BREAKER_OPEN_SECONDS", "5"))) if failures else None
        self.http = httpx.Client(timeout=self.timeout)

    def request(self, method: str, path: str, *, json=None, headers=None, content=None, safe_to_retry: bool = False):
        '''
        returns the httpx response for any answer below 500 (a 404 or 422 is an answer, not a failure)
        raises UpstreamError when the call itself failed
        safe_to_retry is true for reads and for writes that carry an idempotency key
        '''
        headers = dict(headers or {})
        headers[HEADER] = correlation_id.get()
        attempts = 1 + (self.retries if safe_to_retry else 0)
        last = None
        for attempt in range(1, attempts + 1):
            if self.breaker:
                self.breaker.before_call()
            start = time.perf_counter()
            try:
                resp = self.http.request(method, self.base_url + path, json=json, content=content, headers=headers)
                outcome = "ok" if resp.status_code < 500 else "server_error"
                if resp.status_code >= 500:
                    last = UpstreamError("server_error", self.name, f"status {resp.status_code}")
            except httpx.TimeoutException:
                outcome, last = "timeout", UpstreamError("timeout", self.name, f"after {self.timeout}s")
            except httpx.TransportError as exc:
                outcome, last = "unreachable", UpstreamError("unreachable", self.name, type(exc).__name__)
            log("call", target=self.name, method=method, path=path, attempt=attempt, outcome=outcome,
                ms=f"{(time.perf_counter() - start) * 1000:.0f}")
            if outcome == "ok":
                if self.breaker:
                    self.breaker.success()
                return resp
            if self.breaker:
                self.breaker.failure()
            if attempt < attempts:
                # exponential backoff with full jitter: wait a random time between 0 and base * 2^attempt
                pause = random.uniform(0, self.backoff * 2 ** attempt)
                log("retry_wait", target=self.name, seconds=f"{pause:.2f}")
                time.sleep(pause)
        raise last
