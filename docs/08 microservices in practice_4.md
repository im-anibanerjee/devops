# 08 — Microservices in practice, part 4 of 5: one id through every log line, and a transfer that can be undone

[Part 3](08%20microservices%20in%20practice_3.md) showed how the system behaves when a service fails. This part is about two things that make a system of several programs **possible to operate**. The first is the **correlation id** ([section 6](#6-one-correlation-id-through-every-call-and-every-log-line)): one short value made at the gateway and written on every log line of every service, so that one `grep` shows the whole journey of one request. The second is the **saga** ([section 7](#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)): how a transfer that spans services is run as steps with undo steps, how a **half-finished** transfer looks in the data, how a **crash between two steps** is repaired, and what the design still cannot do.

What ran for real: the real services as processes, a real transfer followed through fifteen log lines, a real refusal (a frozen account) that triggered a real compensation, and a real crash of the transfers service with a real recovery after the restart.

**Common questions about this part, and where each one is answered:**

- How does one id get from the gateway into every service's log? → [section 6](#6-one-correlation-id-through-every-call-and-every-log-line)
- Why a context variable and a middleware, and what does each log line contain? → [section 6](#6-one-correlation-id-through-every-call-and-every-log-line)
- How do I read the nested times of one request across four services? → [section 6](#6-one-correlation-id-through-every-call-and-every-log-line)
- What is a saga, and what are its steps and compensations in this code? → [section 7](#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)
- What does a repeated request with an idempotency key do? → [section 7](#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)
- What happens to the money when the second step fails, and when the service crashes between the steps? → [section 7](#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)
- What can this saga not do (isolation, a lost notification, a transfer stuck before the debit)? → [section 7](#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)

---

## 6. One correlation id through every call and every log line

### Simple version

When a request travels through four programs, each program writes its own log. Without a **shared label** the four logs are four piles of unrelated lines. The fix is a **correlation id**: the first program (the gateway) makes a short random id for the request, **passes it on in a header** with every call it makes, and **every program writes it on every log line** it prints for that request. Then one search for that id returns all the lines, from all the programs, and sorting them by time tells the story of the request from start to end.

### Real-life example

A courier company puts one **tracking number** on a parcel. The sorting centre, the truck, the depot and the doorstep scan each write "parcel 7391 scanned here, at this time" in their own books. When the customer asks "where is my parcel?", the company does not read four books page by page: it asks each for "7391" and puts the lines in time order.

### Real-world use case

The 2 a.m. question "why did this customer's transfer fail?" In a system of four services there is no single log to read. With a correlation id the answer is one search in the log tool (Kibana, Loki, CloudWatch, or `grep` on a laptop) and the id is also given to the customer in the response header, so support can ask for it. Doc 07 ([logs, metrics, traces](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)) explains the idea and the tools; this section is the working code.

### Technical deep dive

**1. The log line, `common/logs.py`.** Every line of every service goes through one function, so every line has the same shape.

```
 1  # plumbing shared by all four services: the correlation id and one log line format
 2  # copied into every image at build time, it holds no business rules
 3  import contextvars
 4  import os
 5  import sys
 6  import time
 7  import uuid
 8
 9  SERVICE = os.environ.get("SERVICE_NAME", "unknown")
10  correlation_id = contextvars.ContextVar("correlation_id", default="-")
11
12
13  def new_correlation_id() -> str:
14      return uuid.uuid4().hex[:12]
15
16
17  def log(event: str, **fields) -> None:
18      # one line per event: time, service, correlation id, then key=value pairs
19      stamp = time.strftime("%H:%M:%S", time.gmtime()) + f".{int(time.time() * 1000) % 1000:03d}"
20      extra = " ".join(f"{k}={v}" for k, v in fields.items())
21      print(f"{stamp} service={SERVICE} cid={correlation_id.get()} event={event} {extra}".rstrip(), file=sys.stdout, flush=True)
```

**What each part does:**

- Line 9: the name of the service comes from the environment (`SERVICE_NAME`): the same file is copied into every image and prints its own name.
- Line 10: **`correlation_id` is a `ContextVar`**, a variable that has a **separate value for each request** that is being handled at the same time. A plain global variable would be shared by all concurrent requests and one request would overwrite another's id. The default `-` is what a line prints when it is written outside any request (at start-up, for example).
- Lines 13 and 14: a new id is 12 characters of a random UUID (`uuid4().hex[:12]`, for example `500da8f7a1a9`).
- Lines 17 to 21, `log`: the line is built from the time in UTC with milliseconds (line 19), the service name, the correlation id, the event name, and then the extra fields as `key=value` pairs (line 20). It is printed to **standard output** with `flush=True` (line 21): no log file is written by the service. In process mode the demo's starter redirects standard output to a file; in a container the platform collects it ([doc 05](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies); `docker compose logs` and `kubectl logs` read the same stream, [doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)). That is factor XI of [doc 07](07%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder).

**2. The middleware, `common/middleware.py`.** The same idea as the `RequestTimingMiddleware` of the FastAPI series: a class that runs around every request, so no route has to remember to do it.

```
 1  import time
 2
 3  from starlette.middleware.base import BaseHTTPMiddleware
 4
 5  from common.logs import correlation_id, log, new_correlation_id
 6
 7  HEADER = "X-Correlation-ID"
 8
 9
10  class CorrelationMiddleware(BaseHTTPMiddleware):
11      '''
12      same idea as RequestTimingMiddleware of the fastapi series
13      it runs around every request, so no route has to remember it
14      it reads the id from the header, or makes one when this service is the first stop
15      '''
16
17      async def dispatch(self, request, call_next):
18          cid = request.headers.get(HEADER) or new_correlation_id()
19          token = correlation_id.set(cid)
20          start = time.perf_counter()
21          status = 500
22          try:
23              response = await call_next(request)
24              status = response.status_code
25          finally:
26              if request.url.path != "/healthz":
27                  log("request", method=request.method, path=request.url.path, status=status,
28                      ms=f"{(time.perf_counter() - start) * 1000:.1f}")
29              correlation_id.reset(token)
30          response.headers[HEADER] = cid
31          return response
```

**What each part does:**

- Line 7: the header name, `X-Correlation-ID`. It is a constant in one place; the resilient client imports it to send the same name.
- Lines 10 to 15: the class and its docstring. `BaseHTTPMiddleware` (from Starlette, which FastAPI is built on) calls `dispatch` for every request.
- **Line 18: the id is the header's value if the request has one, otherwise a new id.** So the gateway, which is the first stop, makes one; the three services, which receive it in the header, reuse it. A caller who brings its own id keeps it.
- Line 19: set the context variable to this id and keep the `token` that `set` returns; line 29 uses the token to put the previous value back when the request ends.
- Lines 20 to 24: start a timer, assume a status of 500 in case of an exception, and run the rest of the app (`call_next`), keeping the real status when it returns.
- Lines 25 to 29, `finally`: **log one `request` line for every request**, with method, path, status and the milliseconds it took (lines 26 to 28), except for `/healthz` (line 26) so that the health checks of Docker, every five seconds, do not fill the logs. Then reset the context variable (line 29).
- Lines 30 and 31: put the id into the **response** header too, so the caller can read it (and give it to support).

The id also leaves the service: `ResilientClient.request` copies `correlation_id.get()` into the header of every outgoing call (line 81 of `resilient.py`, [section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)). The three pieces together are the whole mechanism: **make or read the id** (middleware), **write it on every line** (`log`), **pass it on** (client).

![One transfer, hop by hop](../diagrams/doc08_transfer_hops.png)

**How to read this diagram:** five lanes, left to right: the client, the gateway, the transfers service, the accounts service and the notifications service. Time goes **down**. The first blue arrow is the client's `POST /transfers` with an idempotency key; the second is the gateway's forwarding of it, with the correlation id added. The three green arrows are transfers' calls: debit Asha, credit Ben, and the signed event to notifications; each carries the **same id** in the `X-Correlation-ID` header. The two grey arrows at the bottom are the answers going back: `201 COMPLETED` to the gateway, then the answer to the client with the id in the response header. The note in the middle reminds that the transfers service writes the state of the transfer to its own database at each step ([section 7](#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)).

**3. One transfer, fifteen lines: run for real.** The transfer of 2500 cents from Asha to Ben of [section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) (`flow.txt`) made the id `500da8f7a1a9`. After the run the four log files were searched for that id and the lines sorted by time:

```
$ grep -h cid=500da8f7a1a9 $DIR/*.log | sort
12:15:39.181 service=transfers cid=500da8f7a1a9 event=transfer_state transfer_id=845660154e state=PENDING reason=-
12:15:39.203 service=accounts cid=500da8f7a1a9 event=moved kind=debit account=1 amount_cents=2500 transfer_id=845660154e
12:15:39.222 service=accounts cid=500da8f7a1a9 event=request method=POST path=/accounts/1/debit status=200 ms=21.9
12:15:39.227 service=transfers cid=500da8f7a1a9 event=call target=accounts method=POST path=/accounts/1/debit attempt=1 outcome=ok ms=46
12:15:39.231 service=transfers cid=500da8f7a1a9 event=transfer_state transfer_id=845660154e state=DEBITED reason=-
12:15:39.235 service=accounts cid=500da8f7a1a9 event=moved kind=credit account=2 amount_cents=2500 transfer_id=845660154e
12:15:39.251 service=accounts cid=500da8f7a1a9 event=request method=POST path=/accounts/2/credit status=200 ms=19.0
12:15:39.252 service=transfers cid=500da8f7a1a9 event=call target=accounts method=POST path=/accounts/2/credit attempt=1 outcome=ok ms=21
12:15:39.263 service=transfers cid=500da8f7a1a9 event=transfer_state transfer_id=845660154e state=COMPLETED reason=-
12:15:39.293 service=notifications cid=500da8f7a1a9 event=stored event_id=845660154e:COMPLETED transfer_id=845660154e
12:15:39.294 service=notifications cid=500da8f7a1a9 event=request method=POST path=/events status=200 ms=23.1
12:15:39.299 service=transfers cid=500da8f7a1a9 event=call target=notifications method=POST path=/events attempt=1 outcome=ok ms=36
12:15:39.300 service=transfers cid=500da8f7a1a9 event=request method=POST path=/transfers status=201 ms=150.5
12:15:39.308 service=gateway cid=500da8f7a1a9 event=call target=transfers method=POST path=/transfers attempt=1 outcome=ok ms=160
12:15:39.308 service=gateway cid=500da8f7a1a9 event=request method=POST path=/transfers status=201 ms=177.2

$ grep -c cid=500da8f7a1a9 $DIR/<service>.log   (lines per service)
gateway 2
transfers 7
accounts 4
notifications 2
```

**How to read this output:**

- Each line starts with the time (UTC, milliseconds), then `service=` (who wrote it), then `cid=` (**the same id on every line**), then `event=` and the fields. The first block is the 15 lines in time order; the last block counts the lines per service: **gateway 2, transfers 7, accounts 4, notifications 2**, 15 in all.
- Read it as a story. At 12:15:39.181 transfers writes the record `PENDING`. Then accounts **moves** the debit (`event=moved kind=debit`), accounts logs the `request` that ended (status 200, 21.9 ms), transfers logs its `call` to accounts (`outcome=ok`, 46 ms) and sets `DEBITED`. The same three-line pattern repeats for the credit and ends with `COMPLETED`. Then notifications stores the event, and transfers logs the call to notifications. The last two lines are the outer frames: transfers' own `request` (150.5 ms) and the gateway's `call` to transfers (160 ms) and `request` (177.2 ms).
- **The times nest.** The gateway request took 177.2 ms; inside it the call to transfers took 160 ms (so about 17 ms were spent in the gateway itself); inside that the transfers request took 150.5 ms; inside that were the debit call (46 ms), the credit call (21 ms) and the notification call (36 ms), plus the database writes. Every service writes its request line when the request **ends**, which is why the outer lines come last. This is a cheap way to see **where the time went** without any tracing system: the debit call took 46 ms as seen by transfers, but the accounts request line says 21.9 ms, so about 24 ms were spent outside the accounts code (connecting and waiting for a worker).
- Nothing here needed a tool: it is `grep -h cid=500da8f7a1a9 *.log | sort`. In a real system a log collector gathers the lines from all containers into one place, and the same filter is typed into its search box.

![One id across four log files](../diagrams/doc08_correlation.png)

**How to read this diagram:** the blue box at the top is the id and where it was born (the gateway, for the `POST /transfers`). The four arrows go to the four services, and each service box shows how many lines carry the id and what kind of lines they are: the gateway wrote 2 (its `request` and its `call` to transfers); transfers wrote 7 (three `transfer_state` lines, three `call` lines and its `request`); accounts wrote 4 (two `moved` lines and two `request` lines); notifications wrote 2 (`stored` and `request`). The bottom line is the sum, 15, the same as the count in the run above. The grey text at the left is the one command that gathers them.

**4. A caller's own id, and a refused request: run for real.** The middleware keeps an id the caller brings. Two requests with ids made up for the test:

```
$ curl -s -i .../accounts/1 -H "X-Correlation-ID: ani-demo-0001"      (the caller brings its own id)
HTTP/1.1 200 OK
x-correlation-id: ani-demo-0001
{"id":1,"holder":"Asha","balance_cents":9700,"frozen":false}
$ grep -h cid=ani-demo-0001 $DIR/*.log | sort
15:05:32.758 service=accounts cid=ani-demo-0001 event=request method=GET path=/accounts/1 status=200 ms=1.4
15:05:32.759 service=gateway cid=ani-demo-0001 event=call target=accounts method=GET path=/accounts/1 attempt=1 outcome=ok ms=3
15:05:32.759 service=gateway cid=ani-demo-0001 event=request method=GET path=/accounts/1 status=200 ms=4.7
$ curl -s -i .../accounts/1 -H "X-API-Key: wrong" -H "X-Correlation-ID: ani-demo-0002"      (rejected at the gateway)
HTTP/1.1 401 Unauthorized
x-correlation-id: ani-demo-0002
$ grep -h cid=ani-demo-0002 $DIR/*.log | sort
15:05:33.080 service=gateway cid=ani-demo-0002 event=rejected reason=bad or missing api key
15:05:33.080 service=gateway cid=ani-demo-0002 event=request method=GET path=/accounts/1 status=401 ms=0.7
```

**How to read this output:** the first request carries `X-Correlation-ID: ani-demo-0001`. The answer carries the **same** id in its response header, and the three log lines found by that id are accounts' `request` line, the gateway's `call` and the gateway's `request`: the gateway kept the id and forwarded it, accounts logged it. The second request has the **wrong key**: `401`, the answer still carries the id, and the log search finds two lines, both from the gateway (`event=rejected` with the reason, and its `request` line with `status=401`). A rejected request never reached a service, and **its trace is complete anyway**: support can find a refused request by its id.

**5. What this does not give you, and one risk.** There is **no timeline view**, no parent-child relation between calls and no sampling: that is what a tracing system adds (OpenTelemetry and Jaeger, named in [doc 07](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id); none was run here). The id is a label, and the order of lines comes from the clocks of the machines (on one machine, one clock; across machines clocks differ by a little, which is why tracing systems record durations on the caller side). One **risk found by reading the code, not run**: the middleware accepts any value in the header, so a caller can send an id with spaces or `=` signs and make the lines harder to parse. A production version would check the length and characters and make a new id when the value is not acceptable.

### Connecting back

The simple version said the gateway makes an id, passes it in a header, and every program writes it on every line, so one search tells the story. `ContextVar` (line 10 of `logs.py`) is "every program remembers the id for this request", line 18 of the middleware is "makes one or reuses the one it got", line 81 of the client is "passes it on in a header", and the run is the search that returned the story, in time order, with the nesting of the times as a bonus. The parcel of the example is the transfer: the tracking number is `cid`, the four books are the four log files and the question "where is my parcel?" is `grep`.

---

## 7. A transfer across two services, and the saga that undoes a half-finished one

### Simple version

A transfer is **two steps in two places**: take the money from Asha, give it to Ben. If the second step fails after the first has worked, Asha has lost money and Ben has not gained it. Nobody can make both steps happen **at the same instant** across two programs, so the answer is a **saga**: do the steps one at a time, **write down after each step where you are**, and give every step an **undo**. If step 2 fails, run the undo of step 1 (give Asha her money back, a **refund**). If the program crashes between the steps, the written record says where it stopped, and a **recovery** step finishes the job after the restart. And because any message can arrive twice, every step must be **safe to repeat**.

### Real-life example

Sending a registered parcel and a payment together: you pay the post office (step 1), then the post office hands the parcel to the courier (step 2). If the courier refuses the parcel, the post office does not keep your money: it **refunds** you (the undo of step 1). If the post office's computer dies after taking your money and before handing over the parcel, the receipt in your hand (the record) lets the clerk pick up exactly where it stopped when the computer is back.

### Real-world use case

Booking a trip: reserve a flight, reserve a hotel, charge the card. Each is a different company's system, there is no database transaction across them, and any can fail after the earlier ones succeeded. Travel sites, order systems and payment processors all run sagas (often with a workflow engine) with compensation steps (cancel the flight, release the room, refund the card) and with a **recovery job** that finds orders stuck half way.

### Technical deep dive

**1. The shape: orchestration with a state per transfer.** The transfers service is the **orchestrator**: one place decides the order of the steps and what to do on a failure ([doc 07](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) compares this with **choreography**, where each service reacts to the previous one's events and nobody holds the whole plan). Each transfer has a **state** in `transfers.db`, and the state changes only **after** the step it names is known to have worked:

![The states of one transfer](../diagrams/doc08_saga_states.png)

**How to read this diagram:** the top row is the happy path: **PENDING** (the record exists) to **DEBITED** (Asha is charged) to **COMPLETED** (Ben is credited). The red arrows go down: from PENDING, if the debit is refused (not enough money, no such account) or cannot be done, the transfer ends in **FAILED** and nothing was moved; from DEBITED, if the credit fails (the green-to-red arrow reads "credit failed, account frozen"), the transfer goes to **COMPENSATING** (a refund is due) and then, when the refund works, to **COMPENSATED** (Asha has her money back). The purple arc above the top row is the **recovery**: a transfer found stuck in DEBITED (the program died after the debit) is finished by crediting Ben. The note at the bottom is the rule that makes recovery possible: each state is written to the database **before** the next call.

| step | forward action | undo (compensation) | state after |
|---|---|---|---|
| 1 | `POST /accounts/<from>/debit` | `POST /accounts/<from>/refund` | `DEBITED` |
| 2 | `POST /accounts/<to>/credit` | (none, it is the last money step) | `COMPLETED` |
| 3 | signed event to notifications | (none, best effort) | unchanged |

**2. The saga, line by line: `run_saga` and `recover` in `transfers/main.py`** (the file is shown in [section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file), the line numbers below are those of that listing).

- Lines 110 to 116: read the transfer. **Step 1, the debit.** `call(...)` is an idempotent `POST` through the resilient client. If it raises `UpstreamError` (the accounts service timed out, was unreachable or its circuit is open), the saga records `FAILED` with the kind of failure and **stops**: no money is known to have moved.
- Lines 117 to 119: the accounts service **answered, but not with 200**: `insufficient_funds` (422), no such account (404). Record `FAILED` with the service's own `error` text and stop. This is the run of [section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file): `debit refused: insufficient_funds`.
- Line 120: **`set_state(tid, "DEBITED")`**: the first thing after the debit is to write it down. From this line on, a crash leaves a record that says "Asha was charged".
- Lines 121 to 123: the **crash switch** for the demo: if `CRASH_AFTER_DEBIT=1`, log it and `os._exit(1)`, which ends the process at once with no clean-up, like a power cut.
- Lines 124 to 128: **step 2, the credit.** `failed` is `None` on success, otherwise the error text of the answer (`account_frozen`) or the kind of the exception.
- Lines 129 to 132: success: `COMPLETED` and the notification. Lines 133 to 141: **compensation**. Write `COMPENSATING` with the reason (line 134), call the **refund** (line 136), write `COMPENSATED` (line 137), notify (line 138). If the refund call itself fails (lines 139 to 141), log `compensation_failed` and **leave the state at `COMPENSATING`**: the transfer stays visible as unfinished and the recovery will try again. The comment says it: never hide it.
- Lines 181 to 207, **`recover`**: select every transfer in `DEBITED` or `COMPENSATING` (line 189). For a `DEBITED` one, **try the credit again** (line 194); if it works, `COMPLETED` with the reason `recovered`. If the credit comes back with a refusal, or the transfer was `COMPENSATING`, **refund** (line 202) and set `COMPENSATED`. If the accounts service is unreachable, `continue`: leave it for the next run (lines 195, 196, 205 and 206). **Every call it repeats is idempotent**, so running `recover` twice, or after a half-done recovery, cannot move money twice.

**3. The happy path and the repeat: run for real.** The first transfer was in [section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) (`COMPLETED`, fifteen log lines in [section 6](#6-one-correlation-id-through-every-call-and-every-log-line)). Now the **same request twice with an `Idempotency-Key`**, as a client would after a timeout.

```
$ curl -s -X POST .../transfers -H "Idempotency-Key: order-1001" ... (1000 cents), twice
{"id":"2511296f23","from_id":1,"to_id":2,"amount_cents":1000,"state":"COMPLETED","reason":null,"correlation_id":"6865faf53653"}
{"id":"2511296f23","from_id":1,"to_id":2,"amount_cents":1000,"state":"COMPLETED","reason":null,"correlation_id":"6865faf53653"}
$ curl -s .../accounts
[{"id":1,"holder":"Asha","balance_cents":6500,"frozen":false},{"id":2,"holder":"Ben","balance_cents":4000,"frozen":false}]
$ grep -h -E "idempotent_replay|kind=debit" $DIR/transfers.log $DIR/accounts.log
12:15:39.679 service=transfers cid=f0b94237da59 event=idempotent_replay idem_key=order-1001 transfer_id=2511296f23
12:15:39.203 service=accounts cid=500da8f7a1a9 event=moved kind=debit account=1 amount_cents=2500 transfer_id=845660154e
12:15:39.549 service=accounts cid=6865faf53653 event=moved kind=debit account=1 amount_cents=1000 transfer_id=2511296f23
```

**How to read this output:** the two answers are **identical**: the same transfer id `2511296f23` and the same `correlation_id` (`6865faf53653`, the id of the **first** request, stored in the record). The second request did not create a transfer; it found the key and returned the stored one (lines 151 to 156 of `transfers/main.py`). The balances confirm it: Asha 6500 and Ben 4000, that is **one** movement of 1000 cents on top of the 7500 and 3000 of the first transfer. The `grep` shows one `idempotent_replay` line (with the second request's own id, `f0b94237da59`) and **one** `kind=debit` line for transfer `2511296f23`: the accounts service was not even called the second time. Without the key, the second POST would have been a second transfer of 1000 cents. This is the proof doc 07 promised ([doc 07](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)).

**4. Undoing a half-finished transfer: run for real.** Ben's account is frozen (as if a compliance check blocked it), then Asha sends Ben 4000 cents.

```
$ curl -s .../accounts   (before)
[{"id":1,"holder":"Asha","balance_cents":6500,"frozen":false},{"id":2,"holder":"Ben","balance_cents":4000,"frozen":false}]
$ curl -s -X POST .../accounts/2/freeze   (Ben account frozen, for example by a compliance check)
{"id":2,"holder":"Ben","balance_cents":4000,"frozen":true}
$ curl -s -X POST .../transfers  (Asha -> Ben, 4000 cents)
{"id":"57af345108","from_id":1,"to_id":2,"amount_cents":4000,"state":"COMPENSATED","reason":"credit failed: account_frozen","correlation_id":"d804cdfc3914"}
$ curl -s .../accounts   (after)
[{"id":1,"holder":"Asha","balance_cents":6500,"frozen":false},{"id":2,"holder":"Ben","balance_cents":4000,"frozen":true}]
$ grep -h -E "transfer_id=57af345108|57af345108" transfers.log accounts.log notifications.log | sort
12:15:40.010 service=transfers cid=d804cdfc3914 event=transfer_state transfer_id=57af345108 state=PENDING reason=-
12:15:40.016 service=accounts cid=d804cdfc3914 event=moved kind=debit account=1 amount_cents=4000 transfer_id=57af345108
12:15:40.044 service=transfers cid=d804cdfc3914 event=transfer_state transfer_id=57af345108 state=DEBITED reason=-
12:15:40.072 service=transfers cid=d804cdfc3914 event=transfer_state transfer_id=57af345108 state=COMPENSATING reason=credit failed: account_frozen
12:15:40.081 service=accounts cid=d804cdfc3914 event=moved kind=refund account=1 amount_cents=4000 transfer_id=57af345108
12:15:40.106 service=transfers cid=d804cdfc3914 event=transfer_state transfer_id=57af345108 state=COMPENSATED reason=credit failed: account_frozen
12:15:40.112 service=notifications cid=d804cdfc3914 event=stored event_id=57af345108:COMPENSATED transfer_id=57af345108
$ curl -s .../notifications
[{"id":1,"event_id":"845660154e:COMPLETED","transfer_id":"845660154e","message":"transfer 845660154e of 2500 cents completed"},{"id":2,"event_id":"2511296f23:COMPLETED","transfer_id":"2511296f23","message":"transfer 2511296f23 of 1000 cents completed"},{"id":3,"event_id":"57af345108:COMPENSATED","transfer_id":"57af345108","message":"transfer 57af345108 failed and the money was returned"}]
```

**How to read this output:**

- Before: Asha 6500, Ben 4000. The `freeze` call marks Ben's account `frozen: true`.
- The transfer answers `201` with **`state: COMPENSATED`** and the reason `credit failed: account_frozen`. After: Asha 6500, Ben 4000: **the same as before**. The money left Asha and came back.
- The log lines, sorted by time, are the saga as written: `PENDING`; accounts `moved kind=debit` of 4000; `DEBITED`; `COMPENSATING` with the reason; accounts `moved kind=refund`; `COMPENSATED`; then notifications `stored` with the event id `57af345108:COMPENSATED`. All carry the same `cid=d804cdfc3914`.
- The last command lists the messages: three, the third being "transfer 57af345108 failed and the money was returned".
- **Look at the times:** the debit was logged at 12:15:40.016 and the refund at 40.081, **65 milliseconds** apart. For those 65 ms, Asha's balance was **4000 lower than it should be** and anyone who read it then saw the half-finished state. This is the property that doc 07 called out: a saga gives **atomicity in the end** (all or nothing, eventually) but **no isolation** (the middle is visible). A bank would hide that with a "pending" amount shown separately from the balance.

**5. A crash between the steps: run for real.** The worst moment to die is **after the debit and before the credit**. `tools/saga_crash_demo.py` restarts the transfers service with `CRASH_AFTER_DEBIT=1`, sends a transfer, lets the service die, restarts it normally, and calls recovery.

```
 1  # doc 08 section saga: the transfers service dies between the two steps of a transfer, then a restart finishes the job
 2  import sys
 3
 4  import httpx
 5
 6  sys.path.insert(0, __file__.rsplit("/", 1)[0])
 7  from localstack import Stack
 8
 9  H = {"X-API-Key": "key-made-up-test-value"}
10
11
12  def balances(s):
13      return {a["holder"]: a["balance_cents"] for a in httpx.get(s.url("gateway") + "/accounts", headers=H).json()}
14
15
16  with Stack() as s:
17      g = s.url("gateway")
18      httpx.post(g + "/accounts", json={"holder": "Asha", "balance_cents": 10000}, headers=H)
19      httpx.post(g + "/accounts", json={"holder": "Ben", "balance_cents": 500}, headers=H)
20      print("balances before            :", balances(s))
21      print("--- restart transfers with CRASH_AFTER_DEBIT=1 (it will exit right after the debit) ---")
22      s.stop("transfers")
23      s.start("transfers", {"CRASH_AFTER_DEBIT": "1"})
24      r = httpx.post(g + "/transfers", json={"from_account_id": 1, "to_account_id": 2, "amount_cents": 2500}, headers=H)
25      print("POST /transfers answered   :", r.status_code, r.json())
26      print("balances after the crash   :", balances(s), " <- 2500 cents are in nobody's account")
27      s.procs["transfers"].wait(5)
28      s.start("transfers")
29      print("--- transfers restarted normally; its own database remembered the state ---")
30      for t in httpx.get(g + "/transfers", headers=H).json():
31          print("transfer record            :", t["id"], t["state"], t["amount_cents"])
32      r = httpx.post(g + "/transfers/recover", headers=H)
33      print("POST /transfers/recover    :", r.status_code, r.json())
34      print("balances after recovery    :", balances(s))
35      for t in httpx.get(g + "/transfers", headers=H).json():
36          print("transfer record            :", t["id"], t["state"], t["reason"])
37      print("--- running recover again changes nothing ---")
38      print("POST /transfers/recover    :", httpx.post(g + "/transfers/recover", headers=H).json())
39      print("balances                   :", balances(s))
40      print("--- transfers log lines about the crash and the recovery ---")
41      for line in s.log_lines("transfers"):
42          if any(k in line for k in ("crash", "transfer_state")):
43              print(line)
```

**What each part does:**

- Lines 12 and 13: `balances` reads every account through the gateway and returns `holder: cents`.
- Line 16: `Stack()` starts the four processes; the `with` block stops them at the end. Lines 18 and 19: two accounts, Asha 10000 and Ben 500. Line 20 prints the balances before.
- Lines 22 and 23: **stop the transfers service and start it again with `CRASH_AFTER_DEBIT=1`** (the `extra` environment is added only to that start). The database file is the same, so nothing is lost by the restart.
- Lines 24 to 26: post a transfer of 2500 cents, print what the caller got, then print the balances: the money is gone from Asha and not yet in Ben's account.
- Line 27: wait for the crashed process to be gone. Line 28: **start transfers again, normally**.
- Lines 30 and 31: list the transfer records: the record survived, in state `DEBITED`. Lines 32 to 36: call `recover`, print the balances and the records. Lines 37 to 39: call `recover` again and print the balances. Lines 40 to 43: print the lines of the transfers log about the crash and the states.

```
$ python3 tools/saga_crash_demo.py
balances before            : {'Asha': 10000, 'Ben': 500}
--- restart transfers with CRASH_AFTER_DEBIT=1 (it will exit right after the debit) ---
POST /transfers answered   : 502 {'error': 'unreachable', 'service': 'transfers'}
balances after the crash   : {'Asha': 7500, 'Ben': 500}  <- 2500 cents are in nobody's account
--- transfers restarted normally; its own database remembered the state ---
transfer record            : d615b112c5 DEBITED 2500
POST /transfers/recover    : 200 {'recovered': [{'id': 'd615b112c5', 'now': 'COMPLETED'}]}
balances after recovery    : {'Asha': 7500, 'Ben': 3000}
transfer record            : d615b112c5 COMPLETED recovered
--- running recover again changes nothing ---
POST /transfers/recover    : {'recovered': []}
balances                   : {'Asha': 7500, 'Ben': 3000}
--- transfers log lines about the crash and the recovery ---
12:15:56.802 service=transfers cid=a441682e6fad event=transfer_state transfer_id=d615b112c5 state=PENDING reason=-
12:15:56.830 service=transfers cid=a441682e6fad event=transfer_state transfer_id=d615b112c5 state=DEBITED reason=-
12:15:56.830 service=transfers cid=a441682e6fad event=crash where=after debit, before credit
12:15:58.196 service=transfers cid=5a3182613c64 event=transfer_state transfer_id=d615b112c5 state=COMPLETED reason=recovered
```

**How to read this output:**

- Before: `{'Asha': 10000, 'Ben': 500}`. The transfer request answers **`502 unreachable`** from the transfers service: the gateway lost the connection because the process died; **the caller learns nothing about the money**.
- After the crash: `{'Asha': 7500, 'Ben': 500}` with the arrow in the output: **2500 cents are in nobody's account**. The system is inconsistent, and any report that sums balances is short by 2500.
- After the restart, the **record survived** because it is in the transfers service's own database: `d615b112c5 DEBITED 2500`. The service remembers what the dead process knew.
- `POST /transfers/recover` answers `{'recovered': [{'id': 'd615b112c5', 'now': 'COMPLETED'}]}`; the balances are `{'Asha': 7500, 'Ben': 3000}`: the money arrived, and the record says `COMPLETED recovered`.
- The second `recover` answers `{'recovered': []}` and the balances do not change: **repeating the recovery is harmless**.
- The log lines show the whole thing in one place: `PENDING`, `DEBITED`, then `event=crash where=after debit, before credit`, and **one and a half seconds later**, from the **new process**, `state=COMPLETED reason=recovered` under a different `cid` (the recovery call's own id, `5a3182613c64`). The first three carry the id of the original request (`a441682e6fad`).

**6. What this saga cannot do.** Found by reading the code; none of it was run:

| gap | what happens | what a production design adds |
|---|---|---|
| a crash **before** the debit call (state `PENDING`) | the record stays `PENDING` for ever; `recover` looks only at `DEBITED` and `COMPENSATING` | recover also `PENDING` records older than a limit, by asking accounts whether a debit with this transfer id exists |
| a **timeout** on the debit | the saga marks `FAILED`, but a slow accounts service may still process the debit later | a reconciliation job comparing `movements` with `transfers` |
| a crash **between** `COMPLETED` (line 130) and the notification (line 131) | the transfer is complete and the message is never sent | the **outbox pattern**: write the event to the transfers database in the same transaction as the state, and send it from there (described in [doc 07](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga), not built here) |
| **no isolation** | the middle states are visible (the 65 ms above, or the minutes of a crash) | show "pending" amounts; or, for one ledger, a single transaction (point 3 of [section 2](08%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway)) |
| **nobody calls `recover`** | it is an endpoint, started by hand in the demo | a scheduled job (a Kubernetes CronJob, [doc 16 section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)) or a start-up step |

These are not flaws to hide: they are the list a senior engineer would write on a whiteboard when asked "what would you add before going to production?", and each has a one-line answer.

### Connecting back

The simple version said: do the steps one at a time, write down where you are after each, give each an undo, make each step safe to repeat. The code is that sentence: `set_state` after every step, `refund` as the undo of the debit, `(transfer_id, kind)` unique in the accounts database so a repeat answers `replayed: true`. The three runs are the three situations the sentence has to survive: a repeated request (one movement, not two), a refused second step (65 ms of half-finished state, then the money is back) and a crash between the steps (2500 cents nowhere until `recover`, and a second `recover` that does nothing). The registered parcel of the example is the transfer: the refund is the post office giving your money back, the receipt in your hand is the record that survived the crash, and the clerk who picks up where it stopped is `recover`.
