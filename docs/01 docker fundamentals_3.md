# 01 — Docker fundamentals, part 3 of 3: the everyday commands, the life of a container, how this doc was captured, and the questions

This is part 3 of doc 01. Part 1 ([`01 docker fundamentals_1.md`](01%20docker%20fundamentals_1.md)) explained what a container is, and part 2 ([`01 docker fundamentals_2.md`](01%20docker%20fundamentals_2.md)) explained the programs behind `docker run`, images and layers, and registries. This part is the practical one: the commands you will type every day, one at a time and from zero ([section 8](#8-the-everyday-commands-one-at-a-time)); the states a container goes through and what `docker stop` really does ([section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)); an account of what was run for real here and what is left for you to run ([section 10](#10-how-the-output-in-this-doc-was-actually-captured)); and the interview and practice questions ([section 11](#11-interview-questions-and-practice-questions)).

As before, every output is from a real run of Docker 29.10.2, with the stand-in image `pybase:1` in place of `python:3.13-slim`.

**Common questions about this part, and where each one is answered:**

- What do `run`, `ps`, `logs`, `exec`, `cp`, `stats`, `inspect`, `stop`, `start`, `rm`, `images`, `rmi` each do, and with which options? → [section 8](#8-the-everyday-commands-one-at-a-time)
- What do `-d`, `--name`, `--rm`, `-p` and `-e` mean in `docker run`? → [section 8](#8-the-everyday-commands-one-at-a-time)
- How do I get a shell inside a container, and how do I copy files in and out? → [section 8](#8-the-everyday-commands-one-at-a-time)
- What are a container's states, and which command moves it from one to another? → [section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)
- What do exit codes 0, 1 and 137 mean, and why does `docker stop` sometimes take ten seconds? → [section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)
- Why do programs in containers need to handle SIGTERM? → [section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)
- What did this doc run for real, what is the stand-in image made of, and what must I run myself? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the solved practice questions? → [section 11](#11-interview-questions-and-practice-questions)
- Does a container hold an image, or an image hold a container? How do the two relate, and where do they come back in the Kubernetes, Jenkins and Artifactory docs? → [section 12](#12-image-and-container-how-the-two-relate-and-where-they-come-back-in-the-rest-of-the-series)
- Is Docker the image? What are the PID, NET, MNT and UTS walls and the budget of a container, what is a process, and is an app such as Claude Desktop a process? → [section 13](#13-a-container-is-a-process-with-walls-and-a-budget-what-that-means-and-is-an-app-on-your-computer-a-process-too)
- What is a process tree, and why does it matter for a container (stopping, orphans, zombies)? → [section 14](#14-what-is-a-process-tree-and-why-does-it-matter-for-containers)

---

## 8. The everyday commands, one at a time

### Simple version

Nearly everything you do with Docker is a handful of verbs. `run` starts a new container. `ps` lists them. `logs` shows what a container has printed. `exec` runs one more command inside a container that is already running, for looking around. `cp` copies a file in or out. `stop`, `start` and `rm` switch a container off, on again, and throw it away. `images` and `rmi` list and remove images. Each verb has a few options, and a short list of them covers most of the daily work.

### Real-life example

A remote-control car. `run` is putting the car on the floor and switching it on. `ps` is looking at which cars are on the floor. `logs` is the car's little diary. `exec` is reaching in to press one more button while it drives. `stop` is switching it off, `start` is switching it on again with all the same settings, and `rm` is putting it back in the box for good.

### Real-world use case

When a service misbehaves in production, the first minutes go like this: `docker ps` to see whether the container is up, `docker logs` to read what it printed, `docker exec` to look at a file inside it, `docker stats` to see whether it is eating memory, `docker inspect` to read how it was started. All of those are in this section, and each was run for real.

### Technical deep dive — proven for real

**1. `docker run`: start a new container, and the options that matter.** `docker run [options] image [command]` creates a container from an image and starts it. The options used in this doc:

| Option | Meaning |
|---|---|
| `-d` | detached: run in the background and print the container id, instead of staying attached to the terminal |
| `--name web` | give the container a name you choose; otherwise Docker invents one like `quirky_turing` |
| `--rm` | remove the container automatically when its program ends |
| `-p 8000:8000` | publish a port: **host port first, then container port**. A request to port 8000 on the host is passed to port 8000 inside |
| `-e GREETING=hi` | set an environment variable inside the container |
| `--memory=64m` | the memory ceiling ([part 1, section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)) |
| `image` and what follows | the image to start from, then (optionally) a command that replaces the image's default `CMD` |

The first run starts a web container, lists it, calls it, and reads its log:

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

**How to read this output:** `docker run -d --name web -p 8000:8000 pybase:1 python3 -m http.server 8000` prints the new container's full id (64 characters) and returns at once, because of `-d`. The part after the image name, `python3 -m http.server 8000`, is the command to run inside: it replaces the image's default `python3`. `docker ps` lists the running containers: the CONTAINER ID is the first 12 characters of the full id, IMAGE is what it was started from, COMMAND is what is running (cut short with `…`), STATUS says how long it has been up, PORTS shows the published port (`0.0.0.0:8000->8000/tcp` means "any address on the host, port 8000, goes to port 8000 in the container"), and NAMES is the name. `curl` from the host reaches the server through that published port and gets status `200`. `docker logs web` prints what the container's program wrote to its output: here, the web server's own line for the request just made.

**2. `docker run --rm` and `-e`: short-lived containers.** A container does not have to be a server. It can run one command and go away:

```
$ docker run --rm pybase:1 echo hello from a container
hello from a container

$ docker run --rm -e GREETING=hi pybase:1 sh -c "echo $GREETING"
hi

$ docker run --rm hello-scratch   (an image with ONE file in it)
hello from inside a container
size: 1142145 bytes
```

**How to read this output:** the first command runs `echo` inside a fresh container, prints the text, and the container is removed straight away (`--rm`). The second sets an environment variable with `-e GREETING=hi` and the program inside reads it: it prints `hi`. (In that command the `$GREETING` is inside single quotes so that it is the container's shell, not the host's, that fills it in.) This is how settings reach a program in a container ([section 2](01%20docker%20fundamentals_1.md#2-the-problem-containers-solve-it-works-on-my-machine) item 3). The third is the one-file image from part 2.

**3. `exec`, `cp`, `stats`, `inspect` and `logs` on a running container.**

```
$ docker exec web ls /app   (before: the folder is empty)
(no output: empty)
$ docker cp /tmp/host_note.txt web:/app/note.txt
$ docker exec web ls /app
note.txt
$ docker exec web cat /app/note.txt
from the host
$ curl -s http://127.0.0.1:8000/app/note.txt   (the web server serves the folder it started in, which is /, so the file is at /app/note.txt)
from the host

$ docker cp web:/app/note.txt /tmp/back.txt ; cat /tmp/back.txt
from the host

$ docker stats --no-stream web
NAME      CPU %     MEM USAGE / LIMIT     PIDS
web       0.01%     15.54MiB / 7.836GiB   1

$ docker inspect -f "{{.State.Status}} {{.Config.Cmd}} {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" web
running [python3 -m http.server 8000] 172.17.0.2

$ docker logs --tail 2 web
172.17.0.1 - - [27/Dec/2026 11:00:22] "GET /app/note.txt HTTP/1.1" 200 -
172.17.0.1 - - [27/Dec/2026 11:00:34] "GET /app/note.txt HTTP/1.1" 200 -
```

**How to read this output:**

- `docker exec web ls /app` runs one more command **inside the already running** container `web` (the folder is empty at first, so there is no output). This is how you look around inside a container; running `docker exec -it web sh` instead gives you an interactive shell (see item 5).
- `docker cp /tmp/host_note.txt web:/app/note.txt` copies a file from the host **into** the container (`container:path` names a place inside it). `docker exec web ls /app` and `cat` show that it arrived. `curl` shows that the web server inside serves it, at `/app/note.txt` because the server's folder is `/`. The last `docker cp` goes the other way, out to the host, and the file's text is the same.
- `docker stats --no-stream web` prints one reading of the container's use of resources: CPU about 0.01 %, memory 15.54 MiB out of the 7.836 GiB the machine has (no limit was set on this container, so the limit shown is the whole machine's), and 1 process.
- `docker inspect -f '...' web` prints chosen facts out of the container's full description (the `-f` is a template; plain `docker inspect web` prints everything, as JSON). Here it printed the state (`running`), the command (`[python3 -m http.server 8000]`) and the container's address on Docker's internal network (`172.17.0.2`).
- `docker logs --tail 2 web` prints only the last two lines of the log.

**4. Stop, start, remove: the container's life.** These three have their own section, because the order matters and each one has a gotcha: [section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) runs them all.

**5. An interactive shell: `-it`, for real.** `docker run -it IMAGE sh` starts a container with a shell you can type into (`-i` keeps the input open and `-t` gives it a terminal, so the shell behaves as it does in a normal window). The session used here has no keyboard, so a terminal was **simulated** with the `script` program, which gives a command a real terminal and lets lines be typed into it. What is shown is what appeared:

```
$ docker run -it --rm pybase:1 sh   (a terminal was simulated with the script program; hostname, id and exit were typed in at the prompt)
# hostname
ecc486b84855
# id
uid=0(root) gid=0(root) groups=0(root)
# exit
```

```
$ docker exec -it web2 sh   (a shell inside the already running container; ps and exit typed in)
# ps -ef
UID          PID    PPID  C STIME TTY          TIME CMD
root           1       0  1 11:24 ?        00:00:00 python3 -m http.server 8000
root          11       0  3 11:24 pts/0    00:00:00 sh
root          17      11  0 11:24 pts/0    00:00:00 ps -ef
# exit
```

**How to read this output:** in the first block, the `#` is the shell's prompt, waiting for a command. `hostname` was typed and printed `ecc486b84855`, which is the container's own id (the first 12 characters: the container's name for itself, from [part 1, section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)). `id` was typed and printed that you are `root` inside (user 0): by default the process in a container runs as root unless the image says otherwise (doc 05 returns to why that matters). `exit` leaves the shell, which was the container's only program, so the container stops, and `--rm` then removes it. In the second block, `docker exec -it web2 sh` opens a shell **inside a container that is already running** (the web server container of this run). `ps -ef` inside it lists three things: the web server as process **1**, the new shell as process 11, and the `ps` command itself as process 17, whose parent is the shell. Typing `exit` closes only the shell: the web server keeps running, which is the difference between `run` (a new container) and `exec` (one more program in an existing container). On your machine the prompt will look like `root@3f2a9c1b7d4e:/#` if you use `bash` in the `python:3.13-slim` image, because that image has `bash`; the stand-in image has only `sh`.

**6. Images: list, add a name, remove.** `docker images` lists images, `docker tag` adds a name, `docker rmi` removes a name (and the image, when its last name goes). These were run in [section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared) (item 2), where the output is shown.

**7. The quick reference.**

| To do this | Type this |
|---|---|
| start a container in the background | `docker run -d --name NAME IMAGE` |
| run one command and clean up | `docker run --rm IMAGE COMMAND` |
| list running containers / all containers | `docker ps` / `docker ps -a` |
| read a container's output / follow it live | `docker logs NAME` / `docker logs -f NAME` |
| run a command inside a running container | `docker exec NAME COMMAND` |
| copy a file in / out | `docker cp FILE NAME:PATH` / `docker cp NAME:PATH FILE` |
| see resource use | `docker stats --no-stream NAME` |
| read how it was started | `docker inspect NAME` |
| stop / start / remove | `docker stop NAME` / `docker start NAME` / `docker rm NAME` |
| list / remove images | `docker images` / `docker rmi IMAGE` |

**8. `docker logs -f`: following a log live, for real.** `docker logs` prints what is there and returns. `docker logs -f` (follow) prints what is there and then **stays open**, printing each new line as it appears, until you press Ctrl+C. It was run with a six-second time limit standing in for Ctrl+C, while a second terminal sent three requests one second apart:

```
$ docker logs -f web2   (in one terminal; it stays open and waits)
$ curl http://127.0.0.1:8001/   (in a second terminal, three times, one second apart)
172.17.0.1 - - [27/Dec/2026 11:24:30] "GET / HTTP/1.1" 200 -
172.17.0.1 - - [27/Dec/2026 11:24:31] "GET / HTTP/1.1" 200 -
172.17.0.1 - - [27/Dec/2026 11:24:32] "GET / HTTP/1.1" 200 -
(the command was still running when it was stopped after 6 seconds, as pressing Ctrl+C would stop it)
```

**How to read this output:** the first two lines are the two commands, each in its own terminal in real use. The three log lines appeared **one per second, as the requests arrived**, while the `logs -f` command waited in between: that waiting is the difference from plain `docker logs`. The last line says the command had not finished by itself and was stopped: it never would have, until interrupted. This is the command to leave running in a spare terminal while you test an app.

### Connecting back

The simple version said a handful of verbs cover the daily work. The runs show each one working on a real container, and the container's own evidence agrees: the web server's log line appears for the request that `curl` made, and the file copied in is both listed by `ls` and served by the web server.

---

## 9. The life of a container: states, exit codes and what stop really does

### Simple version

A container is not simply "on" or "off". It goes through states: **created** (made, not started), **running**, **paused** (frozen), **exited** (its program has ended) and finally **removed**. A container whose program has ended is still there, with its exit code and its files, until you remove it. The exit code is a number the program leaves behind that says how it ended: 0 means it finished normally, and anything else means something went wrong.

### Real-life example

An employee's contract. Hired but not started (created). Working (running). On leave (paused). Left the company (exited): the file stays in the cabinet with the reason for leaving written on it (the exit code), and the person can be called back (start). Only when the file is shredded (removed) is it all gone.

### Real-world use case

When a container "keeps dying", the exit code is the first clue. Exit code 1 usually means the program raised an error. Exit code 137 means it was killed from outside: most often for using too much memory, or because it did not stop in time when asked. Knowing this turns "my container died" into a direct question: which of those was it?

### Technical deep dive — proven for real

![The container lifecycle](../diagrams/doc01_container_lifecycle.png)

**How to read this diagram:** each box is a state and each arrow is a command that moves the container from one state to another. `docker create` makes a container in the **created** state (grey). `docker start` moves it to **running** (green). From running, `docker pause` freezes it (**paused**, amber) and `docker unpause` thaws it. The two vertical arrows connect running and **exited** (red): `docker stop`, or the program ending by itself, moves a container down to exited, and `docker start` brings it back up. `docker rm` moves it from exited to **removed**, which deletes its writable layer. The line at the bottom adds that `docker run` is `create` and `start` in one command, and that `docker stop` sends a polite request first and a kill after ten seconds.

**1. Every state, walked through for real.**

```
$ docker create --name life pybase:1 sleep 600
3be87fcc816f
$ docker ps -a --filter name=life
NAMES     STATUS
life      Created
$ docker inspect -f "{{.State.Status}}" life
created

$ docker start life
life
state: running

$ docker pause life
life
state: paused (paused=true)
$ docker unpause life
life
state: running

$ docker stop life
life
real 10.12
user 0.02
sys 0.00
state: exited  exit code: 137

$ docker start life   (a stopped container starts again, with its writable layer intact)
life
state: running

$ docker rm life  (refused while running)
Error response from daemon: cannot remove container "life": container is running: stop the container before removing or force remove
$ docker rm -f life
life

$ docker run --rm pybase:1 python3 -c "print(1/0)"   (the process crashes)
          ~^~
ZeroDivisionError: division by zero
state: exited  exit code: 1
```

**How to read this output:**

- `docker create` makes the container and prints its id, but does not start it: the state is `Created`.
- `docker start` makes it `running`. `docker pause` freezes it (`paused`, and `Paused=true`): its process is still in memory, but the kernel gives it no processor time. `docker unpause` returns it to `running`.
- `docker stop life` takes **10.12 seconds** (the `real` line) and ends with `exited` and exit code **137**. Why it took that long is the next item.
- `docker start life` brings the stopped container back: it is `running` again, and it is the same container, with the same writable layer.
- `docker rm life` is **refused** while it runs: the error says to stop it first, or to force it. `docker rm -f life` stops it and removes it.
- The last run starts a container whose program crashes (`print(1/0)` raises `ZeroDivisionError`). It does not stay up: its state is `exited` and its exit code is **1**, Python's usual code for an uncaught error. It is then removed.

**2. What `docker stop` really does, and why it took ten seconds.** `docker stop` does not kill at once. It sends the program the signal **SIGTERM** (a polite "please finish up"), waits ten seconds, and if the program is still there, sends **SIGKILL**, which cannot be refused. A program that handles SIGTERM can exit straight away. One more fact decides what happens next: the first process of a container is process 1 of its namespace ([part 1, section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)), and for process 1, Linux does not apply the usual default action to a signal the program has not set up a handler for. A plain program with no handler therefore **ignores** SIGTERM when it is the container's first process, and only the SIGKILL ten seconds later ends it. Two programs, side by side:

```
$ docker run -d --name slow pybase:1 python3 -c "import time; time.sleep(600)"   (a program with no signal handling)
614a52c012c1
$ time docker stop slow
slow
took 10.2 seconds
exit code: 137

$ docker run -d --name quick pybase:1 python3 -c "import signal,time,sys; signal.signal(signal.SIGTERM, lambda s,f: sys.exit(0)); time.sleep(600)"   (a program that handles SIGTERM)
aa6033ab1a0f
$ time docker stop quick
quick
took 0.1 seconds
exit code: 0

$ docker stop -t 2 on a container that ignores SIGTERM (waits only 2 seconds)
slow2
took 2.1 seconds
exit code: 137
```

**How to read this output:** the first program is `time.sleep(600)` with no signal handling. `docker stop slow` takes **10.2 seconds** and the exit code is **137**: it ignored SIGTERM and was killed by SIGKILL. The second program registers a SIGTERM handler (`signal.signal(signal.SIGTERM, ...)`) that exits cleanly. `docker stop quick` takes **0.1 seconds** and the exit code is **0**: it received the polite request and left by itself. The third run shows the option `-t 2`, which shortens the wait before the kill from ten seconds to two: **2.1 seconds**, exit code 137 again.

**3. Why this matters for real applications.** A web server in a container that ignores SIGTERM is killed abruptly after ten seconds on every deployment, which can cut off requests in progress and stops database connections without closing them. An application that handles SIGTERM (finishing the current requests, closing connections, then exiting) stops in a moment and with code 0. FastAPI served by `uvicorn` handles the signal in this way (not run here); the point of this item is why handling matters, and docs 02 and 04 return to it when the real `CMD` is written.

**4. The exit codes you will meet.**

| Code | Meaning | Seen in this doc |
|---|---|---|
| 0 | the program finished normally | the `quick` container and the `fine` run in part 1 |
| 1 | the program raised an error or returned a failure | the `1/0` crash above |
| 137 | killed by SIGKILL (128 + 9): out of memory, or a `stop` that ran out of patience | the `hog` run in part 1, the `slow` container above |
| 143 | ended by SIGTERM (128 + 15) | not captured here |

A code above 128 means "killed by signal number (code - 128)": 137 is 128 + 9, and 143 would be 128 + 15. The 143 row is the same rule applied to signal 15; it was not run here.

### Connecting back

The simple version said a container goes through created, running, paused, exited and removed, and that the exit code says how it ended. The first run walks through every state with the command that moves it. The second shows what the exit code tells: 0 for a clean exit, 1 for a crash, 137 for a kill, and the ten-second wait explains why a container that ignores SIGTERM always ends with 137.

---

## 10. How the output in this doc was actually captured

### Simple version

Everything in this doc that shows a command and its output was actually typed and run, and the output pasted exactly as printed. The one difference from your laptop is the base image: the machine used here could not download images from Docker Hub, so a stand-in image was built locally. The three commands that need Docker Hub and an account (`pull`, `login`, `push`) could not be run here, so the doc shows a sample output from Docker's own documentation for each, labelled as a sample. Everything else that looked impossible at first (a keyboard session, a command that never ends) was run for real with a simulated terminal and a time limit.

### Real-life example

A recipe tested in a different kitchen. The cook could not buy the usual brand of flour, so used a plain flour from the cupboard, and wrote that down: "tested with plain flour instead of brand X; the steps are the same". A reader can trust the steps and knows exactly what to swap.

### Real-world use case

In a real team, "how was this tested?" is a normal question to ask of a tutorial or a pull request, and the honest answer names what was real and what was substituted. The same habit protects you in an interview: you can say precisely what you have run yourself.

### Technical deep dive — proven for real

**1. The environment.** The runs were made on a Linux machine with the Docker engine 29.10.2 (client and server the same version), with `overlayfs` storage, `runc` as the runtime, and cgroup version 1 (see the first output in [section 1](01%20docker%20fundamentals_1.md#1-what-doc-01-adds-and-where-it-lives-the-folder-after-doc-01)). The Docker daemon was started by hand for the session and stopped at the end.

**2. The stand-in image `pybase:1`.** Docker Hub could not be reached from this machine (a pull of an image was refused by the network proxy, and no other route was tried), so `docker pull python:3.13-slim` was impossible. Instead an image was built from the Python 3.13 already installed on the machine: its standard library (without any extra packages), a few small programs (`sh`, `ls`, `cat`, `ps` and similar) and the shared libraries they need were copied into a folder, and the folder was turned into an image with `docker import`, with `python3` as the default command. What it looks like:

```
$ docker image inspect pybase:1 --format "env={{.Config.Env}}  cmd={{.Config.Cmd}}  size={{.Size}}"
env=[PATH=/usr/local/bin:/usr/bin]  cmd=[python3]  size=119742037

$ docker history pybase:1 --format "{{.CreatedBy}} | {{.Size}}"
 | 87.6MB

$ docker run --rm pybase:1 python3 -c "import sys,ssl,sqlite3,json,asyncio,http.server; print(sys.version.split()[0], \"ok\")"
3.13.18 ok

$ docker run --rm pybase:1 ls /bin /usr/bin | tr "\n" " "   (what programs the stand-in image has)
/bin: bin  /usr/bin: cat cp date echo env grep head hostname id ls mkdir mount ps rm sed sh sleep tail wc 
```

**How to read this output:** the image's default command is `python3`, its `PATH` is `/usr/local/bin:/usr/bin`, and `docker images` reports its size as 120 MB. `docker history` shows that it has one layer, with no creating command (it was imported, not built from a Dockerfile). The check line shows that the standard library pieces most programs need (`ssl`, `sqlite3`, `json`, `asyncio`, `http.server`) import correctly in Python 3.13.18. The last command lists the few programs in the image. A note on honesty: `docker images` shows the whole image as 120 MB while `docker history` shows its single layer as 87.6 MB. Both are what this engine printed, and the two figures come from different bookkeeping in it; they were not reconciled, so the diagrams quote the layer figure (87.6 MB) where they talk about the layer, and the text quotes 120 MB where it talks about the image. The `rm` file in the list is present but does not run in this stand-in (an attempt to use it failed), which is why the one cleanup that needed a delete inside a container was done with a Python call instead.

**3. What this stand-in changes, and what it does not.** What a real `python:3.13-slim` adds is a full (slim) Debian system, `pip` and a larger set of tools. For every concept in doc 01, namespaces, cgroups, layers, tags, the lifecycle, the stand-in behaves identically, because those are features of the engine and the kernel, not of the Python image. Doc 02 (Dockerfiles) will need a real `pip install`, and its plan for that is in [the devops roadmap](devops%20roadmap.md).

**4. What was not run for real, and what was run in a special way.**

| Command or topic | Why not run | Where it appears |
|---|---|---|
| `docker pull`, `docker login`, `docker push` | need Docker Hub and an account: **sample outputs from Docker's documentation are shown instead, labelled as samples** | [section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared), items 5a, 5b and 5c |
| `docker run -it` and `docker exec -it` | no keyboard here: run for real inside a **simulated terminal** (the `script` program), with the typed lines listed | [section 8](#8-the-everyday-commands-one-at-a-time), item 5 |
| `docker logs -f` | never ends by itself: run for real with a **six-second time limit** in place of Ctrl+C | [section 8](#8-the-everyday-commands-one-at-a-time), item 8 |
| `--cpus` and `--pids-limit` | run for real | [part 1, section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget), item 5 |
| Docker Desktop on Windows | not the machine used here | [section 2](01%20docker%20fundamentals_1.md#2-the-problem-containers-solve-it-works-on-my-machine), item 4; [section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc), item 5 |
| exit code 143 | not captured | [section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does), item 4 |

**5. The proofs, in one line each.** The kernel is shared (same kernel version on host and container). A container is a host process (the host numbers it 28668 and the container sees process 1). A container has its own namespaces (four different numbers). A memory limit is enforced by the kernel (killed, exit 137, `OOMKilled=true`). Layers are shared (three identical fingerprints in two images). A tag is only a label (the same name ran two different programs). `docker stop` ends a container that ignores SIGTERM only after ten seconds (10.2 s against 0.1 s).

### Connecting back

The simple version said everything shown was really run, apart from a stand-in base image and three commands that show documentation samples. This section lists the stand-in's makeup and each thing that was not run for real, so no output in the doc is guessed: a sample is always labelled as one and linked to its source.

---

## 11. Interview questions and practice questions

### Simple version

Two kinds of questions. **Interview questions** are the ones an interviewer is likely to ask about this material, with short answers you could say aloud. **Practice questions** are small exercises, each solved with real commands and real output in the practice file `practice/01 docker fundamentals.sh`.

### Real-life example

Revision before an exam: first the questions you might be asked, with model answers to check yourself against; then past-paper exercises you do with a pencil, with the marked answers at the back.

### Real-world use case

Docker questions come up in almost every backend and devops interview, usually starting with "what is the difference between a container and a virtual machine?" and "what is the difference between an image and a container?". Being able to answer those two precisely, and then to say "I ran this and saw..." is what separates a rehearsed answer from an understood one.

### Technical deep dive — proven for real

**Interview questions, with short answers.**

1. **What is Docker, and what problem does it solve?** It packs an app and everything it needs (the runtime, the libraries, the files) into an image that runs as a container, so the same thing runs the same way on a laptop, a test server and production ([section 2](01%20docker%20fundamentals_1.md#2-the-problem-containers-solve-it-works-on-my-machine)).
2. **What is the difference between a container and a virtual machine?** A virtual machine carries its own operating system and kernel; a container is a process on the host, sharing the host's kernel, kept apart by namespaces and cgroups. The result is that containers start in seconds and are megabytes, at the cost of weaker isolation ([section 3](01%20docker%20fundamentals_1.md#3-a-container-is-not-a-small-virtual-machine)).
3. **What is a container, really?** An ordinary process with a limited view of the system (namespaces: process ids, network, mounts, hostname) and a limited budget (cgroups: memory, processor, process count). The same web server had host number 28668 and was process 1 inside ([section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)).
4. **What is the difference between an image and a container?** An image is a read-only template made of layers; a container is a running (or stopped) instance of it, with its own writable layer on top. Many containers can start from one image ([section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)).
5. **What is a layer, and why are layers useful?** A layer is a set of file changes, usually one per Dockerfile instruction. Layers are shared between images with the same base and cached across rebuilds, which saves disk space, download time and build time ([section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)).
6. **What happens to data written inside a container when the container is removed?** It is lost, because it lived in the container's writable layer. Data that must survive goes in a volume (doc 03) ([section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of), item 4).
7. **What are the parts of Docker, and what does each do?** The `docker` command (a client), `dockerd` (the daemon that manages images, networks and volumes), `containerd` (manages containers), the shim (stays beside each container) and `runc` (creates the namespaces and cgroups and starts the process) ([section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)).
8. **What is a registry, and what is the difference between a tag and a digest?** A registry stores images (Docker Hub is the public one). A tag is a movable label (`python:3.13-slim`); a digest is a fixed fingerprint of the exact contents. `latest` is just a tag and says nothing about being the newest ([section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)).
9. **A container keeps exiting with code 137. What does it mean, and what do you check?** It was killed by SIGKILL (128 + 9). The commonest causes are going over the memory limit (check `docker inspect` for `OOMKilled=true`) and a `docker stop` where the program ignored SIGTERM for ten seconds ([section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)).
10. **Why does `docker stop` sometimes take ten seconds?** It sends SIGTERM, waits ten seconds, then SIGKILL. A program that is the container's first process and has no SIGTERM handler ignores the first signal, so it waits out the ten seconds. Handling SIGTERM fixes it ([section 9](#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does), item 2).
11. **What does `-p 8080:8000` mean?** Publish a port: requests to port 8080 on the host are passed to port 8000 in the container. The host side comes first ([section 8](#8-the-everyday-commands-one-at-a-time)).
12. **How do you look inside a running container?** `docker exec -it NAME sh` for a shell, `docker logs NAME` for its output, `docker inspect NAME` for how it was started, `docker cp` to move files ([section 8](#8-the-everyday-commands-one-at-a-time)).

**Practice questions, all solved in `practice/01 docker fundamentals.sh`.** Each is a few commands with its real output in a `try_it_out` block. The questions:

| # | Task | What it proves |
|---|---|---|
| 1 | Run a container that prints a message and removes itself; prove it is gone | `--rm`, `docker ps -a` |
| 2 | Start a web container in the background on host port 8080, call it, read its log, clean up | `-d`, `-p host:container`, `logs`, `stop`, `rm` |
| 3 | Find the host's number for a container's first process and compare it with the container's own | the pid namespace |
| 4 | Limit a container to 32 MB, make it use 100 MB, read the proof it was killed | cgroup memory limit, exit 137, `OOMKilled` |
| 5 | Give one image three names, remove one, prove the image survives | tags are labels |
| 6 | Write a file in a container, list it with `docker diff`, copy it out, remove the container, keep the copy | the writable layer, `docker cp` |
| 7 | Time `docker stop` for a program that handles SIGTERM and one that does not, then shorten the wait | SIGTERM, SIGKILL, `-t` |
| 8 | Build two images from one base that differ in the last file, and show which layers they share | layer sharing |

**How to read this table:** the task column is what each practice question asks; the last column is the idea from this doc it tests. The solutions are in the practice file, in the same order, as runnable commands: question 1 is the shortest, and question 8 builds its own small Dockerfiles, so the file runs on its own without the two images from [section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of).

**How the solutions were run:** the file was generated by running each command in a shell and pasting its real output into the notes under it. The notes are in lowercase, one point per line, like the Python practice files. One difference from those: the notes are in shell comment blocks that start with `: '` and end with `'`, since a shell file has no triple-quote strings.

### Connecting back

The simple version said there are interview questions with short answers and practice questions with real solutions. The twelve answers each point back to the section that proves them, and the eight practice questions turn the same ideas (the pid number, the memory kill, the shared layers, the ten-second stop) into commands you can type and compare against the captured output.

---

## 12. Image and container: how the two relate, and where they come back in the rest of the series

### Simple version

An **image** is a sealed, read-only package: your program plus everything it needs to run. A **container** is what you get when you **start** that package: a running copy of the image. Neither one holds the other. You do not "load an image into a container". You **start a container from an image**.

The order is always the same: the image comes first (`docker build` makes it, or `docker pull` fetches it), then `docker run` starts a container from it. The image is not changed by this, so the same image can start many containers, and removing a container never removes the image.

If you are thinking of a shipping container, the picture needs one swap. In shipping, the box is the container and the goods go inside. In Docker, the sealed box with the goods packed inside is the **image**. The **container** is that box opened and running on a machine. The crane and the ship that handle any standard box are the Docker engine.

### Real-life example

A meal kit: a recipe card and pre-measured ingredients, sealed in a box.

- The sealed kit on the shelf is the **image**. Nothing in it changes.
- Cooking one meal from it is a **container**. Cook three meals from the same kit and you have three separate containers, each with its own pan and its own mess.
- Throw one meal away: the kit is still on the shelf, ready for the next one.

A second way to see it: an installer file and a running program. The installer file (a `.exe`) never changes. Each time you open the program you get a running copy, and what you type into one copy is not in the other.

| Question | Answer |
|---|---|
| Does a container hold an image? | No. A container is made from an image and uses its layers read-only. |
| Does an image hold a container? | No. The image exists before any container does and is not changed by them. |
| Which comes first? | The image. No image, no container. |
| How many containers can one image start? | As many as the machine can run. |
| What happens to the image when a container is removed? | Nothing. It stays. |
| What does "run an image" mean? | Start a new container from that image. |

**How to read this table:** each row is a question beginners ask, with the short answer. If one answer surprises you, the real run in the technical part below shows it with commands.

### Real-world use case

A company builds the Accounts API **once** into an image named `accounts-api:1.0` and stores it in a registry (a shared store of images). After that:

- the test server starts 1 container from it,
- the production servers start 3 containers from the same image, and
- a developer's laptop starts 1 more.

All five behave the same, because they all come from the same sealed image. That is why, later in this series, Jenkins builds the image once, Artifactory stores it, and Kubernetes only starts and stops containers from it. Nothing is rebuilt on the way.

### Technical deep dive — proven for real

**1. What each one is.** An **image** is an ordered stack of read-only **layers** plus metadata (the default command `CMD`, environment variables, the working folder). It is identified by an image ID and by a **digest** (a fingerprint of its contents) and, once built, it never changes ([doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of), [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)). A **container** is an ordinary process on the host, kept apart by **namespaces** (what it can see) and limited by **cgroups** (what it can use) ([doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)). Its file system is the image's layers stacked read-only, with one thin **writable layer** on top. `docker build` creates an image; `docker run` creates a container (`docker create`) and starts it (`docker start`) in one step.

**2. One image, two containers: a real run.** The run below used the stand-in image `pybase:2` (the real equivalent is `python:3.13-slim`; Docker Hub could not be reached from the machine that ran this, the same stand-in situation as in [doc 01 section 10](01%20docker%20fundamentals_3.md#10-how-the-output-in-this-doc-was-actually-captured)). The output is pasted as it was printed; only the container IDs are left out.

```
$ docker images pybase:2
IMAGE      ID             DISK USAGE   CONTENT SIZE   EXTRA
pybase:2   a72c4e499215        124MB         33.2MB        
$ docker run -d --name d01x-a pybase:2 sleep 300
$ docker run -d --name d01x-b pybase:2 sleep 300
$ docker ps --filter name=d01x- --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
NAMES     IMAGE      STATUS
d01x-b    pybase:2   Up Less than a second
d01x-a    pybase:2   Up Less than a second
$ docker exec d01x-a sh -c "echo hello-from-a > /note.txt; ls /note.txt"
/note.txt
$ docker exec d01x-b ls /note.txt
ls: cannot access '/note.txt': No such file or directory
$ docker diff d01x-a
A /note.txt
$ docker rm -f d01x-a d01x-b
d01x-a
d01x-b
$ docker images pybase:2
IMAGE      ID             DISK USAGE   CONTENT SIZE   EXTRA
pybase:2   a72c4e499215        124MB         33.2MB        
$ docker ps -a --filter name=d01x-
NAMES     IMAGE
```

**How to read this output:**

- The first `docker images` line shows one image, ID `a72c4e499215`. That is the sealed kit.
- The two `docker run -d` commands start two containers, `d01x-a` and `d01x-b`, from that one image. `-d` runs them in the background, `--name` names them, and `sleep 300` is just a program that keeps them alive. `docker ps` then lists both containers, and the IMAGE column names the same image for both.
- The `docker exec` on `d01x-a` writes a file `/note.txt` inside that container. The same `ls` on `d01x-b` says the file does not exist: each container has its own writable layer, so what happens in one is invisible to the other.
- `docker diff d01x-a` shows `A /note.txt`: `A` means added. The only change compared with the image is the one file, and it lives in the writable layer of the container, not in the image.
- After `docker rm -f` the last `docker images` shows the same image with the same ID and size, and `docker ps -a` shows no containers left. Removing the containers (and their writable layers, and the note) did not touch the image.

**3. The order in doc 02.** In [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it) you first have the image (`docker build` reads the Dockerfile and makes it), and only then run it as a container. That is the same order as above. The Dockerfile is the recipe for the image; it never describes a running container.

**4. Why it matters later.** Everything in the rest of the series uses this one idea: build an image once, start many containers from it. The table shows where each later doc uses it.

| Where | What it shows about image and container |
|---|---|
| [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it) and [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) | A Dockerfile builds an image; the Accounts API image is built line by line |
| [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) | A container's writable layer is lost when the container is removed; a volume keeps data |
| [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) | Compose starts several containers (the API and PostgreSQL) from their images |
| [doc 08 section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do) | Kubernetes starts and stops containers; it does not build images |
| [doc 08 section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod) | Between `kubectl apply` and a running Pod, the node pulls the image and starts the container |
| [doc 09 section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage) and [doc 09 section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) | A Pod holds containers; a Deployment keeps N copies and a rolling update starts containers from a new image tag |
| [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) | The `image:` line of the manifests names the image the cluster must start |
| [doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it) | Jenkins builds and tags the image once per commit (`<build>-<sha7>`) |
| [doc 17 section 3](17%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) and [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) | Artifactory stores the image; `docker login`, `tag`, `push` and `pull` move it |

**How to read this table:** the left column is the doc and section, and the right column is what that part says about the image or the container. Reading these rows top to bottom follows one image from the Dockerfile to the cluster.

**5. What is and is not proven here.** The run in point 2 ran for real on Docker 29.10.2. The Kubernetes, Jenkins and Artifactory rows are pointers: what those docs ran for real and what they only show as labelled samples is said in their own "how the output was captured" sections ([doc 08 section 12](08%20kubernetes%20fundamentals_5.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 16 section 13](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured), [doc 18 section 7](18%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured)).

### Connecting back

The simple version said the image is a sealed package and the container is a running copy of it. The run shows exactly that: one image ID, two containers with their own files, and an image that survives when the containers are gone. The sealed meal kit is the stack of read-only layers; the meal being cooked is the container with its thin writable layer. The kit is never used up, which is why one image can start any number of containers, in this doc on one machine and later in the series on a whole cluster.

---

## 13. A container is a process with walls and a budget: what that means, and is an app on your computer a process too?

**The question, in one clear form:** is "Docker" the image, and is a container something built only to run an image? When a container is called "a process with a limited view and a limited budget", what are the four walls (PID, NET, MNT and UTS) and what is the budget? And what is a "process" on an operating system: is an app such as Claude Desktop running on a computer a process?

### Simple version

First a correction. **Docker is not the image.** Docker is the tool on your computer that **builds images** and **starts containers**. The image is the sealed package. A container is not built in advance to receive an image: it is the **running result** of starting an image. "To run an image you need a container" is right in this sense: running an image means starting a container from it.

A **process** is any program that is running right now. A container is a process (or a few processes) that Docker starts from an image, with two things added:

- **walls** that control what it can *see*, and
- a **budget** that controls what it can *use*.

Yes, an app such as Claude Desktop that is open on your computer is a process. It is in fact several processes working together (section 14 explains how they are arranged).

### Real-life example

A program file on disk is like a recipe in a book. Nothing happens until someone cooks. The **process** is the cooking happening right now. On Windows, open Task Manager: every running program has a row, with a name, a number (its **PID**, process ID) and the memory it uses. Each of those rows is a process.

Now put one cook in a small glass-walled room. The cook sees only that room (the walls), and the room has a limited gas supply and a limited fridge (the budget). The room is the container and the cook is the process.

### Real-world use case

The Accounts API of this series is a Python program. On a server, `docker run accounts-api:1.0` starts it as a process inside walls and with a budget. Because of the walls, two such containers cannot see or disturb each other. Because of the budget, one runaway container cannot use all the memory of the server. This is why one server can safely run many containers.

### Technical deep dive

**1. What a process is.** The operating system loads a program from disk into memory and gives it a **PID**, its own memory, a list of open files and a place in the scheduler's queue. The program file is passive. The process is the active, running thing. One program can be running as several processes at once: apps like Claude Desktop, and web browsers, start several, which is why Task Manager shows several rows for them.

**2. The four walls** are Linux **namespaces**. Each one hides a part of the system from the process, so the process sees its own private version:

| Wall | Short for | What the process sees |
|---|---|---|
| **PID** | process IDs | Only its own processes. Its first process thinks it is number 1, while the host sees a different number. |
| **NET** | network | Only its own network interfaces, IP address and ports. |
| **MNT** | mounts | Only its own file system view, built from the layers of the image. |
| **UTS** | hostname | Its own hostname. |

**How to read this table:** the left column is the wall, and the right column is what the process cannot see beyond. Linux has more namespaces (IPC, user, cgroup), but these four are enough to understand the idea. The PID wall was proven with a real run in [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget).

**3. The budget** is a set of **cgroups** (control groups). They limit how much memory, how much CPU time and how many processes the container may use. A container that goes over its memory limit is killed with **exit code 137**; [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget) and [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) show both with real output.

**4. Why a container is not a tiny computer.** It is an ordinary Linux process with namespaces for the view and cgroups for the budget. It uses the **kernel** (the core of the operating system) of the host, so a Linux container needs a Linux kernel. On Windows, Docker Desktop therefore runs a small hidden Linux machine and starts the containers inside it. [doc 01 section 3](01%20docker%20fundamentals_1.md#3-a-container-is-not-a-small-virtual-machine) compares this with a virtual machine.

**5. What was and was not run for this section.** This section adds explanation. The runs that prove the walls and the budget are in [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget), and nothing new was run for it.

### Connecting back

The simple version said a container is a process with walls and a budget. The table shows the walls (PID, NET, MNT, UTS) and the paragraph on cgroups shows the budget. The process is the cook, the namespaces are the glass walls, the cgroups are the gas and fridge budget. The image is the recipe kit, and Docker is the kitchen that sets all this up when you type `docker run`.

---

## 14. What is a process tree, and why does it matter for containers?

**The question, in one clear form:** what is a process tree, and how does it apply to an app like Claude Desktop and to a container?

### Simple version

Every process (except the very first one the computer starts) is started by another process. The starter is the **parent** and the new process is the **child**. Draw those links and you get a family tree of running programs: a **process tree**.

So when an app "is several processes", they are not unrelated: one main process starts helpers, and those can start more helpers, like a manager who hires staff who hire assistants.

### Real-life example

A restaurant kitchen. The head chef (the parent process) starts a sous-chef for sauces and another for grills (two children). The sous-chef for sauces calls a helper to chop onions (a grandchild). If you tell the head chef "close the kitchen", the head chef tells the others. If the head chef walks out without telling them, the staff are left on their own.

On Windows, the Task Manager **Processes** tab shows this: an app has a small arrow, and when you expand it you see its helper processes underneath. That grouping is a process tree view.

### Real-world use case

A container's **first process** (the one named in the `CMD`) is the top of the container's own little tree. Everything else the container runs is a child, grandchild and so on. This matters in three places:

- **Stopping.** `docker stop` sends its signal (`SIGTERM`) to the first process only. If that process does not pass the signal down to its children, they are cut off ten seconds later (`SIGKILL`). [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) shows this.
- **Orphans and zombies.** If a parent ends before its child, the child is an **orphan** and is adopted by the container's process number 1. If process 1 is a program that never collects finished children, they stay as **zombies** (finished processes whose exit status was never read). Docker's `--init` option adds a tiny process 1 whose only job is to handle this. [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) shows it with real runs.
- **Pods and Jenkins.** A Kubernetes Pod ([doc 09 section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)) is a group of containers, and each container has its own tree. A Jenkins pipeline step that runs `sh` starts a shell, which starts the commands you wrote, which can start more: the same tree idea, on a Jenkins agent.

### Technical deep dive — proven for real

**1. Parent and child ids.** Every process has a **PID** and a **PPID** (the PID of its parent). Draw an arrow from each process to its parent and the result is a tree. The program that builds the tree view on Linux is `ps` with the `--forest` option, or `pstree`; on Windows, Task Manager and Process Explorer show it.

**2. A real container tree.** A container was started with one shell that starts two `sleep` programs in the background and waits for them. The tree below was read from inside the container, and then the same processes were listed from the host. The run used the stand-in image `pybase:2` (the real equivalent is `python:3.13-slim`; Docker Hub could not be reached from the machine that ran this, as in [doc 01 section 10](01%20docker%20fundamentals_3.md#10-how-the-output-in-this-doc-was-actually-captured)).

```
$ docker run -d --name d01t pybase:2 sh -c "sleep 120 & sleep 120 & wait"
$ docker exec d01t python3 /tree.py
1 sh
  7 sleep
  8 sleep
9 python3
$ docker top d01t -eo pid,ppid,comm
PID                 PPID                COMMAND
3189                3164                sh
3204                3189                sleep
3205                3189                sleep
```

The small program `/tree.py` that printed the tree inside the container reads each process's number and its parent's number from the `/proc` folder and indents every child under its parent. It was copied into the container for this run only and is not part of any image.

**How to read this output:**

- Inside the container, `sh` is process number **1**. It is the top of the tree, because the PID wall hides everything outside. Its two children are the two `sleep` programs, numbers 7 and 8, both started by `sh`.
- The line `9 python3` is not part of the tree of the container's program. It is the tree-printing script itself, started by `docker exec`. It has no parent inside the container, so it is shown as its own top-level line.
- `docker top` lists the same three processes as the host sees them: `sh` is **3189**, and its children are **3204** and **3205**. The `PPID` column says that both `sleep` processes have parent 3189, the `sh`. The numbers differ from the numbers inside (1, 7 and 8) because the PID wall gives the container a private numbering. This is the same wall as in [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget).
- The container ended up with exactly one tree. The host shows the same shape, with different numbers.

**3. Why the shape is useful.** From the tree you can answer: which process do I signal to stop everything, which processes are left if one dies, and which process will adopt orphans. In a container the answer to the last two is always "process 1", which is why a poor process 1 causes slow stops and zombies.

**4. What was and was not run.** The run in point 2 ran for real on Docker 29.10.2. The Task Manager description is a description of how Windows shows processes, not something this doc ran.

### Connecting back

The simple version said a process tree is the family of parents and children. The run shows it with real numbers: `sh` is the parent and the two `sleep` programs are its children, once with the container's private numbers and once with the host's. Claude Desktop on your computer is the same kind of family, a main process with helpers, and a container is that idea with walls and a budget around the top of one family.
