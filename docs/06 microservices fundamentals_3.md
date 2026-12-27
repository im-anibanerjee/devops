# 06 — Microservices fundamentals, part 3 of 4: surviving failure, and finding the other service

[Part 2](06%20microservices%20fundamentals_2.md) showed that a request which crosses services can be slow, can fail at the end of a chain, and can be repeated. This part is the toolbox for exactly those problems: **timeouts, retries with backoff and jitter, the circuit breaker, idempotency keys and bulkheads** ([section 7](#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)), each run for real against a service that can be told to misbehave; and then the question that comes before any call, **how does one service find the address of another** ([section 8](#8-finding-services-service-discovery)).

What ran for real: every resilience demo (a real flaky FastAPI service in its own process, real HTTP calls, real waiting), and one Docker run for names inside a network. Two labelled exceptions: the **jitter** demo is a computation with a seeded random generator (no network involved, said where it appears), and the **registry** of [section 8](#8-finding-services-service-discovery) is an in-memory illustration. Kubernetes discovery was **not run here** (no cluster exists on this machine); [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) covers it.

**Common questions about this part, and where each one is answered:**

- What happens if I call a service with no timeout? → [section 7](#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)
- Why retry with growing waits, and why add randomness (jitter)? → [section 7](#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)
- What are the three states of a circuit breaker, and what does it save? → [section 7](#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)
- How do I stop a retried payment from being charged twice? → [section 7](#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)
- What is a bulkhead, and how does one slow dependency take down a whole service? → [section 7](#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)
- How does a service find another one, and what does Docker do for it? → [section 8](#8-finding-services-service-discovery)
- What is the difference between client-side and server-side discovery? → [section 8](#8-finding-services-service-discovery)

---

## 7. Resilience: timeouts, retries, circuit breaker, idempotency and bulkheads

### Simple version

Calling another service is not like calling a function: the call can be **slow**, can **fail**, and can happen **twice**. Five habits make a service survive that. A **timeout** says "I will wait this long and no longer". A **retry** tries again after a pause that gets longer each time (**backoff**) and has a bit of randomness (**jitter**). A **circuit breaker** stops calling a service that is clearly down, to give it room to recover. An **idempotency key** makes a repeated request harmless (the second "charge this card" does nothing). A **bulkhead** keeps a slow friend from using up all your helpers.

### Real-life example

You phone a restaurant to book a table. You do not hold the line for an hour (**timeout**). If it rings busy you call again after a minute, then after two, not every second, and not at the same moment as everyone else (**backoff and jitter**). After five calls with no answer you stop dialling for a while, because the restaurant is probably closed (**circuit breaker**). When you do get through you quote your booking reference, so that if the line drops and you call again, they do not book you a second table (**idempotency key**). And the restaurant keeps a separate set of waiters for takeaway and for the dining room, so a rush of takeaway orders cannot leave the dining room with no staff (**bulkhead**; the word comes from the sealed compartments of a ship).

### Real-world use case

A checkout page calls a payment provider. Without timeouts, a slow provider ties up every worker of the shop and the whole site hangs, including pages that have nothing to do with payment. Without idempotency keys, a customer whose payment answer was lost on the way is charged twice when the shop retries. These two are the most common causes of "an outage in a partner became our outage" and "customers were charged twice" in post-incident reports.

### Technical deep dive — proven for real

**1. The five tools and what each protects against.**

| tool | the problem | what it does | what it does **not** solve |
|---|---|---|---|
| timeout | the other side is slow or hangs | gives up after N seconds, frees the caller | does not say whether the other side finished the work |
| retry with backoff and jitter | a short, passing failure | tries again, spaced out and spread out | repeats a write that may already have happened; can make an overload worse |
| circuit breaker | the other side is down for a while | stops calling it, so callers fail at once and the service can recover | does not fix the other service; the caller still needs a fallback or an error |
| idempotency key | the same request arrives twice | the second arrival returns the first result and changes nothing | needs the receiver to store keys |
| bulkhead | one dependency is slow and eats all the threads | limits how many calls to one dependency can run at once | does not make the slow dependency faster |

**2. The tools, written out.** `resilience.py` (84 lines) holds the four client-side tools so that every line can be read. Doc 07 has the same ideas in `common/resilient.py`, with more care and with the log lines of [section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id).

```
 1  # four small tools for calling a service that may fail, written out so every line can be read
 2  # the same ideas, with more care, are in accounts-services/common/resilient.py of doc 07
 3  import random
 4  import threading
 5  import time
 6
 7  import httpx
 8
 9
10  def call_with_timeout(url: str, timeout: float | None):
11      '''
12      timeout is seconds, or None for "wait for ever" (the httpx default is 5 seconds, so None has to be asked for on purpose)
13      '''
14      return httpx.get(url, timeout=timeout)
15
16
17  def retry(fn, attempts: int, base: float, jitter: bool, show=print, rng=random):
18      '''
19      try fn up to "attempts" times
20      wait base * 2^n between tries (exponential backoff), or a random time up to that (full jitter)
21      '''
22      for n in range(1, attempts + 1):
23          try:
24              result = fn()
25              show(f"  attempt {n}: ok")
26              return result
27          except Exception as exc:
28              show(f"  attempt {n}: failed ({exc})")
29              if n == attempts:
30                  raise
31              ceiling = base * 2 ** (n - 1)
32              pause = rng.uniform(0, ceiling) if jitter else ceiling
33              show(f"  waiting {pause:.2f}s before attempt {n + 1}  (ceiling {ceiling:.2f}s)")
34              time.sleep(pause)
35
36
37  class CircuitOpen(Exception):
38      pass
39
40
41  class CircuitBreaker:
42      def __init__(self, failures: int, open_seconds: float, show=print):
43          self.limit, self.open_seconds, self.show = failures, open_seconds, show
44          self.state, self.count, self.opened_at = "closed", 0, 0.0
45          self.t0 = time.monotonic()
46
47      def _to(self, new: str) -> None:
48          self.show(f"  [{time.monotonic() - self.t0:5.1f}s] breaker {self.state} -> {new}")
49          self.state = new
50
51      def call(self, fn):
52          if self.state == "open":
53              if time.monotonic() - self.opened_at < self.open_seconds:
54                  raise CircuitOpen("circuit open, call refused without touching the network")
55              self._to("half_open")
56          try:
57              result = fn()
58          except Exception:
59              self.count += 1
60              if self.state == "half_open" or self.count >= self.limit:
61                  self.opened_at = time.monotonic()
62                  self._to("open")
63              raise
64          self.count = 0
65          if self.state != "closed":
66              self._to("closed")
67          return result
68
69
70  class Bulkhead:
71      '''
72      at most "size" calls to one dependency at the same time, the rest are refused at once
73      '''
74
75      def __init__(self, size: int):
76          self.sem = threading.BoundedSemaphore(size)
77
78      def call(self, fn):
79          if not self.sem.acquire(blocking=False):
80              raise RuntimeError("bulkhead full")
81          try:
82              return fn()
83          finally:
84              self.sem.release()
```

**What each part does:**

- Lines 10 to 14, `call_with_timeout`: one `httpx.get` with a `timeout`. The docstring points out that `httpx` waits **5 seconds** by default; "wait for ever" (`None`) has to be asked for on purpose, and some libraries (the Python `requests` package, for example) wait for ever by default, which is why "always set a timeout" is a rule.
- Lines 17 to 34, `retry`: try the function up to `attempts` times. On a failure (line 27) print it, and if it was the last attempt, raise (lines 29 and 30). Otherwise compute the **ceiling** of the wait as `base * 2 ** (n - 1)` (line 31): 0.2 s, 0.4 s, 0.8 s, and so on, that is **exponential backoff**. With `jitter=True` the actual wait is a random number between 0 and the ceiling (line 32), called **full jitter**; without it, the wait is exactly the ceiling. Line 34 sleeps.
- Lines 41 to 67, `CircuitBreaker`: three states kept in `self.state`: `closed`, `open`, `half_open`. `call` (line 51): if the state is `open` and the pause has **not** passed, raise `CircuitOpen` at once without calling anything (lines 52 to 54); if the pause has passed, move to `half_open` (line 55) and let this one call through as a trial. A failure (line 58) adds to the count; in `half_open`, or when the count reaches the limit, the breaker opens and remembers the time (lines 60 to 62). A success resets the count and, if the breaker was not `closed`, closes it (lines 64 to 66). `_to` (lines 47 to 49) prints every change of state with the time.
- Lines 70 to 84, `Bulkhead`: a `BoundedSemaphore` of `size` permits (line 76), a counter of "how many of these calls may run at once". `call` tries to take a permit **without waiting** (line 79); if none is free it raises `bulkhead full` at once (line 80); otherwise it runs the call and always gives the permit back (lines 81 to 84).

The demos talk to a deliberately misbehaving service, `flaky_service.py`. Its `/work` route obeys a configuration set over HTTP: wait `delay` seconds, answer `503` `fail_next` times, or answer `503` always when `down` is set.

```
 1  @app.get("/work")
 2  async def work():
 3      state["calls"] += 1
 4      if state["delay"]:
 5          await asyncio.sleep(state["delay"])
 6      if state["down"]:
 7          return JSONResponse(status_code=503, content={"error": "down"})
 8      if state["fail_next"] > 0:
 9          state["fail_next"] -= 1
10          return JSONResponse(status_code=503, content={"error": "temporary failure"})
11      return {"ok": True, "call": state["calls"]}
```

**What each line does:** line 3 counts every call that really arrives (the proof the demos read back); lines 4 and 5 wait `delay` seconds if one is set; lines 6 and 7 answer `503` while `down`; lines 8 to 10 answer `503` for the next `fail_next` calls and count them down; line 11 is the normal answer.

**3. Timeouts: run for real.** The service answers after 3 seconds. One caller waits for ever, the other for half a second. First the code, then the output.

```
 1  def demo_timeout():
 2      print("the service answers after 3 seconds")
 3      configure(delay=3)
 4      for timeout in (None, 0.5):
 5          out, secs = timed(lambda: call_with_timeout(f"{BASE}/work", timeout).status_code)
 6          print(f"  timeout={timeout}: result {out} after {secs:.2f}s")
 7      print("the service is the same, the caller chose how long to wait")
 8
 9
10  def demo_retry():
11      print("the service fails its first 3 calls, then works")
12      configure(fail_next=3)
13
14      def once():
15          r = httpx.get(f"{BASE}/work", timeout=1)
16          if r.status_code >= 500:
17              raise RuntimeError(f"status {r.status_code}")
18          return r
19
20      print("retry with exponential backoff, no jitter, base 0.2s:")
21      retry(once, attempts=5, base=0.2, jitter=False)
22      configure(fail_next=3)
23      print("retry with full jitter, same base:")
24      retry(once, attempts=5, base=0.2, jitter=True, rng=random.Random(7))
25      print("calls that reached the service in the second run:", httpx.get(f"{BASE}/stats").json()["calls"])
```

**What each part does:** lines 1 to 7 are the timeout demo: make the service slow (line 3), then call it with no timeout and with 0.5 s (lines 4 to 6), measuring how long each call took. Lines 10 to 25 are the retry demo of the next point; `once` (lines 14 to 18) is one call that turns a `503` into an exception, which is what `retry` needs to see.

```
$ python3 resilience_demo.py timeout
=== timeout ===
the service answers after 3 seconds
  timeout=None: result 200 after 3.05s
  timeout=0.5: result ReadTimeout after 0.55s
the service is the same, the caller chose how long to wait
```

**How to read this output:** with `timeout=None` the caller got its `200` after 3.05 s; with `0.5` the caller got `ReadTimeout` after 0.55 s and was free to do something else. **The service is the same; the caller chose how long to wait.** A timeout is not an optional extra: without it, a slow dependency makes every caller slow, and a hung one makes every caller hang. Two warnings. A timeout tells you only that you stopped waiting, **not that the work did not happen** (the idempotency demo below shows the consequence). And timeouts must **nest**: if your caller waits 2 seconds, your own call to the next service must be shorter than that, or your caller has already left by the time you give up.

**4. Retries, backoff and jitter: run for real.** The service fails its first three calls with `503` and then works. The caller retries up to five times, base 0.2 s, once with plain backoff and once with full jitter (a random generator seeded with 7, so the numbers are repeatable).

```
$ python3 resilience_demo.py retry
=== retry ===
the service fails its first 3 calls, then works
retry with exponential backoff, no jitter, base 0.2s:
  attempt 1: failed (status 503)
  waiting 0.20s before attempt 2  (ceiling 0.20s)
  attempt 2: failed (status 503)
  waiting 0.40s before attempt 3  (ceiling 0.40s)
  attempt 3: failed (status 503)
  waiting 0.80s before attempt 4  (ceiling 0.80s)
  attempt 4: ok
retry with full jitter, same base:
  attempt 1: failed (status 503)
  waiting 0.06s before attempt 2  (ceiling 0.20s)
  attempt 2: failed (status 503)
  waiting 0.06s before attempt 3  (ceiling 0.40s)
  attempt 3: failed (status 503)
  waiting 0.52s before attempt 4  (ceiling 0.80s)
  attempt 4: ok
calls that reached the service in the second run: 4
```

**How to read this output:**

- Without jitter, the waits are exactly the ceilings: **0.20, 0.40, 0.80 s**. The fourth attempt works. Every failure of every client would be followed by a retry at the same instant.
- With jitter, the waits are random numbers **below** the ceilings (0.06, 0.06, 0.52 s here), and the work still ended on the fourth attempt. The last line says four calls reached the service in that second run (the service counts its own arrivals), so a retry costs the service one extra call each time: retries **add load** to a service that is already struggling, which is why the number of attempts is small and the waits grow.
- A rule that goes with retries: **retry only what is safe to repeat**. Reading data is. A write is only safe with an idempotency key (below).

**Why jitter: a computation, not a network run.** If 20 clients all fail at the same moment and all use plain backoff, they all come back **together**, and the service that was struggling gets 20 requests in the same instant, again and again. The program below needs no service: it computes when 20 clients would retry, with and without jitter, using a seeded random generator, and counts how many fall in the busiest tenth of a second.

```
 1  def demo_jitter():
 2      print("20 clients all fail at the same moment and all back off, base 1 s: first retry after up to 1 s, second after up to 2 s more")
 3      rng = random.Random(1)
 4      for jitter in (False, True):
 5          first, second = [], []
 6          for _ in range(20):
 7              p1 = rng.uniform(0, 1) if jitter else 1.0
 8              p2 = rng.uniform(0, 2) if jitter else 2.0
 9              first.append(p1)
10              second.append(p1 + p2)
11          for label, times in (("first retry", first), ("second retry", second)):
12              busiest = max(sum(1 for u in times if t <= u < t + 0.1) for t in times)
13              print(f"  jitter={str(jitter):5s} {label:12s}: {len(set(round(t, 3) for t in times)):2d} distinct moments, busiest 0.1 s window gets {busiest:2d} of the 20 requests")
```

**What each part does:** line 3 seeds the random generator (so the run is repeatable). For each setting (line 4) and each of 20 clients (line 6), the first wait is 1 s, or a random number up to 1 s (line 7), and the second wait is 2 s or up to 2 s more (line 8). Lines 11 to 13 count, for each retry round, how many distinct moments there are and the largest number of requests in any 0.1 s window.

```
$ python3 resilience_demo.py jitter
=== jitter ===
20 clients all fail at the same moment and all back off, base 1 s: first retry after up to 1 s, second after up to 2 s more
  jitter=False first retry :  1 distinct moments, busiest 0.1 s window gets 20 of the 20 requests
  jitter=False second retry:  1 distinct moments, busiest 0.1 s window gets 20 of the 20 requests
  jitter=True  first retry : 20 distinct moments, busiest 0.1 s window gets  5 of the 20 requests
  jitter=True  second retry: 20 distinct moments, busiest 0.1 s window gets  3 of the 20 requests
```

**How to read this output:** without jitter, **one** distinct moment and **20 of 20** requests land together, in both rounds (a "retry storm"). With jitter there are **20 distinct moments** and the busiest tenth of a second gets 5 of 20 in the first round and 3 of 20 in the second. The numbers come from a random generator with a fixed seed; a different seed gives slightly different counts, but never the "20 of 20" of the unjittered case.

![Retries with and without jitter](../diagrams/doc06_retry_jitter.png)

**How to read this diagram:** each of the two rows is a time axis from 0 to 3 seconds, and every client starts at the red dot at 0 s (all fail together). **Upper ticks** are each client's first retry, **lower purple ticks** the second retry. In the top row (no jitter, red) all twenty first retries are drawn on the same line at 1 s and all twenty second retries at 3 s: twenty requests at once, twice. In the bottom row (full jitter, green) the same twenty clients are spread over the time axis, so the service sees a trickle. The note at the bottom repeats the measured numbers: 20 of 20 against at most 5.

**5. The circuit breaker: run for real, with the states printed.** The service is made to answer `503` always. The breaker opens after 3 failures in a row and stays open for 2 seconds. Each "call" also asks the service how many calls it really received, so the demo can show which calls were refused **without touching the service**.

```
 1  def demo_breaker():
 2      print("breaker: 3 failures open it for 2 seconds, the service is down, then comes back")
 3      configure(down=True)
 4      br = CircuitBreaker(failures=3, open_seconds=2)
 5
 6      def call():
 7          r = httpx.get(f"{BASE}/work", timeout=1)
 8          if r.status_code >= 500:
 9              raise RuntimeError("503")
10          return r
11
12      def attempt(label):
13          before = httpx.get(f"{BASE}/stats").json()["calls"]
14          try:
15              br.call(call)
16              res = "ok"
17          except CircuitOpen:
18              res = "refused by the breaker"
19          except RuntimeError:
20              res = "service failed"
21          after = httpx.get(f"{BASE}/stats").json()["calls"]
22          print(f"  {label}: {res:25s} (the service received {after - before} call)")
23
24      for i in range(1, 6):
25          attempt(f"call {i}")
26      print("  the service is repaired, waiting 2.2 seconds")
27      configure(down=False)
28      time.sleep(2.2)
29      # configure() reset the stats counter, so the next lines count from zero again
30      attempt("call 6")
31      attempt("call 7")
```

**What each part does:** line 4 creates the breaker (limit 3, pause 2 s); `call` (lines 6 to 10) is one HTTP call that raises on `503`; `attempt` (lines 12 to 22) runs it through the breaker and prints the outcome and how many calls the service got; lines 24 and 25 make five calls while the service is down; lines 26 to 28 repair the service and wait 2.2 s; lines 30 and 31 make two more calls.

```
$ python3 resilience_demo.py breaker
=== breaker ===
breaker: 3 failures open it for 2 seconds, the service is down, then comes back
  call 1: service failed            (the service received 1 call)
  call 2: service failed            (the service received 1 call)
  [  0.2s] breaker closed -> open
  call 3: service failed            (the service received 1 call)
  call 4: refused by the breaker    (the service received 0 call)
  call 5: refused by the breaker    (the service received 0 call)
  the service is repaired, waiting 2.2 seconds
  [  2.5s] breaker open -> half_open
  [  2.6s] breaker half_open -> closed
  call 6: ok                        (the service received 1 call)
  call 7: ok                        (the service received 1 call)
```

**How to read this output:**

- Calls 1 and 2: the service failed, and each reached the service (1 call received).
- Call 3: the third failure, and the line `breaker closed -> open` appears just before the result of call 3, because the breaker changed state **while** call 3 was failing.
- Calls 4 and 5: `refused by the breaker`, and the service received **0 calls**. This is the point of the breaker: the caller fails at once (no waiting, no timeout), and the failing service is left alone to recover.
- After the repair and the 2.2 s wait, call 6 finds the breaker `open` but the pause is over: `open -> half_open` (the trial call), the trial works, `half_open -> closed`, and call 6 is `ok`. Call 7 is a normal call. (The counter shows 1 call received for call 6 because the repair reset the service's counter, as the comment on line 29 of the code says.)

![The circuit breaker: three states](../diagrams/doc06_breaker_states.png)

**How to read this diagram:** the three states are boxes: **closed** (green: calls go through, failures are counted), **open** (red: calls are refused at once) and **half open** (amber: one trial call is allowed). The red arrow along the top is "failures reach the limit" (3 in a row here), going from closed to open. The amber arrow from open to half open is "after the pause" (the label says 5 s because that is the pause of doc 07's gateway; the demo above used 2 s). From half open, a green arrow back to closed means "trial works", and the red arrow back to open means "trial fails": the breaker waits another pause. The two notes at the bottom come from doc 07's run ([doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)): the log lines of the gateway show the same three changes of state, and while the circuit is open a request answers in about 0.00 s instead of waiting 1.01 s for a timeout.

**6. Idempotency keys: run for real.** The `/charge` route of the flaky service takes money, and then answers after `delay` seconds, which stands for "the answer was slow, or lost on the way". With an `Idempotency-Key` header, a key it has seen returns the first result and charges nothing more.

```
 1  @app.post("/charge")
 2  async def charge(idempotency_key: str | None = Header(default=None)):
 3      '''
 4      takes money, then answers after state.delay seconds (a slow answer, or an answer lost on the way)
 5      with an Idempotency-Key header a repeated key returns the first result and charges nothing more
 6      '''
 7      state["calls"] += 1
 8      if idempotency_key and idempotency_key in charges:
 9          return {**charges[idempotency_key], "replayed": True}
10      charge_id = f"ch_{len(charge_log) + 1}"
11      charge_log.append(charge_id)
12      result = {"charge_id": charge_id}
13      if idempotency_key:
14          charges[idempotency_key] = result
15      await asyncio.sleep(state["delay"])
16      return {**result, "replayed": False}
```

**What each line does:** line 7 counts the arrival. Lines 8 and 9: if a key was sent and has been seen, return the stored result with `replayed: true` and **do nothing else**. Lines 10 to 12: otherwise make a new charge (`ch_1`, `ch_2`, and so on) and write it in the log of real charges. Lines 13 and 14: if a key was sent, remember the result under it. Line 15 waits (the slow answer). Line 16 answers. The charge is made **before** the wait, as a real payment would be.

```
 1  def demo_idempotency():
 2      print("a charge call whose answer is slower than the caller's patience, so the caller retries")
 3      for keyed in (False, True):
 4          configure(delay=1.0)
 5          headers = {"Idempotency-Key": "order-1001-charge"} if keyed else {}
 6          outcome = []
 7          for attempt in (1, 2):
 8              try:
 9                  r = httpx.post(f"{BASE}/charge", headers=headers, timeout=0.4)
10                  outcome.append(f"attempt {attempt}: {r.json()}")
11              except httpx.TimeoutException:
12                  outcome.append(f"attempt {attempt}: timed out")
13          time.sleep(1.2)
14          r = httpx.post(f"{BASE}/charge", headers=headers, timeout=3)
15          outcome.append(f"attempt 3 (after waiting): {r.json()}")
16          s = httpx.get(f"{BASE}/stats").json()
17          print(f"  idempotency key {'sent' if keyed else 'NOT sent'}:")
18          for o in outcome:
19              print("   ", o)
20          print(f"    charges really made: {s['charges_made']} {s['charge_ids']}")
```

**What each part does:** lines 3 and 4 run the demo twice, without and with a key, each time with a 1-second slow answer. Line 5 chooses the headers. Lines 7 to 12 make two attempts with a patience of 0.4 s each, so both time out. Lines 13 to 15 wait 1.2 s and make a third attempt with a patience of 3 s. Lines 16 to 20 print what happened and the list of charges that were **really made**.

```
$ python3 resilience_demo.py idempotency
=== idempotency ===
a charge call whose answer is slower than the caller's patience, so the caller retries
  idempotency key NOT sent:
    attempt 1: timed out
    attempt 2: timed out
    attempt 3 (after waiting): {'charge_id': 'ch_3', 'replayed': False}
    charges really made: 3 ['ch_1', 'ch_2', 'ch_3']
  idempotency key sent:
    attempt 1: timed out
    attempt 2: {'charge_id': 'ch_1', 'replayed': True}
    attempt 3 (after waiting): {'charge_id': 'ch_1', 'replayed': True}
    charges really made: 1 ['ch_1']
```

**How to read this output:**

- **No key:** attempts 1 and 2 both timed out, yet each one made a charge on the other side, because a timeout only means "I stopped waiting". Attempt 3 charged again. The customer's card was charged **three times**: `ch_1`, `ch_2`, `ch_3`.
- **With a key:** attempt 1 timed out but the charge `ch_1` was made and stored under the key. Attempt 2 got `ch_1` back at once, with `replayed: True`, and attempt 3 as well. **One charge in total.**
- The rule: **a retry of a write needs an idempotency key**, generated **once** by the caller for one business action (here `order-1001-charge`) and sent unchanged with every retry. It is the receiver's job to store the key and the first result. Doc 07's transfers service does this: its run shows a second POST with the same `Idempotency-Key` returning the same transfer with no second movement of money ([doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), [doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)).

**7. Bulkheads: run for real.** One worker pool of 4 threads serves two dependencies: `/slow` (2 seconds) and `/fast`. Eight slow calls arrive, then three fast ones. Without a bulkhead, the slow calls occupy every thread. With a bulkhead of 2 slow calls at a time, two threads always remain for everything else.

```
 1  def run_pool(pool_size, bulkhead):
 2      pool = ThreadPoolExecutor(pool_size)
 3      guard = Bulkhead(2) if bulkhead else None
 4
 5      def slow_call():
 6          try:
 7              (guard.call if guard else (lambda f: f()))(lambda: httpx.get(f"{BASE}/slow", timeout=10))
 8              return "ok"
 9          except RuntimeError:
10              return "refused"
11
12      def fast_call():
13          t = time.perf_counter()
14          httpx.get(f"{BASE}/fast", timeout=10)
15          return time.perf_counter() - t
16
17      slow_futures = [pool.submit(slow_call) for _ in range(8)]
18      time.sleep(0.2)
19      start_t = time.perf_counter()
20      fast_futures = [pool.submit(fast_call) for _ in range(3)]
21      for f in fast_futures:
22          f.result()
23      fast_total = time.perf_counter() - start_t
24      slow_results = [f.result() for f in slow_futures]
25      pool.shutdown()
26      return fast_total, slow_results
27
28
29  def demo_bulkhead():
30      print("one worker pool of 4 threads serves two dependencies: /slow (2 s) and /fast. 8 slow calls arrive, then 3 fast ones")
31      for bulkhead in (False, True):
32          fast_total, slow_results = run_pool(4, bulkhead)
33          print(f"  bulkhead={bulkhead}: the 3 fast calls were all done {fast_total:.2f}s after they were asked for; slow calls: {slow_results.count('ok')} ok, {slow_results.count('refused')} refused at once")
```

**What each part does:** `run_pool` (lines 1 to 26) makes a pool of 4 threads and, if asked, a `Bulkhead(2)` (line 3); `slow_call` (lines 5 to 10) runs inside the bulkhead and reports `ok` or `refused`; `fast_call` (lines 12 to 15) measures one call to `/fast`; lines 17 to 23 submit eight slow calls, wait 0.2 s, submit three fast calls and time how long they take. `demo_bulkhead` (lines 29 to 33) runs it without and with the bulkhead.

```
$ python3 resilience_demo.py bulkhead
=== bulkhead ===
one worker pool of 4 threads serves two dependencies: /slow (2 s) and /fast. 8 slow calls arrive, then 3 fast ones
  bulkhead=False: the 3 fast calls were all done 4.09s after they were asked for; slow calls: 8 ok, 0 refused at once
  bulkhead=True: the 3 fast calls were all done 0.05s after they were asked for; slow calls: 2 ok, 6 refused at once
```

**How to read this output:**

- **No bulkhead:** the three fast calls took **4.09 s**, for a call that needs a few milliseconds. The four threads were busy with slow calls (two rounds of 2 s each), so the fast calls waited in the pool's queue behind them. A slow dependency made an unrelated fast one slow: this is how one sick dependency takes a whole service down.
- **With the bulkhead:** the fast calls took **0.05 s**. Only two slow calls were allowed to run at once; the other six were **refused at once**, which frees their threads (2 ok, 6 refused). The price is explicit: six callers got an error immediately, which they must handle, instead of waiting in a queue that nobody can serve in time. A bulkhead trades some failures for the health of everything else.

**8. How the five fit together.** A well-behaved call to another service: a **timeout** so that it ends; a **retry** only for safe, repeatable calls, with backoff and jitter and a small attempt limit; an **idempotency key** on every write that may be retried; a **circuit breaker** so that a service known to be down is not called at all; and a **bulkhead** so that one dependency cannot use every thread. Doc 07 puts all five in the gateway and the transfers service of the Accounts API and proves each with the same kind of printed states: [doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker). On Kubernetes, the platform adds **readiness probes** that stop sending traffic to a Pod that is not ready ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)) and **restarts**, but none of this replaces the timeouts and breakers inside the code.

### Connecting back

The simple version named five habits. Each has a run: the timeout turned a 3-second wait into a 0.55-second give-up; backoff and jitter spread the retries (20 of 20 requests at one instant became at most 5); the breaker printed `closed -> open -> half_open -> closed` and refused calls 4 and 5 without touching the service; the idempotency key turned three charges into one; the bulkhead turned a 4.09-second wait for a fast call into 0.05 s. The restaurant phone call is the same story: do not wait for ever, call again in a growing and random pause, stop when it is clearly closed, quote the booking reference, and keep separate waiters.

---

## 8. Finding services: service discovery

### Simple version

Before service A can call service B, it needs B's **address**. Addresses change: B is moved, copied, restarted, scaled up. Writing an address in A's configuration breaks the day B moves. **Service discovery** means A uses B's **name**, and something keeps a list of which addresses belong to that name right now, dropping the ones that stopped answering.

### Real-life example

A company phone directory. You look up "Accounts desk" and dial the number it gives. When the accounts team moves floor or adds a second desk, the directory is updated, and your habit of dialling "Accounts desk" keeps working. A desk that goes home is taken off the list.

### Real-world use case

Docker gives every container on a user-defined network a name that other containers can use; Kubernetes gives every Service a stable name and a stable virtual address that spread calls over the Pods behind it. In both cases, the Accounts API's connection string says `db` or `accounts`, never `172.23.0.2`.

### Technical deep dive — proven for real, with one labelled illustration

**1. The idea in its smallest form: an illustration.** `discovery_demo.py` is a registry kept in a Python object. It is **not** what Docker or Kubernetes run; it is what they do, in 33 lines: instances register, send heartbeats, and a lookup returns only the live ones.

```
 1  # doc 06 section discovery: a service registry, in memory, as an ILLUSTRATION of what Docker's DNS and Kubernetes do for you
 2  # instances register themselves and send heartbeats, a caller asks the registry for the name, a silent instance is dropped
 3  import itertools
 4  import time
 5
 6
 7  class Registry:
 8      def __init__(self, ttl):
 9          self.ttl, self.items = ttl, {}
10
11      def register(self, name, address):
12          self.items.setdefault(name, {})[address] = time.monotonic()
13
14      heartbeat = register
15
16      def lookup(self, name):
17          now = time.monotonic()
18          alive = [a for a, seen in self.items.get(name, {}).items() if now - seen <= self.ttl]
19          return alive
20
21
22  reg = Registry(ttl=1.0)
23  for addr in ("10.0.0.11:8000", "10.0.0.12:8000", "10.0.0.13:8000"):
24      reg.register("accounts", addr)
25  print("registered:", reg.lookup("accounts"))
26  rr = itertools.cycle(reg.lookup("accounts"))
27  print("six calls to the name 'accounts', round robin:", [next(rr) for _ in range(6)])
28  time.sleep(0.6)
29  reg.heartbeat("accounts", "10.0.0.11:8000")
30  reg.heartbeat("accounts", "10.0.0.12:8000")
31  time.sleep(0.6)
32  print("instance 3 stopped sending heartbeats 1.2 s ago, the lookup now gives:", reg.lookup("accounts"))
33  print("the caller never wrote an address: it asked for a name, and the answer follows the instances that are alive")
```

**What each part does:**

- Lines 7 to 19, `Registry`: `register` (line 11) stores the time at which an instance of a name was last seen; `heartbeat` is the same call (line 14), because "I am still here" is "register again". `lookup` (lines 16 to 19) returns only instances seen less than `ttl` (here 1 second) ago.
- Lines 22 to 25: three instances of `accounts` register; the lookup returns all three.
- Lines 26 and 27: `itertools.cycle` hands out the addresses in turn: **round robin**, the simplest way to spread calls.
- Lines 28 to 32: wait 0.6 s, instances 1 and 2 send a heartbeat, wait 0.6 s again. Instance 3 has been silent for 1.2 s, longer than the `ttl`, so the lookup no longer returns it.

```
$ python3 discovery_demo.py
registered: ['10.0.0.11:8000', '10.0.0.12:8000', '10.0.0.13:8000']
six calls to the name 'accounts', round robin: ['10.0.0.11:8000', '10.0.0.12:8000', '10.0.0.13:8000', '10.0.0.11:8000', '10.0.0.12:8000', '10.0.0.13:8000']
instance 3 stopped sending heartbeats 1.2 s ago, the lookup now gives: ['10.0.0.11:8000', '10.0.0.12:8000']
the caller never wrote an address: it asked for a name, and the answer follows the instances that are alive
```

**How to read this output:** the three addresses come back; six calls are spread 1, 2, 3, 1, 2, 3; and after instance 3 stops its heartbeats, the lookup returns two addresses. The caller **never wrote an address**: it asked for a name. The addresses (`10.0.0.x`) are made up for the illustration.

**2. The same idea in Docker: run for real.** On a user-defined network Docker's built-in DNS server answers for container names and for **aliases** ([doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) shows the mechanism, the address `127.0.0.11`, and why the default bridge has no names). Two containers get the same alias `web`, then a third container looks up three names and calls one. The script, as run (it needs Docker; on your own machine use `python:3.13-slim` in place of `pybase:2`):

```
 1  # doc 06 section discovery: names inside a docker network (needs docker and pybase:2, or python:3.13-slim on your own machine)
 2  docker network create d06-net
 3  docker run -d --name d06-web1 --network d06-net --network-alias web pybase:2 python3 -m http.server 8000
 4  docker run -d --name d06-web2 --network d06-net --network-alias web pybase:2 python3 -m http.server 8000
 5  sleep 2
 6  docker inspect -f '{{.Name}} {{(index .NetworkSettings.Networks "d06-net").IPAddress}}' d06-web1 d06-web2
 7  docker run --rm --network d06-net pybase:2 python3 -c "
 8  import socket, urllib.request
 9  for name in ('d06-web1', 'web', 'nothing-here'):
10      try:
11          addrs = sorted({a[4][0] for a in socket.getaddrinfo(name, 8000, socket.AF_INET)})
12          print(name, '->', addrs)
13      except socket.gaierror as e:
14          print(name, '-> lookup failed:', e)
15  print('GET http://web:8000/ ->', urllib.request.urlopen('http://web:8000/', timeout=3).status)
16  "
17  docker rm -f d06-web1 d06-web2 >/dev/null
18  docker network rm d06-net
```

**What each line does:**

- Line 2 creates the network `d06-net`. Lines 3 and 4 start two containers on it, each running Python's built-in web server on port 8000, both with `--network-alias web`: one name, two instances.
- Line 5 gives them two seconds to start. Line 6 prints each container's IP address, read from `docker inspect`.
- Lines 7 to 16 run a throw-away container on the same network with a short Python program: for each of three names (`d06-web1`, `web`, `nothing-here`) it asks the resolver for IPv4 addresses (line 11) and prints them or the failure (lines 13 and 14); line 15 then calls `http://web:8000/`.
- Lines 17 and 18 remove both containers and the network.

```
$ docker network create d06-net
d230df4ecc038b16b45e8d7992f39f91a432e108e9dba38f6dbf5a77c15c9e7e
$ docker run -d --name d06-web1 --network d06-net --network-alias web pybase:2 python3 -m http.server 8000
a6e72901aa1f
$ docker run -d --name d06-web2 --network d06-net --network-alias web pybase:2 python3 -m http.server 8000
cf151b41237b
$ docker inspect -f "{{.Name}} {{(index .NetworkSettings.Networks \"d06-net\").IPAddress}}" d06-web1 d06-web2
/d06-web1 172.23.0.2
/d06-web2 172.23.0.3
$ docker run --rm --network d06-net pybase:2 python3 -c "<resolve three names, call one>"
d06-web1 -> ['172.23.0.2']
web -> ['172.23.0.2', '172.23.0.3']
nothing-here -> lookup failed: [Errno -2] Name or service not known
GET http://web:8000/ -> 200
$ docker rm -f d06-web1 d06-web2 ; docker network rm d06-net
d06-net
```

**How to read this output:**

- `d06-web1 -> 172.23.0.2`: a container's own name resolves to its IP. The IP was assigned at start and would change after a restart, so nobody should write it down.
- `web -> 172.23.0.2, 172.23.0.3`: the **alias** resolves to **both** containers. The caller wrote one name and the network supplied the list. This is discovery with the list kept by Docker's DNS.
- `nothing-here -> lookup failed: [Errno -2] Name or service not known`: an unknown name fails cleanly, which is what a mistyped service name looks like (the first thing to check when "service A cannot reach service B").
- `GET http://web:8000/ -> 200`: the call through the alias works. The output does not say which of the two containers answered; the run proves that the name resolves and answers, not how the choice is made (that is left to the client's resolver, often the first address in the list, which is why DNS is a crude load balancer).
- What this does **not** do: it does not remove a container that is up but unhealthy, and the resolver may keep an old answer for a while. Health checks and restart ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)) and, on Kubernetes, readiness probes and Endpoints ([doc 10 section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)) are what keep the list honest.

**3. Client-side and server-side discovery.**

| style | who picks the instance | example |
|---|---|---|
| **client-side** | the caller asks a registry for the list and picks one itself (the registry demo above, round robin in the caller) | libraries such as Netflix Eureka with a client; DNS with several addresses |
| **server-side** | the caller calls one stable address, and something in the middle picks an instance | a load balancer; a **Kubernetes Service**, whose virtual IP is turned into one Pod by kube-proxy ([doc 10 section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)) |

Both exist so that the caller never holds an address. Kubernetes uses the server-side style: a Service has a name (`accounts-api.accounts-dev.svc.cluster.local`) and a virtual address, and the Endpoints behind it are updated as Pods come and go ([doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)); **none of that was run here**, because there is no cluster on this machine.

**4. Where the names come from in the series.** The Accounts API reaches its database as `db` in Compose ([doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)); doc 07 gives the gateway and the three services the names `gateway`, `accounts`, `transfers` and `notifications` and passes each address as an environment variable (`ACCOUNTS_URL` and the others, [doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)); on Kubernetes the same names become Service names ([doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)). Keeping the address in an environment variable is factor III of [section 10](06%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder).

### Connecting back

The simple version said a service uses a name and something keeps the list. The registry demo does that in memory (and drops a silent instance). The Docker run does it with real containers: one alias, two addresses, an unknown name that fails, and a call that works by name. The company directory is the DNS server, and "taken off the list when they go home" is the heartbeat that stopped, or a container that no longer exists.
