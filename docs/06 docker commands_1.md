# 06 — The Docker commands to remember, part 1 of 6: the folder, the table of commands, how a command is built, and images

This is doc 06 of the devops series, a **commands doc**: no new idea, only the commands. [Doc 01](01%20docker%20fundamentals_1.md) explained what a container is, [doc 02](02%20dockerfiles%20and%20images_1.md) built images with a Dockerfile, [doc 03](03%20docker%20networking%20and%20volumes_1.md) connected containers with networks and gave them volumes, [doc 04](04%20docker%20compose_1.md) wrote a whole application as one Compose file, and [doc 05](05%20docker%20security%20and%20production_1.md) locked containers down for production. Along the way those docs used about sixty different `docker` commands, each one in the middle of a story. This doc takes them out of the story and puts them side by side: the famous commands, what each one does, **what every word and flag of it means**, and the few that are worth knowing by heart. It is meant to be the page you open before an interview, or when you stand in front of a terminal and cannot remember the flag.

Everything was run for real on the Docker engine (29.10.2) shared by the series, with the same stand-in image as before: `pybase:2` in place of `python:3.13-slim` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) explains it), and the Accounts API image `accounts-api:1.0` from [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line). Two small images are built in this doc, `d06-hello:1` (a web server that serves one page) and `d06-all:1` (one example of every Dockerfile instruction). Docker Hub and every other registry are blocked on this machine, so `docker login`, `docker push` and `docker pull` of a real image are **labelled documentation samples**, not runs ([section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull)); the failed `docker pull` that this machine really gives is shown too. Every file the doc uses is printed in full in [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full).

