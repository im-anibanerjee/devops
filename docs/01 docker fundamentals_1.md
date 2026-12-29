# 01 — Docker fundamentals, part 1 of 3: the problem, containers against virtual machines, and what a container really is

This is doc 01 of the devops series, and the first of the five Docker docs. It starts from zero: no earlier Docker knowledge is assumed. The aim is that after these three parts, the sentence "a container is just a process with a limited view and a limited budget" is something you can prove with commands, and not only something you have heard.

Every output in this doc comes from a real run of the Docker engine (version 29.10.2) on a Linux machine, and each one is pasted exactly as it was printed. One thing is different from your laptop and is said here once, so it is never hidden: the usual first step of any Docker tutorial is `docker pull python:3.13-slim`, which downloads a ready-made Python image from Docker Hub. The machine these runs were made on cannot reach Docker Hub, so a **stand-in image called `pybase:1`** was built from the same Python 3.13 that is installed on that machine. Everywhere a real project would write `FROM python:3.13-slim`, this doc says so, and the runs use `pybase:1` in its place ([section 10](01%20docker%20fundamentals_3.md#10-how-the-output-in-this-doc-was-actually-captured) has the full account). Three commands need Docker Hub and an account (`pull`, `login`, `push`): for those, the doc shows a **sample output taken from Docker's own documentation**, labelled each time as a sample that was not run here, with a link to where it comes from.

This is part 1 of 3. It covers what doc 01 adds and the folder after it ([section 1](#1-what-doc-01-adds-and-where-it-lives-the-folder-after-doc-01)), the problem containers solve ([section 2](#2-the-problem-containers-solve-it-works-on-my-machine)), how a container differs from a virtual machine ([section 3](#3-a-container-is-not-a-small-virtual-machine)), and what a container really is underneath: a process, kept apart by kernel features ([section 4](#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)). Part 2 covers the parts of Docker, images and layers, and registries. Part 3 covers the everyday commands, the container lifecycle, how the output was captured, and the interview and practice questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 01 add, and what does the devops folder look like now? → [section 1](#1-what-doc-01-adds-and-where-it-lives-the-folder-after-doc-01)
- What problem does Docker solve, and what does "it works on my machine" really mean? → [section 2](#2-the-problem-containers-solve-it-works-on-my-machine)
- Is a container a small virtual machine? What is different? → [section 3](#3-a-container-is-not-a-small-virtual-machine)
- What is a container, really, if it is not a tiny computer? What are namespaces and cgroups? → [section 4](#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)
- Why does a container see itself as process number 1 while the host sees a different number? → [section 4](#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)
- What happens when a container uses more memory than it is allowed? → [section 4](#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)
- What are the `docker` command, `dockerd`, `containerd` and `runc`, and what does each do when I type `docker run`? → [section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)
- What is an image, what is a layer, and why do two images share disk space? → [section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)
- What is a registry, a tag and a digest, and why is `latest` not a version? → [section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)
- What do `run`, `ps`, `logs`, `exec`, `cp`, `stats`, `stop`, `rm` and `rmi` each do? → [section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time)
- What are the states of a container, what does exit code 137 mean, and what does `docker stop` really do? → [section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)
- Which parts of this doc ran for real, and which are commands for me to run? → [section 10](01%20docker%20fundamentals_3.md#10-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions for this doc? → [section 11](01%20docker%20fundamentals_3.md#11-interview-questions-and-practice-questions)
- Does a container hold an image, or an image hold a container? How do the two relate, and where do they come back in the Kubernetes, Jenkins and Artifactory docs? → [section 12](01%20docker%20fundamentals_3.md#12-image-and-container-how-the-two-relate-and-where-they-come-back-in-the-rest-of-the-series)
- Is Docker the image? What are the PID, NET, MNT and UTS walls and the budget of a container, what is a process, and is an app such as Claude Desktop a process? → [section 13](01%20docker%20fundamentals_3.md#13-a-container-is-a-process-with-walls-and-a-budget-what-that-means-and-is-an-app-on-your-computer-a-process-too)
- What is a process tree, and why does it matter for a container (stopping, orphans, zombies)? → [section 14](01%20docker%20fundamentals_3.md#14-what-is-a-process-tree-and-why-does-it-matter-for-containers)

---

## 1. What doc 01 adds, and where it lives: the folder after doc 01

### Simple version

Doc 01 starts the `devops` folder's real content. Until now it held only the plan (`devops roadmap.md`). Doc 01 adds **three doc files** (this one is split in three parts so that no single file gets too long), **five diagrams**, and **one practice file** with the solved practice questions.

### Real-life example

A new notebook for a new subject. The notebook for "devops" had only its table of contents so far (the roadmap). Doc 01 writes the first chapter into it, and the diagrams are the pictures pasted into that chapter.

### Real-world use case

When a team keeps notes for a tool, they keep them in one place, numbered in reading order, with the pictures next to the text. A new colleague can open the folder, read `01` first, and not have to ask which file comes first.

### Technical deep dive — proven for real

**1. The folder after doc 01.** New files are marked NEW; nothing existing was changed.

```
devops/
  docs/
    devops roadmap.md                       (unchanged)
    01 docker fundamentals_1.md             NEW  this part
    01 docker fundamentals_2.md             NEW
    01 docker fundamentals_3.md             NEW
  diagrams/
    doc01_containers_vs_vms.png             NEW
    doc01_namespaces_cgroups.png            NEW
    doc01_docker_architecture.png           NEW
    doc01_image_layers.png                  NEW
    doc01_container_lifecycle.png           NEW
  practice/
    01 docker fundamentals.sh               NEW  the solved practice questions
```

**2. Why a practice file ending in `.sh`.** The practice questions of doc 01 are about typing Docker commands, so the solutions are a shell script, one question at a time, each with its commands and a captured output. Docs 02 and later add real Dockerfiles and a Compose file next to it.

**3. Where the doc 01 lines fit in the roadmap.** The plan ([the devops roadmap](devops%20roadmap.md)) lists doc 01 as "Docker fundamentals: what a container is, images, layers, registries", three parts. This doc is that doc.

**4. What was needed to run Docker for real in this session.** The Docker engine was started, and checked:

```
$ docker version --format "client {{.Client.Version}} / server {{.Server.Version}}"
client 29.10.2 / server 29.10.2

$ docker info (selected lines)
 Server Version: 29.10.2
 Storage Driver: overlayfs
 Cgroup Driver: cgroupfs
 Cgroup Version: 1
 Runtimes: io.containerd.runc.v2 runc
 Default Runtime: runc
 containerd version: 4c315d1b6e22360ebab31214e9e4302f503988df
```

**How to read this output:** the first command prints the version of the `docker` command (the client) and of the engine it talks to (the server): both are 29.10.2. The `docker info` lines say how the engine stores image layers (`overlayfs`), how it limits resources (`cgroupfs`, cgroup version 1) and which program starts containers (`runc`, called through `containerd`). Each of those is explained in this doc: `overlayfs` in [section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of), cgroups in [section 4](#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget), `runc` and `containerd` in [section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc). Cgroup version 1 is what this machine happens to use; many current Linux systems use version 2, and the ideas are the same.

### Connecting back

The simple version said doc 01 adds files. The technical part shows exactly which ones, and that the Docker engine used for every later output is a real one with a known version.

---

## 2. The problem containers solve: it works on my machine

### Simple version

A program is not only its own code. It also needs a Python of the right version, the right libraries, the right settings, and sometimes a specific file in a specific place. If any of those differ between two computers, the program that worked on one computer breaks on the other. "It works on my machine" is what a developer says when that happens. Docker fixes this by packing the program **together with everything it needs** into one sealed package, so that the package behaves the same wherever it is opened.

### Real-life example

A packed lunchbox. If you make a sandwich at home and eat it at the office, it tastes the same, because the sandwich travelled with its own bread, filling and sauce. If instead you took only the recipe to the office and cooked there, the result would depend on the office kitchen: different oven, missing ingredients. A Docker image is the packed lunchbox; "install the program on the server by following the steps" is the recipe.

### Real-world use case

A team builds the FastAPI app from the other repo. On the developer's laptop it runs on Python 3.13 with FastAPI 0.168 installed. The test server has Python 3.9 and no FastAPI. The production server has a different version of a database driver. Each difference is a way for the app to fail only in one place. With Docker, the team builds one image, and that same image is run on the laptop, in the test pipeline and in production: the Python and the libraries inside it never change, because they are part of the image.

### Technical deep dive — proven for real

**1. The "different machines" problem, shown for real.** The same Python on the host and in a container, then a library that exists on the host and not in the container:

```
$ python3 --version   (on the host)
Python 3.13.18
$ docker run --rm pybase:1 python3 --version   (in a container)
Python 3.13.18

$ python3 -c "import fastapi; print(fastapi.__version__)"   (on the host)
0.168.5
$ docker run --rm pybase:1 python3 -c "import fastapi; print(fastapi.__version__)"   (in a container)
ModuleNotFoundError: No module named 'fastapi'

$ docker run --rm pybase:1 python3 -c "import sys; print(sys.path)"   (where the container looks for packages: its own folders only)
['', '/usr/local/lib/python313.zip', '/usr/local/lib/python3.13', '/usr/local/lib/python3.13/lib-dynload', '/usr/local/lib/python3.13/site-packages']
```

**How to read this output:** the two `--version` lines match on purpose, because the stand-in image was built from this machine's Python. The next two commands are the point. `fastapi` imports fine on the host and prints its version (0.168.5), but the same import inside a container fails with `ModuleNotFoundError`. The container is not a window onto the host: it starts with only what is inside its image, which here is Python's standard library and nothing else. The last line shows why: the container's Python looks only in its own folders (`/usr/local/lib/python3.13/...`), none of which contain `fastapi`.

**2. What that means for the app.** For the FastAPI app to run in a container, FastAPI has to be put into the image, with a fixed version, by an instruction in a Dockerfile (doc 02). After that, the answer to "which FastAPI does the app use?" is "the one in the image", on every machine. The container being empty by default is not a defect: it is what makes the result repeatable.

**3. The three things that vary between machines, and what Docker fixes.** The first is the **runtime** (the Python version): it is part of the image. The second is the **libraries** (FastAPI, SQLAlchemy and their versions): also part of the image. The third is the **settings** (a database address, a secret): these are deliberately not baked in. They are passed when the container is started (the `-e` option in [section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time), and `environment:` in doc 04's Compose file), which is the same idea as the `.env` file of doc 10 in the FastAPI series.

**4. What Docker does not fix.** The machine's own kernel and hardware still matter: a Linux container needs a Linux kernel to run on, and an image built for one processor family (for example x86-64) will not run on another (for example ARM) unless it was built for both. On Windows and macOS, Docker Desktop therefore runs Linux containers inside a small hidden Linux virtual machine. This was not run here: it is how Docker Desktop is documented to work.

### Connecting back

The simple version said "pack the program together with everything it needs". The run shows the other side of that sentence: a container holds only what was packed, so a library that is on the host (`fastapi`) is simply absent unless the image carries it. That is exactly why the app behaves the same everywhere.

---

## 3. A container is not a small virtual machine

### Simple version

A **virtual machine** is a whole pretend computer: it has its own operating system, with its own core (the kernel), running on top of the real computer. A **container** is not a pretend computer. It is a normal program running on the real computer's own operating system, fenced in so that it sees only its own files, its own network and its own process list. Because a container does not carry a whole operating system, it starts in a moment and is small.

### Real-life example

A block of flats against a row of separate houses. A virtual machine is a separate house: its own foundations, its own plumbing, its own electricity meter, which makes it strong and separate but expensive and slow to build. A container is a flat in the block: the foundations, plumbing and electricity (the kernel) are shared, but each flat has its own locked door and its own rooms. Flats are cheap and quick to set up, and each tenant feels they have their own place.

### Real-world use case

A server that needs to run twenty small services. With twenty virtual machines, there are twenty copies of an operating system in memory, each needing minutes to boot and gigabytes of disk. With twenty containers, there is one operating system and twenty fenced-in programs, each starting in about a second. Container platforms (Kubernetes, in docs 08 to 13) are built on exactly that cheapness.

### Technical deep dive — proven for real

![Containers against virtual machines](../diagrams/doc01_containers_vs_vms.png)

**How to read this diagram:** read each column from the bottom up. Both columns start with the same hardware and a host operating system. On the left, a hypervisor (the program that makes pretend computers) sits on top, and each virtual machine on top of it brings its **own guest operating system with its own kernel**, plus the app. On the right, the Docker engine sits directly on the host operating system, and each container is only the app plus its libraries and files: there is **one kernel**, the host's, shared by all of them. The captions at the bottom state the practical result: three kernels against one, and so minutes and gigabytes against seconds and megabytes.

**1. The proof that the kernel is shared.** A virtual machine would report its own kernel. A container reports the host's, because it has no kernel of its own:

```
$ python3 -c "import os; print(os.uname().release)"   (on the host)
6.18.44-fc-v5796
$ docker run --rm pybase:1 python3 -c "import os; print(os.uname().release)"   (in a container)
6.18.44-fc-v5796
```

**How to read this output:** `os.uname().release` is Python's way of asking for the kernel version (the shell command `uname -r` prints the same thing). The host and the container print the same one, because the container is using the host's kernel. This is also why a container cannot run a different operating system's kernel: a Linux container on a Linux host shares that Linux kernel, and a Windows laptop has to start a Linux virtual machine first to give Linux containers a kernel to share (see the end of [section 2](#2-the-problem-containers-solve-it-works-on-my-machine)).

**2. The comparison, as a table.**

| | Virtual machine | Container |
|---|---|---|
| What it contains | a whole operating system with its own kernel, plus the app | the app, its libraries and files |
| The kernel | its own | the host's, shared |
| Start time | tens of seconds to minutes (an operating system boots) | about a second (a process starts) |
| Size | gigabytes | megabytes (this doc's Python image: 120 MB) |
| Isolation | strong: a separate kernel | lighter: a shared kernel, fenced by the kernel's own features |
| Good for | running a different operating system, strong separation between tenants | many small services, repeatable deployments, fast scaling |

**3. The honest trade-off.** The shared kernel is what makes containers light, and it is also their weaker side: a bug in the kernel affects every container on the host, and a container is separated from its neighbours by rules inside that one kernel, not by a wall made of hardware. For code that must be strongly separated (running strangers' programs, for instance), sandboxed containers or virtual machines are used. Doc 05 covers what to do to make a container safer.

**4. Containers and virtual machines are not rivals.** A cloud provider's server is usually itself a virtual machine, and Docker runs happily inside it. That is the situation on most machines where containers run in production.

### Connecting back

The simple version said "a container is a normal program on the real computer's operating system". The kernel run proves the sentence: the container reports the very same kernel as the host.

---

## 4. What a container really is: a process with a limited view and a limited budget

### Simple version

Inside, a container is just **one ordinary program** (a process) that the operating system has been told to treat in two special ways. First, it is shown a **limited view**: it sees only its own files, its own network, its own list of processes and its own computer name, as if it were alone. Second, it is given a **limited budget**: a ceiling on how much memory, processor time and how many processes it may use. A limited view plus a limited budget is all a container is.

### Real-life example

A child in a play pen. The pen's walls are the limited view: the child sees only the toys inside and cannot see or touch the rest of the house. The rule "you may have three biscuits and no more" is the limited budget. The child is still an ordinary child, in the same house, under the same roof (the same kernel): the pen and the biscuit rule are the only things that make this child's situation special.

### Real-world use case

When a platform says "this service may use at most 512 MB of memory and half a processor core", it is setting the budget part of this. When a security review says "the service cannot see the other services' files or network", it is the view part. Both are set with a flag when the container starts, and both are done by the operating system's kernel, not by Docker itself: Docker only asks the kernel to do it.

### Technical deep dive — proven for real

![Namespaces and cgroups](../diagrams/doc01_namespaces_cgroups.png)

**How to read this diagram:** the big grey box is the host, which has one Linux kernel and many ordinary processes. The blue box is one container, which is one process (here, `python3 -m http.server 8000`) surrounded by four **namespaces**: the process-id namespace (it sees itself as process 1), the network namespace (its own network card and ports), the mount namespace (its own root folder `/`) and the hostname namespace (its own computer name). Namespaces limit what the process can **see**. The red box is a **cgroup** (control group): a budget with a memory limit, a processor limit and a limit on the number of processes. When the process goes over the memory limit, the kernel kills it, and Docker records exit code 137 and `OOMKilled=true`. Cgroups limit what the process can **use**.

**1. A container is a process on the host: two views of the same program.** A container is started, and the same process is looked at from inside and from outside:

```
$ docker run -d --name web -p 8000:8000 pybase:1 python3 -m http.server 8000
d0876d497dec659868e54358db9ef61dbe1d3a6d2dad2230291ac2a48d7a4a33

$ docker ps
CONTAINER ID   IMAGE      COMMAND                  STATUS         PORTS                    NAMES
d0876d497dec   pybase:1   "python3 -m http.ser…"   Up 2 seconds   0.0.0.0:8000->8000/tcp   web

$ curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/
200

$ docker logs web
172.17.0.1 - - [27/Dec/2026 10:58:26] "GET / HTTP/1.1" 200 -
```

```
$ docker top web
UID                 PID                 PPID                C                   STIME               TTY                 TIME                CMD
root                28668               28642               4                   10:58               ?                   00:00:00            python3 -m http.server 8000

$ docker exec web ps -ef   (what the container sees)
UID          PID    PPID  C STIME TTY          TIME CMD
root           1       0  4 10:58 ?        00:00:00 python3 -m http.server 8000
root           8       0 60 10:58 ?        00:00:00 ps -ef

$ ps -o pid,ppid,comm -p 28668   (what the host sees: the same process, a different number)
  PID  PPID COMMAND
28668 28642 python3
```

**How to read this output:** the first run starts a container named `web` from the `pybase:1` image, running Python's built-in web server on port 8000, then checks with `docker ps` that it is up and with `curl` that it answers (`200`). The second block is the proof. Seen from inside (`docker exec web ps -ef`), the web server is **process 1**, the first and only program in a tiny world: the other line is just the `ps` command itself, which was started to look. Seen from the host (`ps -o pid,ppid,comm -p 28668`), it is the same program, a normal process with the ordinary number **28668** and a parent process (28642). `docker top` shows the host's number too. Same process, two numbers: this is what the process-id namespace does.

**2. Namespaces, shown for real.** Linux keeps a "name tag" for each kind of namespace a process belongs to, in `/proc/self/ns`. Two processes in the same namespace carry the same number:

```
$ ls -l /proc/self/ns   (the host, a normal shell; selected rows)
mnt -> mnt:[4026531832]
net -> net:[4026531833]
pid -> pid:[4026531836]
uts -> uts:[4026531838]

$ docker exec web ls -l /proc/self/ns   (the container; same four rows)
mnt -> mnt:[4026532263]
net -> net:[4026532267]
pid -> pid:[4026532266]
uts -> uts:[4026532264]

$ hostname   (host)
vm
$ docker exec web hostname   (container)
d0876d497dec
```

**How to read this output:** the first list is a normal shell on the host. The second is a command run inside the container. Each row is one kind of namespace (`mnt` is files, `net` is network, `pid` is process ids, `uts` is the computer name), and the number in brackets is the identity of that namespace. All four numbers differ between the host and the container, which means the container's process is in its own mount, network, process-id and hostname worlds. The hostnames at the bottom show the effect: the host is called `vm`, and the container's name is its own short id (`d0876d497dec`, the first 12 characters of the container id printed by `docker run -d`).

**3. The container's own root folder.** The mount namespace gives the container its own `/`, built from the image, not the host's:

```
$ docker exec pad sh -c "echo hello > /tmp/note.txt"
$ docker exec pad sh -c "echo more > /root/second.txt"

$ docker diff pad   (A = added, C = changed)
C /tmp
A /tmp/note.txt
C /root
A /root/second.txt

$ docker rm -f pad ; docker run -d --name pad ... ; docker exec pad ls /tmp
(empty: the new container started from the image again, the old writable layer was thrown away with the old container)
```

**How to read this output:** `ls /` inside the container lists only the folders of the image (`app`, `bin`, `lib`, `usr` and so on): not the host's home folders or its other files. Two files are then written inside the container (`/tmp/note.txt` and `/root/second.txt`), and `docker diff` lists exactly what changed since the container started: `A` is added, `C` is changed. Then the container is removed and a fresh one is started from the same image: `ls /tmp` is empty, because the files lived only in the first container's own writable layer, which was deleted with it. [section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of) explains that layer.

**4. The budget: a cgroup memory limit, and what happens past it.** A container is started with a ceiling of 64 MB of memory (`--memory=64m`), first to read the limit back, then to try to use 200 MB, then to use a safe 20 MB:

```
$ docker run -d --name lim --memory=64m pybase:1 sleep 600
af002bb0e660
$ docker exec lim cat /sys/fs/cgroup/memory/memory.limit_in_bytes   (what the container sees)
67108864
$ docker inspect -f "{{.HostConfig.Memory}}" lim
67108864

$ docker run --name hog --memory=64m --memory-swap=64m pybase:1 python3 -c "x = bytearray(200*1024*1024); print(len(x))"
exit code: 137
$ docker inspect -f "OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}" hog
OOMKilled=true ExitCode=137

$ docker run --name fine --memory=64m --memory-swap=64m pybase:1 python3 -c "x = bytearray(20*1024*1024); print(len(x))"
20971520
exit code: 0
```

**How to read this output:** inside the container, the file `memory.limit_in_bytes` holds `67108864`, which is exactly 64 x 1024 x 1024 bytes: the limit is a number in the kernel's cgroup files, and Docker's `inspect` agrees. In the `hog` run, the Python program tries to allocate a 200 MB block. The kernel stops it, the container exits with **exit code 137**, and `docker inspect` says `OOMKilled=true` ("OOM" is out of memory). In the `fine` run, a 20 MB block fits in 64 MB, so the program prints its size and exits with code 0. The `--memory-swap=64m` option is there so the process cannot spill the extra memory onto disk (swap), which would hide the kill. Exit code 137 is 128 + 9, where 9 is the number of the "kill" signal (SIGKILL): you will see 137 in many "why did my container die" investigations, and memory limits are the commonest cause.

**5. The three limits you will meet most often.** `--memory=512m` caps memory. `--cpus=0.5` allows at most half a processor core's worth of time. `--pids-limit=100` caps the number of processes, which stops a runaway program from creating processes without end. All three are written into cgroup files by the kernel, as the memory one was above. The processor and process-count limits were run for real too:

```
$ docker run -d --name cpu1 --cpus=0.5 pybase:1 sleep 300
ee13accb0a01
$ docker inspect -f "NanoCpus={{.HostConfig.NanoCpus}}" cpu1
NanoCpus=500000000
$ docker exec cpu1 cat /sys/fs/cgroup/cpu/cpu.cfs_quota_us /sys/fs/cgroup/cpu/cpu.cfs_period_us   (what the container sees: the kernel budget, in microseconds)
50000
100000

$ docker run --name pid1 --pids-limit=5 pybase:1 python3 -c "..."   (start 20 sleeping processes one after another, until the kernel says no)
stopped after 4 processes: BlockingIOError [Errno 11] Resource temporarily unavailable
PidsLimit=5
```

**How to read this output:** `--cpus=0.5` is stored by Docker as `NanoCpus=500000000` (half a processor, in billionths). Inside the container, the kernel's own budget file says the container may use **50000 microseconds of processor time in every 100000-microsecond period**, which is exactly half. In the second run the container is allowed at most 5 processes (`--pids-limit=5`; the Python program itself is one of them). The program asks for 20 sleeping processes, and after **4** the kernel refuses the next one: the error `BlockingIOError ... Resource temporarily unavailable` is how a process-count limit looks to the program. The limit is the reason a runaway program cannot fill the machine with processes.

### Connecting back

The simple version said a container is one ordinary program with a limited view and a limited budget. The runs show each word: the web server is an ordinary host process (number 28668); its view is limited (four namespaces with different numbers, its own root folder, its own hostname); and its budget is limited (a 64 MB cgroup limit that, when exceeded, got the process killed with code 137 and `OOMKilled=true`).
