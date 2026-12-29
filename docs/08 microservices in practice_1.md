# 08 — Microservices in practice, part 1 of 5: what doc 08 adds, and how the Accounts API is cut into services

[Doc 07](07%20microservices%20fundamentals_1.md) was the theory of microservices, shown with small throw-away programs: what a service is, why it owns its data, and the toolbox against failure (timeouts, retries, circuit breakers, idempotency keys, sagas, correlation ids). This doc, 08, **builds it for real on the application the whole series uses**: the Accounts API of the FastAPI series ([the image of doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) is cut into **four programs**: a **gateway** (the one front door) and three services, **accounts**, **transfers** and **notifications**. Each one is real FastAPI code with its own database file, and every protection of [doc 07's toolbox](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) is in the code and is proved by a run: stop a service and watch the callers, crash the transfers service in the middle of a transfer and watch the saga finish it, follow one request through four log files by one id. At the end the four programs are packaged as four container images and started together with Compose, with the patterns of [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line).

What is real and what is a stand-in, in one paragraph. **Real:** the four services (about 680 lines of Python, shown file by file), every run in this doc (they were all started on this machine, on ports 20700 to 20703), the four container images (built here) and the Compose run (four containers, one network, three volumes). **Stand-ins:** the base image is `pybase:2` instead of `python:3.13-slim` and the packages come from a folder of pre-downloaded wheels, because Docker Hub and PyPI are not reachable from the machine that built the images ([section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose) shows both Dockerfiles side by side); the databases are SQLite files, not PostgreSQL (the FastAPI series used PostgreSQL; [section 2](#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway) says what that changes). **Not run:** Kubernetes (no cluster on this machine; docs 10 to 19 cover it and this doc links forward to them), a message broker, Prometheus or any tracing system. [section 10](08%20microservices%20in%20practice_5.md#10-how-the-output-in-this-doc-was-actually-captured) lists all of it.

This is part 1 of 5. Part 1 is the folder after doc 08 ([section 1](#1-what-doc-08-adds-and-where-it-lives-the-folder-after-doc-08)) and the **decision**: where the cuts go and what each service owns ([section 2](#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway)). Part 2 shows **the services file by file** ([section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)). Part 3 is the gateway ([section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)) and the real failure experiments ([section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)). Part 4 is the correlation id ([section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)) and the saga ([section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)). Part 5 packages everything as containers ([section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)), says what was captured how ([section 10](08%20microservices%20in%20practice_5.md#10-how-the-output-in-this-doc-was-actually-captured)) and ends with interview questions ([section 11](08%20microservices%20in%20practice_5.md#11-interview-questions-and-practice-questions)).

**Common questions about this doc, and where each one is answered:**

- What does doc 08 add, and what does the devops folder look like now? → [section 1](#1-what-doc-08-adds-and-where-it-lives-the-folder-after-doc-08)
- How do you decide where to cut one application into services, and what did the Accounts API become? → [section 2](#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway)
- What does each service's code do, line by line, and why does each have its own database? → [section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)
- What does the gateway do, and why check the API key there and not in every service? → [section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)
- What does a caller see when a service is stopped, or frozen, with and without a timeout, a retry and a circuit breaker? → [section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)
- How do you follow one request through four services and four log files? → [section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)
- What happens when a transfer is half done and a service crashes? What is compensation? → [section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)
- How do the four services become four images and one Compose stack, and what happens when one container is paused, stopped or killed? → [section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)
- Which parts ran for real and which were stand-ins? → [section 10](08%20microservices%20in%20practice_5.md#10-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions? → [section 11](08%20microservices%20in%20practice_5.md#11-interview-questions-and-practice-questions)

---

## 1. What doc 08 adds, and where it lives: the folder after doc 08

### Simple version

Doc 08 adds **five doc files** (this one is split in five parts), **six diagrams**, **one practice file** with eight solved questions, and one new folder, `microservices/accounts-services/`, that holds the four services, the shared plumbing they use, two Dockerfiles, two Compose files and three small tools that start the services and run the failure experiments. Nothing from docs 01 to 07 changed.

### Real-life example

Doc 07 was a cooking class on how a restaurant kitchen should be organised, with a toy stove for each lesson. Doc 08 is the day the class **opens a real restaurant with the recipes they already know**: the same dishes as before (accounts, transfers, notifications), but now each station has its own cook, its own fridge and a name on the door, and a head waiter (the gateway) takes every order. The new folder is that restaurant: the four stations, the plumbing they share, and the lists of how to open and close it.

### Real-world use case

A team that moves one application from one program to several has to keep the old behaviour while changing the structure. The new folder is the "after" picture, and the practice file is the "how do I check it still works" list. In an interview, "I split an API into services and proved that a stopped service did not hang its callers" is a sentence you can say because the run is in [section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker).

### Technical deep dive

**1. The folder after doc 08.** New files are marked NEW. Docs 03 to 07 and their folders are shown as one line each; docs 10 to 29 are written by the same method and appear in the folder as they are finished.

```
devops/
  docs/
    devops roadmap.md                              (unchanged)
    01 .. 06   (docker, dockerfiles, networking, compose, security, microservices fundamentals)   (unchanged)
    08 microservices in practice_1.md              NEW  this part
    08 microservices in practice_2.md              NEW
    08 microservices in practice_3.md              NEW
    08 microservices in practice_4.md              NEW
    08 microservices in practice_5.md              NEW
  diagrams/
    doc08_split.png                                NEW
    doc08_transfer_hops.png                        NEW
    doc08_failure_waits.png                        NEW
    doc08_correlation.png                          NEW
    doc08_saga_states.png                          NEW
    doc08_compose_stack.png                        NEW
  practice/
    08 microservices in practice.sh                NEW  eight solved questions
  microservices/
    fundamentals/                                  (unchanged, doc 07)
    accounts-services/                             NEW  the Accounts API as four services
      gateway/main.py                              60 lines    the front door (section 4)
      accounts/main.py                             149 lines   balances, debit, credit, refund, freeze
      transfers/main.py                            207 lines   transfer records, the saga, recovery
      notifications/main.py                        72 lines    receives signed events, stores messages
      common/logs.py                               21 lines    the log line and the correlation id variable
      common/middleware.py                         31 lines    reads or makes the correlation id for each request
      common/signing.py                            27 lines    sign and verify an event (HMAC)
      common/resilient.py                          110 lines   timeout, retry with backoff and jitter, circuit breaker
      tools/localstack.py                          119 lines   starts the four services as processes on 20700 to 20703
      tools/failure_demo.py                        113 lines   the failure experiments (section 5)
      tools/saga_crash_demo.py                     43 lines    crash the transfers service mid-transfer, then recover (section 7)
      tools/make_offline_context.sh                10 lines    adds the wheels folder to a copy of the build context
      Dockerfile                                   22 lines    the real file (python:3.13-slim), not run here
      Dockerfile.offline                           21 lines    the file that was built here (pybase:2 and wheels)
      compose.yaml, compose.offline.yaml           62 and 11 lines   the four-container stack and the override that was run
      requirements.txt                             3 lines     fastapi, uvicorn, httpx (pinned)
```

**2. How the numbers in the section names match.** The names `section 4`, `section 5` and so on in the comments above are the section numbers of this doc: [section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) is section 4, [section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) is section 5, [section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) is section 6, [section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) is section 7 and [section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose) is section 8.

**3. One code base, two ways to run it.** The same four `main.py` files run as **plain processes** (`tools/localstack.py` starts them on ports 20700 to 20703, each with its own SQLite file in a temporary folder and its own log file) and as **containers** (Compose, [section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)). The processes are what the failure experiments use, because a process can be killed (`SIGKILL`) or frozen (`SIGSTOP`) with one signal and the experiment can read its log file directly. The containers are what a real deployment looks like. The proof that they are the same code is that the two runs print the same log lines ([section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) and [section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)).

**4. Where this doc connects.** Back: the image the monolith lives in is [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line); names inside a network are [doc 03](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name); the Compose habits (`depends_on` with health checks, named volumes, project names) are [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) and [its health checks](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem); the container hardening this doc does **not** apply is [doc 05](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user); every idea built here is explained in [doc 07](07%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) (boundaries), [resilience](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [data and sagas](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga), [the gateway](07%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door) and [observability](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id). Forward: the same four services run on Kubernetes with Services and DNS ([doc 14 section 6](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)) and Pods ([doc 12 section 2](12%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)), and the pipeline that would build and test four images is [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line).

### Connecting back

The simple version said doc 08 adds docs, diagrams, a practice file and a folder with four services and their tools. The tree lists every file with its size and the section that explains it, so each file can be found from the text and each section from the file. The restaurant of the example is the folder: stations (the three services), a front door (the gateway), plumbing (`common/`) and the opening and closing lists (the Dockerfiles, the Compose files and the tools).

---

## 2. Deciding the split: accounts, transfers and notifications behind a gateway

### Simple version

**Splitting** an application means deciding which parts become their own small programs. The rule from [doc 07](07%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database): **a service owns one kind of data and the rules about it**. The Accounts API did three jobs: it kept **balances** (accounts), it **moved money** between two accounts (transfers) and it **told the world** about it (notifications). That is three owners of three kinds of data, so three services; and one more program, the **gateway**, so that the outside world has exactly one address and one set of manners (a key to show, an id on every request).

### Real-life example

A bank branch has a vault clerk who knows every balance, a transfer desk that writes the transfer slips and phones the vault clerk, and a mail room that sends the customer letters. A customer talks to the **front desk** only. If the mail room is closed, transfers must still work (the letters go out later); if the vault clerk is away, no transfer can work at all, because nobody else may touch the balances. The split decides **who may touch what**, and which closed door stops which job.

### Real-world use case

Real teams split along **data ownership and failure tolerance**, not along technical layers. The question "if this part is down, what must still work?" decides most cuts: payment confirmations must not wait for the e-mail provider, so notifications are separate and **best effort**. The question "who may change this table?" decides the rest: only the accounts service changes a balance, so a bug in the transfers code cannot corrupt one.

### Technical deep dive

**1. What the monolith did.** The FastAPI Accounts API (`shared/accounts-ctx/app`) has routers for accounts, auth, transfers, webhooks and WebSocket. Its transfer (`routers/transfers.py`) loads both accounts, checks the balance, subtracts and adds, and does **one `db.commit()`**: both changes happen in one database transaction, so either both happen or neither. After the commit it schedules a signed webhook as a background task. Every other part reads and writes the same PostgreSQL database.

**2. The cut.** Three things in that router want to live apart:

| piece | what it owns | the rule it keeps | what happens if it is down |
|---|---|---|---|
| **accounts** | the balances: table `accounts`, and `movements` (one row per money movement) | a balance never goes below zero; a frozen account receives no money | nothing can move; reads of balances fail too |
| **transfers** | the transfer records: table `transfers`, with a state per transfer | a transfer has a state at every moment; the same idempotency key gives the same transfer | no new transfers; money already moved stays moved |
| **notifications** | the messages for people: table `notifications` | an event id is stored once; unsigned events are refused | transfers still complete; the message is lost unless someone sends it again |
| **gateway** | nothing (no database) | no key, no entry; every request gets a correlation id; one place for timeouts and the circuit breaker | nothing is reachable from outside |

**3. What the split breaks, and what replaces it.** In the monolith "subtract and add" was one database transaction. Now the transfers service can only **ask** the accounts service, with two HTTP calls (debit, then credit), and keeps its own record of the transfer in `transfers.db`. Between the two calls the system is **half done**, and the transfers service can crash, time out or be told "no" by the second call. The replacement for the lost transaction is the **saga** of [doc 07](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga): debit, then credit, and if the credit fails, **refund** the debit ([section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)). Every call in the saga is **idempotent** (the accounts service stores one `movements` row per transfer and kind and answers a repeat with "already done"), so a repeat after a timeout is safe ([section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)). One thing to be clear about: both balances live in the **same** `accounts.db`, so a real design could offer one "move money between accounts" call inside the accounts service and need no saga at all. The saga is used here because it is the technique for the cases where the two sides are **not** in one database (two banks, two ledgers, a payment provider), and because it is the part of microservices that interviewers ask about. [section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) says this again where it matters.

**4. What stayed out, and why this is not "the" right split.** The monolith also has JWT login, WebSocket balance updates and webhook subscriptions. The split keeps **one idea per topic** and leaves out the rest, labelled: the login becomes a single **API key** checked at the gateway ([section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)), the WebSocket and the subscriptions are not rebuilt. And to be plain about it: for a program of this size a monolith is the better engineering answer ([doc 07 said why](07%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)). The split exists here because **the costs and the fixes only show up when you build it**: a call that hangs, a half-finished transfer, a bug you can only find by following an id.

**5. Money is an integer.** The FastAPI series stores `balance` as a `Float` (`models.py`: `balance: Mapped[float]`). The services store **cents as integers** (`balance_cents integer`, JSON field `amount_cents`). Reason: a float cannot represent 0.10 exactly, and when two services add and subtract the same amounts in different orders, tiny errors become different totals. Integers add exactly. This is the usual rule for money and it is a deliberate change in the split, not a copy of the monolith.

**6. SQLite instead of PostgreSQL, and what it proves.** Each service opens its own SQLite file (`DB_PATH`). The point of this doc is **one database per service**, and a file per service shows it exactly as a database server per service would: nobody but the owner opens it. The real run lists the three files, the tables inside each, and who opens a database at all:

```
$ ls -l $DIR/*.db      (one sqlite file per service; the gateway has none)
20480 accounts.db
16384 notifications.db
16384 transfers.db
$ python3 -c "<for each file: list its tables and row counts>"
accounts.db: accounts (2 rows), movements (1 rows)
transfers.db: transfers (1 rows)
notifications.db: notifications (0 rows)
$ grep -c "sqlite3" gateway/main.py transfers/main.py accounts/main.py      (who opens a database at all)
gateway/main.py:0
transfers/main.py:3
accounts/main.py:3
notifications/main.py:4
$ grep -n "DB_PATH" */main.py
accounts/main.py:14:DB_PATH = os.environ.get("DB_PATH", "accounts.db")
notifications/main.py:13:DB_PATH = os.environ.get("DB_PATH", "notifications.db")
transfers/main.py:18:DB_PATH = os.environ.get("DB_PATH", "transfers.db")
```

**How to read this output:** the first command lists three files: `accounts.db`, `transfers.db` and `notifications.db`, and there is **no file for the gateway**. The Python lines open each file and list its tables: `accounts.db` has `accounts` and `movements`, `transfers.db` has `transfers`, and `notifications.db` has `notifications`. A table lives in exactly one file. The two `grep` commands check the code: the word `sqlite3` appears in the three services that own data and **zero times in `gateway/main.py`**, and `DB_PATH` is read from the environment in each. The row counts (2, 1, 1, 0) are from the short session of the capture: two accounts, one money movement (a debit made directly on the accounts service), one transfer record (refused for insufficient funds, so no event) and no notifications yet. In Compose each file sits on its own volume ([section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)); on Kubernetes the same file would sit on a volume claim ([doc 16 section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)) or be replaced by a real database server per service ([doc 16 section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)). A real project would use PostgreSQL here as in doc 04, which changes the connection code and nothing about the idea: see [the database of doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line).

![The Accounts API cut into a gateway and three services](../diagrams/doc08_split.png)

**How to read this diagram:** the blue box at the left is the client (curl, a browser or another program). Its only arrow goes into the amber **gateway**, the one door. From the gateway three black arrows go to the three services, one per kind of path (`/accounts...`, `/transfers...`, `/notifications...`). Each service has an arrow to its own purple database file on the right, and no other arrow reaches a database: that is the rule of one owner. The two green arrows are calls **between services**: transfers asks accounts to debit, credit or refund, and transfers sends a **signed event** to notifications. Nothing calls transfers except the gateway, and nothing calls the gateway except the outside. The two grey notes repeat the two rules the picture shows: only the gateway has a published port, and each database is private.

**7. How the three services find each other.** By **name and port from the environment**: `ACCOUNTS_URL`, `TRANSFERS_URL`, `NOTIFICATIONS_URL`, with defaults for process mode (`http://127.0.0.1:20701` and so on). Inside Compose the values are `http://accounts:8000` and so on, and the names resolve because all four containers are on one network ([doc 03](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name), [doc 07](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery)). That is factor III of [the twelve factors](07%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder): what changes between environments is configuration, not code. On Kubernetes the same names become Service names ([doc 14 section 3](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [doc 14 section 6](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)).

**8. The five rules this split follows, in the order the doc proves them.**

| rule | where it is proved |
|---|---|
| each service owns its data and others ask over HTTP | this section, and [section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) |
| one entrance, one place for the key and the id | [section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) |
| every call has a timeout, reads and keyed writes may be retried, a down service is not called | [section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) |
| every log line carries the id of the request | [section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) |
| a multi-service action is a list of steps with undo steps, each step safe to repeat | [section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) |

### Connecting back

The simple version said the split gives each kind of data one owner and adds a gateway as the only door. The table in point 2 is that, with the cost of being down; the run in point 6 is the proof that the data really is in separate files and that the gateway has no data. The bank branch of the example is the diagram: the front desk is the gateway, the vault clerk is accounts, the transfer desk is transfers and the mail room is notifications, and the mail room being closed while transfers still work is what the next sections build and test.
