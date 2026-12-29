# 04 — Docker Compose: the FastAPI app with PostgreSQL, part 4 of 6: secrets, profiles, and the tests

Part 3 ([part 3](04%20docker%20compose_3.md)) fixed the start order and explained how settings reach containers. This part covers three things a real stack needs next: what an environment variable leaks, and how a compose **secret** differs ([section 7](#7-secrets-what-docker-inspect-leaks-and-compose-secrets)); **profiles**, services that only start when asked ([section 8](#8-profiles-services-that-only-start-when-asked)); and running the existing pytest suite inside a container, against its own database ([section 9](#9-running-the-test-suite-inside-a-container)). Part 5 adds development and production layers.

Everything here was run for real on the engine of this workspace, with the stand-ins `pgbase:1` (for `postgres:16`) and `pybase:2` (for `python:3.13-slim`, in the one Dockerfile that was built). The `Dockerfile` with the real base lines was not run.

**Common questions about this part, and where each one is answered:**

- What does `docker inspect` show of a password given as an environment variable? → [section 7](#7-secrets-what-docker-inspect-leaks-and-compose-secrets)
- What is a compose secret, where does it appear in the container, and does it hide anything? → [section 7](#7-secrets-what-docker-inspect-leaks-and-compose-secrets)
- What is a profile, and how do I start a profile service? → [section 8](#8-profiles-services-that-only-start-when-asked)
- How do I run the pytest suite in a container, and why a separate database? → [section 9](#9-running-the-test-suite-inside-a-container)
- What happens if the tests run against the real database? → [section 9](#9-running-the-test-suite-inside-a-container)

---

## 7. Secrets: what docker inspect leaks, and compose secrets

### Simple version

A password in an environment variable is easy to use and easy to **see**: anyone who may run `docker inspect` on the container, or `docker compose config` on the file, reads it in plain text. A compose **secret** hands the container the password as a **file** at `/run/secrets/<name>` instead. The password is no longer part of the container's description, only of one file on the host and one mount.

### Real-life example

Writing a door code on the front of the envelope (an environment variable: everyone who sees the envelope sees the code), against putting the code on a slip inside a locked drawer that only the people who need it can open (a secret file). The slip is not invisible to the person who opens the drawer, but the code is not printed on the outside.

### Real-world use case

Teams keep the database password in a protected file or a secret store, not in the compose file and not in a variable listing. The same idea in Kubernetes is the Secret object mounted as a file ([doc 16 section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)), and the Docker side of it, including what not to do with `ENV` and `ARG`, is in [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do).

### Technical deep dive — proven for real

**1. What the plain-environment stack leaks.** The main stack of [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line), started normally, was inspected:

```
$ docker inspect d04-accounts-db-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep PASSWORD
POSTGRES_PASSWORD=testpw-not-real
$ docker inspect d04-accounts-api-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -E 'DATABASE_URL|SECRET_KEY'
DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@db:5432/accounts
SECRET_KEY=another-test-value-not-real
$ docker compose -p d04-accounts config | grep -n -E 'PASSWORD|DATABASE_URL'
17:      DATABASE_URL: postgresql+asyncpg://accounts:testpw-not-real@db:5432/accounts
45:      POSTGRES_PASSWORD: testpw-not-real
82:      DATABASE_URL: postgresql+asyncpg://accounts:testpw-not-real@db:5432/accounts
```

**How to read this output:** `docker inspect ... .Config.Env` prints the environment of the container as Docker stored it. The database container's list contains `POSTGRES_PASSWORD=testpw-not-real`; the API's contains the whole `DATABASE_URL` with the password inside and the `SECRET_KEY`. Anyone who can talk to the Docker engine (a member of the `docker` group, a monitoring tool, a pasted `docker inspect` in a bug report) can read them. The last command, `docker compose config | grep ...`, shows that the resolved compose file prints the values too, so **never paste a `config` output into a chat or a ticket**.

**2. The same stack with a compose secret.** `compose.secrets.yaml` is a complete alternative file; it is run on its own:

```
 1  # the same stack, but the database password travels as a compose "secret" (a file mounted at /run/secrets/db_password)
 2  # and not as an environment variable. a full file, run on its own:
 3  #   docker compose -f compose.secrets.yaml up -d --wait
 4  # real postgres:16 reads POSTGRES_PASSWORD_FILE itself. the stand-in pgbase:1 and the Accounts API read only plain
 5  # environment variables, so a one-line "sh -c" reads the file and exports the variable just for that process.
 6  name: accounts-secrets
 7
 8  services:
 9    db:
10      image: pgbase:1
11      pull_policy: never
12      environment:
13        POSTGRES_USER: accounts
14        POSTGRES_DB: accounts
15      # real postgres:16: set POSTGRES_PASSWORD_FILE: /run/secrets/db_password and delete this entrypoint
16      entrypoint: ["sh", "-c", "POSTGRES_PASSWORD=$$(cat /run/secrets/db_password) exec python3 /docker-entrypoint.py postgres"]
17      secrets:
18        - db_password
19      volumes:
20        - dbdata:/var/lib/postgresql/data
21      healthcheck:
22        test: ["CMD", "/usr/lib/postgresql/16/bin/pg_isready", "-h", "127.0.0.1", "-U", "accounts", "-d", "accounts"]
23        interval: 2s
24        timeout: 3s
25        retries: 15
26        start_period: 3s
27      networks:
28        - backend
29
30    init:
31      image: accounts-api:1.0
32      pull_policy: never
33      # $$ stops compose from reading the dollar sign: the shell inside the container expands it
34      command: ["sh", "-c", "DATABASE_URL=postgresql+asyncpg://accounts:$$(cat /run/secrets/db_password)@db:5432/accounts exec python3 init_db.py"]
35      secrets:
36        - db_password
37      volumes:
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
49      command: ["sh", "-c", "export DATABASE_URL=postgresql+asyncpg://accounts:$$(cat /run/secrets/db_password)@db:5432/accounts; exec python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000"]
50      environment:
51        SECRET_KEY: ${SECRET_KEY:?set SECRET_KEY in the .env file}
52        VALID_API_KEY: ${VALID_API_KEY:?set VALID_API_KEY in the .env file}
53      secrets:
54        - db_password
55      ports:
56        - "127.0.0.1:${API_PORT_SECRETS:-8000}:8000"
57      depends_on:
58        db:
59          condition: service_healthy
60        init:
61          condition: service_completed_successfully
62      networks:
63        - backend
64
65  secrets:
66    db_password:
67      # a file on the host, kept out of git (see .gitignore). made-up content in secrets/db_password.txt.example
68      file: ./secrets/db_password.txt
69
70  volumes:
71    dbdata:
72
73  networks:
74    backend:
```

**What each part does:**

- Lines 65 to 68, the top-level `secrets:` key: declares one secret, `db_password`, taken from a **file on the host**, `./secrets/db_password.txt`. `.gitignore` excludes `secrets/*.txt`; only `secrets/db_password.txt.example` (made-up content) is committed. (A secret can also come from an environment variable on the host, `environment:`, instead of a file; not run here.)
- Lines 17 and 18 (and the same `secrets:` list on `init`, lines 35 and 36, and `api`, lines 53 and 54): a service must **list** the secret to receive it. Compose then mounts the file read-only at `/run/secrets/db_password`.
- Line 16, `entrypoint: ["sh", "-c", "POSTGRES_PASSWORD=$$(cat /run/secrets/db_password) exec python3 /docker-entrypoint.py postgres"]`: the **bridge**. The stand-in database image, like the Accounts API, reads only plain environment variables. So a one-line shell reads the file, sets the variable **for that one process only**, and starts the database (`exec` makes the database the main process). **The real `postgres:16` image reads `POSTGRES_PASSWORD_FILE` itself**, so with the real image the line is replaced by one setting, `POSTGRES_PASSWORD_FILE: /run/secrets/db_password`, and the shell is not needed.
- The doubled dollar signs, `$$(cat ...)`: Compose treats `$` as the start of a substitution ([section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)); `$$` writes a literal `$`, so the container's shell, not Compose, runs `cat`. That it worked at all (see below) proves the escape.
- Line 34 for `init` and line 49 for `api`: the same trick, building `DATABASE_URL` from the file inside the container.
- The service and project names differ (`name: accounts-secrets`, port 20402 in this run) so that it can run beside the main stack; it started cleanly with `up -d --wait`.

```
$ docker compose -p d04-secrets -f compose.secrets.yaml up -d --wait 2>&1 | tail -3
 Container d04-secrets-init-1 Exited 
 Container d04-secrets-db-1 Healthy 
 Container d04-secrets-api-1 Healthy 
$ curl -s -X POST http://127.0.0.1:20402/register -H 'content-type: application/json' -d '{"username":"ani","password":"testpw-not-real"}'
{"id":1,"username":"ani"}
$ docker inspect d04-secrets-db-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -i -E 'PASSWORD|POSTGRES' 
POSTGRES_DB=accounts
POSTGRES_USER=accounts
PATH=/usr/lib/postgresql/16/bin:/usr/local/bin:/usr/bin
PGDATA=/var/lib/postgresql/data
$ docker inspect d04-secrets-db-1 --format '{{json .HostConfig.Binds}}'
["d04-secrets_dbdata:/var/lib/postgresql/data:rw"]
$ docker exec d04-secrets-db-1 ls -l /run/secrets
total 4
-rw-r--r-- 1 root root 16 Dec 27 12:21 db_password
$ docker exec d04-secrets-db-1 cat /run/secrets/db_password
testpw-not-real
$ docker inspect d04-secrets-api-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -i -E 'PASSWORD|DATABASE_URL'
$ docker inspect d04-secrets-db-1 --format '{{range .Mounts}}{{.Type}} {{.Source}} -> {{.Destination}}{{println}}{{end}}'
bind /home/claude/work/series/out/devops/docker/compose/accounts/secrets/db_password.txt -> /run/secrets/db_password
volume /var/lib/docker/volumes/d04-secrets_dbdata/_data -> /var/lib/postgresql/data
```

**How to read this output:**

- The registration returned `{"id":1,"username":"ani"}`: the API connected to the database with a password it read from the file. The secret works.
- `docker inspect ... .Config.Env | grep -i -E 'PASSWORD|POSTGRES'`: only `POSTGRES_DB` and `POSTGRES_USER` (and a `PATH` that happens to contain the word `postgresql`) match: **no `POSTGRES_PASSWORD`**. The same for the API: the last command, a search for `PASSWORD` or `DATABASE_URL` in its environment, prints nothing. `docker inspect` no longer shows the password.
- `Binds` lists only the data volume: the secret file is a **mount**, shown in the next command. `Mounts` shows `bind <host path>/secrets/db_password.txt -> /run/secrets/db_password`.
- `ls -l /run/secrets` and `cat /run/secrets/db_password`: inside the container the file exists, owned by root, readable by everyone in the container (the mode comes from the host file, `-rw-r--r--` here, so keep the host file's permissions tight), and `cat` prints `testpw-not-real`. **A secret is not encrypted and not hidden from the program or from root in the container**; it is only kept out of the container's description, the compose file and the environment listing.

**3. What this does and does not give.**

| | environment variable | compose secret (file) |
|---|---|---|
| visible in `docker inspect` | yes | no (only a mount) |
| visible in `docker compose config` output | yes | the file path, not the value |
| readable by a process in the container | yes | yes (a file, `cat`) |
| inherited by child processes | yes (by default) | no (a file is read on demand) |
| can end up in a crash report or `env` dump | yes | only if the program logs the file |
| works with programs that read only variables | yes | needs a small bridge, as above |

One more caveat from this experiment: with the stand-in image, the bridge exports `POSTGRES_PASSWORD` into the database process's own environment (the stand-in's entry script reads it from there), so inside **that process** the variable exists. I did not read it back (the attempt to read `/proc/1/environ` ended in `Permission denied`), so this is from reading the script, not from a measurement. It is a limit of the stand-in. The `*_FILE` convention of the real image avoids it, and doc 05's entry script turns `NAME_FILE` variables into plain variables for the Accounts API in the same way ([doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)).

**4. Secrets and git.** The real rule is the one in the `.gitignore`: nothing real goes into the repository. The made-up `.example` files are committed; the real file is created on the server (or injected by the pipeline, [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)) with permissions that only the deploy user can read.

### Connecting back

The simple version said an environment variable can be read by anyone who inspects the container, while a secret is a file mounted into it. The runs show both: the plain stack prints the password in `docker inspect` and in `config`; the secret stack prints no password there, shows a mount, and still works, and `cat` inside the container proves the file is readable by the program that needs it. The table says plainly what it does not hide.

---

## 8. Profiles: services that only start when asked

### Simple version

Some services are not meant to run every time: a database client for looking around, a job that runs the tests. Marking such a service with a **profile** keeps it **switched off** until you ask for it by name, so `docker compose up` starts only the stack and you add the extras when you want them.

### Real-life example

A restaurant has a main menu and a "private events" menu. The kitchen cooks from the main menu every day; the events menu is used only when someone books. The same kitchen, the same card, but some lines are active only on request.

### Real-world use case

Developers keep a debugging tool (a database admin page, a mail catcher), a test runner or a one-time import job in the same compose file as the app, as profile services. The same file serves the daily start, the test pipeline and the debugging session.

### Technical deep dive — proven for real

**1. How the Accounts file uses profiles.** The services `psql` (profile `tools`), `testdb` and `test` (profile `test`) have a `profiles:` list in [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) (lines 72, 89 and 107). A service **without** `profiles` always starts; one with it starts only when one of its profiles is active.

**2. Run for real.**

```
$ docker compose -p d04-accounts config --services
db
init
api
$ docker compose -p d04-accounts --profile tools --profile test config --services
db
init
api
psql
testdb
test
$ docker compose -p d04-accounts ps -a --format 'table {{.Service}}\t{{.Status}}'
SERVICE   STATUS
api       Up 13 seconds (healthy)
db        Up 18 seconds (healthy)
init      Exited (0) 13 seconds ago
$ docker compose -p d04-accounts --profile tools run --rm psql -c 'select count(*) as users from users'  2>/dev/null
 users 
-------
     0
(1 row)
$ COMPOSE_PROFILES=tools docker compose -p d04-accounts config --services | tr '\n' ' '
db init psql api 
```

**How to read this output:**

- `docker compose config --services` lists `db`, `init`, `api`: **three**. The profile services are not part of the default project.
- `--profile tools --profile test config --services` adds `psql`, `testdb` and `test`: six. `--profile NAME` is given before the command and can be repeated.
- `ps -a` on the running stack shows only `api`, `db` and `init` (`init` exited with 0): `up` did not create the profile services.
- `docker compose --profile tools run --rm psql -c 'select count(*) as users from users'`: starts the client container (the `psql` service overrides the image's entry point with the `psql` program, so `-c ...` goes straight to it), connects to `db` by name with the password from `.env` (`PGPASSWORD`), prints `users | 0` and exits; `--rm` removes the container. The stack had just been started with an empty database, so the count is 0.
- `COMPOSE_PROFILES=tools docker compose config --services`: the environment variable `COMPOSE_PROFILES` does the same as `--profile`, which is handy in a pipeline. The output includes `psql`.

**3. A profile does not mean "never started".** A service named on the command line is started even if its profile is not active: `docker compose run --rm psql ...` and `docker compose up psql` activate it. The profile only affects what a plain `up` does. And a service **without** a profile cannot depend on one that has a profile (it would have nothing to wait for); the file avoids that, `test` depends on `testdb`, both in the `test` profile.

### Connecting back

The simple version said a profile switches a service off until it is asked for. The run proves it: three services by default, six with the profiles, a plain `up` creating three, and a client started on request that connected to the database by name.

---

## 9. Running the test suite inside a container

### Simple version

The Accounts API has a test suite (24 tests, the files in `shared/accounts-tests`). Instead of installing Python, the packages and a database on your laptop to run it, you run it **inside a container made for tests**: the same code and the same packages as the app image, plus the test tool `pytest`, talking to a **separate test database** in the stack. One command runs it and the exit code says pass or fail.

### Real-life example

A driving school's practice car has a second set of pedals on the instructor's side and a "L" plate. It is the same car as the real one, with a few extras, and mistakes made in it do not hurt anybody. The test container is the practice car, and the test database is the empty practice road.

### Real-world use case

The same tests run on the developer's laptop and in the Jenkins pipeline ([doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)), with the same command, so "it passes on my machine" and "it passes in CI" mean the same thing. A pipeline step is just `docker compose --profile test run --rm test` and a check of the exit code.

### Technical deep dive — proven for real

**1. Why a separate database.** The tests start every test with `TRUNCATE accounts, users RESTART IDENTITY CASCADE` (`conftest.py` in `shared/accounts-tests`): that **deletes every row** of both tables. And they create the tables themselves (`Base.metadata.create_all`). So they must never point at a database that holds real data. By default they use a database named `fastapi_demo_test`; the compose file sets it explicitly and a one-shot service creates it.

**2. The test image: a Dockerfile with a `test` target.** The real Dockerfile (python base, internet) and the one that ran here (stand-in base, wheels) have the same shape: stages `builder`, `runtime` and `test`. This is the one that was built:

```
 1  # the Dockerfile that was really built in the session that wrote doc 04 (no internet, no docker hub)
 2  # differences from Dockerfile: the base is the stand-in pybase:2, and packages come from folders of
 3  # pre-downloaded wheel files instead of from pypi. named contexts come from compose.yaml:
 4  #   app = shared/accounts-ctx, tests = shared/accounts-tests, testwheels = shared/accounts-tests-wheels
 5
 6  FROM pybase:2 AS builder
 7  WORKDIR /build
 8  COPY --from=app requirements.txt .
 9  COPY --from=app wheels /wheels
10  # real line: RUN pip install --no-cache-dir --prefix=/install -r requirements.txt
11  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt
12
13  FROM pybase:2 AS runtime
14  ENV PYTHONUNBUFFERED=1 \
15      PYTHONDONTWRITEBYTECODE=1
16  WORKDIR /code
17  COPY --from=builder /install /usr/local/lib/python3.13/site-packages
18  COPY --from=app app ./app
19  EXPOSE 8000
20  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
21    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
22  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
23
24  FROM runtime AS test
25  COPY test-requirements.txt .
26  COPY --from=app wheels/pip-26.3.1-py3-none-any.whl /wheels/pip-26.3.1-py3-none-any.whl
27  COPY --from=testwheels . /testwheels
28  # real line: RUN pip install --no-cache-dir -r test-requirements.txt
29  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /testwheels --target /usr/local/lib/python3.13/site-packages -r test-requirements.txt
30  COPY --from=tests . ./tests
31  CMD ["python3", "-m", "pytest", "tests", "-v", "-p", "no:cacheprovider"]
```

**What each part does:**

- Lines 6 to 11, stage `builder`: installs the app's packages into `/install` from the wheel files (pre-downloaded; pip has no internet inside the build). The comment shows the real line, `pip install --no-cache-dir --prefix=/install -r requirements.txt`.
- Lines 13 to 22, stage `runtime`: the production image: packages, the app code, the same port, health check and `CMD` as `accounts-api:1.0` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)). It has **no pytest**, so the production image stays small and has no test tool.
- Lines 24 to 30, stage `test`: starts `FROM runtime` and adds only the test things: the pytest requirement (`test-requirements.txt` holds `pytest==9.1.1`), the pre-downloaded wheels for pytest and its four dependencies (`pip download` was run on the host, because pip has no internet inside the build), and the `tests/` folder. The `CMD` is `python3 -m pytest tests -v`. `python3 -m` puts the current folder on Python's path, so the `app` package is found.
- `COPY --from=app ...` and `COPY --from=tests ...`: **named build contexts**. The Dockerfile sits in the compose folder (the build context), while the app code and the tests live elsewhere; the compose file passes them in with `additional_contexts` (lines 112 to 115 of [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)), so the same Dockerfile works wherever the code is. `docker build --target test` (or `target: test` in compose) stops at the `test` stage and ignores nothing before it.
- The multi-stage idea itself is [doc 02 section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image); here it is used for **two images from one file**.

**3. Building it.** The build was run with `--no-cache` so that every step really ran (the shared build cache would otherwise have answered from another agent's identical steps):

```
$ docker compose -p d04-accounts --profile test build --no-cache --progress=plain   (step lines only, 28 seconds in all)
[builder 1/5] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e   -> 0.0s
[runtime 2/4] WORKDIR /code
[builder 2/5] WORKDIR /build
[builder 3/5] COPY --from=app requirements.txt .   -> 0.0s
[builder 4/5] COPY --from=app wheels /wheels   -> 0.1s
[builder 5/5] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install ...   -> 6.6s
[runtime 3/4] COPY --from=builder /install /usr/local/lib/python3.13/site-packages   -> 0.2s
[runtime 4/4] COPY --from=app app ./app   -> 0.0s
[test 1/5] COPY test-requirements.txt .   -> 0.0s
[test 2/5] COPY --from=app wheels/pip-26.3.1-py3-none-any.whl /wheels/pip-26.3.1-py3-none-any.whl   -> 0.0s
[test 3/5] COPY --from=testwheels . /testwheels   -> 0.0s
[test 4/5] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install ...   -> 9.0s
[test 5/5] COPY --from=tests . ./tests   -> 0.1s
 Image d04-accounts-api-test:1 Built
```

**How to read this output:** each line is one step of the three stages, `[builder 1/5]` and so on, with its time. The big step is `[builder 5/5] RUN ... pip install` (6.6 s: it installs the app's packages from the local wheels), and the second large one is `[test 4/5] RUN ... pip install` (9.0 s: pytest and its dependencies). All the `COPY` steps are instant. The image is named `d04-accounts-api-test:1` by the `image:` line of the `test` service (the name comes from `TEST_IMAGE` in `.env`; a real file would say `accounts-api-test:1`); the whole build took 28 seconds.

**4. Running it.**

```
$ docker compose -p d04-accounts --profile test run --rm test
 Container d04-accounts-db-1 Running 
 Container d04-accounts-testdb-1 Creating 
 Container d04-accounts-testdb-1 Created 
 Container d04-accounts-db-1 Waiting 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-testdb-1 Starting 
 Container d04-accounts-testdb-1 Started 
 Container d04-accounts-db-1 Waiting 
 Container d04-accounts-testdb-1 Waiting 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-testdb-1 Exited 
 Container d04-accounts-test-run-2de0e20b01c3 Creating 
 Container d04-accounts-test-run-2de0e20b01c3 Created 
Cannot read termcap database;
using dumb terminal settings.
============================= test session starts ==============================
platform linux -- Python 3.13.18, pytest-9.1.1, pluggy-1.7.0 -- /usr/local/bin/python3
rootdir: /code
plugins: anyio-4.16.0
collecting ... collected 24 items

tests/test_accounts.py::test_create_account PASSED                       [  4%]
tests/test_accounts.py::test_list_accounts_starts_empty PASSED           [  8%]
tests/test_accounts.py::test_create_account_requires_login PASSED        [ 12%]
tests/test_accounts.py::test_get_missing_account_is_404 PASSED           [ 16%]
tests/test_accounts_in_memory.py::test_create_and_list_accounts_with_fake_repository PASSED [ 20%]
tests/test_auth.py::test_register_then_login_returns_a_token PASSED      [ 25%]
tests/test_auth.py::test_register_rejects_a_taken_username PASSED        [ 29%]
tests/test_auth.py::test_login_with_wrong_password_is_401 PASSED         [ 33%]
tests/test_transfers.py::test_transfer_moves_money PASSED                [ 37%]
tests/test_transfers.py::test_transfer_rejects_insufficient_funds PASSED [ 41%]
tests/test_webhooks.py::test_sign_matches_an_independent_hmac PASSED     [ 45%]
tests/test_webhooks.py::test_verify_rejects_a_changed_body_and_a_wrong_secret PASSED [ 50%]
tests/test_webhooks.py::test_payment_event_credits_the_account PASSED    [ 54%]
tests/test_webhooks.py::test_wrong_signature_is_401_and_changes_nothing PASSED [ 58%]
tests/test_webhooks.py::test_old_timestamp_is_401 PASSED                 [ 62%]
tests/test_webhooks.py::test_missing_headers_are_401 PASSED              [ 66%]
tests/test_webhooks.py::test_same_event_twice_credits_once PASSED        [ 70%]
tests/test_webhooks.py::test_a_failed_event_can_be_retried PASSED        [ 75%]
tests/test_webhooks.py::test_unknown_event_type_is_ignored_with_200 PASSED [ 79%]
tests/test_webhooks.py::test_signed_but_malformed_body_is_422 PASSED     [ 83%]
tests/test_webhooks.py::test_transfer_sends_a_signed_event_and_retries_until_it_works PASSED [ 87%]
tests/test_webhooks.py::test_gives_up_after_the_last_attempt PASSED      [ 91%]
tests/test_webhooks.py::test_subscriptions_need_the_api_key PASSED       [ 95%]
tests/test_webhooks.py::test_many_different_events_at_once_are_all_counted PASSED [100%]

=============================== warnings summary ===============================
../usr/local/lib/python3.13/site-packages/fastapi/testclient.py:1
  /usr/local/lib/python3.13/site-packages/fastapi/testclient.py:1: StarletteDeprecationWarning: Using `httpx` with `starlette.testclient` is deprecated; install `httpx2` instead.
    from starlette.testclient import TestClient as TestClient  # noqa

-- Docs: https://docs.pytest.org/en/stable/how-to/capture-warnings.html
======================== 24 passed, 1 warning in 26.82s ========================
```

**How to read this output:** `docker compose --profile test run --rm test` starts the services the test needs: `db` is `Running` already; the one-shot `testdb` is created, started after the database is `Healthy`, and `Exited` (it created `fastapi_demo_test`); then the `test` container starts. pytest prints its header (`platform linux -- Python 3.13.18, pytest-9.1.1 ... rootdir: /code`), then one line per test (`tests/test_accounts.py::test_create_account PASSED [ 4%]`), then the summary `24 passed, 1 warning in 26.82s`. The warning is a deprecation notice from the library about `httpx` in Starlette's test client (not from the app). The exit code of `docker compose run` is the exit code of pytest: 0 here, so a pipeline can simply check it.

![Running the tests inside the stack](../diagrams/doc04_test_flow.png)

**How to read this diagram:** the command (amber, top left) builds from the Dockerfile (purple, below it) and starts two services of the `test` profile. `testdb` (amber) is a one-shot job that creates the database `fastapi_demo_test`. `test` (green) connects to that database. On the right, the dashed box is the one PostgreSQL server of the `db` container, which holds **two databases**: the real `accounts` (red: real data, `TRUNCATE` would delete it) and `fastapi_demo_test` (green: emptied by every test, safe to lose). The green arrow goes to the test database; the note says never to point the tests at the red one. The note under `test` says the exit code of the container is the exit code of pytest.

**5. The proof that the separate database matters.** First, a user and an account were created through the API in the real database. Then the tests ran as designed, then again with `DATABASE_URL` overridden to the **real** database:

```
$ docker compose -p d04-accounts exec db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -At -c "select 'account: ' || holder || ' ' || balance from accounts union all select 'user: ' || username from users"
account: Asha Rao 250
user: ani
$ docker compose -p d04-accounts --profile test run --rm test 2>&1 | tail -1
======================== 24 passed, 1 warning in 20.00s ========================
$ docker compose -p d04-accounts exec db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -At -c "select datname from pg_database where datname not like 'template%' order by 1"
accounts
fastapi_demo_test
postgres
$ docker compose -p d04-accounts exec db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -At -c "select 'account: ' || holder || ' ' || balance from accounts union all select 'user: ' || username from users"
account: Asha Rao 250
user: ani
# now the same tests, with DATABASE_URL pointed at the real database accounts
$ docker compose -p d04-accounts --profile test run --rm -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@db:5432/accounts test 2>&1 | tail -1
======================== 24 passed, 1 warning in 35.30s ========================
$ docker compose -p d04-accounts exec db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -At -c "select 'account: ' || holder || ' ' || balance from accounts union all select 'user: ' || username from users"
account: Asha 20
user: fixtureuser
```

**How to read this output:** the first query lists the databases of the server: `accounts` (the real one), `fastapi_demo_test` and the default `postgres`. The next query shows the real data: `account: Asha Rao 250` and `user: ani`. After the test run **as designed** (`24 passed`), the same query shows the same two rows: the tests emptied `fastapi_demo_test`, not `accounts`. Then, with `-e DATABASE_URL=...@db:5432/accounts`, the tests also pass (`24 passed`; passing says nothing about safety), but the query afterwards shows **`account: Asha 20` and `user: fixtureuser`**: the real rows are gone, replaced by whatever the **last test** left behind. This is a real result of this run, on throwaway data. **Tests that truncate tables must always point at their own database.**

**6. What was not run.** The real `Dockerfile` (with `FROM python:3.13-slim` and a plain `pip install`) was not built here, because the base image cannot be pulled. It has the same structure and the same `COPY --from` lines; only the base and the two `pip` lines differ (see the comments in `Dockerfile.offline`). The same suite also passes in doc 24's pipeline stage ([doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).

### Connecting back

The simple version said the tests run in a container made for tests, against a separate database, with one command whose exit code says pass or fail. The runs show it: a `test` image built from a `test` target in 28 seconds, 24 tests passing with exit code 0, and the proof of why the database is separate: the same tests pointed at the real database replaced its rows.
