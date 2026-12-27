# 04 — Docker Compose: the FastAPI app with PostgreSQL, part 2 of 6: the Accounts stack line by line

Part 1 ([part 1](04%20docker%20compose_1.md)) explained why Compose exists and what the parts of a `compose.yaml` are. This part reads the real file for the Accounts API and PostgreSQL line by line ([section 4](#4-the-accounts-api-with-postgresql-line-by-line)): the database, the one-shot job that creates the tables (the app does not create them), the API, the first start with real output, and real calls to the running app. Part 3 shows the problem every beginner meets with this kind of stack, the app starting before its database is ready, and fixes it ([section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)), then explains environment variables ([section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)).

Every output in this part was run for real on the engine of this workspace. The database is the stand-in `pgbase:1` (real file: `postgres:16`), the API is the real `accounts-api:1.0`.

**Common questions about this part, and where each one is answered:**

- What does every line of the Accounts `compose.yaml` mean? → [section 4](#4-the-accounts-api-with-postgresql-line-by-line)
- Who creates the database tables, and how is that script run? → [section 4](#4-the-accounts-api-with-postgresql-line-by-line)
- How does the API find the database, and what URL does it use? → [section 4](#4-the-accounts-api-with-postgresql-line-by-line)
- What does a first start look like, and in which order do the containers start? → [section 4](#4-the-accounts-api-with-postgresql-line-by-line)
- Does the same stack answer real requests (register, log in, create an account)? → [section 4](#4-the-accounts-api-with-postgresql-line-by-line)

---

## 4. The Accounts API with PostgreSQL, line by line

### Simple version

The Accounts stack is three small programs and two shared things. The **database** (`db`) stores the data and has a health check that says when it is really ready. The **init** job runs once: it creates the two tables the app needs, then exits. The **API** (`api`) is the web application; it waits for the database to be healthy and for the init job to finish, then starts. The shared things are one private **network** (so they can find each other by name) and one **volume** (so the database files survive).

### Real-life example

Opening a small shop in the morning. The fridge (database) must be switched on and cold before anything goes in. A helper puts the price labels on the shelves once (init) and then goes home. Only after both are done does the cashier (API) open the door. The shop's back room (network) is where staff talk, and the cellar (volume) keeps the stock overnight.

### Real-world use case

This is the layout of countless small services: one database, one schema job, one web app. Replace the Accounts API by another service and the file barely changes. The Kubernetes version ([doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) and the schema Job of [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)) has the same three parts under other names.

### Technical deep dive — proven for real

**1. The file.** This is `compose.yaml` as it was run. Line numbers are added by the doc, they are not in the file:

```
  1  # the Accounts API with PostgreSQL: three services, one network, one named volume.
  2  # run with a project name of your own choice:  docker compose -p d04-accounts up -d --wait
  3  name: accounts
  4
  5  services:
  6    db:
  7      # stand-in for the official postgres:16 image (docker hub was not reachable when this was written)
  8      image: pgbase:1
  9      # never try to pull: the image only exists on this machine
 10      pull_policy: never
 11      environment:
 12        POSTGRES_USER: accounts
 13        POSTGRES_DB: accounts
 14        # made-up password, comes from the .env file next to this file
 15        POSTGRES_PASSWORD: ${DB_PASSWORD:?set DB_PASSWORD in the .env file}
 16      volumes:
 17        - dbdata:/var/lib/postgresql/data
 18      healthcheck:
 19        # the stand-in has no pg_isready on its PATH, so the full path is used; with postgres:16 write: ["CMD-SHELL", "pg_isready -h 127.0.0.1 -U accounts -d accounts"]
 20        # -h 127.0.0.1 asks over the network, like the app will. without it the check asks through a local socket file, and during first start a short-lived setup server answers on that socket only
 21        test: ["CMD", "/usr/lib/postgresql/16/bin/pg_isready", "-h", "127.0.0.1", "-U", "accounts", "-d", "accounts"]
 22        interval: 2s
 23        timeout: 3s
 24        retries: 15
 25        start_period: 3s
 26      networks:
 27        - backend
 28
 29    init:
 30      # one-shot job: create the tables, then exit. it is not a long-running service
 31      image: accounts-api:1.0
 32      pull_policy: never
 33      command: ["python3", "init_db.py"]
 34      environment:
 35        DATABASE_URL: postgresql+asyncpg://accounts:${DB_PASSWORD}@db:5432/accounts
 36      volumes:
 37        # init_db.py is not inside the image, so it is mounted into the app folder, read only
 38        - ./init_db.py:/code/init_db.py:ro
 39      depends_on:
 40        db:
 41          condition: service_healthy
 42      restart: "no"
 43      networks:
 44        - backend
 45
 46    api:
 47      image: accounts-api:1.0
 48      pull_policy: never
 49      environment:
 50        DATABASE_URL: postgresql+asyncpg://accounts:${DB_PASSWORD}@db:5432/accounts
 51        SECRET_KEY: ${SECRET_KEY:?set SECRET_KEY in the .env file}
 52        ACCESS_TOKEN_EXPIRE_MINUTES: ${TOKEN_MINUTES:-30}
 53        VALID_API_KEY: ${VALID_API_KEY:?set VALID_API_KEY in the .env file}
 54      ports:
 55        # host side first. 127.0.0.1 keeps it private to this machine
 56        - "127.0.0.1:${API_PORT:-8000}:8000"
 57      depends_on:
 58        db:
 59          condition: service_healthy
 60        init:
 61          condition: service_completed_successfully
 62      restart: unless-stopped
 63      networks:
 64        - backend
 65
 66    # ---- services below belong to profiles: "docker compose up" ignores them ----
 67
 68    psql:
 69      # a database client for looking inside: docker compose --profile tools run --rm psql -c "select 1"
 70      image: pgbase:1
 71      pull_policy: never
 72      profiles: ["tools"]
 73      entrypoint: ["/usr/lib/postgresql/16/bin/psql"]
 74      environment:
 75        PGHOST: db
 76        PGUSER: accounts
 77        PGDATABASE: accounts
 78        PGPASSWORD: ${DB_PASSWORD:?set DB_PASSWORD in the .env file}
 79      depends_on:
 80        db:
 81          condition: service_healthy
 82      networks:
 83        - backend
 84
 85    testdb:
 86      # one-shot: make the separate database the tests use (the tests empty their tables, so they never touch "accounts")
 87      image: pgbase:1
 88      pull_policy: never
 89      profiles: ["test"]
 90      entrypoint: ["/bin/sh", "-c"]
 91      command:
 92        - >-
 93          echo "SELECT 'CREATE DATABASE fastapi_demo_test' WHERE NOT EXISTS
 94          (SELECT FROM pg_database WHERE datname = 'fastapi_demo_test') \\gexec"
 95          | /usr/lib/postgresql/16/bin/psql -h db -U accounts -d accounts
 96      environment:
 97        PGPASSWORD: ${DB_PASSWORD:?set DB_PASSWORD in the .env file}
 98      depends_on:
 99        db:
100          condition: service_healthy
101      restart: "no"
102      networks:
103        - backend
104
105    test:
106      # the pytest suite, run inside a container made from the "test" target of the Dockerfile
107      profiles: ["test"]
108      build:
109        context: .
110        dockerfile: ${DOCKERFILE:-Dockerfile}
111        target: test
112        additional_contexts:
113          app: ${APP_CTX:-./app-src}
114          tests: ${TESTS_CTX:-./tests-src}
115          testwheels: ${TESTWHEELS_CTX:-.}
116      image: ${TEST_IMAGE:-accounts-api-test:1}
117      pull_policy: never
118      environment:
119        # a different database name: the tests run TRUNCATE on their tables
120        DATABASE_URL: postgresql+asyncpg://accounts:${DB_PASSWORD}@db:5432/fastapi_demo_test
121        TESTING: "true"
122      depends_on:
123        db:
124          condition: service_healthy
125        testdb:
126          condition: service_completed_successfully
127      networks:
128        - backend
129
130  volumes:
131    dbdata:
132
133  networks:
134    backend:
```

**2. The `db` service (lines 6 to 27), line by line.**

- Line 3, `name: accounts`: the default project name. `-p d04-accounts` overrides it, as the `config` output of [section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml) showed.
- Lines 7 and 8, `image: pgbase:1`: the stand-in database image. **The real file writes `image: postgres:16`.** Both read `POSTGRES_USER`, `POSTGRES_PASSWORD` and `POSTGRES_DB`; `pgbase:1` is also used in [doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name).
- Lines 9 and 10, `pull_policy: never`: Compose normally pulls an image that is not on the machine; here the image exists only locally and Docker Hub is blocked, so pulling is switched off and a missing image becomes an immediate error instead of a failed download. A real file leaves this line out.
- Lines 11 to 15, `environment`: the three settings. The password is not written in the file: `${DB_PASSWORD:?set DB_PASSWORD in the .env file}` means "take the value of `DB_PASSWORD`; if it is missing or empty, stop with this message". [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) explains the syntax and shows the error.
- Lines 16 and 17, `volumes`: the named volume `dbdata` is mounted at `/var/lib/postgresql/data`, the folder where the database keeps its files ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)). Without it the data would be lost with the container ([doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)).
- Lines 18 to 25, `healthcheck`: the command Docker runs inside the container every 2 seconds to decide whether the database is **healthy** (`interval`), the time one run may take (`timeout`), how many failures in a row make it unhealthy (`retries`) and a period at the start where failures are not counted (`start_period`, the same options as the Dockerfile `HEALTHCHECK` of [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)). The command is `pg_isready`, PostgreSQL's own tool. Two details are explained in [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem): the full path (the stand-in has no `pg_isready` on its `PATH`; with `postgres:16` write `pg_isready ...` in the `CMD-SHELL` form shown in the comment) and `-h 127.0.0.1`.
- Lines 26 and 27, `networks: [backend]`: the service joins the project network.

**3. The `init` service (lines 29 to 44): the missing tables.** The Accounts API **does not create its own tables**; its tests create them with `Base.metadata.create_all`, and the app has no migrations (it has no Alembic). So with an empty database the first request fails with `relation "users" does not exist`, shown for real in [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem). The fix is a small job that runs once: `init_db.py`, written for this doc.

```
 1  """
 2  init_db.py: create the Accounts API tables in the database named by DATABASE_URL.
 3
 4  why this file exists:
 5    the app does not create its own tables, and it has no migrations (no alembic).
 6    the tests create them with Base.metadata.create_all, and this script does the same job
 7    for a real database in a container.
 8
 9  how to run it (inside a container made from accounts-api, the app code is in /code):
10    python3 init_db.py                 try once, fail if the database is not ready
11    python3 init_db.py --wait 30       keep trying for up to 30 seconds, then fail
12
13  it is safe to run again and again: create_all only creates tables that do not exist yet.
14  it reads DATABASE_URL from the environment, like the app does.
15  """
16  import argparse
17  import asyncio
18  import sys
19  import time
20
21  from sqlalchemy.ext.asyncio import create_async_engine
22
23  from app.config import settings
24  from app.models import Base
25
26
27  async def create_tables(url: str) -> list[str]:
28      engine = create_async_engine(url)
29      try:
30          async with engine.begin() as conn:
31              await conn.run_sync(Base.metadata.create_all)
32      finally:
33          await engine.dispose()
34      return sorted(Base.metadata.tables)
35
36
37  def main() -> int:
38      parser = argparse.ArgumentParser(description="create the Accounts API tables (idempotent)")
39      parser.add_argument("--wait", type=float, default=0, help="seconds to keep retrying while the database is not ready")
40      args = parser.parse_args()
41
42      deadline = time.monotonic() + args.wait
43      attempt = 0
44      while True:
45          attempt += 1
46          try:
47              tables = asyncio.run(create_tables(settings.database_url))
48              print(f"init_db: tables ready after {attempt} attempt(s): {', '.join(tables)}")
49              return 0
50          except (OSError, ConnectionError) as exc:
51              # the database is not accepting connections yet
52              if time.monotonic() >= deadline:
53                  print(f"init_db: database not reachable after {attempt} attempt(s): {exc!r}", file=sys.stderr)
54                  return 1
55              print(f"init_db: attempt {attempt} failed ({type(exc).__name__}), retrying in 1 second", flush=True)
56              time.sleep(1)
57
58
59  if __name__ == "__main__":
60      sys.exit(main())
```

**What each part does:**

- Lines 1 to 15, the docstring: says why the file exists and how to run it, in plain words. The script is not in the image `accounts-api:1.0`, so images that need it add it with one `COPY` line (docs 13 and 16 do), and this stack mounts it.
- Lines 23 and 24, `from app.config import settings` and `from app.models import Base`: the script uses the app's own settings (so `DATABASE_URL` is read the same way as in the app) and the app's table definitions. It must therefore run with the app code importable, in the app folder `/code`.
- Lines 27 to 34, `create_tables`: opens a connection with SQLAlchemy's async engine and calls `Base.metadata.create_all`, which creates every table that **does not exist yet** and leaves existing tables and rows alone. That is why the script is **idempotent**: running it twice is the same as running it once. `engine.dispose()` closes the connections.
- Lines 37 to 50, `main`, the retry loop: `--wait SECONDS` tells it to keep trying while the database is not accepting connections (an `OSError` or `ConnectionError`, the kinds raised for "connection refused" and "name not known"). The default is one try. The compose file does **not** use the retry option, on purpose: the health condition does the waiting ([section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)). The retry option is for places that have no health condition (doc 13's Kubernetes Job uses `--wait 60`).

The script was run three ways for real:

```
$ docker compose -p d04-naive -f compose.naive.yaml run --rm --no-deps init python3 init_db.py --wait 30 2>/dev/null
init_db: tables ready after 1 attempt(s): accounts, users
$ docker compose -p d04-naive -f compose.naive.yaml run --rm --no-deps init python3 init_db.py 2>/dev/null
init_db: tables ready after 1 attempt(s): accounts, users
$ docker run --rm --name d04-iw -e DATABASE_URL=postgresql+asyncpg://accounts:x@no-such-host:5432/accounts -v "$PWD/init_db.py:/code/init_db.py:ro" accounts-api:1.0 python3 init_db.py --wait 3; echo exit code $?
init_db: attempt 1 failed (gaierror), retrying in 1 second
init_db: attempt 2 failed (gaierror), retrying in 1 second
init_db: attempt 3 failed (gaierror), retrying in 1 second
init_db: database not reachable after 4 attempt(s): gaierror(-2, 'Name or service not known')
exit code 1
```

**How to read this output:** the first two commands run the script twice in a row against the same fresh database: both print `tables ready after 1 attempt(s): accounts, users` and neither fails, which proves it is **idempotent**. The third command points the script at a host name that does not exist (`no-such-host`) with `--wait 3`: it prints a retry line for attempts 1, 2 and 3 (each `gaierror`, Python's error for "name or service not known"), then gives up with `database not reachable after 4 attempt(s)` and **exit code 1**. The exit code matters: Compose reads it to decide whether the job succeeded.

**4. The `init` service, continued (lines 29 to 44).** Line 31 uses the same image as the API; line 33, `command: ["python3", "init_db.py"]`, replaces the image's default command ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)). Line 35 gives it the same `DATABASE_URL`. The bind mount on line 38 puts the script at `/code/init_db.py`, read-only (`:ro`), so `python3 init_db.py` finds it in the working directory. Lines 39 to 41 make it start only once the database is healthy. Line 42, `restart: "no"`, matters: a job that finishes must **not** be restarted (the quotes keep YAML from reading `no` as the word false).

**5. The `api` service (lines 46 to 64).**

- Lines 47 and 48: the real image `accounts-api:1.0`, never pulled.
- Lines 49 to 53, `environment`: `DATABASE_URL` is `postgresql+asyncpg://accounts:<password>@db:5432/accounts`. Read it from left to right: the driver (`postgresql+asyncpg`), the user `accounts`, the password from `.env`, then **`@db`**, the host. `db` is the service name, found by the project network's name lookup, the same mechanism as [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name); there is no IP address anywhere, so replacing the database container changes nothing for the API. Then port 5432 and the database name `accounts`. `SECRET_KEY` and `VALID_API_KEY` must be set (`:?`). `ACCESS_TOKEN_EXPIRE_MINUTES: ${TOKEN_MINUTES:-30}` means "use `TOKEN_MINUTES`, or 30 when it is not set" ([section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)).
- Lines 54 to 56, `ports`: `"127.0.0.1:${API_PORT:-8000}:8000"` publishes the container's 8000 on the host, but only on the loopback address `127.0.0.1`, so it is not reachable from other machines ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)). Only the API is published; the database is not, so nothing outside the project network can talk to it.
- Lines 57 to 61, `depends_on` with two conditions: wait for the database to be **healthy** and for the init job to **complete successfully**.
- Line 62, `restart: unless-stopped`: Docker restarts the container if it crashes, but not after you stopped it on purpose.

**6. The profile services (lines 66 to 128).** `psql`, `testdb` and `test` carry `profiles:` and are ignored by a plain `docker compose up`. They are explained in [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked) and [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container).

**7. The last lines.** Lines 130 to 134 **declare** the volume `dbdata` and the network `backend`, as in [section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml). Services reach each other by name because they share the network; the database has no `ports:` entry at all.

**8. The first start, for real.** One command starts everything and waits until the health checks pass:

```
$ time docker compose -p d04-accounts up -d --wait 2>&1 | grep -v Creating
 Volume d04-accounts_dbdata Created 
 Network d04-accounts_backend Created 
 Container d04-accounts-db-1 Created 
 Container d04-accounts-init-1 Created 
 Container d04-accounts-api-1 Created 
 Container d04-accounts-db-1 Starting 
 Container d04-accounts-db-1 Started 
 Container d04-accounts-db-1 Waiting 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-init-1 Starting 
 Container d04-accounts-init-1 Started 
 Container d04-accounts-init-1 Waiting 
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-api-1 Starting 
 Container d04-accounts-api-1 Started 
 Container d04-accounts-init-1 Waiting 
 Container d04-accounts-api-1 Waiting 
 Container d04-accounts-db-1 Waiting 
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-api-1 Healthy 

real	0m20.762s
user	0m0.132s
sys	0m0.071s
$ docker compose -p d04-accounts ps -a
NAME                  IMAGE              COMMAND                  SERVICE   CREATED          STATUS                     PORTS
d04-accounts-api-1    accounts-api:1.0   "python3 -m uvicorn …"   api       20 seconds ago   Up 6 seconds (healthy)     127.0.0.1:20400->8000/tcp
d04-accounts-db-1     pgbase:1           "python3 /docker-ent…"   db        20 seconds ago   Up 19 seconds (healthy)    5432/tcp
d04-accounts-init-1   accounts-api:1.0   "python3 init_db.py"     init      20 seconds ago   Exited (0) 6 seconds ago   
$ docker inspect d04-accounts-db-1 --format '{{range .State.Health.Log}}{{.Start.Format "15:04:05.000"}}  exit={{.ExitCode}}  {{printf "%q" .Output}}{{println}}{{end}}'
12:08:18.191  exit=0  "127.0.0.1:5432 - accepting connections\n"
12:08:20.552  exit=0  "127.0.0.1:5432 - accepting connections\n"
12:08:22.946  exit=0  "127.0.0.1:5432 - accepting connections\n"
12:08:25.242  exit=0  "127.0.0.1:5432 - accepting connections\n"
12:08:27.719  exit=0  "127.0.0.1:5432 - accepting connections\n"

$ docker inspect d04-accounts-db-1 d04-accounts-init-1 d04-accounts-api-1 --format '{{.Name}}  started {{.State.StartedAt}}  finished {{.State.FinishedAt}}'
/d04-accounts-db-1  started 2026-12-27T12:08:07.950685608Z  finished 0001-01-01T00:00:00Z
/d04-accounts-init-1  started 2026-12-27T12:08:16.225640104Z  finished 2026-12-27T12:08:21.665594271Z
/d04-accounts-api-1  started 2026-12-27T12:08:21.869412691Z  finished 0001-01-01T00:00:00Z
$ docker compose -p d04-accounts logs init
init-1  | init_db: tables ready after 1 attempt(s): accounts, users
```

**How to read this output:**

- `time docker compose -p d04-accounts up -d --wait`: `up` creates and starts; `-d` returns to the prompt instead of staying attached; `--wait` blocks until every service is running and healthy (and a job has exited), so the command only returns when the stack is usable. The `grep -v Creating` just trims the output. It took about 20 seconds on this busy machine (the real time was 20.762 s).
- `Volume ... Created`, `Network ... Created`, `Container ... Created`: Compose creates the volume, the network and the three containers first.
- `db Starting / Started / Waiting / Healthy`: the database starts and Compose waits for its health check. Only then does `init-1 Starting / Started / Exited` appear (the job ran and exited), and only then `api-1 Starting / Started`. The order is the order of `depends_on`.
- `docker compose ps -a`: the API is `Up 6 seconds (healthy)`, the database `Up 19 seconds (healthy)`, and the init job `Exited (0)`: exit code 0 means success. `-a` shows stopped containers too; without it the job would not be listed.
- `docker inspect ... .State.Health.Log`: the last five health checks of the database, with the time each started, the exit code and the output of `pg_isready` (`accepting connections`). They are 2 to 2.5 seconds apart: the interval of 2 seconds plus the time the check takes.
- `StartedAt` and `FinishedAt` of the three containers: the database started at 12:08:07, the init job at 12:08:16 and ended at 12:08:21, the API started at 12:08:21, a fraction of a second after the job ended. This is the order in numbers. (On this busy machine the database needed about 8 seconds before the first healthy check.)
- `docker compose logs init`: `init_db: tables ready after 1 attempt(s): accounts, users`.

**9. The stack in use.** Real calls to the running API (the host port is 20400; the commands register a user, log in, create two accounts, list them and try without a token):

```
$ curl -s -o /dev/null -w "GET /docs -> %{http_code}\n" http://127.0.0.1:20400/docs
GET /docs -> 200
$ curl -s -X POST http://127.0.0.1:20400/register -H "content-type: application/json" -d '{"username":"ani","password":"testpw-not-real"}'
{"id":1,"username":"ani"}
$ curl -s -X POST http://127.0.0.1:20400/token -d "username=ani&password=testpw-not-real"
{"access_token":"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJhbmkiLCJleHAiOjE3OTgzNzUxMTl9.rxJodINUpDVRU732Sb2g9MgOnhw5zGX1i9HgMcO7lkg","token_type":"bearer"}
$ curl -s -X POST http://127.0.0.1:20400/accounts -H "Authorization: Bearer $TOKEN" -H "content-type: application/json" -d '{"holder":"Asha Rao","balance":250}'
{"id":1,"holder":"Asha Rao","balance":250.0}
$ curl -s http://127.0.0.1:20400/accounts
[{"id":1,"holder":"Asha Rao","balance":250.0},{"id":2,"holder":"Ben Okoye","balance":80.5}]
$ curl -s -o /dev/null -w "create without a token -> %{http_code}\n" -X POST http://127.0.0.1:20400/accounts -H "content-type: application/json" -d '{"holder":"No Token","balance":1}'
create without a token -> 401
```

**How to read this output:**

- `GET /docs -> 200`: the interactive API documentation page answers.
- `POST /register` returns `{"id":1,"username":"ani"}`: a row was written into the `users` table, in the database container, over the network by the name `db`.
- `POST /token` returns a signed token (a JWT). It is a made-up user in a throwaway stack, signed with the made-up `SECRET_KEY`. The next call sends it as `Authorization: Bearer ...` and creates an account: `{"id":1,"holder":"Asha Rao","balance":250.0}`.
- `GET /accounts` lists both accounts. The last call, without a token, answers **401**: creating needs a logged-in user (the same behaviour as in the FastAPI series).

![The Accounts stack: services, network and volume](../diagrams/doc04_compose_overview.png)

**How to read this diagram:** on the left, `compose.yaml` (purple, the definition) lists the services, and `.env` (blue, an input) fills in the `${...}` names of the file. In the middle, `docker compose up -d --wait` (amber, the process) reads both and creates what is missing. On the right, the dashed box is the project `accounts`: three service boxes in start order, `db`, then `init`, then `api`; the volume `dbdata` hangs under `db` because it is mounted at the database's data folder; the host reaches only the API (the blue arrow at the top, `127.0.0.1:20400`). The grey note says the services find each other by their service names on the network `backend`.

**10. Database data inside the volume.** Looking inside the database from the host side is a normal part of development; [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked) shows the `psql` profile service, and this was the result of a plain query after the calls above:

```
$ docker compose -p d04-accounts exec db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -c '\dt' -c 'select * from accounts'
          List of relations
 Schema |   Name   | Type  |  Owner   
--------+----------+-------+----------
 public | accounts | table | accounts
 public | users    | table | accounts
(2 rows)

 id |  holder   | balance 
----+-----------+---------
  1 | Asha Rao  |     250
  2 | Ben Okoye |    80.5
(2 rows)
```

**How to read this output:** `exec` runs a command inside the running `db` container ([section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)). `\dt` is psql's "list tables" command: the two tables created by `init_db.py` exist, owned by the user `accounts`. The second result lists the two rows the API wrote.

### Connecting back

The simple version said the stack is a database with a health check, a job that creates the tables, and the API that waits for both, plus one network and one volume. The file shows each (lines 6 to 27, 29 to 44, 46 to 64, 130 to 134), the `config` and `up` runs show the order they start in, and the calls show a user, a token and two accounts passing through the whole chain and landing in the volume.
