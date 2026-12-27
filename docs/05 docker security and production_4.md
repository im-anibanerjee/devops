# 05 — Docker security and production use, part 4 of 4: the hardened Accounts API, how it was captured, and the questions

Parts 1 to 3 ([part 1](05%20docker%20security%20and%20production_1.md), [part 2](05%20docker%20security%20and%20production_2.md), [part 3](05%20docker%20security%20and%20production_3.md)) tried each lock and each habit on its own. This last part puts all of them on the real Accounts API at once, with the database behind it ([section 9](#9-the-hardened-accounts-api-image-and-compose-file)), and then says exactly what ran for real, what was a stand-in, what was a labelled sample and what was not run ([section 11](#11-how-the-output-in-this-doc-was-actually-captured)), and gives the interview questions and the eight solved practice questions ([section 12](#12-interview-questions-and-practice-questions)).

**Common questions about this part, and where each one is answered:**

- What does the whole hardened setup look like, and does the app still work? → [section 9](#9-the-hardened-accounts-api-image-and-compose-file)
- What are the Kubernetes equivalents of each Docker flag? → [section 9](#9-the-hardened-accounts-api-image-and-compose-file)
- What went wrong the first time I started it, and why? → [section 9](#9-the-hardened-accounts-api-image-and-compose-file)
- What happens when the hardened container really crashes? → [section 9](#9-the-hardened-accounts-api-image-and-compose-file)
- What is still **not** protected in this setup? → [section 9](#9-the-hardened-accounts-api-image-and-compose-file)
- What was real, what was a stand-in, what was a sample? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about Docker security and production, and what are the short answers? → [section 12](#12-interview-questions-and-practice-questions)
- Where is every helper file of this doc shown in full, line by line? → [section 10](#10-every-helper-file-of-this-doc-in-full)

---

## 9. The hardened Accounts API image and compose file

### Simple version

This is the finished lock set on the real app. The image runs the program as a normal user and keeps the code read-only. The Compose file adds the rest: a read-only file system with two small writable places, no extra powers, a memory and process budget, a tiny init process, secrets as files, logs that cannot fill the disk, and a restart after a crash. Then real requests prove that the app **still works** with all of it on, which is the part people forget to check.

### Real-life example

Fitting the shop for the night after the earlier sections tested each lock one by one: all doors bolted, shutters down, alarm on, the till locked. Then the owner walks in the next morning, opens normally, serves a customer and checks that everything still works. A shop so locked that nobody can sell anything is not secure, only closed.

### Real-world use case

This is the shape of a production Compose service, and it translates almost word for word into a Kubernetes Pod. The table in the deep dive lists each flag with its Kubernetes setting, so a person who knows one side can read the other ([doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) writes the Accounts API's manifests, and [doc 13 section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) and [doc 13 section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) cover configuration and access). A security review of a container usually asks exactly these questions, one per row.

### Technical deep dive: proven for real

![The hardened Accounts API](../diagrams/doc05_hardened.png)

**How to read this diagram:** the green box is the running container. Inside it, from the top: the app (uvicorn) as user 10001:10001 behind `docker-init`, with no capabilities, no-new-privileges and the default seccomp filter; below it `/code`, the image's read-only part, with the two audit log names that are **links** into `/data`; and the only two open places in amber, the 16 MB in-memory `/tmp` (no running programs from it) and the `/data` volume owned by 10001. On the right, the purple box is the three secret files under `/run/secrets/`, the blue box is the limits (256 MB, one processor, 100 processes) and the grey box is the logs on stdout and stderr, rotated. The line at the bottom is the restart, stop-wait and health settings.

**1. The Compose file.** It does not replace doc 04's `compose.yaml`; it is merged on top of it, the way [doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) explained, so only the settings it names change:

```
 1  # the HARDENED settings for the Accounts API, merged on top of the compose.yaml of doc 04:
 2  #   cd ../compose/accounts
 3  #   cp ../../hardened/secrets/database_url.txt.example ../../hardened/secrets/database_url.txt   (same for secret_key and api_key, then edit the values)
 4  #   docker compose -f compose.yaml -f ../../hardened/compose.hardened.yaml up -d --wait
 5  # relative paths below are written from the folder of compose.yaml (the project folder)
 6  # the image comes from HARDENED_IMAGE, build it first with Dockerfile.hardened (or Dockerfile.hardened.offline)
 7  services:
 8    init:
 9      image: ${HARDENED_IMAGE:-accounts-api:1.0-hardened}
10      user: "10001:10001"
11      read_only: true
12      cap_drop: [ALL]
13      security_opt: ["no-new-privileges:true"]
14      # !override replaces the whole environment of compose.yaml, so no password stays in a plain variable
15      environment: !override
16        DATABASE_URL_FILE: /run/secrets/database_url
17      secrets: [database_url]
18
19    api:
20      image: ${HARDENED_IMAGE:-accounts-api:1.0-hardened}
21      # who: a normal user, numbers for both user and group
22      user: "10001:10001"
23      # what it may change: nothing in the image, only a small in-memory /tmp and the /data volume
24      read_only: true
25      tmpfs:
26        - /tmp:rw,noexec,nosuid,size=16m
27      volumes:
28        - auditdata:/data
29      # what it may ask the kernel for: nothing extra, and no gaining rights later
30      cap_drop: [ALL]
31      security_opt: ["no-new-privileges:true"]
32      # how much it may use
33      mem_limit: 256m
34      memswap_limit: 256m
35      cpus: 1.0
36      pids_limit: 100
37      # a tiny init process as process 1: reaps zombies, passes signals on
38      init: true
39      # secrets arrive as files, the entrypoint of the image turns NAME_FILE into NAME
40      environment: !override
41        DATABASE_URL_FILE: /run/secrets/database_url
42        SECRET_KEY_FILE: /run/secrets/secret_key
43        VALID_API_KEY_FILE: /run/secrets/api_key
44        ACCESS_TOKEN_EXPIRE_MINUTES: ${TOKEN_MINUTES:-30}
45      secrets: [database_url, secret_key, api_key]
46      # what production expects: restart after a crash, bounded logs, time to stop gently
47      restart: unless-stopped
48      stop_grace_period: 15s
49      logging:
50        driver: json-file
51        options:
52          max-size: "10m"
53          max-file: "3"
54
55  secrets:
56    database_url:
57      file: ../../hardened/secrets/database_url.txt
58    secret_key:
59      file: ../../hardened/secrets/secret_key.txt
60    api_key:
61      file: ../../hardened/secrets/api_key.txt
62
63  volumes:
64    auditdata:
```

**What each part does:**

- Lines 8 to 17 are the `init` service (the one-time table creation job of [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)). It gets the hardened image, a normal user, a read-only file system, no capabilities and no-new-privileges, and gets its database URL as a file. `environment: !override` **replaces** the whole `environment` of doc 04's file, so the plain `DATABASE_URL` with the password does not survive the merge.
- Lines 19 to 22 are the `api` service's image and user (both numbers, [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)); lines 23 to 28 make the root read-only, give `/tmp` as a 16 MB memory tmpfs with `noexec` and `nosuid`, and mount the volume `auditdata` at `/data` ([section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)).
- Lines 29 to 31 (a comment and two keys) drop every capability and set `no-new-privileges`. Lines 32 to 36 are the budget: `mem_limit: 256m` with `memswap_limit: 256m` (no swap), `cpus: 1.0` and `pids_limit: 100` ([section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)). Line 38, `init: true`, is `--init` ([section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)).
- Lines 39 to 44 pass **paths** to the three secrets (`..._FILE`) and the token lifetime; the entrypoint of the image turns the paths into values ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)). Line 45 lists which secrets this service receives.
- Lines 46 to 53 are the production habits: `restart: unless-stopped`, a 15 second grace period for a gentle stop, and log rotation of 10 MB times 3 files ([section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)).
- Lines 55 to 64 define the three secrets as files on the host (made-up values, in a folder with a `.gitignore`) and the volume.

**2. The first start failed, twice.** The first attempt is kept because it is the most common surprise with file secrets:

```
# first try: the secret files on the host are mode 600, owned by root. the app user 10001 cannot read them
$ ls -l ../../hardened/secrets | grep -v total
-rw------- 1 root root 28 Dec 27 12:19 api_key.txt
-rw-r--r-- 1 root root 28 Dec 27 12:19 api_key.txt.example
-rw------- 1 root root 63 Dec 27 12:19 database_url.txt
-rw-r--r-- 1 root root 63 Dec 27 12:19 database_url.txt.example
-rw------- 1 root root 48 Dec 27 12:19 secret_key.txt
-rw-r--r-- 1 root root 48 Dec 27 12:19 secret_key.txt.example

$ docker compose -p d05-accounts -f compose.yaml -f ../../hardened/compose.hardened.yaml up -d --wait 2>&1 | tail -12
 Container d05-accounts-api-1 Creating 
 Container d05-accounts-api-1 Created 
 Container d05-accounts-db-1 Starting 
 Container d05-accounts-db-1 Started 
 Container d05-accounts-db-1 Waiting 
 Container d05-accounts-db-1 Healthy 
 Container d05-accounts-init-1 Starting 
 Container d05-accounts-init-1 Started 
 Container d05-accounts-init-1 Waiting 
 Container d05-accounts-init-1 Error service "init" didn't complete successfully: exit 1
 Container d05-accounts-api-1 not started: condition "service_completed_successfully" of service "init" not met 
service "init" didn't complete successfully: exit 1

$ docker logs d05-accounts-api-1 2>&1 | tail -3

$ docker logs d05-accounts-init-1 2>&1 | tail -3
entrypoint: cannot read DATABASE_URL_FILE=/run/secrets/database_url: [Errno 13] Permission denied: '/run/secrets/database_url'
```

**How to read this output:**

- The secret files on the host are mode 600, owned by root: the file a mounted secret shows inside the container **keeps its owner and mode**, so user 10001 may not read it.
- `up -d --wait` stops at `Container d05-accounts-init-1 Error service "init" didn't complete successfully: exit 1`, and the API container is `not started` because its dependency, the init job, did not finish ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)). `docker logs` of the init job gives the reason: `entrypoint: cannot read DATABASE_URL_FILE=...: [Errno 13] Permission denied`. The API's own log is empty because it never started: always read the log of the container that **failed**.
- The second attempt asked Compose for a user, group and mode on the secret in its long syntax; the job failed with the same message, so it was dropped. I did not find out whether this engine's Compose ignores those keys for file secrets or whether something else was wrong; the output of that attempt is not kept in this doc.
- The third attempt changed the owner and mode **on the host** (`chown 10001:10001` and `chmod 400`). With that, init exits (`Exited`), the db and the API are `Healthy`, and `ps` shows the API on `127.0.0.1:20500` and the database with **no published port**. Needing a `chown` on the host is a real cost of file secrets in plain Compose. In Kubernetes a Secret is mounted with a mode and a group set in the manifest instead ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)).

**3. What Docker stored, and what the kernel says.**

```
# 1. what docker stored: every hardening setting of the running api container
$ bash /tmp/d05-work/inspect_hardening.sh d05-accounts-api-1
user              10001:10001
read-only root    true
tmpfs             map[/tmp:rw,noexec,nosuid,size=16m]
cap_drop          [ALL]
cap_add           <no value>
security_opt      [no-new-privileges:true]
memory            268435456 bytes (swap 268435456)
cpus (nano)       1000000000
pids limit        100
init              true
restart policy    unless-stopped
log driver        json-file map[max-file:3 max-size:10m]
stop timeout      15
health            healthy

# 2. what the kernel says about the real process (process 1 is the init, process 2 is uvicorn)
$ docker top d05-accounts-api-1 -o pid,ppid,user,args
PID                 PPID                USER                COMMAND
21447               21422               10001               /sbin/docker-init -- python3 /usr/local/bin/entrypoint.py python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000
21485               21447               10001               python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000

$ docker exec d05-accounts-api-1 grep -E '^(Uid|Gid|CapEff|CapBnd|NoNewPrivs|Seccomp):' /proc/1/status
Uid:	10001	10001	10001	10001
Gid:	10001	10001	10001	10001
CapEff:	0000000000000000
CapBnd:	0000000000000000
NoNewPrivs:	1
Seccomp:	2

$ docker exec d05-accounts-api-1 python3 -c "print(open('/proc/self/status').read().split('NoNewPrivs:')[1].split()[0], '= NoNewPrivs of a process started by exec')"
1 = NoNewPrivs of a process started by exec

# 3. the file system really is read only, and the two writable places work
$ docker exec d05-accounts-api-1 python3 -c "open('/code/app/x','w')" 2>&1 | tail -1
OSError: [Errno 30] Read-only file system: '/code/app/x'

$ docker exec d05-accounts-api-1 python3 -c "open('/etc/passwd','a')" 2>&1 | tail -1
PermissionError: [Errno 13] Permission denied: '/etc/passwd'

$ docker exec d05-accounts-api-1 python3 -c "open('/tmp/x','w').write('ok'); print('wrote /tmp/x')"
wrote /tmp/x

$ docker exec d05-accounts-api-1 python3 -c "import os; print(oct(os.stat('/data').st_mode & 0o777), os.stat('/data').st_uid, 'writable:', os.access('/data', os.W_OK))"
0o755 10001 writable: True

# 4. a program copied into /tmp cannot be started from there (noexec)
$ docker exec d05-accounts-api-1 python3 -c "import shutil, subprocess; shutil.copy('/usr/bin/id', '/tmp/id2'); import os; os.chmod('/tmp/id2', 0o755); subprocess.run(['/tmp/id2'])" 2>&1 | tail -1
PermissionError: [Errno 13] Permission denied: '/tmp/id2'
```

**How to read this output:**

- The first block (made by `tools/inspect_hardening.sh`) prints every stored setting of the running container: `10001:10001`, read-only root `true`, the tmpfs with its flags, `cap_drop [ALL]`, `no-new-privileges:true`, memory 268435456 bytes with the **same** swap (no swap), `cpus (nano) 1000000000` (one processor), pids limit 100, `init true`, `unless-stopped`, the rotation (`max-file:3 max-size:10m`), stop timeout 15 and `health healthy`. This is the table of settings turned into proof.
- `docker top`: process 1 is `/sbin/docker-init -- python3 /usr/local/bin/entrypoint.py python3 -m uvicorn ...` and process 2 is `uvicorn`; both run as user 10001. The entrypoint is not visible as a third process: it replaced itself with uvicorn (`execvp`, [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).
- `/proc/1/status` (the kernel's own view): `Uid` and `Gid` 10001, `CapEff` and `CapBnd` all zeros (the effective set **and** the ceiling), `NoNewPrivs: 1`, `Seccomp: 2` (the filter is on). A process started later by `docker exec` also has `NoNewPrivs` 1, so the lock covers things an attacker starts, too.
- The write tests: `/code/app/x` fails with `Read-only file system` (the root); `/etc/passwd` fails with `Permission denied` (a different reason: the **user** 10001 does not own the file); `/tmp/x` works; `/data` is `0o755`, owner 10001, writable. A copy of `id` in `/tmp` cannot be started (`noexec`).

**4. Real requests through the hardened container.**

```
# 5. real requests through the hardened container (user, accounts, a transfer, a read back)
$ python3 /tmp/d05-work/smoke_test.py http://127.0.0.1:20500 api-key-made-up-for-the-doc
register     201 {'id': 1, 'username': 'smoke1798374064'}
login        200 token received: True
account 1    201 {'id': 1, 'holder': 'Asha', 'balance': 100.0}
account 2    201 {'id': 2, 'holder': 'Ravi', 'balance': 20.0}
transfer     200 {'status': 'ok', 'transfer': {'from_account_id': 1, 'to_account_id': 2, 'amount': 25.0}}
read back    200 {'id': 2, 'holder': 'Ravi', 'balance': 45.0}

# the background audit write of the transfer worked, because /code/transfer_audit.log is a link into the /data volume
$ docker exec d05-accounts-api-1 python3 -c "print(open('/data/transfer_audit.log').read().strip().splitlines()[-1][-52:])"
:21:08.758654+00:00 transfer from=1 to=2 amount=25.0

$ docker exec d05-accounts-api-1 ls -l /code/transfer_audit.log | sed 's/^.* root root//'
 24 Dec 27 12:06 /code/transfer_audit.log -> /data/transfer_audit.log

# the secrets are not in the stored configuration
$ docker inspect d05-accounts-api-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -E 'KEY|URL|PASSWORD|FILE'
DATABASE_URL_FILE=/run/secrets/database_url
SECRET_KEY_FILE=/run/secrets/secret_key
VALID_API_KEY_FILE=/run/secrets/api_key

$ docker inspect d05-accounts-api-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -c -E 'made-up|testpw'
0

# the database password is only in the db container, which still gets it from the plain DB_PASSWORD of doc 04 (a limit of this setup)
$ docker inspect d05-accounts-db-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep POSTGRES_PASSWORD
POSTGRES_PASSWORD=testpw-not-real
```

**How to read this output:**

- Six requests, all 2xx: register (201), login (200, a token came back), two accounts (201), a transfer (200) and a read back (200, balance 45.0 = 20 + 25). The same flow as in [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line), now with every lock on. **The locks cost the app nothing**, which is the point of proving it.
- The audit log line written by the background task is in `/data/transfer_audit.log`, and `ls -l` shows `/code/transfer_audit.log -> /data/transfer_audit.log`: the link of [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) works under a read-only root. Without it, the same transfer logged the `PermissionError` of the earlier run.
- The stored configuration has only the **paths** (`DATABASE_URL_FILE=/run/secrets/database_url` and the two others), and a search for the made-up values (`made-up`, `testpw`) finds **0** lines. The values are in the file mounts only.
- **A limit of this setup, kept on purpose:** the database container still gets `POSTGRES_PASSWORD=testpw-not-real` as a plain variable (from doc 04's `.env`), because the stand-in `pgbase:1` has no `POSTGRES_PASSWORD_FILE`. The real `postgres:16` image supports `POSTGRES_PASSWORD_FILE`; I did not run that here. So the **API** side is clean and the **database** side is not.

**5. A crash, and a stop.** The next captures show what happens to this container when it dies. First, the faithful crash test: a host-level `kill -9` of the container's process, after the stack was started again (the engine had been restarted in between, and the data from the earlier run was still there: the new user has id 2 and the new accounts ids 3 and 4, not 1 and 1 and 2):

```
# the compose setup of this doc, started again after the engine restart (API_PORT and HARDENED_IMAGE are set in the shell for this capture only)
$ API_PORT=20500 HARDENED_IMAGE=d05-accounts-api:1.0-hardened docker compose -p d05-accounts -f compose.yaml -f ../../hardened/compose.hardened.yaml up -d --wait
 Container d05-accounts-init-1 Waiting 
 Container d05-accounts-init-1 Exited 
 Container d05-accounts-db-1 Waiting 
 Container d05-accounts-init-1 Waiting 
 Container d05-accounts-api-1 Waiting 
 Container d05-accounts-init-1 Exited 
 Container d05-accounts-db-1 Healthy 
 Container d05-accounts-api-1 Healthy 

$ ... ps --format table
SERVICE   STATUS                    PORTS
api       Up 5 seconds (healthy)    127.0.0.1:20500->8000/tcp
db        Up 13 seconds (healthy)   5432/tcp

# a real crash: kill -9 on the process of the api container, from the host (not docker kill)
$ kill -9 $(docker inspect -f {{.State.Pid}} d05-accounts-api-1); sleep 12; docker inspect d05-accounts-api-1 --format "status=... restarts=... health=..."
status=running restarts=1 health=healthy exit=0

$ python3 smoke_test.py http://127.0.0.1:20500 <api key>
register     201 {'id': 2, 'username': 'smoke1798382790'}
login        200 token received: True
account 1    201 {'id': 3, 'holder': 'Asha', 'balance': 100.0}
account 2    201 {'id': 4, 'holder': 'Ravi', 'balance': 20.0}
transfer     200 {'status': 'ok', 'transfer': {'from_account_id': 3, 'to_account_id': 4, 'amount': 25.0}}
read back    200 {'id': 4, 'holder': 'Ravi', 'balance': 45.0}

# a gentle stop of the running container, through compose
$ docker compose ... stop api; docker inspect d05-accounts-api-1 --format "exit={{.State.ExitCode}}"
stop took 1.2 seconds, exit code 143
INFO:     Waiting for background tasks to complete. (CTRL+C to force quit)
INFO:     Waiting for application shutdown.
INFO:     Application shutdown complete.
INFO:     Finished server process [7]
```

**How to read this output:**

- After `kill -9` from the host the container is `running`, `restarts=1`, `health=healthy`, within the 15 seconds waited. **The restart policy did its job**, and the next six requests all succeed. This is the crash the policy is for. (The restart count of 1 is Docker's count, as in [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies).)
- The stop through Compose took 1.2 s and the container's exit code is **143**, not 0, and the log ends with `Waiting for application shutdown` and `Finished server process [7]`. Earlier, the same app **without** `--init` stopped in 0.5 s with exit code **0** ([section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)). So with `docker-init` in front, the exit status is 128 plus the signal number (15). I did not investigate why: it is a measured difference between the two setups. A platform that treats a non-zero exit as a failure should know this; for a deliberate stop it does not matter.

The earlier attempt of the same check used `docker kill`, and the result is the reason for the previous capture:

```
# 6. a crash: kill the container hard and watch the restart policy bring it back
$ docker kill d05-accounts-api-1 >/dev/null; sleep 6; docker inspect d05-accounts-api-1 --format 'status={{.State.Status}} restarts={{.RestartCount}} health={{.State.Health.Status}}'
status=exited restarts=0 health=unhealthy

$ python3 /tmp/d05-work/smoke_test.py http://127.0.0.1:20500 api-key-made-up-for-the-doc | tail -2
(the Python traceback of 57 lines is cut here; its last line is kept)
urllib.error.URLError: <urlopen error [Errno 111] Connection refused>

# 7. a gentle stop, and the log
$ S=$(date +%s.%N); docker stop d05-accounts-api-1 >/dev/null; E=$(date +%s.%N); echo "docker stop took $(python3 -c "print(round($E-$S,1))") seconds, exit code $(docker inspect d05-accounts-api-1 --format '{{.State.ExitCode}}')"
docker stop took 0.0 seconds, exit code 137

$ docker logs --tail 4 d05-accounts-api-1
[ede6de44-ebc9-450f-8c66-130cf72141ba] POST /transfers -> 200 (55.05ms)
INFO:     172.23.0.1:57780 - "POST /transfers HTTP/1.1" 200 OK
[3e183041-8955-41cf-9ad1-c8be0b38e252] GET /accounts/2 -> 200 (24.49ms)
INFO:     172.23.0.1:57784 - "GET /accounts/2 HTTP/1.1" 200 OK
```

**How to read this output:** after `docker kill`, the container stays `exited` (restarts 0) although its policy is `unless-stopped`, and the following request fails with `Connection refused` (the long Python traceback was cut, only its last line kept). Docker treats `docker kill` as an instruction, not a crash ([section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) measured it with six combinations of policy and method). The `health=unhealthy` is the last stored health value of a container that is no longer running. The last block is a `docker stop` of an **already dead** container: `0.0` seconds and exit code 137 (the earlier kill), which shows nothing about a gentle stop; that is measured in the capture above and in [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies).

**6. One table: flag, Compose key, Kubernetes setting.** Every row was proven by a run in this doc; the Kubernetes column is from the Kubernetes documentation and was **not run** (no cluster here).

| lock | `docker run` | Compose key | Kubernetes `securityContext` or Pod field | proof |
|---|---|---|---|---|
| normal user | `--user 10001:10001` | `user` | `runAsUser`, `runAsGroup`, `runAsNonRoot: true` | [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) |
| read-only root | `--read-only` | `read_only: true` | `readOnlyRootFilesystem: true` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| writable scratch | `--tmpfs /tmp:...` | `tmpfs` | an `emptyDir` mounted at `/tmp` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| no capabilities | `--cap-drop ALL` | `cap_drop: [ALL]` | `capabilities.drop: ["ALL"]` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| no new rights | `--security-opt no-new-privileges` | `security_opt` | `allowPrivilegeEscalation: false` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| syscall filter | on by default | (default) | `seccompProfile.type: RuntimeDefault` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| memory, cpu, pids | `--memory`, `--cpus`, `--pids-limit` | `mem_limit`, `cpus`, `pids_limit` | `resources.limits` (and cluster-level pid limits) | [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| secrets as files | `-v file:/run/secrets/...` | `secrets` | a Secret volume ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)) | [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) |
| init process | `--init` | `init: true` | `shareProcessNamespace` or an init in the image (not run) | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| restart | `--restart` | `restart` | the Pod's `restartPolicy` and the Deployment ([doc 09 section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)) | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| health | `HEALTHCHECK` | `healthcheck` | liveness, readiness probes ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)) | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| gentle stop | `--stop-timeout` | `stop_grace_period` | `terminationGracePeriodSeconds` ([doc 09 section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)) | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |

The same locks written as a Pod fragment, checked here **only as YAML** (it parses, and the keys are where the documentation puts them; no cluster was available to apply it):

```
 1  # the same locks written for a Kubernetes Pod (a fragment, not a complete manifest)
 2  # validated here only as YAML, never applied to a cluster: no Kubernetes was available
 3  apiVersion: v1
 4  kind: Pod
 5  metadata:
 6    name: accounts-api-hardened-example
 7  spec:
 8    securityContext:
 9      runAsNonRoot: true
10      runAsUser: 10001
11      runAsGroup: 10001
12      seccompProfile:
13        type: RuntimeDefault
14    containers:
15      - name: accounts-api
16        image: accounts-api:1.0-hardened
17        securityContext:
18          allowPrivilegeEscalation: false
19          readOnlyRootFilesystem: true
20          capabilities:
21            drop: ["ALL"]
22        resources:
23          limits:
24            memory: 256Mi
25            cpu: "1"
26        volumeMounts:
27          - name: tmp
28            mountPath: /tmp
29          - name: data
30            mountPath: /data
31    volumes:
32      - name: tmp
33        emptyDir:
34          medium: Memory
35          sizeLimit: 16Mi
36      - name: data
37        emptyDir: {}
```

**What each part does:**

- Lines 8 to 13 are Pod-level settings: the user and group numbers, `runAsNonRoot: true` (according to the Kubernetes documentation, the container is **refused** if it would run as root, which is why [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) wanted a **number**, not a name) and the default seccomp profile.
- Lines 17 to 21 are the container's own locks: no privilege escalation, a read-only root and all capabilities dropped. Lines 22 to 25 are the memory and processor limits.
- Lines 26 to 30 mount the two writable places, and lines 31 to 37 define them as `emptyDir` volumes (a folder that lives as long as the Pod), the first kept in memory with a 16 MiB size limit like the tmpfs.

```
# the Kubernetes fragment is only checked as YAML here: does it parse, and are the hardening keys where Kubernetes expects them?
$ python3 -c "..."  (loads files/securitycontext.yaml with PyYAML and prints the values)
parsed ok: kind = Pod
pod securityContext: {'runAsNonRoot': True, 'runAsUser': 10001, 'runAsGroup': 10001, 'seccompProfile': {'type': 'RuntimeDefault'}}
container securityContext: {'allowPrivilegeEscalation': False, 'readOnlyRootFilesystem': True, 'capabilities': {'drop': ['ALL']}}
memory limit: 256Mi  mounts: ['/tmp', '/data']

# what differs between the Dockerfile that was run (offline stand-in) and the one for a machine with internet
$ diff Dockerfile.hardened.offline Dockerfile.hardened | grep "^[<>]" | cut -c1-110
< # the hardened Accounts API, the version that was built and run in this session
< # stand-in base image pybase:2, the real project line is: FROM python:3.13-slim AS builder
< FROM pybase:2 AS builder
> # the hardened Accounts API for a machine with internet. NOT run in this session: the machine could not reac
> # Dockerfile.hardened.offline is the same file with the stand-in base and the local wheels folder, and that 
> # pin the base to a tag now, and to a digest (FROM python:3.13-slim@sha256:...) once your pipeline records i
> FROM python:3.13-slim AS builder
< # wheels folder replaces the download from pypi, used because the build had no internet
< COPY wheels /wheels
< RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /instal
> RUN pip install --no-cache-dir --prefix=/install -r requirements.txt
< # final image starts clean, nothing from the builder except /install
< FROM pybase:2
> FROM python:3.13-slim
< # a user and a group with fixed numbers, written by hand because the stand-in base has no useradd
< # the real project lines are: RUN groupadd --system --gid 10001 app && useradd --system --uid 10001 --gid ap
< RUN echo "app:x:10001:10001:accounts api:/nonexistent:/usr/sbin/nologin" >> /etc/passwd \
<  && echo "app:x:10001:" >> /etc/group \
<  && python3 -c "import os; os.chmod('/tmp', 0o1777)"
> RUN groupadd --system --gid 10001 app \
>  && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app
< RUN python3 -c "import os; os.mkdir('/data'); os.chown('/data', 10001, 10001); \
< [os.symlink('/data/' + n, '/code/' + n) for n in ('transfer_audit.log', 'payment_receipts.log')]"
< COPY --from=builder /install /usr/local/lib/python3.13/site-packages
< # the code stays owned by root and is only readable by the app user: a bug cannot rewrite the code
> RUN mkdir /data && chown 10001:10001 /data \
>  && ln -s /data/transfer_audit.log /code/transfer_audit.log \
>  && ln -s /data/payment_receipts.log /code/payment_receipts.log
> COPY --from=builder /install /usr/local
> # the code stays owned by root and is only readable by the app user
< LABEL org.opencontainers.image.title="accounts-api hardened" \
<       org.opencontainers.image.description="Accounts API, non-root, read-only friendly, secrets from files"
> LABEL org.opencontainers.image.title="accounts-api hardened"
< # uid and gid both given, so the group is 10001 and not 0 (the doc 02 finding about USER 1000)
< # the entrypoint reads NAME_FILE variables, then starts the command with exec so uvicorn is process 1
```

**How to read this output:** the first part shows that the fragment parses and prints the hardening keys back, which proves the YAML is well formed and nothing more. The second part is the real difference between the Dockerfile that was **built and run** here (stand-in base and local wheels) and the one written for a machine with internet (`FROM python:3.13-slim`, `pip install` from the package index, `groupadd` and `useradd`): only the base image, the package install, the user creation and some comments differ, the lines that matter for security are the same. The internet version was **not** run.

**7. What this setup still does not do.** Honest limits: the database container is not hardened (it still runs as its own user with a plain password variable, and has a writable volume as it must); the image is **not scanned** by an image scanner here ([section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)); the secret files need a host `chown`; the base image is a tag, not a digest ([section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)); and the whole thing is one machine, with no encryption of the secrets at rest. None of these is hidden by the locks that are there; they are the next items of the list.

### Connecting back

The simple version said the finished setup is the whole lock set plus proof that the app still works. The proof is in the runs: every stored setting (block one), the kernel's own numbers (zero capabilities, `NoNewPrivs 1`), the writes that fail and the two that work, six 2xx requests and a background audit write that reached `/data`, no secret value in the stored configuration, and a real crash (`kill -9`) that the restart policy repaired. The shop owner's morning walk-in is the smoke test; the two failed first starts are the first customer discovering that a door was locked from the inside.

---

## 10. Every helper file of this doc, in full

### Simple version

The hardening work of this doc used a handful of small files that were only mentioned by name in the sections that ran them: the real Dockerfile, the two ignore files, the made-up secret, and twelve tiny helper programs that poke at the container and print what the kernel answers. This section shows every one of them complete, with its path, and says what each line does and in which section it was used. After reading it you can recreate the folder `docker/hardened/` from this doc alone. The files that are already shown in full in their own sections (`Dockerfile.hardened.offline`, `compose.hardened.yaml`, `entrypoint.py` and the other helpers) are not repeated.

### Real-life example

After the locks were fitted to the house (doors, a fuse box, a key safe), the workshop kept a drawer of small testers: a tester that tries every door, a meter that counts how long a job took, a thing that fills the bin until it is full. The drawer is opened here and each tester is laid out and explained, because a tester you cannot read is a tester you cannot trust.

### Real-world use case

Teams that harden an image keep this kind of probe next to the Dockerfile: a smoke test that proves the app still works after the locks went on, a probe that shows which system calls and capabilities are really blocked, and a limit tester that proves a memory, CPU or process limit does what the file says. They are small on purpose, so a reviewer can read them in a minute.

### Technical deep dive

All files are under `docker/hardened/` of [section 1](05%20docker%20security%20and%20production_1.md#1-what-doc-05-adds-and-where-it-lives-the-folder-after-doc-05). Lines are counted from 1 at the top of each file. Nothing here is run again: the outputs are in the sections named under each file.

**1. `docker/hardened/Dockerfile.hardened` is the real hardened Dockerfile, written for a machine with internet.** It was not run here; [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) shows `Dockerfile.hardened.offline`, the file that was built and run, which differs only in the base image and in installing from a local folder of wheel files.

```
# the hardened Accounts API for a machine with internet. NOT run in this session: the machine could not reach docker hub.
# Dockerfile.hardened.offline is the same file with the stand-in base and the local wheels folder, and that one was built and run.
# pin the base to a tag now, and to a digest (FROM python:3.13-slim@sha256:...) once your pipeline records it
FROM python:3.13-slim AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.13-slim
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

WORKDIR /code
# the app writes two log files next to its code (relative paths). /code stays read only for the app user,
# so each file is a link into /data, the one folder the app user owns (mount a volume there)
RUN mkdir /data && chown 10001:10001 /data \
 && ln -s /data/transfer_audit.log /code/transfer_audit.log \
 && ln -s /data/payment_receipts.log /code/payment_receipts.log
COPY --from=builder /install /usr/local
# the code stays owned by root and is only readable by the app user
COPY app ./app
COPY entrypoint.py /usr/local/bin/entrypoint.py

LABEL org.opencontainers.image.title="accounts-api hardened"
EXPOSE 8000
USER 10001:10001
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
ENTRYPOINT ["python3", "/usr/local/bin/entrypoint.py"]
CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each line does:**

- Lines 1 to 3 are comments: this is the version for a machine with internet; the offline file is its twin; pin the base to a tag now and to a digest later ([section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)).
- Line 4 starts the build stage from `python:3.13-slim`; line 5 sets its working folder; line 6 copies the pinned package list; line 7 installs the packages into `/install` without pip's cache.
- Line 9 starts the final image from the same base. Lines 10 and 11 set two Python variables (output is not buffered; no `.pyc` files are written).
- Lines 13 and 14 create a group and a user named `app` with the fixed number 10001: `--system` makes a service account, `--no-create-home` skips a home folder, and `/usr/sbin/nologin` means nobody can log in as it.
- Line 16 sets the working folder `/code`.
- Lines 17 and 18 are comments: the app writes two log files next to its code, but `/code` is read-only for the app user, so each file becomes a link into `/data`.
- Lines 19 to 21 create `/data`, give it to uid 10001, and create the two links `transfer_audit.log` and `payment_receipts.log` in `/code` that point into `/data`. A volume mounted on `/data` is then the only place the app can write ([section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)).
- Line 22 copies the installed packages from the build stage. Line 23 is a comment: the code stays owned by root and readable by the app user, so the app cannot change its own code.
- Line 24 copies the app code; line 25 copies the entry script that turns `*_FILE` settings into values ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).
- Line 27 adds a label with the image title; line 28 documents port 8000.
- Line 29 switches to the user 10001 and group 10001 for everything that follows, including the running program.
- Lines 30 and 31 are the health check, the same as in [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line).
- Line 32 makes `entrypoint.py` the entry point; line 33 is its default argument list, the uvicorn command.

**2. `docker/hardened/.dockerignore` keeps these files out of the build context.** The context is this folder; the file stops secrets and test files from being sent to the builder or copied into a layer ([doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build)).

```
.env
*.log
__pycache__/
*.pyc
tests/
Dockerfile*
compose*.yaml
secrets/
.dockerignore
```

**What each line does:**

- Line 1 excludes `.env` files; line 2 excludes logs; lines 3 and 4 exclude Python cache folders and compiled files.
- Line 5 excludes a `tests/` folder.
- Line 6 excludes every `Dockerfile*` and line 7 every `compose*.yaml`: build recipes are not part of an image.
- Line 8 excludes the `secrets/` folder: the most important line of the file, because a secret that enters the context can end up in a layer ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).
- Line 9 excludes `.dockerignore` itself.

**3. `docker/hardened/secrets/.gitignore` keeps real secret files out of git.**

```
# real secret files live here, named without .example, and are never committed
*.txt
```

**What each line does:**

- Line 1 is a comment: real secret files live here, named without `.example`, and are never committed.
- Line 2 ignores every `.txt` file in the folder. The `.example` files end in `.example`, not `.txt`, so they are committed.

**4. `docker/hardened/secrets/secret_key.txt.example` and `secret_key.txt` hold a made-up signing key.** Both files have the same one line, and the value is **made up for this doc**: a test value, never a real credential. The `.example` file is the one that would be committed; `secret_key.txt` has the same content and is the file the runs read: it is mounted into the container as `/run/secrets/secret_key` ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)). Nothing real is ever put in files like these.

```
secret-key-made-up-for-the-doc-0123456789abcdef
```

```
secret-key-made-up-for-the-doc-0123456789abcdef
```

**What each line does:**

- Line 1 of each file is the whole secret: one line of text with no quotes and no name. The program reads the file and uses its content as the value of `SECRET_KEY`. The entry point strips the line ending when it reads the file ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).

**5. `docker/hardened/tools/smoke_test.py` is a short real conversation with the API.** It proves that the hardened container still does its job. Used in [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) and [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do); it runs on the host and talks to the published port.

```
"""
smoke_test.py: a short real conversation with the Accounts API, using only the standard library.

usage: python3 smoke_test.py BASE_URL API_KEY
steps: register a user, log in, create two accounts, move money, read an account back
the user name and the password are made up, and a new user name is used on every run
"""
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

base, api_key = sys.argv[1], sys.argv[2]
user = f"smoke{int(time.time())}"


def call(method, path, body=None, headers=None, form=False):
    data = None
    headers = dict(headers or {})
    if body is not None:
        data = urllib.parse.urlencode(body).encode() if form else json.dumps(body).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
    request = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return response.status, json.loads(response.read() or b"null")
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or b"null")


status, body = call("POST", "/register", {"username": user, "password": "pw-not-real-123"})
print("register    ", status, body)
status, body = call("POST", "/token", {"username": user, "password": "pw-not-real-123"}, form=True)
print("login       ", status, "token received:", "access_token" in body)
auth = {"Authorization": "Bearer " + body["access_token"]}
status, first = call("POST", "/accounts", {"holder": "Asha", "balance": 100}, auth)
print("account 1   ", status, first)
status, second = call("POST", "/accounts", {"holder": "Ravi", "balance": 20}, auth)
print("account 2   ", status, second)
status, body = call("POST", "/transfers", {"from_account_id": first["id"], "to_account_id": second["id"], "amount": 25},
                    {"X-API-Key": api_key})
print("transfer    ", status, body)
status, body = call("GET", f"/accounts/{second['id']}")
print("read back   ", status, body)
```

**What each line does:**

- Lines 1 to 7 are a docstring (the text between triple quotes): what the file is for, how to run it (`python3 smoke_test.py BASE_URL API_KEY`), and the steps.
- Lines 8 to 13 import only standard modules: `json`, `sys`, `time`, and the URL tools.
- Line 15 reads the base URL and the API key from the command line.
- Line 16 makes a new user name from the clock (`smoke` plus the seconds), so each run registers a new user.
- Lines 19 to 30 define `call`: it builds a request (a JSON body or a form-encoded body when `form=True`), sends it with a 10-second limit, and returns the status number and the decoded answer. An HTTP error such as 401 is caught and returned the same way, so a failure is printed and not raised.
- Lines 33 and 34 register the user (the password is made up). Lines 35 and 36 log in with the form format the token route expects, and print whether a token arrived.
- Line 37 builds the `Authorization: Bearer ...` header from the token.
- Lines 38 to 41 create two accounts, Asha with 100 and Ravi with 20.
- Lines 42 to 44 move 25 from the first to the second; this route needs the `X-API-Key` header, not the token.
- Lines 45 and 46 read the second account back and print it.

**6. `docker/hardened/tools/check_token.py` proves which signing key the running API uses.** Used in [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do). It needs the PyJWT package on the machine that runs it (`pip install PyJWT`).

```
"""
check_token.py: prove which signing key a running Accounts API really uses.

usage: python3 check_token.py BASE_URL KEY_TO_TEST
steps: log in as a user (made-up name and password), then try to verify the token with the key given
the app signs its login tokens with SECRET_KEY, so only the right key verifies the token
"""
import json
import sys
import time
import urllib.parse
import urllib.request

import jwt

base, key = sys.argv[1], sys.argv[2]
user = f"check{int(time.time())}"


def post(path, body, form=False):
    data = urllib.parse.urlencode(body).encode() if form else json.dumps(body).encode()
    ctype = "application/x-www-form-urlencoded" if form else "application/json"
    request = urllib.request.Request(base + path, data=data, headers={"Content-Type": ctype})
    return json.loads(urllib.request.urlopen(request, timeout=10).read())


post("/register", {"username": user, "password": "pw-not-real-123"})
token = post("/token", {"username": user, "password": "pw-not-real-123"}, form=True)["access_token"]
try:
    claims = jwt.decode(token, key, algorithms=["HS256"])
    print("token verified with the key you gave: sub =", claims["sub"])
except jwt.InvalidSignatureError:
    print("token does NOT verify with the key you gave")
```

**What each line does:**

- Lines 1 to 7 are the docstring: log in as a user, then try to verify the token with a key given on the command line; only the key the app signs with can do it.
- Lines 8 to 14 import the standard modules and `jwt`.
- Line 16 takes the base URL and the key to test; line 17 makes a new user name from the clock.
- Lines 20 to 24 define `post`: it sends a JSON body, or a form body when `form=True`, and returns the decoded answer.
- Line 27 registers the user; line 28 logs in and keeps the `access_token`.
- Lines 29 to 33 try to decode the token with the key given and the algorithm `HS256`. If the signature matches, line 31 prints the user name from the token; if not, `InvalidSignatureError` is caught and line 33 says it does not verify.

**7. `docker/hardened/tools/mounts.py` prints the file system type and flags of two mount points.** Used in [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) and [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) to show `ro` on `/` and `noexec,nosuid` on a `--tmpfs /tmp`.

```
# print the file system type and the plain flags (without the long path options) of two mount points
for line in open("/proc/mounts"):
    device, point, kind, options = line.split()[:4]
    if point in ("/", "/tmp"):
        flags = [o for o in options.split(",") if "=" not in o]
        print(point, kind, ",".join(flags))
```

**What each line does:**

- Line 1 is a comment. Line 2 loops over the lines of `/proc/mounts`, the kernel's list of mounted file systems.
- Line 3 takes the first four fields of a line: the device, the mount point, the type and the option list.
- Line 4 keeps only the root `/` and `/tmp`.
- Line 5 splits the options at commas and drops those with an `=` in them (the long path options of the container's layered file system), leaving the plain flags such as `ro`, `nosuid`, `noexec`.
- Line 6 prints the point, the type and the flags.

**8. `docker/hardened/tools/capprobe.py` tries five things that need a capability.** Used in [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges): it was run as root with the default capabilities (four of the five work, setting the clock fails) and again with capabilities dropped.

```
# try five things that need a capability, and print ok or the error
import os
import socket
import time


def attempt(label, fn):
    try:
        fn()
        print(f"{label}: ok")
    except OSError as exc:
        print(f"{label}: {type(exc).__name__}: {exc.strerror}")


attempt("chown a file to uid 1234 (CHOWN)", lambda: os.chown("/etc/passwd", 1234, 1234))
attempt("open a raw network socket (NET_RAW)", lambda: socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_ICMP))
attempt("create a device file (MKNOD)", lambda: os.mknod("/tmp/null2", 0o600 | 0o020000, os.makedev(1, 3)))
attempt("set the system clock (SYS_TIME)", lambda: time.clock_settime(time.CLOCK_REALTIME, time.time()))
# chroot last: it changes what the path /tmp means for every later line
attempt("change the root folder with chroot (SYS_CHROOT)", lambda: os.chroot("/tmp"))
```

**What each line does:**

- Lines 1 to 4 are a comment and the imports.
- Lines 7 to 12 define `attempt`: it calls the function it is given; if no error happens it prints `ok`, otherwise it prints the error name and the kernel's message.
- Line 15 tries to give `/etc/passwd` to user 1234 (needs `CHOWN`).
- Line 16 opens a raw network socket for ICMP (needs `NET_RAW`, the one `ping` uses).
- Line 17 creates a character device file `/tmp/null2` with the numbers 1 and 3 (the numbers of `/dev/null`; needs `MKNOD`).
- Line 18 sets the system clock to the time it just read (needs `SYS_TIME`; the clock is not really changed, because it is the same time).
- Line 19 is a comment: chroot goes last because it changes what `/tmp` means for any later line.
- Line 20 changes the root folder to `/tmp` (needs `SYS_CHROOT`).

**9. `docker/hardened/tools/seccomp_probe.py` calls three system calls directly.** Used in [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) to show the default seccomp filter at work (this machine is x86-64, which the call numbers below belong to).

```
# call three system calls directly, and print what the kernel answers
import ctypes
import errno
import os

libc = ctypes.CDLL(None, use_errno=True)
SYS_KEYCTL, SYS_ADD_KEY, SYS_REBOOT = 250, 248, 169


def call(label, number, *args):
    ctypes.set_errno(0)
    result = libc.syscall(number, *args)
    code = ctypes.get_errno()
    answer = "no error" if result != -1 else f"error {code} {errno.errorcode.get(code, '?')} ({os.strerror(code)})"
    print(f"{label}: {answer}")


# keyctl(KEYCTL_GET_KEYRING_ID, KEY_SPEC_SESSION_KEYRING): asks for the id of the session keyring
call("keyctl  (kernel key store)", SYS_KEYCTL, 0, ctypes.c_long(-3), 0)
# add_key with an empty type: a harmless call that is rejected for a different reason when it is allowed to run
call("add_key (kernel key store)", SYS_ADD_KEY, 0, 0, 0, 0, 0)
# reboot with a zero magic number: the kernel refuses it for lack of the SYS_BOOT capability, with or without seccomp
call("reboot  (needs SYS_BOOT)  ", SYS_REBOOT, 0, 0, 0, 0)
```

**What each line does:**

- Line 1 is a comment. Lines 2 to 4 import `ctypes` (calls C functions), `errno` (error names) and `os`.
- Line 6 loads the C library of the running process; `use_errno=True` lets Python read the kernel's error number afterwards.
- Line 7 names the numbers of three system calls on x86-64 Linux: `keyctl` 250, `add_key` 248 and `reboot` 169.
- Lines 10 to 15 define `call`: it clears the error number (line 11), makes the raw system call (line 12), reads the error number (line 13), builds the answer text (line 14: `no error`, or the number, name and text of the error) and prints it (line 15).
- Lines 18 and 19: `keyctl` asks for the id of the session keyring.
- Lines 20 and 21: `add_key` with empty arguments; when the call is allowed to run, the kernel rejects it for a different reason (bad address), which proves the filter was not the cause.
- Lines 22 and 23: `reboot` with a zero magic number; the kernel refuses it for lack of the capability `SYS_BOOT`, with or without seccomp.

**10. `docker/hardened/tools/burn.py` does a fixed amount of work and shows how often the kernel paused the container.** Used in [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) with `--cpus` set low.

```
# do a fixed amount of work and print how long it took, then show how often the kernel paused the container
import pathlib
import time

start = time.perf_counter()
cpu_start = time.process_time()
total = 0
for number in range(12_000_000):
    total += number * number % 7
elapsed = time.perf_counter() - start
cpu_used = time.process_time() - cpu_start
print(f"wall clock {elapsed:.1f} s, cpu time used {cpu_used:.1f} s")
for line in pathlib.Path("/sys/fs/cgroup/cpu/cpu.stat").read_text().splitlines():
    if line.split()[0] in ("nr_periods", "nr_throttled"):
        print(line)
```

**What each line does:**

- Lines 1 to 3 are a comment and imports. Lines 5 and 6 read the clock and the CPU time at the start.
- Lines 7 to 9 do the work: twelve million rounds of a multiplication and a remainder (`12_000_000` is twelve million; the underscores are only for reading).
- Lines 10 and 11 compute the wall-clock time passed and the CPU time really used.
- Line 12 prints both. With a CPU limit, the wall-clock time is longer than the CPU time, because the kernel pauses the container.
- Lines 13 to 15 read `/sys/fs/cgroup/cpu/cpu.stat` (this engine uses the older cgroup layout, see [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)) and print two lines: `nr_periods` (how many scheduling periods passed) and `nr_throttled` (in how many of them the container was paused).

**11. `docker/hardened/tools/forkers.py` starts child processes until the kernel says no.** Used in [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) with `--pids-limit 20`.

```
# start child processes until the kernel says no, then report how many it allowed
import os
import time

children = []
try:
    for number in range(1, 200):
        pid = os.fork()
        if pid == 0:
            time.sleep(3)
            os._exit(0)
        children.append(pid)
except BlockingIOError as exc:
    print(f"fork number {number} was refused: {exc.strerror} (errno {exc.errno})")
print(f"children started before the refusal: {len(children)}")
for pid in children:
    os.waitpid(pid, 0)
```

**What each line does:**

- Lines 1 to 3 are a comment and imports. Line 5 makes an empty list for the children.
- Lines 6 to 12: a `try` block loops from 1 to 199; `os.fork()` makes a copy of the program. In the copy (`pid == 0`) the program sleeps 3 seconds and ends with `os._exit(0)`; in the original the child's number is saved.
- Lines 13 and 14: when the kernel refuses a new process, Python raises `BlockingIOError`; the loop number and the kernel's message are printed.
- Line 15 prints how many children were started before the refusal.
- Lines 16 and 17 wait for every child to end, so no zombie is left behind.

**12. `docker/hardened/tools/spam.py` writes 300 numbered log lines of about 100 characters.** Used in [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) to compare the default logging (no size limit) with a limited log driver.

```
# write 300 numbered log lines of about 100 characters to stdout
for number in range(300):
    print(f"line {number:04d} " + "x" * 90, flush=True)
```

**What each line does:**

- Line 1 is a comment. Line 2 loops 300 times.
- Line 3 prints `line `, the number padded with zeros to four digits (`0007`), a space and 90 letters `x`, with `flush=True` so each line leaves the program at once. Each line is about 100 characters long.

**13. `docker/hardened/tools/filelogger.py` logs the wrong way and the right way in the same program.** Used in [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies): `docker logs` shows only the stdout lines, and `docker diff` shows the file as a change in the container.

```
# a program that logs the wrong way (to a file inside the container) and the right way (to stdout)
import sys
import time

with open("/tmp/app.log", "a") as handle:
    for number in range(3):
        handle.write(f"to the file: line {number}\n")
        handle.flush()
        print(f"to stdout: line {number}", flush=True)
        time.sleep(0.2)
```

**What each line does:**

- Line 1 is a comment. Lines 2 and 3 import `sys` and `time` (`sys` is not used by the file).
- Line 5 opens `/tmp/app.log` for appending, inside the container.
- Lines 6 to 10 run three times: write a line to the file and flush it to disk (the wrong way: nobody reads that file), print a line to standard output (the right way: Docker collects it), and wait 0.2 seconds.

**14. `docker/hardened/tools/psz.py` lists processes with their state, to find zombies.** Used in [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies): without `--init` a finished child stays as a zombie, state `Z`.

```
# list processes with their state letter (Z means zombie) by reading /proc
import os

for pid in sorted(int(p) for p in os.listdir("/proc") if p.isdigit()):
    try:
        text = open(f"/proc/{pid}/stat").read()
    except OSError:
        continue
    name = text[text.index("(") + 1:text.rindex(")")]
    state, parent = text[text.rindex(")") + 2:].split()[:2]
    print(f"pid {pid:3} parent {parent:3} state {state}  {name}")
```

**What each line does:**

- Line 1 is a comment. Line 2 imports `os`.
- Line 4 lists the numeric folder names of `/proc` (one per process) in order.
- Lines 5 to 8 read `/proc/<pid>/stat` and skip the process if it ended in the meantime.
- Line 9 takes the program name, which sits between the first `(` and the last `)`.
- Line 10 takes what follows the closing bracket: the first field is the state letter (`S` sleeping, `R` running, `Z` zombie), the second is the parent's number.
- Line 11 prints the number, the parent, the state and the name.

**15. `docker/hardened/tools/sleeper.py` is a program with no signal handler that just waits.** Used in [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies): as process 1 it ignores the stop signal, so `docker stop` waits for its whole timeout and then kills it.

```
# a program with no signal handler that just waits
import os
import time

print("sleeper started as process", os.getpid(), flush=True)
time.sleep(600)
```

**What each line does:**

- Line 1 is a comment. Lines 2 and 3 import `os` and `time`.
- Line 5 prints its own process number, with `flush=True` so the line reaches the log at once.
- Line 6 sleeps 600 seconds. It never installs a handler for the stop signal, which is the point of the test.

**16. `docker/hardened/tools/inspect_hardening.sh` prints the hardening settings Docker stored for one container.** Used in [section 9](#9-the-hardened-accounts-api-image-and-compose-file) on the container started with `compose.hardened.yaml`. It is a shell file with one `docker inspect` command: the text in quotes is a Go template, in which `{{.Name}}` pieces are replaced by values of the container's JSON.

```
# print the hardening settings docker stored for one container
c=$1
docker inspect "$c" --format 'user              {{.Config.User}}
read-only root    {{.HostConfig.ReadonlyRootfs}}
tmpfs             {{.HostConfig.Tmpfs}}
cap_drop          {{.HostConfig.CapDrop}}
cap_add           {{.HostConfig.CapAdd}}
security_opt      {{.HostConfig.SecurityOpt}}
memory            {{.HostConfig.Memory}} bytes (swap {{.HostConfig.MemorySwap}})
cpus (nano)       {{.HostConfig.NanoCpus}}
pids limit        {{.HostConfig.PidsLimit}}
init              {{.HostConfig.Init}}
restart policy    {{.HostConfig.RestartPolicy.Name}}
log driver        {{.HostConfig.LogConfig.Type}} {{.HostConfig.LogConfig.Config}}
stop timeout      {{.Config.StopTimeout}}
health            {{.State.Health.Status}}'
```

**What each line does:**

- Line 1 is a comment. Line 2 saves the first argument (the container name) in `c`.
- Line 3 runs `docker inspect` on the container with a format text, and prints the user it runs as. Lines 4 to 16 continue the same quoted text, one setting per line: read-only root file system, tmpfs mounts, dropped and added capabilities, security options, the memory limit and swap, the CPU limit (in billionths of a CPU), the process limit, whether an init process is used, the restart policy, the log driver and its options, the stop timeout, and the health status. The last line closes the quote.

### Connecting back

The simple version said the drawer holds testers you can read. The Dockerfile is the house itself, the two ignore files keep secrets out of the build and out of git, the made-up key is the one safe key, and the twelve small programs are the testers: one tries every door (`capprobe.py`), one asks the kernel questions (`seccomp_probe.py`), one counts a job (`burn.py`), one fills the bin (`forkers.py`, `spam.py`), and so on. Every lock of this doc was proved with one of them, and every one is now on the page in full.

---

## 11. How the output in this doc was actually captured

### Simple version

Everything with a command and an output in this doc was run for real on the cloud workspace that wrote it, on a real Docker engine. Two images stood in for the real ones because Docker Hub cannot be reached from there. Two things are labelled **samples** (an image scanner report and the Kubernetes security settings, which were checked only as YAML), and a few things were **not run** at all. Each one is named below.

### Real-life example

A test kitchen that cooks every recipe it describes, uses a stand-in ingredient where the real one is not on the shelf and says so, copies one dish photo from a cookbook with the cookbook's name under it, and lists the dishes it described without cooking.

### Real-world use case

A reader who copies a command from a doc needs to know whether it was proven. A reviewer needs to know which claims rest on a run and which on documentation. This section is that list.

### Technical deep dive: what was run, and what was not

**1. The environment.** Docker engine 29.10.2 with the Compose plugin, on a shared Linux machine with 2 processor cores, used by several agents earlier and by this one alone during the last parts. **cgroup version 1** is in use (so the kernel files in [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) have the version 1 names). All names created carry the prefix `d05-` (containers, networks, volumes, images, the Compose project `d05-accounts`, practice names `d05p-`), and host ports are in the range 20500 to 20599 (20500 for the API). The engine was restarted twice by someone else during the work, so the setup of [section 9](#9-the-hardened-accounts-api-image-and-compose-file) was started again before its crash test, and the earlier captures were not repeated.

**2. What ran for real** (each has its output in this doc):

| what | where |
|---|---|
| root against user 10001 on a protected host file; `USER 1000` giving group 0; the group fix; `/tmp` permissions; ports below 1024 | [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) |
| the non-root move that broke the background audit log, `docker diff`, the links fix; volume owners | [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) |
| read-only file system, tmpfs flags and size limit, `noexec`; capability masks (default, hardened user, dropped, added, privileged); five capability effects; the setuid test with and without `no-new-privileges`; the seccomp probe | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| memory, CPU and pids limits with their endings; `docker stats` against the kernel files; `docker update` | [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| three bad secret placements, the build secret mount, the file secret with its permission failure, the token check, the key-length warning | [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) |
| `pip-audit` on the pinned list and on the installed packages, with a control and the JSON form; the package inventory | [section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report) |
| digests, the moved tag, the three `FROM` styles, pip hashes (good and wrong) | [section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) |
| log drivers, log reading, file against stdout, rotation, restart policies, health without restart, zombies, signals, graceful stop, kill against stop | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| the hardened Compose start (two failures, then success), inspect, kernel status, write tests, six requests, audit file, crash restart, stop | [section 9](#9-the-hardened-accounts-api-image-and-compose-file) |
| the eight practice questions, printed by `docs/05/practice/gen.py` | the practice file ([section 12](#12-interview-questions-and-practice-questions)) |

**3. What was a stand-in.**

| stand-in | real equivalent | what changes |
|---|---|---|
| `pybase:2` (Python 3.13 files imported with `docker import`) | `python:3.13-slim` | no operating system package database and no `/etc/os-release` ([section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)); no `useradd` (the user is written into `/etc/passwd` by hand); no pip (pip runs from a wheel); `/tmp` not mode 1777 at first ([section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)) |
| `pgbase:1` | `postgres:16` | no `POSTGRES_PASSWORD_FILE`, so the database password stayed a plain variable ([section 9](#9-the-hardened-accounts-api-image-and-compose-file)) |
| the wheels in `shared/accounts-ctx/wheels` | `pip install` from the package index | same packages and versions; `Dockerfile.hardened.offline` is the file that ran |
| a small base `d05-base:stable` that prints its release | a maintainer moving a tag on a real registry | the move was simulated locally ([section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)) |
| digests of local images | digests of pushed images | local digest equals the image ID here; a registry's digest is of the stored manifest and was not tested |

**4. Labelled samples (not run here).** One: the image scanner report in [section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report) is a **sample from the Trivy documentation**, <https://trivy.dev/dev/docs/configuration/reporting>, redrawn as plain text with the titles shortened; it was not run, because no scanner could be installed. Two: the Kubernetes column of the table in [section 9](#9-the-hardened-accounts-api-image-and-compose-file) and the Pod fragment are from the Kubernetes documentation's names for the settings; the fragment was only parsed as YAML (no cluster).

**5. Not run at all.**

- The real `python:3.13-slim` Dockerfile (`Dockerfile.hardened`): no internet. Only the difference to the run one was printed.
- Trivy, Grype, Docker Scout and any scan of a whole image.
- `pip-compile --generate-hashes`, an update bot for pinned digests, Docker's `--restart always` behaviour after a **daemon restart** (the shared engine must not be restarted), `POSTGRES_PASSWORD_FILE`, cgroup version 2 file names, a push to a registry.
- Anything on a user's laptop, and any real Kubernetes cluster.

**6. Surprises kept, because they teach.**

- Doc 02's `USER 1000` gave **group 0**; the fix is `USER 10001:10001` with a real group ([section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)).
- A non-root move broke an app **silently**: all requests succeeded and only the log showed the `PermissionError` ([section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)).
- Ports below 1024 could be bound by a normal user with **no** capabilities, because this engine sets `ip_unprivileged_port_start` to 0 inside containers ([section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)).
- The privileged container showed **40** capabilities, not 41; the cause was not found ([section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)).
- `reboot` returned `EPERM` with and without the seccomp filter: two locks overlap ([section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)).
- A container killed for memory prints **nothing** and is explained only by `docker inspect` ([section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)).
- A deleted file is still in the layer ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)); a 19-character signing key made the JWT library warn ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).
- Docker leaves an **unhealthy** container running ([section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)), and `docker kill` is **not** a crash test: a policy does not restart it, a host `kill -9` does ([section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies), [section 9](#9-the-hardened-accounts-api-image-and-compose-file)).
- A stop through `docker-init` ended with exit code 143 where the same app without it ended with 0 ([section 9](#9-the-hardened-accounts-api-image-and-compose-file)); the cause was not investigated.

**7. Cleanup.** At the end the containers, networks, volumes and images with the `d05-` prefix were removed with filters; the shared images (`pybase:2`, `pgbase:1`, `accounts-api:1.0` and the others) were left alone.

### Connecting back

The simple version said that most of the doc was run, two images were stand-ins, one table and one scanner report are samples, and some things were not run. The sections above list each in its own row, with the section that holds the output. A claim in this doc that is not in the first table is either a stand-in (third table), a sample (fourth) or explained as not run (fifth).

---

## 12. Interview questions and practice questions

### Simple version

Questions that an interviewer may ask about securing and running Docker containers, each with a short answer to say aloud and a link to the section that proves it. At the end, eight solved practice questions you can run on your own machine.

### Real-life example

Flash cards again: the question on the front, a two-line answer on the back, and a page number in the corner.

### Real-world use case

Security questions come in two shapes: "list the steps to harden a container" (answer with the table of [section 9](#9-the-hardened-accounts-api-image-and-compose-file)) and "a container was compromised or died, what do you check?" (answer with the evidence you read: `docker inspect`, `docker logs`, the exit code).

### Technical deep dive: the questions

**1. Why should a container not run as root?** Root inside a container has user number 0, the same as root on the host; a bug that takes over the program, or a mounted host folder, then has root's power. Use a normal user with fixed numbers (`USER 10001:10001`). → [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)

**2. What does `USER 1000` give you, and what is better?** The user 1000 but group **0** (root), unless the image defines a group. Give both numbers and create the user and group in the image. → [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) and [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)

**3. Which files should the application user be able to write?** Only what it must: a tmpfs for `/tmp` and a volume for data. The code should be owned by root and read-only to the user. Find the write places with `docker diff`. → [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)

**4. What does `--read-only` do?** It mounts the container's root file system read-only, even for root; add `--tmpfs` or volumes for the places that must be writable. It stops dropped tools and edited config. → [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)

**5. What are Linux capabilities, and what is the best-practice setting?** Root's power split into about 40 named rights; a container gets 14 by default. Drop all (`--cap-drop ALL`), add back only what you proved you need. → [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)

**6. What is `no-new-privileges`?** A kernel flag that stops a process and its children from gaining rights through a setuid file or similar. In the run, a setuid Python turned user 10001 into root until the flag was set. → [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)

**7. What is seccomp?** A filter on the system calls a container may make; Docker applies a default profile that blocks dangerous ones. `privileged` switches it off. → [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)

**8. How do you limit a container, and what happens at each limit?** `--memory` (killed, exit 137, `OOMKilled`), `--cpus` (throttled, slower, not killed), `--pids-limit` (new processes refused). Set them from measurements. → [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)

**9. Why is `ENV PASSWORD=...` in a Dockerfile wrong, and what about a file you delete afterwards?** Both stay in the image: the `ENV` in `inspect` and `history`, the deleted file in its layer. Use a run-time secret (file mount, store) and, for builds, a BuildKit secret mount. → [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)

**10. Is `docker run -e SECRET=...` safe?** Better than baking in, but `docker inspect` and `/proc/1/environ` show it. A mounted file keeps it out of `inspect`; the program can still read it. → [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)

**11. How do you check an image for known vulnerabilities, and how do you read the report?** A scanner (Trivy, Grype, Docker Scout; `pip-audit` for Python packages) compares installed names and versions with a database. Read severity, the fixed version and whether the package is used; fail the pipeline on fixable high or critical findings. It cannot see unknown flaws or your own bugs. → [section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)

**12. Tag or digest in `FROM`?** A tag can move (the run printed release 1, then release 2); a digest is a fixed fingerprint. Pin a digest for reproducibility and use an update tool to move it deliberately. Avoid `latest`. → [section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)

**13. How do you make `pip` refuse a changed package?** Put `--hash=sha256:...` next to each version and install with `--require-hashes`. A wrong hash installs nothing. → [section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)

**14. Where should an app log in a container?** To stdout and stderr; Docker (or Kubernetes) collects it. A file inside the container is invisible to `docker logs`. Limit the size with `max-size` and `max-file`, or the log grows without bound. → [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)

**15. What do the restart policies do?** `no` never; `on-failure[:N]` only after a failure; `always` and `unless-stopped` always, even after a clean exit; they differ after a daemon restart. `docker kill` and `docker stop` are not restarted; a crash is. → [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)

**16. Does Docker restart an unhealthy container?** No, it only marks it unhealthy. Kubernetes' liveness probe is what restarts. → [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) and [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)

**17. What is `--init` for, and why does `docker stop` sometimes take ten seconds?** Process 1 must reap orphans and handle signals; a plain program does neither, so SIGTERM is ignored until the timeout and then SIGKILL (exit 137). `--init` puts a tiny init as process 1. Using `exec` in the entrypoint and exec-form `CMD` keeps the app as the signal receiver. → [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) and [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)

**18. List the hardening settings in the Accounts API's Compose file, and their Kubernetes names.** The table in [section 9](#9-the-hardened-accounts-api-image-and-compose-file). → [section 9](#9-the-hardened-accounts-api-image-and-compose-file), [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)

**19. A container is gone and `docker logs` is empty. What do you check?** `docker inspect` for `State.OOMKilled` and `ExitCode` (137 and `true` is a memory kill that leaves no log); then the host log of the daemon. → [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)

**20. Which of these locks would have stopped the secret in the deleted `.env`?** None of the run-time locks: it was in the image layers. Keep secrets out of the build context (`.dockerignore`, [doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build)) and out of layers. → [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)

**The practice file.** `practice/05 docker security and production.sh` holds eight solved questions, each a few commands, a short note, and the real output printed when it was run. They use small images and folders under `/tmp`:

| # | practice question | the idea it practises | section |
|---|---|---|---|
| 1 | who am I inside the container? | root, `--user 10001`, group 0 against `10001:10001` | [section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) |
| 2 | make the root file system read-only and give back one place | `--read-only`, `--tmpfs`, `noexec` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| 3 | drop all capabilities and see what stops working | capability masks, `chown`, `no-new-privileges` | [section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| 4 | what each limit does at its ceiling | memory kill, pids refusal | [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| 5 | where does a secret leak, and where not | `ENV`, `ARG`, build secret mount, `docker history` | [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) |
| 6 | a tag moves, a digest does not | the same experiment as [section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests), with a unique stamp | [section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) |
| 7 | restart policies compared | `no`, `on-failure:2`, `always` on a failing program | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| 8 | the job of process 1 | zombies and `docker stop` time with and without `--init` | [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |

The file's header says which stand-in images to replace on your own machine (`python:3.13-slim` for `pybase:2`). Doc 06 starts the next group, microservices ([doc 06 section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)), and doc 08 begins Kubernetes, which re-implements most of this table ([doc 08 section 1](08%20kubernetes%20fundamentals_1.md#1-what-doc-08-adds-and-where-it-lives-the-folder-after-doc-08)); doc 16 puts the image scan in the pipeline ([doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)).

### Connecting back

The simple version said these are the questions an interviewer may ask, with short answers and links. Each answer points to the run that proves it, so a vague answer can be backed with a specific result: the setuid program that became root, the memory kill with no log line, the deleted file found in its layer, the tag that moved, the zombies that only `--init` collected, the container that `docker kill` did not bring back and `kill -9` did.
