# 06 — The Docker commands to remember, part 5 of 6: debugging and the Dockerfile instructions

Part 4 covered Compose and the cleanup commands. This part has two themes. Debugging puts the commands of the earlier parts into an order, adds `inspect --format` and `events`, and reads exit codes ([section 13](#13-debugging-inspect-with---format-events-exit-codes-and-a-method)). The second section is a quick table of the Dockerfile instructions, with the ones that can be seen in a real image run ([section 14](#14-the-dockerfile-instructions-as-a-quick-table)).

All runs are real, on the same engine (Docker 29.10.2, stand-in image `pybase:2`).

**Common questions about this part, and where each one is answered:**

- A container exited: which commands, in which order, find out why? → [section 13](#13-debugging-inspect-with---format-events-exit-codes-and-a-method)
- How do I pick one value out of `docker inspect`, and what does `docker events` show? → [section 13](#13-debugging-inspect-with---format-events-exit-codes-and-a-method)
- What do exit codes 0, 1, 125, 126, 127, 137 and 143 mean? → [section 13](#13-debugging-inspect-with---format-events-exit-codes-and-a-method)
- Which Dockerfile instructions exist, and which ones change the image's files? → [section 14](#14-the-dockerfile-instructions-as-a-quick-table)

---

## 13. Debugging: inspect with --format, events, exit codes and a method

### Simple version

When something is wrong you do not guess, you ask in a fixed order. First: is the container there, and is it up (`docker ps -a`)? If it ended: what did it print (`docker logs`) and what was its exit code (`docker inspect`)? If it is up but not answering: is the port published (`docker port`), can another container reach it by name (`docker exec` and `docker network inspect`)? If it is up but slow: how much does it use (`docker stats`, `docker top`)? The exit code is a number that tells a lot, and `docker inspect --format` picks one fact out of the long description.

### Real-life example

A doctor's routine. First: is the patient in the bed (`ps -a`)? Then the chart (`logs`), the temperature and blood pressure (`inspect` and `stats`), and if needed an examination room visit (`exec`). The doctor does not order every test at once; the questions come in order, and each answer narrows the next question.

### Real-world use case

An on-call engineer does exactly this sequence at 3 a.m. ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) has the restart policies and health checks that make containers recover by themselves, and the tools to see why they did not). The same order applies on Kubernetes: `kubectl get pods`, `kubectl logs`, `kubectl describe pod`, `kubectl exec` ([doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs), [doc 18 section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)).

### Technical deep dive: proven for real

![which command next, depending on what ps -a shows](../diagrams/doc06_debug_flow.png)

**How to read this diagram:** start at the amber box, `docker ps -a`, and look at the status. If the container is **not listed**, it was never created: read the error text that `docker run` printed (the grey box, and the exit codes 125, 126 and 127 below) and look at `docker events`. If it shows `Exited (N)`, follow the red box: `docker logs`, then the exit code with `docker inspect`, then look around inside with `docker run --entrypoint sh`. If it is `Up` but does not answer, follow the blue box: which port it publishes, whether another container can reach it by name from inside, and the network. If it is `Up` but slow or large, follow the purple box: `docker stats`, `docker top`, `docker diff`. The green box at the bottom lists the three commands that always work.

```
# events: the engine's own diary. mark a time, do something, ask for the events between the mark and a moment later
$ T=$(date +%s); docker run --rm --name d06-ev pybase:2 echo event test >/dev/null; sleep 1; docker events --since $T --until $(($(date +%s)+1)) --filter container=d06-ev --format '{{.Action}}'
create
attach
start
die
destroy

# inspect with --format: one fact at a time (a go template)
$ docker inspect d06-api --format '{{.State.Status}} pid={{.State.Pid}} started={{.State.StartedAt}}'
running pid=8189 started=2026-12-29T18:11:53.220046377Z

$ docker inspect d06-api --format '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}'
172.18.0.2 

$ docker inspect d06-api --format '{{json .Config.Env}}' | jq .
[
  "GREETING=anatomy",
  "PATH=/usr/local/bin:/usr/bin"
]

$ docker inspect d06-api --format '{{json .NetworkSettings.Ports}}'
{"8000/tcp":[{"HostIp":"127.0.0.1","HostPort":"20601"}]}

# a container that dies at once: the commands that find out why
$ docker run -d --name d06-bad d06-hello:1 python3 -c 'import nothing_here'
97a3c0fc99ab5df0364a79f2931967a3c19db47d99127380c316a21da0f1b113

$ docker ps -a --filter name=d06-bad --format 'table {{.Names}}\t{{.Status}}'
NAMES     STATUS
d06-bad   Exited (1) 1 second ago

$ docker logs d06-bad
Traceback (most recent call last):
  File "<string>", line 1, in <module>
    import nothing_here
ModuleNotFoundError: No module named 'nothing_here'

$ docker inspect d06-bad --format 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}} error={{.State.Error}} restarts={{.RestartCount}}'
exit=1 oom=false error= restarts=0

$ docker run --rm --entrypoint sh d06-hello:1 -c 'ls /site; env | grep GREETING'
index.html
GREETING=hello

$ docker rm d06-bad
d06-bad
```

**1. `docker inspect NAME --format '...'`: one fact at a time.**

- What it does: prints the complete description of a container (settings, state, mounts, networks) as JSON. `--format` (`-f`) applies a Go template to it so that you print only what you need.
- What every part means:

| Part | Meaning |
|---|---|
| `docker inspect d06-api` | the full JSON (hundreds of lines); works on containers, images, networks and volumes |
| `--format '{{.State.Status}}'` | print one field: `{{ }}` encloses an expression, `.State.Status` is the path in the JSON |
| `{{.State.ExitCode}}`, `{{.State.OOMKilled}}`, `{{.State.Error}}` | how it ended: exit code, killed for memory (true/false), the engine's error text |
| `{{.RestartCount}}` | how many times the restart policy restarted it |
| `{{.HostConfig...}}` | the settings you typed (`Memory`, `RestartPolicy.Name`, `ReadonlyRootfs`) |
| `{{.NetworkSettings.Networks}}` | the networks and addresses (use `range` to loop) |
| `{{json .Config.Env}}` | print a value as JSON; pipe to `jq .` for pretty printing (`jq` is a separate tool) |
| `{{range .Mounts}}{{.Type}} {{.Destination}}{{end}}` | loop over a list |

**How to read the run:** the first `inspect` printed the state `running`, the host process id 8189 and the start time. The second printed the container's address on its network (`172.18.0.2`). The third printed the environment as JSON, pretty-printed by `jq`: `GREETING=anatomy` and a `PATH`. The fourth printed the published ports as JSON: `{"8000/tcp":[{"HostIp":"127.0.0.1","HostPort":"20601"}]}`.

- Remember: `docker inspect` on a container that has just crashed is the quickest way to the exit code and the `OOMKilled` flag; both are in `.State`.

**2. `docker events`: the engine's diary.**

| Part | Meaning |
|---|---|
| `docker events` | a live stream of what happens on the engine (container, image, network, volume events) |
| `--since T` / `--until T` | a time window (a Unix time or a date); without `--until` the command waits for new events |
| `--filter container=d06-ev` | only events of that container (also `type=`, `event=`, `image=`) |
| `--format '{{.Action}}'` | print only the event name |

**How to read the run:** a container that printed one line and ended produced five events, in order: `create`, `attach`, `start`, `die`, `destroy`. `die` is the container ending (the exit code is in its attributes), `destroy` is the removal (`--rm`). This list is the fastest answer to "did the engine restart it, kill it, or did it exit by itself?".

**3. A container that dies at once: the commands in order.**

| Command | Why |
|---|---|
| `docker ps -a --filter name=d06-bad` | is it there, and `Exited (1)`? |
| `docker logs d06-bad` | what did it print before it ended? |
| `docker inspect d06-bad --format 'exit=...'` | exit code, killed for memory?, engine error |
| `docker run --rm --entrypoint sh IMAGE -c '...'` | start the **same image** with a shell instead of the real program and look around |

**How to read the run:** the container ran `python3 -c 'import nothing_here'`. `ps -a` shows `Exited (1) 1 second ago`; the log is the Python traceback ending with `ModuleNotFoundError: No module named 'nothing_here'`; `inspect` says `exit=1 oom=false error= restarts=0`: a normal program error, not a memory kill and no engine problem. The last command replaced the program with `sh` and listed the folder and the environment, which is how you check what the image really contains.

- Remember: when `docker logs` is empty and the exit code is 0, the program simply finished; when it is empty and the code is 137 or 1, look at `OOMKilled` and the log driver ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)).

**4. Exit codes.**

```
# the exit code is how a container says what happened. each line runs one container and prints the code
$ docker run --rm pybase:2 sh -c 'exit 0'; echo "code=$?"
code=0

$ docker run --rm pybase:2 python3 -c 'raise SystemExit(1)'; echo "code=$?"
code=1

$ docker run --rm pybase:2 sh -c 'exit 3'; echo "code=$?"
code=3

$ docker run --rm --not-a-flag pybase:2; echo "code=$?"
unknown flag: --not-a-flag

Usage:  docker run [OPTIONS] IMAGE [COMMAND] [ARG...]

Run 'docker run --help' for more information
code=125

$ docker run --rm pybase:2 /etc/hostname; echo "code=$?"
docker: Error response from daemon: failed to create task for container: failed to create shim task: OCI runtime create failed: runc create failed: unable to start container process: error during container init: exec: "/etc/hostname": permission denied

Run 'docker run --help' for more information
code=126

$ docker run --rm pybase:2 no-such-program; echo "code=$?"
docker: Error response from daemon: failed to create task for container: failed to create shim task: OCI runtime create failed: runc create failed: unable to start container process: error during container init: exec: "no-such-program": executable file not found in $PATH

Run 'docker run --help' for more information
code=127

# 137: killed (128 plus signal 9). 143: ended by sigterm (128 plus 15), which needs a pid 1 that passes the signal on, here --init
$ docker run -d --name d06-t1 pybase:2 sleep 300 >/dev/null; docker kill d06-t1 >/dev/null; docker wait d06-t1
137

$ docker run -d --init --name d06-t2 pybase:2 sleep 300 >/dev/null; docker stop d06-t2 >/dev/null; docker wait d06-t2
143

$ docker rm d06-t1 d06-t2
d06-t1
d06-t2
```

**How to read this output:** each line ran a container and printed the exit code of `docker run`. `0` is success, `1` and `3` are the program's own codes (`raise SystemExit(1)`, `exit 3`). The three codes that Docker itself sets:

| Code | Meaning | Seen above |
|---|---|---|
| 125 | the **docker command** itself failed (a flag it does not know, a daemon error) | `--not-a-flag` printed `unknown flag` and Usage |
| 126 | the command was found but **cannot be executed** (no permission, not a program) | `/etc/hostname`: `exec: ... permission denied` |
| 127 | the command was **not found** | `no-such-program`: `executable file not found in $PATH` |
| 137 | 128 + 9: ended by SIGKILL (`docker kill`, a `docker stop` timeout, or the out-of-memory killer, [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)) | the `sleep 300` that was killed |
| 143 | 128 + 15: ended by SIGTERM | the same program under `--init`, stopped with `docker stop` |

A number above 128 is always "128 plus a signal number". Code 143 appeared only with `--init`: the `sleep` as process 1 ignored the plain SIGTERM in the first case (killed later: 137), while the init program in the second case passed SIGTERM on and `sleep` ended because of it ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies), [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)).

