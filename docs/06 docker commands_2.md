# 06 — The Docker commands to remember, part 2 of 6: registries, docker run and its flags, and the life of a container

Part 1 listed the commands to remember ([section 2](06%20docker%20commands_1.md#2-the-commands-to-remember-one-table)), showed how a `docker` command is built ([section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)) and covered the image commands ([section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove)). This part moves from images to containers. It starts with the three registry commands, `login`, `push` and `pull` ([section 5](#5-registries-login-push-and-pull)), which are labelled samples because this machine cannot reach a registry. Then it takes `docker run` apart flag by flag, with real runs ([section 6](#6-docker-run-and-its-everyday-flags)), and follows one container through its states with the command for each arrow ([section 7](#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)).

As in part 1, every output is real (Docker 29.10.2, stand-in image `pybase:2` for `python:3.13-slim`) except the two files labelled "sample ... not run here" in [section 5](#5-registries-login-push-and-pull).

**Common questions about this part, and where each one is answered:**

- What does a full image name look like (registry, path, name, tag, digest)? → [section 5](#5-registries-login-push-and-pull)
- How do `docker login`, `docker push` and `docker pull` work, and why can they not be run here? → [section 5](#5-registries-login-push-and-pull)
- What does each flag of `docker run` do: `-e`, `--env-file`, `-i`, `-t`, `-w`, `--hostname`, `--entrypoint`, `--user`, `--read-only`, `--memory`, `--cpus`, `--restart`? → [section 6](#6-docker-run-and-its-everyday-flags)
- What is the difference between `docker run`, `docker create` and `docker start`? → [section 7](#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)
- Why does `docker stop` sometimes take the whole timeout, and what exit code does it leave? → [section 7](#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)
- What do `kill`, `pause`, `wait`, `update` and `rm -f` do? → [section 7](#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)

---

## 5. Registries: login, push and pull

### Simple version

A registry is a shared warehouse of images. Three commands talk to it. `docker login` shows your badge at the warehouse door. `docker push` sends an image you built to the warehouse. `docker pull` brings one from the warehouse to your machine. The name of an image says which warehouse it belongs to: everything before the first slash can be the address of the warehouse.

### Real-life example

A parcel depot. You first show your ID at the desk (`login`). You hand over a parcel with the depot's address written on it (`push`, and the address is part of the name you gave the image with `docker tag`). Later you, or a colleague in another city, ask the depot for the parcel by its label (`pull`).

### Real-world use case

Every deployment goes through this: a pipeline builds the image, tags it with the registry name and a version, pushes it, and the cluster pulls it. In this series the registry is JFrog Artifactory ([doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)); the real push to it is in [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) and the pipeline step that does it is in [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes). The password never goes on the command line of a pipeline: `--password-stdin` reads it from a secret.

### Technical deep dive: proven for real, and labelled samples

**1. The name of an image.** `registry.example.com/team/d06-hello:1.0` has four parts:

| Part | Example | Meaning |
|---|---|---|
| registry host (and port) | `registry.example.com` | where the image lives; if it is missing, Docker Hub is meant (`docker.io`) |
| path | `team/` | the project or user inside that registry |
| name | `d06-hello` | the repository |
| tag | `1.0` | a movable label for a version; without it, `latest` is meant |

A **digest** (`d06-hello@sha256:...`) names one exact image forever ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)). The names of this series for Artifactory are in [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory); the host is made up.

**2. `docker push NAME:TAG`: upload an image.**

- What it does: uploads the image's layers that the registry does not already have, then the manifest (the list of layers) under that name and tag.
- What every part means:

| Part | Meaning |
|---|---|
| `docker push` | the command (`docker image push` is the same) |
| `registry.example.com/team/d06-hello:1.0` | the full name: the host in it tells Docker **where** to send the image, so `docker tag` must come first |
| `--all-tags` (`-a`) | push every tag of that repository |

- Example and output, part one (real run): the push to the made-up host, from this machine.

```
# image names carry the registry: host, path, name, tag. push to an address that is not reachable here: the real error
$ docker tag d06-hello:1 registry.example.com/team/d06-hello:1.0

$ timeout 60 docker push registry.example.com/team/d06-hello:1.0
The push refers to repository [registry.example.com/team/d06-hello]
8bb9bc9c8553: Waiting
398d6edc45bb: Waiting
44136fa355b3: Waiting
23f39afe7446: Waiting
8bb9bc9c8553: Waiting
398d6edc45bb: Waiting
44136fa355b3: Waiting
23f39afe7446: Waiting
failed to do request: Head "https://registry.example.com/v2/team/d06-hello/blobs/sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a": Forbidden (agent proxy: no rule or network setting allows this host)
(exit code 1)

$ docker logout registry.example.com
Removing login credentials for registry.example.com

$ docker rmi registry.example.com/team/d06-hello:1.0
Untagged: registry.example.com/team/d06-hello:1.0
```

**How to read this output:** `docker tag` gave the image the registry name (it prints nothing). `docker push` started ("The push refers to repository ...") and listed four layers as `Waiting`, then failed with `Forbidden (agent proxy: no rule or network setting allows this host)` and exit code 1: this machine's network policy refuses the host, so nothing was sent. `docker logout registry.example.com` printed that it removed login credentials (there were none to remove). `docker rmi` removed the extra name. This is a real failure, kept because "the push hangs on Waiting and then fails with a connection or permission error" is the most common thing you see when a registry address, a proxy or a login is wrong.

- Example and output, part two (a labelled sample of what a working push and login look like):

```
# sample from the docker documentation (docs.docker.com, pages docker image push and docker login), not run here
# the host registry-host:5000 and the user name are the documentation's own example names, the digest and layer ids are made up
$ docker image tag rhel-httpd:latest registry-host:5000/myadmin/rhel-httpd:latest

$ docker image push registry-host:5000/myadmin/rhel-httpd:latest
The push refers to repository [registry-host:5000/myadmin/rhel-httpd]
5f70bf18a086: Pushed
e5ec5e5ee6f2: Layer already exists
a1b2c3d4e5f6: Layer already exists
latest: digest: sha256:0000000000000000000000000000000000000000000000000000000000000000 size: 1570

# sign in with a user name; the password is asked for and not echoed (the page shows the command only)
$ docker login -u moby registry-host:5000
Password:
Login Succeeded

# sign in for a script: the password is read from standard input, so it is not in the shell history or the process list
$ cat ~/my_password.txt | docker login --username foo --password-stdin
Login Succeeded
```

**How to read this output:** this is **a sample from the Docker documentation, not run here** (page "docker image push" and page "docker login" on docs.docker.com; the host `registry-host:5000` is the documentation's example, and the layer ids and digest are made up). The first command adds the registry name to the image. `docker image push` prints the repository, then one line per layer: `Pushed` for a layer that was uploaded, `Layer already exists` for a layer the registry already had (so a second push of a similar image is fast). The last line gives the tag and the **digest** the registry computed for the pushed manifest, and its size. `docker login -u moby HOST` asks for the password and does not show it as you type; on success it prints `Login Succeeded`. The second form reads the password from standard input, so it is not left in the shell history; that is the form to use in a pipeline ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).

- Remember: **tag before push.** `docker push d06-hello:1` has no host in the name, so Docker would try Docker Hub.

**3. `docker login [SERVER]` and `docker logout [SERVER]`.**

- What it does: stores credentials for a registry in `~/.docker/config.json` (or in a credential helper) so later `push` and `pull` are allowed. `logout` removes them.
- What every part means:

| Part | Meaning |
|---|---|
| `docker login` | the command; with no server it means Docker Hub |
| `-u NAME` / `--username NAME` | the user name |
| `--password-stdin` | read the password from standard input instead of asking (use this in scripts) |
| `SERVER` | the registry host, for example `artifactory.example.com` |
| `docker logout SERVER` | forget the credentials for that server |

- Example and output: a second labelled sample, for the form with no user name:

```
# sample from the docker documentation (docs.docker.com, page docker login), not run here
# plain docker login with no user name uses a browser sign-in; the code is the documentation's own example
$ docker login

USING WEB-BASED LOGIN
To sign in with credentials on the command line, use 'docker login -u <username>'

Your one-time device confirmation code is: LNFR-PGCJ
Press ENTER to open your browser or submit your device code here: https://login.docker.com/activate

Waiting for authentication in the browser…
```

**How to read this output:** this is **a sample from the Docker documentation, not run here** (docs.docker.com, page "docker login"). With no `-u`, current versions start a browser sign-in: Docker prints a one-time device code, you open the address, confirm the code, and the command finishes when the browser says yes. The line "To sign in with credentials on the command line, use `docker login -u <username>`" is the way back to the password form.

- Remember: the password you type is stored in `~/.docker/config.json` (base64, not encrypted) unless a credential helper is configured; never use a real password in a shared example, and never put one in `--password` on the command line (it shows in `ps` and the history).

**4. `docker pull NAME[:TAG]`: download an image.**

- What it does: asks the registry for the manifest under that name and tag, then downloads the layers you do not have.
- What every part means:

| Part | Meaning |
|---|---|
| `docker pull` | the command |
| `python:3.13-slim` | repository `python`, tag `3.13-slim`; with no host, Docker Hub |
| `NAME@sha256:...` | pull one exact digest instead of a movable tag |
| `--platform linux/amd64` | choose the CPU type when the image has several |

- Example and output: the real failed pull on this machine is the last block of the run in [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove) (item 8): `failed to resolve reference "docker.io/library/python:3.13-slim" ... Forbidden`. A successful pull prints one line per layer (`Pulling fs layer`, `Download complete`, `Pull complete`) and ends with `Status: Downloaded newer image for ...`; that part is a description, not a captured output, because no registry was reachable.
- Remember: `docker run IMAGE` pulls the image first if it is missing, so a `run` can fail with the same registry errors as a `pull`.

### Connecting back

The simple version said three commands talk to the warehouse and that the image name carries the address. The real failed push shows both: the host in the name decided where Docker tried to send the layers, and the login or network decided that it could not. The parcel depot story maps one to one: the registry name on the parcel is the tag from `docker tag`, the desk is `login`, and the "Layer already exists" lines in the sample are the depot saying it already holds that box. The doc that runs this for real against a registry product is [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) (itself labelled samples, because Artifactory is not installable here).

---

## 6. docker run and its everyday flags

### Simple version

`docker run` is the command you type most. In one line it **creates a container from an image and starts it**. The words you add decide how it behaves: whether it stays in front of you or goes to the background, what it is called, which ports and folders it shares with your computer, which settings it sees, who it runs as, and how much memory it may eat. Every one of those is a flag, and every flag goes before the image name ([section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run)).

### Real-life example

Renting a room. The room itself is the image. The flags are the contract: "with a name on the door" (`--name`), "I may only use the kitchen between 8 and 9" (`--memory`, `--cpus`), "the door to the street is number 20601" (`-p`), "no changing the walls" (`--read-only`), "I come in as a guest, not as the owner" (`--user`), "a box in the cellar for my things that stays when I leave" (`-v`).

### Real-world use case

Every container you meet in a README, a tutorial or a runbook starts with `docker run`. In production the same flags appear again as keys of a Compose file ([doc 04 section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml)) and then as fields of a Kubernetes manifest ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)), so learning the flags once pays three times. The hardened Accounts API of [doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) is one `docker run` with about ten flags.

### Technical deep dive: proven for real

The first group of runs uses the web image `d06-hello:1` (built in [section 4](06%20docker%20commands_1.md#4-images-build-list-tag-history-inspect-save-load-and-remove); file in [section 15](06%20docker%20commands_6.md#15-every-helper-file-of-this-doc-in-full)) and the base image `pybase:2`.

**1. `docker run --rm IMAGE COMMAND`: one command, then clean up.**

- What it does: creates a container, runs the command in it, prints its output, and removes the container when the command ends.
- What every part means:

| Part | Meaning |
|---|---|
| `docker run` | create and start a container |
| `--rm` | remove the container automatically when it exits |
| `pybase:2` | the image to start from |
| `echo hello from a container` | the command to run instead of the image's default `CMD`; everything after the image name |

- Example and output (real run; the first lines of the run file below show this and the next flag group):

```
# the smallest run: start, print, end, and remove the container (--rm)
$ docker run --rm pybase:2 echo hello from a container
hello from a container

# words after the image name replace the image's default command
$ docker run --rm d06-hello:1 python3 -c 'print(6 * 7)'
42

# -e sets an environment variable; the image's env greeting=hello is the default, -e wins
$ docker run --rm d06-hello:1 sh -c 'echo $GREETING'
hello

$ docker run --rm -e GREETING=changed d06-hello:1 sh -c 'echo $GREETING'
changed

# --env-file reads many variables from a file (made-up values)
$ printf 'GREETING=from a file\nMODE=demo\n' > /tmp/d06-work/demo.env && docker run --rm --env-file /tmp/d06-work/demo.env d06-hello:1 sh -c 'echo $GREETING / $MODE'
from a file / demo

# -i keeps standard input open, so a pipe can feed the container
$ echo text typed on the host | docker run --rm -i pybase:2 cat
text typed on the host

# -w sets the working folder, --hostname the name the container sees
$ docker run --rm -w /tmp --hostname d06-box pybase:2 sh -c 'pwd; hostname'
/tmp
d06-box

# --entrypoint replaces the program the image starts
$ docker run --rm --entrypoint ls d06-hello:1 /site
index.html

# --user: who the process runs as; --read-only: the root file system cannot be written
$ docker run --rm --user 1000:1000 pybase:2 id
uid=1000 gid=1000 groups=1000

$ docker run --rm --read-only pybase:2 python3 -c "open('/newfile','w')"
Traceback (most recent call last):
  File "<string>", line 1, in <module>
    open('/newfile','w')
    ~~~~^^^^^^^^^^^^^^^^
OSError: [Errno 30] Read-only file system: '/newfile'
(exit code 1)

# --memory and --cpus set the limits; docker inspect shows what was stored (bytes, and cpus times 10^9)
$ docker run -d --name d06-lim --memory 64m --cpus 0.5 d06-hello:1
3af025781f869a45dbf24e83408d1751870fb5e246369936da0bad1a93582c73

$ docker inspect d06-lim --format 'Memory={{.HostConfig.Memory}} NanoCpus={{.HostConfig.NanoCpus}}'
Memory=67108864 NanoCpus=500000000

$ docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}\t{{.CPUPerc}}' d06-lim
NAME      MEM USAGE / LIMIT   CPU %
d06-lim   15.67MiB / 64MiB    25.46%

$ docker rm -f d06-lim
d06-lim

# network for the next runs
$ docker network create d06-net
5ec847e2d85ee7b0a37d3be037cfa51faf6686515b0c4e85b727f4707e677a77

$ docker volume create d06-notes
d06-notes

# everything together: the command of the anatomy diagram
$ docker run -d --name d06-api --network d06-net -p 127.0.0.1:20601:8000 -e GREETING=anatomy -v d06-notes:/notes --user 1000:1000 --read-only --memory 64m --cpus 0.5 --restart unless-stopped d06-hello:1
6e16f0a60dc8e36f163fae4a470e569feb9e5222f236dadafc970e4915a2011c

$ curl -s -o /dev/null -w 'status %{http_code}\n' http://127.0.0.1:20601/
status 200

$ docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}'
NAMES     IMAGE         PORTS                       STATUS
d06-api   d06-hello:1   127.0.0.1:20601->8000/tcp   Up 2 seconds

$ docker inspect d06-api --format 'user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} restart={{.HostConfig.RestartPolicy.Name}} network={{.HostConfig.NetworkMode}} mounts={{range .Mounts}}{{.Type}}:{{.Name}}->{{.Destination}} {{end}}'
user=1000:1000 readonly=true restart=unless-stopped network=d06-net mounts=volume:d06-notes->/notes 
```

**How to read this output:** the first command prints its message and the container disappears (`--rm`). The second replaces the web image's default command (the web server) with `python3 -c 'print(6 * 7)'`, which prints `42`: words after the image replace `CMD` ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)). The rest of this run is explained flag by flag in the next items.

- Remember: without `--rm`, every finished container stays in `docker ps -a` until you remove it ([section 7](#7-the-life-of-a-container-create-start-stop-kill-restart-wait-update-rm)).

**2. `-e KEY=VALUE` and `--env-file FILE`: settings as environment variables.**

- What it does: sets environment variables inside the container. This is how a twelve-factor app receives its settings ([doc 07 section 10](07%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)). A value from `-e` wins over an `ENV` of the image.
- What every part means:

| Part | Meaning |
|---|---|
| `-e GREETING=changed` | set `GREETING` to `changed` for this container only |
| `-e GREETING` (no value) | copy the value of `GREETING` from your own shell |
| `--env-file demo.env` | read many `KEY=VALUE` lines from a file (no quotes needed; lines starting with `#` are comments) |
| `sh -c 'echo $GREETING'` | the program; the single quotes keep **your** shell from filling in `$GREETING`, so the shell **inside** the container does |

**How to read the run:** the image has `ENV GREETING=hello`, so the plain run prints `hello`; with `-e GREETING=changed` it prints `changed`; with the made-up file it prints `from a file / demo`. The values are made up; real secrets do not belong in `-e` on a shared machine because `docker inspect` shows them ([doc 04 section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets), [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).

**3. `-i`, `-t` and `-it`: input and a terminal.**

- What it does: `-i` (interactive) keeps standard input open so you can type or pipe into the container. `-t` gives the program a terminal (a "tty"), so a shell shows a prompt and handles the arrow keys. `docker run -it IMAGE sh` is the usual way to get a shell in a new container.
- What every part means:

| Part | Meaning |
|---|---|
| `-i` | keep stdin open |
| `-t` | allocate a pseudo-terminal |
| `-it` | both flags together |
| `echo text ... \| docker run --rm -i pybase:2 cat` | the pipe feeds `echo`'s output into the container's `cat`; no `-t`, because there is no keyboard |

**How to read the run:** `cat` inside the container printed the text typed on the host: `-i` carried it in. The full interactive shell (`docker run -it`, then `hostname`, `id`, `exit`) needs a terminal; it was run with a simulated terminal in [doc 01 section 8](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) (item 5), with its output.

- Remember: use `-it` for a shell you type into, and plain `-i` (or nothing) in scripts and pipelines, where there is no terminal.

**4. `-w`, `--hostname` and `--entrypoint`: where, who it thinks it is, what starts.**

| Part | Meaning |
|---|---|
| `-w /tmp` (`--workdir`) | the working folder of the program (the image's `WORKDIR` is the default) |
| `--hostname d06-box` | the name the container gives itself (by default its short id) |
| `--entrypoint ls` | replace the image's `ENTRYPOINT` ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)); the words after the image are then its arguments |

**How to read the run:** `pwd` printed `/tmp` and `hostname` printed `d06-box`. `--entrypoint ls d06-hello:1 /site` ran `ls /site` instead of the web server and showed the one file the image holds, `index.html`.

**5. `--user UID:GID` and `--read-only`: run small and keep the file system closed.**

- What it does: `--user` runs the program as that user and group instead of root. `--read-only` mounts the image's file system read-only, so a bug or an intruder cannot write there ([doc 05 section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)).
- What every part means:

| Part | Meaning |
|---|---|
| `--user 1000:1000` | user id 1000, group id 1000 (numbers need no matching name in the image) |
| `--read-only` | the container's root file system cannot be written (add `--tmpfs /tmp` or a volume for the places that must be writable) |
| `python3 -c "open('/newfile','w')"` | a program that tries to create a file |

**How to read the run:** `id` printed `uid=1000 gid=1000 groups=1000`: the process is not root. The write attempt failed with `OSError: [Errno 30] Read-only file system` and exit code 1. The base image has no `touch` program, which is why the test uses Python.

**6. `--memory` and `--cpus`: the budget.**

- What it does: caps the memory (the process is killed if it goes over) and the CPU share. [Doc 05](05%20docker%20security%20and%20production_1.md) explains what each limit does when it is reached and runs the out-of-memory kill ([doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)).
- What every part means:

| Part | Meaning |
|---|---|
| `--memory 64m` | at most 64 megabytes of RAM; `m` = megabytes, `g` = gigabytes |
| `--cpus 0.5` | at most half of one CPU's time |
| `docker inspect ... --format 'Memory={{.HostConfig.Memory}} NanoCpus={{.HostConfig.NanoCpus}}'` | how Docker stored them: bytes, and CPUs times one billion |
| `docker stats --no-stream` | one reading of use against limit ([section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)) |

**How to read the run:** Docker stored `Memory=67108864` (64 x 1024 x 1024 bytes) and `NanoCpus=500000000` (0.5 x 10^9). `docker stats` shows `15.67MiB / 64MiB`: the container's current use against its limit. The `25.46%` CPU figure is a reading taken within a second of the start, while Python was still starting, so do not read a trend from one early sample.

**7. The whole command: `-d --name -p -v --network --restart` together.**

- What it does: starts the web image in the background, with a name, on a network, with a published port, a volume, a normal user, a read-only root, a budget and a restart policy. It is the command of the anatomy diagram in [section 3](06%20docker%20commands_1.md#3-how-a-docker-command-is-built-and-the-anatomy-of-docker-run).
- What every part means:

| Part | Meaning |
|---|---|
| `-d` (`--detach`) | run in the background and print the container id |
| `--name d06-api` | the container's name; must be unique; later commands use it instead of the id |
| `--network d06-net` | join this user-defined network; other containers on it can reach this one by name ([section 9](06%20docker%20commands_3.md#9-networks-create-list-inspect-connect-disconnect-remove), [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)) |
| `-p 127.0.0.1:20601:8000` | publish: host address `127.0.0.1`, host port 20601, container port 8000. Address and host port first, container port last ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)) |
| `-e GREETING=anatomy` | an environment variable |
| `-v d06-notes:/notes` | mount the named volume `d06-notes` at `/notes` ([section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs)) |
| `--user 1000:1000 --read-only` | as in item 5 |
| `--memory 64m --cpus 0.5` | as in item 6 |
| `--restart unless-stopped` | start the container again after a crash or a daemon restart, unless you stopped it yourself ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)) |
| `d06-hello:1` | the image |

**How to read the run:** `docker run -d` printed the 64-character container id and returned at once. `curl` on the published port answered status `200`. `docker ps` shows the port as `127.0.0.1:20601->8000/tcp`. The `docker inspect` template reads the stored settings back: user `1000:1000`, read-only root `true`, policy `unless-stopped`, network `d06-net`, and one mount, the volume `d06-notes` at `/notes`. Every flag of the command is visible in the stored configuration, which is the proof that nothing was silently ignored.

- Remember: **`-p HOST:CONTAINER`**: host first. And `-p 8000:8000` without an address publishes on every interface of the host; add `127.0.0.1:` unless the world should reach it ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)).

**8. Other flags you will meet** (all were run in the docs named in the last column):

| Flag | What it does | Run in |
|---|---|---|
| `--restart no / on-failure:3 / always / unless-stopped` | the restart policy | [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |
| `--init` | put a tiny init program as process 1, so signals and zombies are handled | [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) and [section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method) |
| `--pids-limit 100` | at most 100 processes | [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) |
| `--cap-drop ALL`, `--security-opt no-new-privileges:true` | remove Linux privileges | [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) |
| `--tmpfs /tmp:rw,noexec,size=16m` | a memory-backed writable folder | [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges), [section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs) |
| `--label key=value` | attach a label (used by filters in [section 12](06%20docker%20commands_4.md#12-cleanup-and-disk-system-df-and-the-prune-family)) | [doc 04 section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml) |
| `--add-host`, `--dns` | extra name lookups for the container | [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) |

### Connecting back

The simple version said the flags decide how the container behaves and that all of them go before the image name. The combined run proves each flag landed: the inspect output lists user, read-only root, restart policy, network and volume exactly as typed, and `curl` shows the port works. The room-rental story maps one to one: the name on the door is `--name`, the street door number is `-p`, the guest status is `--user`, the walls that cannot be changed are `--read-only`, and the box in the cellar is the volume. The budget flags are the same limits that [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) stresses until the kernel kills a process.

---

## 7. The life of a container: create, start, stop, kill, restart, wait, update, rm

### Simple version

A container is always in one state: **created** (made, not started), **running**, **paused** (frozen), **exited** (ended, its exit code kept), or **removed** (gone). A handful of commands move it from one state to the next. `docker run` is two steps in one: `create` then `start`. `stop` asks the program to finish politely and `kill` ends it at once. `rm` throws away an exited container. `docker ps` shows the running ones and `docker ps -a` shows all.

### Real-life example

A lamp. `create` is buying and unboxing it. `start` is switching it on. `pause` is putting your hand over it (the bulb is still on, but nothing gets through). `stop` is pressing the switch off; `kill` is pulling the plug. An exited lamp still sits on the desk with a sticky note saying why it went off (the exit code) until you `rm` it, which is putting it in the bin.

### Real-world use case

Most real incidents are about states. "The container keeps coming back" is a restart policy ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)). "`docker stop` takes ten seconds" is a program that ignores SIGTERM ([doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)). "The container is Exited (137)" is a kill or an out-of-memory ([section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method)). An orchestrator such as Kubernetes does the same state changes for you ([doc 12 section 3](12%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)), and its probes and restarts are the same ideas.

### Technical deep dive: proven for real

![the container life cycle and the command for each arrow](../diagrams/doc06_life_cycle.png)

**How to read this diagram:** boxes are states, arrows are commands. From the blue **image**, `docker run` goes straight to **Running** (it is `create` plus `start`); or `docker create` makes a **Created** container first and `docker start` runs it. From **Running**, `stop` or `kill` leads to **Exited**, the box that keeps the exit code; `start` brings it back. `pause` and `unpause` freeze and thaw a running container. `docker rm` removes an exited (or created) container, and `rm -f` removes even a running or paused one. `docker restart` is `stop` and `start` in one step. `docker wait` does not change the state: it waits for **Exited** and prints the exit code. `docker ps` lists the running ones; `docker ps -a` adds Created and Exited.

The runs below drive one container, `d06-c1`, through every arrow.

```
# create makes the container but does not start it; start starts it
$ docker create --name d06-c1 d06-hello:1
9b15ca0cb15bfd7a5f974cce5d0d4cb811b94c2233f4a180aad666ccc7152144

$ docker ps -a --filter name=d06-c1 --format 'table {{.Names}}\t{{.Status}}'
NAMES     STATUS
d06-c1    Created

$ docker start d06-c1
d06-c1

$ docker ps --filter name=d06-c1 --format 'table {{.Names}}\t{{.Status}}'
NAMES     STATUS
d06-c1    Up Less than a second

# ps: all containers, only ids, a filter, a custom format
$ docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
NAMES     IMAGE         STATUS
d06-c1    d06-hello:1   Up Less than a second
d06-api   d06-hello:1   Up 24 seconds

$ docker ps -aq --filter name=^d06-
9b15ca0cb15b
6e16f0a60dc8

$ docker ps -a --filter status=exited --filter name=d06-
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES

# stop sends sigterm, waits, then sigkill. python as pid 1 has no sigterm handler, so it waits the whole -t time (3 s here)
$ s=$(date +%s%N); docker stop -t 3 d06-c1; e=$(date +%s%N); echo "took $(( (e-s)/1000000 )) ms"
d06-c1
took 3154 ms

$ docker inspect d06-c1 --format 'status={{.State.Status}} exit={{.State.ExitCode}}'
status=exited exit=137

# start again, then restart (stop plus start in one command)
$ docker start d06-c1
d06-c1

$ docker restart -t 1 d06-c1
d06-c1

# kill: send a signal at once (the default is sigkill)
$ docker kill d06-c1
d06-c1

$ docker inspect d06-c1 --format 'status={{.State.Status}} exit={{.State.ExitCode}}'
status=exited exit=137

# pause freezes the processes, unpause thaws them
$ docker start d06-c1
d06-c1

$ docker pause d06-c1
d06-c1

$ docker ps --filter name=d06-c1 --format '{{.Names}} {{.Status}}'
d06-c1 Up Less than a second (Paused)

$ docker unpause d06-c1
d06-c1

# wait blocks until the container ends and prints its exit code
$ docker run -d --name d06-w pybase:2 sh -c 'sleep 2; exit 3'
47878007a07a718777a3862167b5dc308e2c55fabad82d0a4410e62ceca28d63

$ docker wait d06-w
3

# update changes limits or the restart policy of an existing container, without recreating it
$ docker update --memory 128m --memory-swap 128m --restart no d06-c1
d06-c1

$ docker inspect d06-c1 --format 'Memory={{.HostConfig.Memory}} restart={{.HostConfig.RestartPolicy.Name}}'
Memory=134217728 restart=no

# rm removes a stopped container; a running one needs -f
$ docker rm d06-w
d06-w

$ docker rm d06-c1
Error response from daemon: cannot remove container "d06-c1": container is running: stop the container before removing or force remove
(exit code 1)

$ docker rm -f d06-c1
d06-c1

$ docker ps -a --format '{{.Names}}'
d06-api
```

**1. `docker create` and `docker start`.**

- What it does: `create` makes the container (with all the flags of `docker run`) but does not start it; `start` starts an existing container with its stored settings.
- What every part means:

| Part | Meaning |
|---|---|
| `docker create --name d06-c1 d06-hello:1` | same arguments as `docker run`, no start; prints the id |
| `docker start d06-c1` | start by name or id; prints the name |
| `-a` / `-i` (for `start`) | attach to the output / the input (not used here) |

**How to read the run:** after `create`, `docker ps -a` shows `Created`; after `start`, `Up Less than a second`. `start` uses the settings stored when the container was created; it has no flags for changing them.

**2. `docker ps` and its options.**

| Part | Meaning |
|---|---|
| `docker ps` | running containers only |
| `-a` | all containers, including Created and Exited |
| `-q` | only the ids (for scripts: `docker rm -f $(docker ps -aq --filter name=^d06-)`) |
| `--filter name=^d06-` | keep names that match the pattern (`^` = starts with); other filters: `status=exited`, `label=`, `ancestor=IMAGE`, `health=unhealthy` |
| `--format 'table {{.Names}}\t{{.Status}}'` | choose the columns with a template; useful fields: `.ID`, `.Names`, `.Image`, `.Status`, `.Ports`, `.Command` |

**How to read the run:** `docker ps -a --format 'table ...'` shows the two containers with their images and status. `-aq --filter name=^d06-` printed two ids. The `status=exited` filter printed only the header, because nothing had exited yet.

**3. `docker stop`: ask, wait, then force.**

- What it does: sends the container's main process SIGTERM (a polite "please finish"), waits for the timeout (default 10 seconds), then sends SIGKILL, which cannot be ignored.
- What every part means:

| Part | Meaning |
|---|---|
| `docker stop d06-c1` | stop that container |
| `-t 3` (`--time`) | wait 3 seconds instead of 10 before SIGKILL |
| `-s SIGINT` (`--signal`) | send another signal first (the image's `STOPSIGNAL` is the default) |

**How to read the run:** the web server is Python running as process 1; process 1 has no default handler for SIGTERM, so the signal was ignored and Docker waited the **whole** 3 seconds (`took 3154 ms`), then killed it. The container shows `status=exited exit=137` (128 plus 9, the signal number of SIGKILL). A program that handles SIGTERM, or runs under `--init`, ends at once with code 0 or 143 ([section 13](06%20docker%20commands_5.md#13-debugging-inspect-with---format-events-exit-codes-and-a-method), [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does)).

- Remember: a `docker stop` that always takes the full timeout means the program does not handle SIGTERM: fix the program (or add `--init`), not the timeout.

**4. `docker restart` and `docker kill`.**

| Part | Meaning |
|---|---|
| `docker restart -t 1 d06-c1` | stop (wait up to 1 s) and start again; the container keeps its settings and its writable layer |
| `docker kill d06-c1` | send SIGKILL at once, no waiting |
| `docker kill -s SIGTERM d06-c1` (`--signal`) | send any signal, for example to ask a program to reload (`SIGHUP`) |

**How to read the run:** after `kill`, the state is `exited` with code 137 again. A restart policy does **not** bring back a container that you killed with `docker kill` ([doc 05](05%20docker%20security%20and%20production_1.md) found this, [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)).

**5. `docker pause` and `docker unpause`.**

- What it does: freezes every process of the container using a kernel feature (the freezer cgroup); memory stays, nothing runs, and the processes do not know. `unpause` thaws them.

**How to read the run:** `docker ps` shows `Up Less than a second (Paused)` while frozen. Use it to take a consistent look at a container or to stop a runaway one without losing its state.

**6. `docker wait`: the exit code, as a command.**

- What it does: blocks until the container ends and prints its exit code, so a script can react to it.

**How to read the run:** the container ran `sh -c 'sleep 2; exit 3'`; `docker wait d06-w` waited about two seconds and printed `3`.

**7. `docker update`: change a running container.**

| Part | Meaning |
|---|---|
| `docker update --memory 128m --memory-swap 128m --restart no d06-c1` | change limits and the restart policy without recreating the container |
| `--memory-swap 128m` | memory plus swap together; setting it to the same value as `--memory` means no swap is used ([doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) explains the default, which is double) |

**How to read the run:** the inspect afterwards shows `Memory=134217728` (128 MiB) and `restart=no`. Only limits and the restart policy can change this way; ports, volumes and the user cannot ([doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) changed a limit the same way).

**8. `docker rm`.**

| Part | Meaning |
|---|---|
| `docker rm d06-w` | remove a stopped container |
| `-f` (`--force`) | also remove a running container (it is killed first) |
| `-v` | also remove the anonymous volumes of the container ([section 10](06%20docker%20commands_3.md#10-volumes-and-mounts-named-volumes-bind-mounts-tmpfs)) |

**How to read the run:** `docker rm d06-c1` on a running container was refused (`cannot remove container ... container is running: stop the container before removing or force remove`, exit code 1); `docker rm -f` worked. The last listing shows only `d06-api` is left.

- Remember: **`docker rm` removes the container's writable layer and its logs** ([section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port)); data worth keeping belongs in a volume ([doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)).

### Connecting back

The simple version listed five states and said a few commands move a container between them. Each arrow of the diagram was run: `created` after `create`, `exited` with 137 after `stop -t 3` and after `kill`, `Paused` after `pause`, exit code 3 from `wait`, and a refusal for `rm` on a running container. The lamp story fits: `stop` took the whole 3 seconds because the "lamp" was ignoring the polite request, and the sticky note (the exit code) stayed until `rm`.
