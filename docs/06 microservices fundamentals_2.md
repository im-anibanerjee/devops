# 06 — Microservices fundamentals, part 2 of 4: how services talk, the front door, and data that lives in several places

[Part 1](06%20microservices%20fundamentals_1.md) said what a microservice system is and where its lines go. This part is about what happens **between** the services: how one asks another for something and what the two styles of asking cost ([section 4](#4-communication-synchronous-calls-queues-events-and-webhooks)), the single front door that outside callers use ([section 5](#5-the-api-gateway-one-front-door)), and the hardest consequence of giving each service its own database, namely that a change spanning two services can no longer be one database transaction ([section 6](#6-data-across-services-eventual-consistency-and-the-saga)).

Everything here ran as ordinary Python processes on this machine (ports 20600 to 20699). Two things are illustrations and are labelled again where they appear: the **queue** is a `queue.Queue` inside one program, not a message broker (none is installed here), and the **gateway** is 32 lines of FastAPI, enough to show what a gateway does, not a product such as Kong or NGINX (not run here).

**Common questions about this part, and where each one is answered:**

- What is the difference between calling another service and putting a message in a queue? → [section 4](#4-communication-synchronous-calls-queues-events-and-webhooks)
- Why does a chain of calls make the whole system less reliable? → [section 4](#4-communication-synchronous-calls-queues-events-and-webhooks)
- What is an event, what is a webhook, and what does a message broker do? → [section 4](#4-communication-synchronous-calls-queues-events-and-webhooks)
- What does an API gateway do, and what should it not do? → [section 5](#5-the-api-gateway-one-front-door)
- Why can I not `JOIN` two tables that live in two services, and what do I do instead? → [section 6](#6-data-across-services-eventual-consistency-and-the-saga)
- What is eventual consistency, and what is the danger of a lost event? → [section 6](#6-data-across-services-eventual-consistency-and-the-saga)
- What is a saga, and what is a compensation? → [section 6](#6-data-across-services-eventual-consistency-and-the-saga)

---

## 4. Communication: synchronous calls, queues, events and webhooks

### Simple version

Services can ask each other for things in two ways. **Synchronous**: service A calls service B and **waits for the answer** before it carries on (like a phone call: you stay on the line). **Asynchronous**: A drops a **message** in a queue and carries on; B picks the message up whenever it is ready (like a letter in a post box: you walk away). A phone call gives you the answer now but fails if the other person does not pick up. A letter does not need the other person to be there, but the answer comes later or not at all.

### Real-life example

You order a pizza. If the shop works **synchronously**, you stand at the counter until the pizza is baked, boxed and handed over, and nobody else is served by you in that time. If it works **asynchronously**, you give your order, get a ticket number and sit down; the kitchen works through the tickets and calls your number. The ticket is a message, the pile of tickets is the queue, the kitchen is the worker.

### Real-world use case

A bank transfer must answer **at once** whether the money moved, so the transfer service calls the accounts service synchronously. The "your transfer is done" email does not need to be sent before the answer: it goes through a queue to a notification worker, so that a slow mail server never slows down a payment. A payment provider that tells your shop "this payment was completed" by sending an HTTP request to a URL of yours (a **webhook**, built in the FastAPI series) is the same idea across companies.

### Technical deep dive — proven for real

**1. The four styles in one table.**

| style | who waits | what happens if the other side is down | example |
|---|---|---|---|
| synchronous call (HTTP request and response) | the caller, until the answer or a timeout | the caller gets an error and must decide ([section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)) | transfers asks accounts to debit an account |
| message in a queue (one consumer does the work) | nobody; the sender continues | messages wait in the queue until a worker is back | "send this email" |
| event (a fact is published; zero or more services listen) | nobody; the sender does not even know who listens | listeners catch up later; a listener that is down misses nothing if the broker keeps the event | "transfer 845660154e completed" |
| webhook (an HTTP call from one system to a URL given by another) | the sender, but only briefly; it retries later if the receiver fails | the sender retries with backoff and eventually gives up | a payment provider notifies a shop |

A **message broker** is a separate program (RabbitMQ, Apache Kafka and Amazon SQS are well-known ones) whose only job is to receive messages, store them safely and hand them to consumers. **None is installed on this machine, so no broker was run for this doc**; the queue below is an illustration of the idea.

**2. A real call chain, and what it costs: run for real.** Three real services in a row: `shop` calls `orders`, which calls `inventory`. Each does 0.1 seconds of fake work. The helper `procs.py` starts each as a separate process.

```
 1  # helpers shared by the doc 06 demos: start a python file as a process, wait until it answers, stop it by pid
 2  import os
 3  import signal
 4  import subprocess
 5  import sys
 6  import time
 7
 8  import httpx
 9
10  HERE = os.path.dirname(os.path.abspath(__file__))
11
12
13  def start(script: str, port: int, env: dict | None = None, log: str | None = None) -> subprocess.Popen:
14      e = dict(os.environ, PORT=str(port), PYTHONUNBUFFERED="1")
15      e.update(env or {})
16      out = open(log, "a") if log else subprocess.DEVNULL
17      p = subprocess.Popen([sys.executable, os.path.join(HERE, script)], env=e, stdout=out, stderr=subprocess.STDOUT)
18      deadline = time.time() + 15
19      while time.time() < deadline:
20          try:
21              httpx.get(f"http://127.0.0.1:{port}/healthz", timeout=0.5)
22              return p
23          except httpx.HTTPError:
24              time.sleep(0.1)
25      p.kill()
26      raise RuntimeError(f"{script} on port {port} did not start")
27
28
29  def stop(*procs: subprocess.Popen) -> None:
30      for p in procs:
31          if p.poll() is None:
32              p.send_signal(signal.SIGCONT)
33              p.terminate()
34              try:
35                  p.wait(5)
36              except subprocess.TimeoutExpired:
37                  p.kill()
```

**What each line does:**

- Line 13 defines `start(script, port, env, log)`: it runs a Python file as a new process (line 17) with the environment variables `PORT` and whatever the caller passes (lines 14 and 15), and sends its printed lines to a log file if asked (line 16).
- Lines 18 to 24 poll `/healthz` for up to 15 seconds until the service answers, so the demo never calls a service that is not up yet (the same idea as the health check of [doc 04](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)).
- Line 25 and 26: if it never answered, kill it and raise an error.
- Lines 29 to 37 define `stop`: send a polite terminate signal (line 33), wait five seconds, and only then force-kill (line 37).

The service that all these demos start is `mini_service.py`: a FastAPI app whose `/work` route sleeps for `DELAY` seconds and then, if `NEXT` is set, calls the next service. Its code is shown in [section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id). The demo:

```
 1  # doc 06 sections comm and observe: three services in a row, a real http call chain, then the end of the chain fails
 2  import tempfile
 3  import time
 4
 5  import httpx
 6
 7  from procs import start, stop
 8
 9  logdir = tempfile.mkdtemp(prefix="d06-chain-")
10  A, B, C = 20611, 20612, 20613
11  procs = [
12      start("mini_service.py", C, {"NAME": "inventory", "DELAY": "0.1"}, f"{logdir}/c.log"),
13      start("mini_service.py", B, {"NAME": "orders", "DELAY": "0.1", "NEXT": f"http://127.0.0.1:{C}"}, f"{logdir}/b.log"),
14      start("mini_service.py", A, {"NAME": "shop", "DELAY": "0.1", "NEXT": f"http://127.0.0.1:{B}"}, f"{logdir}/a.log"),
15  ]
16  try:
17      print("--- the chain shop -> orders -> inventory, each does 0.1 s of work ---")
18      t = time.perf_counter()
19      r = httpx.get(f"http://127.0.0.1:{A}/work", headers={"x-correlation-id": "demo-0001"})
20      print(r.status_code, r.json(), f"{time.perf_counter() - t:.2f}s")
21      print("--- the same request, one log line per service, found by its correlation id ---")
22      for f in ("a", "b", "c"):
23          for line in open(f"{logdir}/{f}.log"):
24              if "cid=demo-0001" in line:
25                  print(line.rstrip())
26      print("--- the last service in the chain stops ---")
27      stop(procs[0])
28      t = time.perf_counter()
29      r = httpx.get(f"http://127.0.0.1:{A}/work")
30      print(r.status_code, r.json(), f"{time.perf_counter() - t:.2f}s")
31      print("--- shop answers 502 because orders answered 502, because inventory refused the connection ---")
32      print("--- metrics of the orders service (hand-written prometheus text format) ---")
33      print(httpx.get(f"http://127.0.0.1:{B}/metrics").text, end="")
34  finally:
35      stop(*procs[1:])
36  print("--- availability arithmetic (computed, not measured) ---")
37  for each in (0.999, 0.99):
38      print(f"each of 3 services up {each * 100:.1f}% of the time -> a request needing all 3 works {each ** 3 * 100:.2f}% of the time")
```

**What each part does:**

- Lines 9 and 10: a temporary folder for the three log files, and one port per service.
- Lines 11 to 15: start the three services, **last in the chain first** (`inventory`, then `orders` pointing at it, then `shop` pointing at `orders`), so that each has its next service ready.
- Lines 17 to 20: one request to `shop`, with a header `x-correlation-id: demo-0001` that the services pass on ([section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)), and the timing.
- Lines 21 to 25: print the log lines that carry that id.
- Lines 26 to 30: **stop `inventory`** (`procs[0]`), then send another request and time it.
- Lines 32 and 33: print the `orders` service's counters ([section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)).
- Lines 36 to 38: the availability arithmetic, computed (no service involved).

```
$ python3 chain_demo.py
--- the chain shop -> orders -> inventory, each does 0.1 s of work ---
200 {'name': 'shop', 'chain': ['shop', 'orders', 'inventory']} 0.42s
--- the same request, one log line per service, found by its correlation id ---
12:11:08 service=shop cid=demo-0001 event=request path=/work status=200 ms=398
12:11:08 service=orders cid=demo-0001 event=request path=/work status=200 ms=260
12:11:08 service=inventory cid=demo-0001 event=request path=/work status=200 ms=101
--- the last service in the chain stops ---
502 {'name': 'shop', 'error': 'http://127.0.0.1:20612 answered 502'} 0.30s
--- shop answers 502 because orders answered 502, because inventory refused the connection ---
--- metrics of the orders service (hand-written prometheus text format) ---
http_requests_total{service="orders"} 2
http_request_errors_total{service="orders"} 1
http_request_duration_seconds_bucket{service="orders",le="0.01"} 0
http_request_duration_seconds_bucket{service="orders",le="0.05"} 0
http_request_duration_seconds_bucket{service="orders",le="0.1"} 0
http_request_duration_seconds_bucket{service="orders",le="0.5"} 2
http_request_duration_seconds_bucket{service="orders",le="1.0"} 2
http_request_duration_seconds_sum{service="orders"} 0.390
--- availability arithmetic (computed, not measured) ---
each of 3 services up 99.9% of the time -> a request needing all 3 works 99.70% of the time
each of 3 services up 99.0% of the time -> a request needing all 3 works 97.03% of the time
```

**How to read this output:**

- `200 ... 0.42s`: the answer lists the whole chain (`shop`, `orders`, `inventory`), and the total time is **the sum of the three pieces of work** (3 x 0.1 s) plus the three network hops. A caller of `shop` waits for all of it.
- The three log lines carry the same `cid=demo-0001`. Their `ms` values (398, 260, 101) are **nested**: `shop` was busy 398 ms because it was waiting for `orders` (260 ms), which was waiting for `inventory` (101 ms). The difference between neighbours (about 140 ms and 160 ms) is each service's own 0.1 s plus the hop and the framework. This is how a log tells where time went ([section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)).
- After `inventory` is stopped, `orders` gets "connection refused", answers `502`, and `shop`, which called `orders`, answers `502` as well: the failure **travelled up the chain**. The request failed in 0.30 s, much sooner than a timeout, because a stopped process refuses the connection at once. If `inventory` had been running but **not answering**, each caller would have waited for its timeout: the case of [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads).
- The last two lines are computed, not measured. If each of three services is up 99.9% of the time and a request needs all three, the request works 99.9% x 99.9% x 99.9% = **99.70%** of the time; at 99% each, it is 97.03%. Every service added to a synchronous chain **lowers** the availability of the whole.

**3. The same job with a queue: run for real, as an illustration.** A transfer must send three emails (0.3 s each). First the request sends them itself; then it puts three messages in a queue and a worker thread sends them.

```
 1  # doc 06 section comm: a request that does slow work itself, against one that hands the work to a queue
 2  # the queue here is queue.Queue inside one python process. it is an ILLUSTRATION of the idea, not a message broker:
 3  # a real broker (RabbitMQ, Kafka, SQS) is a separate program on the network that keeps messages safe when programs stop
 4  import queue
 5  import threading
 6  import time
 7
 8  SEND_SECONDS = 0.3
 9  t0 = time.perf_counter()
10
11
12  def stamp() -> str:
13      return f"[{time.perf_counter() - t0:4.1f}s]"
14
15
16  def send_email(to: str) -> None:
17      time.sleep(SEND_SECONDS)
18      print(f"{stamp()}   email sent to {to}")
19
20
21  print("--- A. synchronous: the transfer request sends the 3 emails itself, then answers ---")
22  t0 = time.perf_counter()
23  start = time.perf_counter()
24  for who in ("asha", "ben", "chitra"):
25      send_email(who)
26  print(f"{stamp()} answer to the user after {time.perf_counter() - start:.2f}s")
27
28  print("--- B. with a queue: the request drops 3 messages in the queue and answers at once ---")
29  q: queue.Queue = queue.Queue()
30
31
32  def worker():
33      while True:
34          who = q.get()
35          if who is None:
36              return
37          send_email(who)
38
39
40  t0 = time.perf_counter()
41  w = threading.Thread(target=worker)
42  w.start()
43  start = time.perf_counter()
44  for who in ("asha", "ben", "chitra"):
45      q.put(who)
46  print(f"{stamp()} answer to the user after {time.perf_counter() - start:.4f}s (the emails are not sent yet)")
47  q.put(None)
48  w.join()
49  print(f"{stamp()} the worker has finished all the emails")
50
51  print("--- C. what the queue does not give you: a message that lives in a program's memory dies with the program ---")
52  import subprocess
53  import sys
54
55  writer = "import queue; q = queue.Queue(); [q.put(m) for m in ('asha', 'ben', 'chitra')]; print('process 1 put', q.qsize(), 'messages in its queue, then it exits')"
56  reader = "import queue; q = queue.Queue(); print('process 2 starts and finds', q.qsize(), 'messages')"
57  for code in (writer, reader):
58      print(subprocess.run([sys.executable, "-c", code], capture_output=True, text=True).stdout.strip())
59  print("a real broker keeps the messages outside the programs (in memory of its own, usually also on disk) until a consumer confirms it processed one")
```

**What each part does:**

- Lines 2 and 3 say in the file itself that the queue is an illustration. Line 8 is the cost of one email (0.3 s of sleeping). Lines 12 and 13 print a time stamp relative to the start.
- Lines 21 to 26 (scene A): the request sends the emails one after the other, then answers; the timer on line 26 is the time the user waits.
- Lines 29 to 49 (scene B): `queue.Queue()` is the queue; the `worker` function (lines 32 to 37) takes a name from it and sends the email; the request only does `q.put(...)` three times (line 45) and answers at once (line 46). `None` (line 47) is a "stop" message so that the worker ends.
- Lines 51 to 59 (scene C): two separate Python processes. The first fills its own queue and exits; the second starts and looks at **its** queue.

```
$ python3 queue_demo.py
--- A. synchronous: the transfer request sends the 3 emails itself, then answers ---
[ 0.3s]   email sent to asha
[ 0.6s]   email sent to ben
[ 0.9s]   email sent to chitra
[ 0.9s] answer to the user after 0.90s
--- B. with a queue: the request drops 3 messages in the queue and answers at once ---
[ 0.0s] answer to the user after 0.0000s (the emails are not sent yet)
[ 0.3s]   email sent to asha
[ 0.6s]   email sent to ben
[ 0.9s]   email sent to chitra
[ 0.9s] the worker has finished all the emails
--- C. what the queue does not give you: a message that lives in a program's memory dies with the program ---
process 1 put 3 messages in its queue, then it exits
process 2 starts and finds 0 messages
a real broker keeps the messages outside the programs (in memory of its own, usually also on disk) until a consumer confirms it processed one
```

**How to read this output:**

- Scene A: the user waits **0.90 s**, three emails at 0.3 s. The user's wait grows with every email.
- Scene B: the answer comes after **0.0000 s** (the "(the emails are not sent yet)" is the point), and the same three emails are still sent, 0.3 s apart, by the worker. The user's wait no longer depends on how slow the email is.
- Scene C is the limit of the illustration. A queue that lives **in a program's memory** disappears with the program: the second process finds 0 messages. A real broker is a separate program that keeps the messages (in its own memory, and usually on disk) until a consumer says it processed one. That separation is the whole reason a broker exists, and **it was not run here**.

**4. What a queue costs you.** It buys speed and independence and takes away some certainty.

- **The sender no longer knows the result.** The user was told "accepted", not "the email was sent". If the email fails later, a different mechanism (a retry, a dead-letter queue where failed messages are parked) has to deal with it.
- **A message can arrive twice.** Most brokers promise "at least once": if the consumer processes a message but crashes before confirming it, the broker sends it again. A consumer must therefore be safe against repeats, the **idempotency** of [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads).
- **Order is not always kept**, and the data seen by a reader may be behind ([section 6](#6-data-across-services-eventual-consistency-and-the-saga)).
- **There is one more thing to run, monitor and secure.**

![Synchronous chain against a queue](../diagrams/doc06_sync_vs_async.png)

**How to read this diagram:** on the left, **synchronous**: A, B and C (blue) call each other in a row; the arrows to the right are the calls and the green arrows back are the answers. A cannot answer its own caller until C has answered B and B has answered A, so the time is the sum, and if C is down A fails too; the two notes say it in numbers (the 99.70% of the output above). On the right, **asynchronous**: A (blue) puts a message in the queue (purple) and is free; the worker (blue) takes messages when it can. If the worker is down the messages wait in the queue. The grey box at the bottom repeats the warning of the run: a queue inside one program only illustrates the idea.

**5. Which style to choose.** A short rule: use a **synchronous call when the caller needs the answer to continue** (is there enough money? yes or no), and a **queue or event when the caller only needs to announce something** (a transfer happened) or when the work is slow or can wait (emails, reports, thumbnails). Do not make a synchronous chain longer than two or three hops; each hop adds time, a place to fail, and a timeout to configure. In doc 07 the transfers service calls accounts synchronously (it needs the result) and calls notifications synchronously too, with a timeout and a plan for failure, because there is no broker on this machine: [doc 07 section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) shows how it does this, and a real system would put a broker there.

**6. Events and webhooks, in two sentences each.** An **event** is a record of something that **has happened** ("transfer completed"), named in the past tense; services that care subscribe to it, and the publisher does not know who they are, which keeps them independent. A **webhook** is the same idea over plain HTTP between organisations: you give another system a URL, it calls you when something happens, signs the request so you can check it came from them, and retries if you do not answer. The Accounts API of the FastAPI series receives and sends signed webhooks, with the settings `WEBHOOK_SECRET`, `WEBHOOK_TOLERANCE_SECONDS`, `WEBHOOK_MAX_ATTEMPTS` and `WEBHOOK_RETRY_BASE_SECONDS` of the [image of doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line).

### Connecting back

The simple version said a phone call waits and a letter does not. The chain run shows the waiting: the user waits for the sum of everyone, and a failure at the end travels back to the front. The queue run shows the letter: the answer is immediate and the work happens later, with the price that the letter lives only as long as the post box does (scene C). The pizza ticket is the message, and choosing between the two is deciding whether the caller needs the answer to carry on.

---

## 5. The API gateway: one front door

### Simple version

An **API gateway** is the **front door** of the system: one address that every outside caller uses. It checks who is knocking, then sends the request to the right service behind it. The services themselves are not reachable from outside; only the door is.

### Real-life example

The reception desk of an office building. Visitors do not walk the corridors looking for the right room. They tell the receptionist who they are and whom they want; the receptionist checks the visitor's pass, phones the right department, and says "that department is not answering" if nobody picks up. Departments can move rooms and visitors never notice.

### Real-world use case

A mobile app talks to `https://api.example.com` only. Behind that name, a gateway checks the login token on every request, limits how many requests one user may send, writes one log line per request, and routes `/accounts/...` to one service and `/transfers/...` to another. When the transfers team moves its service to a new machine or splits it in two, the app is not updated.

### Technical deep dive — proven for real

**1. What a gateway does.**

| job | why it matters |
|---|---|
| **routing** by path or host | callers know one address; services can move, scale or be replaced |
| **authentication** (is this caller known?) | done once, at the door, instead of in every service (each service may still check authorisation, "may this caller do this?") |
| **rate limiting** | one noisy caller cannot use up everyone's capacity |
| **TLS termination** | the gateway holds the certificate and talks HTTPS outside; inside the private network the traffic can be plain HTTP |
| **correlation id** | creates the id that follows the request through every service ([section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)) |
| **turning failures into clean answers** | `502` bad gateway, `503` unavailable, `504` timeout, instead of a hung connection |
| **aggregation** (sometimes) | one call from the app becomes three calls to services and one combined answer |

What a gateway should **not** do: hold business rules (it becomes a monolith in front of the services), or keep state. It is also a **single point of failure** (every request goes through it), so a real one runs as several copies, which is a job for the platform ([doc 08](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do)).

**2. The smallest useful gateway: run for real.** Thirty-two lines of FastAPI: check an API key (a made-up test value, `key-made-up-test-value`), take the first word of the path as the service name, and forward the rest.

```
 1  # the smallest useful gateway: check the key once, then route by the first word of the path
 2  import os
 3
 4  import httpx
 5  import uvicorn
 6  from fastapi import FastAPI, Request, Response
 7
 8  PORT = int(os.environ.get("PORT", "20620"))
 9  ROUTES = {"users": os.environ["USERS_URL"], "orders": os.environ["ORDERS_URL"]}
10  app = FastAPI()
11
12
13  @app.get("/healthz")
14  def healthz():
15      return {"status": "ok"}
16
17
18  @app.get("/{service}/{rest:path}")
19  def route(service: str, rest: str, request: Request):
20      if request.headers.get("x-api-key") != "key-made-up-test-value":
21          return Response('{"error":"invalid_api_key"}', 401, media_type="application/json")
22      if service not in ROUTES:
23          return Response('{"error":"no such service"}', 404, media_type="application/json")
24      try:
25          upstream = httpx.get(f"{ROUTES[service]}/{rest}", timeout=2)
26      except httpx.HTTPError:
27          return Response('{"error":"service unavailable"}', 502, media_type="application/json")
28      return Response(upstream.content, upstream.status_code, media_type="application/json")
29
30
31  if __name__ == "__main__":
32      uvicorn.run(app, host="127.0.0.1", port=PORT, log_level="warning")
```

**What each line does:**

- Line 9 reads the addresses of the two services from environment variables ([section 10](06%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder), factor III), so the gateway code has no address in it.
- Line 18 is a catch-all route: `/{service}/{rest:path}` matches `/users/work` with `service="users"` and `rest="work"`.
- Lines 20 and 21: if the `x-api-key` header is not the expected value, answer `401` at once. (A production gateway compares secrets in constant time and keeps them in a secret store, [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do); a plain `!=` is acceptable only in a demo with a made-up key.)
- Lines 22 and 23: an unknown service name gives `404`.
- Lines 24 to 27: forward the request with a 2-second timeout; if the service cannot be reached or does not answer in time, answer `502` with a clean message.
- Line 28: otherwise return the service's own answer, with its status code.

```
 1  # doc 06 section gateway: one front door in front of two services
 2  import httpx
 3
 4  from procs import start, stop
 5
 6  USERS, ORDERS, GW = 20621, 20622, 20620
 7  users = start("mini_service.py", USERS, {"NAME": "users"})
 8  orders = start("mini_service.py", ORDERS, {"NAME": "orders"})
 9  gw = start("mini_gateway.py", GW, {"USERS_URL": f"http://127.0.0.1:{USERS}", "ORDERS_URL": f"http://127.0.0.1:{ORDERS}"})
10  try:
11      def ask(label, path, headers=None):
12          r = httpx.get(f"http://127.0.0.1:{GW}{path}", headers=headers or {})
13          print(f"{label:46s} -> {r.status_code} {r.text.strip()[:70]}")
14
15      key = {"x-api-key": "key-made-up-test-value"}
16      ask("GET /users/work  without a key", "/users/work")
17      ask("GET /users/work  with the key", "/users/work", key)
18      ask("GET /orders/work with the key", "/orders/work", key)
19      ask("GET /billing/work with the key (no such service)", "/billing/work", key)
20      stop(orders)
21      ask("GET /orders/work, orders service stopped", "/orders/work", key)
22      ask("GET /users/work, users service still fine", "/users/work", key)
23      print("callers only know port", GW, "- the two services could move, grow or be replaced behind it")
24  finally:
25      stop(users, gw)
```

**What each part does:**

- Line 6 gives one port to the gateway (20620) and one to each service. Lines 7 to 9 start two copies of `mini_service.py` named `users` and `orders`, and the gateway with their addresses.
- Lines 11 to 13 define `ask`, which sends one request **to the gateway's port only** and prints status and body.
- Lines 15 to 19: the same request without the key, with the key, to the other service, and to a name that does not exist.
- Line 20 stops the `orders` service; lines 21 and 22 ask for `orders` again and for `users`.

```
$ python3 gateway_demo.py
GET /users/work  without a key                 -> 401 {"error":"invalid_api_key"}
GET /users/work  with the key                  -> 200 {"name":"users","chain":["users"]}
GET /orders/work with the key                  -> 200 {"name":"orders","chain":["orders"]}
GET /billing/work with the key (no such service) -> 404 {"error":"no such service"}
GET /orders/work, orders service stopped       -> 502 {"error":"service unavailable"}
GET /users/work, users service still fine      -> 200 {"name":"users","chain":["users"]}
callers only know port 20620 - the two services could move, grow or be replaced behind it
```

**How to read this output:**

- Line 1: no key, `401` with `invalid_api_key`; the request never reached a service.
- Lines 2 and 3: with the key, `/users/work` and `/orders/work` reach different services (the answers carry their names `users` and `orders`) through **one port**.
- Line 4: `/billing/...` is not a known service, so `404`.
- Line 5: `orders` was stopped; the gateway answers `502` with `service unavailable` instead of leaving the caller with a refused connection to a port it should not know about.
- Line 6: `users` is unaffected: one service being down does not stop the door. The last line is the lesson: callers know port 20620 and nothing else.

![The API gateway: one front door](../diagrams/doc06_gateway.png)

**How to read this diagram:** clients (blue) on the left send every request to **one address**. The gateway (amber) does its listed jobs: check the key, make the correlation id, pick the service by the path, and turn failures into `502`, `503` or `504`. The three services (green) on the right are reached by paths (`/accounts/...`, `/transfers/...`, `/notifications`). The note at the bottom is the security point: only the gateway has a published port; the services cannot be reached from outside (in Docker terms, only the gateway has a `-p`, [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does); in Kubernetes the same idea is an Ingress in front of Services, [doc 10 section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)).

**3. Gateway, load balancer, reverse proxy: three names for neighbouring things.** A **reverse proxy** receives requests for many servers and forwards them (NGINX is the best-known one). A **load balancer** spreads requests across several copies of the same service. An **API gateway** is a reverse proxy that also knows about APIs: keys, quotas, versions. Real products (NGINX, Kong, Traefik, cloud gateways) were **not run here**; the 32 lines above show what they have in common. Doc 07 builds a gateway for the four-service Accounts API with the same behaviour, plus timeouts, a circuit breaker and a correlation id: [doc 07 section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id).

### Connecting back

The simple version said a gateway is a front door that checks and routes. The run shows exactly that in five requests: the door refuses a visitor without a pass, sends the others to the right department, answers for a department that is not there, and does not care that one department is closed for the others. The receptionist's phone call is line 25 of the code; "that department is not answering" is the `502`.

---

## 6. Data across services: eventual consistency and the saga

### Simple version

When every service owns its own database, **no single database knows everything**. Three things follow. You cannot join two tables that live in two services: the calling code must fetch and combine. Information reaches other services a moment **later**, not instantly (**eventual consistency**). And one business action that touches two services can no longer be wrapped in one database transaction; instead it is a list of steps, each with an **undo**, run backwards if a later step fails. That list is a **saga**.

### Real-life example

Two neighbouring shops that each keep their own paper ledger. To know "how much did Asha spend across both?", you cannot look at one book: you ask both shops and add the answers. If Asha pays 25 at the first shop and the second shop writes it in its book a minute later, for that minute the two books disagree. And to move 25 of credit from one customer to another at different shops, the first shop writes "took 25", then phones the second to write "gave 25"; if the second says no, the first must write "gave 25 back".

### Real-world use case

An order service stores orders; a reporting service shows "total sales today". The order is saved at once; the report is updated when the "order created" event arrives, a fraction of a second later. A customer who looks at the report immediately after ordering may not see the order yet, and a good design accepts that on purpose and shows "updated a moment ago". For a money transfer between accounts held in different services, the saga makes sure the money is not left half moved.

### Technical deep dive — proven for real

**1. The program: three scenes.** `data_demo.py` runs three things. Scene 1 uses the customer directory service (routes shown below). Scenes 2 and 3 use two SQLite files and a queue between a "orders service" and a "report service" (the queue is the in-program illustration of [section 4](#4-communication-synchronous-calls-queues-events-and-webhooks)).

```
 1  @app.get("/customers/{customer_id}")
 2  def one(customer_id: int):
 3      calls["count"] += 1
 4      return CUSTOMERS[customer_id]
 5
 6
 7  @app.get("/customers")
 8  def many(ids: str):
 9      calls["count"] += 1
10      return [CUSTOMERS[int(i)] for i in ids.split(",")]
11
12
13  @app.get("/stats")
14  def stats():
15      return calls
```

**What each line does:** lines 1 to 4 return **one** customer by id (and count the call); lines 7 to 10 return **many** customers for a list of ids in **one** call (and count it). Lines 13 to 15 show the counter that the demo reads.

```
 1  # doc 06 section data: three things about data that lives in different services
 2  # 1 no join across services (the application joins), 2 eventual consistency, 3 an event that never arrives
 3  import queue
 4  import sqlite3
 5  import tempfile
 6  import threading
 7  import time
 8
 9  import httpx
10
11  from procs import start, stop
12
13  tmp = tempfile.mkdtemp(prefix="d06-data-")
14  PORT = 20630
15
16  print("=== 1. there is no JOIN across two services, the calling code puts the pieces together ===")
17  orders = [(100 + i, (i % 10) + 1, 1000 * (i + 1)) for i in range(10)]
18  svc = start("directory_service.py", PORT)
19  try:
20      base = f"http://127.0.0.1:{PORT}"
21      with httpx.Client() as c:
22          t = time.perf_counter()
23          result = [(oid, c.get(f"{base}/customers/{cid}").json()["name"], amt) for oid, cid, amt in orders]
24          one_by_one = time.perf_counter() - t
25          n1 = c.get(f"{base}/stats").json()["count"]
26          t = time.perf_counter()
27          ids = ",".join(sorted({str(cid) for _, cid, _ in orders}, key=int))
28          names = {x["id"]: x["name"] for x in c.get(f"{base}/customers", params={"ids": ids}).json()}
29          result2 = [(oid, names[cid], amt) for oid, cid, amt in orders]
30          batch = time.perf_counter() - t
31          n2 = c.get(f"{base}/stats").json()["count"] - n1
32      print("first 3 rows:", result[:3])
33      print(f"one call per order  : {n1:2d} calls to the customer service, {one_by_one * 1000:6.1f} ms")
34      print(f"one batch call      : {n2:2d} calls to the customer service, {batch * 1000:6.1f} ms, same rows: {result == result2}")
35  finally:
36      stop(svc)
37
38  print()
39  print("=== 2. eventual consistency: the order is saved now, the report catches up a moment later ===")
40  orders_db = sqlite3.connect(f"{tmp}/orders.db", check_same_thread=False)
41  report_db = sqlite3.connect(f"{tmp}/report.db", check_same_thread=False)
42  orders_db.execute("create table orders (id integer primary key, amount integer)")
43  report_db.execute("create table totals (day text primary key, orders integer, cents integer)")
44  report_db.execute("insert into totals values ('today', 0, 0)")
45  events: queue.Queue = queue.Queue()   # in-process stand-in for a message broker
46  alive = threading.Event()
47  alive.set()
48
49
50  def reporter():
51      while True:
52          e = events.get()
53          if e is None:
54              return
55          time.sleep(0.5)   # the report service is busy, or the broker is slow
56          if not alive.is_set():
57              continue      # a crashed reporter: the event is read and lost
58          report_db.execute("update totals set orders = orders + 1, cents = cents + ? where day = 'today'", (e,))
59          report_db.commit()
60
61
62  worker = threading.Thread(target=reporter)
63  worker.start()
64  t0 = time.perf_counter()
65
66
67  def show(label):
68      n = orders_db.execute("select count(*) from orders").fetchone()[0]
69      r = report_db.execute("select orders, cents from totals").fetchone()
70      print(f"[{time.perf_counter() - t0:4.2f}s] {label:34s} orders service: {n} orders | report service: {r[0]} orders, {r[1]} cents")
71
72
73  orders_db.execute("insert into orders (amount) values (2500)")
74  orders_db.commit()
75  events.put(2500)
76  show("right after the order is saved")
77  time.sleep(0.8)
78  show("0.8 s later")
79
80  print()
81  print("=== 3. the same flow when the reporter crashes before it handles the event ===")
82  alive.clear()
83  orders_db.execute("insert into orders (amount) values (4000)")
84  orders_db.commit()
85  events.put(4000)
86  time.sleep(1.0)
87  show("1 s after the second order")
88  print("the two services now disagree for good: nothing will fix it unless something resends the event")
89  events.put(None)
90  worker.join()
```

**What each part does:**

- Lines 17 and 18: ten orders, each holding a customer id but **not** the name (the customer lives in another service), and the start of the directory service.
- Lines 22 to 25: the "join" done in the caller: for each order, one HTTP call for the customer's name, timed, and the number of calls the service counted.
- Lines 26 to 31: the same result with **one** batch call (line 28 asks for all ten ids at once), timed, and compared with the first result (`result == result2`, line 34).
- Lines 40 to 47: two separate databases, `orders.db` and `report.db`, and the in-program queue `events` (line 45).
- Lines 50 to 59: the report service's loop. It takes an event, sleeps 0.5 s (busy, or the broker is slow, line 55), and then adds the order to its totals (lines 58 and 59). Lines 56 and 57 are the crash: if `alive` is cleared, the event is read and **dropped**.
- Lines 73 to 78 (scene 2): save an order, announce it (`events.put`), and print both services' view immediately and 0.8 s later.
- Lines 82 to 88 (scene 3): mark the reporter as crashed, save a second order, announce it, wait 1 second, print both views.

```
$ python3 data_demo.py
=== 1. there is no JOIN across two services, the calling code puts the pieces together ===
first 3 rows: [(100, 'Asha', 1000), (101, 'Ben', 2000), (102, 'Chitra', 3000)]
one call per order  : 10 calls to the customer service,   36.5 ms
one batch call      :  1 calls to the customer service,    4.6 ms, same rows: True

=== 2. eventual consistency: the order is saved now, the report catches up a moment later ===
[0.00s] right after the order is saved     orders service: 1 orders | report service: 0 orders, 0 cents
[0.80s] 0.8 s later                        orders service: 1 orders | report service: 1 orders, 2500 cents

=== 3. the same flow when the reporter crashes before it handles the event ===
[1.80s] 1 s after the second order         orders service: 2 orders | report service: 1 orders, 2500 cents
the two services now disagree for good: nothing will fix it unless something resends the event
```

**How to read this output:**

- **Scene 1, no join.** The orders hold customer ids only. Fetching the names one call at a time took **10 calls and 36.5 ms**; one batch call took **1 call and 4.6 ms** and produced the same rows (`True`). That is the usual remedy: the caller combines, and it **batches** the questions so ten orders do not cost ten network calls. The 4.6 ms and 36.5 ms vary with machine load; the ratio of calls (10 to 1) does not.
- **Scene 2, eventual consistency.** Right after the order is saved, the orders service says 1 order and the report service says 0 orders, 0 cents: for a moment the two services **disagree**. 0.8 s later the report says 1 order and 2,500 cents. The system is **eventually consistent**: given no new events, every service reaches the same view after some delay. The delay here is the 0.5 s of sleeping on line 55; in real systems it is milliseconds to minutes.
- **Scene 3, the lost event.** The reporter was down when the second order was announced, and the event was read and dropped. After a second, the orders service has 2 orders and the report service still has 1: they now disagree **for good**, and nothing will fix it unless something sends the event again. This is not a flaw of the demo; it is what happens when events are lost, and it is why real brokers **keep events until the consumer confirms** them, and why consumers must tolerate seeing an event twice ([section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), idempotency).

**2. The saga: run for real.** The transfer from Asha to Ben is two steps in the accounts world: debit Asha, credit Ben. In a monolith it is one transaction. Across services, `saga_demo.py` runs it as a list of steps, each with an undo (a **compensation**): if step n fails, the undos of the steps already done run in reverse order. The balances are plain dictionaries here; the same pattern over HTTP between real services is [doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one).

```
 1  # doc 06 section data: the saga pattern in its smallest form, plain python, no network
 2  # a saga is a list of steps, each with an "undo". if step n fails, the undo of steps n-1 down to 1 runs, in reverse order
 3  # the real version of this, over http between real services, is doc 07 section saga
 4  class StepFailed(Exception):
 5      pass
 6
 7
 8  def run_saga(steps, show=print):
 9      done = []
10      for name, do, undo in steps:
11          try:
12              show(f"do   {name}")
13              do()
14              done.append((name, undo))
15          except StepFailed as exc:
16              show(f"FAIL {name}: {exc}")
17              for done_name, done_undo in reversed(done):
18                  show(f"undo {done_name}")
19                  done_undo()
20              return "rolled back by compensation"
21      return "completed"
22
23
24  def transfer(amount, target_frozen):
25      balances = {"asha": 10000, "ben": 500}
26
27      def debit():
28          balances["asha"] -= amount
29
30      def undo_debit():
31          balances["asha"] += amount
32
33      def credit():
34          if target_frozen:
35              raise StepFailed("account of ben is frozen")
36          balances["ben"] += amount
37
38      def undo_credit():
39          balances["ben"] -= amount
40
41      print(f"start: {balances}")
42      steps = [("debit asha", debit, undo_debit), ("credit ben", credit, undo_credit)]
43      result = run_saga(steps)
44      print(f"{result}: {balances}")
45
46
47  print("--- a transfer that works ---")
48  transfer(2500, target_frozen=False)
49  print("--- a transfer whose second step fails ---")
50  transfer(2500, target_frozen=True)
51  print("--- note: between 'do debit asha' and 'undo debit asha' the money really was missing from asha's account ---")
52  print("--- a saga is not a database transaction: other readers can see the half-finished state ---")
```

**What each part does:**

- Lines 4 and 5: an exception type that means "this step failed on purpose".
- Lines 8 to 21: `run_saga` takes a list of `(name, do, undo)`. For each step it prints `do`, runs it, and remembers the step as done (lines 10 to 14). On a failure (line 15) it prints `FAIL`, then walks the done steps **backwards** (line 17) calling each undo, and returns "rolled back by compensation"; if every step worked it returns "completed".
- Lines 24 to 44: one transfer. Asha has 10,000 cents (100.00) and Ben 500. `debit` and `undo_debit` are mirror images (lines 27 to 31); `credit` raises `StepFailed` when Ben's account is frozen (lines 33 to 36).
- Lines 47 to 50: run once with a working target and once with a frozen one.

```
$ python3 saga_demo.py
--- a transfer that works ---
start: {'asha': 10000, 'ben': 500}
do   debit asha
do   credit ben
completed: {'asha': 7500, 'ben': 3000}
--- a transfer whose second step fails ---
start: {'asha': 10000, 'ben': 500}
do   debit asha
do   credit ben
FAIL credit ben: account of ben is frozen
undo debit asha
rolled back by compensation: {'asha': 10000, 'ben': 500}
--- note: between 'do debit asha' and 'undo debit asha' the money really was missing from asha's account ---
--- a saga is not a database transaction: other readers can see the half-finished state ---
```

**How to read this output:**

- **Happy path:** both steps run; Asha 10,000 to 7,500, Ben 500 to 3,000. Total unchanged (10,500).
- **Failing path:** `do debit asha` ran, `credit ben` failed with the frozen reason, so `undo debit asha` ran, and the balances are back to the start. The sum was never wrong at the end.
- The last two lines of the output are the warning: **between** the debit and its undo, the money really was missing from Asha's account, and anyone who read her balance then saw the half-finished state. A saga gives **atomicity in the end, not isolation in the middle**. That is the price of not having one database. A real saga must therefore make each step's intermediate state safe to see (for example a transfer record with a state field: `PENDING`, `DEBITED`, `COMPLETED`, `COMPENSATED`, as doc 07 stores) and must survive a crash in the middle ([doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) crashes the transfers service after the debit on purpose and recovers it).

![A saga: every step has an undo](../diagrams/doc06_saga.png)

**How to read this diagram:** on the top row, the happy path: step 1 (green, debit Asha), step 2 (credit Ben), step 3 (notify), joined by green "ok" arrows. Step 2 is red because in the failure case it fails (Ben's account is frozen). The red arrow from step 2 leads down to the amber box, the **undo of step 1** (refund Asha), and from there to the purple box, the final **transfer state `COMPENSATED`**. The note on the right is the cost: between step 1 and its undo the money is missing, because no transaction covers both services.

**3. Two ways to organise a saga.** In **orchestration**, one service (here, the one that owns transfers) holds the list of steps and calls the others in order, running the undos itself on failure; it is easy to follow and test, and it is what doc 07 does. In **choreography**, there is no leader: each service reacts to events published by the others and publishes its own, so the saga is spread over several services and harder to follow in the logs. A beginner system should use orchestration.

**4. Other tools you will hear named, not run here.** **Two-phase commit** (2PC) makes several databases commit together through a coordinator; it exists and is used in places, but it locks resources while it waits and is rarely used between services. The **outbox pattern** solves "I saved my data but crashed before publishing the event" by writing the event into the same local database transaction as the data and publishing from there. An **idempotent consumer** (it recognises an event it has already handled) is the cure for repeated events; [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) runs it for real for a write call.

**5. A rule of thumb.** Keep data that must change together **in the same service**; that is the main reason to draw a boundary around it ([section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database), test (b)). If a business rule keeps needing a transaction across two services, the boundary is probably in the wrong place, or the rule needs a saga and an honest "this takes a moment".

### Connecting back

The simple version listed three consequences, and each has a run. No join: ten orders, ten calls, or one batch. Eventual consistency: the report shows 0 orders and then 1; if the event is lost, it shows 1 for ever. Saga: a list of steps with undos; a failure at step 2 runs the undo of step 1 and the balances come back, but for a moment the money was missing. The two paper ledgers are the two databases, the phone call between the shops is the event, and "gave 25 back" is the compensation.
