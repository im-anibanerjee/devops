# 09 — The commands behind the microservices docs, part 3 of 6: the Compose project, and names and ports

Part 2 covered `curl` when things go wrong and reading JSON. This part has two sections. [section 6](#6-the-compose-project-of-four-services-up-ps-exec-down) starts the four services of [doc 08](08%20microservices%20in%20practice_1.md) as one Compose project and shows the commands that work on the project as a whole. [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) answers the two questions behind most failed calls between services: does the name resolve, and is the port open.

**Common questions about this part, and where each one is answered:**

- Which `docker compose` commands start, list, rebuild, enter and stop the four services? → [section 6](#6-the-compose-project-of-four-services-up-ps-exec-down)
- Why do the later commands set `COMPOSE_PROJECT_NAME` and `COMPOSE_FILE`? → [section 6](#6-the-compose-project-of-four-services-up-ps-exec-down)
- Which service answers from outside, and which only from inside the network? → [section 6](#6-the-compose-project-of-four-services-up-ps-exec-down)
- Where does each command of this doc run: on the host, or inside a container? → [section 6](#6-the-compose-project-of-four-services-up-ps-exec-down)
- Who is on the network, and how does a container find a name? → [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)
- How do I check that a name resolves when `nslookup` and `dig` are not installed? → [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)
- How do I list the listening ports when `ss` and `netstat` are not installed? → [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)
- What is the difference between "name or service not known" and "connection refused"? → [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)

---

## 6. The Compose project of four services: up, ps, exec, down

### Simple version

The four services of [doc 08](08%20microservices%20in%20practice_1.md) are one Compose project: a single file lists them, and a few `docker compose` commands start, list, rebuild, enter and stop all four together. This section shows those commands on the real project, how the project is kept apart from doc 08's own (a different name and different ports, set in an override file), and which of the four can be reached from your computer: only the gateway.

### Real-life example

A food court with four stalls and one front door. The manager (Compose) opens the stalls in the right order (the kitchen before the cashier), hands every stall a card with the others' names, and puts a sign outside only on the front door. To talk to a stall at the back you go in through the front door, or the manager walks you in (`exec`).

### Real-world use case

The first command after cloning a microservices repository is `docker compose up -d`, and the second is `docker compose ps`. When something fails, `docker compose logs` and `docker compose exec` are next. The same file is the description of the system for a new colleague ([doc 08 section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)) and the model for the Kubernetes objects of [doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) that replace it later.

### Technical deep dive: proven for real

The project is the one of doc 08, built from the same files. Two preparations were made before the runs, and neither changes a file of doc 08. First, this machine cannot reach the package index, so the images are built from a folder of ready-made wheels, with the helper `tools/make_offline_context.sh` that [doc 08 section 9](08%20microservices%20in%20practice_5.md#9-every-helper-file-of-this-doc-in-full) prints in full; it copies the build context to a scratch folder (`/tmp/d09-ctx`) and adds the wheels. Second, a small override file, `compose.d09.yaml` ([section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full)), gives the images the names `d09-gateway:1` and so on, moves the gateway to host port 20900, and publishes the notifications service on 20901 for the signing demonstration of [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl). In doc 08 the notifications service has no published port. The first build was run before the captured runs, so in the runs below it is shown as cached.

**1. `COMPOSE_PROJECT_NAME` and `COMPOSE_FILE`: say it once.**

- What it does: two environment variables that `docker compose` reads, so you do not repeat `-p NAME` and a chain of `-f FILE` on every command.
- What every part means:

| Part | Meaning |
|---|---|
| `export` | make the variable visible to the programs started from this shell |
| `COMPOSE_PROJECT_NAME=d09-accounts` | the project name; it prefixes container, network and volume names (same as `-p d09-accounts`) |
| `COMPOSE_FILE=a:b:c` | the list of Compose files, separated by colons on Linux and macOS (same as `-f a -f b -f c`); later files override earlier ones |
| `compose.yaml` | the services of doc 08 |
| `compose.offline.yaml` | doc 08's override that builds from the wheels |
| `compose.d09.yaml` | this doc's override: own image names and ports |

- Example and output (real run; the export prints nothing):

```
# three environment variables replace the long chain of -f and -p options in every later command (compose reads them itself)
$ export COMPOSE_PROJECT_NAME=d09-accounts COMPOSE_FILE=compose.yaml:compose.offline.yaml:compose.d09.yaml
```

**How to read this output:** nothing prints: the variables are set. Every `docker compose` command after this one in the doc is the short form; without the variables you would type `docker compose -p d09-accounts -f compose.yaml -f compose.offline.yaml -f compose.d09.yaml ...` each time.
- Remember: every `docker compose` command runs in the folder that holds the files, or with `--project-directory`.

**2. `docker compose config --services` and `ps --format`: what is in the project, and its state.**

- What it does: `config --services` lists the service names after the files are merged; `ps` lists the containers of the project, with a format of your own.
- What every part means:

| Part | Meaning |
|---|---|
| `config` | print the merged and checked configuration (an error here means the files are wrong, before anything starts) |
| `--services` | only the service names |
| `ps` | list the project's containers |
| `--format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'` | choose the columns with a Go template: service, status, ports; `table` adds a header row |

- Example and output (real run):

```
# the four services of doc 08 as one compose project
$ docker compose config --services
accounts
notifications
transfers
gateway

$ docker compose ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE         STATUS                    PORTS
accounts        Up 28 seconds (healthy)   8000/tcp
gateway         Up 17 seconds (healthy)   127.0.0.1:20900->8000/tcp
notifications   Up 28 seconds (healthy)   127.0.0.1:20901->8000/tcp
transfers       Up 23 seconds (healthy)   8000/tcp
```

**How to read this output:** four services. In the table, all four are `Up` and `(healthy)`, which is the Docker health check of [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem). Look at the PORTS column: the gateway shows `127.0.0.1:20900->8000/tcp` (host port 20900 goes to port 8000 of the container, on this computer only); notifications shows `127.0.0.1:20901->8000/tcp`, the extra port of this doc's override; accounts and transfers show only `8000/tcp`, which means the port exists inside the network but is **not published** to the host.

**3. `docker compose build`: rebuild the images.**

- What it does: builds the images of the services that have a `build` section. Layers that have not changed come from the cache.
- What every part means:

| Part | Meaning |
|---|---|
| `build` | build (or rebuild) the images |
| `2>&1 \| grep -E 'CACHED' \| head -3` | build progress is written to standard error; this keeps only the lines that say a step came from the cache, and only 3 of them |
| `docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}' 'd09-*'` | list the local images whose name starts with `d09-`, with a chosen format |

- Example and output (real run):

```
# build all four images (cached here) and list them
$ docker compose build 2>&1 | grep -E 'CACHED' | head -3; docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}' 'd09-*'
#10 CACHED
#11 CACHED
#12 CACHED
d09-gateway:1  181MB
d09-accounts:1  181MB
d09-transfers:1  181MB
d09-notifications:1  181MB
```

**How to read this output:** nothing had changed since the first build, so the steps say `CACHED` and finish at once. The four images each show 181 MB: one Dockerfile with a build argument `SERVICE` builds all four ([doc 08 section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)), so they share the same large layers.
- Remember: `docker compose up -d --build` builds and starts in one go ([doc 06 section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run)).

**4. `docker compose down` and `up -d`: stop and start the whole project.**

- What it does: `down` stops and removes the containers and the network of the project and keeps the named volumes; `up -d` creates and starts everything again, in the order of `depends_on` and the health checks.
- What every part means:

| Part | Meaning |
|---|---|
| `down` | stop and remove the containers and the project network; named volumes stay (add `-v` to delete them too, and the data with them, [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)) |
| `up` | create what is missing and start it |
| `-d` | detached: return to the prompt, keep the services running in the background |
| `2>&1 \| grep -E 'Removed'` / `'Started\|Healthy\|Waiting'` | keep only the lines about the steps worth reading |

- Example and output (real run):

```
# stop and start the whole stack again (volumes are kept); the order follows depends_on and the health checks
$ docker compose down 2>&1 | grep -E 'Removed'
 Container d09-accounts-gateway-1 Removed 
 Container d09-accounts-transfers-1 Removed 
 Container d09-accounts-notifications-1 Removed 
 Container d09-accounts-accounts-1 Removed 
 Network d09-accounts_backend Removed 

$ docker compose up -d 2>&1 | grep -E 'Started|Healthy|Waiting'
 Container d09-accounts-accounts-1 Started 
 Container d09-accounts-accounts-1 Waiting 
 Container d09-accounts-notifications-1 Started 
 Container d09-accounts-notifications-1 Waiting 
 Container d09-accounts-accounts-1 Healthy 
 Container d09-accounts-notifications-1 Healthy 
 Container d09-accounts-transfers-1 Started 
 Container d09-accounts-transfers-1 Waiting 
 Container d09-accounts-transfers-1 Healthy 
 Container d09-accounts-gateway-1 Started 

$ docker compose ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE         STATUS                    PORTS
accounts        Up 19 seconds (healthy)   8000/tcp
gateway         Up 8 seconds (healthy)    127.0.0.1:20900->8000/tcp
notifications   Up 19 seconds (healthy)   127.0.0.1:20901->8000/tcp
transfers       Up 13 seconds (healthy)   8000/tcp
```

**How to read this output:** `down` removed the four containers and the network. `up -d` started `accounts` and `notifications` first and **waited** for them to be `Healthy`, then started `transfers` (which needs them), waited for it, and started `gateway` last (which needs transfers). That is `depends_on` with `condition: service_healthy` at work ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)). The `ps` table after it shows all four healthy again. A `Waiting` line means Compose is waiting for that container's health check; the `Healthy` line after it means the check passed and the next service may start.

**5. Only the gateway answers from the host.**

- What it does: shows the effect of publishing one port only: the gateway answers from outside, the others do not.
- What every part means:

| Part | Meaning |
|---|---|
| `curl -sS http://127.0.0.1:20900/healthz \| jq -c .` | the gateway's health route, as one JSON line |
| `curl ... http://127.0.0.1:20701/healthz` | port 20701 is the port the accounts service used in doc 08 when it ran as a plain process; in this project nothing is published on it |
| `--max-time 3` | do not wait more than 3 seconds |
| `-w '%{http_code}\n'` | print the status (`000` means no answer) |

- Example and output (real run):

```
# only the gateway answers from the host: the others have no published port
$ curl -sS http://127.0.0.1:20900/healthz | jq -c .
{"status":"ok","service":"gateway","routes":["accounts","notifications","transfers"]}

$ curl -sS -o /dev/null -w '%{http_code}\n' --max-time 3 http://127.0.0.1:20701/healthz; echo "exit code $?"
curl: (7) Failed to connect to 127.0.0.1 port 20701 after 0 ms: Couldn't connect to server
000
exit code 7
```

**How to read this output:** the gateway answers and lists the three routes it forwards. The call to 20701 ends with `Failed to connect ... Couldn't connect to server`, status `000` and exit code **7**, as in [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries). The `000` is printed by `-w` and the message by curl. The only way into accounts, transfers and notifications is through the gateway ([doc 08 section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id)) or from inside the network.

**6. `docker compose exec -T SERVICE COMMAND`: run a command inside a service.**

- What it does: starts one more program inside a running service container and prints its output.
- What every part means:

| Part | Meaning |
|---|---|
| `exec` | run a command in a running container of the project |
| `-T` | do not allocate a terminal; `exec` asks for one by default, so scripts and pipes use `-T` |
| `transfers` | the service name (not the container name) |
| `python3 -c "..."` | the program: Python is in the image, `curl` is not |
| `urllib.request.urlopen('http://accounts:8000/healthz')` | call the accounts service **by its name** from inside the network |

- Example and output (real run):

```
# exec: run a command inside one service (curl is not installed in the image, python is); -T means no terminal
$ docker compose exec -T transfers python3 -c "import urllib.request; print(urllib.request.urlopen('http://accounts:8000/healthz').read().decode())"
{"status":"ok","service":"accounts"}
```

**How to read this output:** from inside the transfers container, the name `accounts` works and port 8000 answers with the health message. That is the name lookup of [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) and the service discovery of [doc 07 section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) in one line. The image has no `curl`, so Python's standard library does the job.
- Remember: no `-T` when you want a shell (`exec SERVICE sh` with a terminal); always `-T` in scripts.

**7. The data survived the restart.**

- What it does: lists the accounts again after `down` and `up`, to show that the named volumes were kept.
- What every part means:

| Part | Meaning |
|---|---|
| `jq -c '.[] \| {id, holder}'` | for each account, an object with only its id and holder, one per line |

- Example and output (real run):

```
# the data survived the restart because the named volumes were kept
$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value' | jq -c '.[] | {id, holder}'
{"id":1,"holder":"Asha"}
{"id":2,"holder":"Ben"}
{"id":3,"holder":"Chloe"}
{"id":4,"holder":"Dev"}
```

**How to read this output:** all four accounts are still there after the project was removed and started again, because each service's database file is on a named volume that `down` does not delete ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data), [doc 07 section 3](07%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database)).

**8. Where each command of this doc runs.**

![where each command of this doc runs: the host, the published port, and the compose network](../diagrams/doc09_where_commands_run.png)

**How to read this diagram:** the blue box on the left is your shell on the host: `curl`, `jq`, `openssl`, the helper scripts and `docker compose` all run there. The amber box is the one published port, 20900, which leads to the gateway. The grey box on the right is the Compose network `d09-accounts_backend` with the four services; the services reach each other by name. A call from the host goes through the amber port. A command that must run **inside** the network goes the other way round, the grey line below: `docker compose exec -T SERVICE ...` starts a program inside a service container, which is why the checks of [section 7](#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) use `python3`, the one tool that every service image has. The red box lists what the images lack. The grey box at the bottom right is the one change this doc made: notifications is published on 20901 (loopback only), so that [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl) can send it a signed request from the host.

### Connecting back

The simple version said a few commands start, list, rebuild, enter and stop all four services together. The runs showed each: `config --services` and `ps` to see, `build` to rebuild, `down` and `up -d` to stop and start in the right order, `exec -T` to enter one service, and the port table to see that only the gateway is open to the host. The food-court story fits: the manager opens the kitchen before the cashier, and only the front door has a sign. The next part uses the same project to answer two questions that come up whenever a call fails: does the name resolve, and is the port open.

---

## 7. Names and ports: who is on the network, does a name resolve, is a port open

### Simple version

When one service calls another, two things must be true: the **name** must turn into an address, and the **port** at that address must be open. Most "it does not work" reports are one of these two. This section shows how to check both: who is on the network and with which address, how a container finds names (Docker runs a small phone book for each network), how to ask "does this name resolve?", and how to ask "is anything listening on this port?". The classic tools for this (`nslookup`, `dig`, `ss`, `netstat`) are not installed on this machine, so the section shows what each would do, labelled "not run here", and the commands that **were** run to answer the same questions.

### Real-life example

Sending a parcel. First the address book: does "Ben" map to a street and a house number (the name)? Then the door: is anyone at home to open it (the port)? A parcel can fail at either step, and the error slip tells you which one: "address unknown" or "nobody answered".

### Real-world use case

"The gateway cannot reach accounts" is debugged in this order: is the name right (`accounts`, not `account`), does it resolve from inside the gateway, is the service listening on the port the gateway uses, and does a connection open. [doc 07 section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) explains why services find each other by name, and [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) showed the embedded DNS of a Docker network; here are the commands that check it.

### Technical deep dive: proven for real

All runs use the project of [section 6](#6-the-compose-project-of-four-services-up-ps-exec-down). The container images have only `python3` of the useful tools, so the checks from inside use short Python commands. The first run lists which tools exist where, which is the reason.

**1. `command -v`: is the tool installed?**

- What it does: tells where a program is, or prints nothing and fails if it is not found. A short loop checks several tools.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose exec -T gateway sh -c '...'` | run the quoted shell script inside the gateway container |
| `for t in nslookup dig ...; do ...; done` | repeat for each name in the list, with the variable `t` |
| `command -v $t >/dev/null` | succeeds if the program `$t` exists; the output is thrown away, only the success matters |
| `if ...; then echo "$t: yes"; else echo "$t: no"; fi` | print yes or no |

- Example and output (real run, first inside the gateway container, then on the host):

```
# which name and port tools exist: none of the classic ones in the image, and not on this host either
$ docker compose exec -T gateway sh -c 'for t in nslookup dig getent ss netstat nc curl python3; do if command -v $t >/dev/null; then echo "$t: yes"; else echo "$t: no"; fi; done'
nslookup: no
dig: no
getent: no
ss: no
netstat: no
nc: no
curl: no
python3: yes

$ for t in nslookup dig getent ss netstat nc curl jq openssl; do if command -v $t >/dev/null; then echo "$t: yes"; else echo "$t: no"; fi; done
nslookup: no
dig: no
getent: yes
ss: no
netstat: no
nc: yes
curl: yes
jq: yes
openssl: yes
```

**How to read this output:** inside the service image there is **no** `nslookup`, `dig`, `getent`, `ss`, `netstat`, `nc` or `curl`: only `python3`. On the host, `getent`, `nc`, `curl`, `jq` and `openssl` exist, but `nslookup`, `dig`, `ss` and `netstat` do not. Small images leave these tools out on purpose (fewer files, a smaller attack surface, [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)), so a service image is a bad place to look for them; either add a debug container to the network or use Python, as below.
- Remember: check with `command -v` before blaming the network: the tool may simply not be there.

**2. `docker network inspect`: who is on the network.**

- What it does: shows the details of a Docker network, including every container on it and its address.
- What every part means:

| Part | Meaning |
|---|---|
| `docker network inspect d09-accounts_backend` | the network Compose made for the project (`PROJECT_NETWORK`: the project name, an underscore, the network name from the file) |
| `--format '{{range .Containers}}...{{end}}'` | loop over the containers; for each print its name and IPv4 address; `{{println}}` is a line break |
| `\| sort` | sort the lines |

- Example and output (real run):

```
# who is on the compose network, and their addresses
$ docker network inspect d09-accounts_backend --format '{{range .Containers}}{{.Name}} {{.IPv4Address}}{{println}}{{end}}' | sort

d09-accounts-accounts-1 172.18.0.2/16
d09-accounts-gateway-1 172.18.0.5/16
d09-accounts-notifications-1 172.18.0.3/16
d09-accounts-transfers-1 172.18.0.4/16
```

**How to read this output:** four containers, one per service, each with an address on the same `172.18.0.0/16` network. Each service name that the code uses (`http://accounts:8000`) is turned into the address of one of these lines. The addresses can change when the project is recreated; the names do not, which is the whole point of using names ([doc 07 section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery)).

**3. `/etc/resolv.conf`: where a container looks names up.**

- What it does: shows the file that tells programs in the container which name server to ask.
- What every part means:

| Part | Meaning |
|---|---|
| `cat /etc/resolv.conf` | print the file |
| `nameserver 127.0.0.11` | the name server: Docker's embedded DNS, which answers for the names on the container's user-defined network and passes other names on |
| `options timeout:2 attempts:3 ndots:0` | resolver options: wait 2 seconds, try 3 times, and `ndots:0` means a name with no dot is looked up as it is |
| `extservers: [...]` | the servers the embedded DNS passes other names to (made-up documentation addresses on this machine) |

- Example and output (real run):

```
# how the container finds names: the resolver is docker's own dns server at 127.0.0.11
$ docker compose exec -T gateway cat /etc/resolv.conf
# generated by docker engine.
# this file can be edited; docker engine will not make further changes once it
# has been modified.

nameserver 127.0.0.11
options timeout:2 attempts:3 ndots:0

# based on host file: '/etc/resolv.conf' (internal resolver)
# extservers: [host(203.0.113.53) host(10.255.255.53)]
# overrides: []
# option ndots from: internal
```

**How to read this output:** the file was written by the Docker engine (the first comment says so). The one name server is `127.0.0.11`, an address that only exists inside the container's own network namespace. Names of containers on the same network are answered there; names of the outside world are passed to the servers listed in the `extservers` comment.

**4. A name lookup from inside, without `nslookup`.**

- What it does: asks the system resolver for a name and prints the addresses; a name that does not exist raises an error.
- What every part means:

| Part | Meaning |
|---|---|
| `python3 -c "..."` | run the Python code in the quotes |
| `socket.gethostbyname_ex(n)` | resolve a name; returns the official name, aliases and the list of addresses; `[2]` takes the address list |
| `[print(n, ...) for n in (...)]` | one line per name |
| `d09-accounts-accounts-1` | the container name; it resolves too |
| `socket.gaierror: [Errno -2] Name or service not known` | the error for a name that does not exist (`gai` is "get address info") |
| `2>&1 \| tail -1` | the last line of the error text, which is the message |

- Example and output (real run):

```
# a service name, and the container name, both resolve (the name lookup is done with python because the image has no nslookup)
$ docker compose exec -T gateway python3 -c "import socket; [print(n, socket.gethostbyname_ex(n)[2]) for n in ('accounts', 'transfers', 'notifications', 'd09-accounts-accounts-1')]"
accounts ['172.18.0.2']
transfers ['172.18.0.4']
notifications ['172.18.0.3']
d09-accounts-accounts-1 ['172.18.0.2']

# a name that does not exist
$ docker compose exec -T gateway python3 -c "import socket; socket.gethostbyname('payments')" 2>&1 | tail -1
socket.gaierror: [Errno -2] Name or service not known
```

**How to read this output:** `accounts`, `transfers` and `notifications` resolve to the addresses shown by `docker network inspect` in item 2, and the container's full name resolves to the same address as its service name. The made-up name `payments` fails with `Name or service not known`. This is what `nslookup accounts` would answer, minus the format.

**5. `nslookup` and `dig` (not run here).**

These two ask a name server a question directly and print the whole answer. Neither is installed here, so **nothing below was run and no output is shown**; the flags come from the manuals of the tools.

| Command | What it does |
|---|---|
| `nslookup NAME` | ask the name server in `resolv.conf` for the address of NAME |
| `nslookup NAME SERVER` | ask a specific server instead |
| `nslookup -type=MX NAME` | ask for a record type other than the address (here: mail servers) |
| `dig NAME` | the full answer with all sections |
| `dig +short NAME` | only the answer, one line per record, handy in scripts |
| `dig @SERVER NAME` | ask a specific server |
| `dig NAME A` | ask for a record type (A is the IPv4 address) |

The difference from `getent hosts NAME` (next item) is that `nslookup` and `dig` talk to the DNS server **directly**, while `getent` and normal programs go through the system's lookup rules, which also read `/etc/hosts`. For a Docker service name both agree. When they disagree, you have found a problem with `/etc/hosts` or with the lookup order.

**6. `getent hosts NAME`: the lookup that programs use.**

- What it does: asks the same lookup that normal programs use (the system resolver, which reads `/etc/hosts` and DNS) and prints the address and name. Exit code 2 means the name was not found.
- What every part means:

| Part | Meaning |
|---|---|
| `getent hosts localhost` | look up `localhost` in the hosts database |
| `getent hosts accounts` | look up `accounts`; on the host, Docker's names are not known |
| `; echo "exit code $?"` | print the exit code of the last command |

- Example and output (real run, on the host, because the service images have no `getent`):

```
# the host has getent: it knows host names from /etc/hosts and the host's dns, not docker's names
$ getent hosts localhost; getent hosts accounts; echo "exit code $?"
127.0.0.1       localhost
exit code 2
```

**How to read this output:** `localhost` resolves to `127.0.0.1`. `accounts` prints nothing and the exit code is **2**: the **host** does not know the names of the containers, because the embedded DNS exists only inside the Docker network. That is a classic confusion: a name that works from one container does not work from the host (use the published port, `127.0.0.1:20900`, instead).
- Remember: names of services work inside the network; from outside, use published ports.

**7. Which ports listen: `ss -ltn`, `netstat -ltn` (not run here) and `listening.py` (run).**

- What it does: lists the TCP ports on which a program waits for connections. `ss` and `netstat` do it with flags; the helper script `listening.py` of this doc reads the same table from the kernel.
- What every part means (the flags are from the manual of `ss`, not run here):

| Part | Meaning |
|---|---|
| `ss -l` | only listening sockets |
| `ss -t` | only TCP |
| `ss -n` | numbers, do not turn ports and addresses into names |
| `ss -p` | also show the process (needs enough rights) |
| `ss -ltn` | the three together: listening TCP sockets, numeric |
| `netstat -ltn` | the older tool with the same idea: `-l` listening, `-t` TCP, `-n` numeric |
| `python3 - < listening.py` | run the script from standard input: `-` means "the program comes from the input"; the `<` feeds it from the file on the host into the container |

- Example and output (real run of `listening.py`, which prints one line for every listening TCP socket; the script is printed in full in [section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full)):

```
# listening ports, read from the kernel table by the script listening.py (what ss -ltn would show)
$ docker compose exec -T accounts python3 - < /tmp/d09-work/listening.py
LISTEN  0.0.0.0:8000
LISTEN  127.0.0.11:32917

$ docker compose exec -T gateway python3 - < /tmp/d09-work/listening.py
LISTEN  0.0.0.0:8000
LISTEN  127.0.0.11:42323
```

**How to read this output:** both containers listen on `0.0.0.0:8000`: port 8000 on every address of the container, which is why other containers can reach it by name. The second line, `127.0.0.11:PORT`, is Docker's embedded DNS server of item 3, listening at the address that `resolv.conf` names, on a port that differs per container. The script reads `/proc/net/tcp`, where the kernel keeps its table of TCP sockets; the state `0A` in that table means "listening". It also reads `/proc/net/tcp6` for IPv6; nothing listened there.
- Remember: `0.0.0.0` means "reachable from other containers", `127.0.0.1` means "only from inside this container": a service bound to `127.0.0.1` cannot be reached by name from another container.

**8. Can I connect: `socket.create_connection` and `nc -z`.**

- What it does: tries to open a TCP connection and reports whether it worked. This tests the name and the port together.
- What every part means:

| Part | Meaning |
|---|---|
| `socket.create_connection(('accounts', 8000), 2)` | resolve the name, connect to port 8000, wait at most 2 seconds; raises an error if it fails |
| `ConnectionRefusedError: [Errno 111]` | the name resolved, but nothing listens on that port |
| `nc -z HOST PORT` | netcat in "scan" mode: connect and close, send nothing; exit code 0 if it opened, 1 if not |

- Example and output (real run, first inside the gateway container, then on the host):

```
# can this container connect to that name and port: a refused port and a good port
$ docker compose exec -T gateway python3 -c "import socket; socket.create_connection(('accounts', 8000), 2); print('accounts:8000 open')"
accounts:8000 open

$ docker compose exec -T gateway python3 -c "import socket; socket.create_connection(('accounts', 8001), 2)" 2>&1 | tail -1
ConnectionRefusedError: [Errno 111] Connection refused
```

```
# from the host: nc -z only tests whether a tcp port accepts a connection (exit code 0 yes, 1 no)
$ nc -z 127.0.0.1 20900; echo "20900 exit code $?"
Connection to 127.0.0.1 20900 port [tcp/*] succeeded!
20900 exit code 0

$ nc -z 127.0.0.1 20701; echo "20701 exit code $?"
20701 exit code 1
```

**How to read this output:** from inside, `accounts:8000` opens; `accounts:8001` is **refused** (the name worked, the port is closed: the same case as curl's exit 7). From the host, `nc -z` to the gateway's published port 20900 succeeds (exit 0), and to 20701 fails (exit 1, no message because `nc` prints one only on success here): nothing is published there.
- Remember: "refused" means the name is right and the port is wrong; "name or service not known" means the name is wrong.

### Connecting back

The simple version said two things must be true: the name must resolve and the port must be open. The runs checked both: the network listing and `resolv.conf` showed how the name is answered, the Python lookup resolved the service and container names and failed on a made-up name, `listening.py` showed the open port 8000, and `create_connection` and `nc -z` showed an open and a refused port. The parcel story fits: "address unknown" is the `gaierror`, "nobody answered" is the refused connection. `nslookup`, `dig`, `ss` and `netstat` were described but not run, and are labelled as such. The next section uses the one service that has a published port besides the gateway, notifications, to check a signed request.
