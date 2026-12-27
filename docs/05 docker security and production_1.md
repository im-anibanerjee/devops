# 05 — Docker security and production use, part 1 of 4: the folder, running as a normal user, and locking the container down

This is doc 05 of the devops series, the last of the Docker group. [Doc 01](01%20docker%20fundamentals_1.md) explained what a container is (a process with a limited view and a limited budget), [doc 02](02%20dockerfiles%20and%20images_1.md) showed how to build an image with a Dockerfile, [doc 03](03%20docker%20networking%20and%20volumes_1.md) covered networks and volumes, and [doc 04](04%20docker%20compose_1.md) put the Accounts API and its database into one Compose file. Everything so far made the app **run**. This doc is about making it **safe to leave running**: what a bug or an attacker can do inside a container, how to shrink that, how to keep passwords out of images, how to check an image for known problems, how to fix versions, and what a production platform expects from a container (logs, health, restarts). The Kubernetes docs ([doc 08](08%20kubernetes%20fundamentals_1.md) onward) build on exactly these habits, and each part links forward to where.

Everything here was run for real on the Docker engine (29.10.2) shared with the earlier docs, on the same stand-in images: `pybase:2` for `python:3.13-slim`, `pgbase:1` for `postgres:16` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) and [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) explain them). The Accounts API image `accounts-api:1.0` is the one from doc 02; this doc builds a **hardened** version of it, `accounts-api:1.0-hardened` (built here under the name `d05-accounts-api:1.0-hardened`, because everything this doc created on the shared engine carries the prefix `d05-`). Three things were **not** run and are labelled where they appear: the real `python:3.13-slim` Dockerfile, the image scanners Trivy and Grype (no scanner could be installed here, so their output is a documentation sample), and any Kubernetes object. The `pip-audit` scanner for Python packages was installed and run for real.