- Remember: 125 means look at **how you typed Docker**, 126 and 127 mean look at the **command you gave the container**, 137 means look at the **memory limit and the stop timeout**.

### Connecting back

The simple version said you ask in a fixed order and that the exit code tells a lot. The runs follow that order on a real failure: `Exited (1)`, then the traceback in the log, then `exit=1 oom=false`, then a shell in the same image. The doctor story fits: the chart (log), the vital signs (inspect, stats) and only then the examination (exec, `--entrypoint sh`). The Kubernetes version of this method, with the same ideas and different commands, is [doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs).

---

## 14. The Dockerfile instructions as a quick table

### Simple version

The Dockerfile is the recipe of an image: one instruction per line. A short list of instruction words covers nearly every Dockerfile. Some of them put **files** into the image (`COPY`, `ADD`, `RUN`), some set **how the image starts** (`CMD`, `ENTRYPOINT`, `USER`, `WORKDIR`), and some are **notes and settings** that add no files at all (`ENV`, `ARG`, `LABEL`, `EXPOSE`, `STOPSIGNAL`, `HEALTHCHECK`, `VOLUME`).

### Real-life example

A recipe card: "start from a plain base (`FROM`), put the flour on the table (`COPY`), mix and bake (`RUN`), and write on the label how to serve it (`CMD`)". Some lines change the cake; others only write a note on the box: "contains nuts" (`LABEL`), "serve at 8 degrees" (`ENV`).

