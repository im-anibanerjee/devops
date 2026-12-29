# 02 — Dockerfiles and images, part 2 of 4: settings, checks, CMD and ENTRYPOINT

This is part 2 of doc 02. Part 1 ([part 1](02%20dockerfiles%20and%20images_1.md)) covered what a Dockerfile is, what a build prints, and the instructions that start an image (`FROM`, `WORKDIR`, `COPY`, `ADD`, `RUN`). This part covers the instructions that do not add files but **describe how the image should behave**: `ENV`, `ARG`, `LABEL`, `EXPOSE`, `USER` and `HEALTHCHECK` ([section 4](#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)), and the two instructions that decide **what program runs** when a container starts, `CMD` and `ENTRYPOINT` ([section 5](#5-cmd-and-entrypoint-and-why-the-exec-form-matters)). The last one ends with the single most useful Dockerfile habit for a web service: write `CMD` in the exec form.

Every output in this part was run for real on the engine of doc 01, using the stand-in base `pybase:2` ([part 1](02%20dockerfiles%20and%20images_1.md) explains it), and each Dockerfile is shown above its result. Nothing in this part needed the internet.

**Common questions about this part, and where each one is answered:**

- What is the difference between `ENV` and `ARG`? Which one can the running program see? → [section 4](#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- Does an `ARG` value stay inside the image after the build? → [section 4](#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- What does `EXPOSE` really do? Does it open a port? → [section 4](#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- What does `USER` do, and what breaks when you run as a non-root user? → [section 4](#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- What does `HEALTHCHECK` do, and what happens to a container that turns unhealthy? → [section 4](#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- What is the difference between `CMD` and `ENTRYPOINT`, and how do they combine? → [section 5](#5-cmd-and-entrypoint-and-why-the-exec-form-matters)
- What is the difference between shell form and exec form for `CMD`, and why does `docker stop` take 10 seconds for one of them? → [section 5](#5-cmd-and-entrypoint-and-why-the-exec-form-matters)

---

## 4. Settings and checks: ENV, ARG, LABEL, EXPOSE, USER and HEALTHCHECK

### Simple version

Six small instructions record settings in the image. `ENV` sets an environment variable that the running program can read. `ARG` sets a value that exists **only while building**. `LABEL` attaches a note to the image (who made it, which version). `EXPOSE` writes down which port the program listens on, as information only. `USER` says which user the program runs as. `HEALTHCHECK` gives Docker a small test command to ask "is the program still working?" every few seconds.

### Real-life example

A new employee's welcome pack. `ENV` is the sticky note on the desk with the office wifi name: the employee reads it every day. `ARG` is the instruction sheet used by the person who prepares the desk: it is used once while setting up, and it is not on the desk afterwards (though a copy sits in the setup log). `LABEL` is the name tag. `EXPOSE` is the sign on the door that says "reception is on the left": it tells people where to go, it does not unlock the door. `USER` is the access badge level: a visitor badge, not the master key. `HEALTHCHECK` is the manager who walks past every ten minutes and asks "all fine?".

### Real-world use case

A production image runs as a normal user, not root (so a bug in the app cannot easily damage the machine), carries a `LABEL` with the version and source, uses `ENV` for non-secret defaults such as `PYTHONUNBUFFERED=1`, and defines a `HEALTHCHECK` so the platform that runs it (doc 05, doc 10) can tell the difference between a container that is running and a container that is working.

### Technical deep dive — proven for real

**1. `ENV` and `ARG`, with the same value written both ways.** The Dockerfile has one `ARG` and uses it to fill an `ENV`, a `LABEL`, and a `RUN`:

```
1  FROM pybase:2
2  ARG VERSION=1.0
3  ENV APP_ENV=development
4  ENV APP_VERSION=$VERSION
5  LABEL maintainer="devops-docs" app.version="$VERSION"
6  RUN echo "building version $VERSION"
7  CMD ["env"]
```

It was built twice: once as written, and once with `--build-arg VERSION=2.5`, which replaces the default of line 2 for this build only. The `CMD` is the program `env`, which prints every environment variable the program inside the container can see:

```
$ cat Dockerfile
FROM pybase:2
ARG VERSION=1.0
ENV APP_ENV=development
ENV APP_VERSION=$VERSION
LABEL maintainer="devops-docs" app.version="$VERSION"
RUN echo "building version $VERSION"
CMD ["env"]

$ docker build -t envarg:1 .   and   docker build --build-arg VERSION=2.5 -t envarg:2 .

$ docker run --rm envarg:1 | grep -E "APP_|VERSION"   (ENV is visible to the running program; ARG is not)
APP_ENV=development
APP_VERSION=1.0

$ docker run --rm envarg:2 | grep -E "APP_|VERSION"   (built with --build-arg VERSION=2.5)
APP_ENV=development
APP_VERSION=2.5

$ docker run --rm -e APP_ENV=production envarg:1 | grep APP_ENV   (-e overrides ENV at run time)
APP_ENV=production

$ docker image inspect envarg:2 --format "{{json .Config.Labels}}"
{"app.version":"2.5","maintainer":"devops-docs"}

$ docker history --no-trunc --format "{{.CreatedBy}}" envarg:2   (the build ARG value is stored in the image history)
CMD ["env"]
RUN |1 VERSION=2.5 /bin/sh -c echo "building version $VERSION" # buildkit
LABEL maintainer=devops-docs app.version=2.5
ENV APP_VERSION=2.5
ENV APP_ENV=development
ARG VERSION=2.5
```

**How to read this output, step by step:**

- `docker run --rm envarg:1 | grep -E "APP_|VERSION"`: the filter shows the variables whose names contain `APP_` or `VERSION`. The two lines `APP_ENV=development` and `APP_VERSION=1.0` appear because `ENV` lines are **stored in the image and become real environment variables in every container**. Notice that there is **no line `VERSION=1.0`**: the `ARG` named `VERSION` is not an environment variable of the running container. `ARG` exists only while the build runs.
- The second image was built with `--build-arg VERSION=2.5`, and `APP_VERSION` now says `2.5`. The value passed in at build time went through `ARG` into `ENV` and was frozen into the image.
- `docker run --rm -e APP_ENV=production envarg:1` prints `APP_ENV=production`: `-e` on `docker run` **overrides an `ENV` value at run time**, for that one container. This is how the same image is configured differently for testing and production without rebuilding it.
- `docker image inspect envarg:2 --format "{{json .Config.Labels}}"` prints the labels as a small JSON object: `app.version` is `2.5` (the `ARG` filled it) and `maintainer` is `devops-docs`. Labels do not change how the container runs; tools and people read them.
- `docker history --no-trunc` lists each instruction that made the image, newest first. The line `ARG VERSION=2.5` is **in there**, and so is the `RUN |1 VERSION=2.5 ...` line, which carries the argument value. So an `ARG` is invisible to the running program, but it **is** recorded in the image history, where anyone who can pull the image can read it. Rule that follows: **never pass a password or a token through `ARG` or `ENV`**; both end up readable in the image. Secrets go in at run time (doc 05).

**2. The rule in a table.**

| | `ARG` | `ENV` |
|---|---|---|
| Available while building (`RUN` lines)? | yes | yes (once it has been set) |
| Visible to the running container's program? | no | yes |
| Can be changed when building? | yes, `--build-arg NAME=value` | only by editing the Dockerfile (or setting it from an `ARG`, as line 4 does) |
| Can be changed when running? | no | yes, `docker run -e NAME=value` |
| Recorded in the image history? | yes | yes |

**3. `EXPOSE`: a note, not an open door.** The Dockerfile has three lines:

```
1  FROM pybase:2
2  EXPOSE 8000
3  CMD ["python3", "-m", "http.server", "8000"]
```

Line 3 starts a tiny web server on port 8000 (it comes with Python and just lists files), so there is something to connect to:

```
$ cat Dockerfile
FROM pybase:2
EXPOSE 8000
CMD ["python3", "-m", "http.server", "8000"]

$ docker image inspect expose:1 --format "{{.Config.ExposedPorts}}"
map[8000/tcp:{}]

$ docker run -d --name ex1 expose:1     (no -p)
2be56f1ad95e
$ docker ps --format "table {{.Names}}\t{{.Ports}}"
NAMES     PORTS
ex1       8000/tcp
$ curl -s -o /dev/null -w "%{http_code}\n" --max-time 3 http://127.0.0.1:8000/   (the host port 8000 is not published)
000

$ docker run -d --name ex2 -P expose:1     (-P publishes every EXPOSEd port on a random host port)
77814be1b725
$ docker port ex2
8000/tcp -> 0.0.0.0:32769
$ curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:32769/
200
```

**How to read this output:**

- `docker image inspect ... .Config.ExposedPorts` prints `map[8000/tcp:{}]`: the image **remembers** that port 8000 is meant to be used. That is all `EXPOSE` does.
- The first container was started with no `-p`. `docker ps` shows its port as `8000/tcp` with **no arrow and no host port**: nothing on the machine is connected to it. The `curl` to port 8000 on the host answers `000`, which is curl's way of saying "could not connect". The server **is** running inside the container; the container's network is simply not reachable from outside yet.
- The second container was started with `-P` (capital P): it means "publish every exposed port on a random free host port". `docker port` shows `8000/tcp -> 0.0.0.0:32769`: host port 32769 is now connected to container port 8000, and `curl` to that port answers `200`. (The random number will differ on your machine.)
- So: `EXPOSE` documents, `-P` uses that documentation to publish on random ports, and `-p HOST:CONTAINER` (doc 01) publishes on the port **you** choose. Without one of those two flags, nothing is reachable from outside, `EXPOSE` or not. Doc 03 goes deeper into networks.

**4. `USER`: not root.** The Dockerfile:

```
1  FROM pybase:2
2  WORKDIR /data
3  RUN mkdir /data/out
4  USER 1000
5  CMD ["id"]
```

`USER 1000` means every instruction after it, and every container, runs as user number 1000 (instead of 0, root). `id` prints who the program is:

```
$ cat Dockerfile
FROM pybase:2
WORKDIR /data
RUN mkdir /data/out
USER 1000
CMD ["id"]

$ docker run --rm user:1   (CMD is id)
uid=1000 gid=0(root) groups=0(root)

$ docker run --rm user:1 python3 -c "open(\"/data/out/x.txt\", \"w\")"   (write into a folder created by root)
PermissionError: [Errno 13] Permission denied: '/data/out/x.txt'

$ docker run --rm --user 0 user:1   (override at run time: user 0 is root)
uid=0(root) gid=0(root) groups=0(root)
```

**How to read this output:**

- `uid=1000 gid=0(root) groups=0(root)`: the program runs as user 1000. The group is 0 (root) because the image has no entry for a user called 1000, so Docker uses group 0 for it; a real image would create a named user and group first.
- The second run tries to create a file inside `/data/out`, a folder that **line 3 created while the build still ran as root**. The result is `PermissionError: [Errno 13] Permission denied`: user 1000 may not write in a root-owned folder. This is the thing that surprises people the first time they use `USER`: **every folder the program must write to has to be owned by that user** (the `--chown` option of `COPY` shown in [section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run) is one way, and `RUN chown` is the other).
- `docker run --rm --user 0 user:1` shows the user can be changed at run time (`--user 0` is root again), so `USER` is a safe default, not a lock.

**5. `HEALTHCHECK`: asking "are you still working?".** The Dockerfile starts from the real Accounts API image (the one of [section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) and adds a check that opens the API's `/docs` page:

```
1  FROM accounts-api:test
2  HEALTHCHECK --interval=3s --timeout=2s --start-period=3s --retries=2 \
3    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=1)"]
```

The options: `--interval=3s` run the test every 3 seconds; `--timeout=2s` a test running longer than 2 seconds counts as failed; `--start-period=3s` failures in the first 3 seconds are not counted (the app is still starting); `--retries=2` two failed tests in a row mean the container is unhealthy. The test is a command; exit code 0 means healthy and exit code 1 means failed. Here, the command is a short Python program that fetches the page: if the page does not answer, `urlopen` raises an error and Python exits with 1. (The values are short on purpose to show the change in a few seconds; real services use values like 30 seconds.)

The capture has two halves. First, a normal start, asking for the status once a second. Second, the web server process is **frozen** from the host with `kill -STOP` (the signal that pauses a process without ending it), so the container is still "running" but the app no longer answers:

```
$ cat Dockerfile.health
FROM accounts-api:test
HEALTHCHECK --interval=3s --timeout=2s --start-period=3s --retries=2 \
  CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=1)"]

$ docker run -d --name h1 api-health:1
a867d443073e
$ docker inspect -f "{{.State.Health.Status}}" h1    (asked once a second for 6 seconds)
t+1s  starting
t+2s  starting
t+3s  starting
t+4s  healthy
t+5s  healthy
t+6s  healthy

$ docker ps --format "table {{.Names}}\t{{.Status}}"
NAMES     STATUS
h1        Up 6 seconds (healthy)

--- now break the app without stopping the container: freeze the web server process from the host ---
$ kill -STOP 10299   (the host number of the container's process 1)
t+1s  healthy failing-streak=0
t+2s  healthy failing-streak=0
t+3s  healthy failing-streak=0
t+4s  healthy failing-streak=0
t+5s  healthy failing-streak=1
t+6s  healthy failing-streak=1
t+7s  healthy failing-streak=1
t+8s  healthy failing-streak=1
t+9s  unhealthy failing-streak=2
t+10s  unhealthy failing-streak=2
t+11s  unhealthy failing-streak=2
t+12s  unhealthy failing-streak=2
$ docker inspect -f "{{range .State.Health.Log}}exit={{.ExitCode}} {{end}}" h1   (the last health check results)
exit=0 exit=0 exit=1 exit=1 exit=1 
$ docker ps --format "table {{.Names}}\t{{.Status}}"
NAMES     STATUS
h1        Up 18 seconds (unhealthy)
(the container is still "Up": nothing restarted it. Acting on the unhealthy flag is the job of what runs the container, see doc 05)
```

**How to read this output:**

- Start: the status goes `starting`, `starting`, `starting`, then `healthy` at second 4: the first successful test turned it from starting to healthy. `docker ps` shows it as `Up 6 seconds (healthy)`.
- After the freeze: the status stays `healthy` at first (a test has not failed yet). At second 5 `failing-streak=1`: one test failed (it waited 1 second for the page, got nothing). At second 9 the streak reaches 2, which equals `--retries=2`, and the status becomes `unhealthy`.
- The test results list `exit=0 exit=0 exit=1 exit=1 exit=1`: two successful tests from before the freeze, then three failures. Docker keeps the last five results.
- The most important line is the last one: after being declared unhealthy, `docker ps` still shows `Up 18 seconds (unhealthy)`. **Docker plain does not restart or kill an unhealthy container**; it only records the status. Acting on it is the job of whatever runs the container (Compose restart policies in doc 04, Kubernetes probes in doc 12). An earlier attempt, which sent the pause signal to process 1 from inside the container, had no effect, because process 1 of a container ignores signals it has no handler for ([doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)); that is why the freeze was done from the host. That earlier attempt was not captured.

### Connecting back

The simple version said these instructions record settings: `ENV` for what the program can read, `ARG` for the build only, `LABEL` for notes, `EXPOSE` for information, `USER` for who runs it, `HEALTHCHECK` for "still working?". The runs show each: the `ARG` that is missing from the running program but present in the history, `-e` overriding an `ENV`, the port that stayed unreachable (`000`) until `-P` published it, the `PermissionError` when a non-root user meets a root-owned folder, and the container that went `unhealthy` while staying `Up`.

---

## 5. CMD and ENTRYPOINT, and why the exec form matters

### Simple version

`CMD` and `ENTRYPOINT` both say what program starts when the container starts. **`ENTRYPOINT` is the program; `CMD` is its default words** (arguments). If you type something after the image name in `docker run`, those words **replace `CMD`**, but they do not replace `ENTRYPOINT`; only the special flag `--entrypoint` does. There is also a small spelling difference that has a big effect: writing the command as a list in square brackets (**exec form**) starts your program directly, and writing it as plain text (**shell form**) starts a shell that starts your program, which makes stopping the container slow.

### Real-life example

A coffee machine. `ENTRYPOINT` is "make a coffee". `CMD` is the default choice, "espresso". Press the button and you get an espresso. Press "latte" and the machine still makes a coffee, but this time a latte: your choice replaced the default, not the machine's job. To make tea you would need a different machine, or a screwdriver to rewire it (`--entrypoint`).

### Real-world use case

An image for a command-line tool sets `ENTRYPOINT ["backup-tool"]` and `CMD ["--help"]`: `docker run mytool` prints the help, and `docker run mytool --full /data` runs `backup-tool --full /data`. A web service image usually only sets `CMD`, because the "program" is the whole server command and someone might want to run something else in the same image (`docker run IMAGE python -m pytest` runs the tests from the same image).

### Technical deep dive — proven for real

![How CMD and ENTRYPOINT combine](../diagrams/doc02_cmd_entrypoint.png)

**How to read this diagram:** each row is one real experiment. The left column shows what the Dockerfile contains, the middle column what was typed after the image name in `docker run`, and the right column the command that actually ran. Row 1: only `CMD`, nothing typed, so `echo from CMD` runs. Row 2: only `CMD`, and `echo replaced` typed: the typed words replace the whole `CMD`. Row 3: only `ENTRYPOINT`, and `extra words` typed: they are **added after** the entrypoint. Rows 4 and 5: both are set, so `CMD` is the default argument list of the entrypoint; typing arguments replaces `CMD` but keeps the entrypoint. Row 6: `--entrypoint` is the only way to replace the entrypoint itself. The note at the bottom is the whole rule in one line.

**1. The experiment, as real output.** Three small images were built, each with a different Dockerfile ending:

```
three images, each with a different Dockerfile body:

--- ce-cmd:1
CMD ["echo", "from CMD"]
--- ce-ep:1
ENTRYPOINT ["echo", "from ENTRYPOINT"]
--- ce-both:1
ENTRYPOINT ["echo", "ENTRYPOINT says:"]
CMD ["default argument"]

$ docker run --rm ce-cmd:1
from CMD
$ docker run --rm ce-cmd:1 echo replaced   (arguments after the image REPLACE CMD)
replaced

$ docker run --rm ce-ep:1
from ENTRYPOINT
$ docker run --rm ce-ep:1 extra words   (arguments after the image are ADDED after ENTRYPOINT)
from ENTRYPOINT extra words

$ docker run --rm ce-both:1
ENTRYPOINT says: default argument
$ docker run --rm ce-both:1 my own argument   (ENTRYPOINT stays, CMD is replaced)
ENTRYPOINT says: my own argument
$ docker run --rm --entrypoint echo ce-both:1 replaced the entrypoint   (--entrypoint replaces ENTRYPOINT)
replaced the entrypoint
```

**How to read this output:** every pair of runs is one row of the diagram. With only `CMD`, a typed `echo replaced` swapped the command and printed `replaced`. With only `ENTRYPOINT`, the typed words were added, and the output is `from ENTRYPOINT extra words`. With both, the first run prints `ENTRYPOINT says: default argument` (the entrypoint plus the default argument), and the second prints `ENTRYPOINT says: my own argument`: `CMD`'s `default argument` was replaced and the entrypoint stayed. The last run uses `--entrypoint echo` and prints only `replaced the entrypoint`: the entrypoint was replaced, and so the old `ENTRYPOINT`'s words are not there any more.

**2. Shell form against exec form.** Both `CMD` and `ENTRYPOINT` (and `RUN`, in [section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run)) can be written two ways:

| form | how it is written | what Docker runs |
|---|---|---|
| exec form | `CMD ["python3", "shell.py"]` (a JSON list, double quotes) | `python3 shell.py` directly |
| shell form | `CMD python3 shell.py` | `/bin/sh -c "python3 shell.py"` |

The difference shows when the container must stop. Doc 01 explained ([doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)) that `docker stop` sends the signal **SIGTERM** to the container's process 1 (a polite "please finish and leave"), waits 10 seconds, and then, if the process is still there, sends **SIGKILL** (it cannot be refused). The test program `shell.py` handles SIGTERM correctly: it prints `got SIGTERM, leaving` and exits with code 0. It was started both ways, and the containers were stopped:

![Shell form against exec form](../diagrams/doc02_shell_vs_exec.png)

**How to read this diagram:** two columns, same program, different `CMD` spelling. On the left (red), the shell form: **process 1 is `/bin/sh`**, and the Python program is only its child (process 6). `docker stop` sends SIGTERM to process 1, the shell, and the shell does not pass the signal on to the child. Ten seconds later Docker sends SIGKILL and the container dies with exit code 137, **without** the program ever printing its goodbye. On the right (green), the exec form: **process 1 is the program itself**, so it receives SIGTERM, prints "got SIGTERM, leaving", and exits with code 0 straight away.

```
shell.py: a program that handles SIGTERM (prints "got SIGTERM, leaving" and exits 0)

--- shell form:  CMD python3 shell.py
$ docker exec sf ps -ef
UID          PID    PPID  C STIME TTY          TIME CMD
root           1       0  1 11:31 ?        00:00:00 /bin/sh -c python3 shell.py
root           6       1  3 11:31 ?        00:00:00 python3 shell.py
root           7       0 60 11:31 ?        00:00:00 ps -ef
$ docker stop sf
docker stop took about 10 seconds, exit code 137
worker started

--- exec form:  CMD ["python3", "shell.py"]
$ docker exec ef ps -ef
UID          PID    PPID  C STIME TTY          TIME CMD
root           1       0  6 11:31 ?        00:00:00 python3 shell.py
root           8       0 80 11:31 ?        00:00:00 ps -ef
$ docker stop ef
docker stop took about 0 seconds, exit code 0
got SIGTERM, leaving
```

**How to read this output:**

- `docker exec sf ps -ef` lists the processes inside the shell-form container: process 1 is `/bin/sh -c python3 shell.py` and the Python program is process 6, whose parent (`PPID`) is 1. The shell is in front of it.
- `docker stop sf` took about 10 seconds and the exit code was 137 (128 plus 9, the number of SIGKILL). The log only says `worker started`: the program never saw SIGTERM and never got to clean up.
- In the exec-form container, `ps -ef` shows only `python3 shell.py` as process 1. `docker stop ef` took about 0 seconds, the exit code was 0, and the log shows `got SIGTERM, leaving`: the program was told, said goodbye, and left.
- Why it matters in real life: a service that needs a moment to finish its current requests, close database connections or flush a log **can only do it if it receives SIGTERM**. With the shell form, every deploy waits 10 seconds for each container and then kills it. With the exec form, it stops cleanly and quickly. This is the reason the FastAPI Dockerfile of [section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) writes `CMD ["python3", "-m", "uvicorn", ...]` as a list.

**3. A short list of habits that follow.** Write `CMD` and `ENTRYPOINT` in the exec form. Use `ENTRYPOINT` when the image is a tool (fixed program, changing arguments); use only `CMD` when the image is a service that someone may want to run something else in. If you really need a shell (variables, pipes), start it yourself and end with `exec` so the real program replaces the shell: `CMD ["/bin/sh", "-c", "exec python3 app.py"]`. That last pattern was not run here; it is the documented fix, and the experiment above shows the cause it fixes.

### Connecting back

The simple version said `ENTRYPOINT` is the program, `CMD` its default words, typed words replace `CMD`, only `--entrypoint` replaces `ENTRYPOINT`, and the exec form starts the program directly while the shell form puts a shell in front. The runs show all of it: the six combinations of the diagram printing exactly what the rule predicts, and the same program stopping in 0 seconds with a clean goodbye when it is process 1, and in 10 seconds with a kill (exit code 137) when a shell is in front of it.