The doc has six parts. Part 1 (this one): the folder ([section 1](#1-what-doc-06-adds-and-where-it-lives-the-folder-after-doc-06)), the table of commands to remember ([section 2](#2-the-commands-to-remember-one-table)), how a `docker` command is built, with the anatomy of `docker run` ([section 3](#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)), and the image commands ([section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove)). Part 2: registries ([section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull)), `docker run` and its flags ([section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags)) and the life of a container ([section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)). Part 3: looking inside a container ([section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)), networks ([section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove)) and volumes ([section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs)). Part 4: Compose ([section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run)) and cleanup and disk ([section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family)). Part 5: debugging ([section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method)) and the Dockerfile instructions ([section 14](06%20docker%20commands_5.md#14-the-dockerfile-instructions-as-a-quick-table)). Part 6: the files in full, how the output was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 06 add, and where does it live? → [section 1](#1-what-doc-06-adds-and-where-it-lives-the-folder-after-doc-06)
- Which commands should I know by heart, and where did the series use each? → [section 2](#2-the-commands-to-remember-one-table)
- How is a `docker` command put together? What is the difference between `docker ps` and `docker container ls`? Why do flags go before the image name? → [section 3](#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)
- What do `-d`, `--name`, `-p`, `-e`, `-v`, `--network`, `--user`, `--read-only`, `--memory` and `--cpus` mean, all in one command? → [section 3](#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run) and [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags)
- How do I build, list, tag, inspect, save, load and remove images? What does `docker history` show? → [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove)
- How do `docker login`, `docker push` and `docker pull` work, and what does a registry name look like? → [section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull)
- What is the difference between `create`, `start`, `run`, `stop`, `kill`, `restart`, `pause` and `rm`? → [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)
- How do I read logs, run a command inside a container, copy files, see processes and resource use? → [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)
- How do I create a network, connect a running container to it, and why do names only work on user-defined networks? → [section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove)
- What is the difference between a named volume, a bind mount and tmpfs? → [section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs)
- What do `docker compose up -d --build`, `down -v`, `logs -f`, `exec`, `run` and `config` do? → [section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run)
- What does each `prune` command really delete, and how do I see where the disk space went? → [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family)
- A container will not start or will not answer: which commands, in which order? What do exit codes 125, 126, 127, 137 and 143 mean? → [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method)
- Which Dockerfile instructions are there, in one table? → [section 14](06%20docker%20commands_5.md#14-the-dockerfile-instructions-as-a-quick-table)
- What are the interview questions and the solved practice questions? → [section 17](06%20docker%20commands_6.md#17-interview-questions-and-practice-questions)

---

## 1. What doc 06 adds, and where it lives: the folder after doc 06

### Simple version

Doc 06 adds **six doc files** (this doc is split in six parts), **five diagrams**, **one practice file** with eight solved questions, and one small folder, `docker/commands/`, that holds the files the demonstrations need: a two-line web image, a Dockerfile that uses every instruction once, and a Compose file with two services and a tool. Nothing else changes. The folder is only there so that every run in this doc can be repeated; every file in it is printed in full in [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full), so you can type it in from the page alone.

### Real-life example

A cookbook that already has chapters on soups, bread and sauces (docs 01 to 05) gets a thin card on the fridge door: "oven 180 degrees, bread 35 minutes, soup 20 minutes". The card contains nothing the chapters did not say. Its job is speed: you do not want to read a chapter when the oven is waiting.

### Real-world use case

Teams keep a page like this in their wiki ("the ten Docker commands we use every day") because new colleagues and on-call engineers need the exact words quickly. In an interview the same page is the answer to "which command shows why a container exited?" and "what is the difference between `docker stop` and `docker kill`?". The later commands docs of the series do the same for Kubernetes (doc 11, doc 13, doc 15, doc 17, and the full kubectl and Helm cheat sheet, doc 20); they are not written yet.

### Technical deep dive: proven for real

**1. The folder after doc 06.** NEW marks what this doc adds; the other lines are what earlier docs put there.

```
devops/
  docs/
    01 ... 05 ...                                     (unchanged)
    06 docker commands_1.md                           NEW  this part
    06 docker commands_2.md                           NEW
    06 docker commands_3.md                           NEW
    06 docker commands_4.md                           NEW
    06 docker commands_5.md                           NEW
    06 docker commands_6.md                           NEW
  diagrams/
    doc01_*.png ... doc05_*.png                       (unchanged)
    doc06_run_anatomy.png                             NEW
    doc06_life_cycle.png                              NEW
    doc06_image_flow.png                              NEW
    doc06_prune_matrix.png                            NEW
    doc06_debug_flow.png                              NEW
  practice/
    01 ... 05 ...                                     (unchanged)
    06 docker commands.sh                             NEW  eight solved questions
  docker/
    accounts-api/                                     (unchanged, doc 02)
    networking/                                       (unchanged, doc 03)
    compose/accounts/                                 (unchanged, doc 04)
    hardened/                                         (unchanged, doc 05)
    commands/                                         NEW
      hello/Dockerfile                                NEW  the small web image d06-hello:1
      hello/index.html                                NEW  the one page it serves
      all/Dockerfile                                  NEW  one example of every common instruction
      all/note.txt                                    NEW  the file that Dockerfile copies
      compose.yaml                                    NEW  two services (web, ticker) and a tool in the tools profile
```

**How to read this output:** the tree is the structure of the notes repository after this doc. Only the five lines marked NEW under `commands/` are files you would type; the doc files, diagrams and the practice file are the delivered result. All names that the demonstrations create in the engine start with `d06-` (images, containers, networks and volumes) and every host port is between 20600 and 20699, so they cannot collide with the names of other docs ([doc 03 section 1](03%20docker%20networking%20and%20volumes_1.md#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03) explains why the series keeps such prefixes).

**2. What was and was not run.** Every command in this doc was run on the shared engine, except those labelled "sample ... not run here": `docker login`, `docker push`, and a successful `docker pull`, all of which need a registry ([section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull)). The full account is in [section 16](06%20docker%20commands_6.md#16-how-the-output-in-this-doc-was-actually-captured).

### Connecting back

The simple version said the doc adds a card for the fridge door and a small folder to repeat the runs. The tree shows exactly that: six new doc parts, five diagrams, one practice file, and one folder of five small files. The real-life example said the card contains nothing new, and that holds: each command here was already used in a doc between 01 and 05, and the table in the next section says which.

---

## 2. The commands to remember: one table

### Simple version

Out of everything Docker can do, about fifty commands cover nearly every day of work. The table below lists them with one plain line each, the section of this doc that explains the command part by part, and the place in the series where the command was used for real. If you remember only a handful, remember these: `docker run`, `docker ps`, `docker logs`, `docker exec`, `docker build`, `docker compose up`, `docker inspect`, and `docker system prune` with its warning.

### Real-life example

The phrase book of a country you visit: "hello", "thank you", "how much", "where is the station", "help". You do not learn the language, you learn the sentences that get you through the day, each with a word-for-word translation so you can change one word when you need to.

### Real-world use case

An on-call engineer paged at night does not read a manual. The sequence is `docker ps -a`, `docker logs --tail 100 NAME`, `docker inspect NAME --format ...`, `docker exec -it NAME sh`, `docker stats --no-stream`. The table groups the commands so the sequence is easy to find, and [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) turns it into a method with a diagram.

### Technical deep dive

**1. The table.** The first column is the command with its usual flags (the words in capitals are what you replace). The second says what it does. The third points into this doc, where the command has its own block with every word explained and a real run. The fourth points to the place in the series that used it.

| Command | What it does in one line | Explained in | Used in the series |
|---|---|---|---|
| `docker version` / `docker info` | versions of client and engine; facts about the engine (storage driver, cgroup version, CPUs) | [section 3](#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run) | [doc 01 section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc) |
| `docker build -t NAME:TAG DIR` | build an image from the Dockerfile in DIR | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it) |
| `docker build --no-cache` / `--build-arg K=V` / `-f FILE` / `--target STAGE` | ignore the cache; pass a build argument; pick another Dockerfile; stop at a stage | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes), [doc 02 section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image) |
| `docker images` / `docker image ls` | list local images | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker tag SRC NEWNAME` | add a second name to an image (no copy) | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared) |
| `docker history IMAGE` | the layers of an image and the instruction behind each | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of), [doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) |
| `docker image inspect IMAGE` | the image's settings as JSON (user, env, cmd, ports, labels) | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) |
| `docker save -o FILE IMAGE` / `docker load -i FILE` | write an image to a tar file and read it back | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) |
| `docker rmi IMAGE` | remove an image name (and the image when the last name goes) | [section 4](#4-images-build-list-tag-history-inspect-save-load-and-remove) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker login` / `docker push` / `docker pull` | sign in to a registry; upload an image; download an image | [section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull) | [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| `docker run -d --name N -p H:C IMAGE` | create and start a container in the background, with a name and a published port | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time), [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) |
| `docker run --rm IMAGE CMD` | run one command in a throwaway container | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker run -e K=V` / `--env-file F` | give the program environment variables | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags) | [doc 04 section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) |
| `docker run -v VOL:/path` / `-v ./dir:/path:ro` | mount a named volume or a host folder | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs) | [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data) |
| `docker run --network NET` | join a user-defined network | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags), [section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove) | [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) |
| `docker run --user U:G --read-only --memory 64m --cpus 0.5` | run as a normal user, with a read-only root, with a memory and CPU budget | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags) | [doc 05 section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| `docker run -it IMAGE sh` | an interactive shell in a new container | [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker ps` / `docker ps -a` | list running containers / all containers | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker create` / `docker start` | make a container without starting it / start an existing one | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) |
| `docker stop` / `docker kill` | ask a container to end (SIGTERM, then SIGKILL) / kill it at once | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does), [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| `docker restart` / `docker pause` / `docker unpause` | stop and start; freeze; thaw | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| `docker wait NAME` | block until the container ends, print its exit code | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) |
| `docker update --memory M --restart POLICY NAME` | change limits or the restart policy of an existing container | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| `docker rm NAME` / `docker rm -f NAME` | remove a stopped container / force-remove a running one | [section 7](06%20docker%20commands_2.md#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker logs -f --tail N NAME` | read what the container printed; follow it live | [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time), [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| `docker exec -it NAME sh` | one more program (often a shell) inside a running container | [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker cp SRC DEST` | copy a file between host and container | [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) |
| `docker top NAME` / `docker diff NAME` | processes in the container; files changed against the image | [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) | [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| `docker stats --no-stream` | one reading of CPU, memory, network and process count | [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) | [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| `docker port NAME` | which host ports a container publishes | [section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) | [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) |
| `docker network create` / `ls` / `inspect` | make, list and describe networks | [section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove) | [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) |
| `docker network connect` / `disconnect` / `rm` | add or remove a container on a network; delete a network | [section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove) | [doc 03 section 6](03%20docker%20networking%20and%20volumes_2.md#6-keeping-networks-apart-and-a-container-on-two-networks) |
| `docker volume create` / `ls` / `inspect` / `rm` | manage named volumes | [section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs) | [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data), [doc 03 section 9](03%20docker%20networking%20and%20volumes_4.md#9-backing-up-and-restoring-a-volume-with-a-throwaway-container) |
| `docker compose up -d --build` | build what is needed and start every service | [section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run) | [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| `docker compose down` / `down -v` | remove containers and network / also the named volumes | [section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run) | [doc 04 section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time) |
| `docker compose ps` / `logs -f` / `exec` / `run --rm` | list services; read logs of all; run inside a service; one-off container | [section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run) | [doc 04 section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time), [doc 04 section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) |
| `docker compose config` | print the merged, checked file | [section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run) | [doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files), [doc 04 section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) |
| `docker system df` | where the disk space went | [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) | [doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) |
| `docker container prune` / `image prune` / `volume prune` / `network prune` | delete stopped containers / dangling images / anonymous volumes / unused networks | [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) | [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) |
| `docker system prune` | several prunes at once, and the build cache (read the warning) | [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family) | [doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes) |
| `docker inspect NAME --format '{{.State.ExitCode}}'` | read one fact out of the full description | [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) | [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time), [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| `docker events` | the engine's own diary of what happened | [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) | [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| exit codes 0, 1, 125, 126, 127, 137, 143 | what the number in `Exited (N)` says | [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) | [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) |

**How to read this table:** read a row from left to right: the command, what it does, where this doc takes it apart word by word, and where an earlier doc ran it inside a story. Words in capitals (NAME, IMAGE, DIR) are what you replace with your own. `docker ps` and `docker container ls` are the same command, as are `docker images` and `docker image ls` ([section 3](#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)), so the table lists the short spelling most people type. The commands for Kubernetes that correspond to these (`kubectl run`, `kubectl logs`, `kubectl exec`, `kubectl get pods`) are laid out next to the Docker ones in [doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means).

**2. The ten to know by heart.** If time is short: `docker run`, `docker ps -a`, `docker logs`, `docker exec`, `docker build`, `docker inspect --format`, `docker stop`, `docker rm`, `docker compose up -d` and `docker compose down`. Everything else can be looked up with `docker COMMAND --help`.

### Connecting back

The simple version promised a short list with one plain line each, and the table has about forty rows, each tied to a section and to a place where the series ran it. The real-life example said you learn sentences with a word-for-word translation: that is the next sections, where each row of the table becomes a block with a table of its parts. The on-call sequence from the use case is the `ps`, `logs`, `inspect`, `exec` and `stats` rows of the table, and [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) puts them in order.

---

## 3. How a docker command is built, and the anatomy of docker run

### Simple version

Every Docker command is built the same way: the word `docker`, then **what you want to talk about** (a container, an image, a network), then **what you want done** (list it, remove it), then options. Options that change how the command works go **before** the name of the thing; anything after the image name in `docker run` is not for Docker at all, it is the program that will run inside the container. Docker also keeps a shorter old way to write the most common commands: `docker ps` and `docker container ls` do the same job.

### Real-life example

Ordering at a counter: "a large coffee, oat milk, no sugar, to take away". The big thing first, then the options that change it. If you say "to take away" after the coffee has been handed to someone else, it goes to them, not to you. In `docker run`, words after the image name go to the container's program, not to Docker.

### Real-world use case

The most common beginner error in real life is `docker run IMAGE --rm` or `docker run IMAGE -p 8000:8000`: the option is placed after the image name, Docker does not read it, and the container either fails to start or starts without the port. Knowing the shape also helps you read a command in a README in two seconds: find the image name, everything before it is Docker's, everything after it is the program's.

### Technical deep dive: proven for real

**1. `docker version` and `docker info --format '...'`: who is talking to whom.**

- What it does: `docker version` prints the version of the **client** (the `docker` program you type) and the **server** (the engine, `dockerd`). `docker info` prints facts about the engine. [doc 01 section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc) explains why there are two programs.
- What every part means:

| Part | Meaning |
|---|---|
| `docker` | the client program |
| `version` / `info` | the command: versions / facts about the engine |
| `--format '...'` | a Go template that picks fields; without it the whole report is printed |
| `{{.Client.Version}}`, `{{.Server.Version}}` | fields of `docker version` |
| `{{.Containers}}`, `{{.Images}}`, `{{.Driver}}`, `{{.CgroupVersion}}`, `{{.NCPU}}` | fields of `docker info`: container count, image count, storage driver, cgroup version (1 or 2), CPU count |

- Example and output (real run):

```
# the client and the server are two programs
$ docker version --format 'client {{.Client.Version}}, server {{.Server.Version}}'
client 29.10.2, server 29.10.2

# a few facts about the engine, picked with a template
$ docker info --format 'containers={{.Containers}} images={{.Images}} storage={{.Driver}} cgroup={{.CgroupVersion}} cpus={{.NCPU}}'
containers=0 images=39 storage=overlayfs cgroup=1 cpus=2

# the first words of the help text
$ docker --help | sed -n 1,12p
Usage:  docker [OPTIONS] COMMAND

A self-sufficient runtime for containers

Common Commands:
  run         Create and run a new container from an image
  exec        Execute a command in a running container
  ps          List containers
  build       Build an image from a Dockerfile
  bake        Build from a file
  pull        Download an image from a registry
  push        Upload an image to a registry
```

**How to read this output:** the first command says client and server are both 29.10.2 (they can differ: a newer client can talk to an older engine). The second shows what the engine here is made of: no containers at that moment, 39 images, the `overlayfs` storage driver (the containerd image store), **cgroup version 1** (this matters for the limit flags of [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count): the limits work, but the files are in a different place than on a cgroup v2 machine), and 2 CPUs. The last command prints the first lines of the help: the commands you use most are listed first.

- Remember: when `docker` says it cannot connect to the Docker API, the **server** is not running or you have no permission for its socket; the client alone cannot do anything.

**2. The short form and the management form.**

- What it does: Docker has two spellings for most commands. The short ones (`docker ps`, `docker images`, `docker rm`) come from the early days. The management form groups commands by thing: `docker container ls`, `docker image ls`, `docker network ls`, `docker volume ls`. Both do exactly the same.
- What every part means:

| Part | Meaning |
|---|---|
| `docker container` | the thing: containers (others: `image`, `network`, `volume`, `system`, `compose`) |
| `ls` | the action: list (others: `inspect`, `rm`, `prune`) |
| `docker ps` | the old short spelling of `docker container ls` |
| `--help` | the help text of that exact command, with every option |

- Example and output (real run):

```
# two spellings of the same command: the short old one and the management form
$ docker run -d --name d06-s pybase:2 sleep 60
fb3c4e810641e84d2eee02ebcd49649edaeb4bab6bed6ba578c2bf6bfb417dbe

$ docker ps --format '{{.Names}} {{.Status}}'
d06-s Up Less than a second

$ docker container ls --format '{{.Names}} {{.Status}}'
d06-s Up Less than a second

$ docker image ls --format '{{.Repository}}' 'pybase*'
pybase
pybase

$ docker images --format '{{.Repository}}' 'pybase*'
pybase
pybase

# every command and sub-command has its own help
$ docker container ls --help | sed -n 1,4p
Usage:  docker container ls [OPTIONS]

List containers

# options go before the image name; words after the image name belong to the container
$ docker run --rm pybase:2 echo --rm
--rm

$ docker run pybase:2 --rm
docker: Error response from daemon: failed to create task for container: failed to create shim task: OCI runtime create failed: runc create failed: unable to start container process: error during container init: exec: "--rm": executable file not found in $PATH

Run 'docker run --help' for more information
(exit code 127)

$ docker rm -f d06-s
d06-s
```

**How to read this output:** `docker ps` and `docker container ls` print the same line for the container `d06-s`; `docker images` and `docker image ls` print the same two names. `docker container ls --help` shows the help of exactly that command. The last two commands show the **position rule**. `docker run --rm pybase:2 echo --rm` puts `--rm` after the image name, so Docker does not read it: it is handed to `echo`, which prints it. `docker run pybase:2 --rm` has no command at all except `--rm`, so the engine tries to start a program called `--rm` and fails with exit code 127 ("executable file not found"). Neither is an error in Docker's parser: the words simply belong to the container.

- Remember: **options first, then the image, then the program and its words.** And `--name x` and `--name=x` are the same.

**3. The anatomy of `docker run`.** The command below is used in [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags) with a real run. The diagram takes it apart; each box is one flag from the command.

![the parts of a docker run command](../diagrams/doc06_run_anatomy.png)

**How to read this diagram:** the two lines at the top are one command, wrapped. Below, every flag has its own box: the box title is the flag as typed, the text is what it does. Colours group the flags by job. Amber is "how it runs" (`-d`, `--name`), blue is the network side (`--network`, and `-p`, which says which host address and port reach which container port), purple is data and settings (`-e`, `-v`), red is safety (`--user`, `--read-only`), green is the budget and recovery (`--memory`, `--cpus`, `--restart`). The two grey boxes at the end are the only parts that are not options: the image (`d06-hello:1`, required) and, optionally, a command to run instead of the image's own. Everything left of the grey boxes is for Docker; the command at the right, if any, is for the container.

### Connecting back

The simple version said every command has the shape docker, thing, action, options, and that words after the image go to the program. The runs confirm both: `docker container ls` and `docker ps` print the same, and `--rm` after the image became the program's word. The anatomy diagram is the real-life coffee order drawn out, and each flag of it gets its own block, with a real run, in [section 6](06%20docker%20commands_2.md#6-docker-run-and-its-everyday-flags).

---

## 4. Images: build, list, tag, history, inspect, save, load and remove

### Simple version

An image is the frozen recipe-and-ingredients package that a container starts from ([doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)). These commands make an image (`build`), look at the list (`images`), give one a second name (`tag`), look inside it without running it (`history`, `inspect`), pack it into one file and unpack it again (`save`, `load`), and delete it (`rmi`). None of them starts a container.

### Real-life example

A library of boxed board games. `build` makes a new box from a rule book and pieces. `images` is the shelf list. `tag` sticks a second label on the same box (still one box). `history` is reading the packing list on the lid, line by line. `save` copies the box into a travel case to hand to a friend, `load` unpacks the travel case on the friend's shelf, and `rmi` takes a box off the shelf (a box that someone is playing with cannot be taken).

### Real-world use case

A pipeline ([doc 24 section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)) runs `docker build -t NAME:TAG .`, then `docker tag` to add the registry name, then `docker push` ([section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull)). On a machine with no internet, an operator carries an image as a file with `docker save` and `docker load`. When an image is suspiciously big, `docker history` shows which instruction made which layer ([doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)).

### Technical deep dive: proven for real

The runs of this section start from the folder of [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full) (`hello/` and `all/`). The first run builds the small web image; the second builds the instruction tour image.

**1. `docker build -t NAME:TAG DIR`: make an image.**

- What it does: reads the `Dockerfile` in `DIR`, runs its instructions one by one and stores the result as an image with the name you gave. Each instruction becomes a layer; layers whose input did not change come from the cache ([doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)).
- What every part means:

| Part | Meaning |
|---|---|
| `docker build` | the command (the same as `docker image build`) |
| `-t d06-hello:1` | tag: the name `d06-hello` and the tag `1` to give the result; without `-t` the image has only an id |
| `hello` | the build context: the folder sent to the engine; `COPY` can only use files inside it ([doc 02 section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build)) |
| `--no-cache` | ignore every cached step and run them all |
| `--build-arg BUILD_NOTE=...` | give a value to an `ARG` of the Dockerfile ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)) |
| `-f all/Dockerfile` | use a Dockerfile with another name or place (default: `Dockerfile` in the context) |
| `--target NAME` | stop at the named stage of a multi-stage Dockerfile ([doc 02 section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)) |
| `-q` | quiet: print only the new image id |
| `--progress=plain` | print the plain, complete log instead of the live display |

- Example and output (real run; the pipe through `grep` keeps only the step lines, the full output is in [doc 02 section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it)):

```
# build an image from the folder hello and name it d06-hello:1 (only the step lines are kept, the full output is in doc 02)
$ docker build --no-cache --progress=plain -t d06-hello:1 hello 2>&1 | grep -E '^#[0-9]+ (\[|naming)'
#1 [internal] load build definition from Dockerfile
#2 [internal] load metadata for docker.io/library/pybase:2
#3 [internal] load .dockerignore
#4 [internal] load build context
#5 [1/3] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e
#6 [2/3] WORKDIR /site
#7 [3/3] COPY index.html .
#8 naming to docker.io/library/d06-hello:1 done

# build it again with no change: the three steps come from the cache
$ docker build --progress=plain -t d06-hello:1 hello 2>&1 | grep -E '^#[0-9]+ (\[|CACHED|naming)'
#1 [internal] load build definition from Dockerfile
#2 [internal] load metadata for docker.io/library/pybase:2
#3 [internal] load .dockerignore
#4 [internal] load build context
#5 [1/3] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e
#6 [2/3] WORKDIR /site
#6 CACHED
#7 [3/3] COPY index.html .
#7 CACHED
#8 naming to docker.io/library/d06-hello:1 done

# other flags together: another dockerfile folder, a build argument, quiet output (prints only the image id)
$ docker build --no-cache -q --build-arg BUILD_NOTE=from-the-command-line -t d06-all:1 all
sha256:89f863dfec37adfcb117329ce00c52ab83446abe2716d84b56c458fed2336347

# list images, only mine
$ docker images 'd06-*'
IMAGE         ID             DISK USAGE   CONTENT SIZE   EXTRA
d06-all:1     89f863dfec37        124MB         33.2MB        
d06-hello:1   a8c39b0840da        124MB         33.2MB        

$ docker image ls --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}' 'd06-*'
REPOSITORY:TAG   IMAGE ID       SIZE
d06-all:1        89f863dfec37   124MB
d06-hello:1      a8c39b0840da   124MB

$ docker images -q 'd06-*'
89f863dfec37
a8c39b0840da

$ docker images --filter label=d06=1 --format '{{.Repository}}:{{.Tag}}'
d06-all:1
d06-hello:1

# history: the layers of the image and the instruction that made each
$ docker history d06-all:1
IMAGE          CREATED          CREATED BY                                      SIZE      COMMENT
89f863dfec37   1 second ago     CMD ["print(open('/srv/note.txt').read())"]     0B        buildkit.dockerfile.v0
<missing>      1 second ago     ENTRYPOINT ["python3" "-c"]                     0B        buildkit.dockerfile.v0
<missing>      1 second ago     HEALTHCHECK {Test:[CMD python3 -c print('ok'…   0B        buildkit.dockerfile.v0
<missing>      1 second ago     STOPSIGNAL SIGINT                               0B        buildkit.dockerfile.v0
<missing>      1 second ago     VOLUME [/srv/data]                              0B        buildkit.dockerfile.v0
<missing>      1 second ago     EXPOSE 8000/tcp                                 0B        buildkit.dockerfile.v0
<missing>      1 second ago     USER 1000:1000                                  0B        buildkit.dockerfile.v0
<missing>      1 second ago     RUN |1 BUILD_NOTE=from-the-command-line /bin…   12.3kB    buildkit.dockerfile.v0
<missing>      1 second ago     COPY note.txt . # buildkit                      12.3kB    buildkit.dockerfile.v0
<missing>      11 seconds ago   WORKDIR /srv                                    8.19kB    buildkit.dockerfile.v0
<missing>      11 seconds ago   ENV APP_MODE=demo                               0B        buildkit.dockerfile.v0
<missing>      11 seconds ago   ARG BUILD_NOTE=from-the-command-line            0B        buildkit.dockerfile.v0
<missing>      11 seconds ago   LABEL d06=1 purpose=instruction tour            0B        buildkit.dockerfile.v0
<missing>      2 days ago                                                       90.4MB    Imported from -

$ docker history --no-trunc --format '{{.Size}}\t{{.CreatedBy}}' d06-all:1 | head -4
0B	CMD ["print(open('/srv/note.txt').read())"]
0B	ENTRYPOINT ["python3" "-c"]
0B	HEALTHCHECK {Test:[CMD python3 -c print('ok')] Interval:30s Timeout:3s StartPeriod:0s StartInterval:0s Retries:0}
0B	STOPSIGNAL SIGINT
```

**How to read this output:** the first build ran with `--no-cache`: step 5 is the base image (`pybase:2`, found by its digest), steps 6 and 7 are the Dockerfile's `WORKDIR` and `COPY`, and step 8 names the result `d06-hello:1`. The second build changed nothing, so steps 6 and 7 print `CACHED`: they were not run again. The third build used `-q`, so it printed only the new image id; the engine built it from `all/Dockerfile` with a build argument. `docker images 'd06-*'` lists both images (a pattern in quotes so the shell does not expand it). The size columns are the new two-column form of this engine: DISK USAGE is the space on disk and CONTENT SIZE is the compressed size of the content. The `--format` run prints the same list in the columns you ask for, `-q` prints only the ids (useful inside a script: `docker rmi $(docker images -q 'd06-*')`), and `--filter label=d06=1` keeps the images that carry that label.

- Remember: the **order of the Dockerfile lines** decides how much of a rebuild comes from the cache ([doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)); `-t` is what gives the image a name you can use later.

**2. `docker images` / `docker image ls`: list images.**

- What it does: lists the images in the local store.
- What every part means:

| Part | Meaning |
|---|---|
| `docker images 'd06-*'` | list only the images whose name matches the pattern |
| `docker image ls` | the management spelling of the same command |
| `--format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}'` | choose the columns with a Go template; `table` prints a header row; `\t` is a tab |
| `-q` | print only image ids |
| `--filter label=d06=1` | keep the images whose label `d06` equals `1` (other filters: `dangling=true`, `reference=...`, `before=`, `since=`) |
| `-a` | also show intermediate images (hidden by default) |

- Example and output: the lines after the second build in the run above are real outputs of exactly these forms.
- Remember: an image with the name `<none>` is a **dangling** image, left behind when a tag moves to a newer build ([section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family)).

**3. `docker history IMAGE`: the layers and what made them.**

- What it does: prints one line per layer of the image, newest first, with the instruction that created it and its size.
- What every part means:

| Part | Meaning |
|---|---|
| `docker history d06-all:1` | the layers of that image |
| `--no-trunc` | do not cut long instruction text with `…` |
| `--format '{{.Size}}\t{{.CreatedBy}}'` | pick the columns: layer size and the instruction |
| `\| head -4` | the shell pipe keeps the first four lines |

- Example and output: the last two blocks of the run above (the real output of `docker history d06-all:1`).

**How to read this output:** the `CMD`, `ENTRYPOINT`, `HEALTHCHECK`, `STOPSIGNAL`, `VOLUME`, `EXPOSE` and `USER` instructions have size `0B`: they change the image's settings, not its files. `COPY` and `RUN` made real layers (12.3 kB each) and `WORKDIR /srv` created an 8.19 kB folder. The bottom line is the base image (90.4 MB, "Imported from -", because `pybase:2` was made with `docker import`). Note the `RUN |1 BUILD_NOTE=from-the-command-line` and `ARG BUILD_NOTE=from-the-command-line` lines: a build argument is **written into the history**, so never pass a secret with `--build-arg` ([doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).

- Remember: `docker history` shows the instruction text, so it is the first command to run when an image is bigger than expected or when you wonder what was baked in.

**4. `docker image inspect IMAGE --format '...'`: the image's settings.**

- What it does: prints the full description of an image as JSON, or only the parts a template picks. For a container, the same job is done by `docker inspect` ([section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method)).
- What every part means:

| Part | Meaning |
|---|---|
| `docker image inspect d06-all:1` | describe the image (`docker inspect` also works, it guesses the kind) |
| `{{.Config.User}}` | the `USER` of the image |
| `{{.Config.Entrypoint}}`, `{{.Config.Cmd}}` | the `ENTRYPOINT` and `CMD` ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)) |
| `{{.Config.Env}}` | the environment variables baked in |
| `{{.Config.ExposedPorts}}` | the `EXPOSE`d ports (documentation only, [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)) |
| `{{json .Config.Labels}}` | `json` prints the value as JSON instead of Go's own layout |
| `{{len .RootFS.Layers}}`, `{{.Os}}/{{.Architecture}}` | the number of layers; the platform |

- Example and output (real run):

```
# inspect: the whole description is json, a template picks parts of it
$ docker image inspect d06-all:1 --format 'user={{.Config.User}} entrypoint={{.Config.Entrypoint}} cmd={{.Config.Cmd}} env={{.Config.Env}} ports={{.Config.ExposedPorts}}'
user=1000:1000 entrypoint=[python3 -c] cmd=[print(open('/srv/note.txt').read())] env=[PATH=/usr/local/bin:/usr/bin APP_MODE=demo] ports=map[8000/tcp:{}]

$ docker image inspect d06-all:1 --format '{{json .Config.Labels}}'
{"d06":"1","purpose":"instruction tour"}

$ docker image inspect d06-all:1 --format 'layers={{len .RootFS.Layers}} os={{.Os}}/{{.Architecture}}'
layers=4 os=linux/amd64

# tag: give the same image a second name (no copy is made, the id stays)
$ docker tag d06-hello:1 registry.example.com/team/d06-hello:1.0

$ docker images --format '{{.Repository}}:{{.Tag}} {{.ID}}' | grep -E 'd06-hello'
d06-hello:1 a8c39b0840da
registry.example.com/team/d06-hello:1.0 a8c39b0840da

# save: write an image to a tar file; load: read it back
$ docker save -o /tmp/d06-work/hello.tar d06-hello:1 && ls -l /tmp/d06-work/hello.tar | awk '{print $5, $9}'
33182208 /tmp/d06-work/hello.tar

$ docker rmi registry.example.com/team/d06-hello:1.0 d06-hello:1
Untagged: registry.example.com/team/d06-hello:1.0
Untagged: d06-hello:1
Deleted: sha256:a8c39b0840da35808d0834c3bb65baee590b7eb25d0bf9610b80a1c0bb819dc4

$ docker images 'd06-*'
IMAGE       ID             DISK USAGE   CONTENT SIZE   EXTRA
d06-all:1   89f863dfec37        124MB         33.2MB        

$ docker load -i /tmp/d06-work/hello.tar
Loaded image: d06-hello:1

$ docker images 'd06-*'
IMAGE         ID             DISK USAGE   CONTENT SIZE   EXTRA
d06-all:1     89f863dfec37        124MB         33.2MB        
d06-hello:1   a8c39b0840da        124MB         33.2MB        

# rmi on an image that a container uses is refused
$ docker run -d --name d06-keep d06-hello:1
8d2ed2e5d9284d02ee3921a2e43af4334864f3410f77b0aa57d7cae0ca81c186

$ docker rmi d06-hello:1
Error response from daemon: conflict: unable to delete d06-hello:1 (must be forced) - container 8d2ed2e5d928 is using its referenced image a8c39b0840da
(exit code 1)

$ docker rm -f d06-keep
d06-keep

# pull from a registry: this machine cannot reach one, the real error is shown
$ timeout 60 docker pull python:3.13-slim
Error response from daemon: failed to resolve reference "docker.io/library/python:3.13-slim": failed to do request: Head "https://registry-1.docker.io/v2/library/python/manifests/3.13-slim": Forbidden (agent proxy: no rule or network setting allows this host)
(exit code 1)
```

**How to read this output:** the first line reads straight from the Dockerfile of the `all/` folder: user `1000:1000`, entrypoint `python3 -c`, the `CMD` as the argument, the two environment variables (`PATH` from the base image and `APP_MODE=demo`), and port 8000. The labels print as JSON. The image has four layers (the base, `WORKDIR`, `COPY` and `RUN` made one each).

The rest of that run covers the next four commands.

**5. `docker tag SOURCE TARGET`: a second name.**

- What it does: adds a name to an image. No data is copied; both names point at the same image id. This is how an image gets the name of a registry before `docker push`.
- What every part means:

| Part | Meaning |
|---|---|
| `docker tag` | the command |
| `d06-hello:1` | the source: an existing name (or an id) |
| `registry.example.com/team/d06-hello:1.0` | the new name: registry host, path, then `:tag`; a made-up host here ([doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)) |

**How to read the run:** after `docker tag`, the listing shows two names with the **same id** `a8c39b0840da`: one image, two labels. That is why tagging is instant and free.

- Remember: a tag is a movable label, not part of the image; the digest (`sha256:...`) is the fixed identity ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)).

**6. `docker save -o FILE IMAGE` and `docker load -i FILE`: an image as a file.**

- What it does: `save` writes an image (all layers and its settings) to a tar file; `load` reads that file back into the local store. Used to move an image between machines with no registry.
- What every part means:

| Part | Meaning |
|---|---|
| `docker save` | write one or more images to a stream |
| `-o /tmp/d06-work/hello.tar` | output file (without it the tar goes to standard output) |
| `d06-hello:1` | the image to write |
| `docker load -i FILE` | read images from that file (`-i` means input; without it, from standard input) |

**How to read the run:** `save` wrote a 33 MB file. After `docker rmi` removed both names (the output says `Untagged` twice and `Deleted` once, which is the layer being freed), the image was gone from `docker images`. `docker load` printed `Loaded image: d06-hello:1`, and the list shows it back with the **same id** `a8c39b0840da`. The names survive the trip because they are stored inside the tar.

- Remember: `docker save`/`load` move **images**; `docker export`/`import` move the file system of a **container** and lose the settings and the history (that is how `pybase:2` was made, [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)).

**7. `docker rmi NAME`: remove an image.**

- What it does: removes a name from an image; when the last name goes, the image's layers are deleted. `docker image rm` is the same.
- What every part means:

| Part | Meaning |
|---|---|
| `docker rmi` | remove image(s) |
| `NAME ...` | one or more names or ids |
| `-f` | force: remove even when a stopped container uses it (a running one still blocks) |

**How to read the run:** with a container `d06-keep` running from `d06-hello:1`, `docker rmi d06-hello:1` answered `conflict: unable to delete ... (must be forced) - container 8d2ed2e5d928 is using its referenced image` and exited with code 1. Docker protects an image that a container was made from. Remove the container first (`docker rm -f d06-keep`, done in the run) and the image can go.

**8. `docker pull python:3.13-slim`: this machine cannot.** The last block of the run is `docker pull` on this machine. It fails because registries are blocked here; the real error text is kept because it is exactly what you see when a registry is unreachable. The working form, with sample output, is in [section 5](06%20docker%20commands_2.md#5-registries-login-push-and-pull).

**9. The image commands on one page.**

![where an image goes and the command for each move](../diagrams/doc06_image_flow.png)

**How to read this diagram:** the blue box in the middle is the **local image store**, the only place `docker images`, `docker history` and `docker image inspect` look. From the purple folder (a Dockerfile and its files), `docker build -t` puts an image in the store. `docker tag` (the note at the top) adds a second name in the store. To the right, the grey dashed box is a **registry**: `docker push` sends an image there, `docker pull` brings one back; the dashes say the registry is not reachable from this machine. Below, `docker save` writes the image into a tar file (amber) and `docker load` reads it back, the route that needs no registry. At the bottom left, `docker run` makes a container (green) from an image in the store; that is the next part of the doc.

### Connecting back

The simple version said the image commands never start a container; the runs agree: even `docker rmi` only complained when a container existed. The board-game library maps onto the runs: `build` made the boxes, `tag` stuck a second label on the same id, `save`/`load` moved a box in a travel case and it came back with the same id, and the box in use could not be removed. The one surprise worth keeping from this section is `docker history`: it showed the build argument's value in plain text, which is why [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) says a build argument is no place for a secret.
