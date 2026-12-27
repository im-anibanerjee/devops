# 04 — Docker Compose: the FastAPI app with PostgreSQL, part 5 of 6: development against production, and the commands

Part 4 ([part 4](04%20docker%20compose_4.md)) covered secrets, profiles and the tests. This part shows how one base file serves both a development setup and a production setup with small override files ([section 10](#10-development-against-production-override-files)), and then goes through the compose commands one at a time, with the question every beginner asks: does my data survive `docker compose down`? ([section 11](#11-the-compose-commands-one-at-a-time)).

Everything here was run for real on the engine of this workspace.

**Common questions about this part, and where each one is answered:**

- How do I keep development and production settings in one project? → [section 10](#10-development-against-production-override-files)
- How do two compose files merge, and what do `!override` and `!reset` do? → [section 10](#10-development-against-production-override-files)
- What does `compose.override.yaml` do by itself? → [section 10](#10-development-against-production-override-files)
- What do `up`, `down`, `ps`, `logs`, `exec`, `run`, `stop`, `start`, `restart`, `build` and `config` do? → [section 11](#11-the-compose-commands-one-at-a-time)
- Does my data survive `down`? What does `down -v` delete? → [section 11](#11-the-compose-commands-one-at-a-time)
- Why did `docker compose start api` run the init job again? → [section 11](#11-the-compose-commands-one-at-a-time)
- Where is every helper file of this doc shown in full, line by line? → [section 12](#12-every-helper-file-of-this-doc-in-full)

---

## 10. Development against production: override files

### Simple version

Development and production need different settings from the same stack: in development you want the code reloaded on every save and the database reachable from your laptop; in production you want automatic restarts, memory limits and log files that do not fill the disk. Instead of two copies of the whole file, keep one **base** file (`compose.yaml`) and **layer** a small second file on top. Compose merges them into one.

### Real-life example

A house with a base set of furniture. For a family stay you add a cot and a high chair; for a business stay you add a desk and a lamp. The base stays the same, only the extra layer differs.

### Real-world use case

`docker compose up` in a developer's folder reads `compose.yaml` and `compose.override.yaml` by itself. A deploy script on the server says exactly which files to merge: `-f compose.yaml -f compose.prod.yaml`. One base, two worlds, no drift between them.

### Technical deep dive — proven for real

**1. The development layer, `compose.override.yaml`.** Compose reads a file with this exact name automatically, on top of `compose.yaml`:

```
 1  # DEVELOPMENT settings. docker compose reads this file by itself, on top of compose.yaml,
 2  # so a plain "docker compose up" is a development start.
 3  # production uses:  docker compose -f compose.yaml -f compose.prod.yaml up -d --wait
 4  services:
 5    db:
 6      ports:
 7        # reachable from the host for psql and database tools (127.0.0.1 only)
 8        - "127.0.0.1:${DB_PORT:-5432}:5432"
 9
10    api:
11      # the app code on the host is mounted over the code in the image, uvicorn --reload restarts on every save
12      volumes:
13        - ${APP_SRC:-./app-src}:/code/app
14      command: ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--reload"]
15      environment:
16        ACCESS_TOKEN_EXPIRE_MINUTES: "600"
17      # a crash should be seen, not hidden by restarts
18      restart: "no"
```

**What each part does:** lines 5 to 8: the database also publishes port 5432 on `127.0.0.1` at `${DB_PORT}`, so a database tool on the laptop can connect. Lines 10 to 14: the API gets a **bind mount** that puts the code folder of the host over `/code/app` in the container ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)), and a different `command` that adds `--reload`, so the server restarts when a file changes. Lines 15 and 16: a longer token life for convenience. Lines 17 and 18: `restart: "no"`, because in development a crash should be seen and not hidden by restarts.

**2. The production layer, `compose.prod.yaml`:**

```
 1  # PRODUCTION settings, merged on top of compose.yaml:
 2  #   docker compose -f compose.yaml -f compose.prod.yaml up -d --wait
 3  # compose.override.yaml is NOT read when -f is given, so no bind mounts, no reload, no database port.
 4  services:
 5    db:
 6      restart: unless-stopped
 7      logging:
 8        driver: json-file
 9        options:
10          max-size: "10m"
11          max-file: "3"
12      deploy:
13        resources:
14          limits:
15            memory: 512M
16            cpus: "1.0"
17
18    api:
19      restart: always
20      logging:
21        driver: json-file
22        options:
23          max-size: "10m"
24          max-file: "3"
25      deploy:
26        resources:
27          limits:
28            memory: 256M
29            cpus: "0.5"
```

**What each part does:** both services get a restart policy (`unless-stopped` for the database, `always` for the API), a **log rotation** setting (`json-file`, at most three files of 10 MB each, so logs cannot fill the disk) and **resource limits** under `deploy.resources.limits` (memory and CPU). It does not mention ports, volumes or the command, so it keeps the base's values and does not publish the database port. It does not add the bind mount. Because it is used with explicit `-f`, `compose.override.yaml` is **not** read at all.

**3. How the two layers merge, with a tiny proof.** The rules are easy to get wrong, so they were tested with three small files in `examples/merge-demo/`:

```
 1  name: mergedemo
 2  services:
 3    web:
 4      image: pybase:2
 5      ports:
 6        - "127.0.0.1:20410:8000"
 7      environment:
 8        A: from-a
 9        B: from-a
10      command: ["echo", "from a"]
11      volumes:
12        - /tmp:/one
```

```
 1  services:
 2    web:
 3      ports:
 4        - "127.0.0.1:20411:8000"
 5      environment:
 6        B: from-b
 7        C: from-b
 8      command: ["echo", "from b"]
 9      volumes:
10        - /var:/two
```

```
1  services:
2    web:
3      ports: !override
4        - "127.0.0.1:20412:8000"
5      volumes: !reset []
```

```
1  import sys, json
2  d = json.load(sys.stdin)["services"]["web"]
3  print("command    :", d["command"])
4  print("environment:", d["environment"])
5  print("ports      :", [f"{p['published']}->{p['target']}" for p in d["ports"]])
6  print("volumes    :", [v["target"] for v in d.get("volumes", [])])
```

```
$ docker compose -f a.yaml config --format json | python3 m.py
command    : ['echo', 'from a']
environment: {'A': 'from-a', 'B': 'from-a'}
ports      : ['20410->8000']
volumes    : ['/one']
$ docker compose -f a.yaml -f b.yaml config --format json | python3 m.py
command    : ['echo', 'from b']
environment: {'A': 'from-a', 'B': 'from-b', 'C': 'from-b'}
ports      : ['20410->8000', '20411->8000']
volumes    : ['/one', '/two']
$ docker compose -f a.yaml -f b.yaml -f c.yaml config --format json | python3 m.py
command    : ['echo', 'from b']
environment: {'A': 'from-a', 'B': 'from-b', 'C': 'from-b'}
ports      : ['20412->8000']
volumes    : []
```

**How to read this output:** `m.py` prints the four settings of the merged `web` service. With `a.yaml` alone: command `echo from a`, environment `A` and `B` from `a`, one port, one volume. With `a.yaml` and `b.yaml`: **a single value is replaced** (`command` is now `from b`); **a map is merged key by key** (`A` stays, `B` is changed to `from-b`, `C` is added); **a list is added up** (two ports, two volumes). With `c.yaml` too: `ports: !override [...]` **replaces** the list instead of adding to it (only 20412 is left) and `volumes: !reset []` **empties** it. `!override` and `!reset` are the two tags for the cases where adding is not what you want.

**4. The merged result for the Accounts stack.** `docker compose config` printed after merging, reduced to the fields of the API and the database by a small script (`showsvc.py`, kept with the doc's tools):

```
$ docker compose -p d04-accounts -f compose.yaml config --format json | python3 showsvc.py api
restart: "unless-stopped"
ports: ['127.0.0.1:20400->8000']
environment: 4 variables, ACCESS_TOKEN_EXPIRE_MINUTES = 30
$ docker compose -p d04-accounts config --format json | python3 showsvc.py api
restart: "no"
command: ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--reload"]
ports: ['127.0.0.1:20400->8000']
volumes: ['/tmp/d04-w/app-src -> /code/app']
environment: 4 variables, ACCESS_TOKEN_EXPIRE_MINUTES = 600
$ docker compose -p d04-accounts -f compose.yaml -f compose.prod.yaml config --format json | python3 showsvc.py api
restart: "always"
ports: ['127.0.0.1:20400->8000']
limits: {"cpus": 0.5, "memory": "268435456"}
logging: {"driver": "json-file", "options": {"max-file": "3", "max-size": "10m"}}
environment: 4 variables, ACCESS_TOKEN_EXPIRE_MINUTES = 30
$ docker compose -p d04-accounts config --format json | python3 showsvc.py db
ports: ['127.0.0.1:20401->5432']
volumes: ['dbdata -> /var/lib/postgresql/data']
environment: 3 variables
$ docker compose -p d04-accounts -f compose.yaml -f compose.prod.yaml config --format json | python3 showsvc.py db
restart: "unless-stopped"
volumes: ['dbdata -> /var/lib/postgresql/data']
limits: {"cpus": 1, "memory": "536870912"}
logging: {"driver": "json-file", "options": {"max-file": "3", "max-size": "10m"}}
environment: 3 variables
```

**How to read this output:** the first block is the base alone: `restart: unless-stopped`, one port, four environment variables, no volumes. The second, the plain command (the override is read by itself): `restart: "no"`, the `--reload` command, **the app folder mounted**, `ACCESS_TOKEN_EXPIRE_MINUTES = 600` (the override replaced the key `ACCESS_TOKEN_EXPIRE_MINUTES` of the base map; the other three keys stayed), and for the database an extra port `127.0.0.1:20401->5432`. The third block is `-f compose.yaml -f compose.prod.yaml`: `restart: always`, memory limit 268435456 bytes (256 MB) and 0.5 CPU, the rotation settings, no volume, and no change to the port or the variables. The last two blocks are the database in dev and in prod (limits 536870912 bytes = 512 MB and 1 CPU in prod).

![Override files merge into one config](../diagrams/doc04_override_merge.png)

**How to read this diagram:** two rows. **Top, development:** `compose.yaml` (purple) plus `compose.override.yaml` (blue) give the merged development config (green): `restart: no`, reload on every save, app code from the host, the database reachable from the host. The command is plain `docker compose up -d`, because the override file is read by itself. **Bottom, production:** `compose.yaml` plus `compose.prod.yaml` (amber) give restart always, memory limits, rotating logs, no code mount and no database port; the command names both files with `-f`, which also means the override file is skipped. The note at the top is the merge rule proven above.

**5. The development layer, for real.** The stack was started with the plain command, and a new route was added to a **copy** of the app code on the host (`APP_SRC` pointed at the copy, so the shared source was not touched):

```
$ docker compose -p d04-accounts up -d --wait 2>&1 | tail -4
 Container d04-accounts-db-1 Waiting 
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-api-1 Healthy 
$ docker compose -p d04-accounts ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE   STATUS                    PORTS
api       Up 6 seconds (healthy)    127.0.0.1:20400->8000/tcp
db        Up 11 seconds (healthy)   127.0.0.1:20401->5432/tcp
$ curl -s -o /dev/null -w 'GET /ping before the edit -> %{http_code}\n' http://127.0.0.1:20400/ping
GET /ping before the edit -> 404
# edited /tmp/d04-w/app-src/main.py on the host: appended a /ping route
$ docker compose -p d04-accounts logs api --tail 6
api-1  | INFO:     Waiting for application shutdown.
api-1  | INFO:     Application shutdown complete.
api-1  | INFO:     Finished server process [7]
api-1  | INFO:     Started server process [14]
api-1  | INFO:     Waiting for application startup.
api-1  | INFO:     Application startup complete.
$ curl -s http://127.0.0.1:20400/ping
{"pong":true}
$ docker compose -p d04-accounts exec api grep -n ping /code/app/main.py
35:@app.get("/ping")
36:async def ping():
$ docker compose -p d04-accounts logs api | grep -iE 'reload|change'
api-1  | INFO:     Will watch for changes in these directories: ['/code']
api-1  | INFO:     Started reloader process [1] using StatReload
api-1  | WARNING:  StatReload detected changes in 'app/main.py'. Reloading...
```

**How to read this output:** `up -d --wait` brought the stack up with the override: `ps` shows the database port `127.0.0.1:20401->5432/tcp`, which the base file does not publish. `GET /ping` answers **404** before the edit. After the edit (a `/ping` route appended to `main.py` on the host), the API log shows `Started server process [14]` again, the `grep` shows the reloader's own line `StatReload detected changes in 'app/main.py'. Reloading...`, `GET /ping` answers `{"pong":true}`, and `grep -n ping /code/app/main.py` **inside the container** finds the line: the file the container runs **is** the file on the host. The reload used no rebuild and no restart of the container.

**6. The production layer, for real.**

```
$ docker compose -p d04-accounts -f compose.yaml -f compose.prod.yaml up -d --wait 2>&1 | tail -3
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-api-1 Healthy 
$ docker compose -p d04-accounts ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE   STATUS                    PORTS
api       Up 18 seconds (healthy)   127.0.0.1:20400->8000/tcp
db        Up 24 seconds (healthy)   5432/tcp
$ docker inspect d04-accounts-api-1 d04-accounts-db-1 --format '{{.Name}}  restart={{.HostConfig.RestartPolicy.Name}}  memory={{.HostConfig.Memory}}  nanocpus={{.HostConfig.NanoCpus}}  mounts={{len .Mounts}}  logcfg={{.HostConfig.LogConfig.Config}}'
/d04-accounts-api-1  restart=always  memory=268435456  nanocpus=500000000  mounts=0  logcfg=map[max-file:3 max-size:10m]
/d04-accounts-db-1  restart=unless-stopped  memory=536870912  nanocpus=1000000000  mounts=1  logcfg=map[max-file:3 max-size:10m]
$ docker inspect d04-accounts-api-1 --format '{{json .Config.Cmd}}'
["python3","-m","uvicorn","app.main:app","--host","0.0.0.0","--port","8000"]
$ curl -s -o /dev/null -w 'GET /docs -> %{http_code}\n' http://127.0.0.1:20400/docs
GET /docs -> 200
$ curl -s -o /dev/null -w 'db port 20401 from the host -> %{http_code} (000 = nothing listening)\n' --max-time 2 http://127.0.0.1:20401/
db port 20401 from the host -> 000 (000 = nothing listening)
```

**How to read this output:** the stack was started with the two `-f` files. The API shows no database port (`5432/tcp` for the database, with no host side) and the one published API port. `docker inspect` confirms what Docker applied: restart policy `always` and `unless-stopped`, `memory=268435456` and `memory=536870912` (bytes), `nanocpus=500000000` and `1000000000` (0.5 and 1 CPU), the log options `max-file:3 max-size:10m`, and `mounts=0` for the API (no code mount) against `mounts=1` for the database (its data volume). The command is the image's own `uvicorn` line, **without** `--reload`. `GET /docs` is 200, and a call to the database port from the host answers `000`: nothing is listening there. (Doc 05 adds the next layer of hardening, a non-root user, read-only file system and dropped capabilities, on top of this very file: [doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file).)

### Connecting back

The simple version said one base file plus a small layer on top gives a development setup and a production setup. The tiny demo proves the merge rules (replace, merge, add up, `!override`, `!reset`), the `config` output shows each merged result, and the two real runs show the difference at work: a code change reloaded inside a running container, and a production start with restart policy, limits, rotating logs, no code mount and no published database.

---

## 11. The compose commands, one at a time

### Simple version

Compose has a short list of commands and each one does one thing: `up` creates and starts, `down` stops and removes, `ps` shows what runs, `logs` shows what the programs printed, `exec` runs a command inside a running container, `run` starts a new one-off container, `stop` and `start` pause and resume, `build` builds images, `config` shows the final file. The thing to remember is what each one **removes**: `down` removes containers and the network but keeps the data volume; `down -v` removes the volume as well.

### Real-life example

A coffee machine with buttons. "On" and "off" (`start` and `stop`) do not empty the beans. "Clean out" (`down`) removes the cups and the used grounds but keeps the beans in the hopper. "Factory reset" (`down -v`) also throws the beans away. Pressing the wrong one costs you the beans, which here are the accounts in the database.

### Real-world use case

A developer's day: `up -d --wait` in the morning, `logs -f api` while debugging, `exec db psql` to look at a table, `down` in the evening. A pipeline: `build`, `run --rm test`, `down -v` so the next run starts from nothing.

### Technical deep dive — proven for real

**1. The commands, one at a time.** Every command takes `-p NAME` (project) and `-f FILE` (compose file) before it, as in the runs above. This is the whole run, in the order of the table below:

```
$ docker compose ls --filter name=d04-accounts
NAME                STATUS              CONFIG FILES
d04-accounts        running(2)          /home/claude/work/series/out/devops/docker/compose/accounts/compose.yaml,/home/claude/work/series/out/devops/docker/compose/accounts/compose.override.yaml
$ docker compose -p d04-accounts ps
NAME                 IMAGE              COMMAND                  SERVICE   CREATED          STATUS                    PORTS
d04-accounts-api-1   accounts-api:1.0   "python3 -m uvicorn …"   api       27 seconds ago   Up 22 seconds (healthy)   127.0.0.1:20400->8000/tcp
d04-accounts-db-1    pgbase:1           "python3 /docker-ent…"   db        27 seconds ago   Up 27 seconds (healthy)   127.0.0.1:20401->5432/tcp
$ docker compose -p d04-accounts port api 8000
127.0.0.1:20400
$ docker compose -p d04-accounts images
CONTAINER             REPOSITORY          TAG                 PLATFORM            IMAGE ID            SIZE                CREATED
d04-accounts-api-1    accounts-api        1.0                 linux/amd64         3c820864134f        215MB               49 minutes ago
d04-accounts-db-1     pgbase              1                   linux/amd64         bfed1b4fe48b        454MB               26 minutes ago
d04-accounts-init-1   accounts-api        1.0                 linux/amd64         3c820864134f        215MB               49 minutes ago
$ docker compose -p d04-accounts top api
SERVICE  #   UID   PID    PPID   C   STIME  TTY  TIME      CMD
api      1   root  32489  32458  2   12:22  ?    00:00:00  python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
api      1   root  32604  32489  0   12:22  ?    00:00:00  /usr/local/bin/python3 -B -c from multiprocessing.resource_tracker import main;main(4)
api      1   root  32606  32489  4   12:22  ?    00:00:01  /usr/local/bin/python3 -B -c from multiprocessing.spawn import spawn_main; spawn_main(tracker_fd=5, pipe_handle=7) --multiprocessing-fork
$ docker compose -p d04-accounts logs --tail 3 api
api-1  | INFO:     127.0.0.1:47838 - "GET /docs HTTP/1.1" 200 OK
api-1  | [a7a765e8-9148-4ba8-9065-f203a3c33c58] GET /docs -> 200 (2.40ms)
api-1  | INFO:     127.0.0.1:58836 - "GET /docs HTTP/1.1" 200 OK
$ docker compose -p d04-accounts exec api python3 -c "import sys; print('python', sys.version.split()[0])"
python 3.13.18
$ docker compose -p d04-accounts exec db /usr/lib/postgresql/16/bin/psql -U accounts -d accounts -c 'select 1 as one'
 one 
-----
   1
(1 row)
$ docker compose -p d04-accounts run --rm --no-deps api python3 -c "print('a one-off container, then it is removed')" 2>/dev/null
a one-off container, then it is removed
$ docker compose -p d04-accounts stop api
 Container d04-accounts-api-1 Stopping 
 Container d04-accounts-api-1 Stopped 
$ docker compose -p d04-accounts ps -a --format 'table {{.Service}}\t{{.Status}}'
SERVICE   STATUS
api       Exited (0) Less than a second ago
db        Up 30 seconds (healthy)
init      Exited (0) 25 seconds ago
$ docker compose -p d04-accounts start api
 Container d04-accounts-db-1 Waiting 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-init-1 Starting 
 Container d04-accounts-init-1 Started 
 Container d04-accounts-init-1 Waiting 
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-api-1 Starting 
 Container d04-accounts-api-1 Started 
$ docker compose -p d04-accounts restart api 2>&1 | tail -3
 Container d04-accounts-api-1 Restarting 
 Container d04-accounts-api-1 Started 
$ docker compose -p d04-accounts up -d 2>&1 | grep -v -E 'Waiting|Healthy'
 Container d04-accounts-db-1 Running 
 Container d04-accounts-api-1 Running 
 Container d04-accounts-init-1 Starting 
 Container d04-accounts-init-1 Started 
 Container d04-accounts-init-1 Exited 
$ VALID_API_KEY=another-made-up-key docker compose -p d04-accounts up -d 2>&1 | grep -v -E 'Waiting|Healthy'
 Container d04-accounts-db-1 Running 
 Container d04-accounts-api-1 Recreate 
 Container d04-accounts-api-1 Recreated 
 Container d04-accounts-init-1 Starting 
 Container d04-accounts-init-1 Started 
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-api-1 Starting 
 Container d04-accounts-api-1 Started 
$ docker compose -p d04-accounts exec api env | grep VALID_API_KEY
VALID_API_KEY=another-made-up-key
```

**How to read this output, command by command:**

- `docker compose ls --filter name=d04-accounts`: lists the **projects** on the machine: name, status (`running(2)`: two containers), and the compose files it was started from (here the base and the override, which shows the override was read by itself). The filter keeps other projects out of the list.
- `ps`: the project's running containers, with the service, image, command, age, status with health, and ports (`127.0.0.1:20400->8000/tcp`, and the dev override's `127.0.0.1:20401->5432/tcp`).
- `port api 8000`: the host side of a published port: `127.0.0.1:20400`.
- `images`: the images the containers use, with their sizes. `accounts-api` appears twice (the `api` and the `init` containers use the same image).
- `top api`: the processes inside the container, with the host's process ids. In dev, `uvicorn --reload` runs a reloader that spawns a worker, so there are three.
- `logs --tail 3 api`: the last three lines the API printed (here the health check's own calls to `/docs`). `-f` follows the log live and `--since` limits by time.
- `exec api python3 -c ...`: runs a command **inside the running** `api` container (Python 3.13.18) and `exec db ... psql -c 'select 1'` does the same in `db`. `exec` needs a running container.
- `run --rm --no-deps api python3 -c ...`: starts a **new, separate** container from the `api` service definition, runs the command, and removes it (`--rm`). `--no-deps` skips starting the services it depends on. A `run` container does **not** publish the service's ports unless `--service-ports` is given.
- `stop api`: stops the container (`Exited (0)`: the server was asked to stop with SIGTERM and ended cleanly, [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)). The second `ps -a` shows `api` `Exited (0)`, `db` still `Up`, and `init` `Exited (0)`.
- `start api`: starts the stopped container again. **Surprise: the output shows `init-1 Starting ... Exited` before `api-1 Starting`.** `start api` also started the `init` job, because `api` depends on it with `service_completed_successfully`. Because `init_db.py` is idempotent, running it again is harmless, which is a second reason to write it that way.
- `restart api`: stop then start of the one container (`Restarting`, `Started`).
- `up -d` again with nothing changed: `db Running`, `api Running` (nothing to do), and `init` again `Starting / Started / Exited`: the job ran again, for the same reason. `up` is idempotent: it only changes what differs from the file.
- `VALID_API_KEY=another-made-up-key docker compose up -d`: a setting changed in the shell, so the `api` container no longer matches the file, and Compose prints `Recreate` and `Recreated`, then starts it. `db` stays `Running`. The last command confirms the new value inside the container. (A first attempt with `TOKEN_MINUTES=45` showed `Running` and changed nothing: the dev override fixes the value at 600, and an override wins, so there was no difference to apply.)

**2. The table.**

| command | what it does | removes anything? |
|---|---|---|
| `up -d` | creates what is missing, starts, runs in the background | no |
| `up -d --wait` | the same, and returns only when everything is healthy (or a job has exited) | no |
| `up -d --build` | builds services with a `build:` first | no |
| `ps` / `ps -a` | list containers (`-a` includes stopped ones) | no |
| `logs [-f] [--tail N] SERVICE` | show output | no |
| `exec SERVICE CMD` | run a command in a running container | no |
| `run --rm SERVICE CMD` | run a one-off container | the container, with `--rm` |
| `stop` / `start` / `restart` | stop, start, restart containers | no (stopped containers stay) |
| `build` | build the images of services with `build:` | no |
| `config` | print the final file (variables filled in, files merged) | no |
| `down` | stop and remove containers and the network | containers, network |
| `down -v` | the same, plus named volumes of the file | containers, network, **the data volume** |

**3. `build`.** `docker compose --profile test build` builds the `test` service's image; it was run in [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) (`28 seconds`, the steps listed there). Services with only `image:` have nothing to build. `up -d --build` builds first and then starts.

**4. `config`, the debugging command.** When something does not behave, `docker compose config` prints the file **as Compose understands it**, with substitution done, files merged and defaults filled in. Its full output for the base file ended with the two names that Compose gave to the network and the volume:

```
$ docker compose -p d04-accounts -f compose.yaml config      (the last lines)
networks:
  backend:
    name: d04-accounts_backend
volumes:
  dbdata:
    name: d04-accounts_dbdata
```

**How to read this output:** under `networks` and `volumes`, each has a `name:` that is the **project name, an underscore and the name from the file**. These are the real names Docker knows: `docker volume ls` shows `d04-accounts_dbdata`. (Do not paste `config` output anywhere public: it contains the resolved passwords, [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets).)

**5. Data survives `down`, but not `down -v`.** This is the question to get right. The stack was running with two accounts in the database:

```
$ docker compose -p d04-accounts down
 Container d04-accounts-api-1 Stopping 
 Container d04-accounts-api-1 Stopped 
 Container d04-accounts-api-1 Removing 
 Container d04-accounts-api-1 Removed 
 Container d04-accounts-init-1 Stopping 
 Container d04-accounts-init-1 Stopped 
 Container d04-accounts-init-1 Removing 
 Container d04-accounts-init-1 Removed 
 Container d04-accounts-db-1 Stopping 
 Container d04-accounts-db-1 Stopped 
 Container d04-accounts-db-1 Removing 
 Container d04-accounts-db-1 Removed 
 Network d04-accounts_backend Removing 
 Network d04-accounts_backend Removed 
$ docker volume ls --filter name=^d04-accounts
DRIVER    VOLUME NAME
local     d04-accounts_dbdata
$ docker compose -p d04-accounts ps -a
NAME      IMAGE     COMMAND   SERVICE   CREATED   STATUS    PORTS
$ docker compose -p d04-accounts up -d --wait 2>&1 | tail -3
 Container d04-accounts-init-1 Exited 
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-api-1 Healthy 
$ docker compose -p d04-accounts logs init
init-1  | init_db: tables ready after 1 attempt(s): accounts, users
$ curl -s http://127.0.0.1:20400/accounts
[{"id":1,"holder":"Asha Rao","balance":250.0},{"id":2,"holder":"Ben Okoye","balance":80.5}]
$ docker compose -p d04-accounts down -v
 Container d04-accounts-api-1 Stopping 
 Container d04-accounts-api-1 Stopped 
 Container d04-accounts-api-1 Removing 
 Container d04-accounts-api-1 Removed 
 Container d04-accounts-init-1 Stopping 
 Container d04-accounts-init-1 Stopped 
 Container d04-accounts-init-1 Removing 
 Container d04-accounts-init-1 Removed 
 Container d04-accounts-db-1 Stopping 
 Container d04-accounts-db-1 Stopped 
 Container d04-accounts-db-1 Removing 
 Container d04-accounts-db-1 Removed 
 Network d04-accounts_backend Removing 
 Volume d04-accounts_dbdata Removing 
 Network d04-accounts_backend Removed 
 Volume d04-accounts_dbdata Removed 
$ docker volume ls --filter name=^d04-accounts
DRIVER    VOLUME NAME
$ docker compose -p d04-accounts up -d --wait 2>&1 | tail -2
 Container d04-accounts-db-1 Healthy 
 Container d04-accounts-api-1 Healthy 
$ curl -s http://127.0.0.1:20400/accounts
[]
```

**How to read this output:**

- `docker compose down`: the three containers are stopped and removed (`Stopping`, `Removing`) and the network is removed. The volume is **not** in the list.
- `docker volume ls --filter name=^d04-accounts`: the volume `d04-accounts_dbdata` is still there.
- `ps -a`: an empty table: no containers.
- `up -d --wait` again and `logs init`: the tables already exist; `init_db.py` ran again and printed `tables ready` without damaging anything (it only creates **missing** tables).
- `curl /accounts` returns **both accounts** (`Asha Rao` and `Ben Okoye`): the data survived the removal of every container, because it lived in the volume ([doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) showed the loss when there is no volume).
- `docker compose down -v`: the same lines **plus** `Volume d04-accounts_dbdata Removing / Removed`. `docker volume ls` now prints only the header.
- `up -d --wait` once more and `curl /accounts`: `[]`. A brand-new database, with the tables created again by `init`, and no accounts. **`-v` deleted the data.**

![What each command removes](../diagrams/doc04_down_vs_downv.png)

**How to read this diagram:** rows are commands, columns are the things Compose created. `stop` leaves everything (containers stopped but kept: amber). `down` removes the containers and the network (red) but keeps the volume and the images (green). `down -v` also removes the volume (red `REMOVED`); images are always kept. The note at the bottom says the volume is what holds the accounts.

**6. Project names and clean-up.** Everything Compose creates carries the project prefix, so two copies of the stack can run side by side with two `-p` names (as the main stack and the secrets stack did here, on different host ports), and cleaning up is `docker compose -p NAME down -v`. A container left over from a `run` without `--rm` stays in `ps -a` until it is removed (`docker compose rm`).

### Connecting back

The simple version said each command does one thing and the thing to remember is what each removes. The runs show every command at work (including `start` and `up` re-running the init job, and `up -d` recreating only the container whose setting changed), and the persistence run shows the difference that matters: after `down` the two accounts were still there, after `down -v` the database was empty.

---

## 12. Every helper file of this doc, in full

### Simple version

Four small files sit beside `compose.yaml` and are easy to forget: `.env` (the notebook of settings), `.dockerignore` (what must not be sent to a build), `.gitignore` (what must not go into git) and `Dockerfile` (the recipe with the real `python:3.13-slim` base). This section shows each one complete, in the folder `docker/compose/accounts/` of [section 1](04%20docker%20compose_1.md#1-what-doc-04-adds-and-where-it-lives-the-folder-after-doc-04), and explains every line. The other files of that folder (the compose files, `.env.example`, `Dockerfile.offline`, `init_db.py`, `test-requirements.txt`) are shown in full in the sections that use them.

### Real-life example

A house has the main plan (`compose.yaml`) and four small notes on the fridge: the shopping list with the numbers to fill in (`.env`), "do not pack these boxes for the movers" (`.dockerignore`), "do not photograph these papers for the neighbours" (`.gitignore`), and the recipe card for the one dish the house cooks itself (`Dockerfile`). Nobody reads the notes until something goes wrong, which is why they are shown here.

### Real-world use case

On every real project the same four files exist. The `.env` holds the passwords and ports of one machine and is never committed; the `.dockerignore` keeps secrets and test folders out of the build context (the folder sent to the builder, [doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build)); the `.gitignore` keeps `.env` and the secret files out of the repository; the `Dockerfile` builds the test image of [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) in the pipeline ([doc 16 section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).

### Technical deep dive

All four files are in `docker/compose/accounts/`. Lines are counted from 1 at the top of each file.

**1. `docker/compose/accounts/.env` is the settings file that was used for the runs of this doc.** Compose reads it by itself and fills in the `${...}` names of `compose.yaml`; it is not copied into the containers ([section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)). The file the reader copies on their own machine is `.env.example` (shown in [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)); this one is the file of the runs here, so it contains the workspace's own folder paths and port numbers. Every value is a made-up test value, never a real credential.

```
# made-up test values, not real credentials
DB_PASSWORD=testpw-not-real
SECRET_KEY=another-test-value-not-real
VALID_API_KEY=made-up-api-key
API_PORT=20400
# here there is no internet, so the offline Dockerfile and the pre-downloaded wheels are used
DOCKERFILE=Dockerfile.offline
APP_CTX=../../../../../shared/accounts-ctx
TESTS_CTX=../../../../../shared/accounts-tests
TESTWHEELS_CTX=../../../../../shared/accounts-tests-wheels
TEST_IMAGE=d04-accounts-api-test:1
DB_PORT=20401
API_PORT_SECRETS=20402
```

**What each line does:**

- Line 1 is a comment saying that every value is a made-up test value.
- Line 2 sets `DB_PASSWORD`, the database password the compose file takes with `${DB_PASSWORD:?...}`.
- Line 3 sets `SECRET_KEY`, the key the app uses to sign tokens.
- Line 4 sets `VALID_API_KEY`, the key for the app's API-key routes.
- Line 5 sets `API_PORT=20400`, the host port the API is published on (the port range of doc 04 in the shared workspace; on your own machine the example uses 8000).
- Line 6 is a comment: there is no internet here, so the offline Dockerfile with pre-downloaded wheels is used.
- Line 7 sets `DOCKERFILE=Dockerfile.offline`, which the `test` service reads to choose the file to build. On a machine with internet, write `DOCKERFILE=Dockerfile`.
- Lines 8 to 10 set the three named build contexts of the `test` profile: the folder with the app, the folder with the tests, and the folder with the test wheels. The long `../../../../../` paths are the position of those folders relative to this one in the workspace; on your machine they are the folders where you keep the app and its tests.
- Line 11 sets the name of the test image, `d04-accounts-api-test:1` (the `d04-` prefix is the workspace's rule for the shared engine; choose any name).
- Line 12 sets `DB_PORT=20401`, the host port for the database in the development override ([section 10](#10-development-against-production-override-files)).
- Line 13 sets `API_PORT_SECRETS=20402`, the host port of the API in `compose.secrets.yaml` ([section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets)).

**2. `docker/compose/accounts/.dockerignore` keeps these files out of the build context.** It is read by `docker build` and by Compose's `build:`, and only when the context is this folder ([doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build) explains the file and what happens without it).

```
# the build context is this folder: keep secrets and demos out of it
.env
.env.*
secrets/
examples/
compose*.yaml
*.md
```

**What each line does:**

- Line 1 is a comment: the build context is this folder, and secrets and demos must stay out of it.
- Line 2 excludes `.env`, so the settings never travel into an image layer.
- Line 3 excludes `.env.*` (`.env.example` and any other `.env` variant).
- Line 4 excludes the whole `secrets/` folder.
- Line 5 excludes the `examples/` folder (the small demo stacks).
- Line 6 excludes every `compose*.yaml` file.
- Line 7 excludes every markdown file.

**3. `docker/compose/accounts/.gitignore` keeps real values out of the repository.** Git reads it from the folder it sits in ([section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) states the rule).

```
# real values never go into git
.env
secrets/*.txt
```

**What each line does:**

- Line 1 is a comment: real values never go into git.
- Line 2 ignores `.env`; only `.env.example` (made-up values) is committed.
- Line 3 ignores every `.txt` file inside `secrets/`; only the `.example` file with made-up content is committed.

**4. `docker/compose/accounts/Dockerfile` is the real recipe, with `python:3.13-slim`, for a machine with internet.** It was not run in this workspace, which has no access to Docker Hub; [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) shows `Dockerfile.offline`, the file with the same shape and a stand-in base that was built for real. It has three stages: `builder`, `runtime` and `test`. The multi-stage idea is [doc 02 section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image).

```
# the real Dockerfile for a machine with internet (NOT run in the session that wrote doc 04: see Dockerfile.offline)
# build context = this folder. the app and the tests come in as named contexts from compose.yaml:
#   app   = the folder with app/ and requirements.txt (shared/accounts-ctx here)
#   tests = the folder with the pytest files (shared/accounts-tests here)

FROM python:3.13-slim AS builder
WORKDIR /build
COPY --from=app requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# runtime: what production runs. no pytest in here
FROM python:3.13-slim AS runtime
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1
WORKDIR /code
COPY --from=builder /install /usr/local
COPY --from=app app ./app
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

# test: runtime plus pytest plus the tests. built only when asked: --target test
FROM runtime AS test
COPY test-requirements.txt .
RUN pip install --no-cache-dir -r test-requirements.txt
COPY --from=tests . ./tests
CMD ["python3", "-m", "pytest", "tests", "-v", "-p", "no:cacheprovider"]
```

**What each line does:**

- Lines 1 to 4 are comments: this is the real file; the build context is this folder; the app and the tests arrive as **named contexts** (`app`, `tests`) from `compose.yaml`.
- Line 6 starts the stage `builder` from `python:3.13-slim`.
- Line 7 sets the working folder `/build`.
- Line 8 copies `requirements.txt` from the named context `app` (the pinned package list of the app).
- Line 9 installs the packages into `/install` (`--prefix`) without keeping pip's download cache (`--no-cache-dir`), so the next stage can copy just that folder.
- Line 11 is a comment: the next stage is what production runs, with no pytest.
- Line 12 starts the stage `runtime`, again from `python:3.13-slim`.
- Lines 13 and 14 set two environment variables: Python's output is not held back in a buffer (so log lines appear at once), and it does not write `.pyc` cache files.
- Line 15 sets the working folder `/code`.
- Line 16 copies the installed packages from the `builder` stage into `/usr/local`, where Python finds them.
- Line 17 copies the `app` folder from the named context `app` into `/code/app`.
- Line 18 documents that the app listens on 8000; it publishes nothing ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)).
- Lines 19 and 20 are the health check: every 10 seconds, Python opens `http://127.0.0.1:8000/docs`; a failure in 3 seconds or less counts, 5 seconds at the start are not counted, and 3 failures in a row mark the container unhealthy ([section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) shows how Compose uses it).
- Line 21 is the default program: uvicorn serving `app.main:app` on every interface, port 8000.
- Line 23 is a comment: the `test` stage is built only when asked (`--target test`).
- Line 24 starts the stage `test` from `runtime`, so it has the app and the packages.
- Line 25 copies the pytest requirement file.
- Line 26 installs pytest.
- Line 27 copies the test files from the named context `tests`.
- Line 28 sets the default program of this stage: run pytest on the `tests` folder, with its cache folder switched off.

Where it runs: the `test` service of the `test` profile builds the `test` target ([section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked), [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)); the services `db`, `init` and `api` use ready images and do not build.

### Connecting back

The simple version called these four files the notes on the fridge. `.env` is the shopping list of numbers, `.dockerignore` the "do not pack" note, `.gitignore` the "do not photograph" note, and `Dockerfile` the recipe card. All four are now complete on the page, so the folder of [section 1](04%20docker%20compose_1.md#1-what-doc-04-adds-and-where-it-lives-the-folder-after-doc-04) can be rebuilt from this doc and from the sections named under each file.
