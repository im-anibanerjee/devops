# 03 — Docker networking and volumes, part 3 of 5: volumes, bind mounts and tmpfs, the data-loss demonstration, and backups

Parts 1 and 2 ([part 1](03%20docker%20networking%20and%20volumes_1.md), [part 2](03%20docker%20networking%20and%20volumes_2.md)) were about how containers talk. This part is about what they **remember**. A container is meant to be thrown away and replaced (a new image, a restart, a crash), and everything it wrote on its own disk goes with it. This part shows the three places a container can keep data outside its own disk: volumes, bind mounts and `tmpfs`. Part 4 ([part 4](03%20docker%20networking%20and%20volumes_4.md)) uses them on a real database, which loses all its rows and then keeps them, and backs a volume up; part 5 ([part 5](03%20docker%20networking%20and%20volumes_5.md)) is about who owns the files.

Everything was run for real on the shared engine with the stand-in `pybase:2` of doc 02 and the real `accounts-api:1.0`.

**Common questions about this part, and where each one is answered:**

- Where does a container write when I do not give it a volume? What happens to it? → [section 7](#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)
- What is the difference between a volume, a bind mount and `tmpfs`, and where does each live? → [section 7](#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)
- What does `-v` do differently from `--mount`? → [section 7](#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)
- How do I make a mount read-only? → [section 7](#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)
- What is an anonymous volume, and why do they pile up? → [section 7](#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)

---

## 7. Volumes, bind mounts and tmpfs: three places for data

### Simple version

A container has its own small disk, built from the image plus a writable layer on top. When the container is removed, that disk is thrown away. To keep data you **mount** something into the container: a **volume** (a storage area Docker looks after), a **bind mount** (a folder from your own computer), or **tmpfs** (a scrap of memory that vanishes). The container sees each of them as an ordinary folder.

### Real-life example

A hotel room. The wardrobe in the room is cleared when you check out (the container's own disk). The hotel's luggage store (a volume) keeps your bag until you collect it, whichever room you move to. Your own suitcase wheeled in from the car (a bind mount) is yours and stays yours, and the hotel can see inside it as you can. A whiteboard in the room (tmpfs) is wiped as soon as you leave.

### Real-world use case

A database always lives on a volume (a bind mount on a developer's machine when they want to look at the files). Uploaded files, logs that must be kept, and caches that are expensive to rebuild are also volumes. A bind mount is the normal way to put your source code into a container while developing, and a read-only bind mount is the normal way to hand a configuration file in. `tmpfs` is for scratch space and for things that must never reach a disk, and doc 05 ([doc 05 section 2](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) uses it to give a read-only container the one writable place it needs. Kubernetes has the same three ideas with other names: `emptyDir`, `hostPath`, and PersistentVolumeClaims ([doc 16 section 4](16%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives)).

### Technical deep dive — proven for real

![Four places a container can write, and where each one lives](../diagrams/doc03_three_mounts.png)

**How to read this diagram:** the green box on the left is one container with four folders in it. Each folder is backed by something different, shown by the arrow to the box on the right. The grey one is the container's own layer: it lives inside Docker's data area and is deleted with the container. The blue one is a volume: it lives in Docker's volumes folder, is managed by Docker, and survives `docker rm`. The amber one is a bind mount: any folder on the host that you name; the same files are seen on both sides. The purple one is `tmpfs`: memory only. The red box lists what is left after `docker rm`: only the volume and the bind folder.

**1. The container's own layer.** A file is written into the container's own disk, `docker diff` lists what changed against the image, and then the container is removed:

```
$ docker run -d --name d03-m1 d03-tools:1
9ea327f0ae5793c25e9c07b938389589e991bd0bcb7b5aa5d59e7d09a432e4ac
$ docker exec d03-m1 sh -c 'echo written-in-the-container-layer > /tools/note.txt; cat /tools/note.txt'
written-in-the-container-layer
$ docker diff d03-m1 | grep -v __pycache__
C /tools
A /tools/note.txt
C /usr
C /usr/local
C /usr/local/lib
C /usr/local/lib/python3.13
C /usr/local/lib/python3.13/collections
C /usr/local/lib/python3.13/html
C /usr/local/lib/python3.13/email
C /usr/local/lib/python3.13/http
C /usr/local/lib/python3.13/urllib
C /usr/local/lib/python3.13/re
C /usr/local/lib/python3.13/encodings
$ docker rm -f d03-m1
d03-m1
$ docker run --rm d03-tools:1 ls /tools
hello.py
ifaddr.py
lookup.py
probe.py
```

**How to read this output, step by step:**

- The file `/tools/note.txt` is written and read back inside the container. It lives in the container's **writable layer** ([doc 01 section 5](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)).
- `docker diff` lists changes against the image: `A` is added, `C` is changed. `/tools/note.txt` is an `A`, and its folder `/tools` is a `C`. (The lines for Python's own cache files were removed from the output with `grep -v __pycache__`: Python wrote them when it started.)
- After `docker rm -f` a new container from the same image lists `/tools` and shows only the four files of the image. **The note is gone.** Nothing was wrong: this is the designed behaviour of a container.

**2. A named volume.** `docker volume create` makes a volume with a name; `-v NAME:/data` mounts it:

```
$ docker volume create d03-vol1
d03-vol1
$ docker volume inspect d03-vol1
[
    {
        "CreatedAt": "2026-12-27T12:08:31Z",
        "Driver": "local",
        "Labels": null,
        "Mountpoint": "/var/lib/docker/volumes/d03-vol1/_data",
        "Name": "d03-vol1",
        "Options": null,
        "Scope": "local"
    }
]
$ docker run -d --name d03-m2 -v d03-vol1:/data d03-tools:1
b29305a95e4ad74b5aeaad0772a9f80cd68b28b8a9558b0a0d2bf0eee7e731d5
$ docker exec d03-m2 sh -c 'echo kept-in-a-volume > /data/note.txt; ls -l /data'
total 4
-rw-rw-rw- 1 root root 17 Dec 27 12:08 note.txt
$ docker inspect d03-m2 --format '{{json .Mounts}}' | jq .
[
  {
    "Type": "volume",
    "Name": "d03-vol1",
    "Source": "/var/lib/docker/volumes/d03-vol1/_data",
    "Destination": "/data",
    "Driver": "local",
    "Mode": "z",
    "RW": true,
    "Propagation": ""
  }
]
$ ls -l /var/lib/docker/volumes/d03-vol1/_data && cat /var/lib/docker/volumes/d03-vol1/_data/note.txt
total 4
-rw-rw-rw- 1 root root 17 Dec 27 12:08 note.txt
kept-in-a-volume
$ docker rm -f d03-m2
d03-m2
$ docker volume ls --filter name=^d03-vol1
DRIVER    VOLUME NAME
local     d03-vol1
$ docker run --rm -v d03-vol1:/data d03-tools:1 cat /data/note.txt
kept-in-a-volume
```

**How to read this output, step by step:**

- `docker volume inspect` shows the volume: driver `local` (kept on this machine's disk), scope `local`, and the `Mountpoint`, `/var/lib/docker/volumes/d03-vol1/_data`: the real folder where Docker keeps the data.
- A file is written to `/data` in a container; `docker inspect ... .Mounts` shows one entry of `Type` `volume`, with `Name`, `Source` (the mountpoint), `Destination` (`/data`, inside the container) and `RW` `true` (read and write). `Mode` printed `z`; that is the label option used on systems with SELinux, and Docker set it here without being asked; it was not investigated further.
- The host can read the file directly at the mountpoint, because this shell runs as root on the same machine as the engine. (On Docker Desktop that folder is inside the VM, and not directly reachable. Not run here.)
- After `docker rm -f`, `docker volume ls` still lists `d03-vol1`, and a new container mounting it prints `kept-in-a-volume`. **The container was replaced; the data was not.**

**3. A bind mount.** A folder on the host is mounted into the container:

```
$ mkdir -p /tmp/d03-bind && echo from-the-host > /tmp/d03-bind/host.txt && ls -ln /tmp/d03-bind
total 4
-rw-r--r-- 1 0 0 14 Dec 27 12:08 host.txt
$ docker run -d --name d03-m3 -v /tmp/d03-bind:/data d03-tools:1
c73132f3932e6ad1a1d0589f95a1a58fdc4caf6039c37cd1e34a932b48770813
$ docker exec d03-m3 sh -c 'cat /data/host.txt; echo from-the-container > /data/container.txt'
from-the-host
$ ls -ln /tmp/d03-bind && cat /tmp/d03-bind/container.txt
total 8
-rw-rw-rw- 1 0 0 19 Dec 27 12:08 container.txt
-rw-r--r-- 1 0 0 14 Dec 27 12:08 host.txt
from-the-container
$ docker inspect d03-m3 --format '{{json .Mounts}}' | jq .
[
  {
    "Type": "bind",
    "Source": "/tmp/d03-bind",
    "Destination": "/data",
    "Mode": "",
    "RW": true,
    "Propagation": "rprivate"
  }
]
$ docker exec d03-m3 sh -c 'mount | grep -E " /data "'
/dev/vda on /data type ext4 (rw,relatime,discard,nobarrier,no_prefetch_block_bitmaps,resv_strict,resuid=65534,resgid=65534)
$ docker rm -f d03-m3
d03-m3
$ ls /tmp/d03-bind
container.txt
host.txt
# a missing host folder: -v makes it, --mount refuses
$ ls -d /tmp/d03-newdir /tmp/d03-newdir2 2>&1
ls: cannot access '/tmp/d03-newdir': No such file or directory
ls: cannot access '/tmp/d03-newdir2': No such file or directory
$ docker run --rm -v /tmp/d03-newdir:/data d03-tools:1 ls -a /data; ls -ldn /tmp/d03-newdir
.
..
drwxr-xr-x 2 0 0 4096 Dec 27 12:08 /tmp/d03-newdir
$ docker run --rm --mount type=bind,src=/tmp/d03-newdir2,dst=/data d03-tools:1 ls /data 2>&1 | head -2; ls -d /tmp/d03-newdir2 2>&1
docker: Error response from daemon: invalid mount config for type "bind": bind source path does not exist: /tmp/d03-newdir2

ls: cannot access '/tmp/d03-newdir2': No such file or directory
```

**How to read this output, step by step:**

- A file `host.txt` is created on the host in `/tmp/d03-bind` (owner `0 0`: `ls -ln` shows numeric owners, root here). The container sees it at `/data/host.txt`, and a file `container.txt` made inside the container appears on the host at once, owned by `0 0`: **the same files, two views**.
- `docker inspect` shows `Type` `bind`, `Source` (the host folder), and `Propagation` `rprivate` (mounts made later inside the folder are not shared with the other side; the default, left alone). `mount` inside the container prints `/dev/vda on /data type ext4`: a bind mount appears as a piece of the **host's own file system**, not as an overlay.
- After the container is removed, the folder and both files are still on the host: the bind folder belongs to you, not to Docker.
- **A missing host folder:** `-v /tmp/d03-newdir:/data` **creates** the folder (as root, `ls -ldn` shows `0 0`) and starts. `--mount type=bind,src=...,dst=...` **refuses**: `bind source path does not exist`, and creates nothing. The second behaviour is the safer one, because a typo in the path with `-v` silently makes a new empty folder and the app starts on empty data.

**4. `tmpfs`.**

```
$ docker run -d --name d03-m4 --tmpfs /scratch:rw,size=16m d03-tools:1
0d7b4b8ff2fad920d2085cb38102fc2a29ab778a051364fac15d8e5c474518d2
$ docker exec d03-m4 sh -c 'echo in-memory-only > /scratch/x; cat /scratch/x; mount | grep scratch'
in-memory-only
tmpfs on /scratch type tmpfs (rw,nosuid,nodev,noexec,relatime,size=16384k)
$ docker inspect d03-m4 --format '{{json .Mounts}} {{json .HostConfig.Tmpfs}}' | jq -c .
[]
{"/scratch":"rw,size=16m"}
$ docker restart d03-m4
d03-m4
$ docker exec d03-m4 ls -a /scratch
.
..
$ docker rm -f d03-m4
d03-m4
```

**How to read this output, step by step:**

- `--tmpfs /scratch:rw,size=16m` mounts a memory-backed file system. `mount` inside prints `tmpfs on /scratch type tmpfs (rw,nosuid,nodev,noexec,relatime,size=16384k)`: type `tmpfs`, a 16 MB limit, and `noexec` (programs cannot be run from it) by default.
- Surprise worth keeping: `docker inspect ... .Mounts` prints `[]` (empty) for it. A `tmpfs` is not in `.Mounts`; it is listed in `.HostConfig.Tmpfs` instead, shown on the same line as `{"/scratch":"rw,size=16m"}`. If a script looks only at `.Mounts` it will miss tmpfs mounts.
- After `docker restart` the file written before is gone (`ls -a /scratch` shows only `.` and `..`): a `tmpfs` does not survive even a restart, because the memory is released when the container stops.

**5. Read-only mounts.** Adding `:ro` (for `-v`) or `readonly` (for `--mount`) makes the mount read-only for the container:

```
$ docker run --rm -v d03-vol1:/data:ro d03-tools:1 sh -c 'cat /data/note.txt; echo more >> /data/note.txt'
kept-in-a-volume
sh: 1: cannot create /data/note.txt: Read-only file system
$ docker run --rm --mount type=bind,src=/tmp/d03-bind,dst=/data,readonly d03-tools:1 sh -c 'echo x > /data/new.txt'
sh: 1: cannot create /data/new.txt: Read-only file system
$ docker run -d --name d03-m5 -v d03-vol1:/data:ro d03-tools:1
98829daa7f3b1980cb04c5dbf6f38548ff7536f6a8e0a8ead562c3fd7737a952
$ docker inspect d03-m5 --format '{{json .Mounts}}' | jq -c '.[] | {Type, Name, Destination, Mode, RW}'
{"Type":"volume","Name":"d03-vol1","Destination":"/data","Mode":"ro","RW":false}
$ docker rm -f d03-m5
d03-m5
```

**How to read this output, step by step:**

- Reading works (`cat` prints `kept-in-a-volume`), and writing fails: `cannot create /data/note.txt: Read-only file system`. The same happens for a bind mount with `readonly`.
- `docker inspect` shows `Mode` `ro` and `RW` `false`. The `init_db.py` script of [section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name) was mounted this way: the container can run it and cannot change it. Use it for configuration and code you hand in, and for any volume a container only needs to read.

**6. What is already in the folder: copy-up and hiding.** The image has four files in `/tools`. A new named volume and an empty bind folder are mounted on it:

```
$ docker volume create d03-vol2
d03-vol2
$ docker run --rm -v d03-vol2:/tools d03-tools:1 ls /tools
hello.py
ifaddr.py
lookup.py
probe.py
$ docker run --rm -v d03-vol2:/tools d03-tools:1 python3 -c "import os; os.remove('/tools/hello.py')"; docker run --rm -v d03-vol2:/tools d03-tools:1 ls /tools
ifaddr.py
lookup.py
probe.py
$ mkdir -p /tmp/d03-empty && docker run --rm -v /tmp/d03-empty:/tools d03-tools:1 ls -a /tools
.
..
$ docker run --rm d03-tools:1 ls /tools
hello.py
ifaddr.py
lookup.py
probe.py
```

**How to read this output, step by step:**

- A **new, empty named volume** mounted on `/tools` is filled with the image's files the first time (`hello.py`, `ifaddr.py`, `lookup.py`, `probe.py`): Docker copies the image's content into an empty volume ("copy-up").
- A file deleted from the volume (`hello.py`, removed with a line of Python) stays deleted for the next container that mounts the volume: from now on **the volume's content wins**, not the image's.
- An **empty host folder** bind-mounted on `/tools` shows only `.` and `..`: the bind mount **hides** what the image had there. The last command, with no mount, shows the image untouched: four files, `hello.py` included.
- Two rules follow: a named volume is initialised from the image once, and later image updates do not change it (a new version of the app's files baked into an image folder that is also a volume will not appear in the volume); a bind mount over a folder of the image makes the image's files in that folder invisible.

**7. Anonymous volumes.** A `-v` with only the container path creates a volume with a random name:

```
$ docker run -d --name d03-m6 -v /data d03-tools:1
50dd7175b62fb9fd3fe2a7612e64352325428c03112e88862e3f0dd2bf21e882
$ docker inspect d03-m6 --format '{{range .Mounts}}{{.Type}} {{.Name}} -> {{.Destination}}{{end}}'
volume c561b58cc657b940be0d4f40547dc8fbd5235f0d86ff1518596a12662ab22027 -> /data
$ docker rm -f d03-m6
d03-m6
$ docker volume ls --filter name=c561b58cc657b940be0d4f40547dc8fbd5235f0d86ff1518596a12662ab22027 --format '{{.Name}} still exists'
c561b58cc657b940be0d4f40547dc8fbd5235f0d86ff1518596a12662ab22027 still exists
$ docker volume rm c561b58cc657b940be0d4f40547dc8fbd5235f0d86ff1518596a12662ab22027
c561b58cc657b940be0d4f40547dc8fbd5235f0d86ff1518596a12662ab22027
$ docker run -d --name d03-m7 -v /data d03-tools:1
7b4ca86e241bb4d33e63ff34bd1f724349c3114f41c362dd7fdd22d559245c85
$ docker rm -fv d03-m7
d03-m7
$ docker volume ls --filter name=e9ac56b186e19fd0fe03b8caa9bc3bcf05098ca556bcc854f1654dac8064de01 --format '{{.Name}} still exists'; echo "volumes with that name: $(docker volume ls -q --filter name=e9ac56b186e19fd0fe03b8caa9bc3bcf05098ca556bcc854f1654dac8064de01 | wc -l)"
volumes with that name: 0
```

**How to read this output, step by step:**

- `-v /data` creates a volume named with a 64-character random id. `docker rm -f` removes the container and **leaves the volume** (`still exists`); it must be removed by hand. Such volumes pile up and nobody knows what is in them.
- With `docker rm -fv` the anonymous volume goes with the container (zero volumes with that name afterwards). Named volumes are never removed by `-v`.
- Docker's documentation says that `docker volume prune` by default removes only unused **anonymous** volumes, and also the unused named ones when `--all` is given (read in the docs, https://docs.docker.com/reference/cli/docker/volume/prune/; not run here, because the shared engine's rules forbid pruning without a filter). A named volume that no container uses at the moment is therefore the one `--all` would delete; keep your data volumes attached to a stopped container, or never run `--all`.

**8. The two syntaxes and the three kinds side by side.**

| | named volume | bind mount | tmpfs |
|---|---|---|---|
| `-v` form | `-v d03-vol1:/data` | `-v /tmp/d03-bind:/data` | not available (use `--tmpfs`) |
| `--mount` form | `--mount type=volume,src=d03-vol1,dst=/data` | `--mount type=bind,src=/tmp/d03-bind,dst=/data` | `--mount type=tmpfs,dst=/scratch` |
| where it lives | `/var/lib/docker/volumes/NAME/_data`, managed by Docker | any host folder you choose | memory |
| survives `docker rm` | yes | yes (it is your folder) | no, not even a restart |
| missing source with `-v` | created empty | created empty, as root | not applicable |
| first fill from the image | yes (copy-up) | no, it hides the image's files | no |
| typical use | databases, app data | source code, config files | scratch space, secrets, a writable `/tmp` for a read-only container |

The `--mount` forms for volume and bind were run above; the `--mount type=tmpfs` form in the table was not run. A `-v` with only a container path means an anonymous volume, as point 7 showed.

**9. Not run here.** Volume drivers that keep data on other machines (NFS and cloud disks), the speed of bind mounts on Docker Desktop (mounts of host folders there go through a file-sharing layer and can be much slower), and the `:z` and `:Z` labels for SELinux hosts.

### Connecting back

The simple version said there are three places to keep data and the container's own disk is thrown away. The hotel wardrobe is the `A /tools/note.txt` that vanished with the container; the luggage store is the volume that a new container found again; the suitcase is the bind folder that stayed on the host, with the same files visible from both sides; the whiteboard is the tmpfs that was empty after a restart.

---
