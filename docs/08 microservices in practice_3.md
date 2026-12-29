# 08 — Microservices in practice, part 3 of 5: the gateway, and what really happens when a service fails

[Part 2](08%20microservices%20in%20practice_2.md) read the three services. This part reads the **front door** ([section 4](#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id): 60 lines that route, check the key and turn failures into honest status codes) and then does the experiment that justifies the whole toolbox of [doc 07](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) ([section 5](#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)): **stop a service, freeze a service, and watch what the caller sees** with four different policies: no timeout, a timeout, a timeout with retries, and a timeout with a circuit breaker. All four policies are **one program** (`common/resilient.py`, shown line by line) configured by environment variables, so the only thing that changes between the four experiments is a few lines of configuration.

What ran for real: the real gateway and the real accounts service as processes, a real `SIGKILL` and a real `SIGSTOP`, real waiting, real clocks. The numbers are measurements on a shared 2-core machine and will differ a little on yours; the **shape** (1.01 s against 6 s, 0.00 s while the circuit is open) will not.

**Common questions about this part, and where each one is answered:**

- What does the gateway do, line by line, and what does it deliberately not do? → [section 4](#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)
- Which failure becomes which HTTP status at the edge (502, 503, 504)? → [section 4](#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)
- What is the difference between a service that is down and a service that is hung, and which one is worse? → [section 5](#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)
- What does a caller see with no timeout, with a timeout, with retries, with a circuit breaker? → [section 5](#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)
- How can a hung service make the gateway's own health check fail? → [section 5](#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)
- How does the circuit breaker recover by itself, and how do I see its three states? → [section 5](#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)

---

## 4. The gateway: routing, authentication at the edge and the correlation id

### Simple version

The **gateway** is the one door of the system. A request arrives with a path like `/transfers` or `/accounts/1`. The gateway checks that the caller showed the **right key**, then looks at the **first word of the path** to decide which service should answer, forwards the request there and hands the answer back. If the service behind it fails, the gateway does not pass on a confusing crash: it says what kind of failure it was, with a status code that means exactly that (**504** the service was too slow, **502** it could not be reached or crashed, **503** the gateway refuses to even try for now).

### Real-life example

The front desk of an office building. Visitors show a badge (the key) once, at the desk, and the desk sends them to the right floor by the name of the department they ask for. If the department is empty the desk tells the visitor "nobody is picking up" instead of letting them wander the corridors; and the desk writes the time and a visitor number in its book, so that every floor can later say "that was visitor 500da8".

### Real-world use case

Almost every real system with services has a gateway or an ingress at its edge (Kubernetes' Ingress, [doc 14 section 7](14%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls), is the same role as a configuration). Putting the key check, the rate limit, the TLS and the correlation id **in one place** means the services behind it stay small and cannot be reached without passing the checks. And one place for timeouts and the circuit breaker means a slow service is handled once, at the edge, instead of in every caller.

### Technical deep dive

**1. The file, `gateway/main.py`.** Sixty lines, and no database.

```
 1  # gateway: the one front door. it checks the api key, makes the correlation id and routes by the first word of the path
 2  import os
 3
 4  from fastapi import FastAPI, Request, Response
 5  from fastapi.responses import JSONResponse
 6  from starlette.concurrency import run_in_threadpool
 7
 8  from common.logs import log
 9  from common.middleware import CorrelationMiddleware
10  from common.resilient import ResilientClient, UpstreamError
11
12  API_KEY = os.environ.get("API_KEY", "key-made-up-test-value")
13  app = FastAPI(title="gateway")
14  app.add_middleware(CorrelationMiddleware)
15
16  ROUTES = {
17      "accounts": ResilientClient("accounts", os.environ.get("ACCOUNTS_URL", "http://127.0.0.1:20701")),
18      "transfers": ResilientClient("transfers", os.environ.get("TRANSFERS_URL", "http://127.0.0.1:20702")),
19      "notifications": ResilientClient("notifications", os.environ.get("NOTIFICATIONS_URL", "http://127.0.0.1:20703")),
20  }
21  # what each kind of failure becomes at the edge
22  STATUS_FOR = {"timeout": 504, "unreachable": 502, "server_error": 502, "circuit_open": 503}
23
24
25  @app.get("/healthz")
26  def healthz():
27      return {"status": "ok", "service": "gateway", "routes": sorted(ROUTES)}
28
29
30  @app.api_route("/{service}/{path:path}", methods=["GET", "POST", "PUT", "DELETE"])
31  @app.api_route("/{service}", methods=["GET", "POST"])
32  async def proxy(service: str, request: Request, path: str = ""):
33      return await forward(service, request, path)
34
35
36  def forward_sync(service: str, method: str, full_path: str, body: bytes, idem: str | None):
37      client = ROUTES[service]
38      headers = {"Content-Type": "application/json"}
39      if idem:
40          headers["Idempotency-Key"] = idem
41      # a read is always safe to repeat, a write only when the caller sent an idempotency key
42      return client.request(method, full_path, content=body or None, headers=headers, safe_to_retry=(method == "GET" or bool(idem)))
43
44
45  async def forward(service: str, request: Request, path: str):
46      if request.headers.get("x-api-key") != API_KEY:
47          log("rejected", reason="bad or missing api key")
48          return JSONResponse(status_code=401, content={"error": "invalid_api_key"})
49      if service not in ROUTES:
50          return JSONResponse(status_code=404, content={"error": "unknown_service", "service": service})
51      full_path = "/" + service + ("/" + path if path else "")
52      if request.url.query:
53          full_path += "?" + request.url.query
54      body = await request.body()
55      try:
56          resp = await run_in_threadpool(forward_sync, service, request.method, full_path, body, request.headers.get("idempotency-key"))
57      except UpstreamError as exc:
58          log("upstream_failed", target=service, kind=exc.kind)
59          return JSONResponse(status_code=STATUS_FOR[exc.kind], content={"error": exc.kind, "service": service})
60      return Response(content=resp.content, status_code=resp.status_code, media_type=resp.headers.get("content-type"))
```

**What each part does:**

- Lines 2 to 10: imports. `run_in_threadpool` (line 6) runs a blocking function in a **worker thread** so that it does not stop the server's event loop. Line 9: the correlation middleware ([section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)). Line 10: the resilient client ([section 5](#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)).
- Line 12: the key comes from the environment (`API_KEY`), with a made-up default. In Compose and on Kubernetes it would come from a secret ([Compose secrets](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets), [Kubernetes Secrets](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)).
- Lines 16 to 20, `ROUTES`: **one resilient client per service**, keyed by the first word of the path. Each client has its **own** timeout settings and **its own circuit breaker object**, so a dead `accounts` does not open the circuit for `notifications`. The addresses come from three environment variables.
- Line 22, `STATUS_FOR`: what each kind of failure becomes at the edge. This is the table of point 2.
- Lines 25 to 27: the gateway's own `/healthz`, listing the routes it knows.
- Lines 30 to 33: **two route decorators stacked on one function**: `/{service}/{path:path}` matches any depth (`/accounts/1/debit`) and `/{service}` matches the bare name (`/transfers`). The `{path:path}` form tells FastAPI to accept slashes in the value. The function only hands over to `forward`.
- Lines 36 to 42, `forward_sync`: the blocking part, run in a worker thread. It builds **new** headers: `Content-Type` and, if the caller sent one, `Idempotency-Key` (lines 38 to 40). The caller's other headers, including the API key, are **not** passed on: the services do not see the key. Line 42 makes the call, and **`safe_to_retry` is true for a `GET`, or for any method that carries an idempotency key** (the comment on line 41): a read is always safe to repeat, a write only when the receiver can recognise the repeat.
- Lines 45 to 60, `forward`: lines 46 to 48 check the key and answer `401 invalid_api_key` (the services are never called); lines 49 and 50 answer `404 unknown_service` for a first word that is not in `ROUTES`; lines 51 to 53 rebuild the path, with the query string if there is one; line 54 reads the body; line 56 calls `forward_sync` **in the thread pool**; lines 57 to 59 catch `UpstreamError`, log it and answer with the status from `STATUS_FOR` and a small JSON body naming the kind and the service; line 60 returns the service's own answer **unchanged** (status, body and content type), which is why a `422` or `404` from a service reaches the caller exactly as the service wrote it.

**2. The status codes at the edge.**

| what happened | `kind` | status | meaning for the caller |
|---|---|---|---|
| the service did not answer within the timeout | `timeout` | **504** Gateway Timeout | it may be alive and slow, the work **may or may not** have happened |
| the connection was refused or the name did not resolve | `unreachable` | **502** Bad Gateway | the service is gone; nothing was done |
| the service answered with a 5xx status | `server_error` | **502** | the service itself failed |
| the circuit breaker is open | `circuit_open` | **503** Service Unavailable | the gateway did not try; try again later |
| key missing or wrong | (no service called) | **401** | the caller must fix its request |
| first word is not a known service | (no service called) | **404** | no such route |

A caller can therefore tell "retry later" (503) from "I did not hear back" (504) from "it is broken" (502). Answers below 500 from a service (404, 409, 422) are **answers, not failures**: the client counts them as ok and passes them on.

**3. The gateway at work: run for real.** One stack of four processes, requests through port 20700.

```
$ curl -s -i http://127.0.0.1:20700/accounts   (no key)
HTTP/1.1 401 Unauthorized
date: Sun, 27 Dec 2026 12:15:38 GMT
server: uvicorn
content-length: 27
content-type: application/json
x-correlation-id: 14ee17817d19

{"error":"invalid_api_key"}
$ curl -s -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: ..." -H "Content-Type: application/json" -d {"holder":"Asha","balance_cents":10000}
{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false}
$ ... -d {"holder":"Ben","balance_cents":500}
{"id":2,"holder":"Ben","balance_cents":500,"frozen":false}
$ curl -s http://127.0.0.1:20700/accounts/1 -H "X-API-Key: ..."
{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false}
$ curl -s http://127.0.0.1:20700/billing/1 -H "X-API-Key: ..."
HTTP/1.1 404 Not Found
{"error":"unknown_service","service":"billing"}
$ curl -s -i -X POST http://127.0.0.1:20700/transfers  (Asha -> Ben, 2500 cents)
HTTP/1.1 201 Created
date: Sun, 27 Dec 2026 12:15:38 GMT
server: uvicorn
content-length: 127
content-type: application/json
x-correlation-id: 500da8f7a1a9

{"id":"845660154e","from_id":1,"to_id":2,"amount_cents":2500,"state":"COMPLETED","reason":null,"correlation_id":"500da8f7a1a9"}
$ curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: ..."
[{"id":1,"holder":"Asha","balance_cents":7500,"frozen":false},{"id":2,"holder":"Ben","balance_cents":3000,"frozen":false}]
$ curl -s http://127.0.0.1:20700/notifications -H "X-API-Key: ..."
[{"id":1,"event_id":"845660154e:COMPLETED","transfer_id":"845660154e","message":"transfer 845660154e of 2500 cents completed"}]
```

**How to read this output:**

- The first request has **no key**: `401` with `{"error":"invalid_api_key"}`. Note the header `x-correlation-id: 14ee17817d19` even on this refusal: the middleware runs before the check, so a rejected request is still traceable ([section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) shows it in the logs).
- Two `POST /accounts` calls create Asha (10000 cents) and Ben (500). The answers are the accounts service's own JSON, passed through. `GET /accounts/1` reads one.
- `GET /billing/1` answers `404 unknown_service` with `"service":"billing"`: the first word is not in `ROUTES`. The output keeps only the first and last line of that answer for brevity.
- `POST /transfers` for 2500 cents answers `201` with `state: COMPLETED` and a `correlation_id` that equals the `x-correlation-id` header of the same answer (`500da8f7a1a9`). The record lives in the transfers service; the header was made by the gateway.
- The accounts afterwards: Asha 7500, Ben 3000. Both changes were made by the accounts service, **asked by the transfers service**, which was asked by the gateway.
- `GET /notifications` shows one message with `event_id` `845660154e:COMPLETED`: the signed event that the transfers service sent after the credit ([section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)).

**4. What the gateway does not do.** It checks **one shared key**, not a user; it does not limit the rate; it does not speak TLS; it does not authorise per route. Nothing stops another container on the same network from calling `accounts` directly, because the services trust the network. Real gateways add all of that, and on Kubernetes a **NetworkPolicy** ([doc 14 section 9](14%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)) is what closes the "any container may call any service" gap. Doc 07 showed a 32-line gateway ([the section on the gateway](07%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door)) and named the products (NGINX, Kong, cloud gateways, Ingress controllers); this one adds timeouts, a breaker and honest status codes.

### Connecting back

The simple version said the gateway checks the key, picks the service by the first word of the path, forwards, and turns failures into precise status codes. Lines 46 to 50 are the key check and the choice, lines 56 to 59 are the forwarding and the failure mapping, and the table of point 2 is the "precise status codes". The front desk of the example is the file: the badge check is line 46, the directory of departments is `ROUTES`, "nobody is picking up" is a 502 or 504, and the visitor number in the book is the correlation id.

---

## 5. A real failure: what the caller sees with and without timeout, retry and circuit breaker

### Simple version

A service can fail in two ways. It can be **gone** (the program stopped or crashed: the caller finds a closed door at once) or it can be **hung** (the program is alive but silent: the caller stands at the door and waits). The second is much worse, because **nothing ever tells the caller to stop waiting**, unless the caller decides on its own: that is a **timeout**. On top of a timeout come a **retry** (try again, a little later, a few times), and a **circuit breaker** (after a few failures in a row, stop knocking for a while, then try one knock to see if it is open again). This section shows each one **measured**, against the same frozen service.

### Real-life example

You ring a friend who has gone out. If the phone says "this number is not in use" (**gone**), you know in a second. If it just rings and rings (**hung**), you could hold it for an hour: a **timeout** is deciding you will let it ring ten times. A **retry** is trying again in a minute. A **circuit breaker** is saying "after three tries with no answer I will not call again for five minutes", so that your evening and your phone battery are not spent on a phone nobody picks up.

### Real-world use case

The classic outage: one slow dependency (a payment provider, a database replica) makes every request that touches it wait; the waiting requests use up every worker; the whole site stops, even the pages that never touch the slow part. Timeouts and breakers are what keep **one slow part** from becoming **a dead system**. The run of the thread pool below shows this exact chain, on a small scale.

### Technical deep dive

**1. The code, `common/resilient.py`.** One class that every service-to-service call goes through, in the gateway and in the transfers service. It is the doc 07 toolbox ([`resilience.py`](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)) with log lines and with **every number set by an environment variable**.

```
  1  # the safe way for one service to call another: timeout, retries with backoff and jitter, circuit breaker
  2  # every number comes from environment variables, so one image can run with or without each protection
  3  import os
  4  import random
  5  import threading
  6  import time
  7
  8  import httpx
  9
 10  from common.logs import correlation_id, log
 11  from common.middleware import HEADER
 12
 13
 14  class UpstreamError(Exception):
 15      '''
 16      kind is one of: timeout, unreachable, server_error, circuit_open
 17      '''
 18
 19      def __init__(self, kind: str, target: str, detail: str = ""):
 20          self.kind, self.target, self.detail = kind, target, detail
 21          super().__init__(f"{target}: {kind} {detail}".strip())
 22
 23
 24  class Breaker:
 25      '''
 26      closed: calls go through, failures are counted
 27      open: calls are refused at once, no network used
 28      half_open: after the pause one trial call is allowed, its result decides
 29      '''
 30
 31      def __init__(self, name: str, failures: int, open_seconds: float):
 32          self.name, self.limit, self.open_seconds = name, failures, open_seconds
 33          self.state, self.fail_count, self.opened_at = "closed", 0, 0.0
 34          self.lock = threading.Lock()
 35
 36      def _move(self, new: str) -> None:
 37          log("breaker", target=self.name, state=f"{self.state}->{new}")
 38          self.state = new
 39
 40      def before_call(self) -> None:
 41          with self.lock:
 42              if self.state == "open":
 43                  if time.monotonic() - self.opened_at >= self.open_seconds:
 44                      self._move("half_open")
 45                  else:
 46                      raise UpstreamError("circuit_open", self.name)
 47
 48      def success(self) -> None:
 49          with self.lock:
 50              self.fail_count = 0
 51              if self.state != "closed":
 52                  self._move("closed")
 53
 54      def failure(self) -> None:
 55          with self.lock:
 56              self.fail_count += 1
 57              if self.state == "half_open" or self.fail_count >= self.limit:
 58                  self.opened_at = time.monotonic()
 59                  if self.state != "open":
 60                      self._move("open")
 61
 62
 63  class ResilientClient:
 64      def __init__(self, name: str, base_url: str):
 65          self.name, self.base_url = name, base_url.rstrip("/")
 66          raw = os.environ.get("CALL_TIMEOUT", "2")
 67          self.timeout = None if raw == "none" else float(raw)
 68          self.retries = int(os.environ.get("CALL_RETRIES", "0"))
 69          self.backoff = float(os.environ.get("CALL_BACKOFF", "0.2"))
 70          failures = int(os.environ.get("BREAKER_FAILURES", "0"))
 71          self.breaker = Breaker(name, failures, float(os.environ.get("BREAKER_OPEN_SECONDS", "5"))) if failures else None
 72          self.http = httpx.Client(timeout=self.timeout)
 73
 74      def request(self, method: str, path: str, *, json=None, headers=None, content=None, safe_to_retry: bool = False):
 75          '''
 76          returns the httpx response for any answer below 500 (a 404 or 422 is an answer, not a failure)
 77          raises UpstreamError when the call itself failed
 78          safe_to_retry is true for reads and for writes that carry an idempotency key
 79          '''
 80          headers = dict(headers or {})
 81          headers[HEADER] = correlation_id.get()
 82          attempts = 1 + (self.retries if safe_to_retry else 0)
 83          last = None
 84          for attempt in range(1, attempts + 1):
 85              if self.breaker:
 86                  self.breaker.before_call()
 87              start = time.perf_counter()
 88              try:
 89                  resp = self.http.request(method, self.base_url + path, json=json, content=content, headers=headers)
 90                  outcome = "ok" if resp.status_code < 500 else "server_error"
 91                  if resp.status_code >= 500:
 92                      last = UpstreamError("server_error", self.name, f"status {resp.status_code}")
 93              except httpx.TimeoutException:
 94                  outcome, last = "timeout", UpstreamError("timeout", self.name, f"after {self.timeout}s")
 95              except httpx.TransportError as exc:
 96                  outcome, last = "unreachable", UpstreamError("unreachable", self.name, type(exc).__name__)
 97              log("call", target=self.name, method=method, path=path, attempt=attempt, outcome=outcome,
 98                  ms=f"{(time.perf_counter() - start) * 1000:.0f}")
 99              if outcome == "ok":
100                  if self.breaker:
101                      self.breaker.success()
102                  return resp
103              if self.breaker:
104                  self.breaker.failure()
105              if attempt < attempts:
106                  # exponential backoff with full jitter: wait a random time between 0 and base * 2^attempt
107                  pause = random.uniform(0, self.backoff * 2 ** attempt)
108                  log("retry_wait", target=self.name, seconds=f"{pause:.2f}")
109                  time.sleep(pause)
110          raise last
```

**What each part does:**

- Lines 14 to 21, `UpstreamError`: the one exception a call can end in, with a `kind` (`timeout`, `unreachable`, `server_error`, `circuit_open`), the `target` service and a detail. Callers catch this single type.
- Lines 24 to 60, `Breaker`: three states in `self.state` (line 33): `closed`, `open`, `half_open`. A lock (line 34) makes it safe when many requests arrive at once. `_move` (lines 36 to 38) **logs every change of state** as `event=breaker state=closed->open`, then sets it. `before_call` (lines 40 to 46): if open and the pause has **not** passed, raise `circuit_open` at once (line 46), no network used; if the pause has passed, move to `half_open` and let this call be the trial (lines 43 and 44). `success` (lines 48 to 52): reset the counter, and close the circuit if it was not closed. `failure` (lines 54 to 60): count it; **in `half_open` one failure, or in `closed` a count reaching the limit** (line 57), opens the circuit and notes the time (line 58). It uses `time.monotonic()`, a clock that never jumps backwards when the system time is corrected.
- Lines 63 to 72, the client's settings, all from the environment: `CALL_TIMEOUT` in seconds or the word `none` (lines 66 and 67), `CALL_RETRIES` (line 68), `CALL_BACKOFF` (line 69), and `BREAKER_FAILURES` (line 70): **0 means no breaker at all** (line 71). Line 72 makes one `httpx.Client` per target, reused for all calls (a connection pool).
- Lines 74 to 110, `request`: line 81 copies the current **correlation id** into the `X-Correlation-ID` header of the outgoing request ([section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)). Line 82: **the number of attempts is 1 plus the retries, but only if the call is `safe_to_retry`**. Lines 84 to 104, the loop: ask the breaker (lines 85 and 86); make the call (line 89); a status below 500 is `ok` (line 90) and a 5xx becomes a `server_error` (lines 91 and 92); a timeout (lines 93 and 94) and a transport error such as a refused connection (lines 95 and 96) are the other two outcomes. Lines 97 and 98 **log every attempt**: target, method, path, attempt number, outcome, milliseconds. On success: tell the breaker and return the response (lines 99 to 102). On failure: tell the breaker (lines 103 and 104). Lines 105 to 109: if there is another attempt, **wait a random time between 0 and `backoff * 2^attempt`** (line 107, exponential backoff with full jitter, explained in [doc 07](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)), log it, sleep. Line 110: out of attempts, raise the last error.

**2. The four policies are four lines of environment.**

| policy | environment of the gateway | meaning |
|---|---|---|
| none | `CALL_TIMEOUT=none` | wait for ever |
| timeout | `CALL_TIMEOUT=1` | give up after 1 second |
| retry | `CALL_TIMEOUT=1`, `CALL_RETRIES=2`, `CALL_BACKOFF=0.1` | up to 3 attempts, short random waits between them |
| breaker | `CALL_TIMEOUT=1`, `BREAKER_FAILURES=3`, `BREAKER_OPEN_SECONDS=5` | after 3 failures in a row, refuse for 5 seconds |

The Compose file of [section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose) uses a fifth, realistic mix (timeout 2 s, 2 retries, breaker after 5).

**3. How the experiments make a service "down" and "hung".** `tools/failure_demo.py` starts the four processes with the gateway's policy set, creates one account, then breaks the accounts service. Two lines of `tools/localstack.py` do the breaking; an excerpt:

```
 1      def freeze(self, name: str) -> None:
 2          # SIGSTOP: the process stays alive but does nothing, like a hung service
 3          self.procs[name].send_signal(signal.SIGSTOP)
 4
 5      def thaw(self, name: str) -> None:
 6          self.procs[name].send_signal(signal.SIGCONT)
 7
 8      def kill(self, name: str) -> None:
 9          # SIGKILL and wait: the port stops answering at once
10          p = self.procs.pop(name)
11          p.kill()
12          p.wait()
```

**What each part does:** (the line numbers are those of this excerpt; they are lines 74 to 85 of `localstack.py`) lines 1 to 3, `freeze`: send the process **`SIGSTOP`**, which the kernel obeys without asking the program: the process stays alive, keeps its port open and **does nothing**, which is what a hung service looks like from outside. Lines 5 and 6, `thaw`: **`SIGCONT`** wakes it. Lines 8 to 12, `kill`: **`SIGKILL`** and wait for the process to be gone: the port stops answering at once and connections are **refused**.

```
  1  # doc 08: what the caller sees when the accounts service is down or hung, under four policies
  2  # policy none: no timeout. timeout: 1 second. retry: 1 second and 2 retries. breaker: 1 second, 3 failures open the circuit for 5 seconds
  3  import sys
  4  import threading
  5  import time
  6
  7  import httpx
  8
  9  sys.path.insert(0, __file__.rsplit("/", 1)[0])
 10  from localstack import Stack
 11
 12  # one shared client: making a new client per thread costs time, and the demo wants all callers to arrive at once
 13  CLIENT = httpx.Client()
 14  H = {"X-API-Key": "key-made-up-test-value"}
 15  POLICIES = {
 16      "none": {"CALL_TIMEOUT": "none"},
 17      "timeout": {"CALL_TIMEOUT": "1"},
 18      "retry": {"CALL_TIMEOUT": "1", "CALL_RETRIES": "2", "CALL_BACKOFF": "0.1"},
 19      "breaker": {"CALL_TIMEOUT": "1", "BREAKER_FAILURES": "3", "BREAKER_OPEN_SECONDS": "5"},
 20  }
 21
 22
 23  def ask(stack, patience: float, path="/accounts/1"):
 24      # the caller: one request through the gateway, giving up after "patience" seconds
 25      start = time.perf_counter()
 26      try:
 27          r = CLIENT.get(stack.url("gateway") + path, headers=H, timeout=patience)
 28          what = f"{r.status_code} {r.json().get('error', 'ok')}"
 29      except httpx.TimeoutException:
 30          what = f"no answer, the caller gave up after {patience:.0f}s"
 31      return what, time.perf_counter() - start
 32
 33
 34  def make_stack(policy: str) -> Stack:
 35      s = Stack(per_service={"gateway": POLICIES[policy]})
 36      s.up()
 37      httpx.post(s.url("gateway") + "/accounts", json={"holder": "Asha", "balance_cents": 10000}, headers=H)
 38      return s
 39
 40
 41  def scenario(title: str, how: str) -> None:
 42      print(f"\n=== {title} ===")
 43      for policy in POLICIES:
 44          s = make_stack(policy)
 45          try:
 46              getattr(s, how)("accounts")
 47              line = []
 48              n = 6 if policy == "breaker" else 1
 49              for i in range(1, n + 1):
 50                  what, secs = ask(s, 6)
 51                  line.append(f"  request {i}: {what:45s} after {secs:5.2f}s")
 52              print(f"policy {policy}:")
 53              print("\n".join(line))
 54          finally:
 55              s.down()
 56
 57
 58  def thread_pool_story() -> None:
 59      print("\n=== the gateway's own health check while 60 callers wait on a frozen accounts service ===")
 60      for policy in ("none", "timeout"):
 61          s = make_stack(policy)
 62          try:
 63              s.freeze("accounts")
 64              waiters = [threading.Thread(target=ask, args=(s, 8)) for _ in range(60)]
 65              for t in waiters:
 66                  t.start()
 67              time.sleep(0.5)
 68              start = time.perf_counter()
 69              try:
 70                  r = CLIENT.get(s.url("gateway") + "/healthz", timeout=4)
 71                  what = f"{r.status_code}"
 72              except httpx.TimeoutException:
 73                  what = "no answer within 4s"
 74              print(f"policy {policy}: GET /healthz on the gateway -> {what} after {time.perf_counter() - start:.2f}s")
 75              s.thaw("accounts")
 76              for t in waiters:
 77                  t.join()
 78          finally:
 79              s.down()
 80
 81
 82  def breaker_recovery() -> None:
 83      print("\n=== breaker policy: freeze, trip, thaw, recover ===")
 84      s = make_stack("breaker")
 85      try:
 86          s.freeze("accounts")
 87          for i in range(1, 6):
 88              what, secs = ask(s, 6)
 89              print(f"  frozen, request {i}: {what:35s} after {secs:5.2f}s")
 90          s.thaw("accounts")
 91          print("  accounts thawed, waiting 5 seconds for the circuit to try again")
 92          time.sleep(5.2)
 93          for i in range(6, 8):
 94              what, secs = ask(s, 6)
 95              print(f"  request {i}: {what:35s} after {secs:5.2f}s")
 96          print("  breaker lines in the gateway log:")
 97          for line in s.log_lines("gateway"):
 98              if "event=breaker" in line:
 99                  print("   ", line)
100      finally:
101          s.down()
102
103
104  if __name__ == "__main__":
105      which = sys.argv[1] if len(sys.argv) > 1 else "all"
106      if which in ("kill", "all"):
107          scenario("accounts KILLED (the process is gone, the port refuses)", "kill")
108      if which in ("freeze", "all"):
109          scenario("accounts FROZEN (the process is alive but answers nothing)", "freeze")
110      if which in ("pool", "all"):
111          thread_pool_story()
112      if which in ("recover", "all"):
113          breaker_recovery()
```

**What each part does:**

- Lines 12 to 14: one shared client, and the made-up key. Lines 15 to 20: the four policies as dictionaries of environment variables.
- Lines 23 to 31, `ask`: **the caller**: one `GET /accounts/1` through the gateway, with a patience of `patience` seconds (line 27). If the caller itself times out, it reports "no answer, the caller gave up" (lines 29 and 30). It returns what it saw and how long it took.
- Lines 34 to 38, `make_stack`: start four processes with that policy on the **gateway only** (line 35), then create an account.
- Lines 41 to 55, `scenario`: for each policy, start a fresh stack, break `accounts` by the method named (`kill` or `freeze`, line 46), ask once (six times for the breaker, line 48), print, stop the stack.
- Lines 58 to 79, `thread_pool_story`: with `accounts` frozen, **60 callers** arrive at once (line 64), then half a second later one more request asks the gateway for its own `/healthz` (line 70).
- Lines 82 to 101, `breaker_recovery`: freeze accounts, make five requests, thaw it, wait 5.2 seconds, make two more requests, and print the breaker lines of the gateway log (lines 96 to 99).

**4. The service is gone: run for real.** `SIGKILL` on the accounts service, then one request per policy (six for the breaker).

```
$ python3 tools/failure_demo.py kill

=== accounts KILLED (the process is gone, the port refuses) ===
policy none:
  request 1: 502 unreachable                               after  0.02s
policy timeout:
  request 1: 502 unreachable                               after  0.01s
policy retry:
  request 1: 502 unreachable                               after  0.26s
policy breaker:
  request 1: 502 unreachable                               after  0.01s
  request 2: 502 unreachable                               after  0.00s
  request 3: 502 unreachable                               after  0.00s
  request 4: 503 circuit_open                              after  0.00s
  request 5: 503 circuit_open                              after  0.00s
  request 6: 503 circuit_open                              after  0.00s
```

**How to read this output:** a refused connection is an **instant** failure, so **all four policies answer in a few hundredths of a second** with `502 unreachable`. A timeout does not help here, because nobody is waiting: the operating system said "nothing listens on that port" at once. The retry policy took 0.26 s: it tried three times with two random pauses in between (line 107 of `resilient.py`; the pauses are random, so this number changes from run to run). The breaker: requests 1 to 3 fail (`502`, three failures counted), the breaker **opens** after the third, and requests 4 to 6 answer `503 circuit_open` in **0.00 s without any network call**. So for a **gone** service the breaker is not about speed (it was fast anyway) but about **stopping the calls**: a dead service gets no traffic and the caller does no work.

**5. The service is hung: run for real.** `SIGSTOP` on the accounts service. This is the dangerous one.

```
$ python3 tools/failure_demo.py freeze

=== accounts FROZEN (the process is alive but answers nothing) ===
policy none:
  request 1: no answer, the caller gave up after 6s        after  6.01s
policy timeout:
  request 1: 504 timeout                                   after  1.01s
policy retry:
  request 1: 504 timeout                                   after  3.06s
policy breaker:
  request 1: 504 timeout                                   after  1.01s
  request 2: 504 timeout                                   after  1.01s
  request 3: 504 timeout                                   after  1.01s
  request 4: 503 circuit_open                              after  0.00s
  request 5: 503 circuit_open                              after  0.01s
  request 6: 503 circuit_open                              after  0.01s
```

**How to read this output:**

- **policy none:** the caller waited the whole 6 seconds it was willing to wait and **gave up**. The gateway, which has no timeout, was **still waiting** for accounts when the caller left; it would have waited for ever. This is the failure doc 07 warned about (["what happens if I call a service with no timeout"](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)): the 6 seconds is the caller's patience, not a property of the system.
- **policy timeout:** `504 timeout` after **1.01 s**. The gateway stopped waiting by itself and told the caller why.
- **policy retry:** `504 timeout` after **3.06 s**: three attempts of 1 second each plus two short pauses. Retrying a hung service makes the caller wait **longer**, not shorter, and sends three times the load at a service that is already struggling. Retries help against a **passing** glitch (one lost packet, a restarting instance); against a hung service they only add delay.
- **policy breaker:** requests 1, 2 and 3 each wait the full **1.01 s** and answer `504`; the third failure opens the circuit; requests 4, 5 and 6 answer `503 circuit_open` in **0.00 to 0.01 s**. The first three callers paid for the discovery; every later caller is told at once.

![How long the caller waits under each policy](../diagrams/doc08_failure_waits.png)

**How to read this diagram:** each horizontal bar is the time one request took, on a scale from 0 to 6 seconds along the bottom. The long red bar at the top is **no timeout**: it fills the whole scale because the caller itself ended it at 6 seconds. The two amber bars are the **timeout** (1.01 s) and the **retries** (3.06 s, three attempts). The last two rows are the **breaker**: the amber bar is requests 1 to 3 (1.01 s each) and the almost invisible green mark at 0 is requests 4 to 6, **0.00 s**. The colours follow the series rule: red is the problem, amber is the cost of finding out, green is the fast refusal.

**6. The gateway's own health: run for real.** The gateway answers requests in worker threads. The pool has a limit, and a frozen dependency can use it up. Sixty callers wait on the frozen accounts service; then one more request asks the gateway for `/healthz`, a route that does not use accounts at all.

```
$ python3 tools/failure_demo.py pool

=== the gateway's own health check while 60 callers wait on a frozen accounts service ===
policy none: GET /healthz on the gateway -> no answer within 4s after 4.00s
policy timeout: GET /healthz on the gateway -> 200 after 0.40s
```

**How to read this output:** with **no timeout**, the health check of the gateway got **no answer in 4 seconds**: sixty requests were each holding one worker thread, waiting for accounts for ever. FastAPI runs plain `def` routes and the blocking calls in a thread pool whose default limit is **40 threads** (checked on this machine: AnyIO's default limiter has 40 tokens), so 60 waiting requests used all of them, and even `/healthz` (a plain `def`) had no thread to run in. With a **1-second timeout** the same test answered `200` in 0.40 s: the waiters were freed after one second each, so threads were available. This is a **bulkhead problem** ([doc 07](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)) found by accident: the gateway looked dead to anyone who asked, because of a service behind it. It is also why a Kubernetes **liveness probe** that calls a route sharing a worker pool with slow calls can **kill a healthy Pod** during a dependency outage ([doc 12's probes](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)): keep health checks cheap and independent of dependencies.

**7. The breaker recovers by itself: run for real.** The same breaker policy: freeze, trip, thaw, wait, request again. The last lines are the **log lines of the breaker**.

```
$ python3 tools/failure_demo.py recover

=== breaker policy: freeze, trip, thaw, recover ===
  frozen, request 1: 504 timeout                         after  1.01s
  frozen, request 2: 504 timeout                         after  1.00s
  frozen, request 3: 504 timeout                         after  1.00s
  frozen, request 4: 503 circuit_open                    after  0.00s
  frozen, request 5: 503 circuit_open                    after  0.01s
  accounts thawed, waiting 5 seconds for the circuit to try again
  request 6: 200 ok                              after  0.01s
  request 7: 200 ok                              after  0.01s
  breaker lines in the gateway log:
    12:17:23.714 service=gateway cid=74f1017746f0 event=breaker target=accounts state=closed->open
    12:17:28.943 service=gateway cid=dc9a271e7648 event=breaker target=accounts state=open->half_open
    12:17:28.950 service=gateway cid=dc9a271e7648 event=breaker target=accounts state=half_open->closed
```

**How to read this output:**

- Requests 1 to 3 with accounts frozen: `504 timeout`, 1.00 to 1.01 s each. Requests 4 and 5: `503 circuit_open`, 0.00 and 0.01 s. This is the pair of numbers doc 07's circuit-breaker diagram quotes: "0.00 s instead of 1.01 s" ([doc 07](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)); the earlier run of the same policy in point 5 (a separate capture) gave 1.01 s and 0.00 to 0.01 s as well.
- The program thaws accounts and waits 5 seconds (the `BREAKER_OPEN_SECONDS` of this policy; the demo of doc 07 used 2). **Nothing else is done to the gateway**: no restart, no reset.
- Request 6 answers `200 ok` in 0.01 s: the pause had passed, the breaker let this one request through as the **trial**, it worked and the circuit closed. Request 7 is a normal request.
- The three log lines are the breaker's whole life: `closed->open` at 12:17:23.714 (the third failure); `open->half_open` at 12:17:28.943, 5.2 s later, on the arrival of request 6; `half_open->closed` at 12:17:28.950, seven milliseconds after, when the trial succeeded. Each carries the `cid` of the request that caused the change, so the change of state can be tied to a request ([section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)).

**8. A timeout is not "it did not happen".** The 504 means the gateway stopped **waiting**; it says nothing about whether the service **did the work**. [section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose) has a real case: a transfer posted while accounts was paused answered `504` after 2 seconds, and **after accounts was unpaused the transfer record was `COMPLETED` and the money had moved**: the transfers service was still working on it after the gateway gave up (its calls to accounts are retried, [section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)), and finished when the paused container woke. That is why a write that may be repeated carries an **idempotency key** (the caller can safely send it again and gets the same transfer), and why the transfers service's calls to accounts carry the transfer id ([section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)).

**9. What the numbers do not say.** Each figure comes from one run on a shared machine. The shape is stable (the breaker policy was captured twice, in point 5 and in point 7, and both gave about 1.0 s for the first three requests and 0.00 to 0.01 s after the circuit opened), the decimals are not. The pause of 5 seconds, the limit of 3 failures and the timeout of 1 second are **choices**, not laws: a real service picks them from the real speed of the thing it calls (a timeout a little above its 99th-percentile answer time) and from how much it can afford to wait.

### Connecting back

The simple version said a service can be gone or hung, that hung is worse, and that timeout, retry and breaker each handle part of it. The runs are that sentence measured: gone gives an instant 502 under every policy (and the breaker stops the calls), hung gives 6 s of waiting with no timeout, 1.01 s with one, 3.06 s with retries (worse, not better) and 0.00 s after the breaker has opened. The phone call of the example is the table in point 2: ringing for an hour is policy none, ten rings is the timeout, trying again in a minute is the retry, and not calling for five minutes is the breaker. Doc 12 ([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)) and doc 18 ([doc 18 section 8](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe)) show how Kubernetes adds its own layer on top: it stops sending traffic to an instance that is not ready, but it does not replace the timeouts and breakers inside the code.
