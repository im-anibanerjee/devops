# 03 — Docker networking and volumes, part 1 of 5: how a container gets a network, and what -p really does

This is doc 03 of the devops series. Doc 01 ([doc 01](01%20docker%20fundamentals_1.md)) explained what a container is: a normal process with a limited view (namespaces) and a limited budget (cgroups). Doc 02 ([doc 02](02%20dockerfiles%20and%20images_1.md)) explained how to build the image a container starts from. This doc answers the two questions that come next in real life: **how does a container talk to anything?** (networking, parts 1 and 2) and **where does its data live, and what happens to the data when the container is replaced?** (volumes, parts 3 and 4). It is the doc where the Accounts API from [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) meets its PostgreSQL database for the first time, and where a real database loses all its rows, and then keeps them.

Everything in this doc was run for real on the shared Docker engine (version 29.10.2), and every output is pasted as it was printed. Two stand-ins are used, both from doc 02: `pybase:2` (Python from this machine's own files, used where a real project writes `python:3.13-slim`) and `pgbase:1` (PostgreSQL 16.16 from this machine's files on top of `pybase:2`, used where a real project writes `postgres:16`). The Accounts API image is the real `accounts-api:1.0` built in doc 02. This machine has no `ip` command, so the network facts are read from `/sys`, from `/proc`, from `iptables` and from a small tools image built for this doc; [section 12](03%20docker%20networking%20and%20volumes_5.md#12-how-the-output-in-this-doc-was-actually-captured) lists everything that was a stand-in, and says what was not run.

This is part 1 of 5. It covers what doc 03 adds ([section 1](#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03)), how a container gets a network of its own and an address ([section 2](#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)), and what `-p` really does ([section 3](#3-publishing-ports-what--p-really-does)). Part 2 covers finding containers by name, the Accounts API reaching its database, and keeping networks apart. Part 3 covers volumes, bind mounts and `tmpfs`. Part 4 covers the data-loss demonstration and backups. Part 5 covers who owns the data (users and permissions), how the output was captured, and the questions. Doc 04 ([doc 04](04%20docker%20compose_1.md)) then writes the same Accounts API plus database as one Compose file, doc 05 ([doc 05](05%20docker%20security%20and%20production_1.md)) locks the containers down, and doc 14 ([doc 14](14%20services%20and%20ingress_1.md)) shows the Kubernetes version of every idea in this doc.

**Common questions about this doc, and where each one is answered:**

- What does doc 03 add, and what does the devops folder look like now? → [section 1](#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03)
- How does a container get an IP address? What is `docker0`, a veth pair, a bridge? → [section 2](#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)
- What are the `bridge`, `host` and `none` networks, and what does `docker network inspect` show? → [section 2](#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)
- What does `-p 8000:8000` really do? Is a "published" port the same as an `EXPOSE`d port? → [section 3](#3-publishing-ports-what--p-really-does)
- Why can I not reach my container on `localhost` even though I used `-p`? → [section 3](#3-publishing-ports-what--p-really-does)
- Why does my app work inside the container but not through the published port? → [section 3](#3-publishing-ports-what--p-really-does)
- How do two containers find each other by name, and why does it not work on the default network? → [section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)
- How does the Accounts API reach PostgreSQL, and what exactly goes wrong when they are on different networks? → [section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name)
- How do I keep two groups of containers apart, and put one container on two networks? → [section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks)
- What is the difference between a volume, a bind mount and `tmpfs`? → [section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)
- Do I lose my database when I remove the container? → [section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)
- How do I back up a volume? → [section 9](03%20docker%20networking%20and%20volumes_4.md#9-backing-up-and-restoring-a-volume-with-a-throwaway-container)
- Why do I get "permission denied" on a mounted folder, and who is uid 999? → [section 10](03%20docker%20networking%20and%20volumes_5.md#10-who-owns-the-data-users-permissions-and-volumes)
- What are the interview questions and practice questions for this doc? → [section 13](03%20docker%20networking%20and%20volumes_5.md#13-interview-questions-and-practice-questions)

---

## 1. What doc 03 adds, and where it lives: the folder after doc 03

### Simple version

Doc 03 adds **five doc files** (this one is split in five parts), **seven diagrams**, **one practice file** with eight solved questions, and a new folder, `docker/networking/`, with a small tools image used by the demos and a shell script that runs the Accounts API and its database with plain `docker` commands (the long way, which doc 04 then replaces with one Compose file).

### Real-life example

A road map of a town gets its first roads and its first warehouse. Docs 01 and 02 drew the buildings (containers and images). Doc 03 draws the **roads between buildings** (networks) and the **warehouses where goods are kept even when a shop closes** (volumes).

### Real-world use case

In a real project, the commands that start the app and its database live in the repository, so a new teammate can start everything with one command. This doc's `accounts-db-run.sh` is that file written by hand, and is the thing to compare against the Compose file of doc 04 to see why Compose exists.

### Technical deep dive — proven for real

**1. The folder after doc 03.** New files are marked NEW; nothing from docs 01 and 02 changed.

```
devops/
  docs/
    devops roadmap.md                             (unchanged)
    01 docker fundamentals_1..3.md                (unchanged)
    02 dockerfiles and images_1..4.md             (unchanged)
    03 docker networking and volumes_1.md         NEW  this part
    03 docker networking and volumes_2.md         NEW
    03 docker networking and volumes_3.md         NEW
    03 docker networking and volumes_4.md         NEW
    03 docker networking and volumes_5.md         NEW
  diagrams/
    doc01_*.png, doc02_*.png                      (unchanged)
    doc03_bridge_veth.png                         NEW
    doc03_publish_path.png                        NEW
    doc03_dns_names.png                           NEW
    doc03_accounts_db_network.png                 NEW
    doc03_three_mounts.png                        NEW
    doc03_data_loss.png                           NEW
    doc03_uid_numbers.png                         NEW
  practice/
    01 docker fundamentals.sh                     (unchanged)
    02 dockerfiles and images.sh                  (unchanged)
    03 docker networking and volumes.sh           NEW  eight solved questions
  docker/
    accounts-api/                                 (unchanged, from doc 02)
    networking/
      accounts-db-run.sh                          NEW  the Accounts API + database with docker commands only
      tools/
        Dockerfile                                NEW  the tools image used by the demos
        ifaddr.py                                 NEW  lists the network interfaces a process can see
        lookup.py                                 NEW  asks the resolver for names
        probe.py                                  NEW  tries one TCP connection
        hello.py                                  NEW  a tiny web server that says who it is and who calls
```

Docs 04 and 05 add their own folders next to `networking/` ([doc 04 section 1](04%20docker%20compose_1.md#1-what-doc-04-adds-and-where-it-lives-the-folder-after-doc-04) and [doc 05 section 1](05%20docker%20security%20and%20production_1.md#1-what-doc-05-adds-and-where-it-lives-the-folder-after-doc-05)); they are written at the same time as this doc, and are not part of this tree.

**2. Why a tools image at all.** The stand-in base image `pybase:2` has `sh`, `ls`, `cat`, `grep`, `mount` and Python, and nothing else: no `ip`, no `ping`, no `curl`, no `nslookup`. Instead of guessing at what is inside every container, the four small Python files above do the jobs those programs would do, in a form that is easy to read: `ifaddr.py` prints interfaces, `lookup.py` resolves names, `probe.py` tries a connection, `hello.py` answers HTTP. The image is called `d03-tools:1` here because of the shared-engine naming rule; on your own machine call it anything. It is `FROM pybase:2` in the file, and the real line would be `FROM python:3.13-slim`.

```
1  # small tools for the networking demos, base is the stand-in for python:3.13-slim
2  FROM pybase:2
3  WORKDIR /tools
4  COPY ifaddr.py lookup.py probe.py hello.py ./
5  EXPOSE 8080
6  CMD ["python3", "hello.py"]
```

**What each line does:**

- Line 1 is a comment saying what the file is for (comments in code files of this series are lowercase, one short point per line).
- Line 2, `FROM pybase:2`: the stand-in base. In a real project: `FROM python:3.13-slim`.
- Line 3, `WORKDIR /tools`: the folder where the four files go, and the folder every `docker exec ... python3 ifaddr.py` in this doc runs from.
- Line 4, `COPY ...`: copies the four scripts in. They change rarely, so one `COPY` is enough ([doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes) explains why order matters when files change often).
- Line 5, `EXPOSE 8080`: documents that `hello.py` listens on 8080. It publishes nothing; [section 3](#3-publishing-ports-what--p-really-does) proves that.
- Line 6, `CMD ["python3", "hello.py"]`: the default program is the tiny web server, in exec form ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)).

**3. What the practice file and the script add.** `practice/03 docker networking and volumes.sh` has eight solved questions on networks, ports and volumes, each with real output ([section 13](03%20docker%20networking%20and%20volumes_5.md#13-interview-questions-and-practice-questions)). `docker/networking/accounts-db-run.sh` is shown and run in [section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name).

### Connecting back

The simple version said doc 03 adds docs, diagrams, a practice file and a `networking/` folder. The tree lists each, and point 2 says why four Python files stand in for the usual network tools, so that you can tell the stand-in apart from the real thing.

---

## 2. How a container gets a network: the bridge, host and none networks

### Simple version

A container is a process, and a process normally shares the computer's network. Docker gives each container **its own private network**: its own network card (called `eth0`), its own address, its own list of routes. It is like giving every tenant in a building a private phone line instead of one shared phone. The phone lines all run to a **switchboard in the basement** (a virtual switch called `docker0`, or a bridge), and the switchboard connects them to each other and, through the building's main line, to the outside world.

Docker also offers two other arrangements: **host** (the tenant uses the building's own phone, no private line) and **none** (no phone at all).

### Real-life example

A hotel. Each room has its own phone number (the container's address), but a room can only call another room or the outside through the front desk (the bridge). A guest in "host" mode is not in a room at all: they stand at the front desk and use its phone. A guest in "none" mode has a room with the phone unplugged.

### Real-world use case

By default every `docker run` puts the container on the default bridge, and it just works: the container can call out to the internet, and other containers on the same machine can be reached by address. Knowing what the bridge is explains the problems that follow: why a port must be published to be reached from outside, why containers on two different networks cannot see each other, and why a container's address changes. `host` mode is used when a program needs the machine's real network (a network monitoring tool, or an app that must be reachable on many ports without publishing each), and `none` is used for jobs that must have no network at all (a batch job working on local files).

### Technical deep dive — proven for real

![A container gets an address from the docker0 bridge through a veth pair](../diagrams/doc03_bridge_veth.png)

**How to read this diagram:** the big dashed box is the host: one Linux kernel with its own network and its own interfaces. In the middle, in amber, is `docker0`, a **bridge**: a virtual switch inside the kernel that passes frames between everything plugged into it. At the top are two containers, in green. Each has its own `eth0` with an address from the bridge's range (172.17.0.0/16). The thick green line from each container to the bridge is a **veth pair**: a virtual network cable with two ends, one end inside the container (where it is called `eth0`) and the other end on the host (where it has a name like `vethdd67308`) plugged into the bridge. At the bottom left is the host's real interface `eth0`, the way out: the blue arrow shows traffic leaving through it, and the label says the **NAT** step (MASQUERADE) rewrites the source address on the way out, so replies come back to the host. At the bottom right are the two other choices of `--network`: `host` (no private network, the container shares the host's) and `none` (loopback only).

**1. A container has a network namespace of its own.** Doc 01 explained that a namespace limits what a process can see. The network namespace limits which network interfaces, addresses, routes and ports it can see. The proof is a comparison of two identifiers: the host shell's network namespace against the one of a container's main process (its identifier is the number in brackets, and `readlink` prints it).

**2. The three networks every engine starts with.** `docker network ls` lists them, and `docker network inspect bridge` shows the settings of the default one:

```
$ docker network ls --filter driver=bridge --filter driver=host --filter driver=null --format 'table {{.Name}}\t{{.Driver}}\t{{.Scope}}' | grep -E '^(NAME|bridge|host|none) '
NAME                   DRIVER    SCOPE
bridge                 bridge    local
host                   host      local
none                   null      local
$ docker network inspect bridge --format 'subnet={{(index .IPAM.Config 0).Subnet}} gateway={{(index .IPAM.Config 0).Gateway}}'
subnet=172.17.0.0/16 gateway=172.17.0.1
$ docker network inspect bridge --format '{{json .Options}}' | jq .
{
  "com.docker.network.bridge.default_bridge": "true",
  "com.docker.network.bridge.enable_icc": "true",
  "com.docker.network.bridge.enable_ip_masquerade": "true",
  "com.docker.network.bridge.host_binding_ipv4": "0.0.0.0",
  "com.docker.network.bridge.name": "docker0",
  "com.docker.network.driver.mtu": "1500"
}
```

**How to read this output, step by step:**

- The first command lists networks, filtered to the three default ones. `bridge` (driver `bridge`) is the default: a container started without `--network` is plugged into it. `host` (driver `host`) is the host's own network. `none` (driver `null`) has no network. The scope `local` means the network exists on this one machine only; a cluster would use `swarm` or an overlay network, which this doc does not cover.
- The second command prints the address plan of the default bridge: the **subnet** `172.17.0.0/16` (the range of addresses containers get: 172.17.0.1 to 172.17.255.254) and the **gateway** `172.17.0.1`, which is the address of the bridge itself on the host side. The container uses the gateway as its way out.
- The third command prints the options of the default bridge as JSON. `com.docker.network.bridge.name` is `docker0`: the name of the bridge interface on the host. `enable_icc` is `true`: **inter-container communication**, meaning containers on this bridge may talk to each other. `enable_ip_masquerade` is `true`: the NAT step on the way out (shown in [section 3](#3-publishing-ports-what--p-really-does)). `host_binding_ipv4` is `0.0.0.0`: when you publish a port without naming an address, it is bound to every address of the host. `default_bridge` is `true`: this is the **default bridge**, which behaves differently from the bridges you create yourself ([section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)). `mtu` 1500 is the largest packet size.

**3. The veth pair, found from both sides.** A container was started on the default bridge, and the same facts were then read from inside the container and from the host. The tools of the stand-in image are used because there is no `ip` command: `ifaddr.py` lists the interfaces and their addresses, and the file `/sys/class/net/<name>/` tells the rest.

```
$ docker run -d --name d03-a d03-tools:1
f32971ec7218fefef26501658889ccea204d74d7661886eea712f82f309784ad
$ docker exec d03-a python3 ifaddr.py
index=1 name=lo ip=127.0.0.1 mac=00:00:00:00:00:00 peer_index=1
index=2 name=eth0 ip=172.17.0.3 mac=9a:0e:67:b8:4a:57 peer_index=86
$ docker exec d03-a python3 -c "print(open('/proc/net/route').read())"
Iface	Destination	Gateway 	Flags	RefCnt	Use	Metric	Mask		MTU	Window	IRTT                                                       
eth0	00000000	010011AC	0003	0	0	0	00000000	0	0	0                                                                               
eth0	000011AC	00000000	0001	0	0	0	0000FFFF	0	0	0                                                                               

# on the host now, the container's main process has pid 31548
$ cat /sys/class/net/docker0/address; cat /sys/class/net/docker0/operstate
ee:08:7a:35:23:df
up
$ for d in /sys/class/net/*; do [ "$(cat $d/ifindex)" = "86" ] && echo "host interface with index 86 is: $(basename $d)"; done
host interface with index 86 is: vethdd67308
$ readlink /sys/class/net/vethdd67308/master; cat /sys/class/net/vethdd67308/ifindex; cat /sys/class/net/vethdd67308/iflink
../docker0
86
2
$ ls /sys/class/net/docker0/brif | grep -x vethdd67308
vethdd67308
$ cat /sys/class/net/vethdd67308/address
be:5e:7f:54:8a:e2
# same program, run from the host inside the container's network namespace
$ nsenter -t 31548 -n python3 ifaddr.py | cut -d" " -f1-4
index=1 name=lo ip=127.0.0.1 mac=00:00:00:00:00:00
index=2 name=eth0 ip=172.17.0.3 mac=9a:0e:67:b8:4a:57
$ readlink /proc/31548/ns/net /proc/self/ns/net
net:[4026532321]
net:[4026531833]
$ docker inspect d03-a --format '{{json .NetworkSettings.Networks}}' | jq .
{
  "bridge": {
    "IPAMConfig": null,
    "Links": null,
    "Aliases": null,
    "DriverOpts": null,
    "GwPriority": 0,
    "NetworkID": "b7823fe64f415dffe25f9431cd5966f09fd2018fbae9156eff04049067e2030f",
    "EndpointID": "2f1ce9d01db0aacacb3c97af62cf32457446f3c7131b59cc8eb688763448e7df",
    "Gateway": "172.17.0.1",
    "IPAddress": "172.17.0.3",
    "MacAddress": "9a:0e:67:b8:4a:57",
    "IPPrefixLen": 16,
    "IPv6Gateway": "",
    "GlobalIPv6Address": "",
    "GlobalIPv6PrefixLen": 0,
    "DNSNames": null
  }
}
$ docker exec d03-a hostname; docker exec d03-a cat /etc/hosts
f32971ec7218
127.0.0.1	localhost
172.17.0.3	f32971ec7218
```

**How to read this output, step by step:**

- `docker exec d03-a python3 ifaddr.py` runs the interface lister inside the container. There are two interfaces: `lo` (loopback, `127.0.0.1`, only for talking to oneself) and `eth0` with the address `172.17.0.3`, a made-up MAC address (the hardware address), and `peer_index=86`. That last number is the key: for a veth, `iflink` is the **index of the other end of the cable**, as numbered in the host's list of interfaces.
- The route table (`/proc/net/route`) has two lines. The addresses are printed as hexadecimal numbers in reverse byte order: read each pair of digits from the right. `000011AC` is `AC 11 00 00`, that is 172.17.0.0, with the mask `0000FFFF` (a /16): "addresses in 172.17.0.0/16 are reachable directly on `eth0`". The first line has destination `00000000` (anything else) with gateway `010011AC`, which is `AC 11 00 01`: 172.17.0.1, the bridge. That one line is how a container reaches the internet: send it to the gateway.
- On the host, `docker0` has its own MAC address and state `up`. (When the preparation of this doc began, with no container plugged in, the same file printed `down`; that was read once by hand and is not part of the captured output.)
- The loop prints "host interface with index 86 is: vethdd67308": the host interface whose index is the container's `peer_index` is the other end of the cable. Its `master` link points to `../docker0`: it is plugged into the bridge. Its own `iflink` is `2`, the index of `eth0` inside the container: the two ends point at each other. And it appears in the list of the bridge's ports, `brif`.
- `nsenter -t 31548 -n` runs a program from the host inside the **network namespace** of process 31548 (the container's main process) and nothing else: it prints the same `eth0` and the same address. The two `readlink` lines print two different namespace identifiers, the container's and the host shell's: two separate network worlds on one kernel. (Only the interface name, the address and the MAC are shown in that run; the fourth column of `ifaddr.py` reads `/sys`, which belongs to the host in that run, so it is not shown.)
- `docker inspect` shows what Docker recorded: one network, `bridge`; the `Gateway`, `IPAddress` and `MacAddress` match what the container itself reported; `NetworkID` is the id of the default bridge. `Aliases` and `DNSNames` are `null`: a container on the default bridge has **no network-wide name** ([section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) explains the consequence).
- `/etc/hosts` inside the container has two lines: `localhost` and the container's own id as its host name, with its own address. Nothing else is known by name.

**4. The `host` and `none` networks.**

```
$ docker run --rm --network none d03-tools:1 python3 ifaddr.py
index=1 name=lo ip=127.0.0.1 mac=00:00:00:00:00:00 peer_index=1
$ docker run --rm --network none d03-tools:1 python3 probe.py 172.17.0.1 22
connect to 172.17.0.1:22 -> FAILED ([Errno 101] Network is unreachable)
$ docker run --rm --network host d03-tools:1 python3 ifaddr.py | grep -E 'name=(lo|eth0|docker0) '
index=1 name=lo ip=127.0.0.1 mac=00:00:00:00:00:00 peer_index=1
index=4 name=eth0 ip=192.0.2.2 mac=02:fc:00:00:00:01 peer_index=4
index=5 name=docker0 ip=172.17.0.1 mac=ee:08:7a:35:23:df peer_index=5
$ python3 ifaddr.py | grep -E 'name=(lo|eth0|docker0) '
index=1 name=lo ip=127.0.0.1 mac=00:00:00:00:00:00 peer_index=1
index=4 name=eth0 ip=192.0.2.2 mac=02:fc:00:00:00:01 peer_index=4
index=5 name=docker0 ip=172.17.0.1 mac=ee:08:7a:35:23:df peer_index=5
```

**How to read this output, step by step:**

- With `--network none` the container has **only** `lo`. There is no `eth0` and no route; trying to connect to the bridge's address fails at once with `Network is unreachable` (errno 101): the kernel has nowhere to send the packet, so it does not even try.
- With `--network host` the container shows the **host's** interfaces: `eth0` with the host's address `192.0.2.2`, `docker0` with `172.17.0.1`, and the host's loopback. The second command, run directly on the host, prints the same lines (the output is filtered to three names; this shared engine has many more bridges and virtual cables from other users). No new namespace was made: the container simply uses the host's. Whatever port a program in it listens on is a port on the host, with no `-p` at all, and also no isolation: two such containers cannot both listen on the same port.

**5. What this does not show, said plainly.** Everything above is Linux. On Docker Desktop (macOS and Windows) the engine runs inside a small virtual machine, so `docker0` lives inside that machine, and `--network host` means that machine's network, not your laptop's; the host-side commands in this doc (`nsenter`, `/sys/class/net`, `iptables`) would show the VM, if you could reach it. Those platforms were not available here, and nothing in this doc was run on them.

### Connecting back

The simple version said each container gets a private phone line to a switchboard. The line is the veth pair, with one end named `eth0` inside the container and `vethdd67308` on the host. The switchboard is `docker0`. The private number is the address from the subnet. "Host" and "none" are the two other arrangements, shown by their interface lists.

---

## 3. Publishing ports: what -p really does

### Simple version

Containers on the bridge have private addresses that only the machine itself can use. To let someone **outside** reach a program in a container, you **publish a port**: you tell Docker "when a request arrives on port 20301 of the machine, hand it to port 8080 of this container". That is what `-p 20301:8080` means: `host port : container port`. A port that is only written down (`EXPOSE`) is a note on the box, not a door in the wall.

### Real-life example

A flat in a building with a front-desk phone (the host). The flat has an internal extension (the container's port) that outsiders cannot dial. Publishing a port is telling the front desk: "calls to the desk's line number 20301 go to flat 4, extension 8080". `EXPOSE` is writing "this flat answers on extension 8080" on the flat's door: useful to know, but the desk does not forward anything because of it. Naming an address (`127.0.0.1:20301`) means "only forward calls coming from inside the building".

### Real-world use case

Every web service in a container is published: the Accounts API runs as `-p 8000:8000` (or `-p 127.0.0.1:20320:8000` in this doc, to stay within a range of ports assigned to it), so a browser or `curl` can call it. A database container usually is **not** published at all: only the API, which is on the same network, needs it ([section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name)). Binding a published port to `127.0.0.1` (as this doc does) makes it reachable from the same machine only, which is the safe default for development; `-p 8000:8000` (no address) makes it reachable from every network the machine is on, which is what a public server wants, and what a laptop on a coffee-shop network does not.

### Technical deep dive — proven for real

![What happens to one request sent to a published port](../diagrams/doc03_publish_path.png)

**How to read this diagram:** the top row follows one request. Step 1: `curl` on the host calls `127.0.0.1:20301`. The host side of a published port (amber) has two parts: a **DNAT rule** in the kernel's firewall tables and a small **docker-proxy** process that listens on the port; both are proven below. Step 2: the request is forwarded to the container's private address, `172.17.0.4:8080`, where the Python program (green) listens. The answer returns the same way; the italic line says the program sees the caller as `172.17.0.1` (the bridge's address), not as `127.0.0.1`. The three red and amber boxes at the bottom are three cases that surprise beginners, each proven below: the same port called through the host's other address is refused; `-p 20302:8080` without an address answers on every host address; and a program that listens only on `127.0.0.1` **inside** its container cannot be reached through `-p` at all.

**1. `EXPOSE` opens nothing.** The tools image says `EXPOSE 8080`. A container is started from it without `-p`, and two calls are made, one through the host's loopback, one to the container's private address:

```
$ docker image inspect d03-tools:1 --format 'exposed ports in the image: {{json .Config.ExposedPorts}}'
exposed ports in the image: {"8080/tcp":{}}
$ docker run -d --name d03-w3 d03-tools:1
4a0fab1e423400f2b70172437e50b866caf8af9e2d6adcac8783e8433a26ab58
$ docker ps --filter name=^d03-w3 --format 'table {{.Names}}\t{{.Ports}}'
NAMES     PORTS
d03-w3    8080/tcp
$ curl -s --max-time 3 http://127.0.0.1:8080/; echo "curl to 127.0.0.1:8080 -> exit code $?"
curl to 127.0.0.1:8080 -> exit code 7
$ curl -s --max-time 3 http://172.17.0.3:8080/; echo "curl to the container address 172.17.0.3:8080 -> exit code $?"
hello from 4a0fab1e4234, you are 172.17.0.1
curl to the container address 172.17.0.3:8080 -> exit code 0
```

**How to read this output, step by step:**

- The image records `8080/tcp` as an exposed port. That is only metadata, stored in the image ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)).
- `docker ps` shows `8080/tcp` in the PORTS column with **no arrow and no host port**: nothing is published.
- `curl` to `127.0.0.1:8080` on the host fails with exit code 7, which means "could not connect". Nobody on the host listens on port 8080.
- `curl` to the container's own address `172.17.0.3:8080` **works**, and the program answers `hello from <container id>, you are 172.17.0.1`. This is an interesting surprise, and honest to report: on this Linux machine the host can reach a container's private address directly, because the host is on the bridge (`docker0` has the address 172.17.0.1). That is why "it works from the host" proves nothing about publishing. It does not work from another machine, and it does not work this way on Docker Desktop, where the engine is in a VM (not run here).

**2. Two ways of publishing, and what each really binds.** Two containers of the same image were started: `-p 127.0.0.1:20301:8080` (an address, a host port, a container port) and `-p 20302:8080` (no address, so the default `0.0.0.0` from the bridge options of [section 2](#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)). Each was called through the host's loopback and through the host's other address, `192.0.2.2`:

```
$ docker run -d --name d03-w1 -p 127.0.0.1:20301:8080 d03-tools:1
f319275efea88449bf9b5b71365735ad9ce3aad918493523114c4eac261e3546
$ docker run -d --name d03-w2 -p 20302:8080 d03-tools:1
0ec3055b458a2d025262c9daf5fc29fb7dfdcc47245a18092e3b1234721e631d
$ docker ps --filter name=^d03-w --format 'table {{.Names}}\t{{.Ports}}'
NAMES     PORTS
d03-w2    0.0.0.0:20302->8080/tcp
d03-w1    127.0.0.1:20301->8080/tcp
d03-w3    8080/tcp
$ docker port d03-w1; docker port d03-w2
8080/tcp -> 127.0.0.1:20301
8080/tcp -> 0.0.0.0:20302
# the host has two addresses that matter here: 127.0.0.1 and 192.0.2.2 (its eth0)
$ curl -s --max-time 3 http://127.0.0.1:20301/
hello from f319275efea8, you are 172.17.0.1
$ curl -s --max-time 3 http://127.0.0.1:20302/
hello from 0ec3055b458a, you are 172.17.0.1
$ curl -s --max-time 3 http://192.0.2.2:20301/; echo "exit code $?"
exit code 7
$ curl -s --max-time 3 http://192.0.2.2:20302/
hello from 0ec3055b458a, you are 192.0.2.2
```

**How to read this output, step by step:**

- `docker ps` now prints `127.0.0.1:20301->8080/tcp` for the first and `0.0.0.0:20302->8080/tcp` for the second. The arrow reads "host address and port, to container port". `docker port NAME` prints the same bindings in the other direction.
- The two loopback calls both answer with a `hello` line. The program says `you are 172.17.0.1`: the caller's address, as the program sees it, is the **bridge's**, not `127.0.0.1`.
- The call to `192.0.2.2:20301` (the host's other address, the first port) gives exit code 7: refused. The port was published on the loopback address only, so the host is not listening on its other address. This is the safe default for development, and the thing to remember when a "published" port seems unreachable from your phone.
- The call to `192.0.2.2:20302` (the second port, bound to all addresses) answers, and this time the program sees `you are 192.0.2.2`: the real caller address survived the trip. Two different results for the caller's address, `172.17.0.1` and `192.0.2.2`, are printed above and are not explained any further than the next point.

**3. What is behind the word "published".** Docker did two things for each published port, and both can be seen from the host:

```
$ iptables -t nat -S DOCKER | grep -E '2030[12]'
-A DOCKER -d 127.0.0.1/32 ! -i docker0 -p tcp -m tcp --dport 20301 -j DNAT --to-destination 172.17.0.2:8080
-A DOCKER ! -i docker0 -p tcp -m tcp --dport 20302 -j DNAT --to-destination 172.17.0.4:8080
$ ps -eo args | grep '[d]ocker-proxy' | grep -E '2030[12]' | cut -c1-140
/usr/bin/docker-proxy -proto tcp -host-ip 127.0.0.1 -host-port 20301 -container-ip 172.17.0.2 -container-port 8080 -use-listen-fd
/usr/bin/docker-proxy -proto tcp -host-ip 0.0.0.0 -host-port 20302 -container-ip 172.17.0.4 -container-port 8080 -use-listen-fd
$ iptables -t nat -S POSTROUTING | grep -E '172.17.0.0/16'
-A POSTROUTING -s 172.17.0.0/16 ! -o docker0 -j MASQUERADE
$ iptables -S DOCKER | grep -E 'dport 8080'
-A DOCKER -d 172.17.0.4/32 ! -i docker0 -o docker0 -p tcp -m tcp --dport 8080 -j ACCEPT
-A DOCKER -d 172.17.0.2/32 ! -i docker0 -o docker0 -p tcp -m tcp --dport 8080 -j ACCEPT
$ docker rm -f d03-w2
d03-w2
$ iptables -t nat -S DOCKER | grep -c 20302; ps -eo args | grep -c '[d]ocker-proxy.*20302'
0
0
```

**How to read this output, step by step:**

- The first command lists the **DNAT** rules Docker added to the `nat` table of the kernel's firewall (`iptables`). DNAT means destination NAT: change the destination address of a packet. The rule for `20301` says: for packets to `127.0.0.1` that did not come from the bridge (`! -i docker0`), TCP port 20301, replace the destination with `172.17.0.4:8080` (the container). The rule for `20302` is the same without the `-d` part, so any destination address on the host matches.
- The second command shows two **docker-proxy** processes, one per published port, each started with the host address and port to listen on and the container address and port to forward to. This is the "userland proxy" of Docker: an ordinary program doing the forwarding, next to the kernel rule. This run shows that both exist; it does not show which of the two carried each request above, so the difference in the caller address in point 2 is left unexplained.
- The third command shows the other half of NAT: **MASQUERADE** for everything leaving the bridge's subnet (`-s 172.17.0.0/16 ! -o docker0`). That rule rewrites the source address of packets that a container sends to the outside, which is how a container with a private address can use the internet. It is the blue arrow of the first diagram.
- The fourth command shows the filter rules that let the forwarded packets through to port 8080 of the two containers' addresses.
- After `docker rm -f d03-w2`, a count of the rules and a count of the proxy processes for port 20302 both print `0`: **the published port exists exactly as long as the container**.

**4. A port can be published only once.** Starting a second container on a host port already taken fails, and the container is left in the `Created` state. A range lets Docker pick a free port: this is what `-P` does with the whole range of high ports, which is why `-P` ports are random (`-P` was not used here, only to keep to the port range assigned to this doc; [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) ran it and printed the random port).

```
$ docker run -d --name d03-w4 -p 127.0.0.1:20301:8080 d03-tools:1
b71f9e5c73448dd44d3bd4b87d08a85ad7b72e47c647909c93012d878f1e2700
docker: Error response from daemon: failed to set up container networking: driver failed programming external connectivity on endpoint d03-w4 (867f6ce8d5afa93c503bce2216867142876ae8240e694dd36f29f6df54ddfbca): Bind for 127.0.0.1:20301 failed: port is already allocated

Run 'docker run --help' for more information
$ docker ps -a --filter name=^d03-w4 --format '{{.Names}} {{.Status}}'
d03-w4 Created
$ docker rm -f d03-w4
d03-w4
# a range lets docker pick a free port inside it, which is what -P does with the whole ephemeral range
$ docker run -d --name d03-w5 -p 127.0.0.1:20310-20319:8080 d03-tools:1
2a7619d1497b09c06ad3547a21b063a27b8145e6ab28c6fca74f66898be9a3fe
$ docker run -d --name d03-w6 -p 127.0.0.1:20310-20319:8080 d03-tools:1
1dad2b8ddf270c0cf4cf5428718700c0f2a1b8afbdf2f71f78d8c8e8d737561d
$ docker port d03-w5; docker port d03-w6
8080/tcp -> 127.0.0.1:20316
8080/tcp -> 127.0.0.1:20317
$ docker rm -f d03-w5 d03-w6
d03-w5
d03-w6
```

**How to read this output, step by step:**

- The first `docker run` prints a container id (it was created) and then the error from the daemon: `Bind for 127.0.0.1:20301 failed: port is already allocated`. The container did not start, because the port was taken by `d03-w1`.
- `docker ps -a` shows it as `Created`: it exists, but never ran. Remove it, or it stays as clutter.
- With the range `127.0.0.1:20310-20319:8080`, Docker takes the first free host port of the range for each container: the first got `20310`, the second `20311`. Use this form when you do not care which port, as long as it is one of yours.

**5. The classic trap: a program that listens on 127.0.0.1 inside the container.** Inside a container, `127.0.0.1` is the **container's own loopback**, a different thing from the host's. A program started with `HOST=127.0.0.1` listens only there. The published port forwards to the container's `eth0` address, where nobody listens:

```
$ docker run -d --name d03-w7 -e HOST=127.0.0.1 -p 127.0.0.1:20303:8080 d03-tools:1
fb987f4ef2484be5d1e8cc82bce04fe97139314f02e1db42157efd6f63689c43
$ docker port d03-w7
8080/tcp -> 127.0.0.1:20303
$ curl -s --max-time 3 http://127.0.0.1:20303/; echo "curl exit code $?"
curl exit code 56
$ docker exec d03-w7 python3 -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:8080/').read().decode().strip())"
hello from fb987f4ef248, you are 127.0.0.1
$ docker rm -f d03-w7 d03-w1 d03-w3
d03-w7
d03-w1
d03-w3
```

**How to read this output, step by step:**

- The port is published as usual (`docker port` prints it), but `curl` exits with 56: the connection was made and then dropped with no answer ("failure in receiving network data"), because the forwarded connection found nothing listening on the container's `eth0` address.
- A call made from **inside** the container to `127.0.0.1:8080` works, and the program reports `you are 127.0.0.1`. The program is running, it is just listening on the wrong address.
- This is why the Accounts API image passes `--host 0.0.0.0` to Uvicorn ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)): Uvicorn's own default is `127.0.0.1`, which would make `-p 8000:8000` useless. The rule for every server in a container: **listen on `0.0.0.0`**, and let `-p` decide who may reach it.

**6. Not run here, so only said in general terms.** (a) On a Linux server, Docker inserts its own firewall rules ahead of the ones some host firewall tools manage, so a published port can be reachable even when a rule such as "deny incoming" is set in such a tool; this is widely documented, and was not tested here. It is one more reason to bind to `127.0.0.1`, or not publish, and doc 05 ([doc 05 section 2](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) covers locking containers down. (b) UDP ports are published by adding `/udp`, for example `-p 5353:53/udp`; not run. (c) On Kubernetes the same idea of "making a program reachable" is a **Service**, with a name and a stable address, and is covered in doc 14 ([doc 14 section 3](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)).

### Connecting back

The simple version said a published port is a forwarding rule from the host to the container, and `EXPOSE` is only a note. Point 1 proved the note does nothing (`PORTS` shows no arrow); points 2 and 3 showed the forwarding rule (a DNAT rule plus a `docker-proxy` process) and that it disappears with the container; the address in the `-p` decides who may call (loopback only, or everyone), as the front-desk example said. Points 4 and 5 are the two mistakes that cost beginners the most time: a host port that is already taken, and a server that listens on the wrong address inside the container.