### Real-world use case

When you read an unfamiliar Dockerfile, sort each line into these three groups: it adds files, it sets the start, or it is a setting. That tells you what a change will cost (files add a layer and break the cache from that line on, [doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)) and where a problem lives. [Doc 02](02%20dockerfiles%20and%20images_1.md) teaches each instruction in depth; this table is the quick reference.

### Technical deep dive: proven for real

The image `d06-all:1` is built from the Dockerfile `all/Dockerfile`, which uses one example of each common instruction; the file is printed in full in [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full). The `docker history` of it was shown in [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove); the runs below show what the instructions do at run time.

```
# run the instruction tour image: entrypoint python3 -c, cmd prints the file copied by copy
$ docker run --rm d06-all:1
a note kept inside the image

# run wrote built.txt at build time, using the arg; env is visible at run time, the arg is not
$ docker run --rm --entrypoint sh d06-all:1 -c 'cat /srv/built.txt; echo APP_MODE=$APP_MODE; echo BUILD_NOTE=[$BUILD_NOTE]; pwd'
built with note: from-the-command-line
APP_MODE=demo
BUILD_NOTE=[]
/srv

# user: the process is not root
$ docker run --rm --entrypoint python3 d06-all:1 -c 'import os; print(os.getuid(), os.getgid())'
1000 1000

# settings that only live in the image config
$ docker image inspect d06-all:1 --format 'stopsignal={{.Config.StopSignal}} volumes={{.Config.Volumes}} workdir={{.Config.WorkingDir}}'
stopsignal=SIGINT volumes=map[/srv/data:{}] workdir=/srv

$ docker image inspect d06-all:1 --format '{{json .Config.Healthcheck}}'
{"Test":["CMD","python3","-c","print('ok')"],"Interval":30000000000,"Timeout":3000000000}

# volume made an anonymous volume for the container, even though no -v was typed
$ docker run -d --name d06-vol d06-all:1 >/dev/null; sleep 1; docker inspect d06-vol --format '{{range .Mounts}}{{.Type}} {{.Destination}}{{end}}'; docker rm -fv d06-vol
volume /srv/data
d06-vol
```

