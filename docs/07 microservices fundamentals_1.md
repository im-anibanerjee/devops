# 07 — Microservices fundamentals, part 1 of 4: what microservices are, when not to use them, and where the lines between services go

This is doc 07 of the devops series. Docs 01 to 05 were about **one container at a time**: what a container is ([doc 01](01%20docker%20fundamentals_1.md)), how an image is built ([doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), how containers find each other and keep data ([doc 03](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)), how several of them start together ([doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)) and how to run them safely ([doc 05](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)). This doc is about the **design** of the program inside the containers: should an application be one program or several, and if several, where do you cut it, how do the pieces talk, what happens when one piece fails, and what do you give up? Doc 08 then does the cutting for real with the Accounts API of the FastAPI series, and docs 10 to 19 run such pieces on Kubernetes.

Almost everything here is **run for real**, but not in Docker: the demonstrations are small Python programs (FastAPI, `httpx` and `sqlite3`, all of which were already installed for the FastAPI series) started as ordinary processes on the machine, on ports 20600 to 20699. A process is enough because a microservice is, at its core, a program that listens on a port. There are two honest exceptions, and each is labelled where it appears. The **queue** of [section 4](07%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) is a Python `queue.Queue` inside one program, an illustration of the idea; no message broker (RabbitMQ, Kafka, Amazon SQS) is installed on this machine, so nothing about a real broker was run. And the **service discovery** of [section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) has one real Docker run (two containers on a network, to show names resolving) plus one in-memory illustration. Where something was not run at all, the text says "not run here".

This is part 1 of 4. It covers what doc 07 adds and the folder after it ([section 1](#1-what-doc-07-adds-and-where-it-lives-the-folder-after-doc-07)), what a monolith and a microservice system are, what each is good at and when a monolith is the right answer ([section 2](#2-monolith-against-microservices-and-when-a-monolith-is-right)), and how to draw the lines between services, why every service owns its database, and what happens when two services share one ([section 3](#3-drawing-boundaries-one-service-one-job-one-database)). Part 2 covers communication, the API gateway, and data that lives in several services (eventual consistency and the saga). Part 3 covers resilience (timeouts, retries, circuit breaker, idempotency keys, bulkheads) and service discovery. Part 4 covers observability, the twelve-factor rules, the honest list of what gets harder, how the output was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 07 add, and what does the devops folder look like now? → [section 1](#1-what-doc-07-adds-and-where-it-lives-the-folder-after-doc-07)
- What is a monolith, what is a microservice, and how much slower is a call over the network than a call inside one program? → [section 2](#2-monolith-against-microservices-and-when-a-monolith-is-right)
- When is a monolith the right answer? What is a "distributed monolith"? → [section 2](#2-monolith-against-microservices-and-when-a-monolith-is-right)
- How do I decide where one service ends and the next begins? → [section 3](#3-drawing-boundaries-one-service-one-job-one-database)
- Why does every service need its own database, and what breaks when two services share one? → [section 3](#3-drawing-boundaries-one-service-one-job-one-database)
- When should services call each other directly, and when should they use a queue? What is a message broker? → [section 4](07%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks)
- What is an API gateway and what does it do for a system like this? → [section 5](07%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door)
- How do I keep data correct when it lives in two services? What are eventual consistency and a saga? → [section 6](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga)
- What do timeouts, retries, a circuit breaker, idempotency keys and bulkheads each protect against? → [section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)
- How does one service find another? What do Docker and Kubernetes do about it? → [section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery)
- How do I follow one request through five services? What are logs, metrics, traces and a correlation id? → [section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)
- What is the twelve-factor app, and what gets harder in practice with microservices? → [section 10](07%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)
- Which parts of this doc ran for real? → [section 12](07%20microservices%20fundamentals_4.md#12-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions? → [section 13](07%20microservices%20fundamentals_4.md#13-interview-questions-and-practice-questions)

---

## 1. What doc 07 adds, and where it lives: the folder after doc 07

### Simple version

Doc 07 adds **four doc files** (this one is split in four parts), **eight diagrams**, **one practice file** with eight solved questions (a shell file whose commands run the Python programs), and a new folder, `microservices/fundamentals/`, that holds the small programs behind every demonstration: a flaky service, a gateway, a queue, a saga, the resilience tools and a few more. Nothing from docs 01 to 05 changed.

### Real-life example

A teacher who has taught the basics of cooking (docs 01 to 05: pots, recipes, kitchens that start together) now moves to **how to run a restaurant**: should one cook do everything or should there be stations, and what happens when a station falls behind? The new notebook pages are not recipes for one dish; they are small experiments, each one showing one problem of a busy kitchen with real timings.

### Real-world use case

When you are asked in an interview "have you worked with microservices?", the strong answer is not a list of tools. It is a list of problems and the standard fix for each: "a call can hang, so every call has a timeout; a call can be repeated, so writes carry an idempotency key". This folder is that list, with a program that shows each problem and its fix.

### Technical deep dive — proven for real

**1. The folder after doc 07.** New files are marked NEW; the Docker groups (docs 03 to 05) add their own folders next to this one and are shown as one line.

```
devops/
  docs/
    devops roadmap.md                           (unchanged)
    01 docker fundamentals_1..3.md              (unchanged)
    02 dockerfiles and images_1..4.md           (unchanged)
    03 .. 05  Docker networking, Compose, security   (written alongside this doc)
    07 microservices fundamentals_1.md          NEW  this part
    07 microservices fundamentals_2.md          NEW
    07 microservices fundamentals_3.md          NEW
    07 microservices fundamentals_4.md          NEW
  diagrams/
    doc07_monolith_vs_services.png              NEW
    doc07_shared_database.png                   NEW
    doc07_sync_vs_async.png                     NEW
    doc07_gateway.png                           NEW
    doc07_saga.png                              NEW
    doc07_breaker_states.png                    NEW
    doc07_retry_jitter.png                      NEW
    doc07_observability.png                     NEW
  practice/
    01 docker fundamentals.sh                   (unchanged)
    02 dockerfiles and images.sh                (unchanged)
    07 microservices fundamentals.sh            NEW  eight solved questions
  docker/                                       (docs 03 to 05 add their files here)
  microservices/
    fundamentals/                               NEW  the programs of this doc
      procs.py                                  start a program as a process, wait until it answers, stop it
      mini_service.py                           a tiny service: name, port, next service, delay, /metrics
      call_cost.py                              function call against network call (section 2)
      shared_db_demo.py                         shared database against database per service (section 3)
      chain_demo.py                             a real http call chain and its failure (sections 4 and 9)
      queue_demo.py                             synchronous against a queue, in one program (section 4)
      mini_gateway.py, gateway_demo.py          the smallest useful gateway (section 5)
      directory_service.py, data_demo.py        no joins, eventual consistency, a lost event (section 6)
      saga_demo.py                              the saga pattern in plain Python (section 6)
      flaky_service.py                          a service that can be told to misbehave (section 7)
      resilience.py, resilience_demo.py         timeout, retry, breaker, idempotency, bulkhead (section 7)
      discovery_demo.py, discovery_docker.sh    a registry in memory, and names in a Docker network (section 8)
      observe_demo.py                           unstructured against structured log lines (section 9)
      twelve_demo.py                            three twelve-factor rules shown (section 10)
```

**2. How the numbers in the section names match.** The names `section 2` to `section 10` in the comments of the list are the section numbers of this doc ([section 2](#2-monolith-against-microservices-and-when-a-monolith-is-right) is section 2, [section 3](#3-drawing-boundaries-one-service-one-job-one-database) is section 3, and so on), so a program can be found from the text that explains it and the other way round.

**3. What is real and what is not.** Every program in the folder was run for real and its output pasted. The stand-ins are the in-process queue (used in `queue_demo.py` and inside `data_demo.py`), the in-memory registry (an illustration of what Docker and Kubernetes do for you) and the made-up log lines of `observe_demo.py`; each is labelled in its file and in the text. [section 12](07%20microservices%20fundamentals_4.md#12-how-the-output-in-this-doc-was-actually-captured) lists all of it.

**4. Where this doc connects.** Back to [the image of doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) (the Accounts API is the sample app), to [doc 03's DNS](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) (names inside a network, used in [section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery)) and to [doc 04's Compose stack](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) (how several services start together, used in [doc 08](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)). Forward to [doc 08](08%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway), which cuts the Accounts API into three services behind a gateway with the same tools, and to Kubernetes ([doc 10](10%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do) onward), which provides discovery, scaling and restarts for such services.

### Connecting back

The simple version said doc 07 adds docs, diagrams, a practice file and a folder of small programs. The tree lists every one, and the list of stand-ins says which programs illustrate an idea and do not use the real tool.

---

## 2. Monolith against microservices, and when a monolith is right

### Simple version

A **monolith** is one program that does everything: it is built as one piece, started as one piece, and deployed as one piece. A **microservice system** is the same application cut into several small programs, each doing one job, each started and deployed on its own, talking to each other over the network. Neither is better. The monolith is simpler to build, run and debug; the services let teams and parts of the system move independently, and cost you the network, which is slower and can fail.

### Real-life example

One kitchen where one team makes every dish, against a food court where each stall makes one kind of food. In the single kitchen, passing a plate from the grill to the plating is one step across the counter. In the food court, a meal made of three stalls means three queues, and if the dessert stall runs out of power the other two keep selling. The food court also needs a map, a common payment system and a way to find out why your order took 40 minutes.

### Real-world use case

Almost every successful product starts as a monolith: one codebase, one database, one deploy. When the team grows past what one codebase can hold, or one part (payments, search) needs far more machines than the rest, that part is cut out as a service. Teams that start with ten services before they have ten teams often spend their first year on the plumbing described in this doc and not on the product.

### Technical deep dive — proven for real

![One program with modules, against several programs with their own data](../diagrams/doc07_monolith_vs_services.png)

**How to read this diagram:** on the left, the **monolith** (amber) is one program with one database. Inside it, accounts, transfers and notifications are **modules** (grey): separate folders of code that call each other with ordinary function calls. On the right, the same three jobs are three **services** (blue), three separate programs, and each has **its own database** (purple). The arrows labelled `http` are the calls between services: the same call that was a function call on the left now travels over the network. The note at the bottom says how much that costs, and the next paragraphs measure it.

**1. What the monolith and the services are, in one line each.** A monolith is deployed as one unit: change one line and the whole program is rebuilt, tested and restarted. A microservice is a program that owns one business job and its data, can be deployed without the others, and is reached over the network. The Accounts API of the FastAPI series (accounts, transfers, webhooks in one FastAPI app with one PostgreSQL database) is a **monolith**, and a well organised one: its routers, services and repositories are the modules of the diagram. Such a monolith is called a **modular monolith**, and it is the usual place to start.

**2. What the network costs: measured.** The program `call_cost.py` does the same tiny job (add one percent interest to a number) two ways: as a Python function call, and as an HTTP call to a real FastAPI service in another process on the same machine.

```
 1  # doc 07 section mono: the same job as a function call inside one program, and as a call over the network
 2  import time
 3
 4  import httpx
 5
 6  from procs import start, stop
 7
 8  PORT = 20601
 9
10
11  def add_interest(balance: int) -> int:
12      return balance + balance // 100
13
14
15  # a real fastapi service in its own process does the same job behind http
16  server = start("mini_service.py", PORT, {"NAME": "interest"})
17  URL = f"http://127.0.0.1:{PORT}/work"
18
19  N_LOCAL, N_HTTP = 100_000, 300
20  t = time.perf_counter()
21  for _ in range(N_LOCAL):
22      add_interest(1000)
23  local = (time.perf_counter() - t) / N_LOCAL
24
25  with httpx.Client() as c:
26      c.get(URL)
27      t = time.perf_counter()
28      for _ in range(N_HTTP):
29          c.get(URL)
30      kept = (time.perf_counter() - t) / N_HTTP
31
32  stop(server)
33
34  print(f"function call inside one program : {local * 1e6:10.2f} microseconds each  ({N_LOCAL} calls)")
35  print(f"http call, connection kept open   : {kept * 1e6:10.2f} microseconds each  ({N_HTTP} calls, same machine)")
36  print(f"so the network call on the same machine is about {kept / local:,.0f} times slower; between two machines it is slower again")
```

**What each line does:**

- Line 6 imports two helpers of this folder: `start` runs a Python file as a process and waits until it answers on its port, and `stop` ends it.
- Lines 11 and 12 are the job: one function that adds one percent. In the monolith this is the whole cost of the "call".
- Line 16 starts `mini_service.py` as a separate process on port 20601; its `/work` route stands in for "a service that does a small job". Line 17 builds its address.
- Lines 19 to 23 call the function 100,000 times and divide the elapsed time by 100,000.
- Lines 25 to 30 call the service 300 times over HTTP, through one `httpx.Client` that keeps the connection open (line 26 is one warm-up call that is not timed).
- Line 32 stops the service. Lines 34 to 36 print the two averages and their ratio.

```
$ python3 call_cost.py
function call inside one program :       0.29 microseconds each  (100000 calls)
http call, connection kept open   :    3352.71 microseconds each  (300 calls, same machine)
so the network call on the same machine is about 11,717 times slower; between two machines it is slower again
```

**How to read this output:** the function call costs about 0.3 **microseconds** (a microsecond is a millionth of a second). The HTTP call to a process **on the same machine** costs about 3,400 microseconds, 3.4 **milliseconds**: roughly ten thousand times more. The ratio on the last line (11,717) should not be trusted to the digit: the machine is shared with other jobs and the HTTP time changes from run to run (this program was not repeated for this doc, so no spread is quoted). The size of the gap is the lesson, not the exact number: and between two machines, or through a gateway, the gap grows, because the call also crosses a real network. This is the first thing that "gets harder" ([section 10](07%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)): everything that used to be a function call and is now a network call needs a **timeout** and a plan for failure ([section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)).

**3. What each style is good at.**

| question | monolith | microservices |
|---|---|---|
| how many things to deploy | one | one per service, and they must stay compatible |
| change a line of code | rebuild and redeploy everything | rebuild and redeploy only that service |
| scale one busy part | start more copies of everything | start more copies of that service only |
| one part crashes | often the whole program is down | the others keep running (if the callers are written to cope, [section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)) |
| a call between parts | a function call, always works, microseconds | a network call, can be slow, fail or arrive twice, milliseconds |
| a change touching two parts | one commit, one database transaction | two deploys and a plan for the data ([section 6](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga)) |
| find a bug | one log, one debugger | a request crosses several programs: needs a correlation id and tracing ([section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)) |
| teams | one codebase everyone edits | a team can own a service end to end |
| technology | one language and framework | each service may differ (a freedom that is also a cost) |
| running it | one program to monitor | dozens of programs, a registry of names, a gateway, a platform such as Kubernetes |

**4. When a monolith is the right answer** (this is a common interview trap: the answer "microservices" is usually wrong without a reason).

- **The team is small** (one team can keep one codebase in its head) and the product is new, so nobody yet knows where the natural boundaries are. Cutting at the wrong line is expensive to undo: services are much harder to re-shape than modules.
- **The load is modest.** One well-written program on one server, with a copy for safety, handles far more than most products ever receive.
- **You need transactions across the parts.** "Take the money out of one account and put it in another, or do neither" is one database transaction in a monolith ([section 6](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) shows what it costs when the two accounts live in two services).
- **You have no platform yet.** Services need an orchestrator, a registry, central logs and tracing. Without them, five services are five things that can fail without anyone seeing.

The usual advice is: **build a modular monolith first, with clear module boundaries and one database schema per module, and cut a module into a service only when you can name the pain it solves** (independent scaling, independent release, isolating a risky part, a team that must work alone).

**5. The failure of doing it halfway: the distributed monolith.** A system of services that **must be deployed together**, that call each other in long chains, or that share one database, has the costs of microservices (network, plumbing) and none of the benefits (independent change). It is slower and harder to run than the monolith it replaced. [section 3](#3-drawing-boundaries-one-service-one-job-one-database) shows the commonest cause, the shared database, and the [section 4](07%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) section shows how long synchronous chains make failures spread.

### Connecting back

The simple version said a monolith is one program and a microservice system is several, with a trade-off. The diagram shows the two shapes, and the measurement gives the trade-off a number: the same job is about ten thousand times more expensive over the network than inside one program. The table is the trade-off in rows, and the four reasons to stay with a monolith are the "it depends" that interviewers listen for.

---

## 3. Drawing boundaries: one service, one job, one database

### Simple version

Each service should do **one job** and **own its own data**. "Own" means no other service reads or writes its database directly: everyone else must ask the service through its public interface (its API). The line between two services is drawn where the **reasons to change** are different, because services that change together should not have been separated.

### Real-life example

Two neighbouring shops. If they share one back room (one stockroom), the baker cannot move the flour shelf without telling the florist, who keeps flower food on it. If each has its own stockroom, the florist only sees what the baker hands over the counter. The counter is the API; the back room is the database.

### Real-world use case

In a banking system the accounts team stores balances in whatever way suits them (integers of cents, a ledger table, later an event log), and the transfers, statements and fraud teams only ever see "the balance" through the accounts API. When the accounts team fixes a rounding problem, the others do not need to release anything.

### Technical deep dive — proven for real

**1. One service, one job.** A service is a good size when you can describe its job in one sentence without "and", when a small team can own it end to end, and when the reasons to change it are about **one part of the business**. The Accounts API of the FastAPI series has three such parts, and doc 08 cuts along them:

| service | one sentence | owns |
|---|---|---|
| `accounts` | keeps accounts and their balances, and moves money in or out of one account | the accounts table and the record of every movement |
| `transfers` | runs a transfer between two accounts from start to finish | the transfers table and each transfer's state |
| `notifications` | tells people what happened | the stored messages |

**2. Three tests for a boundary.** (a) *Change together or apart?* If two pieces are almost always edited in the same change, they belong together. (b) *Who owns the data?* Every table has exactly one owner; if two pieces write the same table, they are one service. (c) *Can it fail alone?* If the whole product is useless when this piece is down, the line may still be right (accounts), but every caller needs a plan for its failure ([section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)); if the product works without it (notifications), the line is a strong one. The opposite mistake is too many tiny services ("nano-services") where one business step needs eight network calls.

**3. Why a shared database breaks the idea: run for real.** The program `shared_db_demo.py` has two scenes. In scene A the billing service reads the accounts table straight from a shared SQLite file. In scene B the accounts service owns its table and billing asks it over HTTP. In both scenes, the accounts team makes the same change: money should not be stored as a decimal number that can lose cents, so `balance` becomes `balance_cents`, a whole number.

```
 1  # doc 07 section bound: two services that share one database, and what one team's change does to the other
 2  # then the same change when each service owns its data and the other one asks over http
 3  import http.server
 4  import json
 5  import os
 6  import sqlite3
 7  import tempfile
 8  import threading
 9
10  import httpx
11
12  PORT = 20602
13  tmp = tempfile.mkdtemp(prefix="d06-bound-")
14
15  print("=== A. shared database: the billing service reads the accounts table directly ===")
16  shared = f"{tmp}/shared.db"
17  db = sqlite3.connect(shared)
18  db.execute("create table accounts (id integer primary key, holder text, balance real)")
19  db.execute("insert into accounts values (1, 'Asha', 100.0), (2, 'Ben', 50.0)")
20  db.commit()
21
22
23  def billing_report():
24      # this is the billing team's code: it knows the table and the column names of the accounts team
25      return sqlite3.connect(shared).execute("select holder, balance from accounts order by id").fetchall()
26
27
28  print("billing report before the change:", billing_report())
29  print("the accounts team renames balance to balance_cents (a good change for them: money should not be a float)")
30  db.execute("alter table accounts rename column balance to balance_cents")
31  db.execute("update accounts set balance_cents = cast(balance_cents * 100 as integer)")
32  db.commit()
33  try:
34      print(billing_report())
35  except sqlite3.OperationalError as exc:
36      print("billing report after the change: FAILED with", type(exc).__name__, "-", exc)
37
38  print()
39  print("=== B. database per service: billing asks the accounts service over http ===")
40  own = f"{tmp}/accounts_own.db"
41  db = sqlite3.connect(own, check_same_thread=False)
42  db.execute("create table accounts (id integer primary key, holder text, balance real)")
43  db.execute("insert into accounts values (1, 'Asha', 100.0), (2, 'Ben', 50.0)")
44  db.commit()
45  COLUMN = {"name": "balance"}
46
47
48  class AccountsApi(http.server.BaseHTTPRequestHandler):
49      def do_GET(self):
50          # the public contract is: a list of {holder, balance}. how it is stored is the accounts team's business
51          rows = db.execute(f"select holder, {COLUMN['name']} from accounts order by id").fetchall()
52          scale = 100 if COLUMN["name"] == "balance_cents" else 1
53          body = json.dumps([{"holder": h, "balance": b / scale} for h, b in rows]).encode()
54          self.send_response(200)
55          self.send_header("Content-Length", str(len(body)))
56          self.end_headers()
57          self.wfile.write(body)
58
59      def log_message(self, *a):
60          pass
61
62
63  server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), AccountsApi)
64  threading.Thread(target=server.serve_forever, daemon=True).start()
65
66
67  def billing_report_http():
68      return [(a["holder"], a["balance"]) for a in httpx.get(f"http://127.0.0.1:{PORT}/").json()]
69
70
71  print("billing report before the change:", billing_report_http())
72  print("the accounts team makes the same rename inside its own database, and updates its own api code")
73  db.execute("alter table accounts rename column balance to balance_cents")
74  db.execute("update accounts set balance_cents = cast(balance_cents * 100 as integer)")
75  db.commit()
76  COLUMN["name"] = "balance_cents"
77  print("billing report after the change :", billing_report_http())
78  print("billing was not touched, not redeployed, and not even told")
79  server.shutdown()
```

**What each part does:**

- Lines 15 to 20 (scene A): make a SQLite database file `shared.db` with an `accounts` table of two rows. Everything in scene A uses this one file.
- Lines 23 to 25: `billing_report` is **the billing team's code**. It opens the shared file and runs `select holder, balance from accounts`: it has to know the table name and the column names.
- Lines 28 to 36: print the report, then the accounts team renames the column (line 30), converts the values to cents (line 31) and commits. The `try` shows the next billing report: the exception is caught and printed.
- Lines 40 to 45 (scene B): a second database file, owned by the accounts service. `COLUMN` records the current column name, which only the accounts side knows.
- Lines 48 to 60: the accounts service as a tiny HTTP server. Its **public contract** (comment on line 50) is "a list of holder and balance". It reads from whichever column is current (line 51) and converts back to units (line 52), so the answer's shape never changes.
- Lines 63 and 64: start that server on port 20602 in a background thread.
- Lines 67 and 68: `billing_report_http` is now billing's code: one HTTP call, no table names.
- Lines 71 to 79: the report, the same rename inside the accounts side only (lines 73 to 76), the report again.

```
$ python3 shared_db_demo.py
=== A. shared database: the billing service reads the accounts table directly ===
billing report before the change: [('Asha', 100.0), ('Ben', 50.0)]
the accounts team renames balance to balance_cents (a good change for them: money should not be a float)
billing report after the change: FAILED with OperationalError - no such column: balance

=== B. database per service: billing asks the accounts service over http ===
billing report before the change: [('Asha', 100.0), ('Ben', 50.0)]
the accounts team makes the same rename inside its own database, and updates its own api code
billing report after the change : [('Asha', 100.0), ('Ben', 50.0)]
billing was not touched, not redeployed, and not even told
```

**How to read this output:**

- Scene A before: the report works, two rows. After the accounts team's rename the billing report fails with `OperationalError - no such column: balance`. Nothing was wrong with billing's code: its **assumption about someone else's table** stopped being true. In production this is not a printed line in a demo: it is a failed nightly job in a team that was not told.
- Scene B before: the same two rows. After the same rename, billing prints the same report, because the accounts service changed its own storage **and its own answering code** (line 76) and kept the contract. The last line is the point: billing was not touched, not redeployed, and not even told. The rename was an internal matter.

![Why a shared database couples services, and what an owned database changes](../diagrams/doc07_shared_database.png)

**How to read this diagram:** on the left, billing and accounts (blue) both go straight to **one database** (purple). Billing's red arrow reads the column `balance`; accounts' red arrow renames it. Because both touch the same table, one team's change is the other team's outage. On the right, only accounts has a line to its **own database**; billing has a green arrow to the **accounts service** (`GET /accounts`) and no connection to the database at all, so the table can change without billing noticing.

**4. What owning the data costs.** It removes tidy things: no foreign key between a table in one service and a table in another, no `JOIN` across services, no single transaction that covers both. [section 6](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) runs each of these problems for real (an application-side join, a read model that lags, a saga) and shows the usual fix.

**5. "Own" does not mean "a separate database server".** A service may share a database **server** with others as long as each has its own database or schema, its own user and password, and nobody reads another's tables. That is a hosting choice (cheaper, fewer machines); the **coupling** is in who reads which table. In doc 08 each service has its own SQLite file; PostgreSQL (the `pgbase:1` of [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)) would behave the same for this rule, with the difference noted in [doc 08](08%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway).

**6. The contract is the API.** Once billing depends on "a list of holder and balance", that shape is a promise. Adding a field is safe (old callers ignore it); renaming or removing one is a breaking change that needs a new version of the API (`/v2/accounts`) and a period when both exist. The Accounts API of the FastAPI series already has this habit in small: its response models (`AccountOut`) are the contract and the database model is private.

### Connecting back

The simple version said each service does one job and owns its data. The table gives the three jobs; the three tests show how to find a boundary; the run shows what the rule is for: the same column rename broke billing when the database was shared and went unnoticed when billing had to ask through the contract.
