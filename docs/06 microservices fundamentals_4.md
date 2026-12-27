# 06 — Microservices fundamentals, part 4 of 4: seeing inside, the twelve rules, and what gets harder

[Part 3](06%20microservices%20fundamentals_3.md) made a call to another service survive failure. This last part answers three questions that decide whether a microservice system can be **run**: how do you find out what happened to one request that crossed five programs ([section 9](#9-observability-logs-metrics-traces-and-the-correlation-id)), what rules make a service easy to start, stop, copy and configure ([section 10](#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)), and what exactly gets harder compared with the monolith. It ends with how the output of the whole doc was captured ([section 11](#11-how-the-output-in-this-doc-was-actually-captured)) and the interview and practice questions ([section 12](#12-interview-questions-and-practice-questions)).

What ran for real: the three-service chain with its log lines and its metrics (the run of [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks), shown again in excerpt), and the three twelve-factor demonstrations. What is an illustration: the comparison of structured and unstructured log lines uses **made-up lines** (said where it appears), and the traces are described, not run (no tracing system is installed here).

**Common questions about this part, and where each one is answered:**

- How do I follow one request through several services? What is a correlation id? → [section 9](#9-observability-logs-metrics-traces-and-the-correlation-id)
- What is the difference between logs, metrics and traces? → [section 9](#9-observability-logs-metrics-traces-and-the-correlation-id)
- Why write logs as fields instead of sentences? → [section 9](#9-observability-logs-metrics-traces-and-the-correlation-id)
- What are the twelve factors, and which ones matter most for containers? → [section 10](#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)
- What gets harder with microservices, and what do I tell an interviewer? → [section 10](#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)
- What was run for real and what was not? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions? → [section 12](#12-interview-questions-and-practice-questions)

---

## 9. Observability: logs, metrics, traces and the correlation id

### Simple version

In one program, when something goes wrong you read one log. In a system of services, one user click passes through several programs, and each one writes its own log. **Observability** is being able to answer "what happened to this request, and is the system healthy?" from what the programs write out. It rests on three things: **logs** (what happened, one line per event), **metrics** (numbers over time: how many requests, how many errors, how long) and **traces** (the path of one request through every service, with timings). A **correlation id** is the thread that ties them together: one id, made at the front door, passed along with every call and written on every log line.

### Real-life example

A parcel with a tracking number. The parcel passes through a shop, a depot, a lorry and a courier, each with its own paperwork. Without a number you would have to ask four companies "have you seen a small brown box about this size?". With the tracking number on every form, one search shows the whole journey, and the times between scans show where it waited.

### Real-world use case

A customer says "my transfer failed at 14:03". The support engineer asks for the transfer id, finds the correlation id in the gateway's log line, searches the logs of all services for that id, and sees: the gateway accepted it, the transfers service debited, the accounts service refused the credit because the account was frozen. Without the id it would be a search through thousands of lines in five places by guesswork on the time.

### Technical deep dive — proven for real, and one illustration

**1. Carrying the id: run for real.** `mini_service.py` is the service of [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks)'s chain. Its **middleware** (code that runs around every request) reads the header `x-correlation-id`, or makes a new short id if there is none, and keeps it for the whole request.

```
 1  NAME = os.environ.get("NAME", "svc")
 2  PORT = int(os.environ.get("PORT", "20600"))
 3  NEXT = os.environ.get("NEXT", "")
 4  DELAY = float(os.environ.get("DELAY", "0"))
 5  cid_var: ContextVar[str] = ContextVar("cid", default="-")
 6  app = FastAPI()
 7  requests_total = {"count": 0, "errors": 0, "seconds": 0.0}
 8  buckets = {0.01: 0, 0.05: 0, 0.1: 0, 0.5: 0, 1.0: 0}
 9
10
11  def log(event: str, **kw) -> None:
12      extra = " ".join(f"{k}={v}" for k, v in kw.items())
13      print(f"{time.strftime('%H:%M:%S')} service={NAME} cid={cid_var.get()} event={event} {extra}".rstrip(), flush=True)
14
15
16  @app.middleware("http")
17  async def plumbing(request: Request, call_next):
18      cid_var.set(request.headers.get("x-correlation-id") or uuid.uuid4().hex[:8])
19      start = time.perf_counter()
20      response = await call_next(request)
21      took = time.perf_counter() - start
22      if request.url.path not in ("/metrics", "/healthz"):
23          requests_total["count"] += 1
24          requests_total["errors"] += response.status_code >= 500
25          requests_total["seconds"] += took
26          for edge in buckets:
27              if took <= edge:
28                  buckets[edge] += 1
29          log("request", path=request.url.path, status=response.status_code, ms=f"{took * 1000:.0f}")
30      return response
```

**What each part does:**

- Line 5: `cid_var` is a **context variable**, a place to keep a value that belongs to the current request only, so that two requests handled at the same time do not mix their ids.
- Lines 11 to 13: `log` prints one line with the time, the service name, the id and the event, followed by any extra `key=value` pairs. Every line has the same shape, so it can be searched with `grep`.
- Lines 16 to 18: the middleware sets the id from the incoming header, or makes a new 8-character one.
- Lines 19 to 21: take the time before and after the real handler runs.
- Lines 22 to 28: for every route except `/metrics` and `/healthz`, update the counters and the histogram ([section 9](#9-observability-logs-metrics-traces-and-the-correlation-id) point 3).
- Line 29 writes the `request` log line with the path, the status and the milliseconds. Line 30 returns the response.

```
 1  @app.get("/work")
 2  def work():
 3      time.sleep(DELAY)
 4      if not NEXT:
 5          return {"name": NAME, "chain": [NAME]}
 6      try:
 7          r = httpx.get(NEXT + "/work", headers={"x-correlation-id": cid_var.get()}, timeout=3)
 8          if r.status_code >= 500:
 9              log("downstream_failed", next=NEXT, status=r.status_code)
10              return JSONResponse(status_code=502, content={"name": NAME, "error": f"{NEXT} answered {r.status_code}"})
11          return {"name": NAME, "chain": [NAME] + r.json()["chain"]}
12      except httpx.HTTPError as exc:
13          log("downstream_failed", next=NEXT, error=type(exc).__name__)
14          return JSONResponse(status_code=502, content={"name": NAME, "error": f"{type(exc).__name__} calling {NEXT}"})
```

**What each part does:** this is the `/work` route. Line 3 does the fake work. Lines 4 and 5: the last service in the chain answers. Line 7 calls the next service and **passes the same id on** in the `x-correlation-id` header: that one header is the whole mechanism. Lines 8 to 10 turn a failure of the next service into a `502` and log it; lines 12 to 14 do the same for a connection that failed.

An excerpt of the run in [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) (the request was sent with the id `demo-0001`; each service wrote its line in its own log file, and the demo printed the lines that carry the id):

```
$ python3 chain_demo.py
--- the same request, one log line per service, found by its correlation id ---
12:11:08 service=shop cid=demo-0001 event=request path=/work status=200 ms=398
12:11:08 service=orders cid=demo-0001 event=request path=/work status=200 ms=260
12:11:08 service=inventory cid=demo-0001 event=request path=/work status=200 ms=101
```

**How to read this output:** three lines, three services, **one id**. The order in the output is the order of the log files (`shop`, `orders`, `inventory`), not time. The `ms` values are nested: `shop` was busy 398 ms because it waited for `orders` (260 ms), which waited for `inventory` (101 ms). Subtracting a service's callee gives the service's own part of the time:

| service | total ms | minus the next service | its own time |
|---|---|---|---|
| shop | 398 | 260 | about 138 ms |
| orders | 260 | 101 | about 159 ms |
| inventory | 101 | none | about 101 ms |

Each service's own work was 0.1 s, so the rest (about 40 to 60 ms each) is the network hop and the web framework. That arithmetic, done automatically and drawn as a waterfall, is what a **trace** is.

**2. Logs as fields, not sentences: an illustration with made-up lines.** `observe_demo.py` uses three hand-written lines, once as free text and once as structured fields (JSON). They are **not** output of a service; they only show what a search can do.

```
 1  # doc 06 section observe: the same event as an unstructured line and as a structured line, and what a search can do with each
 2  import json
 3  import re
 4
 5  unstructured = [
 6      "Transfer 8282620468 from 1 to 2 of 25.00 completed in 59 ms",
 7      "transfer b39599b7ef failed: account 2 is frozen",
 8      "Transfer 77aa10 from 3 to 4 of 10.00 completed in 41 ms",
 9  ]
10  structured = [
11      {"event": "transfer_state", "transfer_id": "8282620468", "state": "COMPLETED", "ms": 59, "cid": "ebfaa8c01214"},
12      {"event": "transfer_state", "transfer_id": "b39599b7ef", "state": "COMPENSATED", "reason": "account_frozen", "cid": "d88d1902b4b3"},
13      {"event": "transfer_state", "transfer_id": "77aa10", "state": "COMPLETED", "ms": 41, "cid": "9c0a13b2e771"},
14  ]
15  print("question: how many transfers completed, and how long did they take?")
16  done = [l for l in unstructured if "completed" in l]
17  ms = [int(re.search(r"in (\d+) ms", l).group(1)) for l in done]
18  print("  unstructured text: needed a hand-written pattern per line shape ->", len(done), "completed, ms", ms)
19  done = [e for e in structured if e["state"] == "COMPLETED"]
20  print("  structured fields: filter on a field, read another               ->", len(done), "completed, ms", [e["ms"] for e in done])
21  print("question: why did b39599b7ef fail?")
22  print("  unstructured text:", [l for l in unstructured if "b39599b7ef" in l][0])
23  print("  structured fields:", json.dumps(next(e for e in structured if e["transfer_id"] == "b39599b7ef")))
```

**What each part does:**

- Lines 5 to 9: three log lines as sentences; line 7 is the failed transfer. Lines 10 to 14: the same three events as dictionaries with named fields, including the correlation id `cid`.
- Lines 15 to 18: "how many completed and how long did they take?" On text, the code needs a **pattern** that matches the exact wording (`in (\d+) ms`, line 17); on fields it is a filter and a lookup (lines 19 and 20).
- Lines 21 to 23: "why did this transfer fail?" Text: find the line that contains the id and read it as a sentence. Fields: find the record and print it with the reason and the correlation id.

```
$ python3 observe_demo.py
question: how many transfers completed, and how long did they take?
  unstructured text: needed a hand-written pattern per line shape -> 2 completed, ms [59, 41]
  structured fields: filter on a field, read another               -> 2 completed, ms [59, 41]
question: why did b39599b7ef fail?
  unstructured text: transfer b39599b7ef failed: account 2 is frozen
  structured fields: {"event": "transfer_state", "transfer_id": "b39599b7ef", "state": "COMPENSATED", "reason": "account_frozen", "cid": "d88d1902b4b3"}
```

**How to read this output:** both ways get the same two answers, so the difference is not the result but the **cost of asking**. The text version needed a hand-written pattern for one wording; if a developer rewrites the sentence ("finished in 59 ms"), the pattern silently matches nothing. The field version does not depend on wording. The structured line also carries `reason: account_frozen` and the `cid`, so the next step ("show everything with this cid") is one filter. Doc 07 writes every line of its four services as `key=value` fields with `cid=` on each one, and its run shows one transfer found across all of them with one `grep` ([doc 07 section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)). A log shipper such as the ELK stack or Loki, not run here, reads these fields and indexes them so that the search covers all services at once.

**3. Metrics: run for real, in a hand-written format.** A **metric** is a number that is updated as the program runs and read at intervals by a monitoring system (Prometheus is the common one in container platforms; it was **not** run here). The service writes the numbers in the plain-text format Prometheus reads, **by hand** (lines 71 to 76 of `mini_service.py`), so the format can be seen without installing anything. The excerpt is the `orders` service in the chain run, after two requests, one of which failed because `inventory` was stopped:

```
$ python3 chain_demo.py
--- metrics of the orders service (hand-written prometheus text format) ---
http_requests_total{service="orders"} 2
http_request_errors_total{service="orders"} 1
http_request_duration_seconds_bucket{service="orders",le="0.01"} 0
http_request_duration_seconds_bucket{service="orders",le="0.05"} 0
http_request_duration_seconds_bucket{service="orders",le="0.1"} 0
http_request_duration_seconds_bucket{service="orders",le="0.5"} 2
http_request_duration_seconds_bucket{service="orders",le="1.0"} 2
http_request_duration_seconds_sum{service="orders"} 0.390
```

**How to read this output:**

- `http_requests_total ... 2` is a **counter**: it only goes up. A monitoring system turns the difference between two readings into a rate (requests per second). Here, 2 requests.
- `http_request_errors_total ... 1`: one of the two answered `5xx` (the `502` of the chain demo). Errors divided by requests is the **error rate**, 50% here.
- The `_bucket` lines are a **histogram** of durations. `le="0.5"` means "less than or equal to 0.5 seconds", and the buckets are **cumulative**: both requests took under 0.5 s (so `le="0.5"` is 2) and neither took under 0.1 s (so `le="0.1"` is 0). That shows the requests took between 0.1 and 0.5 s. From the buckets a monitoring system estimates percentiles ("95% of requests took under X").
- `http_request_duration_seconds_sum 0.390` is the total time of all requests; with 2 requests the mean is 0.195 s (0.26 s for the success and about 0.13 s for the failure, which is shorter because it ended at the refused connection).
- What the hand-written format leaves out: a real histogram also has a `+Inf` bucket and a `_count` line, which this one omits; it is enough to show the idea and **not** a complete exporter. A real service would use a client library.
- Rate, errors and duration, in that order, are the three numbers to watch for any service (the "RED" method). They answer "is it healthy?", and the logs answer "what happened to this one request?".

**4. Traces, not run here.** A **trace** is the record of one request's path: a tree of **spans**, each span being one piece of work in one service with a start time and a duration, joined by the same trace id (the correlation id idea, with parent and child links). **OpenTelemetry** is the common standard for producing them and tools such as Jaeger or Tempo draw them as waterfalls. No tracing system is installed on this machine, so none was run; the table above (total minus the callee) is the same arithmetic by hand from real log lines.

![Logs, metrics and traces, joined by one correlation id](../diagrams/doc06_observability.png)

**How to read this diagram:** along the top, the three kinds of signal: **logs** (blue: what happened, one line per event, carrying the id), **metrics** (green: numbers over time such as requests, errors, seconds) and **traces** (purple: one request's path with timings). Along the bottom, three services (grey: `shop`, `orders`, `inventory`) each hold the same `cid=abc123`; the arrows between them are labelled `header`, because the id travels from one service to the next in an HTTP header. The amber box on the right is the search: `grep cid=abc123` over the logs of every service. The two notes in the middle say what the id buys (one question crossing several programs) and that doc 06 ran it for real in the chain demo.

**5. Where each tool lives on a container platform.** Containers write logs to standard output, and the platform collects them ([doc 05](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) showed why files inside a container are the wrong place; factor XI below). Kubernetes shows them with `kubectl logs` ([doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)). The gateway makes the correlation id for requests that arrive without one ([section 5](06%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door) in this doc, [doc 07 section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) in the real services). Metrics endpoints are scraped by Prometheus. The probes of [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) are the **health** signal that Kubernetes itself reads.

### Connecting back

The simple version said one id ties logs, metrics and traces together. The chain run shows the id on three lines in three services, and the arithmetic of nested times is a trace done by hand. The structured-log illustration shows why fields beat sentences, and the metric excerpt shows the counters and the histogram a monitoring system would read. The parcel's tracking number is the header `x-correlation-id`: written on every form, passed on at every hand-over.

---

## 10. The twelve-factor app, and the honest list of what gets harder

### Simple version

The **twelve-factor app** is a list of twelve habits for writing a program that is easy to run as a service: keep settings outside the code, keep no important data inside the running program, print logs instead of managing files, start and stop quickly, and so on. A program written this way can be started ten times on ten machines by a platform without anyone logging in. The second half of this section is the other list that an interviewer wants to hear: **what gets harder** when you move from one program to many.

### Real-life example

A good camping stove: it lights from a standard gas can (no special parts, factor II), you change the heat with a dial and not by taking it apart (configuration is outside the stove, factor III), you can pack it away in a minute and set it up in a minute (factor IX), and it works the same in a field or a garden (factor X). A stove that needs a fixed fuel line and a plumber to move is the opposite.

### Real-world use case

A platform such as Kubernetes ([doc 08](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do) onward) starts, stops and moves copies of your program all day. That works only if the program takes its settings from the environment, keeps no state of its own, logs to standard output and shuts down when asked. Programs that break these habits are the ones that "work on my machine" and fail the first time a Pod is rescheduled.

### Technical deep dive — proven for real, and honest about what is not

**1. The twelve factors, and where each one appears in this series.** The list comes from the Twelve-Factor App document (12factor.net), which describes the practices in its own words; this table gives each factor in short form, **written from the published headings, not fetched in this session**, and says where the series shows it.

| # | factor | in one line | in this series |
|---|---|---|---|
| I | codebase | one codebase in version control, many deploys | the repo of the app; pipelines in [doc 14 section 2](14%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is) |
| II | dependencies | declare and isolate them | pinned requirements and hashes ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)), the image ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) |
| III | config | settings in the environment, not in the code | run below; `.env` and secrets ([doc 04 section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)), ConfigMaps ([doc 11 section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)) |
| IV | backing services | a database is an attached resource named by a URL | `DATABASE_URL` and the name `db` ([doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)) |
| V | build, release, run | build once, then run the same image | Dockerfile and tags ([doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it)), pipeline ([doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#6-building-the-docker-image-and-tagging-it)) |
| VI | processes | stateless; keep state in a service | run below |
| VII | port binding | the app listens on a port itself | `uvicorn` on 8000, `-p` ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)) |
| VIII | concurrency | scale by starting more processes | replicas ([doc 13 section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)) |
| IX | disposability | start fast, stop gracefully | stop signals and `--init` ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)) |
| X | dev and prod parity | keep the environments alike | Compose overrides ([doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)) |
| XI | logs | write to standard output, someone else collects | run below; [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| XII | admin processes | run one-off tasks in the same environment | the `init` job ([doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)), Jobs ([doc 11 section 7](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)) |

**2. Three factors, run for real.** `twelve_demo.py` shows three of the twelve with real processes.

```
 1  # doc 06 section twelve: three of the twelve rules shown with a real service
 2  # config in the environment, state outside the process, logs on stdout
 3  import tempfile
 4  import time
 5
 6  import httpx
 7
 8  from procs import start, stop
 9
10  PORT = 20640
11  tmp = tempfile.mkdtemp(prefix="d06-twelve-")
12
13  print("=== factor III, config in the environment: one program, two settings ===")
14  for name, delay in (("dev", "0"), ("prod", "0.3")):
15      p = start("mini_service.py", PORT, {"NAME": f"svc-{name}", "DELAY": delay}, f"{tmp}/{name}.log")
16      t = time.perf_counter()
17      r = httpx.get(f"http://127.0.0.1:{PORT}/work")
18      print(f"  NAME=svc-{name} DELAY={delay}: answered {r.json()['name']} in {(time.perf_counter() - t) * 1000:.0f} ms")
19      stop(p)
20
21  print("=== factor VI, stateless processes: a counter kept in memory against one kept in a file, across a real restart ===")
22  import subprocess
23  import sys
24
25  counter = """
26  import sqlite3, sys
27  memory = 0
28  db = sqlite3.connect(sys.argv[1])
29  db.execute("create table if not exists c (n integer)")
30  if db.execute("select count(*) from c").fetchone()[0] == 0:
31      db.execute("insert into c values (0)")
32  for _ in range(int(sys.argv[2])):
33      memory += 1
34      db.execute("update c set n = n + 1")
35  db.commit()
36  print("memory counter", memory, "| file counter", db.execute("select n from c").fetchone()[0])
37  """
38  for label, times in (("first run, 3 requests", "3"), ("restarted, 0 requests", "0")):
39      out = subprocess.run([sys.executable, "-c", counter, f"{tmp}/counter.db", times], capture_output=True, text=True).stdout.strip()
40      print(f"  {label:24s}: {out}")
41
42  print("=== factor XI, logs are a stream: the service only prints, something else decides where lines go ===")
43  p = start("mini_service.py", PORT, {"NAME": "svc-log"}, f"{tmp}/stdout.log")
44  httpx.get(f"http://127.0.0.1:{PORT}/work")
45  stop(p)
46  print("  the service wrote one line to its standard output, nothing else:")
47  print("   ", open(f"{tmp}/stdout.log").read().strip().splitlines()[-1])
```

**What each part does:**

- Lines 14 to 19 (factor III): start the same program twice, once with `NAME=svc-dev DELAY=0` and once with `NAME=svc-prod DELAY=0.3`, and time one request to each. Only the environment differs; the code is the same file.
- Lines 25 to 37 (factor VI): a small program that keeps a counter **two ways**: a variable in memory (`memory`, line 27, line 33) and a row in a SQLite file (`c`, lines 29 to 34). Lines 38 to 40 run it twice as two separate processes: first with 3 requests, then "restarted" with 0 requests.
- Lines 43 to 47 (factor XI): start the service with its output redirected to a file by whoever starts it (the `log` argument of `start`), send one request, and show that the service wrote **one line to standard output** and nothing else.

```
$ python3 twelve_demo.py
=== factor III, config in the environment: one program, two settings ===
  NAME=svc-dev DELAY=0: answered svc-dev in 65 ms
  NAME=svc-prod DELAY=0.3: answered svc-prod in 320 ms
=== factor VI, stateless processes: a counter kept in memory against one kept in a file, across a real restart ===
  first run, 3 requests   : memory counter 3 | file counter 3
  restarted, 0 requests   : memory counter 0 | file counter 3
=== factor XI, logs are a stream: the service only prints, something else decides where lines go ===
  the service wrote one line to its standard output, nothing else:
    12:11:23 service=svc-log cid=82d9c4e1 event=request path=/work status=200 ms=2
```

**How to read this output:**

- **Factor III.** The same program answers as `svc-dev` in 65 ms and as `svc-prod` in 320 ms: the 0.3 s is the `DELAY` setting. One image, many configurations, with no rebuild. (The `svc-dev` time is a single request: the practice file of [section 12](#12-interview-questions-and-practice-questions) printed 19 ms for the same line, so one request time varies a lot between runs; the cause was not investigated, only the 0.3 s difference from `DELAY` is the lesson.)
- **Factor VI.** After the first run both counters read 3. After the restart, the **memory** counter reads 0 and the **file** counter still reads 3. A program that keeps important data in its own memory loses it whenever it is restarted, moved or replaced, which on Kubernetes happens routinely. State belongs in a database, a volume ([doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)) or another service. A side effect: if state lives in the process, **two copies** of it disagree, so it cannot be scaled by starting more.
- **Factor XI.** The only thing the service did with its logs was print them. Where the line goes (a file, the terminal, a log collector) is decided by whoever starts the process. In Docker that is `docker logs`; in Kubernetes it is `kubectl logs` and a collector.

**3. What gets harder with microservices: the list to give in an interview.** Every row has a section of this doc that ran it.

| what gets harder | why | run in |
|---|---|---|
| **calls can fail or be slow** | a function call became a network call (thousands of times slower on one machine, measured) | [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right), [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| **failure spreads** | in a chain, one stopped service fails every caller above it; availability multiplies | [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) |
| **data is in several places** | no joins, no cross-service transaction; copies lag; events can be lost or repeated | [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) |
| **repeats happen** | retries and at-least-once delivery mean the same request twice | [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| **finding a bug** | the story of one request is in many logs | [section 9](#9-observability-logs-metrics-traces-and-the-correlation-id) |
| **finding each other** | addresses change; names, a registry or a platform are needed | [section 8](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) |
| **versions must fit** | services deploy separately; a changed API breaks callers (a breaking change needs a new version of the contract) | [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) |
| **testing** | a test of one service needs the others, or fakes of them; the full system is only tested running | [doc 07 section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway) |
| **running cost** | many images, many pipelines, a gateway, a registry, monitoring, a platform | [doc 08 section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do), [doc 14 section 2](14%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is) |
| **security surface** | more network paths, more secrets, more things to patch | [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies), [doc 10 section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which) |
| **people** | the boundaries between services become boundaries between teams, and wrong ones are expensive | [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) |

The honest summary for an interviewer: **microservices trade the problems of one big program for the problems of many small ones talking over a network**. They pay off for large teams, uneven load and parts that must change or fail independently; for a small team and a new product a well-organised monolith is usually the better answer ([section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)). Doc 07 shows each of these costs in a working four-service version of the Accounts API: [doc 07 section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway).

### Connecting back

The simple version said the twelve factors make a program easy to run as a service, and that there is a second list of what gets harder. The run proves three factors on real processes: the same file behaves differently with different environment variables, a counter in memory is lost on restart while a file is not, and the service only prints. The camping stove is the program that takes its settings from outside and can be packed up and set up again anywhere. The second table is the bill that arrives with the benefits, and each row of it is a section that already ran the problem.

---

## 11. How the output in this doc was actually captured

### Simple version

This section is the honesty page of doc 06: what was run for real, what stood in for something else, what is a computation and not a measurement, and what was not run at all.

### Real-life example

A lab notebook with a column for "measured", a column for "calculated" and a column for "read in a book". A reader can trust the first column most, and always knows which column a number came from.

### Real-world use case

When you answer an interview question with "I ran it and saw this", it must be true. This table says which sentences of doc 06 are of that kind.

### Technical deep dive — what was run and what was not

**1. How everything ran.** Every program is plain Python (FastAPI, `httpx`, `uvicorn`, `sqlite3`, all installed already for the FastAPI series) started as ordinary processes on ports 20600 to 20699 of this machine, which has 2 CPU cores shared with other work. Each demo started its own services and stopped them at the end by process id. Only one Docker run was made (point 3). Nothing was run on Ani's laptop.

**2. Run for real, with the output pasted.**

| section | program | what ran | run file |
|---|---|---|---|
| [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right) | `call_cost.py` | a function call against 300 HTTP calls to a real FastAPI process | `call_cost.txt` |
| [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) | `shared_db_demo.py` | two SQLite scenes (shared file, database per service with an HTTP server) | `shared_db_demo.txt` |
| [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) | `chain_demo.py` | three real services in a chain, a stop, log lines and metrics | `chain_demo.txt` (excerpts `chain_demo_logs.txt`, `chain_demo_metrics.txt`) |
| [section 5](06%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door) | `gateway_demo.py` | a 32-line gateway and two services, six requests | `gateway_demo.txt` |
| [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) | `data_demo.py`, `saga_demo.py` | an application-side join over HTTP; two SQLite files and a queue; a saga in plain Python | `data_demo.txt`, `saga_demo.txt` |
| [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) | `resilience_demo.py` | timeout, retry, breaker, idempotency, bulkhead against `flaky_service.py` | `res_timeout.txt`, `res_retry.txt`, `res_breaker.txt`, `res_idempotency.txt`, `res_bulkhead.txt` |
| [section 8](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) | `discovery_docker.sh` | one user-defined Docker network, two containers with a shared alias, one lookup container | `discovery_docker.txt` |
| [section 10](#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder) | `twelve_demo.py` | the same service with two environments, a memory counter and a file counter across a restart, one log line on standard output | `twelve_demo.txt` |

**3. The only Docker run.** `discovery_docker.sh`: network `d06-net`, containers `d06-web1` and `d06-web2` (image `pybase:2`, the stand-in for `python:3.13-slim` described in [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)), then a throw-away container. All three and the network were removed at the end of the script. The addresses `172.23.0.x` in the run file differ from the `172.18.0.x` of the practice file (a second run of the same script): the names resolve the same way and the numbers are not stable, which is the point of [section 8](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery). The cause of the different subnet was not investigated.

**4. Stand-ins and illustrations (labelled where they appear).**

| what | what it really is | difference from the real thing |
|---|---|---|
| the queue in `queue_demo.py` and `data_demo.py` | `queue.Queue` inside one program | a real broker (RabbitMQ, Kafka, SQS) is a separate program that stores messages; **no broker was run** |
| the registry in `discovery_demo.py` | a Python object with heartbeats | an illustration of what Docker's DNS and Kubernetes do; addresses `10.0.0.x` are made up |
| the lines of `observe_demo.py` | three made-up text lines and three made-up records | not output of a service; they show what a search can do |
| the metrics text | written by hand in `mini_service.py` | the Prometheus format, without `+Inf` and `_count`; Prometheus itself was not run |
| the gateway | 32 lines of FastAPI | what Kong, NGINX or Traefik do, in miniature; none was run |
| the API key and secrets | `key-made-up-test-value` and similar | made-up values for the demo only |

**5. Computed, not measured.** The availability arithmetic (99.9% three times is 99.70%), and the jitter demo of [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) (20 clients with a seeded random generator, no network). The number "about ten thousand times slower" of [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right) is a **measurement**, but see the next point.

**6. Two measurements that disagree, kept on purpose.** `call_cost.py` ran twice. In the run used in [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right): 0.29 microseconds for the function call and 3,353 microseconds for the HTTP call, a ratio of 11,717. In the run inside the practice file: 0.10 and 2,023 microseconds, a ratio of 20,462. Both say "a network call on one machine costs thousands of times a function call", and they disagree by almost a factor of two on the ratio, because the machine is shared and busy at different moments, and a function call this small is hard to time. The same effect shows in smaller ways elsewhere: the failing request of the chain took 0.30 s in one run and 0.26 s in the practice run; the fast calls without a bulkhead waited 4.09 s in one run and 3.88 s in the other. Nothing was adjusted to make the runs agree.

**7. A diagram whose numbers come from another doc.** The circuit-breaker diagram quotes the pause of 5 seconds and "about 0.00 s instead of 1.01 s" from the run of doc 07 ([doc 07 section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)); the demo of [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) used a 2-second pause. Both are labelled in the text.

**8. Not run here.** A message broker (RabbitMQ, Kafka, SQS); an API gateway product; Prometheus, Grafana, ELK, Loki; OpenTelemetry or Jaeger; Kubernetes (no cluster on this machine: [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) and [doc 08 section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do) cover what it adds); Netflix Eureka, Consul or any other registry; two-phase commit and the outbox pattern (described only). The twelve factors are written from the published headings and were not fetched in this session.

**9. Clean-up.** Every service process was stopped by its demo; the containers and the network `d06-net` were removed (`docker ps -a --filter name=^d06-` is empty at the end of the work). The code stays in `microservices/fundamentals/`.

### Connecting back

The simple version said this page separates measured, computed, stand-in and not run. The tables do that: the programs of the first table ran for real, six items are stand-ins or illustrations with their differences, two numbers are computed, one measurement was taken twice and disagreed, and a list of tools was not run.

---

## 12. Interview questions and practice questions

### Simple version

Twenty questions an interviewer may ask about microservices, each with a short answer to say aloud and a link to the section that proves it, then eight solved practice questions in a file you can run.

### Real-life example

Flash cards: the question on the front, a two-line answer on the back, and the page where the proof is in the corner.

### Real-world use case

Microservice interviews have two shapes: "design this system" (answer with boundaries, data ownership and failure handling) and "what goes wrong and how do you handle it?" (answer with the list of problems and the tool for each). The answers below follow those shapes.

### Technical deep dive — the questions

**1. What is a microservice, and how is it different from a monolith?** A small program that owns one business job and its data, deployed on its own, reached over the network; a monolith is one program deployed as one unit. → [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)

**2. When would you not use microservices?** A small team, a new product with unclear boundaries, modest load, a need for cross-part transactions, or no platform to run them. Start with a modular monolith. → [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)

**3. What is a distributed monolith?** Services that must be deployed together, call each other in long chains or share one database: the cost of microservices with none of the benefits. → [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right), [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database)

**4. How do you decide where one service ends?** One job in one sentence; things that change together stay together; every table has one owner; ask what happens when it is down. → [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database)

**5. Why does each service need its own database?** So that its storage can change without breaking others; the run shows a column rename breaking billing when the database was shared and going unnoticed when billing used the API. → [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database)

**6. How much slower is a network call than a function call?** Thousands of times on one machine (measured: microseconds against milliseconds), more across machines; so every call needs a timeout and a plan for failure. → [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)

**7. Synchronous call or queue: how do you choose?** Synchronous when the caller needs the answer to go on; a queue or event when it only announces something or the work can wait; a queue costs certainty (the sender does not know the result, messages can repeat). → [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks)

**8. Why does a chain of calls hurt availability?** The times add and the availabilities multiply (99.9% three times is 99.70%), and a failure at the end travels up to the front. → [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks)

**9. What does an API gateway do, and what should it not do?** One door: routing, authentication, rate limiting, TLS, correlation id, clean error answers. Not business rules, and it must not be a single point of failure. → [section 5](06%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door)

**10. Why can you not join across services, and what do you do?** The data is in different databases; the caller fetches and combines, and batches the questions (10 calls against 1 in the run). → [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga)

**11. What is eventual consistency?** Copies of data in different services agree after a short delay, not at once; the report showed 0 orders and then 1. A lost event leaves them different for good unless it is sent again. → [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga)

**12. What is a saga?** A business action split into local steps, each with an undo; if a step fails the undos of earlier steps run in reverse. It gives no isolation: the half-finished state is visible. Orchestration (one leader) or choreography (events). → [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga), [doc 07 section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)

**13. What does a timeout protect against, and what does it not tell you?** A slow or hung dependency tying up the caller; it does not tell you whether the other side finished the work. → [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)

**14. Why exponential backoff and jitter?** Backoff gives a struggling service room (0.2, 0.4, 0.8 s); jitter spreads the clients so they do not return at the same instant (20 of 20 together without it, at most 5 with it). → [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)

**15. What are the states of a circuit breaker?** Closed (calls go, failures counted), open (calls refused at once for a pause), half open (one trial call; success closes, failure reopens). → [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)

**16. How do you avoid charging a customer twice?** An idempotency key made once per business action and sent on every retry; the receiver stores the key and the first result. The run: three charges without a key, one with. → [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)

**17. What is a bulkhead?** A limit on how many calls to one dependency may run at once, so that one slow dependency cannot take every thread; the fast calls took 0.05 s instead of 4.09 s, at the price of refusing some slow calls. → [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)

**18. How does one service find another?** By name, through DNS or a registry; Docker's DNS gave an alias that resolved to two containers; Kubernetes Services give a stable name and virtual address. → [section 8](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery), [doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)

**19. How do you debug a request across services?** A correlation id made at the gateway, passed in a header, written on every log line; then one search shows the journey, and the nested times show where it waited. Logs, metrics and traces answer different questions. → [section 9](#9-observability-logs-metrics-traces-and-the-correlation-id), [doc 07 section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)

**20. What are the twelve-factor rules most important for containers, and what gets harder with microservices?** Config in the environment, stateless processes, logs to standard output, fast start and graceful stop; harder: network failure, data in several places, repeats, debugging, finding services, versions, testing, running cost, security surface. → [section 10](#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)

For the interview questions that cut across all five tools, see [doc 19 section 6](19%20the%20whole%20pipeline%20recap_3.md#6-interview-questions-microservices).

**The practice file.** `practice/06 microservices fundamentals.sh` has eight solved questions. Each is a few commands (mostly running one of the programs of `microservices/fundamentals/`), a lowercase note block, and the real output printed when the file was generated. Set `FUND` to the folder as the header of the file says, and install `fastapi`, `uvicorn` and `httpx` once.

| # | practice question | the idea it practises | section |
|---|---|---|---|
| 1 | what does the network cost, and what does a shared database do to a team? | function call against HTTP; the column rename | [section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right), [section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) |
| 2 | a slow job inside the request against a queue; two services that disagree | queue as illustration; no join; eventual consistency; a lost event | [section 4](06%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks), [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) |
| 3 | one gateway in front of two services | 401, 404, 502; one stopped service | [section 5](06%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door) |
| 4 | a saga that works, one that rolls back, and one of your own | steps with undos run in reverse | [section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) |
| 5 | a timeout, a retry with backoff and jitter, and why jitter | the waits double; 20 of 20 against at most 5 | [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| 6 | a breaker, an idempotency key and a bulkhead | the printed states; one charge, not three | [section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| 7 | look up a service by name | a registry in memory; a Docker alias with two addresses | [section 8](06%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) |
| 8 | follow one request with a correlation id | nested times, 502 up the chain, metrics, structured logs, twelve-factor config | [section 9](#9-observability-logs-metrics-traces-and-the-correlation-id), [section 10](#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder) |

The file's header says which stand-in image to replace on your own machine (`python:3.13-slim` for `pybase:2`, question 7 only). Doc 07 starts from the same ideas and cuts the Accounts API of the FastAPI series into a gateway and three services, with a timeout, a retry, a breaker, an idempotency key, a saga and a correlation id in real code: [doc 07, from the section where it cuts the API](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway). Docs 08 to 13 then run such services on Kubernetes, starting from [doc 08 section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do).

### Connecting back

The simple version said these are the questions with short answers and links. Each answer points at a run, so a vague sentence can be backed by a specific result: the column rename that broke billing, three charges against one, the fast call that waited 4.09 seconds, the counter that survived a restart in a file and not in memory. The flash card is the answer, and the page number in the corner is the run that proves it.
