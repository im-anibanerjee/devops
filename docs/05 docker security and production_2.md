# 05 — Docker security and production use, part 2 of 4: resource limits and secrets

Part 1 ([part 1](05%20docker%20security%20and%20production_1.md)) made the app run as a normal user and locked the container: read-only file system, no capabilities, no-new-privileges, the default seccomp filter. This part covers two more things a platform expects before it lets a container near real data: a **budget** (how much memory, processor time and how many processes the container may use, [section 4](#4-resource-limits-memory-cpu-and-process-count)) and a **safe way to give it passwords and keys** ([section 5](#5-secrets-what-not-to-do-and-what-to-do)). The first extends [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget), which showed the memory, CPU and process limits once; this part measures what the Accounts API really needs and what each limit does when it is reached. The second is the most common mistake in Docker images, shown four ways and then fixed three ways.

Everything was run for real on the same engine and the same stand-ins as part 1. One note on the kernel: this machine uses **cgroup version 1** ([doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)), so the kernel files below live under `/sys/fs/cgroup/memory/`, `/cpu/` and `/pids/`. On a machine with cgroup version 2 the numbers mean the same and the file names differ (for example `memory.max`); that form was not run here. All the passwords, keys and tokens in this doc are **made up** for the test (`testpw-not-real` and similar); none is real.

**Common questions about this part, and where each one is answered:**

- How much memory does the Accounts API actually use, and how do I choose a limit? → [section 4](#4-resource-limits-memory-cpu-and-process-count)
- What exactly happens when a container goes over its memory, CPU or process limit? → [section 4](#4-resource-limits-memory-cpu-and-process-count)
- What is the difference between `--memory` and `--memory-reservation`, and what is `--memory-swap`? → [section 4](#4-resource-limits-memory-cpu-and-process-count)
- Why is `ENV DB_PASSWORD=...` in a Dockerfile wrong, and what about `ARG` and a file I delete later? → [section 5](#5-secrets-what-not-to-do-and-what-to-do)
- How do I use a secret during a build without leaving it in the image? → [section 5](#5-secrets-what-not-to-do-and-what-to-do)
- How does a secret reach a running container safely, and does `docker inspect` show it? → [section 5](#5-secrets-what-not-to-do-and-what-to-do)
- Why did my secret file give `Permission denied` for the non-root user? → [section 5](#5-secrets-what-not-to-do-and-what-to-do) and [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)

---

## 4. Resource limits: memory, CPU and process count

### Simple version

A container may use as much of the machine as it wants unless you say otherwise. A **limit** is a cap you set when the container starts: this much memory, this much processor time, this many processes. The three caps behave differently when the container hits them. Memory is **killed** (the program is stopped by the kernel). Processor time is **slowed** (the program is paused between slices, but not harmed). The process count is **refused** (new processes simply cannot start).

### Real-life example

A shared flat with a fixed electricity allowance for each room. The room with a toaster that burns forever should not black out the whole flat. Memory is the fuse: go over and the fuse blows and the room goes dark. Processor time is a dimmer: go over and the lights get dimmer, nothing breaks. Process count is a limit on how many extension leads you may plug in: the next plug just does not fit.

### Real-world use case

One container with a memory leak or an endless loop must not starve the other services on the same machine. In Kubernetes the same three budgets are written as **requests and limits** on every container ([doc 09 section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)), and a container that goes over its memory limit shows up as `OOMKilled`, which [doc 12 section 9](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled) troubleshoots. If you pick the numbers while still on Docker, you already know them when you get there.

### Technical deep dive: proven for real

![Three budgets, three endings](../diagrams/doc05_limits.png)

**How to read this diagram:** each column is one limit, with the flag at the top and the test below it. Memory (red): a 40 MB cap on an app that needs about 65 MB, so the kernel kills it, exit code 137, `OOMKilled=true`. CPU (amber): a quarter of one core for the same amount of work; the program is not killed, only paused between slices, so the wall-clock time grows from 1.4 s to 5.0 s while the processor time it needs stays about the same, and the kernel counts 42 throttled slices out of 55. Pids (blue): a cap of 20 processes; a program asking for 199 children is refused at the 20th. The note at the bottom says why they differ: memory that was handed out cannot be taken back, so the only answer is to kill; processor time can be shared out again a moment later, so the answer is to delay.

**1. What does the app really use? Measure before choosing.** Choosing a limit from a guess either wastes memory or kills the app. The capture starts the hardened Accounts API with four limits, runs the whole smoke test so the app has done real work, and reads the numbers two ways: with `docker stats` and from the kernel files. The helper `tools/cgroup_report.py` reads the cgroup (version 1) files:

```
 1  # print the cgroup (version 1) numbers a container can read about itself
 2  import pathlib
 3
 4  base = pathlib.Path("/sys/fs/cgroup")
 5  rows = [
 6      ("memory limit (bytes)", "memory/memory.limit_in_bytes"),
 7      ("memory soft limit (bytes)", "memory/memory.soft_limit_in_bytes"),
 8      ("memory in use now (bytes)", "memory/memory.usage_in_bytes"),
 9      ("memory highest so far (bytes)", "memory/memory.max_usage_in_bytes"),
10      ("times the limit was hit", "memory/memory.failcnt"),
11      ("process limit", "pids/pids.max"),
12      ("processes now", "pids/pids.current"),
13  ]
14  for label, name in rows:
15      print(f"{label:32} {(base / name).read_text().strip()}")
```

**What each part does:**

- Line 4 is the folder where the kernel shows a container its own cgroup (this is the version 1 layout).
- Lines 5 to 13 list seven labelled numbers and the file each one comes from.
- Lines 14 and 15 print each label and the file's text, so the output reads as a report.

```
# start the hardened app with the four limits and send the smoke test so it has done real work
$ docker run -d --name d05-lim --network d05-net -p 127.0.0.1:20500:8000 --memory 256m --memory-reservation 128m --cpus 1 --pids-limit 100 -v /tmp/d05-work/cgroup_report.py:/cgroup_report.py:ro -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real -e VALID_API_KEY=api-key-not-real d05-accounts-api:1.0-hardened >/dev/null

# what docker stats says
$ docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.CPUPerc}}\t{{.PIDs}}' d05-lim
NAME      MEM USAGE / LIMIT   MEM %     CPU %     PIDS
d05-lim   63.54MiB / 256MiB   24.82%    0.17%     4

# what the kernel files say (the memory number is a little larger: it also counts cached file pages)
$ docker exec d05-lim python3 /cgroup_report.py
memory limit (bytes)             268435456
memory soft limit (bytes)        134217728
memory in use now (bytes)        75771904
memory highest so far (bytes)    78008320
times the limit was hit          0
process limit                    100
processes now                    5

# what docker stored as settings (the swap value is double the memory because --memory-swap was not given)
$ docker inspect d05-lim --format 'Memory={{.HostConfig.Memory}} Reservation={{.HostConfig.MemoryReservation}} Swap={{.HostConfig.MemorySwap}} NanoCpus={{.HostConfig.NanoCpus}} PidsLimit={{.HostConfig.PidsLimit}}'
Memory=268435456 Reservation=134217728 Swap=536870912 NanoCpus=1000000000 PidsLimit=100

# change the memory limit of a running container
$ docker update --memory 192m --memory-swap 192m d05-lim
d05-lim

$ docker exec d05-lim python3 /cgroup_report.py | head -1
memory limit (bytes)             201326592
```

**How to read this output:**

- `docker stats --no-stream` prints `63.54MiB / 256MiB`, 24.82 percent, 4 processes. After the smoke test the app uses about **64 MB**, and 0.17 percent of a processor when idle.
- The kernel file `memory.usage_in_bytes` says 75771904, which is 72.3 MiB: about 9 MiB more than `docker stats`. Docker's documentation says `docker stats` removes cached file pages from the figure; I did not measure the cache separately here, so treat the gap as that and no more. Use the larger one when you are afraid of being killed.
- The soft limit (`--memory-reservation 128m`) shows as 134217728 and the hard limit (`--memory 256m`) as 268435456. A **hard limit** is the ceiling: going over it kills. A **soft limit** (reservation) is a target the kernel pushes back toward when the machine as a whole runs short of memory; it does not kill.
- `docker inspect` reports `Swap=536870912`, **double** the memory limit. When you give only `--memory`, Docker lets the container use the same amount again as swap (disk used as slow memory), so the program may reach 512 MB in total before it is killed. Production setups usually pass `--memory-swap` equal to `--memory` to switch swap off ([doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget) did so to make the kill visible).
- The limits can be changed on a running container: `docker update --memory 192m --memory-swap 192m` printed the container name and the kernel file then says 201326592 (192 MiB). Nothing was restarted.
- The limit chosen for the final setup, 256 MB, is about four times the measured use. That is a rule of thumb for a first guess, **not** a result of a load test: the capture used the smoke test, not many users at once. Real services are sized from a load test and from what the dashboards show over weeks.

**2. Memory: what the kill looks like.** The capture below also covers the process limit, and the CPU one follows after it. First memory: the app needs about 65 MB to start, and a limit of 40 MB is too little:

```
# pids limit: the program asks for up to 199 children, the container may hold 20 processes in total
$ docker run --rm --pids-limit 20 -v /tmp/d05-work/forkers.py:/forkers.py:ro accounts-api:1.0 python3 /forkers.py
fork number 20 was refused: Resource temporarily unavailable (errno 11)
children started before the refusal: 19

# memory: the app needs about 65 MB to start, so a limit of 40 MB is too little
$ docker run --name d05-oom --memory 40m --memory-swap 40m -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real d05-accounts-api:1.0-hardened; echo exit code: $?
exit code: 137

$ docker inspect d05-oom --format 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}} Status={{.State.Status}}'
OOMKilled=true ExitCode=137 Status=exited

# the same image with 128 MB starts, answers real requests and is not killed
$ docker run -d --name d05-ok --memory 128m --memory-swap 128m -p 127.0.0.1:20500:8000 --network d05-net -v /tmp/d05-work/cgroup_report.py:/cgroup_report.py:ro -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real -e VALID_API_KEY=api-key-not-real d05-accounts-api:1.0-hardened >/dev/null

$ python3 /tmp/d05-work/smoke_test.py http://127.0.0.1:20500 api-key-not-real | tail -2
transfer     200 {'status': 'ok', 'transfer': {'from_account_id': 11, 'to_account_id': 12, 'amount': 25.0}}
read back    200 {'id': 12, 'holder': 'Ravi', 'balance': 45.0}

$ docker inspect d05-ok --format 'OOMKilled={{.State.OOMKilled}} Status={{.State.Status}}'
OOMKilled=false Status=running

# the numbers the container can read about itself
$ docker exec d05-ok python3 /cgroup_report.py
memory limit (bytes)             134217728
memory soft limit (bytes)        9223372036854771712
memory in use now (bytes)        75784192
memory highest so far (bytes)    76582912
times the limit was hit          0
process limit                    max
processes now                    5
```

**How to read this output:**

- The pids test starts children until the kernel refuses. With `--pids-limit 20`, `fork number 20 was refused: Resource temporarily unavailable (errno 11)` and `children started before the refusal: 19`: twenty processes in total, one of them the program itself. The program received an ordinary error it can handle, not a kill. A fork bomb (a program that copies itself without end) therefore stops at the limit instead of freezing the host. The test program is `tools/forkers.py`; it was run **only** with a limit, never without.
- `--memory 40m --memory-swap 40m`: the container printed nothing, `exit code: 137` and `OOMKilled=true`. **No log line explains the death**: the kernel killed the process (signal 9, 128 plus 9 is 137, as in [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)) before the app could print anything. This is why you must read the `docker inspect` state and not only `docker logs` when a container vanishes. I did not narrow down the exact threshold between 40 MB and 128 MB.
- With `--memory 128m` the same image starts, answers all six smoke-test requests, and `OOMKilled=false`. The report at the end shows `memory highest so far (bytes) 76582912` (73 MiB), far under 128 MB, and `times the limit was hit` is 0. That counter (`memory.failcnt`) is a useful early warning: if it is above zero the container touched its ceiling even if it was not killed.

**3. CPU: slowed, not killed.** The helper `tools/burn.py` does a fixed amount of arithmetic, prints how long it took on the wall clock and how much processor time it used, then prints how often the kernel paused the container (`nr_throttled`):

```
# no cpu limit
$ docker run --rm -v /tmp/d05-work/burn.py:/burn.py:ro accounts-api:1.0 python3 /burn.py
wall clock 1.4 s, cpu time used 1.0 s
nr_periods 0
nr_throttled 0

# --cpus 0.25: a quarter of one core
$ docker run --rm --cpus 0.25 -v /tmp/d05-work/burn.py:/burn.py:ro accounts-api:1.0 python3 /burn.py
wall clock 5.0 s, cpu time used 1.1 s
nr_periods 55
nr_throttled 42

# --cpus 0.1: a tenth of one core
$ docker run --rm --cpus 0.1 -v /tmp/d05-work/burn.py:/burn.py:ro accounts-api:1.0 python3 /burn.py
wall clock 12.8 s, cpu time used 1.1 s
nr_periods 140
nr_throttled 140

# what the kernel was told for --cpus 0.25: a quota of 25000 microseconds in every period of 100000
$ docker run --rm --cpus 0.25 accounts-api:1.0 sh -c 'cat /sys/fs/cgroup/cpu/cpu.cfs_quota_us /sys/fs/cgroup/cpu/cpu.cfs_period_us'
25000
100000
```

**How to read this output:**

- With no limit: wall clock 1.4 s, cpu time 1.0 s, `nr_throttled 0`.
- `--cpus 0.25` means a **quota** of 25000 microseconds of processor time in every period of 100000 (the last block shows the two kernel numbers). The same work needed the same processor time (1.1 s) but took **5.0 s** of wall clock, and the kernel reports `nr_throttled 42` of `nr_periods 55`: in 42 of the 55 tenth-of-a-second periods the container used up its quota and was paused for the rest of the period.
- `--cpus 0.1`: wall clock 12.8 s, throttled in every period (140 of 140).
- **A warning about these numbers:** the machine has 2 cores and is shared with other work, which was not measured during the capture. The wall-clock figures are therefore noisy; the processor time (about 1.0 to 1.1 s each time) and the throttle counters are the evidence to trust.
- An app that is throttled does not crash: it just answers slower. That is why a CPU limit that is too low shows up as "the service is slow" and not as an error, and why Kubernetes advises care with CPU limits ([doc 09 section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)).

**4. Where the numbers go in a Compose file.** The settings of the hardened setup, in the compose keys of [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file): `mem_limit: 256m`, `memswap_limit: 256m`, `cpus: 1.0`, `pids_limit: 100`. Doc 04's `compose.prod.yaml` uses the other spelling, `deploy.resources.limits`, for the same budget ([doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)); both end up as the same kernel settings.

### Connecting back

The simple version said memory is killed, processor time is slowed and the process count is refused. The runs show each ending with its own evidence: exit code 137 and `OOMKilled=true` with no log line; a wall clock stretching from 1.4 to 5.0 to 12.8 seconds while the processor time stays near 1 second, with the kernel counting the pauses; and a `fork` refused at the 20th process with an ordinary error. The measured use (about 64 MB) is where the 256 MB in the later Compose file comes from.

---

## 5. Secrets: what not to do and what to do

### Simple version

A **secret** is a value that must stay private: a database password, a signing key, an API token. The common mistake is to write it into the image (in `ENV`, in `ARG`, or in a file copied in). An image is not private: it is copied to registries and to other machines, and anyone who can pull it can read everything in it, including things you thought you deleted. The right way is to keep the secret **outside** the image and hand it to the container **when it starts**, ideally as a small file that only the app can read.

### Real-life example

A spare key to the office. Taping it inside the front door of the office building (in the image) means everyone who ever walks past can use it, forever, and cutting a new lock does not take back the copies. Keeping it in a key safe that only the manager opens and handing it over at 9 a.m. each day (at run time) means the key is never lying around.

### Real-world use case

Every real service has a database password and an API key, and leaked credentials in public images are a regular cause of breaches. The same rule drives the secret objects of Kubernetes ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)), the credential store of Jenkins ([doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)) and the access tokens of Artifactory ([doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)): the secret lives in a store, and the platform injects it when the job or container starts.

### Technical deep dive: proven for real

![Where a secret leaks](../diagrams/doc05_secret_leaks.png)

**How to read this diagram:** the left side, in red, is three ways to put a secret into an image at build time, each with the place it can be read afterwards: an `ENV` line (visible in `docker inspect` of the image, in `docker history` and in every container), an `ARG` used by a `RUN` (visible in `docker history`, both the `ARG` line and the `RUN` line), and a file copied in and then deleted (still inside the layer of the `COPY` step). The right side, in green, is three ways that keep it out of the image: a build-time secret mount, a file mounted when the container starts (with only its path in the environment), and a secret store or orchestrator that injects it when the container starts. The note at the bottom is a warning: a plain `-e VALUE` at run time is better than baking it in, but `docker inspect` on the host still prints it, as the captures below show.

**1. Three bad ways, proven.** The capture builds three small images, each with a made-up secret, and then looks for it the way anyone with the image could. The Dockerfiles first:

```
1  FROM pybase:2
2  ENV DB_PASSWORD=testpw-not-real
3  CMD ["env"]
```

```
1  FROM pybase:2
2  ARG API_TOKEN
3  RUN echo "token has $(echo $API_TOKEN | wc -c) characters" > /tmp/note.txt
4  CMD ["cat", "/tmp/note.txt"]
```

```
1  FROM pybase:2
2  WORKDIR /app
3  COPY .env .
4  RUN echo "using the settings file" && python3 -c "import os; os.remove('/app/.env')"
5  CMD ["ls", "-a", "/app"]
```

**What each part does:**

- `Dockerfile.env`, line 2: `ENV DB_PASSWORD=testpw-not-real` stores the value in the image's settings. Every container made from it gets the variable.
- `Dockerfile.arg`, lines 2 and 3: `ARG API_TOKEN` takes a value at build time (`--build-arg API_TOKEN=...`); the `RUN` line uses it to compute a harmless note (it prints only the length of the token).
- `Dockerfile.deleted`, lines 3 and 4: `COPY .env .` puts a file with the password into the image, and the `RUN` deletes it with `os.remove` in the **next** step.

```
# way 1: the secret in ENV
$ cat Dockerfile.env; docker build -q -f Dockerfile.env -t d05-leak:env . >/dev/null
FROM pybase:2
ENV DB_PASSWORD=testpw-not-real
CMD ["env"]

$ docker run --rm d05-leak:env | grep DB_PASSWORD
DB_PASSWORD=testpw-not-real

$ docker image inspect d05-leak:env --format '{{json .Config.Env}}'
["PATH=/usr/local/bin:/usr/bin","DB_PASSWORD=testpw-not-real"]

$ docker history --no-trunc --format '{{.CreatedBy}}' d05-leak:env | grep DB_PASSWORD
ENV DB_PASSWORD=testpw-not-real

# way 2: the secret in ARG (the build argument value is made up)
$ cat Dockerfile.arg; docker build -q -f Dockerfile.arg --build-arg API_TOKEN=token-not-real-12345 -t d05-leak:arg . >/dev/null
FROM pybase:2
ARG API_TOKEN
RUN echo "token has $(echo $API_TOKEN | wc -c) characters" > /tmp/note.txt
CMD ["cat", "/tmp/note.txt"]

$ docker run --rm d05-leak:arg
token has 21 characters

$ docker history --no-trunc --format '{{.CreatedBy}}' d05-leak:arg | grep API_TOKEN
RUN |1 API_TOKEN=token-not-real-12345 /bin/sh -c echo "token has $(echo $API_TOKEN | wc -c) characters" > /tmp/note.txt # buildkit
ARG API_TOKEN=token-not-real-12345

$ docker image inspect d05-leak:arg --format '{{json .Config.Env}}'
["PATH=/usr/local/bin:/usr/bin"]

# way 3: copy a file in, delete it in a later step
$ cat Dockerfile.deleted; docker build -q -f Dockerfile.deleted -t d05-leak:deleted . >/dev/null
FROM pybase:2
WORKDIR /app
COPY .env .
RUN echo "using the settings file" && python3 -c "import os; os.remove('/app/.env')"
CMD ["ls", "-a", "/app"]

$ docker run --rm d05-leak:deleted
.
..

$ docker save d05-leak:deleted -o /tmp/d05-work/leak/deleted.tar && python3 layer_search.py /tmp/d05-work/leak/deleted.tar DB_PASSWORD
found in layer 4d0261835fbd...  file /app/.env  content: DB_PASSWORD=testpw-not-real
```

**How to read this output:**

- **ENV:** `docker run ... | grep DB_PASSWORD` prints it (the program can read it, as intended); but so does `docker image inspect` (`Config.Env`) and `docker history --no-trunc` (the `ENV` line). Nobody has to run the container.
- **ARG:** the running container prints only `token has 21 characters`, and `docker image inspect` shows an environment with **no** token: the `ARG` is not in the container, as [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) proved. But `docker history --no-trunc` prints **two** lines with the value: `ARG API_TOKEN=token-not-real-12345` and `RUN |1 API_TOKEN=token-not-real-12345 /bin/sh -c ...`. The image carries the build command with the value in it.
- **Deleted file:** `docker run ... ls -a /app` shows an empty folder (`.` and `..`): the file really is gone from the container's view. Yet `tools/layer_search.py`, which opens every layer of the saved image (`docker save` writes a tar file holding one tar per layer), prints `found in layer 4d0261835fbd... file /app/.env content: DB_PASSWORD=testpw-not-real`. The `COPY` layer still holds the file; the later `RUN` only added a "this file is deleted" marker on top ([doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) showed the same thing for size, [doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of) for how layers stack). Anyone can unpack the layer.
- The layer search is a small Python file; here it is, because you may need it to check your own images:

```
 1  """
 2  layer_search.py: look for a text inside every layer of a saved image.
 3
 4  usage: docker save IMAGE -o image.tar && python3 layer_search.py image.tar TEXT
 5  a saved image is a tar file that holds one tar file (a blob) per layer, so the search opens each blob
 6  """
 7  import io
 8  import sys
 9  import tarfile
10
11  archive, needle = sys.argv[1], sys.argv[2].encode()
12  outer = tarfile.open(archive)
13  for member in outer.getmembers():
14      if not member.isfile() or not member.name.startswith("blobs/sha256/") or member.size < 100:
15          continue
16      data = outer.extractfile(member).read()
17      try:
18          layer = tarfile.open(fileobj=io.BytesIO(data))
19          names = layer.getnames()
20      except tarfile.TarError:
21          continue
22      for entry in layer.getmembers():
23          if entry.isfile():
24              content = layer.extractfile(entry).read()
25              if needle in content:
26                  print(f"found in layer {member.name[13:25]}...  file /{entry.name}  content: {content.decode().strip()}")
```

**What each part does:**

- Line 11 reads the two command-line arguments: the saved image file and the text to look for.
- Lines 12 to 21 open the saved image, go through every large file under `blobs/sha256/` (layers are stored there), and try to open each as a tar archive; a file that is not one is skipped.
- Lines 22 to 25 search every file inside each layer for the text.
- Line 26 prints the layer's name, the file path and the content when found.

**2. A build-time secret that leaves no trace.** Sometimes a build really needs a secret (a token to download a private package). BuildKit, the build engine, has a **secret mount**: the secret appears as a file during **one** `RUN` step only, from a file on the build machine, and is never written to a layer:

```
1  FROM pybase:2
2  # the secret exists only while this one RUN step runs, at /run/secrets/api_token, and is never written to a layer
3  RUN --mount=type=secret,id=api_token python3 -c "print('token has', len(open('/run/secrets/api_token').read()), 'characters')" > /tmp/note.txt
4  CMD ["cat", "/tmp/note.txt"]
```

```
# build-time secret done properly: a secret mount
$ cat Dockerfile.mount; docker build -q -f Dockerfile.mount --secret id=api_token,src=api_token.txt -t d05-leak:mount . >/dev/null
FROM pybase:2
# the secret exists only while this one RUN step runs, at /run/secrets/api_token, and is never written to a layer
RUN --mount=type=secret,id=api_token python3 -c "print('token has', len(open('/run/secrets/api_token').read()), 'characters')" > /tmp/note.txt
CMD ["cat", "/tmp/note.txt"]

$ docker run --rm d05-leak:mount
token has 20 characters

# how many lines of the history contain the token
$ docker history --no-trunc --format '{{.CreatedBy}}' d05-leak:mount | grep -c 67890
0

# search every layer of the saved image for the token (no output means not found)
$ docker save d05-leak:mount -o /tmp/d05-work/leak/mount.tar && python3 layer_search.py /tmp/d05-work/leak/mount.tar token-not-real

$ docker run --rm d05-leak:mount ls /run/secrets 2>&1 | head -2
ls: cannot access '/run/secrets': No such file or directory
```

**How to read this output:**

- Line 3 of the Dockerfile, `RUN --mount=type=secret,id=api_token ...`, makes `/run/secrets/api_token` exist for this step. The build command passes the secret from a file with `--secret id=api_token,src=api_token.txt` (the value is the made-up `token-not-real-67890`).
- The container prints `token has 20 characters`: the step really read it.
- `docker history` has **0** lines containing the token, the layer search prints **nothing**, and `/run/secrets` does not exist in the finished image. The secret was used and left no trace.

**3. Run-time delivery: three levels, from weak to better.** First the weakest form that is still better than baking in: a plain `-e` variable. Then the file form, with a small script in the image:

```
 1  """
 2  entrypoint.py: turn NAME_FILE variables into NAME variables, then start the real command.
 3
 4  why: a secret is better delivered as a mounted file than as an environment variable
 5       (a file does not show up in docker inspect or in a compose config printout)
 6  how:  SECRET_KEY_FILE=/run/secrets/secret_key  ->  SECRET_KEY=<the content of that file>
 7        the same convention the official postgres image uses for POSTGRES_PASSWORD_FILE
 8  end:  os.execvp replaces this process with the command, so uvicorn keeps being process 1
 9  """
10  import os
11  import sys
12
13  for name in sorted(os.environ):
14      if name.endswith("_FILE") and len(name) > 5:
15          target = name[:-5]
16          if target in os.environ:
17              sys.exit(f"entrypoint: both {target} and {name} are set, use only one")
18          try:
19              with open(os.environ[name]) as handle:
20                  os.environ[target] = handle.read().rstrip("\n")
21          except OSError as exc:
22              sys.exit(f"entrypoint: cannot read {name}={os.environ[name]}: {exc}")
23
24  if len(sys.argv) < 2:
25      sys.exit("entrypoint: no command given")
26  os.execvp(sys.argv[1], sys.argv[1:])
```

**What each part does:**

- Lines 13 and 14 loop over the environment variables in alphabetical order and pick those whose name ends in `_FILE`.
- Lines 15 to 17 refuse to start if both `NAME` and `NAME_FILE` are set, so the source is never ambiguous.
- Lines 18 to 22 read the file named in the variable, strip the final newline, and set `NAME` to its content. A file that cannot be read stops the start with a clear message.
- Lines 24 to 26 refuse to run with no command, then call `os.execvp`: the script **replaces itself** with the real command, so uvicorn becomes the process that receives signals, as [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters) required of an entrypoint. (The convention `NAME_FILE` is the same one the official `postgres` image uses for `POSTGRES_PASSWORD_FILE`.)

```
# the weak spot of every runtime setting: a plain -e value is visible to anyone who can run docker commands on the host
$ docker run -d --name d05-s1 --network d05-net -p 127.0.0.1:20500:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real-0123456789abcdef0123 -e VALID_API_KEY=api-key-not-real d05-accounts-api:1.0-hardened >/dev/null

$ docker inspect d05-s1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -E 'SECRET_KEY|VALID_API_KEY|DATABASE_URL'
DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts
SECRET_KEY=secret-key-not-real-0123456789abcdef0123
VALID_API_KEY=api-key-not-real

$ docker exec d05-s1 python3 -c "print([l for l in open('/proc/1/environ').read().split(chr(0)) if l.startswith('SECRET_KEY')])"
['SECRET_KEY=secret-key-not-real-0123456789abcdef0123']

# better: the secret is a file, mounted read only, and only its path is an environment variable. first try: the file is mode 600 and owned by root, the app user is 10001
$ ls -l /tmp/d05-work/secrets
total 8
-rw------- 1 root root 16 Dec 27 12:11 api_key
-rw------- 1 root root 40 Dec 27 12:11 secret_key

$ docker run --rm --network d05-net -v /tmp/d05-work/secrets/secret_key:/run/secrets/secret_key:ro -e SECRET_KEY_FILE=/run/secrets/secret_key d05-accounts-api:1.0-hardened python3 -c 'print(1)'
entrypoint: cannot read SECRET_KEY_FILE=/run/secrets/secret_key: [Errno 13] Permission denied: '/run/secrets/secret_key'

# second try: make the file readable by others (mode 444), the app user can read it now
$ ls -l /tmp/d05-work/secrets
total 8
-r--r--r-- 1 root root 16 Dec 27 12:11 api_key
-r--r--r-- 1 root root 40 Dec 27 12:11 secret_key

$ docker run -d --name d05-s2 --network d05-net -p 127.0.0.1:20500:8000 -v /tmp/d05-work/secrets/secret_key:/run/secrets/secret_key:ro -v /tmp/d05-work/secrets/api_key:/run/secrets/api_key:ro -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY_FILE=/run/secrets/secret_key -e VALID_API_KEY_FILE=/run/secrets/api_key d05-accounts-api:1.0-hardened >/dev/null

$ docker inspect d05-s2 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -E 'SECRET_KEY|VALID_API_KEY|DATABASE_URL'
DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts
SECRET_KEY_FILE=/run/secrets/secret_key
VALID_API_KEY_FILE=/run/secrets/api_key

# the value does not appear in docker inspect, but is the app really using it? sign a token and verify it with the file content as the key
$ python3 /tmp/d05-work/check_token.py http://127.0.0.1:20500 $(cat /tmp/d05-work/secrets/secret_key)
token verified with the key you gave: sub = check1798373497

$ python3 /tmp/d05-work/check_token.py http://127.0.0.1:20500 a-different-key-0123456789abcdef0123456789
token does NOT verify with the key you gave

# and the api key of the transfer endpoint comes from the other file
$ python3 /tmp/d05-work/smoke_test.py http://127.0.0.1:20500 $(cat /tmp/d05-work/secrets/api_key) | grep transfer
transfer     200 {'status': 'ok', 'transfer': {'from_account_id': 15, 'to_account_id': 16, 'amount': 25.0}}

# honest limit: the entrypoint put the value into the environment of the app process, so a process inside the container can still see it
$ docker exec d05-s2 python3 -c "print([l.split('=')[0] for l in open('/proc/1/environ').read().split(chr(0)) if 'SECRET' in l or 'API_KEY' in l])"
['SECRET_KEY_FILE', 'VALID_API_KEY_FILE', 'SECRET_KEY', 'VALID_API_KEY']
```

**How to read this output:**

- **Level 1, plain `-e`:** `docker inspect` of the **container** prints `SECRET_KEY=...`, `VALID_API_KEY=...` and the database URL with its password, to anyone who can run docker commands on the host; and `/proc/1/environ` inside the container shows the value to any process in it. Better than the image (it is not copied to a registry), not private.
- **Level 2, a mounted file, first try:** the host files are mode 600 and owned by root, the app user is 10001: the entrypoint stops with `Permission denied: '/run/secrets/secret_key'`. This is the failure you will meet first. A mounted file keeps the **host file's owner and mode**. Second try: `chmod 444` lets the app read it (a stricter fix, `chown 10001` and mode 400, is used in [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)).
- With the files readable, the container starts and `docker inspect` shows only `SECRET_KEY_FILE=/run/secrets/secret_key`, `VALID_API_KEY_FILE=...`, `DATABASE_URL_FILE=...`: **paths, not values**. Note the database URL is a secret too (it holds the password), so it is also delivered as a file.
- **Is the value really used?** `tools/check_token.py` logs in to the running API and tries to verify the returned login token with a key. With the file's content as the key: `token verified with the key you gave`. With a different key: `token does NOT verify`. So the app signs tokens with the key that arrived by file. The transfer with the API key from the other file returned 200.
- **The honest limit:** the last block lists the environment of process 1 and it **does** contain `SECRET_KEY` and `VALID_API_KEY`, because the entrypoint put them there for the app to read. So a file secret keeps the value out of `docker inspect`, out of the image, out of `docker compose config` and out of shell history, but not out of the process's own environment. An app that reads the file itself (many frameworks support this) avoids even that. The Accounts API reads plain variables, so the entrypoint is the bridge.
- **A real finding about the key itself.** A short signing key is its own weakness. Signing one token with a 19-character key made the JWT library print `InsecureKeyLengthWarning: The HMAC key is 19 bytes long, which is below the minimum recommended length of 32 bytes`; a 64-character key made by `secrets.token_hex(32)` printed no warning (capture `o2_key_length` below). The file keys used in this doc are at least 40 characters.

```
# a signing key that is too short: the library warns on the first token it signs (the key here is 19 characters and made up)
$ docker run --rm -e SECRET_KEY=secret-key-not-real accounts-api:1.0 python3 -c "from app.security import create_access_token; create_access_token({'sub': 'x'}); print('token created')" 2>&1 | cut -c1-200
/usr/local/lib/python3.13/site-packages/jwt/api_jwt.py:149: InsecureKeyLengthWarning: The HMAC key is 19 bytes long, which is below the minimum recommended length of 32 bytes for SHA256. See RFC 7518 
  return self._jws.encode(
token created

# and with a 64 character key made by secrets.token_hex(32) (not shown, random): no warning
$ docker run --rm -e SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))') accounts-api:1.0 python3 -c "from app.security import create_access_token; create_access_token({'sub': 'x'}); print('token created, no warning above this line')" 2>&1 | cut -c1-200
token created, no warning above this line
```

**How to read this output:** the first run signs one token with the made-up 19-character key and gets the warning, then still prints `token created`: the warning is advice, not a refusal. The second uses a random 64-character hexadecimal key and the warning is gone. Generate a real key the same way, and never reuse the demo values.

**4. Level 3: a secret store.** In production the files or variables come from a store: Kubernetes Secrets ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), mounted as files or injected as variables), Docker/Compose secrets ([section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) runs this for real), Jenkins credentials ([doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)) or a vault. The pattern is always the same as level 2: **the platform holds it, the container receives it at start**. Also remember: `.env` files must not be committed, and `.dockerignore` must list them, as [doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build) showed.

### Connecting back

The simple version said an image is not private and a secret belongs outside it. The runs prove each wrong place: the `ENV` value in `docker inspect` and `docker history`, the `ARG` value in two history lines, and the deleted `.env` found by opening the layer. They prove the right places too: the secret mount leaves no trace anywhere; the mounted file keeps the values out of `docker inspect` (and the app really uses them, shown by the token check). The key safe of the example is the mounted file; the honest note about `/proc/1/environ` is that the manager's key, once handed over, is still in the app's pocket.
