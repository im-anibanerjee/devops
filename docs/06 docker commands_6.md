# 06 — The Docker commands to remember, part 6 of 6: every helper file in full, how the output was captured, and the questions

Parts 1 to 5 took the Docker commands apart. This last part has three jobs. It prints **every file** the demonstrations used, in full, so that the doc can be followed from the page alone ([section 15](#15-every-helper-file-of-this-doc-in-full)). It says exactly what was run for real, what was a stand-in and what was a labelled sample, including three surprises that are kept on purpose ([section 16](#16-how-the-output-in-this-doc-was-actually-captured)). And it gives the interview questions with short answers, and the eight solved practice questions ([section 17](#17-interview-questions-and-practice-questions)).

**Common questions about this part, and where each one is answered:**

- What do the Dockerfiles and the Compose file of this doc contain, line by line? → [section 15](#15-every-helper-file-of-this-doc-in-full)
- Which commands were run for real, which were samples, and what surprised me? → [section 16](#16-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about these commands, and what is a good short answer? → [section 17](#17-interview-questions-and-practice-questions)
- Where are the practice questions, and how do I run them? → [section 17](#17-interview-questions-and-practice-questions)

---

## 15. Every helper file of this doc, in full

### Simple version

Everything the runs needed is five small files. They are printed here in full, with the line numbers, and each is explained line by line. If you type them in as shown, in a folder of your own, every command of this doc works the same on your machine.

### Real-life example

The ingredient list printed at the end of a recipe book: if the chapters say "use the sauce from the sauce page", the list tells you exactly what is in that sauce, so you can cook without flipping back and forth.

### Real-world use case

A runbook that links to a file in a repository breaks when the file moves. A runbook that prints the file inside it does not. That is why the series prints every file ([doc 04 section 12](04%20docker%20compose_5.md#12-every-helper-file-of-this-doc-in-full) and [doc 05 section 10](05%20docker%20security%20and%20production_4.md#10-every-helper-file-of-this-doc-in-full) do the same for their files).

### Technical deep dive

**1. `commands/hello/Dockerfile`: the small web image `d06-hello:1`.** Build it with `docker build -t d06-hello:1 hello` ([section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove)).

```
1  # a tiny web image for the docker commands doc
2  FROM pybase:2
3  LABEL d06=1
4  WORKDIR /site
5  COPY index.html .
6  ENV GREETING=hello
7  EXPOSE 8000
8  CMD ["python3", "-m", "http.server", "8000"]
```

**What each line does:**

- Line 1 is a comment (lowercase, as in every Dockerfile of the series).
- Line 2, `FROM pybase:2`, starts from the stand-in base image. On your machine write `FROM python:3.13-slim` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)).
- Line 3, `LABEL d06=1`, puts a label on the image. The `prune --filter label=d06=1` commands of [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) use it to touch only these images.
- Line 4, `WORKDIR /site`, creates the folder `/site` and makes it the working folder.
- Line 5, `COPY index.html .`, copies the page from the build context into `/site`.
- Line 6, `ENV GREETING=hello`, a default environment variable; `-e` overrides it at run time ([section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags)).
- Line 7, `EXPOSE 8000`, documents the port; it publishes nothing.
- Line 8, `CMD [...]`, the default command: Python's built-in web server on port 8000, which serves the files of the working folder.

**2. `commands/hello/index.html`: the one page.**

```
1  <h1>hello from the d06 demo image</h1>
```

**What each line does:** one line of HTML with a heading; this is what `curl` printed in the runs.

**3. `commands/all/Dockerfile`: one example of every common instruction.** Build it with `docker build --build-arg BUILD_NOTE=from-the-command-line -t d06-all:1 all` ([section 14](06%20docker%20commands_5.md#14-the-dockerfile-instructions-as-a-quick-table)).

```
 1  # one example of every common instruction, for reading with docker image inspect
 2  FROM pybase:2
 3  LABEL d06=1 purpose="instruction tour"
 4  ARG BUILD_NOTE=none
 5  ENV APP_MODE=demo
 6  WORKDIR /srv
 7  COPY note.txt .
 8  RUN echo "built with note: $BUILD_NOTE" > built.txt
 9  USER 1000:1000
10  EXPOSE 8000
11  VOLUME /srv/data
12  STOPSIGNAL SIGINT
13  HEALTHCHECK --interval=30s --timeout=3s CMD ["python3", "-c", "print('ok')"]
14  ENTRYPOINT ["python3", "-c"]
15  CMD ["print(open('/srv/note.txt').read())"]
```

**What each line does:**

- Line 1 is a comment. Line 2 is the same base image as above.
- Line 3, `LABEL d06=1 purpose="instruction tour"`, two labels in one instruction (the quotes keep the space in the second value).
- Line 4, `ARG BUILD_NOTE=none`, a build-time variable with a default; `--build-arg` changes it. It is **not** available at run time.
- Line 5, `ENV APP_MODE=demo`, a variable that is available at run time.
- Line 6, `WORKDIR /srv`, the folder for the next instructions and for the container.
- Line 7, `COPY note.txt .`, copies the next file into `/srv`.
- Line 8, `RUN echo "built with note: $BUILD_NOTE" > built.txt`, runs at build time and writes the `ARG` into a file, to prove that the argument existed during the build.
- Line 9, `USER 1000:1000`, the user for everything after it and for the container.
- Line 10, `EXPOSE 8000`, documentation of the port.
- Line 11, `VOLUME /srv/data`, declares an anonymous-volume folder.
- Line 12, `STOPSIGNAL SIGINT`, the signal `docker stop` sends first.
- Line 13, `HEALTHCHECK --interval=30s --timeout=3s CMD [...]`, the command Docker runs every 30 seconds with a 3-second time limit; here it just prints `ok`.
- Line 14, `ENTRYPOINT ["python3", "-c"]`, the program; line 15, `CMD ["print(open('/srv/note.txt').read())"]`, its default argument: Python code that prints the note.

**4. `commands/all/note.txt`: the file that Dockerfile copies.**

```
1  a note kept inside the image
```

**What each line does:** one line of text; the image prints it when run with no arguments.

**5. `commands/compose.yaml`: two services and a tool.** Run it with `docker compose up -d --build` from the folder that holds `compose.yaml` and `hello/` ([section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run)).

```
 1  # compose file for the docker commands doc: two services and one tool
 2  name: d06-demo
 3  services:
 4    web:
 5      build: ./hello
 6      image: d06-hello:1
 7      ports:
 8        - "127.0.0.1:20610:8000"
 9      environment:
10        GREETING: hello from compose
11      volumes:
12        - notes:/notes
13      healthcheck:
14        test: ["CMD", "python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/')"]
15        interval: 5s
16        timeout: 3s
17        retries: 3
18    ticker:
19      image: d06-hello:1
20      command: ["sh", "-c", "i=0; while true; do i=$$((i+1)); echo tick $$i; sleep 2; done"]
21      depends_on:
22        web:
23          condition: service_healthy
24    tool:
25      image: d06-hello:1
26      profiles: ["tools"]
27      entrypoint: ["python3", "-c"]
28      command: ["import os; print('tool sees GREETING =', os.environ['GREETING'])"]
29  volumes:
30    notes:
```

**What each line does:**

- Line 1 is a comment. Line 2, `name: d06-demo`, sets the project name, so containers, the network and the volume start with `d06-demo`.
- Line 3, `services:`, starts the list of services.
- Lines 4 to 17 define `web`: `build: ./hello` builds from that folder (line 5), `image: d06-hello:1` names the result (line 6), `ports` publishes host port 20610 on the loopback address only (lines 7 and 8), `environment` sets `GREETING` (lines 9 and 10), `volumes` mounts the named volume `notes` at `/notes` (lines 11 and 12), and `healthcheck` runs a Python one-liner that opens the page, every 5 seconds, with a 3-second limit and up to 3 failures (lines 13 to 17).
- Lines 18 to 23 define `ticker`: the same image, a command that prints `tick N` every 2 seconds (the `$$` is a literal `$` for the shell inside the container), and `depends_on` with `condition: service_healthy`, which makes it wait until `web` is healthy ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)).
- Lines 24 to 28 define `tool`: it is in the `tools` profile, so `docker compose up` does not start it ([doc 04 section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked)); its `entrypoint` and `command` print the `GREETING` variable.
- Lines 29 and 30 declare the volume `notes`; `docker compose down -v` deletes it.

**6. Small files made inside the runs.** Two more files appear only inside a command, and the command is shown in full where it is used: the made-up `demo.env` (`GREETING=from a file` and `MODE=demo`, made with `printf` in [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), item 2) and the Dockerfile of the `dang/` folder used in [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) (`FROM pybase:2`, `LABEL d06=1`, `COPY stamp.txt .`, made with `printf`).

### Connecting back

The simple version said five small files are everything the runs needed. They are the web image (two files), the instruction tour (two files) and the Compose file, each explained line by line above. The recipe-book story fits: the ingredient list is here, so the chapters could refer to "the web image" and "the instruction tour" without repeating them.

---

## 16. How the output in this doc was actually captured

### Simple version

Every command in this doc was typed on a real Docker engine and its real answer pasted in, except three groups that need a registry or a person at a keyboard, which are labelled. This section lists which is which, what stood in for what, and three things that did not go as expected. The surprises are kept because they teach more than the clean runs.

### Real-life example

A lab notebook that records not only the experiments that worked, but also the ones that failed, the instrument that was borrowed, and the measurements that were copied from a manual instead of taken.

### Real-world use case

When you quote a command in a ticket or an interview, you want to know whether you have seen it work. This section is the honest answer for every command of the doc. Where a run failed because of this machine (no registry), the failure is kept as proof of what the error looks like.

### Technical deep dive

**1. The machine and the engine.** Docker 29.10.2 (client and engine), Docker Compose 5.8.1, cgroup version 1, storage on the containerd image store (`docker info`, [section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)), 2 CPUs. The commands ran as the series' shared engine in the cloud workspace; nothing was run on the reader's laptop.

**2. Real runs.** All of these ran for real and the output in the doc is pasted from them (the run files are in the doc's own folder `docs/06/runs/`): `docker version`, `info`, `build` (four forms), `images`, `history`, `image inspect`, `tag`, `save`, `load`, `rmi` (with the refusal), `run` (about twenty forms), `create`, `start`, `ps` (flags and filters), `stop`, `restart`, `kill`, `pause`, `unpause`, `wait`, `update`, `rm`, `logs` (five forms), `exec`, `cp`, `diff`, `top`, `stats`, `port`, `network create`, `ls`, `inspect`, `connect`, `disconnect`, `rm`, `volume create`, `ls`, `inspect`, `rm`, bind mounts, `--mount`, `--tmpfs`, anonymous volumes, `docker compose config`, `up`, `ps`, `logs`, `exec`, `run`, `build`, `stop`, `start`, `restart`, `down`, `down -v`, `system df`, `container`, `image`, `volume`, `network` and `system prune`, `events`, `inspect --format` (many templates), and the exit codes 0, 1, 3, 125, 126, 127, 137 and 143.

**3. Stand-ins.** `pybase:2` stood in for `python:3.13-slim` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)): it has `sh`, `ls`, `cat`, `env`, `ps`, `sleep`, `id` and `python3`, and no `touch`, `true`, `rmdir`, `wget`, `curl` or `tar`, which is why some tests use Python or `sh -c true`. The registry name `registry.example.com` is made up (the series' Artifactory host, [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)).

**4. Labelled samples, not run here.** `docker login` (both forms) and a successful `docker push` ([section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull)): copied in spirit from the Docker documentation pages for `docker image push` and `docker login` (https://docs.docker.com/reference/cli/docker/image/push/ and https://docs.docker.com/reference/cli/docker/login/); the layer ids and the digest are made up. The description of a successful `docker pull` in [section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull) is a description, not an output.

**5. Not run at all.** `docker builder prune` and an unfiltered `docker system prune -a --volumes` (the engine is shared; the first run of `system prune` with a label filter already deleted shared build cache, see item 7); an interactive `docker run -it` (needs a terminal; run with a simulated one in [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time)); `docker search`; the Dockerfile instructions `ADD`, `SHELL` and `ONBUILD` (no image of this doc uses them, [section 14](06%20docker%20commands_5.md#14-the-dockerfile-instructions-as-a-quick-table)).

**6. Small edits to outputs.** Only these: the long list of 263 build cache ids in [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) is cut after three lines, marked in the run file; some run files were produced by a helper that prints `$ command`, the output and `(exit code N)` after a failing command; comment lines in the run files are lowercase. Container ids, times and process ids are of that run and will differ on your machine.

**7. What did not go as expected (kept on purpose).**

- **A label filter did not protect the build cache.** `docker system prune -f --filter label=d06=1` deleted its labelled container and network, but also 263 build cache objects without that label, 1.486 GB (`system df` went from 2.672 GB to 1.186 GB of cache). The cache is shared by every doc that builds on this engine, so later builds there may start from nothing; no image, container or volume was lost. Cause: not investigated beyond what the output shows.
- **No dangling image appeared.** Building the tag `d06-dang:1` twice with different content should leave one `<none>` image; `docker images --filter dangling=true --filter label=d06=1` showed none and `image prune` freed 0 B. Not investigated further.
- **Two commands of the first drafts did not work** and were corrected before the pasted runs: `touch` and `true` do not exist in `pybase:2` (the read-only test and the anonymous-volume test now use Python and `sh -c true`), and a container checked one second after `docker run -d` had not yet failed (the debug run now waits two seconds).

**8. Pending links.** The doc links forward to the kubectl and Kubernetes docs; those that are not written yet are resolved from their manifests and counted as pending by the checker.

### Connecting back

The simple version promised three kinds of statements: real, labelled sample, and surprise. They are above. The lab-notebook story fits: the borrowed instrument is the stand-in image, the measurement copied from a manual is the labelled sample, and the failed experiments (the build cache that was deleted, the dangling image that never showed up) are written down as they happened. The first of these is the one that must be told to anyone who uses a label filter and expects every kind of object to respect it.

---

## 17. Interview questions and practice questions

### Simple version

These are the questions an interviewer asks about the Docker command line, each with a short plain answer, a technical answer, and a link to the section that proves it. After them come the eight practice questions, solved, in a file you can run.

### Real-life example

A driving test has two parts: the examiner asks "what does this sign mean?" and then you drive. The questions below are the first part; the practice file is the second.

### Real-world use case

"What is the difference between `docker stop` and `docker kill`?" and "What does `docker system prune` delete?" are asked in almost every Docker screening. The answers below come from runs, so you can say "I have seen this".

### Technical deep dive

**1. What is the difference between `docker run` and `docker exec`?** Plain: `run` makes a **new** container; `exec` does one more thing inside a container that is **already running**. Technical: `run` is `create` plus `start` from an image with all the flags; `exec` starts an additional process in the namespaces of a running container and ends when that process ends; the container keeps running. → [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port).

**2. What is the difference between `docker stop` and `docker kill`?** Plain: `stop` asks politely, `kill` does not. Technical: `stop` sends SIGTERM (or the image's `STOPSIGNAL`), waits `-t` seconds (10 by default), then SIGKILL; `kill` sends SIGKILL at once. A program that ignores SIGTERM makes `stop` take the whole timeout and leaves exit code 137; with `--init` it ends with 143. → [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm), [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method).

**3. What is the difference between `docker ps` and `docker ps -a`, and between `docker ps` and `docker container ls`?** Plain: `-a` also shows the stopped ones; the other pair is two spellings of one command. Technical: without `-a` only running containers; with `-a` Created and Exited too; `docker container ls` is the management form of the old `docker ps`. → [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm), [section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run).

**4. What does `-p 127.0.0.1:20601:8000` mean?** Plain: connections to port 20601 on this computer go to port 8000 in the container, and only from this computer. Technical: `[host address:]host port:container port`; host first; without an address the port opens on every interface. `EXPOSE` publishes nothing. → [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does).

**5. What is the difference between `docker rm`, `docker rmi` and `docker prune`?** Plain: `rm` deletes a container, `rmi` deletes an image name, `prune` deletes everything of one kind that is unused. Technical: `rm -f` kills a running container first; `rmi` refuses when a container uses the image unless forced; each prune has its own idea of "unused". → [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm), [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove), [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family).

**6. A container exited. How do you find out why?** Plain: look at the list, then the log, then the exit code. Technical: `docker ps -a`, `docker logs NAME`, `docker inspect NAME --format '{{.State.ExitCode}} {{.State.OOMKilled}}'`, then `docker run --rm --entrypoint sh IMAGE` to look at the image; `docker events` shows whether the engine killed it. → [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method).

**7. What do exit codes 125, 126, 127, 137 and 143 mean?** Plain: 125 you mistyped Docker, 126 the program cannot be run, 127 it was not found, 137 it was killed, 143 it was asked to end and did. Technical: 125 is the docker command failing; 126 not executable; 127 not found in PATH; 137 is 128 plus SIGKILL (kill, stop timeout, OOM killer); 143 is 128 plus SIGTERM. → [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method).

**8. Named volume, bind mount or tmpfs?** Plain: a locker managed by Docker, a window onto your own folder, or a whiteboard in memory. Technical: named volume under Docker's data directory, survives `docker rm`; bind mount is a host path (`--mount` fails if it does not exist, `-v` creates it as root); tmpfs lives in memory and vanishes with the container. → [section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs), [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data).

**9. What is the difference between `docker compose down` and `docker compose down -v`?** Plain: the first keeps your data, the second deletes it. Technical: `down` removes containers and networks; `-v` also removes the named volumes declared in the file (data loss, [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)). → [section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run).

**10. What does `docker system prune` delete, and is it safe?** Plain: stopped containers, unused networks, dangling images and the build cache; not safe on a shared machine. Technical: `-a` adds all unused images, `--volumes` adds anonymous volumes (named volumes need `volume prune -a`); in a real run a label filter limited containers, networks and images but not the build cache. → [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family).

**11. How do you read one value out of `docker inspect`?** Plain: ask for it with `--format`. Technical: `docker inspect NAME --format '{{.State.Status}}'`; `{{json .Config.Env}}` prints JSON for `jq`; `range` loops over lists such as `.Mounts` and `.NetworkSettings.Networks`. → [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method).

**12. Why can one container reach another by name on one network and not on another?** Plain: only networks you create have the name phone book. Technical: user-defined bridge networks run an embedded DNS (127.0.0.11) that resolves container names and aliases; the default bridge does not. `docker network connect` adds a running container to another network. → [section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove), [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name).

**13. What does `docker build -t NAME:TAG .` do, and how do you see what is inside an image?** Plain: it builds an image from the Dockerfile in this folder and names it; `history` and `inspect` show what is inside. Technical: instructions run in order, one layer each, cached by input; `docker history` shows the instruction behind each layer (a build argument shows up there), `docker image inspect` shows user, entrypoint, cmd, env and ports. → [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove), [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it).

**14. What is the difference between `ENV` and `ARG`, and between `CMD` and `ENTRYPOINT`, as the command line sees it?** Plain: `ENV` is seen by the running program, `ARG` only while building; words after the image name replace `CMD` but are added after `ENTRYPOINT`. Technical: shown by `docker run --rm --entrypoint sh IMAGE -c 'echo [$BUILD_NOTE]'` (empty) and `--entrypoint` (the only way to replace the entrypoint). → [section 14](06%20docker%20commands_5.md#14-the-dockerfile-instructions-as-a-quick-table), [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters).

**15. Which command pushes an image to a registry, and what must you do first?** Plain: `docker push`, after tagging with the registry name and logging in. Technical: `docker tag IMG HOST/PATH/NAME:TAG`, `docker login HOST` (use `--password-stdin` in scripts), `docker push HOST/PATH/NAME:TAG`; the `Layer already exists` lines show the registry already had those layers. Labelled sample here. → [section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull), [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory).

**16. The practice questions.** Eight solved questions are in the practice file `06 docker commands.sh` in the `practice` folder. Each is a few commands, a lowercase note block, and the real output of every command, generated by running them. Run the file with `bash "06 docker commands.sh"` (it needs a bash shell and Docker; on your own machine write `python:3.13-slim` where it says `pybase:2`). The questions:

| No. | Question | Sections |
|---|---|---|
| 1 | build a small web image, run it with a name and a published port, call it, read its log and clean up | [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove), [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) |
| 2 | show the states Created, Running and Exited with `create`, `start`, `stop` and `ps -a` | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) |
| 3 | measure `docker stop` against `docker kill` and read the exit codes 137 and 143 | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm), [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) |
| 4 | show the exit codes 125, 126 and 127 and the rule that options go before the image | [section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run), [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) |
| 5 | show that `-e` beats `ENV`, that `--env-file` works, and read the value back with `inspect` | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) |
| 6 | create a network, show name lookup, `connect` and `disconnect`, and the refusal to remove a busy network | [section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove) |
| 7 | compare a named volume, a read-only bind mount and tmpfs | [section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs) |
| 8 | prune with label filters: container, image, volume (plain and with `-a`), network; never `system prune` | [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) |

### Connecting back

The simple version said the questions come first and the practice file second. Each answer above points to the section that holds the evidence, and in each, the plain answer is the simple version of the section and the technical answer is its deep dive. The driving-test story fits: the sixteen items are the examiner's questions, and the practice file is the drive, with the real output of every command next to it so you can compare yours.
