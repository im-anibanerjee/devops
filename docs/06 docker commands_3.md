# 06 — The Docker commands to remember, part 3 of 6: looking inside a container, networks and volumes

Parts 1 and 2 covered how a command is built, the image commands, registries, `docker run` and the life of a container. This part is about a **running** container: how to look inside it without stopping it ([section 8](#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port): `logs`, `exec`, `cp`, `top`, `diff`, `stats`, `port`), how containers find each other ([section 9](#9-networks-create-list-inspect-connect-disconnect-remove): `docker network ...`) and where their data lives ([section 10](#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs): `docker volume ...`, bind mounts and tmpfs).

Everything is a real run on the same engine, with `pybase:2` as the stand-in image. The running containers are `d06-api` (the web image with a volume, from [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags)), `d06-tick` (prints a line every second) and `d06-peer` (sleeps, on the same network as `d06-api`).

**Common questions about this part, and where each one is answered:**

- How do I read a container's output, only the last lines, with timestamps, or live? → [section 8](#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)
- How do I run one more program inside a running container, as another user or in another folder? → [section 8](#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)
- How do I copy a file in and out? What do `docker diff`, `docker top` and `docker stats` show? → [section 8](#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)
- Which host port does a container publish? → [section 8](#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)
- How do I create, inspect and remove a network, and why can one container reach another by name only on a user-defined network? → [section 9](#9-networks-create-list-inspect-connect-disconnect-remove)
- How do I add a running container to a second network? → [section 9](#9-networks-create-list-inspect-connect-disconnect-remove)
- What is the difference between a named volume, a bind mount and tmpfs, and what does `:ro` do? → [section 10](#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs)
- What is an anonymous volume and why is it easy to forget? → [section 10](#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs)

---

## 8. Looking inside a running container: logs, exec, cp, top, diff, stats, port

### Simple version

Once a container is running you can look at it from the outside and from the inside, without stopping it. `logs` shows what it has printed. `exec` runs one more program inside it (the usual way to get a shell). `cp` copies a file in or out. `top` lists its processes, `diff` lists the files it changed, `stats` shows how much CPU and memory it uses, and `port` shows which of your computer's ports lead to it.

### Real-life example

A hospital patient. `logs` is the chart at the foot of the bed. `exec` is the nurse stepping into the room to do one more thing. `cp` is passing a document in or out. `top` is the list of people in the room, `diff` is what changed in the room since the patient arrived, `stats` is the monitor beside the bed, and `port` is the phone number of the room.

### Real-world use case

This is the daily debugging toolbox ([doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) introduced it, [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) added log rotation). `docker logs` is the first thing an on-call engineer reads; `docker exec` is how you check, from inside, that a database name resolves or a file is where the app expects; `docker diff` shows what a read-only root would have blocked ([doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)). Kubernetes has the same toolbox under other names: `kubectl logs`, `kubectl exec`, `kubectl cp`, `kubectl top` ([doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)).

### Technical deep dive: proven for real

The container `d06-tick` runs `sh -c 'i=0; while true; do i=$((i+1)); echo tick $i; sleep 1; done'`, one line per second; `d06-api` is the web container of [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags).

**1. `docker logs NAME`: what the container printed.**

- What it does: prints the standard output and standard error that the container's main process wrote since it started. The engine stores them (by default as JSON files, [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)). It works on stopped containers too, until the container is removed.
- What every part means:

| Part | Meaning |
|---|---|
| `docker logs d06-tick` | everything so far |
| `--tail 2` (`-n 2`) | only the last 2 lines |
| `-t` (`--timestamps`) | put the engine's timestamp in front of each line |
| `--since 2s` | only lines newer than 2 seconds (also a time like `2026-12-29T18:00:00`) |
| `-f` (`--follow`) | keep waiting and print new lines as they come; end with Ctrl+C |
| `--tail 1` with `-f` | start from the last line, then follow |

- Example and output (real run):

```
# a container that prints a line every second, to read with logs
$ docker run -d --name d06-tick pybase:2 sh -c 'i=0; while true; do i=$((i+1)); echo tick $i; sleep 1; done'
80c8109f4ac74c661ba409b73a5435d2bd72d2dadcfe9b4d7fa730539ab71884

$ docker logs d06-tick
tick 1
tick 2
tick 3
tick 4
tick 5
tick 6

$ docker logs --tail 2 d06-tick
tick 5
tick 6

$ docker logs -t --tail 2 d06-tick
2026-12-29T18:12:39.096498348Z tick 5
2026-12-29T18:12:40.099401027Z tick 6

$ docker logs --since 2s d06-tick
tick 4
tick 5
tick 6

$ timeout 3 docker logs -f --tail 1 d06-tick; echo "(stopped by timeout, like Ctrl+C: code $?)"
tick 6
tick 7
tick 8
tick 9
(stopped by timeout, like Ctrl+C: code 124)

# exec runs one more program inside a running container: -e sets a variable, -w the folder, -u the user
$ docker exec d06-api ls /site
index.html

$ docker exec -e EXTRA=1 -w /site -u 0 d06-api sh -c 'pwd; id -u; echo EXTRA=$EXTRA'
/site
0
EXTRA=1

$ docker exec d06-api python3 -c 'print(open("/site/index.html").read().strip())'
<h1>hello from the d06 demo image</h1>

# exec on a container that does not exist (or is not running) fails
$ docker exec d06-nothing ls
Error response from daemon: No such container: d06-nothing
(exit code 1)

# cp copies in both directions; container:path names a place inside the container
$ echo made on the host > /tmp/d06-work/note.txt

$ docker cp /tmp/d06-work/note.txt d06-tick:/tmp/note.txt

$ docker exec d06-tick cat /tmp/note.txt
made on the host

$ docker cp d06-tick:/tmp/note.txt /tmp/d06-work/back.txt && cat /tmp/d06-work/back.txt
made on the host

# diff lists what changed in the writable layer against the image: a added, c changed, d deleted
$ docker diff d06-tick
C /tmp
A /tmp/note.txt

# top lists the processes of the container as the host sees them
$ docker top d06-tick
UID                 PID                 PPID                C                   STIME               TTY                 TIME                CMD
root                9592                9567                0                   18:12               ?                   00:00:00            sh -c i=0; while true; do i=$((i+1)); echo tick $i; sleep 1; done
root                9769                9592                0                   18:12               ?                   00:00:00            sleep 1

$ docker exec d06-tick ps
    PID TTY          TIME CMD
      1 ?        00:00:00 sh
     23 ?        00:00:00 sleep
     31 ?        00:00:00 ps

# stats: live use of resources; --no-stream prints one reading, --format picks columns
$ docker stats --no-stream d06-tick d06-api
CONTAINER ID   NAME       CPU %     MEM USAGE / LIMIT   MEM %     NET I/O       BLOCK I/O   PIDS
80c8109f4ac7   d06-tick   0.17%     696KiB / 7.836GiB   0.01%     0B / 126B     0B / 0B     2
6e16f0a60dc8   d06-api    0.02%     15.12MiB / 64MiB    23.63%    632B / 773B   0B / 0B     1

# port prints the published ports of a container
$ docker port d06-api
8000/tcp -> 127.0.0.1:20601

$ docker port d06-api 8000/tcp
127.0.0.1:20601

# container ls and ps are the same command
$ docker container ls --format '{{.Names}}'
d06-tick
d06-api

$ docker ps --format '{{.Names}}'
d06-tick
d06-api
```

**How to read this output:** the first block of the run file is the logs part. `docker logs d06-tick` printed `tick 1` to `tick 6`. `--tail 2` kept the last two. `-t` put a timestamp in front of each line (UTC, to the nanosecond). `--since 2s` printed the lines of the last two seconds (`tick 4` to `tick 6`). The `-f` run was stopped by `timeout 3` after three seconds, like Ctrl+C: it printed `tick 6` (from `--tail 1`) and then three new lines, one per second, and the exit code 124 is `timeout`'s own. The same file continues with the commands of the next items.

- Remember: `docker logs` shows only what goes to stdout and stderr. A program that writes to a log **file** inside the container shows nothing here; this is why [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) says "log to stdout".

**2. `docker exec`: one more program in a running container.**

- What it does: starts an additional process inside a container that is already running. The container keeps running when that process ends. (`docker run` creates a **new** container; `exec` joins an existing one.)
- What every part means:

| Part | Meaning |
|---|---|
| `docker exec d06-api ls /site` | run `ls /site` inside `d06-api` |
| `-e EXTRA=1` | set an environment variable for this process only |
| `-w /site` | working folder for this process |
| `-u 0` | run as user id 0 (root) even if the container runs as someone else |
| `-it NAME sh` | an interactive shell: `-i` input open, `-t` terminal ([section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) item 5) |
| `sh -c '...'` | a shell that runs the quoted text, needed when you use `;` or `$VAR` |

**How to read the run:** `ls /site` shows the one page. The second command ran as user 0 in `/site` with `EXTRA=1`, so it printed `/site`, `0` and `EXTRA=1`: `d06-api` runs as 1000, but `exec -u 0` overrode it for that one process. The third read the page with Python. `docker exec d06-nothing ls` failed with `No such container` and exit code 1.

- Remember: `exec` works only on a **running** container. For an exited one, copy files with `docker cp` or start a new container from the image with `--entrypoint sh`.

**3. `docker cp`: copy files in and out.**

| Part | Meaning |
|---|---|
| `docker cp /tmp/d06-work/note.txt d06-tick:/tmp/note.txt` | host to container: `CONTAINER:PATH` names a place inside it |
| `docker cp d06-tick:/tmp/note.txt /tmp/d06-work/back.txt` | container to host |

**How to read the run:** after the first `cp`, `docker exec d06-tick cat /tmp/note.txt` printed the text made on the host; the second `cp` brought it back and `cat` printed it again.

**4. `docker diff NAME`: what changed since the image.**

- What it does: lists the files added (`A`), changed (`C`) or deleted (`D`) in the container's writable layer compared with its image. It does not show volumes.

**How to read the run:** `C /tmp` and `A /tmp/note.txt`: the only change since the container started is the file that `docker cp` put there (and the folder it sits in). On a hardened container ([doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)) this list should stay almost empty.

**5. `docker top NAME` and `docker stats`.**

- What it does: `top` lists the processes of the container as the **host** sees them (host process ids). `stats` shows live use of CPU, memory, network and disk, and the process count.
- What every part means:

| Part | Meaning |
|---|---|
| `docker top d06-tick` | processes of that container; accepts `ps` options, for example `docker top NAME -o pid,user,cmd` |
| `docker exec d06-tick ps` | the same processes seen **from inside**, with the container's own process ids |
| `docker stats` | a live table that refreshes until Ctrl+C |
| `--no-stream` | print one reading and exit (use this in scripts and notes) |
| `--format 'table {{.Name}}\t{{.MemUsage}}\t{{.CPUPerc}}'` | choose the columns |
| `NAME ...` | limit to some containers; without names, all running ones |

**How to read the run:** `docker top` shows the shell (host pid 9592) and its child `sleep`. `docker exec d06-tick ps` shows the same processes with the container's own numbers: the shell is process **1** inside, the host sees it as 9592. `docker stats --no-stream d06-tick d06-api` prints one row for each: CPU 0.17 % and 0.02 %; memory 696 KiB against the whole machine (`d06-tick` has no limit) and 15.12 MiB against 64 MiB (`d06-api` has the 64 MB limit from [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), so MEM % is 23.63); the network counters; PIDS 2 and 1.

- Remember: the memory percentage is use against the **limit**; with no limit it is against the whole machine and looks tiny ([doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)).

**6. `docker port NAME`: which host ports lead to the container.**

**How to read the run:** `docker port d06-api` printed `8000/tcp -> 127.0.0.1:20601`: container port 8000 is reached on the host at `127.0.0.1:20601`. Adding the container port (`docker port d06-api 8000/tcp`) prints only the host side, which is handy in a script after `-P` chose a random host port ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)).

**7. `docker container ls` is `docker ps`.** The last lines of the run print the names with both spellings, the same two containers ([section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)).

### Connecting back

The simple version said you can look at a running container from outside and inside without stopping it. Every command above left the containers running: the log lines kept arriving while `logs -f` waited, `exec -u 0` changed nothing for the web server, `diff` listed one file, and the container-side and host-side process lists agreed once the numbers were mapped (shell is pid 1 inside, 9592 on the host). The hospital story fits: the chart is the log, the nurse is `exec`, the monitor is `stats`.

---

## 9. Networks: create, list, inspect, connect, disconnect, remove

### Simple version

Containers live on networks that Docker builds for them. On the default network, a container can reach others only by their numeric address, which changes. On a network **you create yourself**, Docker adds a tiny phone book: every container can be reached by its name. The `docker network` commands create, list, describe, join, leave and delete these networks.

### Real-life example

Rooms in an office. The default network is a shared corridor where you can only knock on a door by number, and numbers change after every reshuffle. A network you create is a department room with a name plate on each desk: you shout "accounts!" and the right person answers. `connect` lets one person also sit in a second department room, and `rm` closes an empty room.

### Real-world use case

Every multi-container app depends on this: the Accounts API reaches its database as `db` or `d03-db` and not as `172.18.0.3` ([doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name)). Compose makes such a network automatically for every project ([doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)). Kubernetes has the same idea with Services and DNS ([doc 14 section 6](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). Keeping two networks apart is also a security tool: a container that is on only the front network cannot reach the database on the back network ([doc 03 section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks)).

### Technical deep dive: proven for real

**1. `docker network ls` and `docker network inspect`.**

- What it does: `ls` lists networks; `inspect` describes one (its address range, its members).
- What every part means:

| Part | Meaning |
|---|---|
| `docker network ls` | all networks; `bridge`, `host` and `none` exist on every machine ([doc 03 section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)) |
| `--filter name=d06-` | only networks whose name contains `d06-` (also `driver=`, `label=`) |
| `--format 'table {{.Name}}\t{{.Driver}}\t{{.Scope}}'` | choose columns |
| `docker network inspect d06-net` | the full JSON description |
| `{{range .IPAM.Config}}{{.Subnet}}{{end}}` | a template that loops over the address ranges and prints each subnet |
| `{{range .Containers}}{{.Name}}={{.IPv4Address}} {{end}}` | loops over the members: name and address |

- Example and output (real run):

```
# ls: the networks; the three at the top exist on every machine
$ docker network ls
NETWORK ID     NAME      DRIVER    SCOPE
583f47a83afb   bridge    bridge    local
5ec847e2d85e   d06-net   bridge    local
935e78abfa41   host      host      local
970c64d3d994   none      null      local

$ docker network ls --filter name=d06- --format 'table {{.Name}}\t{{.Driver}}\t{{.Scope}}'
NAME      DRIVER    SCOPE
d06-net   bridge    local

# inspect: the subnet and the members of d06-net
$ docker network inspect d06-net --format 'subnet={{range .IPAM.Config}}{{.Subnet}} gateway={{.Gateway}}{{end}} driver={{.Driver}}'
subnet=172.18.0.0/16 gateway=172.18.0.1 driver=bridge

$ docker network inspect d06-net --format '{{range .Containers}}{{.Name}}={{.IPv4Address}} {{end}}'
d06-api=172.18.0.2/16 

# create with a chosen address range and a label, then start a second container on d06-net
$ docker network create --driver bridge --subnet 172.30.60.0/24 --label d06=1 d06-net2
e6c6715adc8612ad13b5b22a4cf7d417303aa1640bb7b408941ce59c71167e71

$ docker network inspect d06-net2 --format '{{range .IPAM.Config}}{{.Subnet}}{{end}}'
172.30.60.0/24

$ docker run -d --name d06-peer --network d06-net pybase:2 sleep 600
fc3751277383632e67919a17b5f574d991fe115581fb444b104f98baf65d7e00

# on a user-defined network a container name is a working address
$ docker exec d06-peer python3 -c "import socket; print(socket.gethostbyname('d06-api'))"
172.18.0.2

$ docker exec d06-peer python3 -c "import urllib.request as u; print(u.urlopen('http://d06-api:8000/').status)"
200

# on the default bridge there is no name lookup
$ docker run --rm pybase:2 python3 -c "import socket; print(socket.gethostbyname('d06-api'))" 2>&1 | tail -1
socket.gaierror: [Errno -2] Name or service not known

# connect adds a running container to a second network (with an alias); disconnect removes it
$ docker network connect --alias backend d06-net2 d06-peer

$ docker inspect d06-peer --format '{{range $name, $n := .NetworkSettings.Networks}}{{$name}}={{$n.IPAddress}} {{end}}'
d06-net=172.18.0.3 d06-net2=172.30.60.2 

$ docker network disconnect d06-net2 d06-peer

$ docker inspect d06-peer --format '{{range $name, $n := .NetworkSettings.Networks}}{{$name}}={{$n.IPAddress}} {{end}}'
d06-net=172.18.0.3 

# rm removes an empty network; one with a container in it is refused
$ docker network rm d06-net
Error response from daemon: error while removing network: network d06-net has active endpoints (name:"d06-peer" id:"d09dfd25a7f4", name:"d06-api" id:"2e9f743c24d1")
exit status 1
(exit code 1)

$ docker network rm d06-net2
d06-net2

$ docker run -d --name d06-ev2 --network none pybase:2 sleep 5 >/dev/null; docker inspect d06-ev2 --format '{{.HostConfig.NetworkMode}}'; docker rm -f d06-ev2 >/dev/null
none
```

**How to read this output:** the first listing shows the three built-in networks and `d06-net`, which was created in [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags). The filter keeps only mine. `inspect` printed the subnet `172.18.0.0/16`, the gateway `172.18.0.1` and the member `d06-api` with its address. The rest of the run file shows the next commands.

**2. `docker network create`.**

| Part | Meaning |
|---|---|
| `docker network create d06-net2` | make a user-defined network (driver `bridge` by default) |
| `--driver bridge` | the kind of network; `bridge` is a private network on one host |
| `--subnet 172.30.60.0/24` | choose the address range (otherwise Docker picks one) |
| `--label d06=1` | attach a label, so a later `prune --filter label=...` can find it ([section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family)) |
| `--internal` | no route to the outside world ([doc 03 section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks)) |

**How to read the run:** `create` printed the network's id; `inspect` then printed `172.30.60.0/24`, the range that was asked for.

**3. Name lookup on a user-defined network, and its absence on the default one.**

- What it does: Docker runs a small DNS server (address 127.0.0.11 inside the container) for each user-defined network. Names of containers on that network, and their `--network-alias` names, resolve to their addresses ([doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)).
- What every part means:

| Part | Meaning |
|---|---|
| `docker run -d --name d06-peer --network d06-net pybase:2 sleep 600` | a second container on the same network |
| `socket.gethostbyname('d06-api')` | asks the system resolver for the address of that name |
| `urllib.request.urlopen('http://d06-api:8000/')` | an HTTP request to the name and the container's own port (8000, not the published 20601) |

**How to read the run:** from `d06-peer`, `d06-api` resolved to `172.18.0.2` and an HTTP request to `http://d06-api:8000/` answered `200`. A container started on the **default** bridge network failed with `socket.gaierror: [Errno -2] Name or service not known`: no name lookup there.

- Remember: published ports (`-p`) are for the **host**; containers on the same network use the container's own port and the container name.

**4. `docker network connect` and `disconnect`.**

| Part | Meaning |
|---|---|
| `docker network connect --alias backend d06-net2 d06-peer` | add the **running** container `d06-peer` to network `d06-net2`, also answering to the name `backend` there |
| `docker network disconnect d06-net2 d06-peer` | remove it from that network again |
| `{{range $name, $n := .NetworkSettings.Networks}}...` | a template that loops over the networks of a container, with the network name in `$name` and its details in `$n` |

**How to read the run:** after `connect`, `docker inspect` shows `d06-peer` on two networks with two addresses (`172.18.0.3` and `172.30.60.2`); after `disconnect` only the first remains. No restart was needed.

**5. `docker network rm`.**

**How to read the run:** `docker network rm d06-net` was refused: `network d06-net has active endpoints` and it names the two containers using it, exit code 1. `docker network rm d06-net2` succeeded because nothing was attached. A network can only be removed when empty. The last line of the run shows `--network none`: the container's network mode is `none`, no network at all.

- Remember: when a `docker network rm` says "active endpoints", `docker network inspect NAME` tells you which containers to remove or disconnect.

### Connecting back

The simple version said a network you create gets a phone book and the default one does not. The run shows both sides: `d06-peer` reached `d06-api` by name and got `200`, and a container on the default bridge failed with a name lookup error. The office story fits: `connect` put one desk in two department rooms and `disconnect` removed it without moving the desk. The first thing to check when a service "cannot find" another is therefore whether both are on the same user-defined network ([doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name)).

---

## 10. Volumes and mounts: named volumes, bind mounts, tmpfs

### Simple version

A container's own files disappear with the container. To keep data, or to share files with your computer, you attach a place from outside. There are three kinds. A **named volume** is a storage box that Docker looks after and that outlives containers. A **bind mount** is a folder of your computer shown inside the container. A **tmpfs** is a scratch folder in memory that vanishes when the container ends. The `docker volume` commands manage the named volumes.

### Real-life example

A hotel room. The room (the container) is cleaned and reset after every guest. A **named volume** is a storage locker in the lobby: you keep your suitcase there and any room can use it. A **bind mount** is a window onto your own garage at home. **tmpfs** is a whiteboard in the room: quick, and wiped at check-out.

### Real-world use case

A database must keep its files when its container is replaced, so its data directory is a named volume ([doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) shows the data loss without it). A developer bind-mounts the source code folder so edits show up at once ([doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)). A hardened container gets a tmpfs for `/tmp` ([doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)). Kubernetes does the same with PersistentVolumeClaims ([doc 16 section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)).

### Technical deep dive: proven for real

**1. `docker volume create`, `ls`, `inspect`, `rm`.**

- What it does: manages named volumes. The data lives in a folder under the engine's data directory.
- What every part means:

| Part | Meaning |
|---|---|
| `docker volume create --label d06=1 d06-data` | make a named volume with a label |
| `docker volume ls --filter name=d06-` | list volumes whose names contain `d06-` (other filters: `dangling=true`, `label=`) |
| `docker volume inspect d06-data --format '...'` | describe it: driver, mountpoint (where the data is on the host), labels |
| `docker volume rm d06-data` | delete the volume **and its data** |

- Example and output (real run):

```
# create, list, inspect a named volume (d06-notes was created earlier)
$ docker volume create --label d06=1 d06-data
d06-data

$ docker volume ls --filter name=d06-
DRIVER    VOLUME NAME
local     d06-data
local     d06-notes

$ docker volume inspect d06-data --format 'driver={{.Driver}} mountpoint={{.Mountpoint}} labels={{.Labels}}'
driver=local mountpoint=/var/lib/docker/volumes/d06-data/_data labels=map[d06:1]

# data written by one container is read by another, because it lives in the volume
$ docker run --rm -v d06-data:/data pybase:2 sh -c 'echo saved in the volume > /data/a.txt'

$ docker run --rm -v d06-data:/data pybase:2 cat /data/a.txt
saved in the volume

# --mount is the long, explicit form of -v
$ docker run --rm --mount type=volume,src=d06-data,dst=/data,readonly pybase:2 sh -c 'cat /data/a.txt; echo x > /data/b.txt'
sh: 1: cannot create /data/b.txt: Read-only file system
saved in the volume
(exit code 2)

# a bind mount maps a host folder; :ro makes it read-only
$ docker run --rm -v /tmp/d06-work/hello:/host-hello:ro pybase:2 cat /host-hello/index.html
<h1>hello from the d06 demo image</h1>

$ docker run --rm -v /tmp/d06-work/hello:/host-hello:ro pybase:2 sh -c 'echo x > /host-hello/new.txt'
sh: 1: cannot create /host-hello/new.txt: Read-only file system
(exit code 2)

# tmpfs: a folder in memory that vanishes with the container
$ docker run --rm --tmpfs /scratch:size=1m pybase:2 sh -c 'echo fast > /scratch/f; cat /scratch/f; ls /scratch'
fast
f

# an anonymous volume (only a container path after -v) gets a long random name and is easy to forget
$ docker run --name d06-anon -v /anon pybase:2 sh -c true; docker inspect d06-anon --format '{{range .Mounts}}{{.Type}} {{.Destination}} name-length={{len .Name}}{{end}}'
volume /anon name-length=64

$ docker rm -v d06-anon
d06-anon

# volume rm: refused while a container uses it, fine afterwards
$ docker volume rm d06-notes
Error response from daemon: remove d06-notes: volume is in use - [6e16f0a60dc8e36f163fae4a470e569feb9e5222f236dadafc970e4915a2011c]
(exit code 1)

$ docker volume rm d06-data
d06-data
```

**How to read this output:** `create` printed the name; `ls` lists `d06-data` and the older `d06-notes` (from [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags)). `inspect` shows the driver `local`, the mountpoint `/var/lib/docker/volumes/d06-data/_data` and the label. The volume's data is the folder at the mountpoint. The run file continues with the mount forms below. At the end, `docker volume rm d06-notes` was refused because `d06-api` still used it (`volume is in use`) and `docker volume rm d06-data` worked.

- Remember: `docker volume rm` and `docker compose down -v` **delete data**. There is no undo.

**2. `-v NAME:/path` and `--mount`: use a named volume.**

| Part | Meaning |
|---|---|
| `-v d06-data:/data` | mount the named volume `d06-data` at `/data`; Docker creates it if it does not exist |
| `--mount type=volume,src=d06-data,dst=/data,readonly` | the long, explicit form: `type` (volume, bind, tmpfs), `src` (source), `dst` (destination), `readonly` |
| `:ro` at the end of `-v` | read-only |

**How to read the run:** one container wrote `saved in the volume` to `/data/a.txt`; a second container, started afterwards, read the same text: the data outlived the first container. With `--mount ...,readonly`, reading worked and writing failed with `Read-only file system` (exit code 2 from `sh`).

**3. Bind mounts: `-v /host/path:/container/path[:ro]`.**

- What it does: shows a folder of the host inside the container. Edits on either side are seen on the other side at once.

**How to read the run:** `-v /tmp/d06-work/hello:/host-hello:ro` showed the host's `index.html` inside the container, and a write attempt failed with `Read-only file system`. A bind mount needs an **absolute** path (or `$PWD/dir`; in Compose `./dir` is allowed). Without `:ro`, the container could change your files.

- Example and output (real run): what happens when the host folder does not exist.

```
# a bind mount of a folder that does not exist: -v creates it, --mount refuses
$ docker run --rm -v /tmp/d06-work/missing1:/m pybase:2 ls -ld /m
drwxr-xr-x 2 root root 4096 Dec 29 18:21 /m

$ ls -ld /tmp/d06-work/missing1
drwxr-xr-x 2 root root 4096 Dec 29 18:21 /tmp/d06-work/missing1

$ docker run --rm --mount type=bind,src=/tmp/d06-work/missing2,dst=/m pybase:2 ls -ld /m
docker: Error response from daemon: invalid mount config for type "bind": bind source path does not exist: /tmp/d06-work/missing2

Run 'docker run --help' for more information
(exit code 125)
```

**How to read this output:** with `-v`, Docker **created** the missing folder on the host, owned by root (`drwxr-xr-x ... root root`), and the container listed it. With `--mount type=bind`, the same missing folder is an error (`bind source path does not exist`, exit code 125). A typo in a `-v` path therefore silently gives an empty folder, while `--mount` tells you.

- Remember: prefer `--mount` when a missing folder should be an error.

**4. `--tmpfs /scratch:size=1m`: a folder in memory.**

**How to read the run:** the container wrote `fast` to `/scratch/f` and read it back; nothing is on disk, and it is gone when the container ends. `size=1m` limits it to one megabyte. [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) uses `--tmpfs /tmp:rw,noexec,nosuid,size=16m` together with `--read-only`.

**5. Anonymous volumes: `-v /path` with no name.**

**How to read the run:** `docker run --name d06-anon -v /anon pybase:2 sh -c true` made a volume whose name is a 64-character random id (`name-length=64`). It is easy to forget: the data stays after the container ends and shows up in `docker volume ls` with a name nobody recognises. `docker rm -v d06-anon` removed the container **and** that anonymous volume. Real `postgres:16` declares a `VOLUME` and so creates one on every `docker run` without `-v` ([doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)).

**6. The three side by side.**

| | Named volume | Bind mount | tmpfs |
|---|---|---|---|
| Written as | `-v d06-data:/data` | `-v /host/dir:/data` | `--tmpfs /data` |
| Where the data is | under Docker's data directory, managed by Docker | in a folder of the host that you choose | in memory |
| Survives `docker rm` | yes | yes (it is your folder) | no |
| Typical use | database files | source code in development, config files | scratch space for a read-only container |
| Run above | item 2 | item 3 | item 4 |

### Connecting back

The simple version said there are three kinds of attachments and `docker volume` manages the named ones. The runs show the three behaviours: data written by one container was read by the next (volume), a host file appeared inside and could be locked with `:ro` (bind mount), and the memory folder held a file that nothing on disk shows (tmpfs). The hotel story fits too: the locker (volume) kept the suitcase and refused to be emptied while a room still used it, the garage window (bind mount) showed the real files, and the whiteboard (tmpfs) is wiped at check-out. The doc that explains backup and restore of a named volume is [doc 03 section 9](03%20docker%20networking%20and%20volumes_4.md#9-backing-up-and-restoring-a-volume-with-a-throwaway-container).
