# 24 — A Jenkins pipeline for the FastAPI app, part 2 of 7: lint and the tests against a database

Part 1 ([part 1](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md)) gave the plan, the stand-ins and the first two stages (`Checkout` and `Install`). This part covers the two stages that **check the code**: `Lint`, which reads the code without running it, and `Test`, which runs the 24 tests of the Accounts API against a real PostgreSQL started in a container for this one build ([section 5](#5-lint-and-the-tests-against-a-postgresql-service-container)). Both ran for real, with the commands of the real Jenkinsfile. The only stand-ins are the ones of [section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner): the runner that executes the Jenkinsfile's `sh` lines, and the image `pgbase:1` that stands in for `postgres:16`.

**Common questions about this part, and where each one is answered:**

- What does `ruff check` catch, and why did builds 41 and 42 fail in it? → [section 5](#5-lint-and-the-tests-against-a-postgresql-service-container)
- Where did the pinned test tools come from on a machine with no package server? → [section 5](#5-lint-and-the-tests-against-a-postgresql-service-container)
- How do you give a pipeline a real database for its tests, and remove it afterwards? → [section 5](#5-lint-and-the-tests-against-a-postgresql-service-container)
- How does the pipeline wait until the database is really ready? → [section 5](#5-lint-and-the-tests-against-a-postgresql-service-container)
- Why did build 43 fail with `No module named 'app'`, and what fixed it? → [section 5](#5-lint-and-the-tests-against-a-postgresql-service-container)

---

## 5. Lint, and the tests against a PostgreSQL service container

### Simple version

`Lint` reads the code without running it and complains about things that look wrong or old-fashioned, like a spell-checker for code. It takes a fraction of a second, so it goes first. `Test` then runs the 24 tests of the app. Those tests need a **real PostgreSQL**, so the stage starts a database in a container just for this build, waits until it answers, runs the tests against it, and always removes it afterwards.

### Real-life example

Before a restaurant opens, the manager first reads the menu for typos (lint: costs nothing, catches silly mistakes) and only then runs a full practice dinner with a real oven (test: needs the real equipment). The oven is borrowed for the evening and returned afterwards, whatever happened at the dinner.

### Real-world use case

A developer renames a function and forgets one call. Lint says so in under a second, with the file and line. Another developer changes a database query and the tests, which talk to a real PostgreSQL, fail with an error a mock database would never produce (a column type, a constraint). Both problems are found before an image exists.

### Technical deep dive — proven for real

**1. The tool, its pins and the settings.** The linter is **ruff** (a fast Python linter written in Rust). The three pipeline packages are pinned in `requirements-dev.txt`, next to the app's own `requirements.txt`:

```
1  pytest==9.2.0
2  pytest-asyncio==1.5.0
3  ruff==0.17.8
```

**What each line does:** line 1 is the test runner, line 2 is its plugin for `async` tests (the app is asynchronous), line 3 is ruff. The `==` pins an exact version, the same habit as [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests): a new ruff release can add rules, and a pipeline that turns red because a tool updated itself is a pipeline nobody trusts.

The ruff settings are in `pyproject.toml`:

```
1  [tool.ruff]
2  line-length = 120
3  target-version = "py313"
4
5  [tool.ruff.lint.flake8-bugbear]
6  # fastapi's Depends() and Header() in a default value are the framework idiom, not a bug
7  extend-immutable-calls = ["fastapi.Depends", "fastapi.Header", "fastapi.Query", "fastapi.Body"]
```

**What each line does:** line 1 starts the section for ruff. Line 2 allows lines up to 120 characters (the default is 88). Line 3 says which Python the code targets, `py313`, which is why ruff may suggest newer syntax. Line 5 starts the settings of one rule family, `flake8-bugbear`. Line 6 is a comment (explained below). Line 7 lists functions that are **allowed in a default value**: `Depends`, `Header`, `Query` and `Body` are how FastAPI declares what a parameter is, so ruff must not call them a bug.

**2. Where the pins came from (a real finding about this machine).** The shared folder `shared/accounts-tests-wheels` holds pytest 9.1.1 and three helper packages, but not `ruff` and not `pytest-asyncio`, so it could not satisfy the pins above. PyPI is reachable here through `pip` (package managers are allowed, other hosts are not), so the seven wheels were downloaded once into a folder, and `Install` reads that folder:

```
$ pip download -r requirements-dev.txt -d /tmp/d16-devwheels --only-binary=:all:
Collecting pytest==9.2.0 (from -r requirements-dev.txt (line 1))
Collecting pytest-asyncio==1.5.0 (from -r requirements-dev.txt (line 2))
Collecting ruff==0.17.8 (from -r requirements-dev.txt (line 3))
Collecting iniconfig>=2 (from pytest==9.2.0->-r requirements-dev.txt (line 1))
Collecting packaging>=24 (from pytest==9.2.0->-r requirements-dev.txt (line 1))
Collecting pluggy<2,>=1.6 (from pytest==9.2.0->-r requirements-dev.txt (line 1))
Collecting pygments>=2.15 (from pytest==9.2.0->-r requirements-dev.txt (line 1))
Downloading pytest-9.2.0-py3-none-any.whl (411 kB)
Downloading pytest_asyncio-1.5.0-py3-none-any.whl (17 kB)
Downloading ruff-0.17.8-py3-none-manylinux2014_x86_64.manylinux_2_17_x86_64.whl (10.7 MB)
Downloading pluggy-1.7.0-py3-none-any.whl (27 kB)
Downloading iniconfig-2.3.1-py3-none-any.whl (7.6 kB)
Downloading packaging-26.4-py3-none-any.whl (140 kB)
Downloading pygments-2.21.1-py3-none-any.whl (1.3 MB)
Saved /tmp/d16-devwheels/pytest-9.2.0-py3-none-any.whl
Saved /tmp/d16-devwheels/pytest_asyncio-1.5.0-py3-none-any.whl
Saved /tmp/d16-devwheels/ruff-0.17.8-py3-none-manylinux2014_x86_64.manylinux_2_17_x86_64.whl
Saved /tmp/d16-devwheels/pluggy-1.7.0-py3-none-any.whl
Saved /tmp/d16-devwheels/iniconfig-2.3.1-py3-none-any.whl
Saved /tmp/d16-devwheels/packaging-26.4-py3-none-any.whl
Saved /tmp/d16-devwheels/pygments-2.21.1-py3-none-any.whl
Successfully downloaded pytest pytest-asyncio ruff pluggy iniconfig packaging pygments

$ ls /tmp/d16-devwheels
iniconfig-2.3.1-py3-none-any.whl
packaging-26.4-py3-none-any.whl
pluggy-1.7.0-py3-none-any.whl
pygments-2.21.1-py3-none-any.whl
pytest-9.2.0-py3-none-any.whl
pytest_asyncio-1.5.0-py3-none-any.whl
ruff-0.17.8-py3-none-manylinux2014_x86_64.manylinux_2_17_x86_64.whl
```

**How to read this output:** `Collecting` lines are pip resolving the three pins and the four packages pytest needs; `Downloading` shows each file and its size (ruff is the big one, 10.7 MB, because it is a compiled program); `Saved` says where each wheel went; the last `ls` is the content of the folder that `PIP_FIND_LINKS` pointed at in [section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install). On a real agent this step does not exist: `pip install` goes to the package server ([doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)).

**3. Lint fails for a good reason: builds 41 and 42.** The first run of ruff on the app, in the state `first-import`, printed 17 findings. The summary option shows the shape of them:

```
$ ruff check app tests --statistics   (build 41, first-import commit)
14	B008 	[ ] function-call-in-parameter-default
 3	UP017	[*] datetime-timezone-utc
Found 17 errors.
[*] 3 fixable with `--fix`.
```

**How to read this output:** the first column is how many findings, the second the rule. 14 are `B008`, "a function call in a default value": that is FastAPI's own `Depends(...)` idiom, so the right answer is not to change 14 lines but to **tell ruff** (the `extend-immutable-calls` line above). 3 are `UP017`, "use `datetime.UTC`": real but cosmetic, and the `[*]` mark says ruff can fix it by itself with `--fix`. This is the stage output of build 41 (shortened: one finding of each rule is shown):

```
[Pipeline] { (Lint)
+ .venv/bin/ruff check app tests
UP017 [*] Use `datetime.UTC` alias
  --> app/audit.py:12:39
   |
10 |     background-task proof has something real to time against."""
11 |     time.sleep(1)
12 |     timestamp = datetime.datetime.now(datetime.timezone.utc).isoformat()
   |                                       ^^^^^^^^^^^^^^^^^^^^^
13 |     with open(AUDIT_LOG_PATH, "a") as f:
14 |         f.write(f"{timestamp} transfer from={from_account_id} to={to_account_id} amount={amount}\n")
   |
help: Convert to `datetime.UTC` alias
   |
11 |     time.sleep(1)
   -     timestamp = datetime.datetime.now(datetime.timezone.utc).isoformat()
12 +     timestamp = datetime.datetime.now(datetime.UTC).isoformat()
13 |     with open(AUDIT_LOG_PATH, "a") as f:
   |

[... 15 more findings cut, all of them UP017 or B008 blocks of the same shape ...]

B008 Do not perform function call `Depends` in parameter defaults; instead, perform the call within the function, or read the default from a module-level singleton variable
  --> app/dependencies.py:41:47
   |
41 | def get_account_repository(db: AsyncSession = Depends(get_db)) -> AccountRepository:
   |                                               ^^^^^^^^^^^^^^^
42 |     '''
43 |     the one place that picks the real database
   |

Found 17 errors.
[*] 3 fixable with `--fix`.
[Pipeline] } (Lint) FAILED in 0.1s
```

**How to read this output:** `+ .venv/bin/ruff check app tests` is the command (`sh -x` echo). Each finding has the rule code and a title, an arrow with `file:line:column`, the offending line with `^^^` under the exact characters, and a `help:` part showing the suggested change with `-` and `+` lines. `Found 17 errors.` and the last line tell the exit code is non-zero, so the stage printed `FAILED in 0.1s` and the runner stopped: no later stage ran. The commit `lint-config` added `pyproject.toml` and applied the three automatic fixes; build 42 then showed the next finding, one that was invisible before `target-version` was set:

```
[Pipeline] { (Lint)
+ .venv/bin/ruff check app tests
UP043 [*] Unnecessary default type arguments
  --> app/dependencies.py:36:23
   |
36 | async def get_db() -> AsyncGenerator[AsyncSession, None]:
   |                       ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
37 |     async with SessionLocal() as session:
38 |         yield session
   |
help: Remove default type arguments
   |
35 |
   - async def get_db() -> AsyncGenerator[AsyncSession, None]:
36 + async def get_db() -> AsyncGenerator[AsyncSession]:
37 |     async with SessionLocal() as session:
   |

Found 1 error.
[*] 1 fixable with `--fix`.
[Pipeline] } (Lint) FAILED in 0.0s
```

**How to read this output:** `UP043` says the second argument of `AsyncGenerator[AsyncSession, None]` is the default and can be left out on Python 3.13. One fix, one more commit (`lint-clean`), and build 44 printed `All checks passed!` in 0.0 s:

```
[Pipeline] { (Lint)
+ .venv/bin/ruff check app tests
All checks passed!
[Pipeline] } (Lint) ok in 0.0s
```

**4. The `Test` stage and its service container.** A **service container** is a helper container that exists only for the duration of one build: here, the database. The stage in the Jenkinsfile ([section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) shows all of it, with the long lines split by backslashes) has this shape:

```
docker run -d --name "$PG_NAME" -e POSTGRES_PASSWORD="$PG_PASSWORD" -e POSTGRES_DB=fastapi_demo_test "$PG_IMAGE"
ci/wait_for_pg.sh "$PG_NAME"
PG_IP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$PG_NAME")
export DATABASE_URL="postgresql+asyncpg://postgres:${PG_PASSWORD}@${PG_IP}:5432/fastapi_demo_test"
mkdir -p reports
.venv/bin/pytest --junitxml=reports/junit.xml
```

**What each line does:** line 1 starts the database in the background (`-d`) under a name made from the build (`PG_NAME` is `pg-${BUILD_TAG}` in the real file, so two builds on one machine never collide) and gives the made-up password `testpw-not-real` and the database name through the environment variables the PostgreSQL image reads ([doc 04 section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)). `PG_IMAGE` is `postgres:16` in the file; here it was overridden to `pgbase:1` ([section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)). Line 2 waits until the database really accepts connections (next point). Line 3 asks Docker for the container's IP address on the default bridge network, with a Go template ([doc 03 section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)). Line 4 builds the connection URL the app reads from `DATABASE_URL` ([doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)). Line 5 makes the folder for the test report. Line 6 runs pytest and writes a JUnit XML report that Jenkins can show as a test trend.

**Why no published port, and why the IP:** the agent and the database are on the same Docker network, so the agent can reach `172.17.0.x:5432` directly ([doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name)). A published port (`-p 5432:5432`) would be one fixed number on the host, and two builds at the same time would fight for it. The IP changes every build and the stage reads it fresh.

![The Test stage](../diagrams/doc24_test_stage.png)

**How to read this diagram:** the big grey box is the Jenkins agent and its workspace. Inside it, the blue box is the `.venv` made by `Install`, and the amber box is pytest running the 24 tests one after another; the tests call the app **inside the same process** (FastAPI's `TestClient`), so no web server is started. The amber arrow leaves the agent to the green service container on the right, labelled with the `DATABASE_URL` address; the dashed grey box says the two are on the default Docker bridge and the agent uses the IP, not a host port. The note at the bottom is the clean-up rule: `post cleanup` removes the container even when a test fails ([section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)). The addresses in the picture are from build 44.

**5. Waiting for the database.** A container is "running" a moment after `docker run`, but PostgreSQL needs several seconds to create its files and start. The script `ci/wait_for_pg.sh` tries `pg_isready` until it answers:

```
 1  #!/usr/bin/env bash
 2  # waits until the postgresql container named in $1 accepts connections, or fails after 60 seconds
 3  set -euo pipefail
 4  name="$1"
 5  ready="${PG_ISREADY:-pg_isready}"
 6  for i in $(seq 1 60); do
 7    if docker exec "$name" "$ready" -h 127.0.0.1 -q; then
 8      echo "postgres in $name is ready after $i attempt(s)"
 9      exit 0
10    fi
11    sleep 1
12  done
13  echo "postgres in $name did not become ready in 60 seconds" >&2
14  docker logs --tail 20 "$name" >&2 || true
15  exit 1
```

**What each line does:** line 1 is the shebang (run with bash). Line 2 is the one-line purpose. Line 3, `set -euo pipefail`, stops the script at the first error, treats unset variables as errors and fails a pipe if any part fails. Line 4 takes the container name from the first argument. Line 5 takes the program to run from `PG_ISREADY`, default `pg_isready`: on this machine the stand-in image has no `pg_isready` on its PATH, so the full path `/usr/lib/postgresql/16/bin/pg_isready` was given from outside ([section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)); with `postgres:16` the default works. Line 6 starts a loop of at most 60 tries. Line 7 runs the check **inside** the container with `docker exec`; `-h 127.0.0.1` makes it use TCP (the check that matters, not the local socket) and `-q` keeps it quiet. Lines 8 and 9 print how many tries it took and succeed. Line 11 waits one second. Lines 13 to 15 are the failure path: a message, the last 20 log lines of the container (so the reason is in the build log), and exit code 1.

**6. Build 43: the tests could not even start.** The next build, from `lint-clean`, passed lint and then:

```
[Pipeline] { (Test)
+ docker run -d --name d16-pg-43 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=fastapi_demo_test pgbase:1
e72988a96aff99a193cea119e4b088e3680970ac079e11624b109c957ccef13f
+ ci/wait_for_pg.sh d16-pg-43
postgres in d16-pg-43 is ready after 2 attempt(s)
+ docker inspect -f {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}} d16-pg-43
+ PG_IP=172.17.0.2
+ export DATABASE_URL=postgresql+asyncpg://postgres:testpw-not-real@172.17.0.2:5432/fastapi_demo_test
+ mkdir -p reports
+ .venv/bin/pytest --junitxml=reports/junit.xml
ImportError while loading conftest '/tmp/d16-ws/build-43/tests/conftest.py'.
tests/conftest.py:15: in <module>
    from app.dependencies import engine
E   ModuleNotFoundError: No module named 'app'
[Pipeline] } (Test) FAILED in 3.1s
```

**How to read this output:** the first lines are the service container being started and waited for ("ready after 2 attempts"); the `+ export DATABASE_URL=...` line shows the URL with the real container IP. Then pytest stops before running a single test: `ImportError while loading conftest ... No module named 'app'`. The test folder imports `app` (the package in the repository root) but the root was not on Python's search path. This is the classic CI-only failure: on a developer's laptop the same test works because an editor or a `python -m pytest` run puts the current folder on the path. The fix is one line in `pytest.ini` (`pythonpath = .`), the commit `1dcebe6`:

```
1  [pytest]
2  testpaths = tests
3  pythonpath = .
4  asyncio_default_fixture_loop_scope = function
5  filterwarnings =
6      ignore::DeprecationWarning
```

**What each line does:** line 1 starts the pytest section. Line 2 says the tests are in `tests`. Line 3 is the fix: put the repository root on the import path. Line 4 gives async fixtures a fresh event loop per test (a setting `pytest-asyncio` 1.x asks for). Lines 5 and 6 hide Python's deprecation warnings, which are noise in a pipeline log.

**7. Build 44: the tests pass.**

```
[Pipeline] { (Test)
+ docker run -d --name d16-pg-44 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=fastapi_demo_test pgbase:1
fe91670d7a467e36f1ac9633b04ea43124cc493c6e753838404617cf66b30a70
+ ci/wait_for_pg.sh d16-pg-44
postgres in d16-pg-44 is ready after 5 attempt(s)
+ docker inspect -f {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}} d16-pg-44
+ PG_IP=172.17.0.4
+ export DATABASE_URL=postgresql+asyncpg://postgres:testpw-not-real@172.17.0.4:5432/fastapi_demo_test
+ mkdir -p reports
+ .venv/bin/pytest --junitxml=reports/junit.xml
============================= test session starts ==============================
platform linux -- Python 3.13.18, pytest-9.2.0, pluggy-1.7.0
rootdir: /tmp/d16-ws/build-44
configfile: pytest.ini
testpaths: tests
plugins: asyncio-1.5.0, anyio-4.16.0
asyncio: mode=Mode.STRICT, debug=False, asyncio_default_fixture_loop_scope=function, asyncio_default_test_loop_scope=function
collected 24 items

tests/test_accounts.py ....                                              [ 16%]
tests/test_accounts_in_memory.py .                                       [ 20%]
tests/test_auth.py ...                                                   [ 33%]
tests/test_transfers.py ..                                               [ 41%]
tests/test_webhooks.py ..............                                    [100%]

=============================== warnings summary ===============================
.venv/lib/python3.13/site-packages/fastapi/testclient.py:1
  /tmp/d16-ws/build-44/.venv/lib/python3.13/site-packages/fastapi/testclient.py:1: StarletteDeprecationWarning: Using `httpx` with `starlette.testclient` is deprecated; install `httpx2` instead.
    from starlette.testclient import TestClient as TestClient  # noqa

-- Docs: https://docs.pytest.org/en/stable/how-to/capture-warnings.html
---------- generated xml file: /tmp/d16-ws/build-44/reports/junit.xml ----------
======================== 24 passed, 1 warning in 25.24s ========================
[Pipeline] } (Test) ok in 40.2s
```

**How to read this output:** after the service container lines, the pytest header says the versions (`pytest-9.2.0`, `asyncio-1.5.0`) and `configfile: pytest.ini`, so the settings file was found. `collected 24 items` is the count; each dot is a passed test, grouped per file with the running percentage. One warning is shown (a deprecation notice from a library, not from the app). The last line, `24 passed in 25.24s`, is what pytest measured; the stage line says `ok in 40.2s` because it also includes starting and waiting for the database.

**8. Two measurements that disagree.** The same stage in build 46 ([section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)) took 22.7 seconds and pytest itself 17.13 seconds, against 40.2 and 25.24 in build 44. Nothing in the code differs that could explain it. The machine was shared with other jobs at the time of build 44 and the numbers move from run to run, so the timing diagram of [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) is a picture of one run, not a benchmark.

**9. Why the report step is in `post`.** The stage has its own `post { always { junit ... } }` ([doc 22 section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)): the report must be published **also when tests fail**, because that is when someone wants to read it. Here the stand-in runner ignores the step, so no trend graph was produced; with a real Jenkins and the JUnit plugin the build page would list the failed tests by name.

### Connecting back

The simple version said lint is a quick spell-check and the test stage borrows a real database for one build. The ruff output shows the spell-check finding real things (17, then 1, then none) and the config file telling it what is idiom, not error. The service container is the borrowed oven: started with a build-specific name, waited for by a script that prints how long it took, reached by IP, and removed afterwards. Build 43 is the practice dinner failing before the first dish because the kitchen had no door to the pantry (the import path), and one line fixed it.