This is part 1 of 4. It covers the folder after doc 05 ([section 1](#1-what-doc-05-adds-and-where-it-lives-the-folder-after-doc-05)), running as a normal user instead of root ([section 2](#2-running-as-a-non-root-user)), and the other run-time locks: a read-only file system, Linux capabilities, `no-new-privileges` and the default seccomp filter ([section 3](#3-read-only-file-systems-capabilities-and-no-new-privileges)). Part 2 covers resource limits and secrets. Part 3 covers image scanning, pinning and what production expects. Part 4 puts everything into the hardened image and compose file, lists how the output was captured, and has the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 05 add to the devops folder? → [section 1](#1-what-doc-05-adds-and-where-it-lives-the-folder-after-doc-05)
- Why is running as root inside a container a problem, and how do I run as a normal user? What breaks when I do? → [section 2](#2-running-as-a-non-root-user)
- Why did `USER 1000` give group 0 in doc 02, and how do I avoid it? → [section 2](#2-running-as-a-non-root-user)
- What are Linux capabilities, and what does `--cap-drop ALL` really remove? → [section 3](#3-read-only-file-systems-capabilities-and-no-new-privileges)
- What does `--read-only` do, and how do I give the app a place to write? → [section 3](#3-read-only-file-systems-capabilities-and-no-new-privileges)
- What is `no-new-privileges`, and what is seccomp? → [section 3](#3-read-only-file-systems-capabilities-and-no-new-privileges)
- How do I limit memory, CPU and the number of processes, and what does each limit do when it is reached? → [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)
- Why are `ENV`, `ARG` and a deleted file all wrong places for a password, and what is right? → [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)
- How do I scan an image or a package list for known vulnerabilities, and how do I read the report? → [section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)
- Tag or digest: which one do I pin, and why is `latest` a risk? → [section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)
- What does production expect: logs, health checks, restart policies, one process, `--init`? → [section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)
- What does the finished hardened Accounts API look like, and does it still work? → [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)
- Which parts were run for real, and what are the interview questions? → [section 11](05%20docker%20security%20and%20production_4.md#11-how-the-output-in-this-doc-was-actually-captured) and [section 12](05%20docker%20security%20and%20production_4.md#12-interview-questions-and-practice-questions)

---

## 1. What doc 05 adds, and where it lives: the folder after doc 05

### Simple version

Doc 05 adds **four doc files** (this doc is split in four parts), **seven diagrams**, **one practice file** with eight solved questions, and one new folder, `docker/hardened/`. That folder holds the hardened version of the Accounts API image (two Dockerfiles, a small entrypoint script), a Compose file that adds the hardened settings on top of the one from doc 04, example secret files, and a `tools/` folder with the small scripts that made the proofs in this doc.

### Real-life example

A house gets its locks. Docs 01 to 04 built the house and connected the electricity and water. Doc 05 fits the door locks, the window latches and the fuse box, and writes down the rules for when you leave for a week (lights on a timer, someone to water the plants). The house is the same house; it is just safe to leave.

### Real-world use case

In a real company the hardened settings are not typed by hand on every run. They live next to the application in the repository (the Dockerfile, the Compose file, later the Kubernetes manifests), so a pipeline ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md)) builds and starts the app **always with the same locks**, and a reviewer can read them in a pull request.

### Technical deep dive: proven for real

**1. The folder after doc 05.** NEW marks what this doc adds; the other lines are what earlier docs put there.

```
devops/
  docs/
    01 ... 04 ...                                     (unchanged)
    05 docker security and production_1.md            NEW  this part
    05 docker security and production_2.md            NEW
    05 docker security and production_3.md            NEW
    05 docker security and production_4.md            NEW
  diagrams/
    doc01_*.png ... doc04_*.png                       (unchanged)
    doc05_layers.png                                  NEW
    doc05_capabilities.png                            NEW
    doc05_limits.png                                  NEW
    doc05_secret_leaks.png                            NEW
    doc05_tag_vs_digest.png                           NEW
    doc05_init.png                                    NEW
    doc05_hardened.png                                NEW
  practice/
    01 ... 04 ...                                     (unchanged)
    05 docker security and production.sh              NEW  eight solved questions
  docker/
    accounts-api/                                     (unchanged, doc 02)
    networking/                                       (unchanged, doc 03)
    compose/accounts/                                 (unchanged, doc 04: compose.yaml and its overrides)
    hardened/                                         NEW
      Dockerfile.hardened                             NEW  real python:3.13-slim lines, NOT run here
      Dockerfile.hardened.offline                     NEW  the one that was built and run here
      entrypoint.py                                   NEW  turns NAME_FILE variables into NAME variables
      compose.hardened.yaml                           NEW  merged on top of doc 04's compose.yaml
      secrets/                                        NEW  made-up example secret files (*.example) and a .gitignore
      tools/                                          NEW  the small scripts used for the proofs
```

**2. What is in `docker/hardened/`, one sentence each.** `Dockerfile.hardened.offline` builds `accounts-api:1.0-hardened`: the same app as doc 02, started by a normal user, with the code owned by root. `Dockerfile.hardened` is the same file written for a machine with internet and `python:3.13-slim`; it was **not** run. `entrypoint.py` lets a secret arrive as a mounted file ([section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)). `compose.hardened.yaml` is the override that adds every run-time lock ([section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)). `tools/` has about twenty small Python and shell helpers (a capability decoder, a smoke test of the API, a layer search); each is shown in the section that uses it.

**3. How the pieces are used together.** From the doc 04 folder: `cd docker/compose/accounts` and then `docker compose -f compose.yaml -f ../../hardened/compose.hardened.yaml up -d --wait`. The second file changes only the settings it names, the way [doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) explained.

### Connecting back

The simple version said doc 05 adds docs, diagrams, a practice file and a folder. The tree shows each one, and says which of the two Dockerfiles was run and which was not. The door locks of the example are the files in `docker/hardened/`: the Dockerfile fits the first lock (a normal user), and the Compose file fits all the others.

---

## 2. Running as a non-root user

### Simple version

By default a container runs its program as **root**, the all-powerful user. The program does not need that power to serve web pages, so we take it away: we make a normal user with no special rights and start the program as that user. If someone finds a bug in the app and takes it over, they take over a normal user, not the boss.

### Real-life example

A hotel receptionist. If the receptionist's badge opens every room and the safe, a thief who steals the badge owns the hotel. If the badge opens only the front desk, the thief gets a stapler. Same job, same hotel; the badge decides how bad a stolen badge is.

### Real-world use case

Security reviews and platforms ask for this first. Many Kubernetes clusters refuse to start a container that runs as root (the setting `runAsNonRoot`, [doc 09 section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)), and a pipeline scanner ([section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)) flags an image with no `USER` line. It is also the cheapest of all the locks: one line in the Dockerfile.

### Technical deep dive: proven for real

![The layers of hardening](../diagrams/doc05_layers.png)

**How to read this diagram:** the grey dashed box is the host and its kernel, which every container shares ([doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)). The amber box inside it is everything set **when the container starts** (docker run flags or Compose keys): limits on what it can use, limits on what it may ask the kernel to do, and limits on what it may change. The blue box in the middle is the **image**: who the program runs as and what is inside it. The bottom line says why all of them are needed: each layer stops a different kind of damage, so a missing layer leaves a hole that the others do not cover. The rest of this doc walks through the boxes from the inside out: the blue one in this section, the amber ones in [section 3](#3-read-only-file-systems-capabilities-and-no-new-privileges) and [section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count).

**1. Why root in a container matters.** Root inside a container is the same user number (0) as root on the host. The kernel keeps it fenced in by namespaces and a reduced set of rights ([doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)), but the fence is not a wall: anything the container is **given** from the host, such as a mounted folder, it can use with root's power. The capture mounts a host folder holding one file that only root may read, and tries it as root and as user 10001:

```
# the original image: who does it run as
$ docker run --rm accounts-api:1.0 id
uid=0(root) gid=0(root) groups=0(root)

$ docker image inspect accounts-api:1.0 --format 'USER field: [{{.Config.User}}]'
USER field: []

# the host folder that gets mounted: one file, owner root, mode 600
$ ls -l /tmp/d05-work/host
total 4
-rw------- 1 root root 28 Dec 27 12:03 private.txt

# root inside the container can read and change the mounted host file
$ docker run --rm -v /tmp/d05-work/host:/mnt/host accounts-api:1.0 sh -c 'id -u; cat /mnt/host/private.txt; echo changed-by-container-root >> /mnt/host/private.txt'
0
made-up-secret-for-the-test

$ cat /tmp/d05-work/host/private.txt
made-up-secret-for-the-test
changed-by-container-root

# the same mount, but the container runs as a non-root user
$ docker run --rm --user 10001:10001 -v /tmp/d05-work/host:/mnt/host accounts-api:1.0 sh -c 'id -u; cat /mnt/host/private.txt'
10001
cat: /mnt/host/private.txt: Permission denied

# a file created by container root on the host belongs to root on the host
$ docker run --rm -v /tmp/d05-work/host:/mnt/host accounts-api:1.0 sh -c 'echo hi > /mnt/host/made-by-container.txt'; ls -ln /tmp/d05-work/host
total 8
-rw-r--r-- 1 0 0  3 Dec 27 12:03 made-by-container.txt
-rw------- 1 0 0 54 Dec 27 12:03 private.txt
```

**How to read this output:**

- The image has an empty `USER` field (`USER field: []`), and `id` prints `uid=0(root)`: doc 02's `accounts-api:1.0` runs as root, as [doc 03 section 10](03%20docker%20networking%20and%20volumes_5.md#10-who-owns-the-data-users-permissions-and-volumes) also noted.
- The host file `private.txt` is mode 600 (`-rw-------`), so on the host only its owner, root, can read it. Inside a container started as root with `-v /tmp/d05-work/host:/mnt/host`, the program reads it and **appends a line to it**: the host file now ends with `changed-by-container-root`.
- The same mount with `--user 10001:10001` fails: `cat: ... Permission denied`. The kernel compares user number 10001 with the file's owner and mode, exactly as on the host.
- The last block shows the file the root container created: on the host it is owned by user 0. **A caveat about this machine:** the host user here is itself root, so "owned by 0" looks harmless. On a laptop where you are user 1000, the same command leaves a root-owned file you cannot delete without `sudo`; that was not run here, it is explained from how Linux numbers owners.

**2. Two ways to be a normal user, and the group-0 trap from doc 02.** `docker run --user 10001` changes the user for one container without changing the image. [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) found that `USER 1000` gave `gid=0(root)`: with only a user number, Docker invents no group, so the group stays 0. A group of 0 is a weaker lock than it looks, because files owned by group root with group permissions are then reachable. The cure is to give **both numbers** (`USER 10001:10001`) and create a matching user and group in the image so that names resolve:

```
# option 1: only change the user at run time (no image change)
$ docker run --rm --user 10001 accounts-api:1.0 id
uid=10001 gid=0(root) groups=0(root)

# option 2: the hardened image has a real user with a group
$ docker run --rm d05-accounts-api:1.0-hardened id
uid=10001(app) gid=10001(app) groups=10001(app)

$ docker run --rm --entrypoint id d05-accounts-api:1.0-hardened
uid=10001(app) gid=10001(app) groups=10001(app)

$ docker image inspect d05-accounts-api:1.0-hardened --format 'USER field: [{{.Config.User}}]'
USER field: [10001:10001]

# who owns the code and what the app user can do with it
$ docker run --rm --entrypoint sh d05-accounts-api:1.0-hardened -c 'ls -ld /code /code/app /code/app/main.py /tmp /usr/local/bin/entrypoint.py'
drwxr-xr-x 1 root root 4096 Dec 27 12:03 /code
drwxr-xr-x 6 root root 4096 Dec 27 12:03 /code/app
-rw-r--r-- 1 root root 1178 Dec 27 12:03 /code/app/main.py
drwxrwxrwt 1 root root 4096 Dec 27 10:56 /tmp
-rw-r--r-- 1 root root 1121 Dec 27 12:03 /usr/local/bin/entrypoint.py

$ docker run --rm --entrypoint python3 d05-accounts-api:1.0-hardened -c "open('/code/app/main.py','a').write('# tampered')" 2>&1 | tail -1
PermissionError: [Errno 13] Permission denied: '/code/app/main.py'

# the same write by root in the original image works (inside that container only)
$ docker run --rm accounts-api:1.0 python3 -c "open('/code/app/main.py','a').write('# tampered'); print('write ok')"
write ok

# what breaks: the stand-in base has a /tmp that only root can write, unless the image fixed it
$ docker run --rm --user 10001:10001 accounts-api:1.0 python3 -c "import tempfile; tempfile.NamedTemporaryFile()" 2>&1 | tail -1
FileNotFoundError: [Errno 2] No usable temporary directory found in ['/tmp', '/var/tmp', '/usr/tmp', '/code']

$ docker run --rm d05-accounts-api:1.0-hardened python3 -c 'import tempfile; f = tempfile.NamedTemporaryFile(); print("temp file ok:", f.name)' 2>&1 | tail -1
temp file ok: /tmp/tmp0m374cxc

# binding a port below 1024 as a normal user (privileged ports)
$ docker run --rm --user 10001:10001 accounts-api:1.0 sh -c 'cat /proc/sys/net/ipv4/ip_unprivileged_port_start'
0

$ docker run --rm --user 10001:10001 --cap-drop ALL accounts-api:1.0 python3 -c "import socket; s = socket.socket(); s.bind(('0.0.0.0', 80)); print('bound port 80 as uid 10001 with no capabilities')"
bound port 80 as uid 10001 with no capabilities

# the host machine itself, for comparison
$ cat /proc/sys/net/ipv4/ip_unprivileged_port_start
1024
```

**How to read this output:**

- `--user 10001` on the old image: `uid=10001 gid=0(root) groups=0(root)`, the doc 02 finding again.
- The hardened image: `uid=10001(app) gid=10001(app) groups=10001(app)`: user and group both have names and the numbers match. `docker image inspect` shows `USER field: [10001:10001]`.
- `ls -ld` shows the code (`/code`, `/code/app`, `main.py`) **owned by root**, mode 644 or 755: the app user can read and run it but not change it. The test that appends text to `main.py` fails with `PermissionError`, while the same write by root in the old image prints `write ok`. A program that cannot rewrite its own code cannot be turned into a different program by a bug that writes files.
- `/tmp` shows `drwxrwxrwt` (the `t` is the sticky bit, so everyone may write but not delete others' files). In the stand-in base `/tmp` was `drwxr-xr-x` owned by root, so user 10001 got `No usable temporary directory`; the hardened Dockerfile fixes it with one `chmod 1777 /tmp` line, and the next run prints `temp file ok`.
- Ports under 1024: this engine sets `net.ipv4.ip_unprivileged_port_start` to **0** inside containers, so user 10001 bound port 80 even with `--cap-drop ALL`. The host itself says 1024. That is a surprise worth keeping: the old rule "only root can use ports below 1024" does not hold inside a Docker container on this engine, so a non-root image does not need the `NET_BIND_SERVICE` capability to listen on port 80 (this is a property of the engine and the kernel setting shown here; I did not check older engines).

**3. The hardened Dockerfile.** This is `Dockerfile.hardened.offline`, the file that was built and run (the stand-in base and the local `wheels/` folder are the same replacements as in [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)):

```
 1  # the hardened Accounts API, the version that was built and run in this session
 2  # stand-in base image pybase:2, the real project line is: FROM python:3.13-slim AS builder
 3  FROM pybase:2 AS builder
 4  WORKDIR /build
 5  COPY requirements.txt .
 6  # wheels folder replaces the download from pypi, used because the build had no internet
 7  COPY wheels /wheels
 8  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt
 9
10  # final image starts clean, nothing from the builder except /install
11  FROM pybase:2
12  ENV PYTHONUNBUFFERED=1 \
13      PYTHONDONTWRITEBYTECODE=1
14
15  # a user and a group with fixed numbers, written by hand because the stand-in base has no useradd
16  # the real project lines are: RUN groupadd --system --gid 10001 app && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app
17  RUN echo "app:x:10001:10001:accounts api:/nonexistent:/usr/sbin/nologin" >> /etc/passwd \
18   && echo "app:x:10001:" >> /etc/group \
19   && python3 -c "import os; os.chmod('/tmp', 0o1777)"
20
21  WORKDIR /code
22  # the app writes two log files next to its code (relative paths). /code stays read only for the app user,
23  # so each file is a link into /data, the one folder the app user owns (mount a volume there)
24  RUN python3 -c "import os; os.mkdir('/data'); os.chown('/data', 10001, 10001); \
25  [os.symlink('/data/' + n, '/code/' + n) for n in ('transfer_audit.log', 'payment_receipts.log')]"
26  COPY --from=builder /install /usr/local/lib/python3.13/site-packages
27  # the code stays owned by root and is only readable by the app user: a bug cannot rewrite the code
28  COPY app ./app
29  COPY entrypoint.py /usr/local/bin/entrypoint.py
30
31  LABEL org.opencontainers.image.title="accounts-api hardened" \
32        org.opencontainers.image.description="Accounts API, non-root, read-only friendly, secrets from files"
33  EXPOSE 8000
34  # uid and gid both given, so the group is 10001 and not 0 (the doc 02 finding about USER 1000)
35  USER 10001:10001
36  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
37    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
38  # the entrypoint reads NAME_FILE variables, then starts the command with exec so uvicorn is process 1
39  ENTRYPOINT ["python3", "/usr/local/bin/entrypoint.py"]
40  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each part does:**

- Lines 1 to 10 are the build stage, unchanged from doc 02: the packages are installed into `/install` and only that folder travels to the final image ([doc 02 section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)).
- Lines 15 to 19 make the user. The stand-in base has no `useradd`, so the two entries are appended by hand to `/etc/passwd` and `/etc/group`; the comment shows the real two commands for `python:3.13-slim`. The number **10001** is above the range normal system accounts use, so it is unlikely to clash with a user that already exists in a base image, and it is a number, which Kubernetes needs for `runAsNonRoot` ([doc 09 section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)). The `chmod` on `/tmp` is the fix from the output above.
- Lines 21 to 25 handle the two log files the app writes next to its code. They are explained in point 4 below.
- Lines 26 to 29 copy the packages, the code and the entrypoint. **No `--chown`**: root keeps owning them. This is deliberate and is the reverse of what many tutorials do.
- Line 35, `USER 10001:10001`, switches the user for everything after it and for every container. Everything before it (the `RUN`, `COPY`) ran as root, as it must.
- Lines 36 to 40 keep the `HEALTHCHECK` of doc 02 and add the `ENTRYPOINT`/`CMD` pair explained in [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do).

**4. What breaks, found by running it.** Starting the **old** image as 10001 looks fine at first: it answers `/docs` and the whole smoke test passes. The surprise is in the log:

```
# the original image, started as a normal user: the app starts and answers, because it only needs to read its code
$ docker run -d --name d05-api1 --network d05-net --user 10001:10001 -p 127.0.0.1:20500:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real -e VALID_API_KEY=api-key-not-real accounts-api:1.0 >/dev/null; sleep 4; python3 /tmp/d05-work/smoke_test.py http://127.0.0.1:20500 api-key-not-real
register     201 {'id': 2, 'username': 'smoke1798373239'}
login        200 token received: True
account 1    201 {'id': 3, 'holder': 'Asha', 'balance': 100.0}
account 2    201 {'id': 4, 'holder': 'Ravi', 'balance': 20.0}
transfer     200 {'status': 'ok', 'transfer': {'from_account_id': 3, 'to_account_id': 4, 'amount': 25.0}}
read back    200 {'id': 4, 'holder': 'Ravi', 'balance': 45.0}

# but the transfer left a mark in the log: the background audit write needs a writable /code
$ docker logs d05-api1 2>&1 | grep -E 'PermissionError|Traceback|write_audit_log' | head -5
Traceback (most recent call last):
  File "/code/app/audit.py", line 13, in write_audit_log
PermissionError: [Errno 13] Permission denied: 'transfer_audit.log'

# docker diff lists what changed in the container file system; the audit file is not there
$ docker diff d05-api1

# the same flow on the original image as root, for comparison: docker diff shows the file the app wrote
$ docker run -d --name d05-api2 --network d05-net -p 127.0.0.1:20500:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real -e VALID_API_KEY=api-key-not-real accounts-api:1.0 >/dev/null; for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null http://127.0.0.1:20500/docs && break; sleep 1; done; python3 /tmp/d05-work/smoke_test.py http://127.0.0.1:20500 api-key-not-real >/dev/null; sleep 2; docker diff d05-api2
C /code
A /code/transfer_audit.log
```

**How to read this output:**

- All six requests (register, login, two accounts, a transfer, a read-back) return 2xx. The smoke test is `tools/smoke_test.py`, a short Python script that talks to the API using only the standard library.
- `docker logs` then shows `PermissionError: [Errno 13] Permission denied: 'transfer_audit.log'` from `app/audit.py`. The transfer endpoint hands the audit write to a background task ([doc 06](06%20microservices%20fundamentals_1.md) calls this kind of work out of band), the file name is **relative** (`transfer_audit.log`), so it is created in the current folder, `/code`, which only root may write to. The HTTP answer was already sent, so the client sees success and only the log shows the failure. This is the typical way a non-root move breaks an app: **silently, in a background path**.
- `docker diff d05-api1` prints nothing: nothing was changed in the container file system. The same flow as root, below it, prints `A /code/transfer_audit.log`: the app created the file in `/code`. `docker diff` lists what a container changed relative to its image (A = added, C = changed), and it is the quickest way to find **every place an app writes**, which is what you need to know before locking the file system ([section 3](#3-read-only-file-systems-capabilities-and-no-new-privileges)).
- The fix in the Dockerfile (lines 21 to 25): `/data` is a folder the app user owns, and `/code/transfer_audit.log` and `/code/payment_receipts.log` are **links** into it. The code folder stays read-only for the app; the two files it needs are written through the links into `/data`, where a volume is mounted. The link target need not exist yet: opening it for appending creates it.

**5. Volumes and the owner of a folder.** The same effect appears with volumes ([doc 03 section 10](03%20docker%20networking%20and%20volumes_5.md#10-who-owns-the-data-users-permissions-and-volumes) explains the numbers):

```
# a named volume mounted at a folder the image does not have: docker creates it, owned by root
$ docker volume create d05-vol-a >/dev/null; docker run --rm -v d05-vol-a:/data2 d05-accounts-api:1.0-hardened python3 -c "open('/data2/x.txt','w').write('hi')" 2>&1 | tail -1
PermissionError: [Errno 13] Permission denied: '/data2/x.txt'

# a folder that exists in the image, owned by the app user: a new volume copies that owner
$ docker volume create d05-vol-b >/dev/null; docker run --rm -v d05-vol-b:/data d05-vol:1 python3 -c "open('/data/x.txt','w').write('hi'); print('write ok')"
write ok

$ docker run --rm -v d05-vol-b:/data d05-vol:1 ls -ln /data
total 4
-rw-r--r-- 1 10001 10001 2 Dec 27 12:04 x.txt
```

**How to read this output:** a named volume mounted at a path the image does not contain (`/data2`) is created by Docker owned by root, so user 10001 gets `Permission denied`. When the image **has** the folder and it belongs to 10001 (the `d05-vol:1` test image created `/data` and chowned it), a new empty volume copies that owner (`ls -ln` shows `10001 10001`) and the write works. So: create the folder in the image with the right owner, and mount the volume there.

### Connecting back

The simple version said we make a normal user so a taken-over app is only a normal user. The runs show it both ways: root can read and change a protected host file, 10001 gets `Permission denied`; the old image as root can rewrite its own code, the hardened one cannot; and moving to a normal user broke exactly one thing, the background audit log, which a link into an owned `/data` folder repaired. The receptionist's badge is now `10001:10001`, and the stapler is `/data`.

---

## 3. Read-only file systems, capabilities and no-new-privileges

### Simple version

A normal user is the first lock. Four more locks work on the **container itself**. A **read-only file system** means the program cannot change any file in the image, only places we name. **Capabilities** are the small pieces root's power is cut into (change file owners, open raw network sockets, set the clock, and so on); we remove all of them. **no-new-privileges** means that no program inside can gain more rights than it started with. **seccomp** is a list of the requests a program may make to the kernel; Docker applies a sensible list by default.

### Real-life example

A prisoner in a cell with four rules. The cell has no tools to dig with (read-only file system). The prisoner has no keys, even to the cupboard (no capabilities). Nobody can hand over a key later (no-new-privileges). And the guard answers only the ordinary requests from a printed list, not "please open the front gate" (seccomp). Each rule matters even if the others hold.

### Real-world use case

An attacker who gets code running inside a container usually wants to drop a tool, change a config, or climb out. A read-only root file system stops dropped tools and edited config; no capabilities and a seccomp list shrink the ways to climb out; no-new-privileges stops a planted setuid program from handing back root. Security baselines such as Kubernetes' "restricted" Pod Security level ask for exactly this set ([doc 09 section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)).

### Technical deep dive: proven for real

**1. A read-only root file system, and `--tmpfs` for the exceptions.** `--read-only` mounts the container's root as read-only. A **tmpfs** ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)) is a folder kept in memory: it is empty at each start, it disappears when the container stops, and it can have a size limit and flags:

```
# normal container: root can write anywhere in the image
$ docker run --rm accounts-api:1.0 sh -c 'echo hi > /code/new.txt && echo wrote /code/new.txt'
wrote /code/new.txt

# --read-only: the root of the container file system cannot be changed, not even by root
$ docker run --rm --read-only accounts-api:1.0 sh -c 'echo hi > /code/new.txt' 2>&1
sh: 1: cannot create /code/new.txt: Read-only file system

$ docker run --rm --read-only accounts-api:1.0 sh -c 'echo hi > /tmp/new.txt' 2>&1
sh: 1: cannot create /tmp/new.txt: Read-only file system

# --tmpfs gives back one writable place, in memory
$ docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m accounts-api:1.0 sh -c 'echo hi > /tmp/new.txt && cat /tmp/new.txt'
hi

$ docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m -v /tmp/d05-work/mounts.py:/mounts.py:ro accounts-api:1.0 python3 /mounts.py
/ overlay ro,relatime
/tmp tmpfs rw,nosuid,nodev,noexec,relatime

$ docker run --rm -v /tmp/d05-work/mounts.py:/mounts.py:ro accounts-api:1.0 python3 /mounts.py
/ overlay rw,relatime

# the size limit is real: a tmpfs of 1 MB refuses a 5 MB file
$ docker run --rm --read-only --tmpfs /tmp:rw,size=1m accounts-api:1.0 python3 -c "open('/tmp/big','wb').write(bytes(5000000))" 2>&1 | tail -1
OSError: [Errno 28] No space left on device

# noexec: a program copied to the tmpfs cannot be started from there
$ docker run --rm --read-only --tmpfs /tmp:rw,noexec,size=16m accounts-api:1.0 sh -c 'cp /usr/bin/id /tmp/id2 && /tmp/id2' 2>&1
sh: 1: /tmp/id2: Permission denied

# the setting is stored on the container
$ docker create --name d05-ro --read-only --tmpfs /tmp accounts-api:1.0 >/dev/null; docker inspect d05-ro --format 'ReadonlyRootfs={{.HostConfig.ReadonlyRootfs}} Tmpfs={{.HostConfig.Tmpfs}}'; docker rm d05-ro >/dev/null
ReadonlyRootfs=true Tmpfs=map[/tmp:]
```

**How to read this output:**

- Normal container, as root: the write works. With `--read-only`: `Read-only file system`, **even for root**, and for `/tmp` too, since `/tmp` is part of the image.
- `--tmpfs /tmp:rw,noexec,nosuid,size=16m` mounts a memory file system on `/tmp`. The helper `tools/mounts.py` prints the mount flags: `/ overlay ro,relatime` (the root is read-only) and `/tmp tmpfs rw,nosuid,nodev,noexec,relatime` (writable, but nothing there can be run, and no setuid files, and no device files).
- The `size=1m` run proves the size limit: writing 5 MB fails with `No space left on device`. A runaway program cannot fill the host's disk through `/tmp`, only the memory budget you allow.
- `noexec`: a copy of `id` placed in `/tmp` cannot be started (`Permission denied`). Attackers often download a tool to a writable folder and run it; `noexec` breaks that step.
- `docker inspect` stores `ReadonlyRootfs=true` and `Tmpfs=map[/tmp:]`. The rule for an app: find every place it writes (`docker diff`, [section 2](#2-running-as-a-non-root-user)), then give each one a tmpfs (throwaway) or a volume (kept data). The Accounts API needs only `/tmp` and `/data`.

**2. Capabilities.** Root's power on Linux is divided into about 40 named rights called **capabilities**. A container gets a default set of 14; the rest are withheld. The helper `tools/capdecode.py` reads `/proc/self/status` (the kernel's description of the running process) and turns the hexadecimal masks into names:

![Capabilities](../diagrams/doc05_capabilities.png)

**How to read this diagram:** four bars, from the most power to the least. The first is root on the host, with all 41 capabilities that this kernel version defines (this machine's own root shows 40, see below). The second is a container with Docker's defaults: 14, listed in full (for example `CHOWN` to change file owners, `NET_RAW` to open raw network sockets, `SETUID` to switch user, `NET_BIND_SERVICE` to bind low ports). The third is `--cap-drop ALL`: none, shown by the all-zero mask. The fourth adds one back with `--cap-add`, the pattern to follow: **drop all, add only what you proved you need**.

```
 1  # decode the capability masks of this process into names
 2  import sys
 3
 4  NAMES = ["CHOWN", "DAC_OVERRIDE", "DAC_READ_SEARCH", "FOWNER", "FSETID", "KILL", "SETGID", "SETUID",
 5           "SETPCAP", "LINUX_IMMUTABLE", "NET_BIND_SERVICE", "NET_BROADCAST", "NET_ADMIN", "NET_RAW",
 6           "IPC_LOCK", "IPC_OWNER", "SYS_MODULE", "SYS_RAWIO", "SYS_CHROOT", "SYS_PTRACE", "SYS_PACCT",
 7           "SYS_ADMIN", "SYS_BOOT", "SYS_NICE", "SYS_RESOURCE", "SYS_TIME", "SYS_TTY_CONFIG", "MKNOD",
 8           "LEASE", "AUDIT_WRITE", "AUDIT_CONTROL", "SETFCAP", "MAC_OVERRIDE", "MAC_ADMIN", "SYSLOG",
 9           "WAKE_ALARM", "BLOCK_SUSPEND", "AUDIT_READ", "PERFMON", "BPF", "CHECKPOINT_RESTORE"]
10
11  for line in open("/proc/self/status"):
12      if line.startswith(("CapEff", "CapBnd", "NoNewPrivs", "Seccomp")):
13          key, value = line.split(":")
14          value = value.strip()
15          if key.startswith("Cap"):
16              mask = int(value, 16)
17              names = [n for i, n in enumerate(NAMES) if mask >> i & 1]
18              print(f"{key}: {value}  {len(names)} caps: {' '.join(names) if names else '(none)'}")
19          else:
20              print(f"{key}: {value}")
```

**What each part does:**

- Lines 4 to 9 are the list of the capability names in the order of their bit numbers (bit 0 is `CHOWN`, bit 1 is `DAC_OVERRIDE`, and so on).
- Lines 11 to 14 read the lines of `/proc/self/status` that start with `CapEff` (the capabilities the process can use **now**), `CapBnd` (the **bounding set**, the most it could ever get), `NoNewPrivs` and `Seccomp`.
- Lines 15 to 18 convert the hexadecimal mask into a number and list the names whose bit is set.

```
# the default set of capabilities of any container (root inside, 14 of the 41)
$ docker run --rm -v /tmp/d05-work/capdecode.py:/capdecode.py:ro accounts-api:1.0 python3 /capdecode.py
CapEff: 00000000a80425fb  14 caps: CHOWN DAC_OVERRIDE FOWNER FSETID KILL SETGID SETUID SETPCAP NET_BIND_SERVICE NET_RAW SYS_CHROOT MKNOD AUDIT_WRITE SETFCAP
CapBnd: 00000000a80425fb  14 caps: CHOWN DAC_OVERRIDE FOWNER FSETID KILL SETGID SETUID SETPCAP NET_BIND_SERVICE NET_RAW SYS_CHROOT MKNOD AUDIT_WRITE SETFCAP
NoNewPrivs: 0
Seccomp: 2
Seccomp_filters: 1

# the app user in the hardened image: no capabilities at all, even with the default flags
$ docker run --rm -v /tmp/d05-work/capdecode.py:/capdecode.py:ro d05-accounts-api:1.0-hardened python3 /capdecode.py
CapEff: 0000000000000000  0 caps: (none)
CapBnd: 00000000a80425fb  14 caps: CHOWN DAC_OVERRIDE FOWNER FSETID KILL SETGID SETUID SETPCAP NET_BIND_SERVICE NET_RAW SYS_CHROOT MKNOD AUDIT_WRITE SETFCAP
NoNewPrivs: 0
Seccomp: 2
Seccomp_filters: 1

# --cap-drop ALL on root
$ docker run --rm --cap-drop ALL -v /tmp/d05-work/capdecode.py:/capdecode.py:ro accounts-api:1.0 python3 /capdecode.py
CapEff: 0000000000000000  0 caps: (none)
CapBnd: 0000000000000000  0 caps: (none)
NoNewPrivs: 0
Seccomp: 2
Seccomp_filters: 1

# --cap-drop ALL --cap-add NET_BIND_SERVICE: only what is needed
$ docker run --rm --cap-drop ALL --cap-add NET_BIND_SERVICE -v /tmp/d05-work/capdecode.py:/capdecode.py:ro accounts-api:1.0 python3 /capdecode.py
CapEff: 0000000000000400  1 caps: NET_BIND_SERVICE
CapBnd: 0000000000000400  1 caps: NET_BIND_SERVICE
NoNewPrivs: 0
Seccomp: 2
Seccomp_filters: 1

# --privileged for contrast (only prints the status, nothing else is done)
$ docker run --rm --privileged -v /tmp/d05-work/capdecode.py:/capdecode.py:ro accounts-api:1.0 python3 /capdecode.py
CapEff: 000001fffeffffff  40 caps: CHOWN DAC_OVERRIDE DAC_READ_SEARCH FOWNER FSETID KILL SETGID SETUID SETPCAP LINUX_IMMUTABLE NET_BIND_SERVICE NET_BROADCAST NET_ADMIN NET_RAW IPC_LOCK IPC_OWNER SYS_MODULE SYS_RAWIO SYS_CHROOT SYS_PTRACE SYS_PACCT SYS_ADMIN SYS_BOOT SYS_NICE SYS_TIME SYS_TTY_CONFIG MKNOD LEASE AUDIT_WRITE AUDIT_CONTROL SETFCAP MAC_OVERRIDE MAC_ADMIN SYSLOG WAKE_ALARM BLOCK_SUSPEND AUDIT_READ PERFMON BPF CHECKPOINT_RESTORE
CapBnd: 000001fffeffffff  40 caps: CHOWN DAC_OVERRIDE DAC_READ_SEARCH FOWNER FSETID KILL SETGID SETUID SETPCAP LINUX_IMMUTABLE NET_BIND_SERVICE NET_BROADCAST NET_ADMIN NET_RAW IPC_LOCK IPC_OWNER SYS_MODULE SYS_RAWIO SYS_CHROOT SYS_PTRACE SYS_PACCT SYS_ADMIN SYS_BOOT SYS_NICE SYS_TIME SYS_TTY_CONFIG MKNOD LEASE AUDIT_WRITE AUDIT_CONTROL SETFCAP MAC_OVERRIDE MAC_ADMIN SYSLOG WAKE_ALARM BLOCK_SUSPEND AUDIT_READ PERFMON BPF CHECKPOINT_RESTORE
NoNewPrivs: 0
Seccomp: 0
Seccomp_filters: 0
```

**How to read this output:**

- The default root container: `CapEff: 00000000a80425fb`, 14 names, the same fourteen as the diagram. `Seccomp: 2` with `Seccomp_filters: 1` means a seccomp filter is active (more below).
- **The hardened image's app user, with default flags:** `CapEff` is all zeros (a normal user has no effective capabilities), but `CapBnd` still lists the 14. The bounding set is the ceiling: a setuid program could raise the effective set up to it. That is why a non-root user is not enough alone, and why `--cap-drop ALL` empties the ceiling too (the third block: both masks zero).
- `--cap-drop ALL --cap-add NET_BIND_SERVICE` gives `0000000000000400`, exactly one bit.
- `--privileged` is the opposite: `CapEff: 000001fffeffffff`, 40 names, `Seccomp: 0`, no filter at all. A privileged container is nearly the host; do not use it for an app. It shows **40**, not 41: the bit for `SYS_RESOURCE` is clear because this workspace's own root, and the Docker daemon, lack that capability (the daemon's own `CapBnd` shows the same mask). I did not find out why; a normal Linux host shows all of them.

What each capability **allows** is easier to feel by trying five of them. The helper `tools/capprobe.py` attempts five operations and prints ok or the error:

```
# root with the default 14 capabilities: four of the five work, the clock does not (SYS_TIME is not in the default set)
$ docker run --rm -v /tmp/d05-work/capprobe.py:/capprobe.py:ro accounts-api:1.0 python3 /capprobe.py
chown a file to uid 1234 (CHOWN): ok
open a raw network socket (NET_RAW): ok
create a device file (MKNOD): ok
set the system clock (SYS_TIME): PermissionError: Operation not permitted
change the root folder with chroot (SYS_CHROOT): ok

# root with --cap-drop ALL
$ docker run --rm --cap-drop ALL -v /tmp/d05-work/capprobe.py:/capprobe.py:ro accounts-api:1.0 python3 /capprobe.py
chown a file to uid 1234 (CHOWN): PermissionError: Operation not permitted
open a raw network socket (NET_RAW): PermissionError: Operation not permitted
create a device file (MKNOD): PermissionError: Operation not permitted
set the system clock (SYS_TIME): PermissionError: Operation not permitted
change the root folder with chroot (SYS_CHROOT): PermissionError: Operation not permitted

# root with --cap-drop ALL --cap-add CHOWN: exactly one thing comes back
$ docker run --rm --cap-drop ALL --cap-add CHOWN -v /tmp/d05-work/capprobe.py:/capprobe.py:ro accounts-api:1.0 python3 /capprobe.py
chown a file to uid 1234 (CHOWN): ok
open a raw network socket (NET_RAW): PermissionError: Operation not permitted
create a device file (MKNOD): PermissionError: Operation not permitted
set the system clock (SYS_TIME): PermissionError: Operation not permitted
change the root folder with chroot (SYS_CHROOT): PermissionError: Operation not permitted

# the app user of the hardened image: all five fail, because a non-root user has no effective capabilities
$ docker run --rm -v /tmp/d05-work/capprobe.py:/capprobe.py:ro d05-accounts-api:1.0-hardened python3 /capprobe.py
chown a file to uid 1234 (CHOWN): PermissionError: Operation not permitted
open a raw network socket (NET_RAW): PermissionError: Operation not permitted
create a device file (MKNOD): PermissionError: Operation not permitted
set the system clock (SYS_TIME): PermissionError: Operation not permitted
change the root folder with chroot (SYS_CHROOT): PermissionError: Operation not permitted
```

**How to read this output:** as root with the default set, four operations work (`chown`, a raw socket, `mknod` to make a device file, `chroot`) and one fails, setting the system clock, because `SYS_TIME` is **not** in the default set of 14. With `--cap-drop ALL` all five fail with `Operation not permitted`. With `--cap-add CHOWN` exactly the first returns to `ok`. The hardened app user fails all five, whatever the flags. A web app does none of these things, so dropping all of them costs it nothing, which the real requests in [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) confirm.

**3. no-new-privileges.** On Linux a **setuid** file (permission bit `s`, shown `-rwsr-xr-x`) runs with the rights of its **owner**, whoever starts it. That is how `sudo` and `passwd` work, and also how an attacker turns a small foothold into root. The kernel flag `no_new_privs` switches that off for a process and everything it starts. The test image `d05-suid:1` holds a copy of Python marked setuid root and a script that prints the real and effective user:

```
1  # print the real and the effective user id of this process
2  import os
3  print("real uid", os.getuid(), "effective uid", os.geteuid())
```

```
$ docker run --rm d05-suid:1 python3 -c "import os; print('start as uid', os.getuid())"; docker run --rm d05-suid:1 ls -l /usr/local/bin/python-suid
start as uid 10001
-rwsr-xr-x 1 root root 31159280 Dec 27 12:05 /usr/local/bin/python-suid

# default: the setuid bit works, a normal user becomes root for this program
$ docker run --rm -v /tmp/d05-work/suid/who.py:/who.py:ro d05-suid:1 python-suid /who.py
real uid 10001 effective uid 0

# with no-new-privileges the bit is ignored and the effective user stays 10001
$ docker run --rm --security-opt no-new-privileges -v /tmp/d05-work/suid/who.py:/who.py:ro d05-suid:1 python-suid /who.py
real uid 10001 effective uid 10001

$ docker run --rm --security-opt no-new-privileges -v /tmp/d05-work/capdecode.py:/capdecode.py:ro d05-suid:1 python3 /capdecode.py | grep -E 'NoNewPrivs|CapEff'
CapEff: 0000000000000000  0 caps: (none)
NoNewPrivs: 1

# setuid python plus --cap-drop ALL: the program is root (effective uid 0) but holds no capabilities
$ docker run --rm --cap-drop ALL -v /tmp/d05-work/suid/who.py:/who.py:ro d05-suid:1 python-suid /who.py
real uid 10001 effective uid 0

$ docker run --rm --cap-drop ALL -v /tmp/d05-work/capprobe.py:/capprobe.py:ro d05-suid:1 python-suid /capprobe.py
chown a file to uid 1234 (CHOWN): PermissionError: Operation not permitted
open a raw network socket (NET_RAW): PermissionError: Operation not permitted
create a device file (MKNOD): PermissionError: Operation not permitted
set the system clock (SYS_TIME): PermissionError: Operation not permitted
change the root folder with chroot (SYS_CHROOT): PermissionError: Operation not permitted
```

**How to read this output:**

- The `ls -l` line shows `-rwsr-xr-x 1 root root`: the `s` is the setuid bit and the owner is root. The container starts as user 10001 (`start as uid 10001`).
- Default: `real uid 10001 effective uid 0`. A normal user ran a program and **became root for it**. That is the escalation.
- With `--security-opt no-new-privileges`: `real uid 10001 effective uid 10001`: the setuid bit is ignored. `NoNewPrivs: 1` is the flag in `/proc`.
- The last two blocks show defence in depth: with `--cap-drop ALL` and no `no-new-privileges`, the setuid program still becomes uid 0, **but the uid 0 holds no capabilities**, so `chown`, raw sockets, `mknod`, clock and `chroot` all fail. Either lock alone reduces the damage; together they close the door.

**4. The default seccomp filter.** A program asks the kernel for everything through **system calls** (a numbered list of a few hundred). **seccomp** lets a container have a filter that refuses some of them. Docker applies a default profile that allows the ordinary ones and blocks a list of dangerous or rarely needed ones. `docker info` on this machine says `Security Options: seccomp, Profile: builtin`. The helper `tools/seccomp_probe.py` calls three system calls directly, with and without the filter (`--security-opt seccomp=unconfined` switches the default filter off):

```
# default profile (what docker applies when you say nothing)
$ docker run --rm -v /tmp/d05-work/seccomp_probe.py:/p.py:ro accounts-api:1.0 python3 /p.py
keyctl  (kernel key store): error 1 EPERM (Operation not permitted)
add_key (kernel key store): error 1 EPERM (Operation not permitted)
reboot  (needs SYS_BOOT)  : error 1 EPERM (Operation not permitted)

# profile switched off (seccomp=unconfined), same root user, same capabilities
$ docker run --rm --security-opt seccomp=unconfined -v /tmp/d05-work/seccomp_probe.py:/p.py:ro accounts-api:1.0 python3 /p.py
keyctl  (kernel key store): no error
add_key (kernel key store): error 14 EFAULT (Bad address)
reboot  (needs SYS_BOOT)  : error 1 EPERM (Operation not permitted)

# the status line of each
$ docker run --rm accounts-api:1.0 grep -E 'Seccomp' /proc/self/status; docker run --rm --security-opt seccomp=unconfined accounts-api:1.0 grep -E 'Seccomp' /proc/self/status
Seccomp:	2
Seccomp_filters:	1
Seccomp:	0
Seccomp_filters:	0
```

**How to read this output:**

- With the default profile `keyctl` and `add_key` (the kernel's key store, which containers should not share) return `error 1 EPERM (Operation not permitted)`: the **filter** refused them before the kernel looked at the arguments. Without the filter, `keyctl` succeeds (`no error`) and `add_key` fails with a different error, `14 EFAULT (Bad address)`, because my call passed empty arguments: the kernel actually ran the call and complained about the arguments. Two different answers is the proof that the filter, and not the arguments, was the reason.
- `reboot` returns `EPERM` in **both** runs. That is the honest counter-example: for this call the refusal comes from the missing capability (`SYS_BOOT`), not from seccomp. The two locks overlap, which is the point of having both.
- The status lines: `Seccomp: 2, Seccomp_filters: 1` (filter on) against `Seccomp: 0, Seccomp_filters: 0` (off).
- What I did **not** do: print the complete list of the calls the default profile blocks. The profile is built into the engine; its definition is published in the Moby (Docker engine) source repository and described in Docker's documentation at <https://docs.docker.com/engine/security/seccomp/>, and I did not fetch or reproduce it here. Kubernetes asks for the same default with `seccompProfile: RuntimeDefault` ([doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).

### Connecting back

The simple version listed four locks. The runs show each one working and each one with a real effect: a write to the image fails even for root, a `tmpfs` gives one place back, capabilities go from 14 to 0 and a program shows exactly which of five operations needs which one, a setuid program turns a normal user into root until `no-new-privileges` stops it, and the seccomp filter refuses two kernel calls that the unfiltered kernel accepts. The prisoner has no tools, no keys, no way to be handed a key, and a printed list of what the guard will answer.
