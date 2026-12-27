# 01 — Docker fundamentals, part 2 of 3: the parts of Docker, images and layers, and registries

This is part 2 of doc 01. Part 1 ([`01 docker fundamentals_1.md`](01%20docker%20fundamentals_1.md)) explained why containers exist, how they differ from virtual machines, and that a container is a process with a limited view (namespaces) and a limited budget (cgroups). This part answers the next three questions in order: **what are the programs that make `docker run` work** ([section 5](#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)), **what is an image made of** ([section 6](#6-images-and-layers-what-an-image-is-made-of)), and **how are images named and shared** ([section 7](#7-registries-tags-and-digests-how-images-are-named-and-shared)).

As in part 1, every output is from a real run of Docker 29.10.2, and the stand-in image `pybase:1` takes the place of `python:3.13-slim` (see [section 10](01%20docker%20fundamentals_3.md#10-how-the-output-in-this-doc-was-actually-captured)). The three commands that need Docker Hub and an account (`pull`, `login`, `push`) could not be run here, so the doc shows a **sample output from Docker's own documentation** for each, clearly labelled.

**Common questions about this part, and where each one is answered:**

- What happens, step by step, between typing `docker run` and a program starting? Who does what? → [section 5](#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)
- Is the `docker` command the thing that runs containers? What is the daemon? → [section 5](#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)
- What are containerd, the shim and runc, and why are there so many layers of software? → [section 5](#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)
- What is an image, exactly, and how is it different from a container? → [section 6](#6-images-and-layers-what-an-image-is-made-of)
- What is a layer, why do images have them, and why do two images share disk space? → [section 6](#6-images-and-layers-what-an-image-is-made-of)
- What is a Dockerfile, in one sentence, and what do `FROM`, `WORKDIR`, `COPY` and `CMD` do? → [section 6](#6-images-and-layers-what-an-image-is-made-of)
- What is a registry, a repository, a tag and a digest? What does `python:3.13-slim` mean? → [section 7](#7-registries-tags-and-digests-how-images-are-named-and-shared)
- Why is `latest` not a version, and what should be used in production? → [section 7](#7-registries-tags-and-digests-how-images-are-named-and-shared)
- For the questions that belong to the other parts, see [part 1](01%20docker%20fundamentals_1.md) and [part 3](01%20docker%20fundamentals_3.md).

---

## 5. The parts: the docker command, the daemon, containerd and runc

### Simple version

When you type `docker run`, you are not starting the program yourself. You are giving an order to a **manager** that is already running in the background (the Docker daemon, `dockerd`). The manager passes the job to a **foreman** (`containerd`), who looks after containers. The foreman hires a **worker** (`runc`) for the one job of building the fenced-in space (the namespaces and cgroups of part 1) and starting your program inside it. After that, a small **supervisor** (the shim) stays beside your program to watch it. The `docker` command you typed is only the order form.

### Real-life example

A restaurant. You (the customer) give your order to the waiter (the `docker` command). The waiter carries it to the restaurant manager (`dockerd`), who knows the menu, the stock and the bills. The manager tells the head chef (`containerd`) to get a dish made. The head chef sends a cook (`runc`) to prepare it at one station and then the cook goes back to the kitchen's other work. A runner (the shim) stays with the plate until it is served and remembers how the dish turned out. The customer never enters the kitchen.

### Real-world use case

This split matters in practice. Kubernetes (docs 08 to 13) does not need the whole Docker program: it talks to `containerd` directly, because starting containers is `containerd`'s job. And because the shim, not the daemon, stays beside each container, a container's process is not a child of the daemon. That design is what lets Docker offer a "live restore" setting, under which containers keep running while the daemon restarts (for an upgrade, say). That setting was not tried here.

### Technical deep dive — proven for real

![Docker architecture](../diagrams/doc01_docker_architecture.png)

**How to read this diagram:** follow the arrows from left to right along the top row. The `docker` command (blue) sends a request to `dockerd` (purple) over a local connection (a REST API over a socket). `dockerd` handles the things users think of as Docker: images, networks, volumes, the API. It hands the work of running a container to `containerd` (amber) using gRPC, a request-and-reply protocol between programs. `containerd` starts a shim (grey) for the container. The arrow down from the shim goes to `runc` (red), the small program that asks the kernel to create the namespaces and cgroups and then starts your process (green). The dashed registry box at the bottom is where `dockerd` pulls images from and pushes images to. The note at the bottom says that once the process is started, `runc` exits, and the shim stays as the process's parent.

**1. The `docker` command is only a client.** The command and the daemon talk through a socket (a special file used for talking between programs on one machine). A request can be made with no `docker` command at all, using `curl`:

```
$ ls -l /var/run/docker.sock   (the file the docker command talks through; the leading s means socket)
srw-rw---- root docker /var/run/docker.sock

$ curl -s --unix-socket /var/run/docker.sock http://localhost/_ping   (talking to the daemon with no docker command at all)
OK

$ curl -s --unix-socket /var/run/docker.sock http://localhost/version | python3 -c "import json,sys; d=json.load(sys.stdin); print({k:d[k] for k in (\"Version\",\"ApiVersion\",\"Os\",\"Arch\")})"
{'Version': '29.10.2', 'ApiVersion': '1.57', 'Os': 'linux', 'Arch': 'amd64'}

$ curl -s --unix-socket /var/run/docker.sock http://localhost/containers/json | python3 -c "..."   (the same list docker ps prints)
/lim pybase:1 running
/pad pybase:1 running
/web pybase:1 running
```

**How to read this output:** the `ls -l` line shows `/var/run/docker.sock` with the type letter `s`, which means socket. `curl` is a plain web client, and `--unix-socket` tells it to connect to that socket instead of to a network address. It asks `/_ping` and the daemon answers `OK`. It asks `/version` and gets back the engine version (29.10.2), the API version (1.57), and the operating system and processor (`linux`, `amd64`). It asks `/containers/json` and gets the list of containers: `lim`, `pad` and `web`, which are the same ones `docker ps` would list. So the `docker` command is a web client of a local web server, and anything that can send those requests can drive Docker. This is also why access to the socket is as powerful as being root on the machine: whoever can send these requests can start any container.

**2. The chain of programs, seen on the host.** The programs involved are ordinary processes with parents and children, and `ps` shows them:

```
$ ps -eo pid,ppid,comm,args | grep -E "dockerd|containerd|http.server" | grep -v grep
26893     1 dockerd         dockerd
26901 26893 containerd      /usr/bin/containerd --config /var/run/docker/containerd/containerd.toml
28642     1 containerd-shim /usr/bin/containerd-shim-runc-v2 -namespace moby -id d0876d497dec659868e54358db9ef
28668 28642 python3         python3 -m http.server 8000
29133     1 containerd-shim /usr/bin/containerd-shim-runc-v2 -namespace moby -id 7aad07b3951bbc5a0555e6172f12c
29224     1 containerd-shim /usr/bin/containerd-shim-runc-v2 -namespace moby -id af002bb0e66035c33d97e43151a79

(web's process is 28668: its parent is the containerd-shim, whose parent is the host's process 1, not dockerd)

$ ps -o pid,ppid,comm -p $(ps -o ppid= -p 28668)   (the shim itself)
  PID  PPID COMMAND
28642     1 containerd-shim
```

**How to read this output:** each line is `process-id parent-id program arguments`. Read it as a family tree. `dockerd` (26893) is the daemon, and in this setup it started its own `containerd` (26901, whose parent is 26893). Each running container then has a **`containerd-shim`** process (28642 for `web`, plus two more for the other containers), and the shim's parent is process 1: not `dockerd`, not `containerd`. The web server itself (`python3 -m http.server 8000`, process 28668) has the shim (28642) as its parent. `runc` does not appear in the list: it did its job (building the fence and starting the process) and exited, as the diagram's note says. The shim's parent being process 1, and not the daemon, is the design behind Docker's "live restore" setting (not tried here), under which the daemon can be restarted without stopping containers.

**3. Where the numbers came from.** The `-id d0876d497dec...` in each shim's arguments is the container's id: it is the same value that `docker run -d --name web ...` printed in [part 1](01%20docker%20fundamentals_1.md). The first 12 characters (`d0876d497dec`) are what `docker ps` shows as CONTAINER ID, and what the container itself uses as its hostname.

**4. What happens, in order, when you type `docker run -d --name web pybase:1 python3 -m http.server 8000`.** The `docker` command sends "create a container from this image" and then "start it" to `dockerd`. `dockerd` checks that the image `pybase:1` exists locally, and if it does not, pulls it from a registry ([section 7](#7-registries-tags-and-digests-how-images-are-named-and-shared)). It prepares the container's root folder: the image's read-only layers plus one new writable layer on top ([section 6](#6-images-and-layers-what-an-image-is-made-of)). It asks `containerd` to create and start the container. `containerd` starts a shim for it, and the shim runs `runc`. `runc` makes the namespaces and the cgroup, switches into the container's root folder, and starts `python3 -m http.server 8000`. `runc` exits. The shim stays. The `docker` command prints the container id and returns. Docker does not draw these steps on screen: the evidence for each one is in the outputs above (the socket, the process tree) and in [section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget).

**5. What this means on your Windows laptop.** With Docker Desktop, the `docker` command runs on Windows and talks to a `dockerd` running inside a small Linux virtual machine, so all the other parts (`containerd`, shim, `runc`, your container) are inside that virtual machine. This was not run here; it is the documented design of Docker Desktop.

### Connecting back

The simple version said the `docker` command is only an order form, the daemon is the manager, `containerd` the foreman, `runc` the worker and the shim the supervisor. The runs support each role: the order form is a web client of a socket (the `curl` run), the manager and foreman are two ordinary processes in a parent and child relation, the supervisor is the shim that sits between the process and process 1, and the worker, `runc`, is the one program missing from the list because it has already finished.

---

## 6. Images and layers: what an image is made of

### Simple version

An **image** is a read-only package: a stack of **layers**, where each layer is a set of files. When a container starts from an image, Docker puts one more layer on top, an empty one that the container can write into. Whatever the container creates or changes goes into that top layer only; the image underneath is never touched. Many containers can start from the same image at the same time, and they all share the image's layers: only their own top layers are separate.

### Real-life example

A stack of transparent sheets on an overhead projector. The bottom sheet has a printed map. The next sheet adds roads, the next adds labels. Looking down through the stack you see one combined picture. When you want to add a note, you do not write on the printed sheets (they are shared and must stay clean): you place a blank sheet on top and write there. Throw the top sheet away and the stack is as it was. Another person can use the very same printed sheets with their own blank sheet on top.

### Real-world use case

Ten services in a company all start `FROM` the same Python base image. Docker stores that base image's layers **once** on the disk, and a new service's image only adds its own small layers on top. A change to one line of the app rebuilds only the layers from that line on, which makes rebuilds fast (doc 02 measures this), and a pull of a new version of an image downloads only the layers that are new.

### Technical deep dive — proven for real

![Image layers](../diagrams/doc01_image_layers.png)

**How to read this diagram:** two containers are drawn, one from the image `app-one:1` on the left and one from `app-two:1` in the middle. Each is a stack read from the bottom up. The bottom three grey layers (`pybase:1`, `WORKDIR /app` and `COPY config.py .`) are identical in both stacks, and the purple dashes around them mark that they are the same files on disk, stored once. The fourth layer is different (blue for `COPY one.py .`, green for `COPY two.py .`). The dashed amber layer on top of each is the writable layer, which belongs to that one container only. The box on the right recalls what `docker diff` shows: only the writable layer, `A` for added and `C` for changed, and removing the container deletes that layer.

**1. Two small Dockerfiles, to make two images from the same base.** A Dockerfile is a text file of build instructions, one layer per instruction that changes files. Two were written, which differ only in the last two lines. Both start from the stand-in base `pybase:1`; in a real project the first line would be `FROM python:3.13-slim` (the line numbers are the files' own):

```
Dockerfile.one                          Dockerfile.two
1  FROM pybase:1                        1  FROM pybase:1
2  WORKDIR /app                         2  WORKDIR /app
3  COPY config.py .                     3  COPY config.py .
4  COPY one.py .                        4  COPY two.py .
5  CMD ["python3", "one.py"]            5  CMD ["python3", "two.py"]
```

**What each line does:**

- `FROM pybase:1`: start from this existing image. Everything in it becomes the bottom of the new image. (In a real project: `FROM python:3.13-slim`.)
- `WORKDIR /app`: make a folder `/app` and make it the "current folder" for the next instructions and for the running container.
- `COPY config.py .`: copy the file `config.py` from the build folder (the build context) into the current folder inside the image, which is `/app`. The `.` means "here".
- `COPY one.py .`: the same for `one.py`. This is the line that differs between the two files.
- `CMD ["python3", "one.py"]`: what to run when a container starts from this image, if no other command is given. `CMD` does not run at build time: it only records the default command.

**2. Build both images and run them, and read the history of the first.**

```
$ cat Dockerfile.one
FROM pybase:1
WORKDIR /app
COPY config.py .
COPY one.py .
CMD ["python3", "one.py"]

$ docker build -q -f Dockerfile.one -t app-one:1 .
sha256:cf78f3320844a95bdfb679c670ccb739d8fa5a09c1ed9e98d82e190519cabe35

$ docker history app-one:1
IMAGE          CREATED BY                    SIZE
cf78f3320844   CMD ["python3" "one.py"]      0B
<missing>      COPY one.py . # buildkit      12.3kB
<missing>      COPY config.py . # buildkit   12.3kB
<missing>      WORKDIR /app                  4.1kB
<missing>                                    87.6MB

$ docker run --rm app-one:1 ; docker run --rm app-two:1
app one
app two
```

**How to read this output:** the first block is the Dockerfile. `docker build -f Dockerfile.one -t app-one:1 .` builds from that file (`-f`), gives the result the name `app-one:1` (`-t`, "tag"), using the current folder (`.`) as the build context. The `-q` option that was used (quiet) makes it print only the new image's id, which is the `sha256:` line. `docker history` then lists the image's layers, **newest at the top**: `CMD` (0 bytes: it only records a setting), the two `COPY` lines (about 12 kB each, for files that are only a few bytes long), `WORKDIR /app` (4.1 kB: a layer that holds the new folder) and, at the bottom, the base image (87.6 MB) whose creating command is blank because it was imported rather than built. The last two lines show both images working: `app one` and `app two`.

**3. The layers are shared, proven by their fingerprints.** Every layer has a fingerprint, a `sha256` hash of its contents (a hash is a short value computed from the data, so that equal data gives an equal fingerprint, and different data gives a different one: doc 12 of the FastAPI series explains hashes):

```
$ docker image inspect app-one:1 --format '{{range .RootFS.Layers}}{{println .}}{{end}}'
sha256:a2d622dee1715a5bf44...
sha256:5f70bf18a086007016e...
sha256:a6a843a49969edd473c...
sha256:66f7f14527168e8ca77...

$ docker image inspect app-two:1 --format '{{range .RootFS.Layers}}{{println .}}{{end}}'
sha256:a2d622dee1715a5bf44...
sha256:5f70bf18a086007016e...
sha256:a6a843a49969edd473c...
sha256:fa5b4733c27fb722742...

$ docker image inspect pybase:1 --format '{{range .RootFS.Layers}}{{println .}}{{end}}'
sha256:a2d622dee1715a5bf44...

(the first three layer lines are identical in app-one and app-two, and the first one is pybase:1 itself: those layers are stored once on disk and shared. Only the fourth line differs, because one.py and two.py are different files)
```

**How to read this output:** each command prints the list of layer fingerprints of one image, bottom layer first, cut to the first 26 characters. `pybase:1` has one layer (`a2d622de...`). `app-one:1` and `app-two:1` each have four layers, and the first three are **the same fingerprints in both**, starting with `pybase:1`'s own: Docker recognises equal fingerprints and keeps one copy on disk. The fourth layer differs (`66f7f145...` against `fa5b4733...`) because it contains different files (`one.py` and `two.py`). So adding a second image that shares a base costs only its new layers, not the 120 MB again.

**4. The writable layer: what a running container changes.** This is the same run as [section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget) item 3, shown again because it is the proof of the writable layer. Two files are written, the diff is read, then the container is removed and replaced:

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

**How to read this output:** `A` means a file or folder was added, `C` means it was changed (a folder that now contains something new counts as changed). Only the two files written by the commands appear (`/tmp/note.txt` and `/root/second.txt`), plus their folders. Nothing from the image is listed, because the image's files were not touched. After `docker rm -f pad` and a new `docker run`, `/tmp` is empty again: the old writable layer was thrown away with the old container. **Practical rule that follows:** anything a container writes to its own file system is gone when the container is removed. Data that must survive (a database's files, uploads) is kept in a **volume** (doc 03), which is a folder stored outside the container's layers.

**5. How the layers look as one folder: overlayfs.** Docker presents the stack to the program as one normal folder using a Linux feature called an **overlay file system**: it lays the read-only layers and the writable layer on top of each other so that a file in a higher layer hides the same file in a lower one. On this engine `docker info` reported `Storage Driver: overlayfs` and `driver-type: io.containerd.snapshotter.v1`, which means `containerd` does the layer storage. That is why `ls /` inside the container shows one tidy tree.

**6. The smallest possible image: a single file.** An image does not have to contain an operating system. `FROM scratch` means "start from nothing". Here is a program in C that prints one line (compiled as a static program, that is, a program that needs no libraries from outside), and the three-line Dockerfile that puts it in an image:

```
hello.c                                                          Dockerfile
1  #include <stdio.h>                                            1  FROM scratch
2  int main(){puts("hello from inside a container");return 0;}   2  COPY hello /hello
                                                                 3  CMD ["/hello"]
```

**What each part does:** `hello.c` is the program; `hello` (compiled from it, 1.1 MB) is the only file in the image; `FROM scratch` starts from an empty image; `COPY hello /hello` puts the one file in it; `CMD ["/hello"]` makes it the default command. Running it:

```
$ docker run --rm pybase:1 echo hello from a container
hello from a container

$ docker run --rm -e GREETING=hi pybase:1 sh -c "echo $GREETING"
hi

$ docker run --rm hello-scratch   (an image with ONE file in it)
hello from inside a container
size: 1142145 bytes
```

**How to read this output:** the first two runs are ordinary (see [section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time)). The `hello-scratch` run prints the line, and `docker image inspect` says the whole image is **1,142,145 bytes**, about 1.1 MB. Compare that with 120 MB for the Python image: an image holds exactly what the program needs, and a container does not need a full operating system to run a program. A real Python app needs more than this, which is why real images start `FROM python:3.13-slim`: a slimmed-down Debian with Python already installed. Doc 02 measures the size differences between base images.

### Connecting back

The simple version said an image is a read-only stack of layers, and a container adds one writable layer on top, and that images share layers. The fingerprint run shows the sharing (three identical layer fingerprints in two images), the `docker diff` run shows the writable layer (only the two new files, gone with the container), and the `scratch` run shows how little an image has to contain.

---

## 7. Registries, tags and digests: how images are named and shared

### Simple version

A **registry** is a shelf, usually on the internet, where images are stored so that others can pick them up. **Docker Hub** is the biggest public one. To fetch an image you use its **name**, which has a **tag** after a colon, like `python:3.13-slim`: the tag says which version. A tag is a **label stuck onto an image**, and the person who owns the name can move the label to a different image later. For that reason a tag is a convenience, and the exact, unchangeable identity of an image is its **digest**, a fingerprint of its contents.

### Real-life example

A library. The registry is the library building. A repository is one shelf in it, for one title (for example `python`). A tag is the edition label on a copy ("3.13-slim"). The library may take that label off today's copy and stick it on a newer printing tomorrow, so "give me the 3.13-slim edition" can mean different books on different days. The digest is the book's ISBN printed inside the cover: it never changes, because it is computed from the contents.

### Real-world use case

A team deploys `myshop/api:latest` to production on Monday and then again on Friday. The two deployments can run different code, because `latest` was moved to a new image in between. If the Friday version has a bug, "go back to Monday's" is impossible if nobody wrote down what Monday's image was. Teams therefore tag every image with a real version (`myshop/api:2.0.1`) or with the commit it was built from, and deploy that, or deploy by digest.

### Technical deep dive — proven for real

**1. The anatomy of an image name.** A full name has up to four parts: `registry/namespace/repository:tag`, and optionally `@digest`. Most parts have a default, so short names work:

| What you type | Means | What is filled in |
|---|---|---|
| `python` | the repository `python`, official images, tag `latest` | registry `docker.io`, namespace `library`, tag `latest` |
| `python:3.13-slim` | the repository `python`, tag `3.13-slim` | registry `docker.io`, namespace `library` |
| `myshop/api:2.0.1` | namespace `myshop`, repository `api`, tag `2.0.1` | registry `docker.io` |
| `ghcr.io/myshop/api:2.0.1` | a registry other than Docker Hub (GitHub's) | nothing: the registry is stated |
| `python@sha256:<digest>` | exactly the image with this fingerprint | no tag: a digest needs none |

The defaults in the table are Docker's documented behaviour; they were not run here, because pulling needs Docker Hub, which this machine cannot reach.

**2. A tag is only a label: one image, several names.** `docker tag` adds a name to an existing image, without copying anything:

```
$ docker tag app-one:1 myshop/app-one:2.0.1
$ docker tag app-one:1 myshop/app-one:latest

$ docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}" | grep -E "REPOSITORY|app-one"
REPOSITORY       TAG       IMAGE ID       SIZE
app-one          1         cf78f3320844   120MB
myshop/app-one   2.0.1     cf78f3320844   120MB
myshop/app-one   latest    cf78f3320844   120MB

(three names, one image id: a tag is a label stuck on an image, not a copy)

$ docker rmi myshop/app-one:2.0.1
Untagged: myshop/app-one:2.0.1
$ docker images -q app-one:1 | head -1  (the image itself is still there)
cf78f3320844
```

**How to read this output:** `docker tag app-one:1 myshop/app-one:2.0.1` and the same with `:latest` add two more names. `docker images` then lists three rows (`app-one:1`, `myshop/app-one:2.0.1`, `myshop/app-one:latest`) that all show the **same IMAGE ID** (`cf78f3320844`) and the same size: three labels on one image. `docker rmi myshop/app-one:2.0.1` removes only that label (the message says `Untagged`); the image is still there, because the other names still point at it.

**3. `latest` is not a version: moving a tag, for real.** The tag `latest` is moved from one image to another, and the same command is run before and after:

```
$ docker image inspect app-one:1 --format "cmd={{.Config.Cmd}}  workdir={{.Config.WorkingDir}}  env={{.Config.Env}}"
cmd=[python3 one.py]  workdir=/app  env=[PATH=/usr/local/bin:/usr/bin]

$ docker image inspect app-one:1 --format "{{.Id}}"   (the image id: a fingerprint of the image config)
sha256:cf78f3320844a95bdfb679c670ccb739d8fa5a09c1ed9e98d82e190519cabe35

--- a tag can be moved: latest is only a label ---
$ docker tag app-one:1 myshop/app-one:latest
$ docker run --rm myshop/app-one:latest
app one
$ docker tag app-two:1 myshop/app-one:latest   (same name, a different image)
$ docker run --rm myshop/app-one:latest
app two

$ docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.ID}}" | grep -E "REPOSITORY|app-"
REPOSITORY       TAG       IMAGE ID
app-two          1         3daa0bf38edf
myshop/app-one   latest    3daa0bf38edf
app-one          1         cf78f3320844
```

**How to read this output:** the first command shows that an image's details (its default command, working folder and environment) are part of it, and its id (`sha256:cf78f332...`) is a fingerprint of that configuration. Then `latest` is pointed at `app-one:1` and run: it prints `app one`. Then the **same name** is pointed at `app-two:1` (`docker tag app-two:1 myshop/app-one:latest`) and run again with the identical command: it prints `app two`. The last table shows the cause: `myshop/app-one:latest` now has the id `3daa0bf38edf`, the id of `app-two`. Nothing in the name changed, and the program that ran is different. That is why production deployments should not use `latest`, and why teams give each build a unique tag.

**4. The digest is the safe name.** A tag can be moved; a digest cannot, because it is computed from the image's contents, and a different image has a different digest. A registry reports the digest when an image is pulled or pushed (`docker pull python:3.13-slim` ends with a `Digest: sha256:...` line), and `image@sha256:...` always means exactly that image. The images in this doc live only on this machine, so they have no registry digest; what does exist locally is the image id shown above, which is the same kind of fingerprint.

**5. Pulling, logging in, tagging and pushing.** These four commands need Docker Hub and a Docker Hub account, which the machine used here cannot reach, so **none of them was run here**. In place of captured output, each one below has a **sample output taken from Docker's own documentation**, labelled as such. The names, digests and layer ids in a sample belong to the documentation's own example, so they will be different on your machine: what a sample is for is to show the **shape** of the output and what each line means. The commands to type are these:

```
docker pull python:3.13-slim                       # download the image from Docker Hub
docker images python                               # list it: repository, tag, id, size
docker login                                       # sign in to Docker Hub
docker tag app-one:1 YOURNAME/app-one:2.0.1        # give it a name that starts with your Docker Hub user name
docker push YOURNAME/app-one:2.0.1                 # upload it
```

**What each command does:** `docker pull` downloads an image and its layers (and skips layers you already have, which is the layer sharing of [section 6](#6-images-and-layers-what-an-image-is-made-of) at work). `docker images python` lists what you now have, in the same table shape as the real `docker images` output in item 2 above. `docker login` stores your credentials so that `push` is allowed. `docker tag` renames for upload: a push goes to the registry named by the image's name, and on Docker Hub the namespace must be your own user name (item 2 shows `docker tag` for real). `docker push` uploads only the layers the registry does not already have. Doc 17 (Artifactory) covers a registry you run inside a company.

**5a. `docker pull`: sample from Docker's documentation, not run here.** The source is the [docker image pull reference](https://docs.docker.com/reference/cli/docker/image/pull/), which pulls `debian`:

```
$ docker pull debian
Using default tag: latest
latest: Pulling from library/debian
e756f3fdd6a3: Pull complete
Digest: sha256:3f1d6c17773a45c97bd8f158d665c9709d7b29ed7917ac934086ad96f92e4510
Status: Downloaded newer image for debian:latest
docker.io/library/debian:latest
```

**How to read this sample, line by line:**

- `Using default tag: latest`: no tag was typed, so Docker used `latest` (the default from the table in item 1). With `python:3.13-slim` this line does not appear, because you gave a tag.
- `latest: Pulling from library/debian`: the tag, then the repository it comes from. `library` is the namespace of Docker's official images, filled in by default (item 1).
- `e756f3fdd6a3: Pull complete`: one line per layer. The first 12 characters of the layer's fingerprint, then the state. `Pull complete` means this layer was downloaded. A layer you already have prints `Already exists` instead (a sample of this appears in the Docker docs' own `node` example), which is the layer sharing from [section 6](#6-images-and-layers-what-an-image-is-made-of). This sample image has one layer; `python:3.13-slim` will have several, with other ids.
- `Digest: sha256:3f1d6c...`: the digest of the image, the fixed fingerprint from item 4. This is the line to copy if you want to pin the exact image, as `debian@sha256:3f1d6c...`.
- `Status: Downloaded newer image for debian:latest`: the result. If you already had that exact image, the status says the image is up to date.
- `docker.io/library/debian:latest`: the full name Docker used, with every default filled in (registry `docker.io`, namespace `library`, tag `latest`).

**5b. `docker login`: sample from Docker's documentation, not run here.** The source is the Docker Hub guide [Share your image on Docker Hub](https://docs.docker.com/learn/content/share-your-image-on-docker-hub/). By default the command signs you in through your browser:

```
$ docker login
USING WEB-BASED LOGIN

i Info -> To sign in with credentials on the command line, use 'docker login -u <username>'

Your one-time device confirmation code is: WDHB-QCXP
Press ENTER to open your browser or submit your device code here: https://login.docker.com/activate

Waiting for authentication in the browser...
Login Succeeded
```

**How to read this sample, line by line:**

- `USING WEB-BASED LOGIN`: Docker is not asking for a password in the terminal. It sends you to the browser, so your password is typed on the website, not into the command.
- The `Info` line says the other way exists: `docker login -u YOURNAME` asks for your user name and then for a password or an access token in the terminal.
- `Your one-time device confirmation code is: ...`: a short code, valid once, that links the terminal to the browser session. The code in this sample is the documentation's own example, and yours will differ.
- `Press ENTER to open your browser ...`: pressing Enter opens the page, where you sign in and confirm the code.
- `Waiting for authentication in the browser...`: the command waits until you have finished there.
- `Login Succeeded`: you are signed in. Docker stores the credential (in the operating system's credential store if Docker Desktop manages it, as the [docker login reference](https://docs.docker.com/reference/cli/docker/login/) describes), so you sign in once per machine and not before every push.

**5c. `docker push`: sample from Docker's documentation, not run here.** The source is the [Docker Hub quickstart](https://docs.docker.com/docker-hub/quickstart/) (shortened here: the middle `Mounted` lines are cut, marked with `...`):

```
$ docker push mobyismyname/nginx-custom
Using default tag: latest
The push refers to repository [docker.io/mobyismyname/nginx-custom]
d0e011850342: Pushed
e4e9e9ad93c2: Mounted from library/nginx
6ac729401225: Mounted from library/nginx
...
98b5f35ea9d3: Mounted from library/nginx
latest: digest: sha256:7f5223ae866e725a7f86b856c30edd3b86f60d76694df81d90b08918d8de1e3f size: 1985
```

**How to read this sample, line by line:**

- `Using default tag: latest`: the command had no tag after the name, so `latest` was pushed.
- `The push refers to repository [docker.io/mobyismyname/nginx-custom]`: where the image is going: registry `docker.io`, then your namespace (`mobyismyname` is the documentation's example user name) and the repository. This is why the name of an image decides where it goes ([section 7](#7-registries-tags-and-digests-how-images-are-named-and-shared), item 1).
- `d0e011850342: Pushed`: a layer that the registry did not have, uploaded now. In this sample it is the only new layer.
- `e4e9e9ad93c2: Mounted from library/nginx`: a layer that the registry **already has** because it belongs to the public `nginx` image the example was built on, so nothing is uploaded: it is only linked into your repository. This is layer sharing, from [section 6](#6-images-and-layers-what-an-image-is-made-of), applied to uploads, and it is why pushing a small change is fast.
- `latest: digest: sha256:7f5223... size: 1985`: the tag that now points at this image, the **digest** of what was uploaded (the fingerprint from item 4), and `size`, which is the size of the image's manifest (the small description file that lists its layers), not the size of the image. A registry hands you this digest at the end of every push, and it is what you pin to deploy exactly this image.

If `docker push` ends with `requested access to the resource is denied`, the two usual causes are that you have not logged in, or that the image name does not start with your Docker Hub user name (the [Docker documentation](https://docs.docker.com/get-started/docker-concepts/building-images/build-tag-and-publish-an-image.md) names both as the thing to check).

**6. What to use in production.** A specific version tag for base images (`python:3.13-slim`, not `python:latest`), a unique tag for your own images (the version number or the commit id), and for the highest safety the digest.

### Connecting back

The simple version said a tag is a label the owner can move and a digest is the unchangeable identity. The run proves the first half: the same name, `myshop/app-one:latest`, ran `app one` and then `app two` after one `docker tag` command. The second half is the reason digests exist: a fingerprint of the contents cannot be moved, because changing the contents changes the fingerprint.
