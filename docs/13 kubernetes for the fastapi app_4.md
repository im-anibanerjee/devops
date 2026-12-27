# 13 — Kubernetes for the FastAPI app, part 4 of 6: creating the database tables, and Helm

Part 3 ([part 3](13%20kubernetes%20for%20the%20fastapi%20app_3.md)) said who may deploy. This part is about what the deploy has to do **besides** starting Pods. First, [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version): the Accounts API does not create its own database tables, so something must, once, before the first real request; in Kubernetes that something is a **Job**, and it was run here for real with the stand-in database. Then [section 8](#8-helm-in-plain-terms-charts-values-and-releases): the tool that packs all the files of parts 1 to 3 into one installable, versioned unit, with a short explanation of its concepts, what `install`, `upgrade` and `rollback` do, and an honest account of what could and could not be run here (**Helm is not installed on this machine, and could not be obtained**). The Job vocabulary was introduced in [doc 11](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs); the schema script comes from [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line).

**Common questions about this part, and where each one is answered:**

- Why does the Accounts API need a Job to create its tables, and what happens without it? → [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version)
- What does `init_db.py` do, and is it safe to run twice? → [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version)
- What if the Job starts before the database is ready? → [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version)
- Why a new image tag `1.1`? → [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version), [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)
- What would Alembic change? → [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version)
- What are a chart, a values file, a release and a revision? → [section 8](#8-helm-in-plain-terms-charts-values-and-releases)
- What do `helm install`, `helm upgrade --install` and `helm rollback` do? → [section 8](#8-helm-in-plain-terms-charts-values-and-releases)
- What is a Helm hook, and why is the schema Job one? → [section 8](#8-helm-in-plain-terms-charts-values-and-releases)
- Was Helm run in this doc? → [section 8](#8-helm-in-plain-terms-charts-values-and-releases), [section 10](13%20kubernetes%20for%20the%20fastapi%20app_6.md#10-how-the-output-in-this-doc-was-actually-captured)

---

## 7. Creating the database tables with a Job before the new version

### Simple version

The Accounts API stores users and accounts in tables of a PostgreSQL database. **The app does not make those tables itself**: a fresh database is empty, and the first real request (for example "register a user") fails with a server error. A tiny script, `init_db.py`, makes the tables. In Kubernetes a one-off piece of work is a **Job**: a Pod that runs a command **until it succeeds** and then stops. The Job runs `init_db.py` inside the app's own image, waits patiently if the database is still starting, and is safe to run again, because it only creates tables that are missing.

### Real-life example

Opening a new shop. The shelves (tables) have to be built before the first customer walks in; a worker comes with a toolbox, builds them, and goes home. If the worker arrives before the building is unlocked, they wait at the door and try again every second. If the shelves already exist, the worker sees that and does nothing. The shop assistant (the app) does not build shelves: assistants sell.

### Real-world use case

A new environment, `accounts-dev`, is created. The pipeline applies the manifests; the database Pod starts with an empty disk; the API Pods start and answer `/docs` immediately, so the readiness probe is green. Without the Job, the first `POST /register` returns `500` and nobody notices until a user complains. With the Job, the tables exist within seconds of the database being ready. The same pattern, with a real migration tool in place of the script, is how teams change a schema safely on every release.

### Technical deep dive — the script, the Job, two real runs, and what a migration tool would add

**1. What the app does and does not do.** The app's settings and models are in the FastAPI series; the facts that matter here ([doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) found them): the app **never calls `create_all` itself** (the tests do, in their own database), and the Accounts API has **no Alembic migrations**. The Shared Wallet project of the FastAPI series does use Alembic, which is the real-world pattern for a schema that changes; this doc does not claim the Accounts API has it. The script that fills the gap is `init_db.py`, written for [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) and kept in the build context of the image (`shared/accounts-ctx/init_db.py`). In full:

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

- Lines 1 to 15: the docstring says why the file exists, how to run it (`python3 init_db.py`, or with `--wait 30` to keep trying for 30 seconds) and that it is safe to run again.
- Lines 16 to 24: imports: command-line arguments, `asyncio` (the app's database driver is asynchronous), SQLAlchemy's async engine, and **the app's own** `settings` and `Base`. This is why the script must live **next to the app code** in `/code`: `from app.config import settings` only works from there.
- Lines 27 to 34, `create_tables`: open an engine on the URL, and inside one transaction call `Base.metadata.create_all`, which sends `CREATE TABLE` for every table the models describe **that does not exist yet**. Tables that exist are left alone. The engine is closed in `finally`. The function returns the sorted table names (`accounts`, `users`).
- Lines 37 to 40: read `--wait`, the number of seconds to keep retrying (default 0: try once). Lines 42 and 43: compute the deadline and start counting attempts.
- Lines 44 to 56: the loop. Success prints `init_db: tables ready after N attempt(s): ...` and exits with code 0 (line 48 and 49). An `OSError` or `ConnectionError` means the database is not accepting connections yet (the name does not resolve, or the port refuses): if the deadline has passed the script prints the error to standard error and exits with 1 (lines 52 to 54), otherwise it prints `attempt N failed ... retrying` and sleeps one second (lines 55 and 56). Any other error (a wrong password, say) is **not** caught and ends the script at once, which is right: waiting would not help.
- Lines 59 and 60: run `main` and pass its number to the operating system as the exit code. **The exit code is the whole interface with Kubernetes**: 0 means the Job succeeded, anything else means failed.

**2. Why `accounts-api:1.0` is not enough.** The image of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) contains `/code/app` and **not** `init_db.py` (the real listing is in [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)). The new tag `1.1` is that image plus one `COPY init_db.py .` line. It was **built for real** here (as `d13-accounts-api:1.1`; the `d13-` prefix only keeps the shared engine tidy) with the offline Dockerfile of [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), and the real runs below use it. The Job and the Deployment must name the **same** tag, which the cross-check verifies.

**3. The Job manifest** (`kubernetes/accounts-api/30-job-init-db.yaml`), in full:

```
 1  # creates the tables (users, accounts) before traffic needs them. safe to run again: create_all only adds missing tables
 2  # the image must contain init_db.py in /code: accounts-api:1.0 does not, accounts-api:1.1 does (image/Dockerfile)
 3  # a Job's Pod template cannot be edited after creation: delete the old Job before applying a new one
 4  apiVersion: batch/v1
 5  kind: Job
 6  metadata:
 7    name: accounts-db-init
 8    labels:
 9      app.kubernetes.io/name: accounts-db-init
10      app.kubernetes.io/part-of: accounts
11  spec:
12    backoffLimit: 4
13    activeDeadlineSeconds: 300
14    ttlSecondsAfterFinished: 600
15    template:
16      metadata:
17        labels:
18          app.kubernetes.io/name: accounts-db-init
19          app.kubernetes.io/part-of: accounts
20      spec:
21        restartPolicy: OnFailure
22        serviceAccountName: accounts-api
23        automountServiceAccountToken: false
24        imagePullSecrets:
25          - name: artifactory-pull
26        securityContext:
27          runAsNonRoot: true
28          runAsUser: 10001
29          runAsGroup: 10001
30          seccompProfile:
31            type: RuntimeDefault
32        containers:
33          - name: init-db
34            image: artifactory.example.com/docker-virtual/accounts-api:1.1
35            command: ["python3", "init_db.py", "--wait", "60"]
36            env:
37              - name: DATABASE_URL
38                valueFrom:
39                  secretKeyRef:
40                    name: accounts-api-secrets
41                    key: DATABASE_URL
42            resources:
43              requests:
44                cpu: 50m
45                memory: 96Mi
46              limits:
47                memory: 192Mi
48            securityContext:
49              allowPrivilegeEscalation: false
50              readOnlyRootFilesystem: true
51              capabilities:
52                drop: ["ALL"]
```

**What each part does:**

- Lines 1 to 3: comments. Line 3 matters: **the Pod template of a Job cannot be edited after creation**, so before applying a new version of the Job you delete the old one (the Helm chart does this with a hook policy, [section 8](#8-helm-in-plain-terms-charts-values-and-releases)).
- Lines 4 to 10: a `Job` (API group `batch/v1`) named `accounts-db-init` with the series' labels.
- Lines 12 to 14: `backoffLimit: 4` (after four failed tries the Job is marked failed), `activeDeadlineSeconds: 300` (a hard limit of five minutes for the whole Job, so it can never run forever) and `ttlSecondsAfterFinished: 600` (Kubernetes deletes the finished Job and its Pod ten minutes later, so old Jobs do not pile up; the logs go with it, which is why a real pipeline copies them out first).
- Lines 15 to 19: the Pod template and its labels. Line 21, **`restartPolicy: OnFailure`**: a Job's Pod must be `OnFailure` or `Never`; `Always` (the Deployment default) is not allowed, and the schema check does **not** catch it ([section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), the `job_always` run).
- Lines 22 to 25: the ServiceAccount `accounts-api` without a token, and the pull secret, as in the Deployment. Lines 26 to 31: the same Pod security settings ([doc 05](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)).
- Lines 32 to 35: the container `init-db`, the image of the Deployment, and the command **`python3 init_db.py --wait 60`**: keep trying for 60 seconds if the database is not ready.
- Lines 36 to 41: only **one** environment variable, `DATABASE_URL`, taken from one key of the Secret (`secretKeyRef`). The Job does not need the other settings, so it does not get them: the smaller the set of secrets a Pod sees, the smaller the damage if it leaks.
- Lines 42 to 47: small requests and a memory limit (192 Mi). Lines 48 to 52: no privilege escalation, a read-only root file system, all capabilities dropped. **A read-only root file system is compatible with this script because it writes nothing to disk**: the run below proves it with the same flags.

**4. Run 1: the Job starts before the database exists.** In the real cluster, `kubectl apply -f` of the whole folder starts the API, the database and the Job at almost the same moment, so the Job may well run first. This was reproduced with Docker, with the flags that correspond to the manifest (the user 10001, a read-only root, no capabilities, 192 MiB, and only the `DATABASE_URL` variable, taken from the Secret file by `envfrom.py`). The Job's container was started **first**, the database container only four seconds later:

```
$ docker run -d --name d13-init --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13-cap/job.env --network d13-net d13-accounts-api:1.1 python3 init_db.py --wait 60 > /dev/null; sleep 4; echo 'the database container does not exist yet:'; docker ps -a --filter name=^d13-db --format '{{.Names}}' | wc -l
the database container does not exist yet:
0
$ docker run -d --name d13-db --network d13-net --network-alias accounts-db --env-file /tmp/d13-cap/db.env -v d13-vol2:/var/lib/postgresql/data --memory 512m pgbase:1 > /dev/null; for i in $(seq 1 60); do [ "$(docker inspect -f '{{.State.Status}}' d13-init)" = exited ] && break; sleep 1; done; docker logs d13-init 2>&1 | sed 's/(exc=.*//' | cut -c1-200 | uniq -c | head -12
      1 init_db: attempt 1 failed (gaierror), retrying in 1 second
      1 init_db: attempt 2 failed (gaierror), retrying in 1 second
      1 init_db: attempt 3 failed (gaierror), retrying in 1 second
      1 init_db: attempt 4 failed (gaierror), retrying in 1 second
      1 init_db: attempt 5 failed (ConnectionRefusedError), retrying in 1 second
      1 init_db: tables ready after 6 attempt(s): accounts, users
$ docker inspect -f 'job container: status={{.State.Status}} exit={{.State.ExitCode}}' d13-init
job container: status=exited exit=0
```

**How to read this output.** First command: the Job container is started with `--wait 60`, and after 4 seconds the output says there is **no database container yet** (`0`). Second command: the database is created (with the network alias `accounts-db`, the name inside `DATABASE_URL`), then the log of the Job container is printed. The first four lines are `attempt N failed (gaierror)`: **`gaierror` means the name `accounts-db` does not resolve**, because no container has that name yet (the same message a Kubernetes Pod would get before the headless Service has an address, [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). Line 5 is `ConnectionRefusedError`: the name resolves, the database process is still starting and its port is not open yet. Line 6 is `tables ready after 6 attempt(s): accounts, users`. Third command: `exited, exit=0`. The Job waited about six seconds, in a loop, **without anyone restarting it**. (The same capture was run twice; both runs gave six attempts, but the exact count depends on how fast the database starts. An earlier capture ended after three attempts.)

**5. Run 2: the API answers before the tables exist.** The API container was started with the settings of `envfrom.py` and the same security flags as the Deployment (a read-only root file system, a small `/tmp`, user 10001, 0.5 CPU, 256 MiB), against a **running database with no tables**:

```
$ docker inspect -f 'api container runs as uid {{.Config.User}}, read-only root: {{.HostConfig.ReadonlyRootfs}}' d13-api
api container runs as uid 10001:10001, read-only root: true
$ docker exec d13-db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -c '\dt' 2>&1 | head -3
Did not find any relations.
$ curl -s -o /dev/null -w '/docs -> HTTP %{http_code}\n' http://127.0.0.1:21300/docs
/docs -> HTTP 200
$ curl -s -w '  (HTTP %{http_code})\n' -X POST http://127.0.0.1:21300/register -H 'content-type: application/json' -d '{"username":"ani","password":"testpw-not-real"}'
Internal Server Error  (HTTP 500)
$ sleep 2; docker logs d13-api 2>&1 | grep -E 'UndefinedTable|does not exist' | head -2 | cut -c1-200
asyncpg.exceptions.UndefinedTableError: relation "users" does not exist
sqlalchemy.dialects.postgresql.asyncpg.AsyncAdapt_asyncpg_dbapi.ProgrammingError: relation "users" does not exist
```

**How to read this output.** Line 1 proves the flags: the container runs as `10001:10001` with a read-only root. Line 2: `psql` on the database says `Did not find any relations.`: **no tables**. Line 3: **`/docs` answers HTTP 200**: the page that every probe of this series calls does not touch the database. Line 4: `POST /register` answers **HTTP 500** with the text `Internal Server Error`. The last two lines are from the API's own log: `relation "users" does not exist`, from the database driver and then from SQLAlchemy. The lesson is the one in the diagram of [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line): **a readiness probe on `/docs` cannot see missing tables**. The Pod is green while the app is broken. Only a Job (or a migration step) or a deeper check can fix or see that.

Then the Job runs, as the manifest says, and the API is asked again:

```
$ docker run --rm --name d13-init --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13-cap/job.env --network d13-net d13-accounts-api:1.1 python3 init_db.py --wait 60
init_db: tables ready after 1 attempt(s): accounts, users
$ docker exec d13-db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -c '\dt'
          List of relations
 Schema |   Name   | Type  |  Owner   
--------+----------+-------+----------
 public | accounts | table | accounts
 public | users    | table | accounts
(2 rows)

$ docker run --rm --name d13-init --user 10001:10001 --read-only --cap-drop ALL --security-opt no-new-privileges:true --memory 192m --env-file /tmp/d13-cap/job.env --network d13-net d13-accounts-api:1.1 python3 init_db.py --wait 60
init_db: tables ready after 1 attempt(s): accounts, users
```

**How to read this output.** First command: the Job container runs with the manifest's flags and prints `tables ready after 1 attempt(s): accounts, users`: the database was ready, so one attempt was enough. Second command: `psql \dt` lists the two tables, `accounts` and `users`, owned by the user `accounts`. Third command: the **same Job run again** prints the same line and succeeds: running it twice changes nothing, because `create_all` skips existing tables. That property is what makes it safe to leave the Job in the pipeline for every deploy.

```
$ curl -s -w '  (HTTP %{http_code})\n' -X POST http://127.0.0.1:21300/register -H 'content-type: application/json' -d '{"username":"ani","password":"testpw-not-real"}'
{"id":1,"username":"ani"}  (HTTP 201)
$ curl -s -w '  (HTTP %{http_code})\n' -X POST http://127.0.0.1:21300/register -H 'content-type: application/json' -d '{"username":"ani","password":"testpw-not-real"}'
{"detail":"Username already taken"}  (HTTP 400)
$ curl -s -X POST http://127.0.0.1:21300/token -d 'username=ani&password=testpw-not-real' | python3 -c 'import sys,json; d=json.load(sys.stdin); print("token type:", d["token_type"], " token length:", len(d["access_token"]))'
token type: bearer  token length: 121
$ docker inspect -f 'api container: status={{.State.Status}} restarts={{.RestartCount}} oomkilled={{.State.OOMKilled}}' d13-api
api container: status=running restarts=0 oomkilled=false
$ docker stats --no-stream --format 'memory {{.MemUsage}}  cpu {{.CPUPerc}}' d13-api
memory 66.86MiB / 256MiB  cpu 0.19%
```

**How to read this output.** The API container is the **same** one as before the Job, not restarted. `POST /register` now answers **HTTP 201** with the new user (`{"id":1,"username":"ani"}`), a second identical request answers **400** `Username already taken` (the application's own rule, proving that the database really stored the first), and `POST /token` returns a bearer token (its length, not the token). The API container shows `status=running restarts=0 oomkilled=false` and about 68 MiB of memory against its 256 MiB limit. All the passwords in these runs are the made-up `testpw-not-real` of [doc 11](11%20config%20secrets%20and%20storage_1.md).

![The schema Job: two real Docker runs](../diagrams/doc13_schema_job.png)

**How to read this diagram:** the top row is run 1. The red box is the first attempts, in which the name `accounts-db` does not resolve; the purple box is the moment the database container appears; the amber box is the next attempt, where the name resolves but the port refuses; the green box is the next attempt, which succeeds with exit code 0. The arrows are one second apart (the note on the right). The bottom row is run 2: the blue API starts and `/docs` answers 200 with no tables; the red `POST /register` answers 500 because the relation `users` does not exist; the amber Job runs and creates the tables on its first attempt; the green `POST /register` answers 201, and 400 on a repeat. The line at the bottom is the conclusion: the readiness probe cannot see missing tables, the Job creates them.

**6. What a Kubernetes cluster adds, and what was not run.** In a cluster the Job is an object, and `kubectl` shows it. The Kubernetes documentation's example Job prints this in `kubectl describe job pi` (the page's own toy Job that computes digits of pi; only the status lines are shown):

```
Parallelism:    1
Completions:    1
Duration:       65s
Pods Statuses:  0 Running / 1 Succeeded / 0 Failed
```

*sample from https://kubernetes.io/docs/concepts/workloads/controllers/job/ , not run here (the page's own example Job `pi`, with its own duration).*

**How to read this output.** `Parallelism 1` and `Completions 1`: one Pod at a time, one success needed. `Duration` is how long the Job took. The last line is the important one: how many Pods are running, have succeeded and have failed (a failed Pod is retried, up to `backoffLimit`). For the schema Job you expect `0 Running / 1 Succeeded / 0 Failed`; if it says `1 Failed` and the Job is stuck, `kubectl logs job/accounts-db-init -n accounts-dev` prints what `init_db.py` said, and [doc 12 section 4](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) is the method. The **cluster behaviour itself** (the scheduler placing the Job's Pod, the kubelet retrying with a back-off, `ttlSecondsAfterFinished` removing the Job) was **not run here**, because there is no cluster; Docker proved the script, the exit code, the waiting and the security flags.

**7. Ways to run schema work, and the one a migration tool adds.**

| way | how | good for | the catch |
|---|---|---|---|
| a **Job** (this doc) | a separate Pod runs the script once per deploy | one-off steps, easy to see and to retry | must finish before traffic needs it; the Pod template cannot be edited, so it is recreated |
| a Helm **hook** | the same Job, started by Helm after install or upgrade ([section 8](#8-helm-in-plain-terms-charts-values-and-releases)) | the order is handled for you | another thing to know about; hooks are not part of the release's tracked objects |
| an **init container** on each API Pod | the script runs before the app starts, in every Pod | it cannot be forgotten | every replica runs it at every start; two Pods racing to change the schema is a bug unless the tool locks |
| the app creates tables **at start** | `create_all` in the startup code | tiny demos | a race between replicas; it never changes a column, only adds missing tables; not used by this app |
| **Alembic** (or another migration tool) | numbered migration files; the tool records which ones ran | real schemas that **change** | more machinery; a rollback of the app does not undo a migration |

`create_all` only **creates**: it cannot add a column to a table that exists, rename one or drop one. The day the Accounts API needs a new column, `init_db.py` is no longer enough and a migration tool is needed. The pattern that makes such a change safe with Kubernetes rollouts is two steps: first a release that adds the column in a way the **old** code ignores (migration Job, then the new Pods), and only later a release that starts to rely on it. If both the old and the new Pods run during a rolling update ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)), both must work with the schema as it is at that moment.

### Connecting back

The simple version said the app does not make its tables, a script does, a Job runs it until it succeeds, and it is safe to repeat. The Dockerfile line puts the script into the image; the manifest runs it with the same security settings as the app and only the one secret it needs; run 1 showed it waiting at the door until the database existed (`gaierror`, then `ConnectionRefusedError`, then success), run 2 showed the shop assistant answering 500 with no shelves and 201 after the worker had been, and the repeat run showed that a second visit changes nothing.

---

## 8. Helm in plain terms: charts, values and releases

### Simple version

Eleven YAML files for one application is already a lot, and a second environment means copying them and editing numbers. **Helm** is the package manager of Kubernetes. It packs the files as a **chart**: the files with holes in them (**templates**), plus a file of default answers for the holes (**values**). To install, you say which chart and which values; Helm fills the holes, sends the result to the cluster and writes down what it did as a **release** with a **revision** number. To change something you run `upgrade` with different values (revision 2). If it goes wrong you run `rollback` to revision 1. The chart plus the values is the **recipe**; the release is **one dish cooked from it, in one kitchen**.

### Real-life example

A cake mix box. The box (chart) holds the dry ingredients and the instructions with blanks ("add ___ eggs, bake ___ minutes"). The sticker on the box with your own numbers is the values file. Two kitchens can use the same box with different numbers and get a small cake or a big cake. The cook's notebook (release history) records "cake 1 baked at 180 degrees on Monday, cake 2 with two more eggs on Tuesday", so on Wednesday you can say "make it like Monday's".

### Real-world use case

The pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) builds an image tagged `44-1dcebe6` and then runs one command that says "install or upgrade the release `accounts-api` in `accounts-dev`, with the dev values, and the image tag `44-1dcebe6`". For prod the same command is run with the prod values and the same tag after a person approves. If the new version does not become ready, Helm can undo the upgrade by itself, and a person can later list the revisions and roll back to the one that worked.

### Technical deep dive — the concepts, the commands, hooks, and what was run

![Helm: a chart plus values becomes manifests, a release records each change](../diagrams/doc13_helm_flow.png)

**How to read this diagram:** on the left, the purple **templates/** folder (Go templates for the Deployment, Service, HPA and the others) and the blue **values** (`values.yaml`, plus `values-prod.yaml`, plus `--set image.tag=...`) flow into the amber step **helm template or install**, which fills the holes in the templates. Its output is the green **plain YAML**, the same kind of file as `20-api-deployment.yaml`, and that is what goes to the grey **cluster**. The bottom row is the **release history** that Helm keeps in the cluster: revision 1 is an install of tag `1.1`, revision 2 an upgrade to tag `44-1dcebe6`, revision 3 an upgrade to a bad tag (red), and revision 4 is a rollback to revision 2 (amber). Note that a rollback **adds** a revision instead of deleting one. The note under the history says it is a sample: **no Helm ran here**.

**1. The words.**

| word | meaning |
|---|---|
| **chart** | a folder: `Chart.yaml` (name, version), `values.yaml` (defaults), `templates/` (the files with holes) ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) reads ours file by file) |
| **values** | the answers: defaults from the chart, then any `-f file` (the right-most wins), then `--set key=value` (the last wins) |
| **template** | a YAML file with `{{ ... }}` actions written in the Go template language, plus helper functions Helm adds (`include`, `toYaml`, `nindent`, `quote`) |
| **release** | one installation of a chart in a namespace under a name (`accounts-api`); the same chart can be installed twice under two names |
| **revision** | the number of a change to a release: install is 1, every upgrade and every rollback adds one |
| **repository** | a web server holding packaged charts (`.tgz` files); Artifactory can be one ([doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)) |

Helm keeps a release's records in the cluster itself, as Secrets in the release's namespace by default ( https://helm.sh/docs/topics/advanced/ ), so it needs no database of its own and no server in the cluster ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) showed what that means for permissions).

**2. The commands for the Accounts API.** All are **sample commands, not run here** (Helm is not installed; see point 5):

```
helm template accounts-api chart/accounts-api -n accounts-dev -f chart/accounts-api/values-dev.yaml
helm upgrade --install accounts-api chart/accounts-api -n accounts-dev --create-namespace \
     -f chart/accounts-api/values-dev.yaml --set image.tag=44-1dcebe6 --atomic --wait
helm history accounts-api -n accounts-dev
helm rollback accounts-api 2 -n accounts-dev
helm uninstall accounts-api -n accounts-dev
```

**What each line does:**

- `helm template` renders the chart and prints the plain YAML **without touching a cluster**. It is the command to run to see what would be sent. The program of point 5 does this job here.
- `helm upgrade --install` is "install if the release does not exist, upgrade if it does", which is why a pipeline uses one command for both ([doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)). `-n` names the namespace, `--create-namespace` creates it if needed, `-f` adds a values file, and `--set image.tag=...` overrides one value. The Helm documentation ( https://helm.sh/docs/helm/helm_upgrade/ ) says `-f` may be repeated with the right-most file winning, and `--set` the last one winning.
- `--wait` makes Helm wait until the resources are ready (up to `--timeout`, five minutes by default) instead of returning as soon as the objects are stored. `--atomic` is the Helm 3 flag that rolls the release back if the upgrade fails. **The current reference page of `helm upgrade` that I fetched does not list `--atomic`: it lists `--rollback-on-failure` for the same job**, so on a newer Helm use that name; check `helm upgrade --help` of the version you have. The pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) should use the flag your Helm accepts.
- `helm history` lists the revisions; `helm rollback accounts-api 2` goes back to revision 2 (without a number, to the previous one); the documentation says a rollback creates a **new** revision whose content is the old one. `helm uninstall` removes the release and its objects.

A sample of what `helm install` prints (the page's own example for a chart called wordpress, release `happy-panda`; the long `NOTES` text is cut):

```
$ helm install happy-panda bitnami/wordpress
NAME: happy-panda
LAST DEPLOYED: Tue Jan 26 10:27:17 2021
NAMESPACE: default
STATUS: deployed
REVISION: 1
NOTES: ...
```

*sample from https://helm.sh/docs/intro/using_helm/ , not run here (the page's example, with its own release name and date; the NOTES text of the chart is left out).*

**How to read this output.** Each line is a field of the release: `NAME` is the release name you chose; `LAST DEPLOYED` is the time of the last change; `NAMESPACE` is where it lives; `STATUS: deployed` means Helm finished (other states are `failed`, `superseded`, `uninstalled`, `pending-install`); `REVISION: 1` is the first revision, and each upgrade or rollback would add one; `NOTES` is text the chart author wrote for the person who installs it, usually how to reach the application.

The layout of `helm history` follows the columns the documentation lists (revision, update time, status, chart, app version, description); the values below are **made up for the Accounts API** and are **not output of any run**:

```
$ helm history accounts-api -n accounts-dev
REVISION  UPDATED                  STATUS      CHART             APP VERSION  DESCRIPTION
1         (time of the install)    superseded  accounts-api-0.1.0  1.1        Install complete
2         (time of the upgrade)    superseded  accounts-api-0.1.0  1.1        Upgrade complete
3         (time of the upgrade)    failed      accounts-api-0.1.0  1.1        (the failed upgrade)
4         (time of the rollback)   deployed    accounts-api-0.1.0  1.1        Rollback to 2
```

*layout from https://helm.sh/docs/helm/helm_history/ (the page's own example has a release `angry-bird`, revisions 1 to 3 `superseded` and revision 4 `deployed`); the values and descriptions here are illustrative, not copied, not run here.*

**How to read this output.** The newest revision is last and is the only one with the status `deployed`; older ones are `superseded`. Revision 3 is shown as the bad upgrade and revision 4 as the rollback **to** 2, which is why the counter keeps rising: nothing is erased. `APP VERSION` is the `appVersion` in `Chart.yaml` and says nothing about the real image tag unless the chart author keeps them equal; to see which tag runs, use `kubectl get deployment accounts-api -o jsonpath='{.spec.template.spec.containers[0].image}'` ([doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)).

**3. Hooks: why the schema Job is annotated.** A Helm **hook** is an ordinary object (usually a Job) with annotations that tell Helm to run it at a moment of the release's life instead of applying it with the rest. The Helm documentation ( https://helm.sh/docs/topics/charts_hooks/ ) lists `pre-install`, `post-install`, `pre-upgrade`, `post-upgrade`, `pre-rollback`, `post-rollback`, `pre-delete`, `post-delete` and `test`; `helm.sh/hook-weight` orders hooks of the same kind; `helm.sh/hook-delete-policy` says when to remove them (`before-hook-creation`, the default, deletes the previous one before making a new one; `hook-succeeded` and `hook-failed` delete after the outcome). For `post-install`, the page says Helm first loads the regular resources, waits for them if `--wait` is set, **then** runs the hook, and for a Job waits for it to finish; a failed hook fails the release. Two consequences for this chart ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) shows the template): the Job runs **after** the ConfigMap, the Secret and the Deployment exist (a `pre-install` hook would run before the Secret exists and could not read `DATABASE_URL`), and `before-hook-creation` solves the "a Job cannot be edited" problem of [section 7](#7-creating-the-database-tables-with-a-job-before-the-new-version) by deleting the old Job before making the new one. The page also says Helm does **not** track hook objects as part of the release, so `helm uninstall` may leave them; `ttlSecondsAfterFinished` in the Job is the second layer of cleanup.

**4. Helm and plain files are not rivals.** The plain files of parts 1 to 3 are what you read and learn from. The chart gives you one command per environment, a release history and a rollback, and a place for per-environment values. The cost is a second language (Go templates in YAML) and indirection: to know what is deployed you render the chart. Two habits keep it honest: keep a **check that the chart with default values gives the same objects as the plain files** (the program of [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) does it, object by object), and **render before you apply** (`helm template`, or `--dry-run`). A third tool, Kustomize (built into `kubectl apply -k`), overlays patches on plain files without templates; this doc does not use it.

**5. What was run for real, and what stood in for Helm.** **`helm` is not installed on this machine and could not be installed.** The short attempt: `pip` and `npm` have no real Helm (doc 08 recorded this, [doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)); the Go package manager was also tried once for `helm.sh/helm/v3` and could not reach its server (`no such host`), so no further way was tried and nothing was worked around. What exists instead is **my own hand rendering**, in two files, shown here in full so you can see exactly what it is and is not. The first is the Python driver (`kubernetes/accounts-api/tools/helm_render.py`):

```
 1  # OWN HAND RENDERING, not Helm and not Helm output (helm is not installed on the machine that wrote this doc).
 2  # what it does, like "helm template": reads Chart.yaml and values.yaml, merges more values files (-f) and --set values on top,
 3  # then lets render.go (Go's text/template with my own helper functions) render every file of templates/.
 4  # usage: python3 helm_render.py CHARTDIR [--release NAME] [--namespace NS] [-f FILE]... [--set key=value]...
 5  import sys, os, re, json, subprocess, tempfile, yaml
 6
 7  def merge(a, b):
 8      out = dict(a)
 9      for k, v in b.items():
10          out[k] = merge(out[k], v) if isinstance(v, dict) and isinstance(out.get(k), dict) else v
11      return out
12
13  def parse_set(expr):
14      key, val = expr.split("=", 1)
15      if val in ("true", "false"): val = val == "true"
16      elif val == "null": val = None
17      elif re.fullmatch(r"-?[1-9][0-9]*|0", val): val = int(val)
18      tree = val
19      for part in reversed(key.split(".")): tree = {part: tree}
20      return tree
21
22  args = sys.argv[1:]
23  chart = args.pop(0)
24  release, ns, files, sets = "accounts-api", "default", [], []
25  while args:
26      a = args.pop(0)
27      if a == "--release": release = args.pop(0)
28      elif a == "--namespace": ns = args.pop(0)
29      elif a == "-f": files.append(args.pop(0))
30      elif a == "--set": sets.append(args.pop(0))
31      else: sys.exit(f"unknown argument {a}")
32  meta = yaml.safe_load(open(f"{chart}/Chart.yaml"))
33  values = yaml.safe_load(open(f"{chart}/values.yaml")) or {}
34  for f in files: values = merge(values, yaml.safe_load(open(f)) or {})
35  for s in sets: values = merge(values, parse_set(s))
36  data = {"Values": values,
37          "Release": {"Name": release, "Namespace": ns, "Service": "Helm", "IsInstall": True, "IsUpgrade": False, "Revision": 1},
38          "Chart": {"Name": meta["name"], "Version": meta["version"], "AppVersion": meta.get("appVersion", "")}}
39  with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as t:
40      json.dump(data, t); path = t.name
41  here = os.path.dirname(os.path.abspath(__file__))
42  r = subprocess.run(["go", "run", f"{here}/render.go", chart, path], capture_output=True, text=True, env=dict(os.environ, GOFLAGS="-mod=mod", GOPROXY="off", GOCACHE="/tmp/d13-gocache"))
43  os.unlink(path)
44  sys.stdout.write(r.stdout); sys.stderr.write(r.stderr); sys.exit(r.returncode)
```

**What each part does:**

- Lines 1 to 4: the label (**not Helm, not Helm output**), what it imitates (`helm template`) and the usage. Line 5: imports.
- Lines 7 to 11, `merge`: puts one dictionary on top of another, key by key, going into nested dictionaries; this is how a later values file overrides only the keys it mentions.
- Lines 13 to 20, `parse_set`: turns `image.tag=44-1dcebe6` into the nested dictionary `{"image": {"tag": "44-1dcebe6"}}`, and reads `true`, `false`, `null` and whole numbers as such (Helm's `--set` does something similar; mine is simpler and does not handle lists or escapes).
- Lines 22 to 31: read the arguments: the chart folder, `--release`, `--namespace`, any number of `-f` files and `--set` expressions.
- Lines 32 to 35: read `Chart.yaml` and `values.yaml`, merge the `-f` files in order, then the `--set` values on top: the precedence of the table above.
- Lines 36 to 40: build the data the templates see: `.Values`, `.Release` (name, namespace, service name `Helm`) and `.Chart` (name, version, appVersion) as Helm does; write it to a temporary JSON file.
- Lines 41 to 44: run the Go program with the chart folder and that file, with the Go module proxy turned off (the program uses only Go's standard library), print what it writes and return its exit code.

The second is the renderer itself (`kubernetes/accounts-api/tools/render.go`). It uses Go's `text/template` package, which is the engine Helm's templates are written for, and **my own small versions** of the functions Helm adds:

```
  1  // OWN HAND RENDERING, not Helm and not Helm output.
  2  // this program renders the templates of a chart with Go's text/template package, which is the engine Helm uses,
  3  // and with my own small versions of the extra functions Helm adds (include, toYaml, nindent, quote, ...).
  4  // it does not know hooks, subcharts, schemas, lookup or the cluster. usage: go run render.go CHARTDIR INPUT.json
  5  package main
  6
  7  import (
  8  	"bytes"
  9  	"crypto/sha256"
 10  	"encoding/json"
 11  	"fmt"
 12  	"os"
 13  	"path/filepath"
 14  	"regexp"
 15  	"sort"
 16  	"strings"
 17  	"text/template"
 18  )
 19
 20  var plain = regexp.MustCompile(`^[A-Za-z_/][A-Za-z0-9_./:@+-]*$`)
 21  var reserved = map[string]bool{"true": true, "false": true, "null": true, "yes": true, "no": true, "on": true, "off": true, "y": true, "n": true}
 22
 23  func scalar(v interface{}) string {
 24  	switch t := v.(type) {
 25  	case nil:
 26  		return "null"
 27  	case bool:
 28  		return fmt.Sprint(t)
 29  	case json.Number:
 30  		return t.String()
 31  	case string:
 32  		if plain.MatchString(t) && !reserved[strings.ToLower(t)] {
 33  			return t
 34  		}
 35  		b, _ := json.Marshal(t)
 36  		return string(b)
 37  	}
 38  	return fmt.Sprint(v)
 39  }
 40
 41  func toYaml(v interface{}, indent int) string {
 42  	pad := strings.Repeat("  ", indent)
 43  	switch t := v.(type) {
 44  	case map[string]interface{}:
 45  		keys := make([]string, 0, len(t))
 46  		for k := range t {
 47  			keys = append(keys, k)
 48  		}
 49  		sort.Strings(keys)
 50  		var sb strings.Builder
 51  		for _, k := range keys {
 52  			switch t[k].(type) {
 53  			case map[string]interface{}, []interface{}:
 54  				sb.WriteString(fmt.Sprintf("%s%s:\n%s", pad, k, toYaml(t[k], indent+1)))
 55  			default:
 56  				sb.WriteString(fmt.Sprintf("%s%s: %s\n", pad, k, scalar(t[k])))
 57  			}
 58  		}
 59  		return sb.String()
 60  	case []interface{}:
 61  		var sb strings.Builder
 62  		for _, e := range t {
 63  			sb.WriteString(fmt.Sprintf("%s- %s\n", pad, scalar(e)))
 64  		}
 65  		return sb.String()
 66  	}
 67  	return pad + scalar(v) + "\n"
 68  }
 69
 70  func indentText(n int, s string) string {
 71  	pad := strings.Repeat(" ", n)
 72  	lines := strings.Split(s, "\n")
 73  	for i, l := range lines {
 74  		lines[i] = pad + l
 75  	}
 76  	return strings.Join(lines, "\n")
 77  }
 78
 79  func main() {
 80  	chartDir := os.Args[1]
 81  	raw, _ := os.ReadFile(os.Args[2])
 82  	var input map[string]interface{}
 83  	dec := json.NewDecoder(bytes.NewReader(raw))
 84  	dec.UseNumber()
 85  	if err := dec.Decode(&input); err != nil {
 86  		panic(err)
 87  	}
 88  	chartName := input["Chart"].(map[string]interface{})["Name"].(string)
 89  	input["Template"] = map[string]interface{}{"BasePath": chartName + "/templates"}
 90
 91  	var root *template.Template
 92  	funcs := template.FuncMap{
 93  		"include": func(name string, data interface{}) (string, error) {
 94  			var buf bytes.Buffer
 95  			err := root.ExecuteTemplate(&buf, name, data)
 96  			return buf.String(), err
 97  		},
 98  		"toYaml":    func(v interface{}) string { return strings.TrimSuffix(toYaml(v, 0), "\n") },
 99  		"indent":    func(n int, s string) string { return indentText(n, s) },
100  		"nindent":   func(n int, s string) string { return "\n" + indentText(n, s) },
101  		"quote":     func(v interface{}) string { b, _ := json.Marshal(fmt.Sprint(v)); return string(b) },
102  		"squote":    func(v interface{}) string { return "'" + strings.ReplaceAll(fmt.Sprint(v), "'", "''") + "'" },
103  		"sha256sum": func(s string) string { return fmt.Sprintf("%x", sha256.Sum256([]byte(s))) },
104  		"lower":     strings.ToLower,
105  		"trunc":     func(n int, s string) string { if len(s) > n { return s[:n] }; return s },
106  		"default": func(d interface{}, v interface{}) interface{} {
107  			if v == nil || v == "" || v == false {
108  				return d
109  			}
110  			return v
111  		},
112  		"required": func(msg string, v interface{}) (interface{}, error) {
113  			if v == nil || v == "" {
114  				return nil, fmt.Errorf("%s", msg)
115  			}
116  			return v, nil
117  		},
118  	}
119  	root = template.New("root").Funcs(funcs).Option("missingkey=zero")
120  	files, _ := filepath.Glob(filepath.Join(chartDir, "templates", "*"))
121  	sort.Strings(files)
122  	var toRender []string
123  	for _, f := range files {
124  		b, _ := os.ReadFile(f)
125  		name := chartName + "/templates/" + filepath.Base(f)
126  		if _, err := root.New(name).Parse(string(b)); err != nil {
127  			fmt.Fprintln(os.Stderr, "parse error:", err)
128  			os.Exit(1)
129  		}
130  		if !strings.HasPrefix(filepath.Base(f), "_") {
131  			toRender = append(toRender, name)
132  		}
133  	}
134  	for _, name := range toRender {
135  		var buf bytes.Buffer
136  		if err := root.ExecuteTemplate(&buf, name, input); err != nil {
137  			fmt.Fprintln(os.Stderr, "render error in", name, ":", err)
138  			os.Exit(1)
139  		}
140  		out := strings.ReplaceAll(buf.String(), "<no value>", "")
141  		// split into documents, drop the empty ones (helm drops them too)
142  		var kept []string
143  		for _, doc := range strings.Split(out, "\n---\n") {
144  			real := false
145  			for _, l := range strings.Split(doc, "\n") {
146  				t := strings.TrimSpace(l)
147  				if t != "" && !strings.HasPrefix(t, "#") && t != "---" {
148  					real = true
149  				}
150  			}
151  			if real {
152  				kept = append(kept, strings.Trim(doc, "\n"))
153  			}
154  		}
155  		for _, doc := range kept {
156  			fmt.Printf("---\n# Source: %s\n%s\n", name, doc)
157  		}
158  	}
159  }
```

**What each part does:**

- Lines 1 to 4: the label, again, and what it does **not** know: hooks, subcharts, schemas, `lookup`, the cluster. Lines 7 to 18: imports (all from Go's standard library).
- Lines 20 to 39: `scalar` writes a value as YAML: a plain word stays plain, anything with spaces or special characters, and the words YAML would read as booleans (`yes`, `no`, `on`, `off`, ...), are written in double quotes. Lines 41 to 68: `toYaml` writes a map (keys sorted) or a list as indented YAML; it handles the shapes this chart needs and not every YAML feature. Lines 70 to 77: `indentText` adds spaces at the start of every line.
- Lines 79 to 89: read the chart folder and the input file, keep numbers as numbers, and set `.Template.BasePath` (the chart's `templates` folder; the Deployment template uses it to find the ConfigMap file for the checksum).
- Lines 91 to 118: the functions the templates may call: **`include`** (render a named template and return the text, used for the shared labels), **`toYaml`**, **`indent`** and **`nindent`** (indent, and start on a new line), **`quote`** (wrap in double quotes), **`squote`** (single quotes, used for the registry login JSON), **`sha256sum`** (the checksum of the ConfigMap), plus `lower`, `trunc`, `default` and `required`.
- Lines 119 to 133: create the template set, load every file of `templates/` (a name starting with `_` is a helper file and is not rendered by itself) and stop with a message if a template does not parse.
- Lines 134 to 158: render each non-helper template, remove empty `---` documents (Helm also drops them) and print each remaining document with the line `# Source: accounts-api/templates/FILE` above it, the same marker `helm template` prints.

What this proves and what it does not. It proves that the **templates are valid Go templates**, that every value they use exists, and what text they produce; and the next section compares that text with the plain files, object by object. It does **not** prove that real Helm gives byte-identical output: Helm adds many more functions, orders things its own way and handles hooks and tests, and **my versions of `toYaml`, `quote` and `nindent` are my own**. Treat the rendering as a careful hand calculation. The first thing to do on a machine with Helm is `helm lint chart/accounts-api` and `helm template ... | diff` against `rendered` output from this tool.

The renderer, run for the default values (it prints one `# Source` line and one `kind:` per object; the list shows which template makes which object):

```
$ python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev | grep -E '^# Source|^kind:' | paste -d' ' - - | sed 's/# Source: accounts-api.templates.//'
configmap.yaml kind: ConfigMap
configmap.yaml kind: ConfigMap
db-service.yaml kind: Service
db-statefulset.yaml kind: StatefulSet
deployment.yaml kind: Deployment
hpa.yaml kind: HorizontalPodAutoscaler
ingress.yaml kind: Ingress
job-init-db.yaml kind: Job
rbac.yaml kind: ServiceAccount
rbac.yaml kind: Role
rbac.yaml kind: RoleBinding
rbac.yaml kind: RoleBinding
secret.yaml kind: Secret
secret.yaml kind: Secret
secret.yaml kind: Secret
service.yaml kind: Service
serviceaccount.yaml kind: ServiceAccount
```

**How to read this output.** Seventeen lines, one per object: `configmap.yaml` makes two ConfigMaps (the app's and the database's), `secret.yaml` three Secrets, `rbac.yaml` a ServiceAccount, a Role and two RoleBindings, `serviceaccount.yaml` the app's ServiceAccount, and the rest one object each. The Job comes from `job-init-db.yaml`. There is no PodDisruptionBudget in the default rendering because `pdb.enabled` is false by default; the prod values turn it on ([section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)).

And the two checks that show what `--set` and a ConfigMap change do:

```
$ python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev --set image.tag=44-1dcebe6 | grep -n 'image:\|version:'
86:          image: postgres:16
149:        app.kubernetes.io/version: "44-1dcebe6"
170:          image: artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
327:          image: artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
```

**How to read this output.** With `--set image.tag=44-1dcebe6`, the grep shows **three** places that carry the tag, by line number in the rendered text: line 149 the Pod label `app.kubernetes.io/version`, line 170 the API image, line 327 the Job's image; line 86 is the database image `postgres:16`, which is another value and does not change. One `--set` changes the API and the Job **together**, which is how the rule "the Job and the Deployment carry the same tag" is kept by construction in the chart.

```
$ python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev | grep checksum/config; python3 tools/helm_render.py chart/accounts-api --namespace accounts-dev --set config.ALGORITHM=HS512 | grep -E 'checksum/config|ALGORITHM'
        checksum/config: f889744143094f2b77a8aff018acd3f9c9216a4ac0329370f1947ed95af775b6
  ALGORITHM: "HS512"
        checksum/config: f29af719725d90ad2f267365195e28d3ff1386a11911787db90ba19f256c05f1
```

**How to read this output.** The first command shows the annotation `checksum/config` on the Pod template: a SHA-256 hash of the rendered ConfigMap text. The second command renders again with `--set config.ALGORITHM=HS512`: the ConfigMap shows `ALGORITHM: "HS512"` and **the hash is different**. A different annotation means a different Pod template, so Kubernetes starts a rolling update ([doc 09 section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)): that is how a chart makes "changing a ConfigMap" restart the Pods, which the Deployment of the plain files does not do by itself ([section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)).

### Connecting back

The simple version said a chart is files with holes plus default answers, a release is one dish in one kitchen, and each change is a revision you can go back to. The diagram draws the same: templates and values go in, plain YAML comes out, and the revisions line up. The commands are the cook's moves (install or upgrade with a number, history, rollback); the hook is the worker who sets the shelves after the shop is built. And the cake-mix box holds: I could not buy the real box, so I built a copy of the **mixing step** by hand and say so every time. It shows what the blanks turn into; it is not the box maker's own machine.
