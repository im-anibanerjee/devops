# 04 — Docker Compose: the FastAPI app with PostgreSQL, part 3 of 6: the first-start problem, and settings

Part 2 ([part 2](04%20docker%20compose_2.md)) read the finished stack. This part shows why it is written the way it is: first the broken version, where the app starts before its database is ready ([section 5](#5-depends_on-health-checks-and-the-first-start-problem)), measured for real and then fixed with a health check and `depends_on` conditions; then how settings reach the containers and which value wins when the same setting is given twice ([section 6](#6-environment-variables-env-files-and-which-value-wins)).

The first-start experiments were repeated several times because the result depends on timing; the counts are shown as they happened. The database is the stand-in `pgbase:1`.

**Common questions about this part, and where each one is answered:**

- Why does `depends_on: [db]` not wait for the database to be ready? → [section 5](#5-depends_on-health-checks-and-the-first-start-problem)
- What does the first-start failure look like for real, and how often does it happen? → [section 5](#5-depends_on-health-checks-and-the-first-start-problem)
- What are the three `depends_on` conditions? → [section 5](#5-depends_on-health-checks-and-the-first-start-problem)
- Why does the health check ask `-h 127.0.0.1`? → [section 5](#5-depends_on-health-checks-and-the-first-start-problem)
- What is the difference between `environment`, `env_file` and `.env`? → [section 6](#6-environment-variables-env-files-and-which-value-wins)
- Which value wins when the same variable is set in several places? → [section 6](#6-environment-variables-env-files-and-which-value-wins)
- Does a variable in `.env` reach the container? → [section 6](#6-environment-variables-env-files-and-which-value-wins)

---
## 5. depends_on, health checks and the first-start problem

### Simple version

`depends_on: [db]` only means "start the database container **first**". It does **not** mean "wait until the database is ready to answer". A database needs a few seconds after its container starts to prepare its files, so a program that connects immediately can be refused. A **health check** is a small test ("are you accepting connections?") that Docker repeats until the answer is yes, and `condition: service_healthy` tells Compose to wait for it.

### Real-life example

A restaurant door opens at 6 pm, but the kitchen finishes heating the ovens at 6:10. A waiter told only "come after the cook arrives" starts taking orders at 6:01 and the first customers wait or leave. A waiter told "start when the cook says the ovens are ready" starts at 6:10. The cook arriving is "the container started"; the ovens being hot is "the service is healthy".

### Real-world use case

This is the single most common Compose bug: it works on the second try, or only on the developer's fast laptop, and fails in the pipeline on a slow machine, because the database was not ready yet. Interviewers ask it directly: "does `depends_on` wait for the database?"

### Technical deep dive — proven for real

**1. The broken version, kept in the folder.** `compose.naive.yaml` has the same three services, but `depends_on` is the plain list form and the database has no health check:

```
 1  # DO NOT USE: this is the broken version used in doc 04 to show the first-start problem.
 2  # same services as compose.yaml, but depends_on is the plain list form and there is no health check.
 3  name: accounts-naive
 4
 5  services:
 6    db:
 7      image: pgbase:1
 8      pull_policy: never
 9      environment:
10        POSTGRES_USER: accounts
11        POSTGRES_DB: accounts
12        POSTGRES_PASSWORD: ${DB_PASSWORD:?set DB_PASSWORD in the .env file}
13      volumes:
14        - dbdata:/var/lib/postgresql/data
15
16    init:
17      image: accounts-api:1.0
18      pull_policy: never
19      # tries once, no waiting
20      command: ["python3", "init_db.py"]
21      environment:
22        DATABASE_URL: postgresql+asyncpg://accounts:${DB_PASSWORD}@db:5432/accounts
23      volumes:
24        - ./init_db.py:/code/init_db.py:ro
25      # plain list: only "start db first", not "wait until db is ready"
26      depends_on:
27        - db
28      restart: "no"
29
30    api:
31      image: accounts-api:1.0
32      pull_policy: never
33      environment:
34        DATABASE_URL: postgresql+asyncpg://accounts:${DB_PASSWORD}@db:5432/accounts
35        SECRET_KEY: ${SECRET_KEY:?set SECRET_KEY in the .env file}
36        VALID_API_KEY: ${VALID_API_KEY:?set VALID_API_KEY in the .env file}
37      ports:
38        - "127.0.0.1:${API_PORT:-8000}:8000"
39      depends_on:
40        - db
41        - init
42
43  volumes:
44    dbdata:
```

**What each part does:** compared with [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line), the differences are lines 26 and 27 and 39 to 41 (`depends_on` is a list of names, which means "start these first" and nothing more), the missing `healthcheck`, and the missing `networks` (Compose gives such a file its own default network, `d04-naive_default`, which also gives name lookup). The top says `DO NOT USE`.

**2. One first start, for real.**

```
$ docker compose -p d04-naive -f compose.naive.yaml up -d
 Network d04-naive_default Creating 
 Volume d04-naive_dbdata Creating 
 Volume d04-naive_dbdata Created 
 Network d04-naive_default Created 
 Container d04-naive-db-1 Creating 
 Container d04-naive-db-1 Created 
 Container d04-naive-init-1 Creating 
 Container d04-naive-init-1 Created 
 Container d04-naive-api-1 Creating 
 Container d04-naive-api-1 Created 
 Container d04-naive-db-1 Starting 
 Container d04-naive-db-1 Started 
 Container d04-naive-init-1 Starting 
 Container d04-naive-init-1 Started 
 Container d04-naive-api-1 Starting 
 Container d04-naive-api-1 Started 
$ docker compose -p d04-naive -f compose.naive.yaml ps -a
NAME               IMAGE              COMMAND                  SERVICE   CREATED         STATUS                              PORTS
d04-naive-api-1    accounts-api:1.0   "python3 -m uvicorn …"   api       2 seconds ago   Up 1 second (health: starting)      127.0.0.1:20400->8000/tcp
d04-naive-db-1     pgbase:1           "python3 /docker-ent…"   db        2 seconds ago   Up 1 second                         5432/tcp
d04-naive-init-1   accounts-api:1.0   "python3 init_db.py"     init      2 seconds ago   Exited (1) Less than a second ago   
$ docker compose -p d04-naive -f compose.naive.yaml logs init
init-1  | init_db: database not reachable after 1 attempt(s): ConnectionRefusedError(111, "Connect call failed ('172.18.0.2', 5432)")
$ docker compose -p d04-naive -f compose.naive.yaml ps -a
NAME               IMAGE              COMMAND                  SERVICE   CREATED          STATUS                      PORTS
d04-naive-api-1    accounts-api:1.0   "python3 -m uvicorn …"   api       14 seconds ago   Up 13 seconds (healthy)     127.0.0.1:20400->8000/tcp
d04-naive-db-1     pgbase:1           "python3 /docker-ent…"   db        14 seconds ago   Up 13 seconds               5432/tcp
d04-naive-init-1   accounts-api:1.0   "python3 init_db.py"     init      14 seconds ago   Exited (1) 11 seconds ago   
$ curl -s -o /dev/null -w 'GET /docs -> %{http_code}\n' http://127.0.0.1:20400/docs
GET /docs -> 200
$ curl -s -w '  (status %{http_code})\n' -X POST http://127.0.0.1:20400/register -H 'content-type: application/json' -d '{"username":"ani","password":"testpw-not-real"}'
Internal Server Error  (status 500)
$ docker compose -p d04-naive -f compose.naive.yaml logs api --tail 14
api-1  |   File "/usr/local/lib/python3.13/site-packages/sqlalchemy/dialects/postgresql/asyncpg.py", line 862, in _handle_exception
api-1  |     super()._handle_exception(error)
api-1  |     ~~~~~~~~~~~~~~~~~~~~~~~~~^^^^^^^
api-1  |   File "/usr/local/lib/python3.13/site-packages/sqlalchemy/connectors/asyncio.py", line 430, in _handle_exception
api-1  |     self._handle_exception_no_connection(self.dbapi, error)
api-1  |     ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~^^^^^^^^^^^^^^^^^^^
api-1  |   File "/usr/local/lib/python3.13/site-packages/sqlalchemy/dialects/postgresql/asyncpg.py", line 855, in _handle_exception_no_connection
api-1  |     raise translated_error from error
api-1  | sqlalchemy.exc.ProgrammingError: (sqlalchemy.dialects.postgresql.asyncpg.ProgrammingError) relation "users" does not exist
api-1  | [SQL: SELECT users.id, users.username, users.hashed_password 
api-1  | FROM users 
api-1  | WHERE users.username = $1::VARCHAR]
api-1  | [parameters: ('ani',)]
api-1  | (Background on this error at: https://sqlalche.me/e/21/f405)
```

**How to read this output:**

- `docker compose -p d04-naive -f compose.naive.yaml up -d`: all three containers start immediately, one after the other, within a fraction of a second. There is no `Waiting` and no `Healthy` line: nothing waited for anything.
- First `ps -a` (one second after): the API is `Up 1 second (health: starting)`, the database `Up 1 second`, and the init job already `Exited (1)`: it failed.
- `logs init`: `database not reachable after 1 attempt(s): ConnectionRefusedError(111, "Connect call failed ('172.18.0.2', 5432)")`. The job connected to the database's address, 172.18.0.2, and nothing was listening yet: the database container had started, but the server inside was still creating its files. That is the first-start problem.
- Second `ps -a` (twelve seconds later): the API container is `Up 13 seconds (healthy)` (its own health check on `/docs` passes) and the init job is still `Exited (1)`. **Plain `depends_on` did not stop the API from starting after a failed init job.**
- `GET /docs -> 200` but `POST /register` answers **`Internal Server Error (status 500)`**. The page that does not touch the database works; anything that does, fails. The last lines of the API log say why: `relation "users" does not exist`. The database is ready by now, but the tables were never created because the job that creates them failed.

This is a hard failure to spot: **the container is `healthy` and `/docs` works, while every real request fails**. A health check on `/docs` only proves the web server is up.

**3. It is a race, not a certainty.** The same first start was repeated eight times, each time from nothing (`down -v` first):

```
1  # run from the folder that holds compose.naive.yaml: eight first starts of the naive stack, each from nothing
2  for i in 1 2 3 4 5 6 7 8; do
3    docker compose -p d04-naive -f compose.naive.yaml down -v >/dev/null 2>&1
4    docker compose -p d04-naive -f compose.naive.yaml up -d >/dev/null 2>&1
5    sleep 5
6    echo "first start $i: init says -> $(docker compose -p d04-naive -f compose.naive.yaml ps -a --format '{{.Status}}' init)"
7  done
```

```
$ bash /tmp/d04-w/flaky.sh
first start 1: init says -> Exited (0) 2 seconds ago
first start 2: init says -> Exited (0) 4 seconds ago
first start 3: init says -> Exited (1) 3 seconds ago
first start 4: init says -> Exited (0) 1 second ago
first start 5: init says -> Exited (0) 1 second ago
first start 6: init says -> Up 6 seconds (health: starting)
first start 7: init says -> Exited (0) 1 second ago
first start 8: init says -> Up 7 seconds (health: starting)
```

**How to read this output:** each line is one first start, five seconds after `up`. Five times the init job was `Exited (0)`: the database happened to be ready in time. Once it was `Exited (1)` (the failure above). Twice it was still `Up ... (health: starting)`: the job was **still running** after five seconds, so it had been refused or delayed and was slow. I checked one of those later: it ended with exit code 0 within about fifteen seconds; I did not find out why it was slow (the machine is shared with other agents, so a CPU stall is possible, but that is a guess). So the result is **a lottery that depends on timing**: five good, one failure, two slow out of eight. That is the worst kind of bug: a stack that works most days and fails on a slow one. A second experiment polled the API every 0.7 seconds right after the start:

```
$ bash /tmp/d04-w/race.sh
 0.0s  GET /accounts -> 000   database: no response
 0.9s  GET /accounts -> 000   database: accepting connections
 1.8s  GET /accounts -> 500   database: accepting connections
 2.6s  GET /accounts -> 500   database: accepting connections
 3.4s  GET /accounts -> 500   database: accepting connections
 4.3s  GET /accounts -> 500   database: accepting connections
 5.1s  GET /accounts -> 500   database: accepting connections
 6.0s  GET /accounts -> 500   database: accepting connections
 6.9s  GET /accounts -> 500   database: accepting connections
 7.7s  GET /accounts -> 500   database: accepting connections
 8.6s  GET /accounts -> 500   database: accepting connections
 9.5s  GET /accounts -> 500   database: accepting connections
$ docker compose -p d04-naive -f compose.naive.yaml logs api 2>&1 | grep -E 'Error|error' | sort | uniq -c | sort -rn | cut -c1-200 | head
     20 api-1  |     super()._handle_exception(error)
     20 api-1  |     self._handle_exception_no_connection(self.dbapi, error)
     20 api-1  |     self._handle_exception(error)
     20 api-1  |     self._adapt_connection._handle_exception(error)
     20 api-1  |     raise translated_error from error
     10 api-1  | sqlalchemy.exc.ProgrammingError: (sqlalchemy.dialects.postgresql.asyncpg.ProgrammingError) relation "accounts" does not exist
     10 api-1  | sqlalchemy.dialects.postgresql.asyncpg.AsyncAdapt_asyncpg_dbapi.ProgrammingError: relation "accounts" does not exist
     10 api-1  | asyncpg.exceptions.UndefinedTableError: relation "accounts" does not exist
     10 api-1  | (Background on this error at: https://sqlalche.me/e/21/f405)
     10 api-1  |   File "/usr/local/lib/python3.13/site-packages/starlette/middleware/errors.py", line 186, in __call__
```

**How to read this output:** each line is the time since `up`, the status of `GET /accounts`, and what `pg_isready` says. `000` is curl's code for "could not connect": the API was not listening yet. From 1.8 seconds on, every call is `500` even though the database says `accepting connections`: the tables do not exist. The summary at the bottom counts the error lines in the API log: ten requests, each one ending in `UndefinedTableError: relation "accounts" does not exist`.

One more detail: the app itself **connects lazily**: it opens a database connection only when a request needs one. So this app does not crash at start when the database is down; it starts and then fails on each request. A different app that connects at start (to run migrations or open a pool) would crash instead, and a `restart:` policy would then restart it in a loop until the database answers. That works, but noisily; the health condition is the clean fix.

![The first-start problem](../diagrams/doc04_first_start.png)

**How to read this diagram:** two time lines, left to right. In the **top** half (plain `depends_on`, red), the database box (amber, setting up its files) is still running when `init` (red) connects: refused, exit 1. The API (green) starts anyway, answers `/docs` with 200, and then every request fails with 500 (relation does not exist). The dotted line marks the moment the database finally becomes ready: too late for the job. In the **bottom** half (green), the database box says its health check fails during setup; `init` and `api` are grey and **waiting** until the box turns `healthy`; only then does `init` run, then the API start, and every request is 200. The note at the bottom is the lesson: plain `depends_on` orders **starts**, a health condition orders **readiness**.

**4. The fix: a health check and conditions.** In [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) the database has the `healthcheck` of lines 18 to 25, and `init` and `api` have `condition: service_healthy` and `condition: service_completed_successfully`. There are three conditions:

| condition | waits until | used for |
|---|---|---|
| `service_started` | the container has started (the default, and the only thing the plain list form means) | nothing that needs the other service to be ready |
| `service_healthy` | the other service's health check reports healthy | `init` and `api` wait for `db` |
| `service_completed_successfully` | the other service has **exited with code 0** | `api` waits for the one-shot `init` job |

![The start order of the stack](../diagrams/doc04_depends_chain.png)

**How to read this diagram:** three boxes in start order. `db` (green) starts first and has the health check `pg_isready`. The arrow to `init` (amber) is labelled `service_healthy`: the job starts only after `db` is healthy. The arrow from `init` to `api` is labelled `service_completed_successfully`: the API starts only after the job has exited with 0. The green line along the bottom from `db` to `api` is the API's second condition, `db: service_healthy`. If the job had failed (exit 1), the API would never start and `up --wait` would report the failure, instead of the silent half-working stack above.

With the fix, the first-start capture of [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) shows `Waiting`, `Healthy` and `Exited` lines in that order, and the stack came up in this order every time I started it from an empty volume (about six first starts during this doc with the fixed file, none failed; that is evidence, not a proof that no race is left).

**5. The health check detail: `-h 127.0.0.1`.** Without `-h`, `pg_isready` asks PostgreSQL through a **local socket file** inside the container. The database image first starts a short-lived **setup server** to create the requested database, and that server listens **on the socket only**, not on the network. So the socket can say "ready" a moment before the network port is open, and the API reaches the database over the network. This was measured: a loop asked both ways every few hundred milliseconds on a first start.

```
 1  docker run -d --name d04-hc-db -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1 >/dev/null
 2  s=$(date +%s.%N); last=""
 3  for i in $(seq 1 120); do
 4    t=$(echo "$(date +%s.%N) - $s" | bc)
 5    a=$(docker exec d04-hc-db /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts 2>&1 | sed 's/.*- //')
 6    b=$(docker exec d04-hc-db /usr/lib/postgresql/16/bin/pg_isready -h 127.0.0.1 -U accounts -d accounts 2>&1 | sed 's/.*- //')
 7    cur="socket: $a | network: $b"
 8    if [ "$cur" != "$last" ]; then printf "%5.1fs  %s\n" $t "$cur"; last="$cur"; fi
 9    if [ "$a" = "accepting connections" ] && [ "$b" = "accepting connections" ]; then n=$((n+1)); [ "${n:-0}" -ge 3 ] && break; fi
10  done
11  docker rm -f d04-hc-db >/dev/null
```

```
$ bash hc.sh
  0.0s  socket: no response | network: no response
  0.9s  socket: accepting connections | network: no response
  1.1s  socket: accepting connections | network: accepting connections
```

**How to read this output:** the script starts a database container and, in a loop, runs `pg_isready` twice (once through the socket, once with `-h 127.0.0.1`, which uses the network), printing a line only when the pair of answers changes (the `n` counter makes it stop after the pair has been good three times). At 0.0 s neither answers. At 0.9 s **the socket says `accepting connections` while the network says `no response`**. At 1.1 s both agree. The window is only about 0.2 seconds here, but it is real, and a check that asks the socket could report healthy in that window. That is why the compose file asks over the network: it tests the same path the API will use. The same detail applies to the real `postgres:16` image, which starts a similar temporary server on first start (I could not run that image here; this is the behaviour of the stand-in and a documented property of the official image's startup, not something I measured on `postgres:16`).

**6. `depends_on` does not repair a database that goes away later.** The conditions apply at **start**. If the database stops while the API runs, Compose does nothing. The app then fails requests until the database is back (this app reconnects on each request), and a production setup adds restart policies ([section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)) and, in Kubernetes, readiness probes ([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).

### Connecting back

The simple version said plain `depends_on` only starts the database first and does not wait for it to be ready. The runs show it: the job is refused (`ConnectionRefusedError`), the API starts anyway and is `healthy` while every call returns 500, and over eight first starts the result is a lottery. The health check and the two conditions turn the lottery into a fixed order (`Waiting`, `Healthy`, `Exited`, `Started`), and the socket measurement shows why the check asks over the network.

---

## 6. Environment variables, env files and which value wins

### Simple version

Settings such as the database password or the port should not be written inside the image or the code; they are given to the container when it starts, as **environment variables** (named values the program can read). Compose has several ways to supply them, and they can overlap, so there is an order of strength: the value given closest to the moment of the run wins. A file named **`.env`** next to the compose file has a different job from the others: it only fills in the `${...}` blanks **inside** the compose file, and is not given to the containers.

### Real-life example

A form with blanks. The blanks in the printed form (`${DB_PASSWORD}`) are filled in by the clerk from a notebook kept at the desk (`.env`), but if the customer brings a note of their own (a variable typed in the shell), the note wins. The notebook never leaves the desk: what the container sees is the filled-in form, not the notebook.

### Real-world use case

The same compose file runs on a laptop (password `testpw-not-real`), in the pipeline (a value injected by Jenkins, [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)) and on a server (the real password, from a protected file), because the file contains only the names. `.env.example` is committed with made-up values; the real `.env` is kept out of git by `.gitignore`.

### Technical deep dive — proven for real

**1. Two different jobs, two different places.**

| what | what it does | example in the Accounts file |
|---|---|---|
| `${NAME}` in `compose.yaml` | **substitution**: Compose replaces it before it does anything else, using the shell, `.env` or `--env-file` | `${DB_PASSWORD}`, `${API_PORT:-8000}` |
| `environment:` | sets variables **inside the container** | lines 11 to 15, 34 to 35, 49 to 53 |
| `env_file:` | reads variables for the container from files | not in the Accounts file; shown in the demo below |
| `.env` (project file) | feeds the **substitution** only | `DB_PASSWORD=testpw-not-real` |

The syntax of substitution: `${NAME}` is the value or an empty string (with a warning); `${NAME:-default}` uses `default` when the variable is unset or empty; `${NAME:?message}` stops with the message when it is unset or empty; and `$$` writes a literal dollar sign (it is used in [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets)).

**2. The template.** `.env.example` is committed; copy it to `.env`:

```
 1  # copy to .env and change the values. every value below is made up.
 2  # compose reads .env by itself, to fill the ${...} names in compose.yaml. it is not copied into containers.
 3  DB_PASSWORD=testpw-not-real
 4  SECRET_KEY=another-test-value-not-real
 5  VALID_API_KEY=made-up-api-key
 6  TOKEN_MINUTES=30
 7  API_PORT=8000
 8  # development override only
 9  DB_PORT=5432
10  APP_SRC=./app-src
11
12  # folders for the "test" profile (named build contexts, see the Dockerfile header)
13  APP_CTX=./app-src
14  TESTS_CTX=./tests-src
15  # Dockerfile (the real one, needs internet). the offline copy is only for a machine without internet
16  DOCKERFILE=Dockerfile
17  TEST_IMAGE=accounts-api-test:1
18  # only for compose.secrets.yaml (host port of its api)
19  API_PORT_SECRETS=8001
```

**What each line does:** the first lines are the made-up values the compose file needs (`DB_PASSWORD`, `SECRET_KEY`, `VALID_API_KEY`) and the optional ones (`TOKEN_MINUTES`, `API_PORT`, `DB_PORT`). The block at the end names the folders for the `test` profile and the Dockerfile ([section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)). On a machine with internet `DOCKERFILE=Dockerfile`; here the run used `Dockerfile.offline`. `.gitignore` lists `.env`, so the real file is never committed.

**3. What happens when a required value is missing.** The compose file uses `:?` for three values and a plain `${DB_PASSWORD}` for the database URL. With an empty settings file:

```
$ docker compose -p d04-accounts --env-file /tmp/d04-w/empty.env config
time="2026-12-27T12:09:58Z" level=warning msg="The \"DB_PASSWORD\" variable is not set. Defaulting to a blank string."
time="2026-12-27T12:09:58Z" level=warning msg="The \"DB_PASSWORD\" variable is not set. Defaulting to a blank string."
error while interpolating services.api.environment.SECRET_KEY: required variable SECRET_KEY is missing a value: set SECRET_KEY in the .env file
error while interpolating services.api.environment.VALID_API_KEY: required variable VALID_API_KEY is missing a value: set VALID_API_KEY in the .env file
error while interpolating services.db.environment.POSTGRES_PASSWORD: required variable DB_PASSWORD is missing a value: set DB_PASSWORD in the .env file
$ DB_PASSWORD=x SECRET_KEY=y docker compose -p d04-accounts --env-file /tmp/d04-w/empty.env config 2>&1 | head -3
error while interpolating services.api.environment.VALID_API_KEY: required variable VALID_API_KEY is missing a value: set VALID_API_KEY in the .env file
```

**How to read this output:** the first command points Compose at an **empty** settings file (`--env-file /tmp/.../empty.env`, which replaces `.env`). Two warning lines come first: for the plain `${DB_PASSWORD}` inside `DATABASE_URL`, Compose warns `The "DB_PASSWORD" variable is not set. Defaulting to a blank string.` and **continues**: a blank password would only fail later, at connection time. Then three `error while interpolating` lines stop the command: each names the setting (`services.api.environment.SECRET_KEY`, and so on) and prints the message written after the `:?` in the file. Giving two of the three (`DB_PASSWORD=x SECRET_KEY=y` in the second command) shows the third error alone. So `:?` is the safer form for anything that must be set; the plain form was left in the two `DATABASE_URL` lines to show the difference.

**4. Which value wins: a demo stack that prints its environment.** `examples/env-demo/` has one service that runs `env` and filters a few names. These are the files:

```
 1  # a tiny stack that only prints its environment: it shows which setting wins
 2  name: envdemo
 3  services:
 4    show:
 5      image: pybase:2
 6      pull_policy: never
 7      command: ["sh", "-c", "env | grep -E '^(COLOR|SIZE|ONLY_|MODE|GREETING|DOTENV)'"]
 8      env_file:
 9        - app.env
10        - extra.env
11      environment:
12        COLOR: red-from-environment
13        MODE: ${MODE:-dev-default}
14        GREETING:
```

```
1  # env_file number 1 (made-up values)
2  COLOR=blue-from-app.env
3  SIZE=small-from-app.env
4  ONLY_IN_APP_ENV=yes
```

```
1  # env_file number 2: later files win over earlier ones
2  SIZE=large-from-extra.env
```

```
1  # the project .env: read by compose for ${...} in compose.yaml, NOT copied into containers
2  MODE=from-dotenv-file
3  DOTENV_ONLY_VAR=this-stays-out-of-the-container
```

**What each part does:** the service lists two `env_file` files (`app.env` first, then `extra.env`) and an `environment` block. `COLOR` is set in `app.env` and again in `environment`. `SIZE` is set in both env files. `MODE` is filled in by substitution: `${MODE:-dev-default}`. `GREETING:` has no value at all, which means "take it from the shell that runs `docker compose`, if it is set there". The `.env` file sets `MODE`, and also `DOTENV_ONLY_VAR`, a name used nowhere in the compose file.

```
$ docker compose -p d04-env run --rm show 2>/dev/null
MODE=from-dotenv-file
SIZE=large-from-extra.env
COLOR=red-from-environment
ONLY_IN_APP_ENV=yes
$ docker compose -p d04-env config --format json | python3 -c "import sys,json; d=json.load(sys.stdin); print(json.dumps(d['services']['show']['environment'], indent=1))"
{
 "COLOR": "red-from-environment",
 "GREETING": null,
 "MODE": "from-dotenv-file",
 "ONLY_IN_APP_ENV": "yes",
 "SIZE": "large-from-extra.env"
}
$ MODE=from-the-shell docker compose -p d04-env run --rm show 2>/dev/null | grep MODE
MODE=from-the-shell
$ docker compose -p d04-env --env-file other.env run --rm show 2>/dev/null | grep MODE
MODE=from-other-env-file
$ GREETING=hello-from-my-shell docker compose -p d04-env run --rm show 2>/dev/null | grep GREETING
GREETING=hello-from-my-shell
$ docker compose -p d04-env run --rm -e COLOR=purple-from-run-flag show 2>/dev/null | grep COLOR
COLOR=purple-from-run-flag
$ mv .env .env.off; docker compose -p d04-env run --rm show 2>/dev/null | grep MODE; mv .env.off .env
MODE=dev-default
```

**How to read this output, line by line:**

- First command (plain run): `COLOR=red-from-environment`: **`environment:` beats `env_file:`** (`app.env` said blue). `SIZE=large-from-extra.env`: with two env files, **the later file wins**. `ONLY_IN_APP_ENV=yes`: a variable that only one file sets just passes through. `MODE=from-dotenv-file`: the `.env` file filled in the `${MODE:-...}` blank, so the default `dev-default` was not used. **`DOTENV_ONLY_VAR` is not in the output at all**: the `.env` file is not copied into the container; it only feeds substitution. `GREETING` is also missing: it was not set in the shell, so nothing was passed.
- `docker compose config --format json` prints the same result as Compose computed it (`GREETING: null` is the unset pass-through).
- `MODE=from-the-shell docker compose ...`: `MODE=from-the-shell`. **A variable in the shell beats the `.env` file.**
- `--env-file other.env`: `MODE=from-other-env-file`. Naming a file with `--env-file` **replaces** the project `.env` rather than adding to it (a separate check, `docker compose --env-file other.env config --environment`, no longer listed `DOTENV_ONLY_VAR`, while the plain command did).
- `GREETING=hello-from-my-shell docker compose ...`: the empty `GREETING:` line now passes `GREETING=hello-from-my-shell` through.
- `docker compose run --rm -e COLOR=purple-from-run-flag show`: `COLOR=purple-from-run-flag`. **`-e` on the command line beats `environment:`.**
- Last command: `.env` moved away for the run: `MODE=dev-default`. The default after `:-` applied. The file was moved back afterwards.

![Which value wins](../diagrams/doc04_env_precedence.png)

**How to read this diagram:** two columns, each a ladder from weakest at the top to strongest at the bottom. **Left, substitution** (`${NAME}` inside the compose file): the default after `:-` loses to the `.env` file, which loses to a variable in your shell. A `--env-file` takes the place of `.env` (purple, same level). **Right, the environment inside the container:** `ENV` lines baked into the image are the weakest (see [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)), then `env_file` (later files over earlier ones), then `environment:` in the compose file, and the strongest is `docker compose run -e`. The arrows say "stronger".

**5. What a variable in `environment` is not.** It is not secret. The values are visible to anyone who can run `docker inspect` or `docker compose config`, and to the whole process tree inside the container. [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) shows exactly what leaks and what the alternative changes.

### Connecting back

The simple version said settings reach containers as environment variables, that there is an order of strength, and that `.env` only fills blanks in the compose file. The demo proves each rule: `environment` over `env_file`, later file over earlier file, shell over `.env`, `-e` over everything, `.env` values absent from the container, and the default after `:-` used only when nothing else is set.
