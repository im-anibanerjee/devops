# 06 — The Docker commands to remember, part 4 of 6: Compose, and cleanup and disk

Part 3 covered the commands for a running container, for networks and for volumes. This part has two themes. Compose, the tool that runs several containers from one file, has its own command set, `docker compose ...` ([section 11](#11-compose-up-down-ps-logs-exec-build-config-run)). Cleanup is the group of commands that show where the disk went and delete what is unused; it contains the most dangerous commands of Docker, so each `prune` is taken apart and one real surprise is kept ([section 12](#12-cleanup-and-disk-system-df-and-the-prune-family)). Part 5 follows with debugging and the Dockerfile instructions.

All runs are real, on the same engine. The Compose runs use the file of [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full), whose project is called `d06-demo`.

**Common questions about this part, and where each one is answered:**

- What do `docker compose up -d --build`, `ps`, `logs`, `exec`, `run`, `build`, `config`, `stop`, `start`, `restart` and `down -v` do? → [section 11](#11-compose-up-down-ps-logs-exec-build-config-run)
- What is the difference between `docker compose down` and `docker compose down -v`? → [section 11](#11-compose-up-down-ps-logs-exec-build-config-run)
- How do I see how much space Docker uses? → [section 12](#12-cleanup-and-disk-system-df-and-the-prune-family)
- What does each `prune` command really delete, and is `docker system prune` safe? → [section 12](#12-cleanup-and-disk-system-df-and-the-prune-family)
- Why did a label filter not protect the build cache? → [section 12](#12-cleanup-and-disk-system-df-and-the-prune-family)

---

## 11. Compose: up, down, ps, logs, exec, build, config, run

### Simple version

`docker run` starts one container. When an application is several containers (a web service, a worker, a database), typing a `docker run` for each is tiresome, so you describe them all in one file, `compose.yaml`, and give one command: `docker compose up`. The other `docker compose` commands act on **all the services of the project** at once: list them, read all their logs together, stop them, and remove them. Two of them are one-offs: `exec` runs a command inside a service that is running, and `run` starts a new throwaway container for a service.

### Real-life example

A school trip with three buses. Without a plan you phone each driver separately. With a plan on one sheet (the compose file) a single announcement starts all three buses in the right order (`up`), and one more sends them all home (`down`). The head teacher can also ask "who is on which bus?" (`ps`) or read all drivers' diaries together (`logs`).

### Real-world use case

Local development and test environments are Compose projects: `docker compose up -d`, work, `docker compose down`. [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) runs the Accounts API and its database that way, [doc 04 section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) runs the test suite with `docker compose run --rm`, and [doc 08 section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose) runs the four microservices of [doc 08](08%20microservices%20in%20practice_1.md) together. The same commands are what a pipeline runs for an integration test ([doc 24 section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)).

### Technical deep dive: proven for real

The file `compose.yaml` (printed in [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full)) defines two services, `web` (builds `./hello`, publishes `127.0.0.1:20610`, has a health check and a named volume `notes`) and `ticker` (the same image, prints a line every 2 seconds and waits until `web` is healthy), and one tool, `tool`, in the `tools` profile ([doc 04 section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked)). It starts with `name: d06-demo`, so every object it makes starts with `d06-demo`.

```
# config: check the file and print it as compose understands it (only the services line is kept here)
$ docker compose config --services
web
ticker

$ docker compose config | sed -n 1,14p
name: d06-demo
services:
  ticker:
    command:
      - sh
      - -c
      - i=0; while true; do i=$$((i+1)); echo tick $$i; sleep 2; done
    image: d06-hello:1
    networks:
      default: null
    depends_on:
      web:
        condition: service_healthy
        required: true

# up -d --build: build what has a build section, create the network and the volume, start the services in order
$ docker compose up -d --build 2>&1 | grep -v -E '^#[0-9]+ ' | tail -15
 Image d06-hello:1 Built 
 Network d06-demo_default Creating 
 Volume d06-demo_notes Creating 
 Volume d06-demo_notes Created 
 Network d06-demo_default Created 
 Container d06-demo-web-1 Creating 
 Container d06-demo-web-1 Created 
 Container d06-demo-ticker-1 Creating 
 Container d06-demo-ticker-1 Created 
 Container d06-demo-web-1 Starting 
 Container d06-demo-web-1 Started 
 Container d06-demo-web-1 Waiting 
 Container d06-demo-web-1 Healthy 
 Container d06-demo-ticker-1 Starting 
 Container d06-demo-ticker-1 Started 

$ docker compose ps
NAME                IMAGE         COMMAND                  SERVICE   CREATED         STATUS                   PORTS
d06-demo-ticker-1   d06-hello:1   "sh -c 'i=0; while t…"   ticker    6 seconds ago   Up Less than a second    8000/tcp
d06-demo-web-1      d06-hello:1   "python3 -m http.ser…"   web       6 seconds ago   Up 5 seconds (healthy)   127.0.0.1:20610->8000/tcp

$ curl -s http://127.0.0.1:20610/ | head -1
<h1>hello from the d06 demo image</h1>

# logs of several services at once, with the service name in front of each line
$ docker compose logs --tail 2
ticker-1  | tick 1
web-1     | 127.0.0.1 - - [29/Dec/2026 18:13:56] "GET / HTTP/1.1" 200 -
web-1     | 172.19.0.1 - - [29/Dec/2026 18:13:56] "GET / HTTP/1.1" 200 -

$ docker compose logs --tail 1 ticker
ticker-1  | tick 1

$ timeout 4 docker compose logs -f --tail 0 ticker; echo "(stopped by timeout: code $?)"
ticker-1  | tick 2
ticker-1  | tick 3
(stopped by timeout: code 124)

# exec runs a command inside a running service
$ docker compose exec web sh -c 'echo $GREETING'
hello from compose

# run starts a new one-off container for a service; the tool service sits in the tools profile
$ docker compose --profile tools run --rm tool
 Container d06-demo-tool-run-30b72e222b33 Creating 
 Container d06-demo-tool-run-30b72e222b33 Created 
tool sees GREETING = hello

# build alone, stop and start, restart
$ docker compose build 2>&1 | grep -E 'CACHED|naming' | head -3
#7 CACHED
#8 CACHED
#9 naming to docker.io/library/d06-hello:1 done

$ docker compose stop ticker
 Container d06-demo-ticker-1 Stopping 
 Container d06-demo-ticker-1 Stopped 

$ docker compose ps -a --format 'table {{.Service}}\t{{.Status}}'
SERVICE   STATUS
ticker    Exited (137) Less than a second ago
web       Up 21 seconds (healthy)

$ docker compose start ticker
 Container d06-demo-web-1 Waiting 
 Container d06-demo-web-1 Healthy 
 Container d06-demo-ticker-1 Starting 
 Container d06-demo-ticker-1 Started 

$ docker compose restart ticker
 Container d06-demo-ticker-1 Restarting 
 Container d06-demo-ticker-1 Started 

# down: stop and remove containers and the network, keep named volumes; -v also removes the volumes
$ docker volume ls --filter name=d06-demo
DRIVER    VOLUME NAME
local     d06-demo_notes

$ docker compose down
 Container d06-demo-ticker-1 Stopping 
 Container d06-demo-ticker-1 Stopped 
 Container d06-demo-ticker-1 Removing 
 Container d06-demo-ticker-1 Removed 
 Container d06-demo-web-1 Stopping 
 Container d06-demo-web-1 Stopped 
 Container d06-demo-web-1 Removing 
 Container d06-demo-web-1 Removed 
 Network d06-demo_default Removing 
 Network d06-demo_default Removed 

$ docker volume ls --filter name=d06-demo
DRIVER    VOLUME NAME
local     d06-demo_notes

$ docker compose down -v
 Volume d06-demo_notes Removing 
 Volume d06-demo_notes Removed 

$ docker volume ls --filter name=d06-demo
DRIVER    VOLUME NAME
```

**1. `docker compose config`: check the file.**

- What it does: reads the file (and any overrides, [doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)), checks it, fills in variables, and prints the result. It exits with an error if the file is wrong.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose` | the Compose plugin of the `docker` command (an older, separate program is called `docker-compose`, with a hyphen) |
| `config` | print the merged, resolved file |
| `--services` | print only the service names |
| `\| sed -n 1,14p` | the shell keeps the first 14 lines |

**How to read the run:** `--services` printed `web` and `ticker` (the `tool` service is hidden because its profile is not active). The first lines of the resolved file show `name: d06-demo`, the long form of `command` as a list, and that `depends_on` for `web` has `condition: service_healthy` and `required: true`. Note `$$` in the file became `$$` here: in a Compose file `$$` is a literal `$`.

- Remember: `docker compose config` also prints secrets and passwords in clear text ([doc 04 section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets)); do not paste its output into a ticket.

**2. `docker compose up -d --build`: start everything.**

- What it does: builds the images that have a `build:` section (when needed), creates the network and the volumes, creates and starts the services in dependency order, and returns because of `-d`.
- What every part means:

| Part | Meaning |
|---|---|
| `up` | create and start the services |
| `-d` (`--detach`) | run in the background, like `docker run -d` |
| `--build` | build the images first, even if an image exists |
| `-p NAME` (global option) | the project name; here the file already says `name: d06-demo` |
| `-f FILE` | use another compose file (repeat to layer them, [doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)) |
| `--profile tools` | also start the services of that profile |
| `\| grep -v ... \| tail -15` | shell filters that keep the last lines |

**How to read the run:** the progress lines show the order: image built, the network `d06-demo_default` and the volume `d06-demo_notes` created, both containers created, `web` started, `Waiting` and then `Healthy` for `web`, and only then `ticker` started: that is the `depends_on: condition: service_healthy` from the file. `docker compose ps` lists both with the ports (`127.0.0.1:20610->8000/tcp` for `web`, which is `(healthy)`). `curl` on the published port printed the page.

**3. `docker compose ps` and `logs`.**

| Part | Meaning |
|---|---|
| `docker compose ps` | the containers of this project (add `-a` for stopped ones) |
| `--format 'table {{.Service}}\t{{.Status}}'` | choose columns |
| `docker compose logs` | the logs of **all** services, each line prefixed with the service name |
| `--tail 2` | the last 2 lines per service |
| `-f` | follow, as for `docker logs -f` |
| `logs ticker` | only that service |

**How to read the run:** `docker compose logs --tail 2` printed one line from `ticker` and the two last lines of `web`: the access log of the web server, including the health check requests from `127.0.0.1` and the `curl` from the host (`172.19.0.1`, the gateway of the Compose network). `logs -f --tail 0 ticker` printed the new `tick 2`, `tick 3` lines as they arrived and was stopped by `timeout 4` (exit code 124).

**4. `docker compose exec` and `run`.**

- What it does: `exec` runs a command inside the **running** container of a service. `run` starts a **new** container of a service with its configuration and runs a command; with `--rm` the container is removed afterwards. Services in a profile that is not active can be started only with `run`.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose exec web sh -c 'echo $GREETING'` | run that command in the `web` container |
| `-T` | no terminal (use in scripts and pipelines; `exec` allocates one by default) |
| `docker compose --profile tools run --rm tool` | start a one-off container of the `tool` service and remove it afterwards |
| `run -e K=V`, `run --no-deps` | set a variable; do not start the services it depends on |

**How to read the run:** `exec` printed `hello from compose`, the value the file sets for `web` (the image's own default is `hello`). `run --rm tool` created a container named `d06-demo-tool-run-30b72e222b33`, ran the tool's command, and printed `tool sees GREETING = hello`: the tool service has no `environment:`, so it sees the image's default.

**5. `docker compose build`, `stop`, `start`, `restart`.**

| Part | Meaning |
|---|---|
| `docker compose build` | build the images of services with a `build:` section, without starting |
| `docker compose stop ticker` | stop that service's container (it stays, `Exited`) |
| `docker compose start ticker` | start a stopped container again |
| `docker compose restart ticker` | stop and start |

**How to read the run:** the build printed `CACHED` for the steps, because nothing changed. After `stop`, `docker compose ps -a` shows `Exited (137)` for `ticker`: the shell loop is process 1 and ignored SIGTERM, so it ran into the stop timeout and was killed, just like the web server in [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm). `start` waited for `web` to be `Healthy` again before starting `ticker`.

**6. `docker compose down` and `down -v`.**

- What it does: stops and removes the containers and the project network. It keeps **named volumes**. With `-v` it also deletes the named volumes of the file (and anonymous ones).
- What every part means:

| Part | Meaning |
|---|---|
| `down` | stop and remove containers, remove networks |
| `-v` (`--volumes`) | also remove the volumes declared in the file: **this deletes the data** |
| `--rmi all` | also remove the images the services use |
| `--remove-orphans` | also remove containers of services that are no longer in the file |

**How to read the run:** before `down`, `docker volume ls` shows `d06-demo_notes`. After plain `down` it is **still there**: containers and the network were removed, the volume was not. After `down -v` the output says `Volume d06-demo_notes Removed` and the volume is gone. This is the exact difference that [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) and [doc 04 section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time) warn about.

- Remember: `docker compose down` is safe for the data; `docker compose down -v` is not.

### Connecting back

The simple version said one command acts on all the services and the others act on all of them at once. The run shows it: `up` built, created the network and volume and started two containers in the right order, `logs` mixed both services in one view, and `down` removed the containers and the network but not the volume, until `-v`. The school-trip story fits: one announcement started the buses in order (the health check made the second bus wait for the first), and "who is on which bus" is `ps`. The compose commands of [doc 04](04%20docker%20compose_1.md) ([doc 04 section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)) were run against the Accounts API; here they are run against a small file so each effect is visible.

---

## 12. Cleanup and disk: system df and the prune family

### Simple version

Docker never throws anything away by itself: stopped containers, old images, forgotten volumes and the build cache pile up until the disk is full. `docker system df` shows where the space went. The `prune` commands delete what is unused, but **each prune has its own idea of "unused"**, and a few of them can delete data that you wanted. The safe habit is to look first, and to limit every prune with a filter.

### Real-life example

A garage. Boxes (images), old tools (stopped containers), bags of soil (volumes) and a pile of packing paper (build cache) accumulate. `df` is walking in and looking. A prune is calling in a clearing company: "take everything that is not in use". The company's idea of "not in use" differs: one takes only broken tools, one takes all boxes that nobody opened this month, one takes the soil bags. Before you say "clear it all", you tag your own things with a label.

### Real-world use case

CI machines run out of disk because every build leaves layers and cache. A nightly job runs `docker system prune` with a time filter (`--filter until=24h`) ([doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels) describes such agents; [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) is where a pipeline fails). On a laptop, `docker system prune -a --volumes` is the command that deletes a database you forgot was only in a volume. In this series' shared engine, other people's images and volumes were present, so every prune below is limited with the label `d06=1`.

### Technical deep dive: proven for real

```
# system df: how much space images, containers, volumes and build cache use (numbers cover the whole engine, not only d06- things)
$ docker system df
TYPE            TOTAL     ACTIVE    SIZE      RECLAIMABLE
Images          41        0         1.735GB   1.051GB (60%)
Containers      0         0         0B        0B
Local Volumes   3         0         0B        0B
Build Cache     312       0         2.672GB   1.486GB

# make four kinds of leftovers, all labelled d06=1 so the prune commands below can be limited to them
$ echo stamp-$(date +%s%N) > dang/stamp.txt && docker build -q -t d06-dang:1 dang && echo stamp-$(date +%s%N) > dang/stamp.txt && docker build -q -t d06-dang:1 dang
sha256:7cb7ab61178dfc4775942bac5d8853353e87121c36378f36eef4d44c8f7574f9
sha256:b97095349d5ca293e2ebd25a32fce45bc270cfc27ec0ad7928d86f38012d1e84

$ docker images --filter dangling=true --filter label=d06=1
IMAGE   ID             DISK USAGE   CONTENT SIZE   EXTRA

$ docker build -q -t d06-spare:1 hello >/dev/null; docker run --name d06-old --label d06=1 pybase:2 sh -c true; docker network create --label d06=1 d06-net3; docker volume create --label d06=1 d06-vol-a
180af767f01bbbf4374d37fd9e619cb58fb282020dd93d3709f45e34a9c036c9
d06-vol-a

$ docker ps -a --filter label=d06=1 --format '{{.Names}} {{.Status}}'
d06-old Exited (0) Less than a second ago

# container prune with the label filter: removes only stopped containers that carry the label
$ docker container prune -f --filter label=d06=1
Deleted Containers:
483733fee9905e7065e3f98d700df2c8b6155b0a3dc5ef3567c6eb7902b996d1

Total reclaimed space: 4.096kB

# image prune: dangling images only; -a also removes every image no container uses
$ docker image prune -f --filter label=d06=1
Total reclaimed space: 0B

$ docker image ls --filter label=d06=1 --format '{{.Repository}}:{{.Tag}}'
d06-dang:1
d06-all:1
d06-hello:1
d06-spare:1

# volume prune: since docker 23 only anonymous volumes; a named volume survives unless -a is given
$ docker volume prune -f --filter label=d06=1
Total reclaimed space: 0B

$ docker volume ls --filter label=d06=1 --format '{{.Name}}'
d06-vol-a

$ docker volume prune -a -f --filter label=d06=1
Deleted Volumes:
d06-vol-a

Total reclaimed space: 0B

# network prune and system prune (system prune does containers, networks, dangling images and build cache; add --volumes for volumes)
$ docker network prune -f --filter label=d06=1
Deleted Networks:
d06-net3

$ docker network create --label d06=1 d06-net4 >/dev/null; docker run --name d06-old2 --label d06=1 pybase:2 sh -c true; docker system prune -f --filter label=d06=1
Deleted Containers:
622c3cad56a95b927da4e950aca9896c909f7352b2180c50770a354dce074a31

Deleted Networks:
d06-net4

Deleted build cache objects:
wjc84a7ao35bud9rqh0l6v7jg
j2k77lbewhuh22iu0v594kpzw
qnhxpyz5ngg5i15auhlnnypq8
(... 260 more build cache ids cut from this listing; 263 objects were deleted in all ...)

Total reclaimed space: 1.486GB

$ docker image ls --filter label=d06=1 --format '{{.Repository}}:{{.Tag}}'
d06-dang:1
d06-all:1
d06-spare:1
d06-hello:1

$ docker image prune -a -f --filter label=d06=1
Deleted Images:
untagged: d06-all:1
deleted: sha256:89f863dfec37adfcb117329ce00c52ab83446abe2716d84b56c458fed2336347
deleted: sha256:8fe3aa3301de2ebc777e25866f83aacfb83de227024230f7c5ba0dd0b1b9ef00
deleted: sha256:d3563e7047c2fff762aa5c444cb3e59220a37257f413d19409f2b4c3fd068a3f
untagged: d06-dang:1
deleted: sha256:b97095349d5ca293e2ebd25a32fce45bc270cfc27ec0ad7928d86f38012d1e84
deleted: sha256:936ec220f2fa93995499764f645deedd07b33966a6e02a2efee243da3d442eb5
deleted: sha256:50ded2bb565cc30cd0dadce7e7493e4c7a894cc3f57baf2d9f2d5188be678024
untagged: d06-hello:1
deleted: sha256:19ec35f9069912ef5e778022eeb14007e0b06973a33c1d5ed730d27f401454f7
deleted: sha256:c42eb614383e832c2956bbb43ecf8a3f5fba96fa8618fa06e9ba243cceb658cc
deleted: sha256:b80f3b9e9d232a359a1863a949edf62c1a81af03ba9d1f1aa51a51cde3589fc4
untagged: d06-spare:1
deleted: sha256:29a602177197b8f8171df36e337cec85ece947292f383df39a85e660ee73534e
deleted: sha256:9b26fa1cf8e7c72a14b0ca16636cd28b046271a6ecaa50363902a55029f63b3e
deleted: sha256:95f8bd066dea0de0dc90416b002cf1dacfddd48f8f46b680294c34a2341f5863

Total reclaimed space: 82.74kB

$ docker image ls --filter label=d06=1 --format '{{.Repository}}:{{.Tag}}'

# system df again: the build cache went from 2.672gb to 1.186gb, although the filter said label=d06=1
$ docker system df
TYPE            TOTAL     ACTIVE    SIZE      RECLAIMABLE
Images          39        0         1.735GB   1.051GB (60%)
Containers      0         0         0B        0B
Local Volumes   3         0         0B        0B
Build Cache     54        0         1.186GB   66.35kB

$ docker system df -v | sed -n 1,6p
Images space usage:

REPOSITORY                                            TAG          IMAGE ID       CREATED      SIZE      SHARED SIZE   UNIQUE SIZE   CONTAINERS
artifactory.example.com/docker-virtual/accounts-api   46-3cbe940   9d7d9f5febc1   2 days ago   215MB     214.8MB       321.5kB       0
d13-accounts-api                                      1.1          f6273de9440e   2 days ago   215MB     214.8MB       321kB         0
pgbase                                                1            bfed1b4fe48b   2 days ago   454MB     123.5MB       330MB         0
```

**1. `docker system df`: where did the space go?**

- What it does: a summary of the space used by images, containers, volumes and the build cache, and how much of it could be reclaimed.
- What every part means:

| Part | Meaning |
|---|---|
| `docker system df` | the summary table |
| `-v` | a long list of each image, container and volume with its size |
| `TOTAL`, `ACTIVE` | how many objects exist and how many are in use by a container |
| `RECLAIMABLE` | the space that a prune could free |

**How to read the run:** the first table says 41 images using 1.735 GB (of which 1.051 GB reclaimable, because no container used them at that moment), 0 containers, 3 volumes, and a build cache of 312 objects and 2.672 GB. These numbers cover the **whole shared engine**, not only the `d06-` objects. The last blocks of the run repeat the command after the cleanup: see item 6.

**2. `docker container prune`.**

| Part | Meaning |
|---|---|
| `docker container prune` | remove **all stopped** containers |
| `-f` | do not ask "Are you sure" |
| `--filter label=d06=1` | only containers with that label (also `until=24h` for older than a day) |

**How to read the run:** the labelled stopped container `d06-old` (it ran `sh -c true` and exited with 0) was listed under `Deleted Containers` and 4.096 kB were reclaimed. A stopped container from someone else, without the label, was not touched.

**3. `docker image prune`: dangling, or `-a` for unused.**

| Part | Meaning |
|---|---|
| `docker image prune` | remove only **dangling** images: untagged layers, shown as `<none>` |
| `-a` (`--all`) | remove **every image no container uses**, tagged or not |
| `--filter label=d06=1` | only images with that label; also `until=24h` |

**How to read the run:** the plain `image prune` printed `Total reclaimed space: 0B`. Two builds of the same tag with different content should have left one dangling image, and the check `docker images --filter dangling=true --filter label=d06=1` listed none: this engine's containerd image store did not show the replaced image as `<none>`. That was a surprise, and it was not investigated further. `docker image prune -a -f --filter label=d06=1` then removed **all four** labelled images (`untagged: d06-all:1`, `d06-dang:1`, `d06-hello:1`, `d06-spare:1`, each followed by `deleted: sha256:...` lines for its layers), even though they were tagged, because no container used them.

- Remember: `-a` is the dangerous flag here; it removes images that you may want to run again and that would have to be pulled or built again.

**4. `docker volume prune`: anonymous volumes, and `-a` for all unused.**

| Part | Meaning |
|---|---|
| `docker volume prune` | remove unused **anonymous** volumes (since Docker 23; before that it removed all unused volumes) |
| `-a` (`--all`) | remove all unused volumes, named ones too |
| `--filter label=d06=1` | only volumes with that label |

**How to read the run:** the named volume `d06-vol-a` survived the plain `volume prune` (`Total reclaimed space: 0B`, and the `ls` still lists it). `volume prune -a` then deleted it. The help text of this engine says the same: "-a, --all  Remove all unused volumes, not just anonymous ones" (```
# what this engine itself says each prune command removes (the help text is the proof for the table)
$ docker system prune --help | sed -n 1,10p
Usage:  docker system prune [OPTIONS]

Remove unused data

Options:
  -a, --all             Remove all unused images not just dangling ones
      --filter filter   Provide filter values (e.g. "label=<key>=<value>")
  -f, --force           Do not prompt for confirmation
      --volumes         Prune anonymous volumes

$ docker volume prune --help | sed -n 3,8p
Remove unused local volumes

Options:
  -a, --all             Remove all unused volumes, not just anonymous ones
      --filter filter   Provide filter values (e.g. "label=<label>")
  -f, --force           Do not prompt for confirmation

$ docker image prune --help | sed -n 3,8p
Remove unused images

Options:
  -a, --all             Remove all unused images, not just dangling ones
      --filter filter   Provide filter values (e.g. "until=<timestamp>")
  -f, --force           Do not prompt for confirmation

$ docker container prune --help | sed -n 3,3p; docker network prune --help | sed -n 3,3p; docker builder prune --help | sed -n 3,3p
Remove all stopped containers
Remove all unused networks
Remove build cache
```).

**5. `docker network prune` and `docker system prune`.**

| Part | Meaning |
|---|---|
| `docker network prune` | remove all networks that no container uses (not `bridge`, `host`, `none`) |
| `docker system prune` | remove stopped containers, unused networks, **dangling** images and the **build cache** |
| `-a` | also all unused images |
| `--volumes` | also anonymous volumes (named ones only with `volume prune -a`) |
| `docker builder prune` | remove only the build cache; **not run here**, because the BuildKit cache is shared with the other docs of the series |

**How to read the run:** `network prune` deleted `d06-net3`. `docker system prune -f --filter label=d06=1` deleted the labelled stopped container (`d06-old2`) and the labelled network (`d06-net4`), as the filter promised. **Then it also printed `Deleted build cache objects:` followed by 263 object ids and `Total reclaimed space: 1.486GB`.** The build cache objects carry no `d06` label, yet they were deleted: in this run, the label filter did not protect the build cache. The ids are cut after the third in the listing above (the cut is marked in the run); the whole list was 263 lines long.

**6. The real surprise, and what `system df` says afterwards.**

The final `docker system df` of the run shows the build cache at 54 objects and 1.186 GB (from 312 objects and 2.672 GB at the start). Only the **unused** cache was deleted, the part still referenced by images stayed. This was the build cache of the whole shared engine, which the other docs of the series also use: it can only cost them build time (later builds start from nothing), not data, but it is a fact that every user of `system prune` should know. The lesson is written in the matrix below.

![what each prune command deletes](../diagrams/doc06_prune_matrix.png)

**How to read this diagram:** every row is a command, every column a kind of object, and red "deleted" means that command removes that kind. `container prune` touches only stopped containers. `image prune` touches only dangling images, and `-a` adds every unused image. `volume prune` touches only anonymous volumes, and `-a` adds the named ones. `network prune` touches networks. `builder prune` touches the build cache. `system prune` combines the container, dangling-image, network and build-cache rows; `system prune -a --volumes` adds unused images and anonymous volumes, but still keeps named volumes (the engine's help text: "--volumes  Prune anonymous volumes"). The two lines at the bottom are the lessons: named volumes need `volume prune -a`, and the real surprise of this run, a `--filter label=...` on `system prune` that did not stop the build cache from being deleted.

- Remember: look first (`docker system df`, `docker ps -a`, `docker volume ls`), then prune **one kind at a time** with a filter, and do not run `docker system prune -a --volumes` on a machine whose volumes you have not listed.

### Connecting back

The simple version said each prune has its own idea of "unused" and that filters make it safe. The runs show both: the plain `volume prune` left a named volume alone while `-a` removed it, `image prune -a` removed tagged images that no container used, and a label filter limited containers, networks and images. They also show the exception: the same filter did not limit the build cache. The garage story fits: the clearing company's list of what it takes depends on the command, and one pile (the packing paper) was taken although you had labelled only your own boxes. The doc that keeps layers small in the first place is [doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image).