**1. The table.**

| Instruction | What it does | Adds files to the image? | Seen in this doc | Taught in |
|---|---|---|---|---|
| `FROM image[:tag] [AS name]` | the base image; a new build stage starts at each `FROM` | the base layers | every Dockerfile here | [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) |
| `WORKDIR /path` | the folder for the following instructions and the default folder at run time; created if missing | an empty folder | `/srv` (`pwd` printed it) | [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) |
| `COPY src dest` | copy files from the build context into the image | yes | `note.txt` | [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) |
| `ADD src dest` | like `COPY`, and can also unpack a local tar or fetch a URL (prefer `COPY`) | yes | not used here | [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) |
| `RUN command` | run a command at **build** time and keep the changes | yes | wrote `built.txt` | [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) |
| `ENV KEY=value` | an environment variable in the image and in every container | no | `APP_MODE=demo` was visible at run time | [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) |
| `ARG NAME[=default]` | a build-time variable, set with `--build-arg`; **not** present at run time, but visible in `docker history` | no | `BUILD_NOTE` was empty at run time | [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) |
| `LABEL key=value` | metadata on the image (used by filters and tools) | no | `d06=1` | [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) |
| `USER uid[:gid]` | the user for the following instructions and for the running container | no | `1000 1000` | [doc 05 section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user) |
| `EXPOSE port` | documents a port; does **not** publish it | no | `8000/tcp` | [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) |
| `VOLUME /path` | declares a folder that gets an anonymous volume if none is mounted | no | `volume /srv/data` appeared | [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) |
| `STOPSIGNAL sig` | the signal `docker stop` sends first | no | `SIGINT` | [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) |
| `HEALTHCHECK ... CMD ...` | a command Docker runs now and then to mark the container healthy or unhealthy | no | interval 30 s, timeout 3 s | [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| `ENTRYPOINT [..]` | the program the container runs; words after the image are its arguments | no | `python3 -c` | [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters) |
| `CMD [..]` | the default arguments (or command); replaced by words after the image | no | the `print(open(...))` argument | [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters) |
| `SHELL [..]` | the shell that shell-form `RUN` uses | no | not run here | [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it) |
| `ONBUILD instr` | an instruction that runs when this image is used as a base of another build | depends | not run here | [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it) |

**How to read this table:** the third column is the sorting rule from the use case: only `FROM`, `COPY`, `ADD` and `RUN` (and `WORKDIR`, which makes an empty folder) change the files of the image; everything else is a note or a setting that `docker image inspect` shows. The fourth column says whether the instruction was visible in the run above. `ADD`, `SHELL` and `ONBUILD` were not used in any image of this doc; their meaning comes from the Dockerfile reference (https://docs.docker.com/reference/dockerfile/), not from a run.

**2. What the runs prove.** The first command ran the image with no arguments: the entrypoint `python3 -c` got the `CMD` as its argument and printed the file that `COPY` put in, `a note kept inside the image`. The second showed that `RUN` wrote `built.txt` using the `ARG` (`built with note: from-the-command-line`), that the `ENV` `APP_MODE=demo` exists at run time, and that the `ARG` does **not** (`BUILD_NOTE=[]`, empty) while `WORKDIR` made `pwd` print `/srv`. The third showed `USER`: the program ran as `1000 1000`. The `inspect` lines show settings that only live in the image config: `STOPSIGNAL SIGINT`, the declared `VOLUME /srv/data`, and the health check as JSON (the intervals are in nanoseconds: 30 000 000 000 ns is 30 s). The last command started a container from the image **without any `-v`** and its mount list shows `volume /srv/data`: the `VOLUME` instruction caused an anonymous volume, and `docker rm -fv` removed it with the container.

- Remember: `ARG` is not a secret store (it is visible in `docker history`, [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove)), `EXPOSE` publishes nothing, and `VOLUME` makes an anonymous volume you may not want.

### Connecting back

The simple version sorted instructions into three groups, and the run confirms the sorting: the file-adding instructions produced `built.txt` and `note.txt`, the start-settings changed the user and the working folder, and the notes appear only in `inspect`. The recipe-card story matches: `LABEL` and `ENV` are notes on the box, and the one note that bites is `VOLUME`, which made a volume nobody asked for. Everything about writing a good Dockerfile is in [doc 02](02%20dockerfiles%20and%20images_1.md).
