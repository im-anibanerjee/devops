# 03 — Docker networking and volumes, part 5 of 5: who owns the data, how the output was captured, and the questions

Part 4 ([part 4](03%20docker%20networking%20and%20volumes_4.md)) kept a database alive across container replacements and backed it up. This last part is about the problem that appears the moment a mounted folder meets a program that does not run as root: **permission denied**. It shows who uid 999 is, how a container changed the owner of a folder on the host, and how the Accounts API, run as an ordinary user, silently failed to write its audit log until the volume's owner was fixed ([section 10](#10-who-owns-the-data-users-permissions-and-volumes)). Then come the honest list of what was real and what was not ([section 12](#12-how-the-output-in-this-doc-was-actually-captured)), the interview questions and the practice questions ([section 13](#13-interview-questions-and-practice-questions)).

Everything was run for real on the shared engine with the stand-ins `pybase:2` and `pgbase:1` of doc 02 and the real `accounts-api:1.0`. Doc 05 ([doc 05](05%20docker%20security%20and%20production_1.md)) owns the proper non-root image; this part shows the problem the image has to solve.

**Common questions about this part, and where each one is answered:**

- Why do I get "permission denied" on a mounted folder? → [section 10](#10-who-owns-the-data-users-permissions-and-volumes)
- Who is uid 999, and why does `ls` on the host show a different name for it? → [section 10](#10-who-owns-the-data-users-permissions-and-volumes)
- Why did starting a container change the owner of my folder? → [section 10](#10-who-owns-the-data-users-permissions-and-volumes)
- What breaks when the Accounts API runs as a non-root user? → [section 10](#10-who-owns-the-data-users-permissions-and-volumes)
- What was real in this doc and what was a stand-in? → [section 12](#12-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and practice questions? → [section 13](#13-interview-questions-and-practice-questions)
- Where is every helper file of this doc shown in full, line by line? → [section 11](#11-every-helper-file-of-this-doc-in-full)

---

## 10. Who owns the data: users, permissions and volumes

### Simple version

Every file has an **owner**, and the owner is stored as a **number** (a user id, uid), not as a name. A program may only change a file if its own number allows it. A container has its own list of names, the host has another, but the numbers are the same everywhere. So a folder that is shared between host and container, or between a volume and a non-root program, works only when the **numbers** match. When they do not, the program gets "permission denied".

### Real-life example

A building where keys are cut for numbered doors. The door says "room 999" and the key says "999"; the name on the key ring (the name tag, "postgres" in one office and "claude" in another) does not matter to the lock. If you hold key 1000 and the room is 0, the lock does not open, however politely you ask.

### Real-world use case

This is the cause of a large share of "it works as root but not in production" problems: a database that will not start on a bind-mounted folder, an app that cannot write its upload folder or its log file once the image is hardened to run as a non-root user (doc 05, [section 1](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)), or a Kubernetes Pod whose volume is owned by someone else. In Kubernetes the fix is expressed as a setting on the Pod's security context (doc 05 [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) lists them), and doc 11 ([section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives)) covers the volumes. The reasoning is the same as here.

### Technical deep dive — proven for real

![Files carry a number, not a name](../diagrams/doc03_uid_numbers.png)

**How to read this diagram:** the amber box in the middle is a file on disk: it stores only an owner number (999) and a mode. On the left, inside the container, the file `/etc/passwd` maps 999 to the name `postgres`, so `ls -l` shows `postgres`. On the right, the host's own `/etc/passwd` maps the same number to a different name, so `ls -l` there shows `claude`. The two names are for people; the lock uses the number. At the bottom, the red box is the failure that follows (uid 1000 cannot write into a folder owned by 0), and the green box is the fix: change the **owner of the volume** once, as root, and the ordinary-user program can write.

**1. The data files of PostgreSQL belong to uid 999.** The database container was started on the named volume of part 4. Its processes are listed from the host, the container's own view of uid 999 is printed, and the volume's folder is listed from the host with numeric owners:

```
$ docker run -d --name d03-db --network d03-net -v d03-pgdata:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
7a2ac1de15b613fc39936a91dc82adee1da42759d4d887f4ab55b3040593a8ee
$ docker top d03-db -o pid,user,args | cut -c1-70 | head -4
PID                 USER                COMMAND
31643               claude              /usr/lib/postgresql/16/bin/pos
31724               claude              postgres: checkpointer
31725               claude              postgres: background writer
$ docker exec d03-db id postgres
uid=999(postgres) gid=999(postgres) groups=999(postgres)
$ ls -ldn /var/lib/docker/volumes/d03-pgdata/_data; ls -ln /var/lib/docker/volumes/d03-pgdata/_data | head -4
drwx------ 19 999 999 4096 Dec 27 14:17 /var/lib/docker/volumes/d03-pgdata/_data
total 128
-rw------- 1 999 999     3 Dec 27 12:15 PG_VERSION
drwx------ 6 999 999  4096 Dec 27 12:15 base
drwx------ 2 999 999  4096 Dec 27 14:17 global
$ getent passwd 999 || echo 'the host has no user with uid 999'
claude:x:999:30001::/home/claude:/bin/bash
```

**How to read this output, step by step:**

- `docker top` lists the container's processes **as the host sees them**. The server's processes (the `postgres` program, its checkpointer, background writer) run as the user `claude`, and not as `postgres`.
- Inside the container, `id postgres` says `uid=999(postgres) gid=999(postgres)`: in the container's own `/etc/passwd`, 999 is `postgres`.
- On the host, `ls -ldn` and `ls -ln` (the `n` prints numbers instead of names) show the volume's folder owned by `999 999` with mode `drwx------` (only the owner may enter), and `PG_VERSION` as `-rw-------`. PostgreSQL insists on this: it refuses to start on a data folder that other users could read.
- `getent passwd 999` on the host prints `claude`: on **this** machine uid 999 happens to be the account of the user that runs the commands. That is a coincidence of this workspace, and the lesson it gives is general: **the same number has different names in different places, and the number is what counts**. On your machine uid 999 may be a different name, or have none at all.

**2. A container that changes the owner of a host folder.** A root-owned empty folder was bind-mounted as the database's data folder. The stand-in's start-up script runs as root first, and sets up the data folder for the user 999 before dropping to it (the real `postgres` image does the same kind of thing):

```
$ rm -rf /tmp/d03-pgbind && mkdir /tmp/d03-pgbind && ls -ldn /tmp/d03-pgbind
drwxr-xr-x 2 0 0 4096 Dec 27 12:15 /tmp/d03-pgbind
$ docker run -d --name d03-pg11 -v /tmp/d03-pgbind:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
546412a800fd2817659a375e393ae79d511bbe3a59aa16521c68a05ff10a7fa7
$ ls -ldn /tmp/d03-pgbind
drwx------ 19 999 999 4096 Dec 27 12:15 /tmp/d03-pgbind
$ docker rm -f d03-pg11
d03-pg11
# a copy of the data made by root: the files now belong to uid 0, and postgres runs as 999
$ rm -rf /tmp/d03-pgroot; cp -r /var/lib/docker/volumes/d03-pgdata/_data /tmp/d03-pgroot; rm -f /tmp/d03-pgroot/postmaster.pid; ls -ldn /tmp/d03-pgroot
drwx------ 19 0 0 4096 Dec 27 12:15 /tmp/d03-pgroot
$ docker run --rm --user 999:999 --entrypoint /usr/lib/postgresql/16/bin/postgres -v /tmp/d03-pgroot:/var/lib/postgresql/data pgbase:1 -D /var/lib/postgresql/data -c unix_socket_directories= 2>&1 | head -3
postgres: could not access the server configuration file "/var/lib/postgresql/data/postgresql.conf": Permission denied
$ chown -R 999:999 /tmp/d03-pgroot && ls -ldn /tmp/d03-pgroot
drwx------ 19 999 999 4096 Dec 27 12:15 /tmp/d03-pgroot
$ timeout 8 docker run --rm --user 999:999 --entrypoint /usr/lib/postgresql/16/bin/postgres -v /tmp/d03-pgroot:/var/lib/postgresql/data pgbase:1 -D /var/lib/postgresql/data -c unix_socket_directories= 2>&1 | grep -E 'ready to accept|FATAL' | cut -c1-110
2026-12-27 12:15:28.898 UTC [1] LOG:  database system is ready to accept connections
```

**How to read this output, step by step:**

- Before the container, `ls -ldn` shows the host folder as `0 0` with mode `drwxr-xr-x`: owned by root.
- After the container started and initialised the database, the **same host folder** is `999 999` with mode `drwx------`. Starting the container **changed the owner and the mode of a folder on the host**. This is the surprise to remember about bind mounts: the container can reach through the mount and change the host's files, because it runs as root. It is a reason not to bind-mount a folder you care about into a container that runs as root, and a reason to prefer named volumes for application data.
- Next, `cp -r` (run by root) makes a copy of the data folder, so the files now belong to `0 0`. The real PostgreSQL server program is started as uid 999 (`--user 999:999`) on that copy, **bypassing** the image's start-up script (`--entrypoint`, and an empty `unix_socket_directories` so that it does not need a writable socket folder). It stops at once: `could not access the server configuration file ... Permission denied`. The server runs as 999 and the files belong to 0, and mode 700 lets nobody else in.
- After `chown -R 999:999` on the copy, the same command prints `database system is ready to accept connections`. **The only change was the owner number.** (While preparing this doc, starting the stand-in image itself as `--user 999:999` on an empty root-owned folder failed in the stand-in's own script with a `PermissionError` on a file in `/tmp`; that is a weakness of this stand-in, seen once and not captured, and not how the real image behaves.)

**3. The Accounts API as an ordinary user.** The image `accounts-api:1.0` has no `USER` line, so it runs as root. A second container from the same image runs as `--user 1000:1000`. Both are started on `d03-net` against the database, one account pair exists (made with the same calls as in part 2, not printed), and one transfer is sent to each:

```
$ docker run --rm --network d03-net -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts -v /home/claude/work/series/shared/accounts-ctx/init_db.py:/code/init_db.py:ro accounts-api:1.0 python3 init_db.py --wait 30
init_db: tables ready after 1 attempt(s): accounts, users
$ docker run -d --name d03-api --network d03-net -p 127.0.0.1:20320:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts accounts-api:1.0
3d0603745b34c70a50e992359c5ee1fc8a5031c16bff72770bc755b64197dd3a
$ docker run -d --name d03-api-u --user 1000:1000 --network d03-net -p 127.0.0.1:20323:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts accounts-api:1.0
41f2d3d9e4f2d6b0a9990cd0a17593922f3bf00b946393004bfde131722da174
$ docker exec d03-api id; docker exec d03-api-u id
uid=0(root) gid=0(root) groups=0(root)
uid=1000 gid=1000 groups=1000
$ curl -s -X POST http://127.0.0.1:20320/register -H 'Content-Type: application/json' -d '{"username":"ani","password":"secret123"}'
{"id":1,"username":"ani"}
$ curl -s -X POST http://127.0.0.1:20320/transfers -H 'X-API-Key: topsecret123' -H 'Content-Type: application/json' -d '{"from_account_id":1,"to_account_id":2,"amount":10}'
{"status":"ok","transfer":{"from_account_id":1,"to_account_id":2,"amount":10.0}}
$ curl -s -X POST http://127.0.0.1:20323/transfers -H 'X-API-Key: topsecret123' -H 'Content-Type: application/json' -d '{"from_account_id":1,"to_account_id":2,"amount":10}'
{"status":"ok","transfer":{"from_account_id":1,"to_account_id":2,"amount":10.0}}
$ docker exec d03-api cat /code/transfer_audit.log
2026-12-27T12:16:11.188873+00:00 transfer from=1 to=2 amount=10.0
$ docker exec d03-api-u ls -ld /code; docker exec d03-api-u ls /code
drwxr-xr-x 1 root root 4096 Dec 27 11:33 /code
app
$ docker logs d03-api-u 2>&1 | grep -E 'PermissionError' | tail -1
PermissionError: [Errno 13] Permission denied: 'transfer_audit.log'
$ docker logs d03-api 2>&1 | grep -c PermissionError
0
```

**How to read this output, step by step:**

- `init_db.py` made the tables (the database volume was new). The two API containers are started; `id` shows `uid=0(root)` for the first, and `uid=1000 gid=1000 groups=1000` for the second, **with no name**: 1000 does not exist in the image's `/etc/passwd`, and Docker does not mind.
- A user is registered, and `POST /transfers` is sent to each API with the (default, made-up, demo) API key header. **Both answer `{"status":"ok",...}`**: from the outside, the two behave the same.
- The root container's `/code/transfer_audit.log` has one line: the app writes a line to `transfer_audit.log` after every transfer ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), in a background task, to a path **relative to the working folder**, `/code`.
- In the non-root container, `/code` is `drwxr-xr-x root root`: uid 1000 may read it and **not write** in it. Its log says `PermissionError: [Errno 13] Permission denied: 'transfer_audit.log'`, and the count of that error in the root container's log is `0`.
- This is the **silent failure**: the transfer succeeded, the HTTP answer was `200`, and the audit record that the business requires was never written. The error is only in a background task after the response was sent, and shows up only in the log. A hardened image has to be built so this cannot happen ([doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)).

**4. The fix: a volume with the right owner.** The program is told to work in `/data` (`-w /data`) and where its own code is (`-e PYTHONPATH=/code`), and a named volume is mounted there:

```
$ docker rm -f d03-api-u
d03-api-u
$ docker volume create d03-appdata
d03-appdata
$ docker run -d --name d03-api-u --user 1000:1000 --network d03-net -p 127.0.0.1:20323:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts -e PYTHONPATH=/code -w /data -v d03-appdata:/data accounts-api:1.0
8ceeefdfc65b6b10f9e5aa380136009f7fec657168b2b732595c59b01c394390
$ docker exec d03-api-u ls -ldn /data
drwxr-xr-x 2 0 0 4096 Dec 27 12:16 /data
$ curl -s -X POST http://127.0.0.1:20323/transfers -H 'X-API-Key: topsecret123' -H 'Content-Type: application/json' -d '{"from_account_id":1,"to_account_id":2,"amount":10}'
{"status":"ok","transfer":{"from_account_id":1,"to_account_id":2,"amount":10.0}}
$ docker logs d03-api-u 2>&1 | grep -E 'PermissionError' | tail -1
PermissionError: [Errno 13] Permission denied: 'transfer_audit.log'
$ docker run --rm -v d03-appdata:/data d03-tools:1 python3 -c "import os; os.chown('/data', 1000, 1000); print('owner of /data is now', os.stat('/data').st_uid)"
owner of /data is now 1000
$ curl -s -X POST http://127.0.0.1:20323/transfers -H 'X-API-Key: topsecret123' -H 'Content-Type: application/json' -d '{"from_account_id":1,"to_account_id":2,"amount":10}'
{"status":"ok","transfer":{"from_account_id":1,"to_account_id":2,"amount":10.0}}
$ docker exec d03-api-u ls -ln /data; docker exec d03-api-u cat /data/transfer_audit.log
total 4
-rw-r--r-- 1 1000 1000 66 Dec 27 12:16 transfer_audit.log
2026-12-27T12:16:28.490450+00:00 transfer from=1 to=2 amount=10.0
$ docker rm -f d03-api-u
d03-api-u
$ docker run -d --name d03-api-u2 --user 1000:1000 --network d03-net -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d03-db:5432/accounts -e PYTHONPATH=/code -w /data -v d03-appdata:/data accounts-api:1.0
e00b875f06e4fc93e252dc184f79953328277d3809abfb6ceae59d2408dfd979
$ docker exec d03-api-u2 cat /data/transfer_audit.log
2026-12-27T12:16:28.490450+00:00 transfer from=1 to=2 amount=10.0
```

**How to read this output, step by step:**

- The first container is started with the new, empty volume `d03-appdata` at `/data`. Docker created the mount point owned by `0 0`: `ls -ldn /data` shows it. A transfer answers `ok` again, and the log shows `PermissionError` again: **a new volume is owned by root, so a non-root program still cannot write into it**.
- A throwaway container, running as root, changes the owner of the volume's root folder once: `os.chown('/data', 1000, 1000)` (Python again, as the stand-in has no `chown` command). It prints `owner of /data is now 1000`.
- The next transfer is written: `ls -ln /data` shows `transfer_audit.log` owned by `1000 1000`, and `cat` shows its line (the earlier, failed transfers left nothing).
- The container is removed and a **new** one (`d03-api-u2`) started on the same volume reads the same line: the audit log survives the replacement of the API container, as the database did in part 4. A volume is the right place for an audit log, and a container's `/code` never was.
- The `-w /data -e PYTHONPATH=/code` pair is a workaround for this particular app, which writes to a path relative to wherever it runs. The proper way is in the image: create the data folder owned by the app's user at build time and make the app write there, which is what the hardened image of doc 05 does (it runs as uid 10001 and has a writable `/tmp` only).

**5. The usual cures, and what was not run.**

| problem | cure | run here |
|---|---|---|
| a volume is owned by root, the program is not | `chown` the volume once from a throwaway root container | yes (point 4) |
| a bind folder is owned by someone else | `chown` it on the host to the program's uid | yes (point 2, on a copy) |
| the program must run as a given user | `--user UID:GID` (or `USER` in the Dockerfile) | yes (point 3) |
| the app writes where it should not | make the app write to a configured folder that is a volume | partly (point 4 uses `-w`) |
| the host uses SELinux | add the `:z` or `:Z` label to the mount | not run |
| you want container root to be an ordinary user on the host | user namespaces, or rootless Docker | not run |
| Kubernetes | `securityContext` with `runAsUser` and `fsGroup` | not run, see doc 05 and doc 11 |

Never fix a permission problem by making a folder world-writable (`chmod 777`): it works, and it also lets every other program on the machine write there.

### Connecting back

The simple version said the number counts, not the name. The first run showed `postgres` and `claude` as two names for 999; the second showed the number on a host folder change when a root container touched it, and a failing start when the number was wrong. The key-ring example matches the Accounts API run: key 1000 does not open room 0, and the transfer log was never written until the room's number was changed to 1000.

---

## 11. Every helper file of this doc, in full

### Simple version

Four tiny Python files do all the network jobs of this doc, because the stand-in base image has no `ip`, `ping`, `curl` or `nslookup`. This section shows each of them complete, so that you can type them into a folder on your own machine and build the tools image of [section 1](03%20docker%20networking%20and%20volumes_1.md#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03) without anything else from this workspace. Each file is short, and each one does one thing: list the network cards, look up names, try one connection, or answer one web request.

### Real-life example

Think of a toolbox with four tools: a torch to see which doors a room has (`ifaddr.py`), a phone book (`lookup.py`), a doorbell you ring to see if anybody answers (`probe.py`), and a small shop counter that tells every visitor who it is and who came in (`hello.py`). The doc used these four tools in every experiment. Here the toolbox is opened and every tool is laid out on the table.

### Real-world use case

When a container image is stripped down (distroless, `scratch`, or a small base), the usual network commands are missing, and people write a ten-line script in the one language that is present to check names, ports and addresses. The same four ideas appear in real incidents: "does the name resolve?", "does the port answer?", "which address do I have?", and "what does the server see as my address?".

### Technical deep dive

All four files live in `docker/networking/tools/` next to the `Dockerfile` of [section 1](03%20docker%20networking%20and%20volumes_1.md#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03) (`FROM pybase:2`, real equivalent `python:3.13-slim`). They are copied into the image at `/tools`, and every `docker exec ... python3 ifaddr.py` of this doc runs from that folder. They use only the Python standard library, so nothing has to be installed. The lines below are counted from 1 at the top of each file.

**1. `docker/networking/tools/ifaddr.py` lists every network interface the process can see.** Used in [section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks) (the veth pair, found from both sides) and [section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) (the new bridge found on the host).

```
import socket, fcntl, struct
# list every network interface the process can see, with its address and its mac
for index, name in socket.if_nameindex():
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    packed = struct.pack("256s", name.encode()[:15])
    try:
        ip = socket.inet_ntoa(fcntl.ioctl(sock.fileno(), 0x8915, packed)[20:24])
    except OSError:
        ip = "-"
    mac = ":".join(f"{b:02x}" for b in fcntl.ioctl(sock.fileno(), 0x8927, packed)[18:24])
    # iflink is the index of the other end of a veth pair, as seen from the sysfs mounted here
    peer = open("/sys/class/net/" + name + "/iflink").read().strip()
    print(f"index={index} name={name} ip={ip} mac={mac} peer_index={peer}")
```

**What each line does:**

- Line 1 imports three standard modules: `socket` (network calls), `fcntl` (sends low-level requests to the kernel), `struct` (packs bytes into the layout the kernel expects).
- Line 2 is a comment saying what the file does.
- Line 3 loops over every interface: `socket.if_nameindex()` returns pairs of an index number and a name, such as `1` and `lo`.
- Line 4 opens a throwaway UDP socket. No data is sent; the socket is only a handle the kernel questions need.
- Line 5 packs the interface name into 256 bytes (the kernel's request format), cutting the name at 15 characters, the longest name Linux allows.
- Lines 6 to 9: inside `try`, `fcntl.ioctl` with the code `0x8915` (the Linux request "give me the IPv4 address of this interface") returns a block of bytes; bytes 20 to 24 hold the address, and `inet_ntoa` turns them into text such as `172.17.0.3`. An interface without an address makes the kernel answer with an error, caught by `except OSError`, and the address is printed as `-`.
- Line 10 does the same with the code `0x8927` ("give me the hardware address") and prints the six bytes as pairs of hexadecimal digits separated by colons.
- Line 11 is a comment: for a veth pair, `iflink` is the index of the other end of the cable.
- Line 12 reads `/sys/class/net/<name>/iflink`, the file where the kernel publishes that number.
- Line 13 prints one line per interface: `index=... name=... ip=... mac=... peer_index=...`, the format every output in [section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks) shows.

**2. `docker/networking/tools/lookup.py` asks the resolver for every address of every name given.** Used in [section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) (names, aliases, a made-up name, `localhost`) and [section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks).

```
import socket, sys
# ask the resolver for every address of every name given on the command line
for name in sys.argv[1:]:
    try:
        found = sorted({item[4][0] for item in socket.getaddrinfo(name, None, socket.AF_INET)})
        print(f"{name} -> {' '.join(found)}")
    except socket.gaierror as err:
        print(f"{name} -> FAILED ({err})")
```

**What each line does:**

- Line 1 imports `socket` (which holds the resolver) and `sys` (for the command-line arguments).
- Line 2 is a comment.
- Line 3 loops over every word typed after the file name: `python3 lookup.py d03-c1 web`.
- Line 4 starts a `try` block, so that a name that does not exist does not crash the script.
- Line 5 calls `socket.getaddrinfo`, the same call every program uses to turn a name into addresses, asking for IPv4 only; the set braces remove duplicate addresses and `sorted` makes the output stable.
- Line 6 prints `name -> address address`.
- Lines 7 and 8 catch `socket.gaierror` (the error of the resolver) and print `FAILED` with the reason, for example `Name or service not known`.

**3. `docker/networking/tools/probe.py` tries one TCP connection.** Used in [section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) and [section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks) (the connection that ended in `timed out`), and again in later docs as the quick "does the port answer" test.

```
import socket, sys
# try to open a tcp connection to HOST PORT and say what happened
host, port = sys.argv[1], int(sys.argv[2])
try:
    with socket.create_connection((host, port), timeout=3):
        print(f"connect to {host}:{port} -> OK")
except OSError as err:
    print(f"connect to {host}:{port} -> FAILED ({err})")
```

**What each line does:**

- Line 1 imports `socket` and `sys`.
- Line 2 is a comment.
- Line 3 takes the host from the first argument and the port from the second, turning the port into a number.
- Line 4 starts the `try` block.
- Line 5 opens a TCP connection with a three-second limit (the limit is why a dropped packet shows up as `timed out` after three seconds, as in [section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks)); the `with` closes the connection right after.
- Line 6 prints `OK` if the connection was made.
- Lines 7 and 8 catch `OSError` (refused, timed out, unreachable) and print `FAILED` with the reason. A refused connection answers at once; silence ends at the three-second limit.

**4. `docker/networking/tools/hello.py` is a tiny web server that says who it is and who is calling.** Used in [section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) (what `-p` really does) and [section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name). It is also the default program (`CMD`) of the tools image.

```
import http.server, os, socket
# a tiny web server that says who it is and who is calling
class Hello(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = f"hello from {socket.gethostname()}, you are {self.client_address[0]}\n".encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, fmt, *args):
        pass
# HOST decides which address inside the container the server listens on
http.server.HTTPServer((os.environ.get("HOST", "0.0.0.0"), int(os.environ.get("PORT", "8080"))), Hello).serve_forever()
```

**What each line does:**

- Line 1 imports the web server module, `os` (for environment variables) and `socket` (for the container's host name).
- Line 2 is a comment.
- Line 3 defines a class `Hello` that decides what to do with each request.
- Line 4 defines the method called for every `GET` request.
- Line 5 builds the answer text: `hello from <host name>, you are <caller address>`. Inside a container the host name is the container id, and `client_address[0]` is the address the connection seems to come from, which is how [section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) shows the `172.17.0.1` of the Docker proxy.
- Lines 6 to 9 send the answer: status 200, the `Content-Length` header (the byte count, so the client knows where the answer ends), the end of the headers, and the body.
- Lines 10 and 11 replace the logging method with an empty one, so that the server prints nothing to the container log for each request.
- Line 12 is a comment: the environment variable `HOST` decides which address the server listens on inside the container.
- Line 13 starts the server on `HOST` (default `0.0.0.0`, every interface) and `PORT` (default `8080`) and keeps it running. A server listening only on `127.0.0.1` would not be reachable through a published port; that is the point of the `HOST` switch.

### Connecting back

The simple version promised four tools and no extras: the four numbered files are all of them. The torch is `ifaddr.py`, the phone book is `lookup.py`, the doorbell is `probe.py`, the shop counter is `hello.py`. With these four files and the `Dockerfile` of [section 1](03%20docker%20networking%20and%20volumes_1.md#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03) you can rebuild the whole toolbox, and every run of this doc can be repeated with it.

---

## 12. How the output in this doc was actually captured

### Simple version

Every output in this doc came from a real command run on a real Docker engine, except where a line says otherwise. This section lists what was real, what was changed to fit the machine, what was read in documentation, and what was **not** run.

### Real-life example

A travel report that says: "I walked the trail and took the pictures; the river crossing was closed so I used the bridge; I did not visit the museum". You trust the trail, and you know what is missing.

### Real-world use case

When your result differs from a tutorial, the first question is "what exactly was run, and on what?". This list answers it, so a difference can be told from a mistake.

### Technical deep dive — proven for real

**1. The engine and the machine.** Docker engine 29.10.2 on a Linux machine (kernel 6.18), shared with other agents writing the other docs of the series: two CPU cores, and often a heavy load. Where a container needed a few seconds more to start on the loaded machine, the capture scripts wait for it (a retry loop on the URL, or on a log line) and only the last good run of each demo is pasted; one early capture of the publishing demo was repeated for that reason, since a container had not started yet when `curl` was run. The engine was restarted by the lead of this series after most captures were done. The process listing of [section 10](#10-who-owns-the-data-users-permissions-and-volumes) point 1 was captured again after the restart (the first listing was taken while the database was still initialising), and the practice file was run after it. Host ports used: 20301 to 20303, 20310, 20311, 20320 to 20323, 20330 and 20350, all on `127.0.0.1`.

**2. What replaced what.**

| the real project | what was used here | effect on the results |
|---|---|---|
| `FROM python:3.13-slim` | `pybase:2`, Python from this machine's files (doc 02) | none on the networking and volume behaviour; the image has no `ip`, `ping`, `curl`, `tar` or `rm` on its path |
| `postgres:16` | `pgbase:1`, PostgreSQL 16.16 from this machine's files, with a small Python start-up script | database behaviour is the real server's; the start-up script is a stand-in (it has no initdb scripts folder, and it fails differently when started as a non-root user, [section 10](#10-who-owns-the-data-users-permissions-and-volumes)); the real image declares its data folder a volume, the stand-in does not (imitated with a one-line image in part 4) |
| the network tools `ip`, `nslookup`, `nc` | four small Python files in `d03-tools:1` | same facts, read from `/sys`, `/proc`, `getaddrinfo` and sockets |
| the engine on a laptop | the engine on the machine that runs the commands | the host-side commands (`iptables`, `nsenter`, `/sys/class/net`, reading `/var/lib/docker/volumes/...`) work because this is the Docker host; on Docker Desktop they would not |
| internet access | none | name lookups outside (`example.com`) fail, nothing is pulled |
| `tar` for volume backups | Python's `tarfile` | same archive idea; on a normal image `tar czf` is used |

**3. Real, and shown as printed.** Every command output in parts 1 to 5, including the failures (a refused connection, the port already allocated, the 500 for a different network and for `localhost`, the `Read-only file system` errors, the lost table, the `PermissionError` in the log) and the surprises: the host can reach a container's private address directly on Linux; the client address a program sees depends on how the port was published (`172.17.0.1` through the loopback binding, the real address through the host's other address; left unexplained beyond the iptables rules and `docker-proxy` processes that exist); a new container can take over a stopped container's address; `.Mounts` is empty for a `tmpfs`; the volume mode shows `z`; the serial id jumped by 32 after a killed container and did not after `docker stop`; a started container changed the owner of a host folder; and the host's uid 999 is the user `claude`. Two edits were made to captured text: lines of Python cache files were removed from one `docker diff` (`grep -v __pycache__`), and the bearer token is cut to 12 characters.

**4. Read in documentation, not run.** (a) The default behaviour of `docker volume prune` (only unused anonymous volumes, and named ones with `--all`): https://docs.docker.com/reference/cli/docker/volume/prune/. (b) That the official `postgres:16` image declares `VOLUME /var/lib/postgresql/data`: https://github.com/docker-library/postgres/blob/master/16/bookworm/Dockerfile. These two statements are not labelled samples of output; they are facts read from the pages, and the doc says each time they were not run.

**5. Not run at all, and said so where it appears.** Docker Desktop (macOS, Windows) and rootless Docker; `-P` (doc 02 ran it, and the random ports are outside this doc's port range); published UDP ports; the effect of host firewall tools on published ports; the `--link` option; `--stop-timeout`; restoring a `pg_dump` file; volume drivers (NFS, cloud disks); SELinux labels `:z` and `:Z`; user-namespace remapping; Kubernetes (docs 08 to 13); and a Compose version of the layout (doc 04). No `ip` command was available, and no documentation sample output was used in this doc.

### Connecting back

The simple version said everything is real except what the doc says. The table lists the five stand-ins and what each changes, point 3 keeps the surprises and the two edits, and points 4 and 5 are the pages that were read and the things that were never run.

---

## 13. Interview questions and practice questions

### Simple version

Fourteen questions an interviewer could ask about Docker networking and volumes, with short answers in plain words, then the eight practice questions in the practice file, each solved with real output.

### Real-life example

Like a driving test: first the questions about the rules (interview questions), then the actual driving (the practice file).

### Real-world use case

"How do two containers talk to each other?" and "what happens to the data when you remove the database container?" are among the most common Docker interview questions, usually followed by "and how would you fix it?". The answers below are the "why", each pointing at the run that proves it.

### Technical deep dive — proven for real

**Interview questions, with short answers:**

1. **How does a container get an IP address?** It runs in its own network namespace; Docker makes a veth pair, puts one end in the container as `eth0` and plugs the other into the `docker0` bridge (or the bridge of a user-defined network), and gives `eth0` an address from the network's subnet. ([section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks))
2. **What are the `bridge`, `host` and `none` networks?** `bridge` is the default private network behind a virtual switch; `host` shares the host's network with no isolation; `none` has only a loopback. ([section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks))
3. **What does `-p 8000:8000` do, and is it the same as `EXPOSE`?** `-p host:container` publishes a port: a NAT rule (and a `docker-proxy` process) forwards host port traffic to the container. `EXPOSE` only records a port in the image; it publishes nothing. ([section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does))
4. **Why is my published port unreachable from another machine?** It was probably bound to `127.0.0.1` (`-p 127.0.0.1:...`), or the program inside listens on `127.0.0.1` and not `0.0.0.0`, or a firewall blocks the host port. ([section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does))
5. **How do two containers find each other?** On a user-defined network Docker's embedded DNS (127.0.0.11) resolves container names and aliases; on the default bridge there is no name lookup. ([section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name))
6. **How does the Accounts API reach its database?** Both are on one user-defined network, and `DATABASE_URL` uses the database container's name as the host; only the API is published. ([section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name))
7. **Why does `localhost` not work as the database host in a container?** `localhost` is the container itself. ([section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name))
8. **How do you keep two groups of containers apart, and put one container in both?** Separate user-defined networks are separate bridges with a drop rule between them; `docker network connect` gives a container a second network and a second address. `--internal` removes the way out. ([section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks))
9. **What is the difference between a volume, a bind mount and `tmpfs`?** A volume is managed by Docker and survives `docker rm`; a bind mount is a host folder you name; `tmpfs` is memory and does not survive a restart. ([section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data))
10. **What happens to the data in a database container when you remove it?** Without a volume it is lost; with an anonymous volume the bytes remain but orphaned; with a named volume the new container finds the data. ([section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix))
11. **Why did the new `POSTGRES_PASSWORD` not take effect?** The setting is used only when the data folder is empty; an existing volume keeps its old credentials. ([section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix))
12. **How do you back up a volume?** Run a throwaway container that mounts the volume read-only and a host folder, and archive it (with the database stopped), or take a logical dump with `pg_dump` while it runs; test the restore. ([section 9](03%20docker%20networking%20and%20volumes_4.md#9-backing-up-and-restoring-a-volume-with-a-throwaway-container))
13. **Why do I get "permission denied" on a mounted folder?** Ownership is a number; the program's uid does not match the folder's owner. Fix the owner of the volume or folder, or set the user. ([section 10](#10-who-owns-the-data-users-permissions-and-volumes))
14. **What is the danger of running the API as non-root with a volume?** The transfer returned 200 while the audit log failed with `PermissionError` in a background task: a silent failure, fixed by giving the volume the right owner. ([section 10](#10-who-owns-the-data-users-permissions-and-volumes))

**The practice file.** `practice/03 docker networking and volumes.sh` has eight solved questions. Each is a few shell commands, followed by `try_it_out` blocks with the command and the output printed when it was run for real here. It starts from `pybase:2` and `pgbase:1` here; on your own machine use `python:3.13-slim` and `postgres:16`.

1. Find the address, the gateway and the bridge of a container, and compare with what Docker says.
2. Show that `EXPOSE` publishes nothing and that `-p 127.0.0.1:...` publishes to the loopback only.
3. Show that names work on a network you create and not on the default bridge.
4. Let one container call another by name, and show that a different network cannot (and connect a client to both).
5. Keep a file in a named volume across two containers, and show the container layer forgetting it.
6. Use a bind mount, then make it read-only and watch the write fail.
7. Show that `tmpfs` is memory only and empty after a restart.
8. Lose a database by replacing its container, then keep it with a named volume.

Next in the series: doc 04 ([Docker Compose](04%20docker%20compose_1.md)) writes the Accounts API plus database as one file ([section 3](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)); doc 05 ([security and production](05%20docker%20security%20and%20production_1.md)) hardens the container; doc 10 ([Services, DNS, Ingress and network policy](10%20services%20and%20ingress_1.md)) is the Kubernetes version of names and walls.

### Connecting back

The simple version said the questions are the rules and the practice file is the driving. Each of the fourteen answers points to the section with the measured proof, and the eight practice questions repeat the key measurements on your own machine.
