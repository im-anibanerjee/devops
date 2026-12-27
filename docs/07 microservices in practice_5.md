# 07 — Microservices in practice, part 5 of 5: containers, Compose, what was captured, and the questions

[Part 4](07%20microservices%20in%20practice_4.md) ended with the code complete: a gateway, three services, a correlation id and a saga, all run as plain processes. This part **packages the four programs as four container images** and starts them with **Docker Compose** ([section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)), using the patterns of [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line): one network where the names resolve ([doc 03](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)), health checks and `depends_on` for the start order, one named volume per database, and one published port. Then it breaks things again, this time in containers: **pause**, **stop**, **kill**. The last two sections are the honesty page of the doc ([section 10](#10-how-the-output-in-this-doc-was-actually-captured)) and the interview questions with the practice questions ([section 11](#11-interview-questions-and-practice-questions)).

What ran for real: four images built with Docker here, four containers on one network with three volumes, every request and log line of the section, and the failures. What is a stand-in: the base image (`pybase:2`, not `python:3.13-slim`) and the packages (from a folder of wheels, not from PyPI). Both are shown side by side so that the file you would run on your own machine is in front of you.

**Common questions about this part, and where each one is answered:**

- How do four services become four images from one Dockerfile? → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)
- How does Compose start them in the right order and let them find each other by name? → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)
- Why is only the gateway reachable from outside? → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)
- What happens to the data when the containers are removed, and when the volumes are removed too? → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)
- What do pause, stop and kill do to a service, and what does a restart policy do? → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)
- Why do these images run as root, and what would change that? → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)
- What exactly was run for real, what was a stand-in, and what was not run? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about all this, and what is a short answer? → [section 11](#11-interview-questions-and-practice-questions)
- Where is every helper file of this doc shown in full, line by line? → [section 9](#9-every-helper-file-of-this-doc-in-full)

---

## 8. Packaging the services as containers and running them with Compose

### Simple version

A **container image** is a sealed box holding a program and everything it needs. The four services are the **same kind of program** (FastAPI), so one Dockerfile builds all four boxes; the only difference is a build argument that names which folder goes inside. **Compose** is the list that says: start these four boxes, put them on one private network so that they can call each other by name, give each one a drive for its database file, start them in the right order (a service only after the ones it needs are healthy), and open **one** door to the outside, the gateway's.

### Real-life example

Four food stalls in a food court. They are built from the same kit (one Dockerfile), each with a different menu (the `SERVICE` argument). The court has one internal corridor where stalls can call each other by stall name (the network), a lockable cupboard per stall for its own cash drawer (the volume), and **one** public counter facing the street (the published port). The manager's opening sheet (`compose.yaml`) says who opens first: the cash stall and the mail stall, then the transfer stall, then the counter.

### Real-world use case

This is how a small team runs a multi-service system on one server, in a demo, or on a developer's laptop: `docker compose up` gives the whole system. It is also the **rehearsal for Kubernetes**: every idea in the file has a Kubernetes twin (a Service name for the network name, a PersistentVolumeClaim for the volume, a readiness probe for the health check, a Secret for the key). Doc 13 builds that twin for the FastAPI app ([doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)), and the pipeline that would build the four images and test them is [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line).

### Technical deep dive

**1. One Dockerfile for four images.** The file that was **built and run here** (stand-in base image and local wheels):

```
 1  # the file that was built and run for doc 07: same plan, stand-in base image, packages from a local wheels folder
 2  # the real project line is: FROM python:3.13-slim
 3  FROM pybase:2
 4  ENV PYTHONUNBUFFERED=1 \
 5      PYTHONDONTWRITEBYTECODE=1
 6  WORKDIR /code
 7  COPY requirements.txt .
 8  # wheels folder replaces the download from pypi, the real project line is: RUN pip install --no-cache-dir -r requirements.txt
 9  COPY wheels /wheels
10  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /usr/local/lib/python3.13/site-packages -r requirements.txt
11  ARG SERVICE
12  COPY common ./common
13  COPY ${SERVICE} ./service
14  ENV SERVICE_NAME=${SERVICE} \
15      PYTHONPATH=/code \
16      DB_PATH=/data/${SERVICE}.db
17  RUN mkdir -p /data
18  EXPOSE 8000
19  HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=3 \
20    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"]
21  CMD ["python3", "-m", "uvicorn", "--app-dir", "service", "main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each part does:**

- Line 3: `FROM pybase:2`, the stand-in for the real `python:3.13-slim` (the machine that made this doc cannot reach Docker Hub; [doc 02](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) explains the stand-in). Lines 4 and 5: `PYTHONUNBUFFERED=1` so log lines are written at once, and `PYTHONDONTWRITEBYTECODE=1` so no `.pyc` files are written into the image.
- Line 6: the working folder. Line 7: copy **only `requirements.txt`** first. Line 9: copy the folder of wheels (the pre-downloaded packages). Line 10: install from that folder with no internet (`--no-index --find-links /wheels`) into the Python's `site-packages`. The comment on line 8 gives the real line: `pip install --no-cache-dir -r requirements.txt`. These steps come **before** any of our code, so a code change does not repeat the install ([the cache rule of doc 02](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)).
- **Line 11: `ARG SERVICE`**, placed **after** the install on purpose. A build argument changes the cache key of every step after it, so putting it late keeps steps 1 to 6 identical for all four builds.
- Line 12: copy the shared plumbing, `common/`. Line 13: **copy the one service folder** named by the argument to `./service`. So `docker build --build-arg SERVICE=accounts` puts `accounts/` inside; `SERVICE=gateway` puts `gateway/` inside.
- Lines 14 to 16: set the service name (read by `common/logs.py`), `PYTHONPATH=/code` (so `from common...` works) and the default database path `/data/<service>.db`. Line 17: make the `/data` folder; Compose will put a volume there.
- Line 18: `EXPOSE 8000` (documentation only; it opens nothing, [doc 03](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)). Lines 19 and 20: **`HEALTHCHECK`**: every 5 seconds run a one-line Python that opens `/healthz` and fails if it does not answer; the container is reported `healthy` after it passes ([doc 04's health checks](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem); there is no `curl` in the image, so Python is the tool). Line 21: the command, in **exec form** (JSON list) so that `uvicorn` is process 1 and receives the stop signal.

The file for a machine with internet differs in three lines (`FROM python:3.13-slim`, no `COPY wheels`, the plain `pip install`):

```
 1  # one Dockerfile for all four services: docker build --build-arg SERVICE=accounts -t d07-accounts:1 .
 2  # for a machine with internet (not run here, see Dockerfile.offline for the one that was run)
 3  FROM python:3.13-slim
 4  ENV PYTHONUNBUFFERED=1 \
 5      PYTHONDONTWRITEBYTECODE=1
 6  WORKDIR /code
 7  # requirements first, the same layer is reused by all four builds
 8  COPY requirements.txt .
 9  RUN pip install --no-cache-dir -r requirements.txt
10  # the build argument starts here, so the install layer above is shared
11  ARG SERVICE
12  COPY common ./common
13  COPY ${SERVICE} ./service
14  ENV SERVICE_NAME=${SERVICE} \
15      PYTHONPATH=/code \
16      DB_PATH=/data/${SERVICE}.db
17  RUN mkdir -p /data
18  EXPOSE 8000
19  HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=3 \
20    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"]
21  # exec form so uvicorn is process 1 and receives SIGTERM
22  CMD ["python3", "-m", "uvicorn", "--app-dir", "service", "main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each part does:** the same plan: lines 8 and 9 install the requirements before the code ("requirements first, the same layer is reused by all four builds", the comment on line 7); line 11 `ARG SERVICE` after it; lines 12 and 13 copy `common` and the one service; lines 14 to 16 set the environment; line 22 starts uvicorn in exec form (the comment on line 21). **This real file was not built here** (Docker Hub is unreachable); `Dockerfile.offline` is the one that was.

```
$ docker build --no-cache --progress=plain -f Dockerfile.offline --build-arg SERVICE=accounts -t d07-accounts:1 .   (steps only)
#5 [1/8] FROM docker.io/library/pybase:2
#6 [2/8] WORKDIR /code
#7 [3/8] COPY requirements.txt .
#8 [4/8] COPY wheels /wheels
#9 [5/8] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /usr/local/lib/python3.13/site-packages -r requirements.txt
#10 [6/8] COPY common ./common
#11 [7/8] COPY accounts ./service
#12 [8/8] RUN mkdir -p /data

$ docker build --progress=plain -f Dockerfile.offline --build-arg SERVICE=gateway -t d07-gateway:1 .   (steps and which were cached)
#4 [1/8] FROM docker.io/library/pybase:2
#6 [4/8] COPY wheels /wheels
#6 CACHED
#7 [5/8] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /usr/local/lib/python3.13/site-packages -r requirements.txt
#7 CACHED
#8 [7/8] COPY gateway ./service
#8 CACHED
#9 [3/8] COPY requirements.txt .
#9 CACHED
#10 [2/8] WORKDIR /code
#10 CACHED
#11 [6/8] COPY common ./common
#11 CACHED
#12 [8/8] RUN mkdir -p /data
#12 CACHED
```

**How to read this output:** the first build used `--no-cache`, so every step ran: eight steps, the install being step 5. The second command built the **gateway** from the same Dockerfile with a different `SERVICE`, and every step shows `CACHED`: steps 1 to 6 are shared with the first build, as designed. A caveat, said plainly: `COPY gateway ./service` (step 7) was also cached here, because an earlier build of the same gateway files had already made that layer on this machine; on a clean machine step 7 would run and steps 1 to 6 would still be reused. The point of the order is visible either way: **one install, four images**.

```
$ docker images --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}" | grep -E "REPOSITORY|d07-"
REPOSITORY:TAG                                                   SIZE
d07-accounts:1                                                   181MB
d07-notifications:1                                              181MB
d07-gateway:1                                                    181MB
d07-transfers:1                                                  181MB
```

**How to read this output:** four images, each shown as 181 MB. Docker reports each image's **full** size, so the four numbers do not add up on disk: the layers they share (the base and the installed packages) are stored once. (181 MB is the stand-in base plus FastAPI and its dependencies; the `python:3.13-slim` version would be a different size, which was not measured here.)

**2. The Compose file.**

```
 1  # four services, one network, one database file per service on its own named volume
 2  # run: docker compose -p d07-accounts up -d --build   (the project name decides the container and volume names)
 3  name: accounts
 4
 5  x-service: &service
 6    restart: unless-stopped
 7    networks: [backend]
 8    environment: &common-env
 9      CALL_TIMEOUT: "2"
10      CALL_RETRIES: "2"
11      BREAKER_FAILURES: "5"
12      BREAKER_OPEN_SECONDS: "5"
13      WEBHOOK_SECRET: whsec-made-up-test-value
14
15  services:
16    accounts:
17      <<: *service
18      image: d07-accounts:1
19      build: {context: ., args: {SERVICE: accounts}}
20      volumes: [accounts-data:/data]
21
22    notifications:
23      <<: *service
24      image: d07-notifications:1
25      build: {context: ., args: {SERVICE: notifications}}
26      volumes: [notifications-data:/data]
27
28    transfers:
29      <<: *service
30      image: d07-transfers:1
31      build: {context: ., args: {SERVICE: transfers}}
32      volumes: [transfers-data:/data]
33      environment:
34        <<: *common-env
35        ACCOUNTS_URL: http://accounts:8000
36        NOTIFICATIONS_URL: http://notifications:8000
37      depends_on:
38        accounts: {condition: service_healthy}
39        notifications: {condition: service_healthy}
40
41    gateway:
42      <<: *service
43      image: d07-gateway:1
44      build: {context: ., args: {SERVICE: gateway}}
45      # the only published port: the services have no way in from outside the network
46      ports: ["127.0.0.1:20700:8000"]
47      environment:
48        <<: *common-env
49        API_KEY: key-made-up-test-value
50        ACCOUNTS_URL: http://accounts:8000
51        TRANSFERS_URL: http://transfers:8000
52        NOTIFICATIONS_URL: http://notifications:8000
53      depends_on:
54        transfers: {condition: service_healthy}
55
56  networks:
57    backend:
58
59  volumes:
60    accounts-data:
61    transfers-data:
62    notifications-data:
```

**What each part does:**

- Line 3: `name: accounts`, the **project name**. It decides the names of the containers, the network and the volumes. This doc's runs use `docker compose -p d07-accounts` to prefix everything with `d07-` (the rule of the shared machine), which overrides the line; on your machine without `-p` the names start with `accounts`, as in [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line).
- Lines 5 to 13: an **extension field and an anchor**. `x-service` is a name that starts with `x-`, which Compose ignores, so it is free to hold something reusable; `&service` labels it, and `<<: *service` (lines 17, 23, 29, 42) **merges** it into each service: `restart: unless-stopped` (line 6, restart after a crash or a reboot unless the owner stopped it), `networks: [backend]` (line 7) and the shared `environment` (lines 8 to 13, itself labelled `&common-env`): `CALL_TIMEOUT` 2 s, `CALL_RETRIES` 2, `BREAKER_FAILURES` 5, `BREAKER_OPEN_SECONDS` 5 and the **made-up** `WEBHOOK_SECRET`. These are the knobs of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), set for a realistic mix instead of the experiment values.
- Lines 16 to 20, `accounts`: the image name `d07-accounts:1`, the build (`context: .`, `args: {SERVICE: accounts}`) and a **named volume** `accounts-data` mounted at `/data`, where the database file lives (`DB_PATH=/data/accounts.db`, [doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)). Lines 22 to 26, `notifications`: the same shape.
- Lines 28 to 39, `transfers`: the same, plus two things. **Lines 33 to 36 set `environment` again**: a merge replaces a whole key, it does not add to it, so the shared variables are merged **again** with `<<: *common-env` (line 34) before the two URLs are added. `ACCOUNTS_URL: http://accounts:8000` uses the **service name** as the host, which Compose's network resolves ([doc 03](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)). Lines 37 to 39: **`depends_on` with `condition: service_healthy`**: transfers starts only after accounts and notifications report healthy (their `HEALTHCHECK` from the Dockerfile).
- Lines 41 to 54, `gateway`: **line 46 is the only `ports:` in the file**: `127.0.0.1:20700:8000` publishes the gateway's port 8000 on the host's port 20700, **on the loopback address only** ([doc 03](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)), so even other machines on the network cannot reach it. It has the key (made up), the three URLs, and `depends_on: transfers`, so the start order is accounts and notifications, then transfers, then the gateway.
- Lines 56 to 62: the network `backend` and the three volumes, declared by name.

The override that was run here, which swaps the Dockerfile for the offline one (the same idea as the override files of [doc 04](04%20docker%20compose_5.md#10-development-against-production-override-files)):

```
 1  # the override that was used here: same services, built from Dockerfile.offline (needs a wheels/ folder in the context)
 2  # run: docker compose -p d07-accounts -f compose.yaml -f compose.offline.yaml up -d --build
 3  services:
 4    accounts:
 5      build: {dockerfile: Dockerfile.offline}
 6    notifications:
 7      build: {dockerfile: Dockerfile.offline}
 8    transfers:
 9      build: {dockerfile: Dockerfile.offline}
10    gateway:
11      build: {dockerfile: Dockerfile.offline}
```

**What each part does:** for each of the four services only the `build` section is merged, setting `dockerfile: Dockerfile.offline`; everything else comes from `compose.yaml`. The command that was run is `docker compose -p d07-accounts -f compose.yaml -f compose.offline.yaml up -d`: two `-f` files are merged in order.

![The four containers in Compose](../diagrams/doc07_compose_stack.png)

**How to read this diagram:** at the left is your machine, with `curl` on `127.0.0.1:20700`. The green arrow is the **published port**, the only way in. The big dashed box is the network `d07-accounts_backend`; inside it the four containers: the amber gateway and the three blue services. The small black arrow from the gateway to transfers stands for the calls between services (by name, inside the network). Under each of the three services is a purple **volume** mounted at `/data`; the gateway has none because it keeps no data. The note on the left gives the start order that `depends_on` enforces. The bottom line is the security rule: the three services have **no published port**, so from outside the network they cannot be reached at all.

**3. Start the stack: run for real.**

```
$ docker compose -p d07-accounts -f compose.yaml -f compose.offline.yaml up -d
 Volume d07-accounts_transfers-data Creating 
 Network d07-accounts_backend Creating 
 Volume d07-accounts_accounts-data Creating 
 Volume d07-accounts_notifications-data Creating 
 Volume d07-accounts_notifications-data Created 
 Volume d07-accounts_accounts-data Created 
 Volume d07-accounts_transfers-data Created 
 Network d07-accounts_backend Created 
 Container d07-accounts-notifications-1 Started 
 Container d07-accounts-accounts-1 Started 
 Container d07-accounts-notifications-1 Healthy 
 Container d07-accounts-accounts-1 Healthy 
 Container d07-accounts-transfers-1 Started 
 Container d07-accounts-transfers-1 Healthy 
 Container d07-accounts-gateway-1 Started 
$ docker compose -p d07-accounts ps --format "table {{.Name}}\t{{.Service}}\t{{.Status}}\t{{.Ports}}"
NAME                           SERVICE         STATUS                    PORTS
d07-accounts-accounts-1        accounts        Up 21 seconds (healthy)   8000/tcp
d07-accounts-gateway-1         gateway         Up 10 seconds (healthy)   127.0.0.1:20700->8000/tcp
d07-accounts-notifications-1   notifications   Up 21 seconds (healthy)   8000/tcp
d07-accounts-transfers-1       transfers       Up 15 seconds (healthy)   8000/tcp
$ docker volume ls --filter name=d07-accounts
d07-accounts_accounts-data
d07-accounts_notifications-data
d07-accounts_transfers-data
$ docker network ls --filter name=d07-accounts
d07-accounts_backend
```

**How to read this output:** Compose creates the three volumes and the network, then starts containers in the order of `depends_on`: **notifications and accounts first**, both reported `Healthy`, then **transfers**, `Healthy`, then the **gateway** `Started`. The `ps` listing (taken about 10 to 20 seconds after) shows all four `(healthy)` and only one with a port mapping: `127.0.0.1:20700->8000/tcp`; the other three show `8000/tcp`, the port the image exposes **inside** the network, with no arrow to the host. The last two commands list the three volumes and the one network, all prefixed `d07-accounts`.

**4. Use it, and prove the walls: run for real.**

```
$ curl -s -X POST .../accounts (twice) and a transfer, all through the gateway on 20700
{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false}
{"id":2,"holder":"Ben","balance_cents":500,"frozen":false}
{"id":"2656e9733f","from_id":1,"to_id":2,"amount_cents":2500,"state":"COMPLETED","reason":null,"correlation_id":"87d4eb7d69ec"}
[{"id":1,"holder":"Asha","balance_cents":7500,"frozen":false},{"id":2,"holder":"Ben","balance_cents":3000,"frozen":false}]
$ curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:20701/healthz   (the accounts service has no published port)
000
$ docker compose exec transfers python3 -c "<resolve and call accounts by name>"
accounts -> 172.24.0.3
{"status":"ok","service":"accounts"}
$ docker compose logs | grep cid=<id of the transfer> | sort by time   (the prefix is the container, the rest is the log line)
transfers-1 | 12:20:50.728 service=transfers cid=87d4eb7d69ec event=transfer_state transfer_id=2656e9733f state=PENDING reason=-
accounts-1 | 12:20:50.743 service=accounts cid=87d4eb7d69ec event=moved kind=debit account=1 amount_cents=2500 transfer_id=2656e9733f
accounts-1 | 12:20:50.745 service=accounts cid=87d4eb7d69ec event=request method=POST path=/accounts/1/debit status=200 ms=3.6
transfers-1 | 12:20:50.747 service=transfers cid=87d4eb7d69ec event=call target=accounts method=POST path=/accounts/1/debit attempt=1 outcome=ok ms=19
transfers-1 | 12:20:50.748 service=transfers cid=87d4eb7d69ec event=transfer_state transfer_id=2656e9733f state=DEBITED reason=-
accounts-1 | 12:20:50.752 service=accounts cid=87d4eb7d69ec event=moved kind=credit account=2 amount_cents=2500 transfer_id=2656e9733f
accounts-1 | 12:20:50.755 service=accounts cid=87d4eb7d69ec event=request method=POST path=/accounts/2/credit status=200 ms=4.4
transfers-1 | 12:20:50.756 service=transfers cid=87d4eb7d69ec event=call target=accounts method=POST path=/accounts/2/credit attempt=1 outcome=ok ms=8
transfers-1 | 12:20:50.757 service=transfers cid=87d4eb7d69ec event=transfer_state transfer_id=2656e9733f state=COMPLETED reason=-
notifications-1 | 12:20:50.764 service=notifications cid=87d4eb7d69ec event=stored event_id=2656e9733f:COMPLETED transfer_id=2656e9733f
notifications-1 | 12:20:50.765 service=notifications cid=87d4eb7d69ec event=request method=POST path=/events status=200 ms=4.5
transfers-1 | 12:20:50.766 service=transfers cid=87d4eb7d69ec event=call target=notifications method=POST path=/events attempt=1 outcome=ok ms=9
transfers-1 | 12:20:50.767 service=transfers cid=87d4eb7d69ec event=request method=POST path=/transfers status=201 ms=45.1
gateway-1 | 12:20:50.768 service=gateway cid=87d4eb7d69ec event=call target=transfers method=POST path=/transfers attempt=1 outcome=ok ms=49
gateway-1 | 12:20:50.769 service=gateway cid=87d4eb7d69ec event=request method=POST path=/transfers status=201 ms=49.7
```

**How to read this output:**

- Two accounts and a transfer through port 20700, all as in [section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id): Asha 7500, Ben 3000 afterwards.
- `curl` to `127.0.0.1:20701/healthz`, which **worked in process mode**, now prints `000`: curl's code for "no connection". The accounts container has no published port, so the host has no way in: **the wall is real**.
- Inside the network the wall has a door: `docker compose exec transfers python3 -c ...` resolves `accounts` to `172.24.0.3` and gets `{"status":"ok","service":"accounts"}`. The name works only **inside** the network; the address was assigned by Docker and will differ on another run ([doc 03](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)).
- The last block is `docker compose logs` filtered by the id of the transfer, sorted by time. The prefix (`transfers-1 |`) is the container. These are **the same 15 lines** as the process run of [section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) (transfers 7, accounts 4, notifications 2, gateway 2), only with other times and numbers. Same code, same log lines, in a container: that is what "twelve-factor logs on standard output" buys ([doc 06](06%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)).

**5. What is inside a container, and the root user: run for real.**

```
$ docker compose exec accounts id      (which user the service runs as)
uid=0(root) gid=0(root) groups=0(root)
$ docker inspect --format "{{.Name}} restart={{.HostConfig.RestartPolicy.Name}} health={{.State.Health.Status}}" (all four)
/d07-accounts-accounts-1 restart=unless-stopped health=healthy
/d07-accounts-gateway-1 restart=unless-stopped health=starting
/d07-accounts-notifications-1 restart=unless-stopped health=healthy
/d07-accounts-transfers-1 restart=unless-stopped health=healthy
$ docker compose exec accounts env | grep -E "SERVICE_NAME|DB_PATH|PYTHONPATH|CALL_|BREAKER_"
BREAKER_FAILURES=5
BREAKER_OPEN_SECONDS=5
CALL_RETRIES=2
CALL_TIMEOUT=2
DB_PATH=/data/accounts.db
PYTHONPATH=/code
SERVICE_NAME=accounts
$ docker compose exec gateway env | grep -E "_URL|CALL_|BREAKER_"
ACCOUNTS_URL=http://accounts:8000
BREAKER_FAILURES=5
BREAKER_OPEN_SECONDS=5
CALL_RETRIES=2
CALL_TIMEOUT=2
NOTIFICATIONS_URL=http://notifications:8000
TRANSFERS_URL=http://transfers:8000
$ docker compose exec accounts ls -l /data
20480 accounts.db
```

**How to read this output:**

- `id` says **`uid=0(root)`**: the services run as **root** inside their containers. The Dockerfile has no `USER` line, and this doc did **not** harden them. That is a known gap, kept on purpose: [doc 05's section on non-root users](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) shows the one-line fix (`USER`, a numbered user, a writable `/data` for that user) and [the hardened Compose file](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) adds read-only file systems and dropped capabilities. A service that writes only to `/data` is a good candidate.
- The `docker inspect` lines show the **restart policy** (`unless-stopped`) and the health status of each container. The gateway said `starting` in this snapshot, because it was taken seconds after the start and the health check needs its first passes; the other three had already reached `healthy`.
- The environment of accounts shows what Compose injected: `SERVICE_NAME`, `DB_PATH=/data/accounts.db`, `PYTHONPATH=/code` and the four resilience variables. The gateway's shows the three URLs **by name**. `ls /data` shows the database file (20480 bytes) on the volume.

**6. Data: containers die, volumes stay: run for real.**

```
$ docker compose down            (containers and network removed, volumes kept)
 Container d07-accounts-notifications-1 Removed 
 Container d07-accounts-accounts-1 Stopped 
 Container d07-accounts-accounts-1 Removing 
 Container d07-accounts-accounts-1 Removed 
 Network d07-accounts_backend Removing 
 Network d07-accounts_backend Removed 
$ docker volume ls --filter name=d07-accounts
d07-accounts_accounts-data
d07-accounts_notifications-data
d07-accounts_transfers-data
$ docker compose up -d, then GET /accounts
[{"id":1,"holder":"Asha","balance_cents":7400,"frozen":false},{"id":2,"holder":"Ben","balance_cents":3100,"frozen":false}]
$ docker compose down -v         (volumes removed too)
 Volume d07-accounts_notifications-data Removing 
 Volume d07-accounts_transfers-data Removing 
 Volume d07-accounts_transfers-data Removed 
 Volume d07-accounts_accounts-data Removing 
 Volume d07-accounts_notifications-data Removed 
 Volume d07-accounts_accounts-data Removed 
$ docker compose up -d, then GET /accounts
[]
```

**How to read this output:** `docker compose down` removes the **containers and the network** and says so; the three volumes are still listed. `up -d` again and `GET /accounts` shows Asha 7400 and Ben 3100: the balances **survived** because the database files were on the volumes. The 7400 and 3100 come from the earlier part of the capture (a 100-cent transfer, next point). Then `down -v` removes the volumes too; the next `up -d` answers `[]`: the services start with **empty** databases. This is the same lesson as [doc 03's data loss](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix), now for four databases: a volume is the only thing that outlives a container, and `-v` deletes it.

**7. Pause, stop, kill: run for real.** The same failures as [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), in containers, with the Compose policy (timeout 2 s, 2 retries, breaker after 5).

```
$ docker compose pause accounts     (the container is frozen, like SIGSTOP)
 Container d07-accounts-accounts-1 Paused 
$ curl -s -w " (%{http_code} after %{time_total}s)" .../accounts/1   gateway policy: timeout 2s, 2 retries, breaker after 5 failures
{"error":"timeout","service":"accounts"} (504 after 6.638352s)
{"error":"circuit_open","service":"accounts"} (503 after 4.327201s)
{"error":"circuit_open","service":"accounts"} (503 after 0.011258s)
$ curl -s -w ... -X POST .../transfers   (a write with no idempotency key: never retried)
{"error":"timeout","service":"transfers"} (504 after 2.021222s)
$ docker compose unpause accounts
 Container d07-accounts-accounts-1 Unpaused 
(request at once, the circuit is still open)
{"error":"circuit_open","service":"accounts"} (503 after 0.022754s)
(request after waiting 6 seconds, the circuit lets one trial call through)
{"id":1,"holder":"Asha","balance_cents":7400,"frozen":false} (200 after 0.012526s)
{"id":1,"holder":"Asha","balance_cents":7400,"frozen":false} (200 after 0.007831s)
(the 100 cent transfer that the caller saw time out)
[{"id":"2656e9733f","from_id":1,"to_id":2,"amount_cents":2500,"state":"COMPLETED","reason":null,"correlation_id":"87d4eb7d69ec"},{"id":"7aac8baf1a","from_id":1,"to_id":2,"amount_cents":100,"state":"COMPLETED","reason":null,"correlation_id":"447e1a80993c"}]
$ docker compose stop accounts      (the container is stopped, its name stops resolving)
 Container d07-accounts-accounts-1 Stopped 
{"error":"unreachable","service":"accounts"} (502 after 0.547187s)
{"error":"circuit_open","service":"accounts"} (503 after 0.250342s)
{"error":"circuit_open","service":"accounts"} (503 after 0.008979s)
$ docker compose start accounts
 Container d07-accounts-accounts-1 Started 
{"id":1,"holder":"Asha","balance_cents":7400,"frozen":false} (200 after 0.055287s)
```

**How to read this output:**

- `docker compose pause accounts` freezes the container (the same effect as `SIGSTOP`). First `GET /accounts/1`: **`504 timeout` after 6.64 s**: three attempts of 2 seconds (the call is a safe read, so it is retried twice) plus the random pauses. Second request: `503 circuit_open` after **4.33 s**: two more attempts of 2 s made the failure count reach 5, the circuit opened and the third attempt was refused at once. Third request: `503` after 0.011 s. The breaker needed **five failures**, as configured, and the first two requests paid for them.
- The `POST /transfers` (a write **without** an idempotency key, so **never retried by the gateway**) answers `504` after 2.02 s, and the error names **`transfers`**, not accounts: the gateway waited for the transfers service, which was itself stuck waiting on accounts. The failure of a dependency shows up as the timeout of its caller.
- `unpause`. A request **at once** still gets `503 circuit_open`: accounts is healthy again, but the breaker does not know yet and is still in its 5 seconds of refusing. This is the **price** of a breaker: a short period in which a healthy service is not called. After 6 seconds the next request is the trial: `200` in 0.013 s, and the one after it is normal.
- **The surprise to keep:** the 100-cent transfer that the caller saw **time out** is listed as **`COMPLETED`** (id `7aac8baf1a`). The caller was told 504, and the money moved anyway, because the transfers service kept working on the transfer after the gateway gave up. A timeout means "I stopped waiting", not "it did not happen" ([section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), point 8). A caller that retried this POST **with an idempotency key** would have got the same transfer back and no second one ([section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one)).
- `docker compose stop accounts`: the container is gone and **its name stops resolving**: the first request answers `502 unreachable` after 0.55 s (three attempts and two random pauses), then `503 circuit_open` after 0.25 s (two more attempts; the fifth failure opens the circuit) and 0.009 s. `docker compose start accounts`: after a wait of 8 seconds the request answers `200` in 0.055 s; the circuit had had its pause and the trial worked.

**8. Kill versus a restart policy: run for real.**

```
$ docker kill d07-accounts-accounts-1      (a command given from outside)
d07-accounts-accounts-1
$ docker inspect --format "status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}" d07-accounts-accounts-1
status=exited exit=137 restarts=0
$ docker compose start accounts
 Container d07-accounts-accounts-1 Started 
$ docker compose exec accounts python3 -c "os.kill(1, SIGTERM)"      (the process ends by itself, from inside)
$ docker inspect --format "status={{.State.Status}} restarts={{.RestartCount}}" d07-accounts-accounts-1
status=running restarts=1
$ curl -s .../accounts/1      (after the breaker pause; the balance is still there: the file is on the volume)
{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false} (status 200)
```

**How to read this output:** `restart: unless-stopped` was set, and yet after **`docker kill`** the container was **`exited`** with code **137** (128 plus signal 9) and **`restarts=0`**: Docker did **not** bring it back. That matches the rule in Docker's documentation that a container stopped by its owner is not restarted by its policy until it is started again (the documented rule is about `docker stop`; here the same thing was seen with `docker kill`, and only the observed result is claimed). The fix of the day is `docker compose start accounts`. Then the process was ended **from inside** (`SIGTERM` sent to process 1 by Python), which Docker sees as the process ending on its own, with no command from outside: the status is `running` again with **`restarts=1`**, brought back by the policy. After the breaker's pause the request answers `200` with the same balance: **the database file was on the volume**, so the restart lost nothing. Two lessons: a restart policy answers **crashes**, not commands; and on Kubernetes the same idea is done by the kubelet with a Pod's `restartPolicy` and by a Deployment that replaces a lost Pod ([doc 09](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy), [doc 09 section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)).

**9. From Compose to Kubernetes, one table.** What each piece of this stack becomes later (the docs named in the last column are written to show it):

| in this Compose file | on Kubernetes | where |
|---|---|---|
| service name `accounts` resolving on `backend` | a `Service` named `accounts` and cluster DNS | [doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) |
| `ports: 127.0.0.1:20700:8000` on the gateway | a `Service` plus an `Ingress` | [doc 10 section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls) |
| `HEALTHCHECK` and `depends_on: service_healthy` | readiness and liveness probes; start order is not enforced, the retries and breakers cover it | [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) |
| `restart: unless-stopped` | a Deployment keeping the Pod count | [doc 09 section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) |
| named volume `accounts-data` | a PersistentVolumeClaim | [doc 11 section 5](11%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes) |
| `API_KEY`, `WEBHOOK_SECRET` in the file | a Secret (never in the manifest) | [doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) |
| one network where everything can call everything | a NetworkPolicy to restrict it | [doc 10 section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which) |
| `docker compose logs` | `kubectl logs` | [doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) |
| the images built by hand | built, tested and pushed by a pipeline, stored in a registry | [doc 16 section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line), [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |

### Connecting back

The simple version said one Dockerfile builds four boxes, and Compose starts them on one network with a drive each, in order, with one door open. Lines 11 to 13 of the Dockerfile are "one kit, four menus" (`ARG SERVICE`), lines 5 to 13 of the Compose file are the shared rules, lines 33 to 39 are the order, line 46 is the one public counter, and lines 59 to 62 are the lockable cupboards. The runs prove each claim: the four `(healthy)` lines, the `000` from the wall, the same 15 log lines inside containers, the balances that survived `down` and vanished with `down -v`, and the transfer that completed after the caller was told it had timed out. The manager's opening sheet of the example is `compose.yaml`; the Kubernetes table of point 9 is the same sheet in the language of docs 08 to 13.

---

## 9. Every helper file of this doc, in full

### Simple version

Four small files hold the packaging and the starting of the four services, and none of them was shown in full before: the package list (`requirements.txt`), the list of things the image must not contain (`.dockerignore`), the helper that prepares an offline build folder (`make_offline_context.sh`) and the Python helper that starts the whole stack as plain processes (`localstack.py`). This section shows them complete and explains every line. The files already shown in full elsewhere (`Dockerfile.offline`, `compose.offline.yaml`, the services' `main.py` files) are not repeated.

### Real-life example

A restaurant has a shopping list (the packages), a note of what must not go into the delivery van (`.dockerignore`), a helper who packs the van with the offline supplies (`make_offline_context.sh`), and a stage manager who opens all four stalls in the right order, waits for each to say "ready", and can freeze or close one on request (`localstack.py`).

### Real-world use case

Every service repository has a pinned package list and an ignore file; the stage-manager idea appears as a "local stack" script or a Compose file that every developer uses to start the system, and the same script serves the tests that break a service on purpose, as in [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker).

### Technical deep dive

All four files are in `microservices/accounts-services/` ([section 1](07%20microservices%20in%20practice_1.md#1-what-doc-07-adds-and-where-it-lives-the-folder-after-doc-07)); lines are counted from 1 at the top of each file.

**1. `microservices/accounts-services/requirements.txt` pins the packages of every service.** Used in [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose): the Dockerfile copies only this file first, so a change in code does not repeat the package install.

```
fastapi==0.168.5
uvicorn==0.55.0
httpx==0.29.0
```

**What each line does:**

- Line 1 pins `fastapi` to version 0.168.5: the web framework of all four services.
- Line 2 pins `uvicorn` to 0.55.0: the server that runs them.
- Line 3 pins `httpx` to 0.29.0: the client one service uses to call another ([section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)). Each `==` fixes an exact version, so that every build installs the same packages.

**2. `microservices/accounts-services/.dockerignore` keeps these files out of the build context.** Used in [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose); the idea is [doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build).

```
tools
**/__pycache__
*.db
*.log
compose*.yaml
Dockerfile*
```

**What each line does:**

- Line 1 excludes the `tools` folder: the helper scripts are for the host, not for an image.
- Line 2 excludes every `__pycache__` folder at any depth (`**/`), the cache Python writes next to the code.
- Line 3 excludes SQLite database files; line 4 excludes log files. The data lives in a volume, never in the image ([section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)).
- Line 5 excludes the compose files and line 6 every `Dockerfile*`: build recipes are not part of an image.

**3. `microservices/accounts-services/tools/make_offline_context.sh` prepares a build folder that has the wheels.** The offline Dockerfile of [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) has a line `COPY wheels /wheels`, so the build folder needs a `wheels` folder inside it. This helper copies the service folder to a new place and adds the wheels. On a machine with internet it is not needed: use the plain `Dockerfile`. Usage: `tools/make_offline_context.sh /tmp/d07-ctx /path/to/wheels`.

```
#!/bin/sh
# copies this folder to a new folder and adds the wheels folder the offline Dockerfile installs from
# usage: tools/make_offline_context.sh /tmp/d07-ctx /path/to/wheels
set -e
dest="$1"; wheels="$2"
rm -rf "$dest"
mkdir -p "$dest"
cp -r "$(dirname "$0")/../." "$dest/"
cp -r "$wheels" "$dest/wheels"
echo "context ready in $dest"
```

**What each line does:**

- Line 1 says the file is run by the `sh` shell. Lines 2 and 3 are comments: what it does and how to call it.
- Line 4, `set -e`, stops the script at the first command that fails, so a half-made folder is not used by mistake.
- Line 5 names the two arguments: the destination folder and the wheels folder.
- Line 6 removes the destination folder if it already exists, so each run starts clean; line 7 creates it.
- Line 8 copies the whole service folder (the folder above `tools`, found from the script's own location with `dirname "$0"`) into the destination.
- Line 9 copies the wheels folder into the destination under the name `wheels`.
- Line 10 prints where the folder is ready.

**4. `microservices/accounts-services/tools/localstack.py` starts the four services as plain processes.** Described in [section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway), used by the failure demos of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) and by the practice file. It starts the gateway on 20700, accounts on 20701, transfers on 20702 and notifications on 20703, each with its own SQLite file and its own log file in one temporary folder. The excerpt of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) (`freeze`, `thaw`, `kill`) is lines 74 to 85 of this file.

```
# starts the four services as plain processes on ports 20700 to 20703, for the demos and the practice file
# each service gets its own sqlite file in one temp folder, and its own log file
import os
import signal
import subprocess
import sys
import tempfile
import time

import httpx

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PORTS = {"gateway": 20700, "accounts": 20701, "transfers": 20702, "notifications": 20703}


class Stack:
    def __init__(self, env: dict | None = None, per_service: dict | None = None):
        self.dir = tempfile.mkdtemp(prefix="d07-stack-")
        self.env = env or {}
        self.per_service = per_service or {}
        self.procs: dict[str, subprocess.Popen] = {}

    def url(self, name: str) -> str:
        return f"http://127.0.0.1:{PORTS[name]}"

    def start(self, name: str, extra: dict | None = None) -> None:
        # refuse to start when something already answers on the port, otherwise the wait below would be fooled by it
        try:
            httpx.get(self.url(name) + "/healthz", timeout=0.5)
            raise RuntimeError(f"port {PORTS[name]} is already in use, stop what is running there first")
        except httpx.HTTPError:
            pass
        env = dict(os.environ)
        env.update({
            "PYTHONPATH": HERE, "PYTHONUNBUFFERED": "1", "SERVICE_NAME": name, "DB_PATH": f"{self.dir}/{name}.db",
            "API_KEY": "key-made-up-test-value", "WEBHOOK_SECRET": "whsec-made-up-test-value",
            "ACCOUNTS_URL": self.url("accounts"), "TRANSFERS_URL": self.url("transfers"),
            "NOTIFICATIONS_URL": self.url("notifications"),
        })
        env.update(self.env)
        env.update(self.per_service.get(name, {}))
        env.update(extra or {})
        log = open(f"{self.dir}/{name}.log", "a")
        self.procs[name] = subprocess.Popen(
            [sys.executable, "-m", "uvicorn", "--app-dir", f"{HERE}/{name}", "main:app",
             "--host", "127.0.0.1", "--port", str(PORTS[name]), "--log-level", "warning"],
            cwd=HERE, env=env, stdout=log, stderr=subprocess.STDOUT)
        self.wait(name)

    def wait(self, name: str, seconds: float = 15) -> None:
        end = time.time() + seconds
        while time.time() < end:
            try:
                if httpx.get(self.url(name) + "/healthz", timeout=1).status_code == 200:
                    return
            except httpx.HTTPError:
                time.sleep(0.1)
        raise RuntimeError(f"{name} did not start, see {self.dir}/{name}.log")

    def up(self) -> "Stack":
        for name in ("accounts", "notifications", "transfers", "gateway"):
            self.start(name)
        return self

    def stop(self, name: str) -> None:
        p = self.procs.pop(name, None)
        if p and p.poll() is None:
            p.send_signal(signal.SIGTERM)
            try:
                p.wait(5)
            except subprocess.TimeoutExpired:
                p.kill()

    def freeze(self, name: str) -> None:
        # SIGSTOP: the process stays alive but does nothing, like a hung service
        self.procs[name].send_signal(signal.SIGSTOP)

    def thaw(self, name: str) -> None:
        self.procs[name].send_signal(signal.SIGCONT)

    def kill(self, name: str) -> None:
        # SIGKILL and wait: the port stops answering at once
        p = self.procs.pop(name)
        p.kill()
        p.wait()

    def log_lines(self, name: str) -> list[str]:
        try:
            return open(f"{self.dir}/{name}.log").read().splitlines()
        except FileNotFoundError:
            return []

    def down(self) -> None:
        for name in list(self.procs):
            p = self.procs[name]
            try:
                p.send_signal(signal.SIGCONT)
            except ProcessLookupError:
                pass
            self.stop(name)

    def __enter__(self):
        return self.up()

    def __exit__(self, *a):
        self.down()


if __name__ == "__main__":
    # python3 tools/localstack.py   starts the stack and waits, stop it with ctrl+c
    # a plain kill (SIGTERM) must also stop the four services, so turn it into the same exit as ctrl+c
    signal.signal(signal.SIGTERM, lambda *a: (_ for _ in ()).throw(KeyboardInterrupt()))
    with Stack() as s:
        print("stack up, logs and databases in", s.dir, flush=True)
        try:
            while True:
                time.sleep(1)
        except KeyboardInterrupt:
            pass
```

**What each line does:**

- Lines 1 and 2 are comments. Lines 3 to 10 are imports: process, signal and time tools from the standard library, and `httpx` for asking whether a service is up.
- Line 12 finds the folder that holds the services (two levels above this file). Line 13 lists the four service names and their ports.
- Lines 16 to 21 define the class `Stack` and its start-up: it makes a temporary folder named `d07-stack-...`, keeps the extra settings given to all services and to single services, and an empty table of running processes.
- Lines 23 and 24 return the address of a service.
- Lines 26 to 48, `start`: first it refuses to start a service when something already answers `/healthz` on its port (lines 27 to 32), because the later wait would be fooled by the other program. Then it builds the environment (lines 33 to 42): the current one, plus the path to the code, unbuffered output, the service name, its own database file, made-up test values for the API key and the webhook secret, and the addresses of the other three services, then the settings of the whole stack, of this service and of this call, each overriding the one before. Line 43 opens the service's log file; lines 44 to 47 start `python -m uvicorn` on the service's `main:app`, on `127.0.0.1` and its port, with its output going to the log file; line 48 waits until it answers.
- Lines 50 to 58, `wait`: asks `/healthz` for up to 15 seconds; as soon as it answers 200 the function returns; a refused connection is retried after 0.1 second; at the end it raises an error that names the log file to read.
- Lines 60 to 63, `up`: starts the four services in the order accounts, notifications, transfers, gateway, so each service's dependencies are running before it. It returns the stack itself.
- Lines 65 to 72, `stop`: removes the process from the table; if it still runs, sends `SIGTERM` (the polite stop) and waits 5 seconds; if that is not enough, kills it.
- Lines 74 to 79, `freeze` and `thaw`: `SIGSTOP` leaves the process alive but doing nothing, like a hung service; `SIGCONT` lets it go on.
- Lines 81 to 85, `kill`: `SIGKILL`, then wait, so the port stops answering at once.
- Lines 87 to 91, `log_lines`: returns the lines of a service's log, or an empty list if the file does not exist yet.
- Lines 93 to 100, `down`: sends `SIGCONT` to each service first (a frozen process cannot react to the stop signal), then stops it.
- Lines 102 to 106 make the class usable in a `with` block: entering starts the stack, leaving stops it, even after an error.
- Lines 109 to 119: when the file is run directly, line 112 turns a plain `SIGTERM` into the same exit as Ctrl+C, so that a plain kill also stops the four services; then the stack is started, the folder of logs and databases is printed, and the program sleeps in a loop until it is interrupted.

### Connecting back

The simple version said these files package and start the services. The package list and the ignore file decide what goes into an image; the offline helper adds the wheels the offline Dockerfile needs; and the stage manager starts, freezes, kills and stops the four stalls in a fixed order, and always cleans up. All four are now on the page, so the folder of [section 1](07%20microservices%20in%20practice_1.md#1-what-doc-07-adds-and-where-it-lives-the-folder-after-doc-07) can be rebuilt from the doc.

---

## 10. How the output in this doc was actually captured

### Simple version

This is the **honesty page** of doc 07: what was run for real, what stood in for something else, what was **not** run at all, and the surprises that were kept in the text instead of being tidied away.

### Real-life example

A lab notebook with columns "measured here", "stood in for the real thing" and "not done". A reader can trust the first column, must read the second one with its label, and knows that the third column is a promise to do it elsewhere.

### Real-world use case

In an interview you may say "I ran it and saw this". Every sentence of this doc that starts that way is in the first table below with the file that holds the output, so the claim can be checked. A claim that is in the "not run" table must be said as "I read that it works this way".

### Technical deep dive

**1. How everything ran.** The code (about 680 lines of Python in the folder `microservices/accounts-services/`) ran on a Linux machine with two cores and Docker 29.10.2, in two ways: as **plain processes** started by `tools/localstack.py` on ports 20700 to 20703, and as **containers** started by Compose under the project name `d07-accounts`. The processes were used for experiments that need a kill, a freeze or a log file; the containers for the packaging. Python 3.13, FastAPI 0.168.5, `uvicorn` 0.55.0 and `httpx` 0.29.0 are the versions in `requirements.txt` and the wheels. All keys and secrets are **made up** (`key-made-up-test-value`, `whsec-made-up-test-value`); no real credential was used.

**2. Run for real, with the output pasted.**

| section | what ran | run file |
|---|---|---|
| [section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway) | the three database files and their tables; who opens a database | `split_dbs.txt` |
| [section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) | invalid input, a missing account, a refused transfer, a repeated debit, a bad signature | `services_checks.txt` |
| [section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) | no key, create, read, unknown service, a transfer, balances, notifications | `flow.txt` |
| [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) | a killed service; a frozen service; 60 callers and the gateway's health check; the breaker's recovery | `failure_kill.txt`, `failure_freeze.txt`, `failure_pool.txt`, `failure_recover.txt` |
| [section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) | fifteen lines of one request; a caller's own id and a refused request | `corr_logs.txt`, `corr_given.txt` |
| [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) | a repeated transfer with a key; a compensation; a crash and a recovery | `idem_transfer.txt`, `saga_compensate.txt`, `saga_crash.txt` |
| [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) | build of two images; images; start; use and walls; inspect; data; pause, stop and start; kill and restart | `build_four.txt`, `images.txt`, `compose_up.txt`, `compose_use.txt`, `compose_inspect.txt`, `compose_data.txt`, `compose_failure.txt`, `compose_restart.txt` |
| [section 11](#11-interview-questions-and-practice-questions) | the eight questions of the practice file, run by its generator | `07 microservices in practice.sh` |

**3. Stand-ins.**

| what stood in | for what | what difference it makes |
|---|---|---|
| `pybase:2` (a Python 3.13 root file system imported with `docker import`) | `python:3.13-slim` | the image is 181 MB; the real one would be another size (not measured); `pip` is run from the wheel file because the stand-in has no `pip` command |
| a folder of wheels, `pip install --no-index --find-links` | `pip install -r requirements.txt` from PyPI | the same packages and versions; only the source differs |
| SQLite files | one PostgreSQL database or schema per service | connection code and locking differ; the idea (one owner per database) does not |
| plain processes for the experiments | containers | the same code; kill and freeze by signal, which `docker kill`, `docker pause` and `docker stop` also did in [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) |
| one machine | several machines | no real network latency, no clocks that disagree; the 2 to 4 ms of [doc 06](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right) is the local figure |

**4. Not run here.**

- **Kubernetes** (no cluster on this machine): [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) point 9 is a table of what each piece becomes, with links to the docs that cover it.
- **The real `Dockerfile`** (`python:3.13-slim`, a real `pip install`): shown, not built.
- **A message broker, an API gateway product, Prometheus, a tracing system, a log collector**: named in [doc 06](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id), not used. The event from transfers to notifications is a **signed HTTP call**, not a queue message.
- **PostgreSQL** for the services ([doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) ran it for the monolith).
- **Concurrency**: two simultaneous requests with the same idempotency key (a gap found by reading, in [section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)), a transfer stuck in `PENDING` and a lost notification between `COMPLETED` and the event (in [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one), point 6). No load test was made; the 60 callers of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) are a thread-pool demonstration, not a benchmark.
- **Hardening**: the containers run as root ([section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose), point 5).

**5. Surprises that were kept.**

- A refused transfer answers `201 Created` with `state: FAILED` ([section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)).
- With a hung service **retries made the wait longer** (3.06 s against 1.01 s) ([section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)).
- The gateway's own `/healthz` did not answer for 4 seconds while 60 callers waited on a frozen dependency, and answered in 0.40 s once a timeout was set ([section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)).
- A transfer that **timed out for the caller completed anyway** ([section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose), point 7).
- `docker kill` did **not** trigger `restart: unless-stopped`; an exit from inside did ([section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose), point 8).
- The practice file was generated later on the same machine and repeated the experiments of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker): the **retry** policy took 0.36 s on a killed service (0.26 s in `failure_kill.txt`) and 3.17 s on a frozen one (3.06 s in `failure_freeze.txt`). The pauses between attempts are random (jitter), so the two figures differ by a tenth of a second; the shape did not change.
- Two measurements of the same breaker policy (in `failure_freeze.txt` and `failure_recover.txt`) gave 1.01, 1.01, 1.01 s and 1.01, 1.00, 1.00 s for the three slow requests and 0.00 to 0.01 s for the refused ones; they were not adjusted to agree. The doc 06 diagram quotes the 5 s pause and "0.00 s instead of 1.01 s" from the second of them ([doc 06](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)): those numbers are in the run file, so they are true.

**6. Timing of the captures.** The process runs and the first Compose run were captured earlier the same day, before the Docker engine was restarted; the images from that build were still present afterwards, and the extra container captures (`compose_inspect.txt`, `compose_restart.txt`) were made on a fresh `compose up --no-build` of the same images, so the images were checked to still work. Every statement about a running container in [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) comes from a run file.

**7. Clean-up.** After the last capture no `d07-` container, network or volume remained, no service process was left running, and the images `d07-*:1` were removed ([section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) says how to build them again). The code stays in the folder.

### Connecting back

The simple version promised a page that says what was run, what stood in and what was not run. Points 2 to 4 are those three lists, point 5 is the surprises kept, and the run file names let a reader open the exact output behind any sentence. The lab notebook of the example is these tables: measured, stood in, not done.

---

## 11. Interview questions and practice questions

### Simple version

These are the questions an interviewer is likely to ask about what this doc built, each with a short answer and a link to the section and run that prove it, and then the eight practice questions of the practice file, which you can run yourself.

### Real-life example

A driving test has a written part and a road part. The questions below are the written part (say the answer in your own words); the practice file is the road part (do it with your hands, and watch the output).

### Real-world use case

Interviews for DevOps and backend roles ask about microservices in practice: "how do you handle a failing dependency", "what is a correlation id", "how do you keep data consistent across services". Short answers backed by something you have run are worth more than definitions.

### Technical deep dive

**Interview questions.**

**1. Why split the Accounts API into services, and what is the cost?** Each service owns one kind of data and its rules (accounts: balances; transfers: the records and the saga; notifications: messages), so they change and fail independently. The cost is network calls instead of function calls, no shared transaction, several databases and several things to run and watch. For a program this size a monolith is better; the split is for learning the costs. → [section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway), [doc 06 section 2](06%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)

**2. What does an API gateway do, and why check the key there?** One entrance: it checks the key, makes the correlation id, routes by name, applies timeouts and a breaker, and turns failures into 401, 404, 502, 503 or 504. Checking once at the edge keeps the services small; it does not replace network policies, because anything inside the network can still call a service. → [section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id), [doc 10 section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)

**3. What is the difference between 502, 503 and 504?** 502: the upstream could not be reached or crashed. 503: the gateway refuses for now (its breaker is open). 504: the upstream did not answer in time, so the work may or may not have happened. → [section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)

**4. What does a caller see with no timeout when a service hangs?** Nothing, for as long as the caller is willing to wait: 6 seconds in the run, and the gateway kept waiting after the caller left; with 1 second timeout, `504` after 1.01 s. → [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)

**5. Do retries always help?** No. They help with short, passing failures. Against a hung service three attempts took 3.06 s instead of 1.01 s and tripled the load. Only reads and writes with an idempotency key should be retried, with backoff and jitter. → [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), [doc 06 section 7](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)

**6. How does a circuit breaker work, and what does it cost?** Closed (count failures), open (refuse at once for a pause, 0.00 s per request in the run), half open (one trial call decides). Cost: after the service is healthy again, requests are still refused until the pause ends and the trial works. → [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)

**7. How can a slow dependency make your own health check fail?** The worker threads are all busy waiting for the dependency, so even `/healthz` has no thread; the run showed no answer in 4 seconds with 60 waiters, and 200 in 0.40 s with a timeout. Keep health checks cheap and set timeouts; a liveness probe on such a route could restart a healthy Pod. → [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)

**8. What is a correlation id and how is it implemented?** One id made at the first service and sent in a header (`X-Correlation-ID`) on every call; a middleware stores it in a context variable and every log line prints it. One `grep` returned 15 lines from four services for one transfer. Tracing adds timing trees on top. → [section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line), [doc 06 section 9](06%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id)

**9. How do you keep money consistent across services?** A saga: steps with compensations, the state written after each step, every step idempotent, a recovery job for the steps that stopped half way. The run: a refused credit was compensated by a refund (balances unchanged), a crash between the steps left 2500 cents "nowhere" until `recover` completed it. No isolation: the middle is visible. → [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one), [doc 06 section 6](06%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga)

**10. What is an idempotency key, and where is it checked?** A caller-chosen key that is the same for every retry of one business action. The transfers service stores it with the record (unique) and returns the stored transfer on a repeat; the accounts service uses `(transfer_id, kind)` as a unique key. Two POSTs with `Idempotency-Key: order-1001` moved the money once. → [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one), [section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)

**11. Why does each service have its own database, and what does a shared one break?** A shared schema couples services through column names and locks; with one owner per database, other services depend only on the HTTP answer. The run lists three files and who opens them: the gateway none. → [section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway), [doc 06 section 3](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database)

**12. How do the services find each other in Compose, and in Kubernetes?** By name through the network's DNS (`http://accounts:8000`), with the address in an environment variable. On Kubernetes the names are Service names. → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name), [doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)

**13. What does `depends_on: service_healthy` do, and what does it not do?** It delays the start of a container until the ones it needs report healthy; it does not protect later: a dependency can still fail at any time, so the timeouts and breakers stay. Kubernetes does not order starts at all. → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)

**14. What happens to data when containers are removed?** Nothing, if the file is on a named volume: `down` keeps the volumes (balances survived), `down -v` deletes them (the next start answered `[]`). → [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)

**15. What would you add before production?** Run as non-root and read-only ([doc 05 section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)), real secrets ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)), PostgreSQL per service, recovery of `PENDING` transfers and a scheduled `recover`, the outbox for events, per-user authentication and rate limits at the gateway, a log collector and traces, network policies, and a pipeline that builds, tests and pushes the four images ([doc 16 section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)). → [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) point 6, [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose)

**The practice file.** `practice/07 microservices in practice.sh` has eight solved questions. Each is a few commands, a lowercase note block, and the real output printed when the file was generated. Set `SVC` to the folder `microservices/accounts-services` of your copy of the devops repo (the header explains it). Questions 1 to 7 need Python 3.10 or newer with `fastapi`, `uvicorn` and `httpx` installed; question 8 needs Docker; the stand-in base `pybase:2` is replaced by `python:3.13-slim` on your machine.

| # | practice question | the idea it practises | section |
|---|---|---|---|
| 1 | start the four services and make a first transfer through the gateway | the gateway, the services, one database each | [section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway), [section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) |
| 2 | find all the log lines of one request by its id | the correlation id, the nested times | [section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) |
| 3 | send the same transfer twice with one idempotency key, and the same debit twice | idempotency at two levels | [section 3](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file), [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) |
| 4 | freeze an account and watch a transfer be undone | the saga and its compensation | [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) |
| 5 | kill and freeze the accounts service under four policies | timeout, retry, 502, 504 | [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) |
| 6 | watch the circuit breaker trip and recover | the three states in the log | [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) |
| 7 | crash the transfers service between the two steps and recover | persisted state, a recovery that is safe to repeat | [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) |
| 8 | build one service image from the Dockerfile and look inside the container | one Dockerfile for four images, the user, the health check | [section 8](#8-packaging-the-services-as-containers-and-running-them-with-compose) |

### Connecting back

The simple version said the questions come with short answers and a link to proof, and that the practice file is the hands-on part. Every answer above points at a run or a code line of this doc: 1.01 s against 6 s, 0.00 s while open, 15 lines for one id, the refund, the 2500 cents nowhere, `replayed: true`, `000` from the wall. The driving test of the example is the two parts: say it (the questions), do it (the file). For the questions that cut across all tools of the series see [doc 19 section 6](19%20the%20whole%20pipeline%20recap_3.md#6-interview-questions-microservices).
