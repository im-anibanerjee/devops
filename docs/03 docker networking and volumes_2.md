# 03 — Docker networking and volumes, part 2 of 5: names, the Accounts API and its database, and keeping networks apart

Part 1 ([part 1](03%20docker%20networking%20and%20volumes_1.md)) explained how one container gets a private address on the `docker0` bridge, and what `-p` does for traffic coming from outside. This part is about traffic **between containers**: why a container cannot find another by name on the default network, what changes on a network you create yourself, how the Accounts API of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) reaches its PostgreSQL container by name (a real request that works), what goes wrong when the two are on different networks (a real failure), and how networks are kept apart on purpose.

Everything here was run for real on the shared engine, with the stand-ins `pybase:2` and `pgbase:1` of doc 02 and the real `accounts-api:1.0`. The database password `testpw-not-real` and the user `secret123` are made up for the test, and are not real credentials. Doc 04 ([doc 04](04%20docker%20compose_1.md)) writes this same pair as one Compose file; this part uses plain `docker` commands so that every piece is visible.

**Common questions about this part, and where each one is answered:**

- Why can one container not reach another by name on the default bridge? → [section 4](#4-user-defined-networks-and-finding-containers-by-name)
- What is the address 127.0.0.11 in a container's `resolv.conf`? → [section 4](#4-user-defined-networks-and-finding-containers-by-name)
- What is a network alias, and what happens when two containers share one? → [section 4](#4-user-defined-networks-and-finding-containers-by-name)
- Why does the address of a container change, and why must I never write it into a config file? → [section 4](#4-user-defined-networks-and-finding-containers-by-name)
- How does the Accounts API find PostgreSQL? What goes into `DATABASE_URL`? → [section 5](#5-the-accounts-api-reaches-its-database-by-name)
- Why does `localhost` not work as the database host inside a container? → [section 5](#5-the-accounts-api-reaches-its-database-by-name)
- The `/docs` page answers but `/accounts` returns 500: what does that mean? → [section 5](#5-the-accounts-api-reaches-its-database-by-name)
- Does the database need `-p`? → [section 5](#5-the-accounts-api-reaches-its-database-by-name)
- How are two Docker networks kept apart, and what does a blocked connection look like? → [section 6](#6-keeping-networks-apart-and-a-container-on-two-networks)
- How do I put a running container on a second network? → [section 6](#6-keeping-networks-apart-and-a-container-on-two-networks)
- What is an internal network? → [section 6](#6-keeping-networks-apart-and-a-container-on-two-networks)

---

## 4. User-defined networks and finding containers by name

### Simple version

Containers need to call each other, and nobody wants to type numbers like `172.20.0.3`: those numbers change every time a container is replaced. On a network **you create yourself**, Docker keeps a **phone book** for you: every container on that network can be called by its **name**, and Docker looks up the current number. On the **default** network there is no phone book; you would have to know the number.

### Real-life example

A company's internal phone system. If you only have a list of desk numbers, and people change desks every week, you spend your day chasing numbers. If the system has a directory ("call Priya"), you dial the name and the system finds the desk. A user-defined network is the company with a directory; the default bridge is the room with desk numbers only.

### Real-world use case

Every multi-container app on one machine relies on this. The Accounts API is configured with `...@d03-db:5432/...`, not with an IP address, so replacing the database container does not break the API. Docker Compose ([doc 04 section 3](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)) creates a user-defined network for every project automatically, which is why a Compose file can say `db` as a host name. Kubernetes works the same way at a larger scale: a **Service** gets a name and a cluster-wide DNS entry, covered in doc 10 ([doc 10 section 5](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)), and the instability of container addresses is the exact problem that doc 10's [section 2](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable) starts from.

### Technical deep dive — proven for real

![Names work on a user-defined network, not on the default bridge](../diagrams/doc03_dns_names.png)

**How to read this diagram:** the left half is the default bridge. Two containers (grey) sit on it with addresses 172.17.0.2 and 172.17.0.3. The red arrow is `d03-b1` asking for the name `d03-b2`: it fails. The red box below says why: the container's `resolv.conf` points at the host's own DNS servers, which know nothing about containers. The right half is a user-defined network. `d03-c2` asks for `web`, an alias of `d03-c1`, and it works (green). The green box below says why: the container's `resolv.conf` points at `127.0.0.11`, Docker's embedded DNS server, which knows every container on the network by name and alias, and passes other names on to the host's servers. The line at the bottom says this was measured in the runs below.

**1. On the default bridge, names do not work, addresses do.** Two containers were started on the default network. The first looks up the second by name, and by address; then it opens a connection to the address; then its `resolv.conf` and `hosts` file are printed:

```
$ docker run -d --name d03-b1 d03-tools:1
8850b7e77730b8836cd6d900879d4a7041551f84e7863412bd7ad6d27ab225be
$ docker run -d --name d03-b2 d03-tools:1
5214cd17a32eeb0719d85e725b9d73d8ce9e76fb10405bd3b48b7e997462680a
$ docker exec d03-b1 python3 lookup.py d03-b2 172.17.0.3
d03-b2 -> FAILED ([Errno -2] Name or service not known)
172.17.0.3 -> 172.17.0.3
$ docker exec d03-b1 python3 probe.py 172.17.0.3 8080
connect to 172.17.0.3:8080 -> OK
$ docker exec d03-b1 cat /etc/resolv.conf | grep -v '^#' | grep .
nameserver 203.0.113.53
nameserver 10.255.255.53
options timeout:2 attempts:3
$ docker exec d03-b1 cat /etc/hosts
127.0.0.1	localhost
172.17.0.2	8850b7e77730
```

**How to read this output, step by step:**

- `lookup.py d03-b2 172.17.0.3` prints one failure and one success. The name `d03-b2` gives `Name or service not known` (the resolver code `-2`: nobody could answer). The address `172.17.0.3` is "resolved" to itself, which is what an address always does.
- `probe.py 172.17.0.3 8080` connects: the network works fine between the two containers; only the **name** does not.
- `resolv.conf` (comment lines removed) lists the host's own name servers, `203.0.113.53` and `10.255.255.53`. Docker copied the host's list. Those servers have never heard of `d03-b2`.
- `/etc/hosts` has only `localhost` and the container's own line. There is no other name in it.
- A side note, not run here: before user-defined networks existed, the way to give a container a name on the default bridge was the `--link` option, which is now called legacy by Docker and is not used in new work.

**2. A user-defined network is its own bridge.** One command creates it:

```
$ docker network create d03-net
5050c198988537d6f9315c98c773a144a6612d1171606453ec1e6ff0f7403690
$ docker network inspect d03-net --format 'driver={{.Driver}} subnet={{(index .IPAM.Config 0).Subnet}} gateway={{(index .IPAM.Config 0).Gateway}} bridge-name-on-host=br-{{printf "%.12s" .Id}}'
driver=bridge subnet=172.20.0.0/16 gateway=172.20.0.1 bridge-name-on-host=br-5050c1989885
$ python3 ifaddr.py | grep "name=br-$(docker network inspect d03-net --format '{{printf "%.12s" .Id}}')"
index=157 name=br-5050c1989885 ip=172.20.0.1 mac=96:b0:85:3e:cc:bf peer_index=157
$ docker run -d --name d03-c1 --network d03-net --network-alias web d03-tools:1
d0929235af1387ec184965427410344a8eb03ad985fc383fccb7428f2cc3c371
$ docker run -d --name d03-c2 --network d03-net d03-tools:1
a47d7e51baf3ff15befe6268cb09e40308d0678759bd174d05db0a224588d46b
$ docker exec d03-c2 python3 lookup.py d03-c1 web d03-c2 localhost nosuchname
d03-c1 -> 172.20.0.2
web -> 172.20.0.2
d03-c2 -> 172.20.0.3
localhost -> 127.0.0.1
nosuchname -> FAILED ([Errno -2] Name or service not known)
$ docker exec d03-c2 python3 probe.py d03-c1 8080
connect to d03-c1:8080 -> OK
$ docker exec d03-c2 python3 probe.py web 8080
connect to web:8080 -> OK
$ docker exec d03-c2 python3 -c "import urllib.request; print(urllib.request.urlopen('http://web:8080/').read().decode().strip())"
hello from d0929235af13, you are 172.20.0.3
$ docker exec d03-c2 cat /etc/resolv.conf
# Generated by Docker Engine.
# This file can be edited; Docker Engine will not make further changes once it
# has been modified.

nameserver 127.0.0.11
options timeout:2 attempts:3 ndots:0

# Based on host file: '/etc/resolv.conf' (internal resolver)
# ExtServers: [host(203.0.113.53) host(10.255.255.53)]
# Overrides: []
# Option ndots from: internal
$ docker exec d03-c2 cat /etc/hosts
127.0.0.1	localhost
172.20.0.3	a47d7e51baf3
$ docker exec d03-c2 grep -E 'sl|0B00007F' /proc/net/udp
   sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode ref pointer drops            
  459: 0B00007F:ED5A 00000000:0000 07 00000000:00000000 00:00000000 00000000     0        0 53807 2 000000003a6965ba 0         
$ docker inspect d03-c1 --format '{{json .NetworkSettings.Networks}}' | jq '."d03-net" | {Aliases, DNSNames, IPAddress, Gateway}'
{
  "Aliases": [
    "web"
  ],
  "DNSNames": [
    "d03-c1",
    "web",
    "d0929235af13"
  ],
  "IPAddress": "172.20.0.2",
  "Gateway": "172.20.0.1"
}
```

**How to read this output, step by step:**

- `docker network create d03-net` prints the id of the new network. With no options it uses the `bridge` driver, so it is a **user-defined bridge**.
- `docker network inspect` shows the subnet `172.20.0.0/16` and gateway `172.20.0.1` Docker picked, and the name the bridge has on the host: `br-` plus the first 12 characters of the network id (`br-5050c1989885`). The next line finds that interface on the host with `ifaddr.py`: a new bridge exists, with the gateway address. **Each user-defined network is a separate bridge**, a separate subnet and a separate switch; that is what keeps networks apart ([section 6](#6-keeping-networks-apart-and-a-container-on-two-networks)).
- Two containers were started on it: `d03-c1` with `--network-alias web`, and `d03-c2` with no alias. `lookup.py` run in `d03-c2` resolves the **container name** `d03-c1` (172.20.0.2), the **alias** `web` (the same address), its own name `d03-c2`, and `localhost`; a made-up name fails. `probe.py` connects through the name and through the alias. The HTTP call through `http://web:8080/` is answered by `d03-c1`, and the answer says `you are 172.20.0.3`: the caller's real address, with no NAT in between (compare the `172.17.0.1` of part 1's `-p` call).
- The container's `resolv.conf` now reads `nameserver 127.0.0.11`, with `ndots:0` among the options, and comments that say Docker generated it from the host's file, and that the host's servers (`ExtServers`) are kept to forward other questions to. `/etc/hosts` is unchanged: names are **not** put in the hosts file; they are answered by the resolver.
- The line from `/proc/net/udp` shows a UDP socket bound to `0B00007F`, which is `127.0.0.11` written in the same reverse byte order as part 1's routes (`7F 00 00 0B` read from the right). So **inside the container's own network namespace there is a socket on 127.0.0.11**. Which process owns that socket was not checked here; that Docker's daemon is the one that answers is from Docker's documentation, not something proved in this run.
- `docker inspect` shows what Docker recorded for the container on this network: `Aliases` is `["web"]`, and `DNSNames` lists the three names that resolve to this container: its name, its alias and its short id.

**3. Aliases, outside names, and addresses that do not last.**

```
$ docker run -d --name d03-c3 --network d03-net --network-alias web d03-tools:1
e29195ac1b4769efa3ee7f2b843bba083fe83c590b1bc37c366ffe0ac001d2f5
# two containers answer to the alias web: the lookup returns both addresses
$ docker exec d03-c2 python3 lookup.py web d03-c1 d03-c3
web -> 172.20.0.2 172.20.0.4
d03-c1 -> 172.20.0.2
d03-c3 -> 172.20.0.4
$ docker exec d03-c2 python3 lookup.py example.com
example.com -> FAILED ([Errno -2] Name or service not known)
# the addresses are not stable: stop one container, start another, then start the first again
$ docker exec d03-c2 python3 lookup.py d03-c3
d03-c3 -> 172.20.0.4
$ docker stop d03-c3
d03-c3
$ docker exec d03-c2 python3 lookup.py d03-c3
d03-c3 -> FAILED ([Errno -2] Name or service not known)
$ docker run -d --name d03-c4 --network d03-net d03-tools:1
85adfe9264812f95f9ce4601aeb314803264d7d081dc19bc763d32cd1ed1bb63
$ docker start d03-c3
d03-c3
$ docker exec d03-c2 python3 lookup.py d03-c3 d03-c4
d03-c3 -> 172.20.0.5
d03-c4 -> 172.20.0.4
```

**How to read this output, step by step:**

- A third container, `d03-c3`, was started with the same alias `web`. Looking up `web` now returns **both** addresses (172.20.0.2 and 172.20.0.4): one name, several answers. That is **DNS round robin**, the simplest way to spread calls over several copies; the order of answers can differ, and the lookup script prints them sorted to keep the output the same each time. A real load balancer is a different thing and is not shown here (the Kubernetes version is a Service, [doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)).
- `lookup.py example.com` fails here. That is a fact about this machine and not about Docker: this machine's network policy does not let containers reach outside names (the same reason Docker Hub cannot be reached, see [section 11](03%20docker%20networking%20and%20volumes_5.md#11-how-the-output-in-this-doc-was-actually-captured)), so the embedded server had nobody outside to ask. The `ExtServers` line of `resolv.conf` shows where it would have asked. That Docker passes unknown names to the host's servers is documented; this run only shows the setting.
- The last block is the most useful surprise. `d03-c3` resolves to 172.20.0.4. After `docker stop d03-c3` its **name stops resolving at all** (a stopped container is not in the phone book). A new container, `d03-c4`, is started, and when `d03-c3` is started again, it comes back with **172.20.0.5**, while `d03-c4` holds **172.20.0.4**: the address `d03-c3` used to have now belongs to somebody else. If another container had stored `172.20.0.4` in a config file, it would now be talking to the wrong program.

**4. What to take from it.**

- Always call containers by name (or alias), never by address; the name follows the container, and the address does not.
- Names work only **between containers on the same user-defined network** ([section 6](#6-keeping-networks-apart-and-a-container-on-two-networks) shows what a different network does).
- The default bridge does not give names, and Compose and Kubernetes both avoid it: Compose makes a user-defined network per project ([doc 04 section 2](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml)), Kubernetes gives every Pod an address from a pool and puts a name in front of the Pods ([doc 10 section 2](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable)).

### Connecting back

The simple version said a user-defined network keeps a phone book and the default bridge does not. The `resolv.conf` files are the proof: the default bridge copies the host's servers (no directory), the user-defined network points at `127.0.0.11` (Docker's directory). The company example said desks change weekly: the last block of point 3 showed an address handed from one container to the next, while the name kept working.

---

## 5. The Accounts API reaches its database by name

### Simple version

The Accounts API is a program that needs a database to remember accounts and users. The database is another container. To let them talk, put both on the same user-defined network, and tell the API the database's **name** instead of its address. Only the API is opened to the outside (`-p`); the database stays behind it, reachable only by containers on the same network.

### Real-life example

A shop with a counter and a safe in the back room. Customers talk to the counter (the API) through the shop window (`-p`). The counter staff talk to the safe (the database) through an inside door that customers cannot use. The safe is never put out on the pavement.

### Real-world use case

This is the standard shape of a small web service: one published API container, one unpublished database container, one private network between them. Exposing the database port to the host or the internet is one of the commonest self-inflicted security problems; with this layout it cannot happen by accident. In the rest of the series the same layout reappears as a Compose file ([doc 04 section 3](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)), as a Kubernetes Deployment next to a StatefulSet and a headless Service ([doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)), and, for the microservices of doc 07, as one database per service ([doc 07 section 2](07%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file)).

### Technical deep dive — proven for real

**1. The setting that connects them.** The Accounts API reads its database address from the environment variable `DATABASE_URL` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)). Its parts, with the values used in this doc:

| part of `postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts` | meaning |
|---|---|
| `postgresql+asyncpg` | the database type and the Python driver (asyncpg, the async driver the app uses) |
| `accounts` | the database user (made up for this demo) |
| `testpw-not-real` | the user's password (made up for this demo; [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) shows how a real one must be passed) |
| `d03-db` | the **host**: the name of the database container on the shared network |
| `5432` | PostgreSQL's port **inside** the database container (the real one, not a published one) |
| `accounts` | the name of the database inside the server |

**2. The database container, the tables, and the API.** The database container is started on `d03-net` with its three settings and **no `-p`**. Next a throwaway container of the API image creates the tables with the script `init_db.py` that doc 04 provides ([doc 04 section 3](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line); the app has no tables of its own and no migrations, only the script and the tests create them). That container also gets the script by a **bind mount**, the `-v ...:ro` option, explained in [section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data). Last, the API container is started, published on the host's loopback only:

```
$ docker run -d --name d03-db --network d03-net -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
fb65889222ba1e4451148dbcd87793fda475afe689aab8eb3c550455c7265357
$ docker exec d03-db /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts
/var/run/postgresql:5432 - accepting connections
$ docker ps --filter name=^d03-db --format 'table {{.Names}}\t{{.Ports}}\t{{.Status}}'
NAMES     PORTS      STATUS
d03-db    5432/tcp   Up 10 seconds
$ docker run --rm --network d03-net -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts -v /home/claude/work/series/shared/accounts-ctx/init_db.py:/code/init_db.py:ro accounts-api:1.0 python3 init_db.py --wait 30
init_db: tables ready after 1 attempt(s): accounts, users
$ docker run -d --name d03-api --network d03-net -p 127.0.0.1:20320:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts accounts-api:1.0
e0091a8c39ab6909db129011885958f4ebe9ddb240d3200bf24c2f7c62a8468f
```

**How to read this output, step by step:**

- The first command starts `d03-db` from `pgbase:1` on `d03-net`. The three `-e` settings are the ones the stand-in image (like the real `postgres:16`) understands: `POSTGRES_USER`, `POSTGRES_PASSWORD` (required), `POSTGRES_DB`. The database takes a few seconds to initialise, so the next command asks `pg_isready` (the PostgreSQL tool that says "accepting connections") before going on. On a loaded machine this can take longer, and the wait matters: [doc 04 section 4](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) is about exactly that first-start problem.
- `docker ps` shows the database's PORTS as `5432/tcp` with no arrow: **not published**. Anyone outside the Docker networks has no way in.
- The `--rm` container runs `init_db.py --wait 30` against `...@d03-db:5432/accounts`, the name resolved by the embedded DNS of [section 4](#4-user-defined-networks-and-finding-containers-by-name). It prints `tables ready after 1 attempt(s): accounts, users` and is removed. That one line proves a container of the API image reached the database container **by name**.
- The API container is started with the same `DATABASE_URL`, and with `-p 127.0.0.1:20320:8000`: host port 20320 on loopback to the API's port 8000 ([section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)).

**3. A real request through both containers.** From the host, `curl` registers a user, logs in to get a token, creates an account with that token, and lists accounts; then `psql` inside the database container reads the same rows:

```
$ curl -s -X POST http://127.0.0.1:20320/register -H 'Content-Type: application/json' -d '{"username":"ani","password":"secret123"}'
{"id":1,"username":"ani"}
$ curl -s -X POST http://127.0.0.1:20320/token -d 'username=ani&password=secret123' | jq -c '{token_type, access_token: (.access_token[0:12] + "...")}'
{"token_type":"bearer","access_token":"eyJhbGciOiJI..."}
$ TOKEN=$(curl -s -X POST http://127.0.0.1:20320/token -d 'username=ani&password=secret123' | jq -r .access_token); curl -s -X POST http://127.0.0.1:20320/accounts -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"holder":"Asha","balance":120.5}'
{"id":1,"holder":"Asha","balance":120.5}
$ curl -s http://127.0.0.1:20320/accounts | jq -c .
[{"id":1,"holder":"Asha","balance":120.5},{"id":2,"holder":"Ravi","balance":80.0}]
$ docker exec d03-db psql -U accounts -d accounts -c 'select id, holder, balance from accounts order by id'
 id | holder | balance 
----+--------+---------
  1 | Asha   |   120.5
  2 | Ravi   |      80
(2 rows)
```

**How to read this output, step by step:**

- `POST /register` answers `{"id":1,"username":"ani"}`: the API wrote a row into the `users` table of the database in the other container.
- `POST /token` returns a bearer token; the output is cut to its first 12 characters so as not to fill the page. The third command asks for a token and uses it in the `Authorization` header to `POST /accounts`: the answer `{"id":1,"holder":"Asha","balance":120.5}` is the new row. (A second account, Ravi, was created the same way, without printing.)
- `GET /accounts` returns both accounts as a JSON list.
- `psql` inside `d03-db` prints the table: the same two rows, with the same ids. The row that `curl` created through the published port, passed through the API container, crossed the private network by name, and ended up in the other container's database, was read back from inside that other container. That is the whole chain, proven end to end.

![The Accounts API and its database: one network, one published port](../diagrams/doc03_accounts_db_network.png)

**How to read this diagram:** on the left, `curl` calls the published port (`127.0.0.1:20320`). Inside the amber `d03-net` box, the green `d03-api` container calls the purple `d03-db` container by the name `d03-db` on port 5432; the database has no `-p` and cannot be reached from outside. The red note under the two boxes is the first failure shown below (`localhost`). The grey box at the bottom is a second network with a container `d03-api2` that is only on it: it cannot resolve the name, and its packets to the database's address are dropped; that is the second failure, in [section 6](#6-keeping-networks-apart-and-a-container-on-two-networks). The side note says how it is repaired.

**4. The most common mistake: `localhost`.** Inside a container, `localhost` means **the container itself**. An API container started with `...@localhost:5432/...` looks for a database inside itself and finds nothing:

```
$ docker run -d --name d03-api3 --network d03-net -p 127.0.0.1:20322:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@localhost:5432/accounts accounts-api:1.0
aea685916e25fecb76586439d9d2d456653265c3a287391b4edd02f59255dfb5
$ curl -s -w '\nGET /accounts -> %{http_code}\n' http://127.0.0.1:20322/accounts
Internal Server Error
GET /accounts -> 500
$ docker logs d03-api3 2>&1 | grep -E 'ConnectionRefusedError|Connect call failed' | tail -2
    raise OSError(err, f'Connect call failed {address}')
ConnectionRefusedError: [Errno 111] Connect call failed ('127.0.0.1', 5432)
$ docker exec d03-api3 python3 -c "import socket; print(socket.getaddrinfo('localhost', 5432, socket.AF_INET)[0][4])"
('127.0.0.1', 5432)
```

**How to read this output, step by step:**

- The container starts and the API answers; the failure comes only when a request needs the database: `GET /accounts` returns `500 Internal Server Error`. The app itself printed no friendly message; the cause is in the container's log.
- The log's last lines say `ConnectionRefusedError: [Errno 111] Connect call failed ('127.0.0.1', 5432)`: the API connected to 127.0.0.1, port 5432, inside its own container, where nobody listens, and was refused.
- Resolving `localhost` inside the container prints `('127.0.0.1', 5432)`, which confirms where the API went. The fix is the host in `DATABASE_URL`: the name of the database container. (The same mistake in a Kubernetes manifest is the same fix, with the Service name: [doc 13 section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app).)

**5. The same job as one script.** The commands above, written once as a shell script, so that the "long way" can be compared with Compose in doc 04:

```
 1  #!/usr/bin/env bash
 2  # the long way to run the Accounts API with its database, using only docker commands
 3  # doc 04 does the same job with one compose file
 4  set -euo pipefail
 5
 6  # every name can be overridden from outside, the defaults are for a machine with internet
 7  NET=${NET:-accounts-net}
 8  DB=${DB:-accounts-db}
 9  API=${API:-accounts-api}
10  VOL=${VOL:-accounts-pgdata}
11  DB_IMAGE=${DB_IMAGE:-postgres:16}
12  API_IMAGE=${API_IMAGE:-accounts-api:1.0}
13  PORT=${PORT:-8000}
14  PW=${PW:-testpw-not-real}
15  PG_ISREADY=${PG_ISREADY:-pg_isready}
16  INIT_DB=${INIT_DB:-./init_db.py}
17  URL="postgresql+asyncpg://accounts:$PW@$DB:5432/accounts"
18
19  case "${1:-up}" in
20    up)
21      docker network create "$NET"
22      docker volume create "$VOL"
23      docker run -d --name "$DB" --network "$NET" \
24        -v "$VOL":/var/lib/postgresql/data \
25        -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD="$PW" -e POSTGRES_DB=accounts \
26        "$DB_IMAGE"
27      # wait until the database accepts connections
28      until docker exec "$DB" "$PG_ISREADY" -U accounts -d accounts >/dev/null 2>&1; do sleep 1; done
29      # create the tables once, from a throwaway container on the same network
30      docker run --rm --network "$NET" -e DATABASE_URL="$URL" \
31        -v "$(realpath "$INIT_DB")":/code/init_db.py:ro \
32        "$API_IMAGE" python3 init_db.py --wait 30
33      docker run -d --name "$API" --network "$NET" \
34        -p 127.0.0.1:"$PORT":8000 -e DATABASE_URL="$URL" \
35        "$API_IMAGE"
36      ;;
37    down)
38      docker rm -f "$API" "$DB"
39      docker network rm "$NET"
40      ;;
41    wipe)
42      docker volume rm "$VOL"
43      ;;
44    *)
45      echo "usage: $0 up | down | wipe" >&2
46      exit 1
47      ;;
48  esac
```

**What each part does:**

- Lines 6 to 17: every name and setting has a default for a machine with internet (`postgres:16`, `accounts-api:1.0`, port 8000) and can be changed from outside, which is how this doc ran it on the stand-ins (the next output). `URL` is built from the same parts as the table in point 1, with the database container's name as the host.
- `up` (lines 20 to 36): creates the network and a named volume (explained in [section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)), starts the database on the network with the volume mounted at PostgreSQL's data folder, waits with `pg_isready`, creates the tables from a throwaway container, and starts the API with its single published port.
- `down` and `wipe` (lines 37 to 43): `down` removes the two containers and the network; `wipe` removes the volume, kept apart on purpose, so that stopping the app never deletes the data by accident.

```
# the stand-in settings used here (on a machine with internet none of these is needed)
$ export NET=d03-sh-net DB=d03-sh-db API=d03-sh-api VOL=d03-sh-pgdata PORT=20330
$ export DB_IMAGE=pgbase:1 PG_ISREADY=/usr/lib/postgresql/16/bin/pg_isready INIT_DB=shared/accounts-ctx/init_db.py
$ ./accounts-db-run.sh up
086788588c965d07dfd547a015d417205664fff5d573d483444e708981fa295d
d03-sh-pgdata
2f8257f611a59e3258a47d6697bae6b2c98c254409d5ccb171a7c0a55accc0fb
init_db: tables ready after 1 attempt(s): accounts, users
b8a85445abf9633d8788654c65a92b0df00cb8abad0ca3c33de32ea97bbfdd37
$ curl -s -o /dev/null -w 'GET /docs -> %{http_code}\n' http://127.0.0.1:20330/docs; curl -s -w ' <- GET /accounts -> %{http_code}\n' http://127.0.0.1:20330/accounts
GET /docs -> 200
[] <- GET /accounts -> 200
$ docker ps --filter name=^d03-sh- --format 'table {{.Names}}\t{{.Ports}}'
NAMES        PORTS
d03-sh-api   127.0.0.1:20330->8000/tcp
d03-sh-db    5432/tcp
$ ./accounts-db-run.sh down
d03-sh-api
d03-sh-db
d03-sh-net
$ docker volume ls --filter name=^d03-sh-pgdata --format '{{.Name}} still exists'
d03-sh-pgdata still exists
$ ./accounts-db-run.sh wipe
d03-sh-pgdata
```

**How to read this output, step by step:**

- The first three lines are the settings used here (the stand-in image and `pg_isready` path, and the script's file path), shown once; on a machine with internet they are not needed.
- `./accounts-db-run.sh up` prints the ids of the network, the volume name, the database container, the one-line `init_db` result, and the API container. Five steps, one command.
- `GET /docs` answers 200 and `GET /accounts` answers 200 with `[]`: the API reaches the database, and the database has no accounts yet (this is a new database).
- `docker ps` shows the two containers: the API with its published port, the database with none.
- `down` removes both containers and the network; `docker volume ls` shows the volume is **still there**; `wipe` removes it.

**6. A useful trap: `/docs` answers while the database is unreachable.** This comes from the next section's failing container, and is worth stating here: the page `/docs` does not touch the database, so a health check that calls `/docs` (the one in the `accounts-api:1.0` image, [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)) reports **healthy** for an API that cannot reach its database. For a real service, the readiness check of the orchestrator should exercise the dependency ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).

### Connecting back

The simple version said: same network, database called by name, only the API published. The run shows each piece: `DATABASE_URL` carries the name `d03-db`, `init_db.py` and the API both found the database by it, `docker ps` shows the API's arrow and the database's bare `5432/tcp`, and `psql` read back what `curl` had written. The shop example said the safe is never put on the pavement: the database has no `-p`. The `localhost` failure is the counter staff looking for the safe inside the counter itself.

---

## 6. Keeping networks apart, and a container on two networks

### Simple version

Two Docker networks are two separate buildings: containers in one building cannot see, or call, containers in the other. That is a feature: it lets you keep a database where only the API can reach it. If a container must serve both buildings, give it a door in each: **connect it to two networks**.

### Real-life example

An office with a public reception area and a locked back office. Visitors in reception cannot walk into the back office. The receptionist has a key to both rooms and passes messages between them. The receptionist is the container on two networks.

### Real-world use case

A typical production layout has a **front** network (the reverse proxy or API, reachable from outside) and a **back** network (the database, never reachable from outside). The API container sits on both: the proxy reaches it on the front, and it reaches the database on the back. If someone breaks into the proxy container, the database is still on a network the proxy is not on. Compose ([doc 04 section 2](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml)) expresses this with several `networks:` entries; Kubernetes has no walls by default, and adds them with network policies ([doc 10 section 7](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)).

### Technical deep dive — proven for real

**1. Two networks are walled off from each other.** A second API container was started on a second network, `d03-net-b`, with the same `DATABASE_URL` pointing at the database that lives on `d03-net`. The same file also shows what a throwaway container on `d03-net-b` sees, the firewall rules that keep the networks apart, and the repair:

```
$ docker network create d03-net-b
6b959bc9b39e5b8a406f69cc852bc7269a164532c2c1c0daf058b3ea09817b36
$ docker run -d --name d03-api2 --network d03-net-b -p 127.0.0.1:20321:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts accounts-api:1.0
25aef1748bd1f38eedd050e8ee93f8b4b1f26d4b61dd664f6ca7f9afdebe06a0
$ curl -s -o /dev/null -w 'GET /docs -> %{http_code}\n' http://127.0.0.1:20321/docs
GET /docs -> 200
$ curl -s -w '\nGET /accounts -> %{http_code}\n' http://127.0.0.1:20321/accounts
Internal Server Error
GET /accounts -> 500
$ docker logs d03-api2 2>&1 | grep -E 'gaierror|Name or service' | tail -2
socket.gaierror: [Errno -2] Name or service not known
# the database address on d03-net is 172.20.0.2; a throwaway tools container on d03-net-b tries to reach it
$ docker run --rm --network d03-net-b d03-tools:1 python3 lookup.py d03-db
d03-db -> FAILED ([Errno -2] Name or service not known)
$ docker run --rm --network d03-net-b d03-tools:1 python3 probe.py 172.20.0.2 5432
connect to 172.20.0.2:5432 -> FAILED (timed out)
$ iptables -S DOCKER | grep -- '-o br-5050c1989885'
-A DOCKER -d 172.20.0.3/32 ! -i br-5050c1989885 -o br-5050c1989885 -p tcp -m tcp --dport 8000 -j ACCEPT
-A DOCKER ! -i br-5050c1989885 -o br-5050c1989885 -j DROP
$ iptables -t nat -S POSTROUTING | grep -- 'br-5050c1989885'
-A POSTROUTING -s 172.20.0.0/16 ! -o br-5050c1989885 -j MASQUERADE
$ docker network connect d03-net d03-api2
$ docker inspect d03-api2 --format '{{range $name, $net := .NetworkSettings.Networks}}{{$name}}={{$net.IPAddress}} {{end}}'
d03-net=172.20.0.4 d03-net-b=172.21.0.2 
$ curl -s -w '\nGET /accounts -> %{http_code}\n' http://127.0.0.1:20321/accounts
[{"id":1,"holder":"Asha","balance":120.5},{"id":2,"holder":"Ravi","balance":80.0}]
GET /accounts -> 200
```

**How to read this output, step by step:**

- The container `d03-api2` starts normally, and `GET /docs` answers 200: the program is up. But `GET /accounts` answers `500 Internal Server Error`, and its log's last line is `socket.gaierror: [Errno -2] Name or service not known`. `gaierror` is Python's name for "the resolver gave no answer" (it is the same failure as the `d03-b2` lookup of [section 4](#4-user-defined-networks-and-finding-containers-by-name)). The cause is not the password, not the database, not the code: the API is on a network where the database's name does not exist. This is the same cause of failure the whole of [section 5](#5-the-accounts-api-reaches-its-database-by-name)'s point 6 warns about.
- The next lines use a throwaway tools container on `d03-net-b`: it cannot resolve `d03-db` either, and a TCP connection straight to the database's address, `172.20.0.2:5432`, ends in `FAILED (timed out)`. The two cases fail in different **ways**: the name fails at once with "not known", the address fails after three seconds (the timeout set in `probe.py`) with no answer. A refused connection would say so at once; silence means packets are being dropped on the way.
- `iptables -S DOCKER` shows the rules that do it, for the bridge of `d03-net` (`br-5050c1989885`): the line `-A DOCKER ! -i br-5050c1989885 -o br-5050c1989885 -j DROP` means "traffic **arriving from any other interface** and going out through this bridge is dropped". The line above it is the exception made by the published port: `-d 172.20.0.3/32 ... --dport 8000 -j ACCEPT` lets traffic from outside reach `d03-api` (which is at 172.20.0.3) on port 8000. Publishing a port is a **hole punched in the wall** on purpose; the database has no such hole. The `POSTROUTING` line is the MASQUERADE rule of part 1, for this network's subnet.
- `docker network connect d03-net d03-api2` adds a second network to the running container, with no restart. `docker inspect` prints both: `d03-net=172.20.0.4` and `d03-net-b=172.21.0.2`: **one container, two addresses**, one per network. The very next `GET /accounts` answers 200 with the two accounts of [section 5](#5-the-accounts-api-reaches-its-database-by-name): the API's code did not change, and the container was not restarted; the new network gave it a name it could resolve, and the program, which looks the name up again whenever it opens a new connection, found the database.

**2. A network with no way out.** `--internal` makes a user-defined network that has no route to anywhere else:

```
$ docker network create --internal d03-net-int
d5b91d878ea0cbcb085b02084e83e37d5e3442bebd2aa8df3d6c803dc45a75ac
$ docker run --rm --network d03-net-int d03-tools:1 python3 -c "print(open('/proc/net/route').read())"
Iface	Destination	Gateway 	Flags	RefCnt	Use	Metric	Mask		MTU	Window	IRTT                                                       
eth0	000012AC	00000000	0001	0	0	0	0000FFFF	0	0	0                                                                               

$ docker run --rm --network d03-net d03-tools:1 python3 -c "print(open('/proc/net/route').read())"
Iface	Destination	Gateway 	Flags	RefCnt	Use	Metric	Mask		MTU	Window	IRTT                                                       
eth0	00000000	010014AC	0003	0	0	0	00000000	0	0	0                                                                               
eth0	000014AC	00000000	0001	0	0	0	0000FFFF	0	0	0                                                                               

$ docker run --rm --network d03-net-int d03-tools:1 python3 probe.py 172.17.0.1 8080
connect to 172.17.0.1:8080 -> FAILED ([Errno 101] Network is unreachable)
```

**How to read this output, step by step:**

- The first container is on an `--internal` network. Its route table has **one** line (172.18.0.0/16, hexadecimal `000012AC`, on `eth0`) and no default route. Compare the second container, on a normal user-defined network: it has two lines, and the first is the default route through the gateway `010014AC` (172.20.0.1).
- A connection from the internal container to the default bridge's gateway fails with `Network is unreachable`: no route, so no packet is sent. Containers on an internal network can still talk to each other by name; they cannot call out. (That a published port cannot be used from such a network was not tested here.) This is the right shape for a database that must never reach the internet.

**3. Patterns, and what was not run.** What the runs prove can be combined into the usual layouts, and the layouts themselves were not run as one deployment here: (a) **front and back networks**: the API on both, the database on the back only, a proxy on the front only (every piece was shown: two networks do not see each other, and one container can be on two); (b) **one network per project**, which is what Compose does for you ([doc 04 section 2](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml)); (c) **no network at all** for jobs that need none (`--network none`, part 1). Containers on the **same** network are not walled off from each other (`enable_icc` was `true` in part 1, and the `probe.py` calls above connected on every port), so a network is a boundary between groups, not between members of a group; the stricter controls of doc 05 ([doc 05 section 2](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) and the Kubernetes network policies of doc 10 ([doc 10 section 7](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)) are for that.

### Connecting back

The simple version said two networks are two buildings and a container with two doors serves both. The firewall rule `! -i br-X -o br-X -j DROP` is the wall; the `ACCEPT` line for port 8000 is the one door, made by publishing; `docker network connect` gave `d03-api2` its second door, and the next request went through. The internal network is a building with no exit at all, which the route table (one line, no default) showed.
