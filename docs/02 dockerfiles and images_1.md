# 02 — Dockerfiles and images, part 1 of 4: what a Dockerfile is, what a build does, and the instructions that start an image

This is doc 02 of the devops series. Doc 01 ([doc 01](01%20docker%20fundamentals_1.md)) explained what a container is and what an image is made of. This doc is about **making** images: how to write the file that describes one (a Dockerfile), what happens when you build it, why some rebuilds take a fraction of a second and others take minutes, how to keep an image small, and how all of it comes together in the Dockerfile for the FastAPI app of the other repo.

Everything in this doc was run for real on the Docker engine (version 29.10.2) used for doc 01, and each output is pasted as it was printed, except where a line says otherwise. The machine still cannot reach Docker Hub, so the **stand-in base image** is used again. It is now called `pybase:2`: it is doc 01's `pybase:1` with two repairs that a real build exposed (a missing `/bin/sh` and two missing system libraries), explained in [section 3](#3-starting-the-image-from-workdir-copy-add-and-run) and [section 11](02%20dockerfiles%20and%20images_4.md#11-how-the-output-in-this-doc-was-actually-captured). Everywhere a real project writes `FROM python:3.13-slim`, this doc says so. One more difference is worth knowing from the start: with no internet, `pip install` could not download packages, so the Python packages were **downloaded in advance** and the build installs them from a local folder named `wheels` (a wheel is a ready-to-install Python package file). The installing step is the same pip step; only the source of the files differs. The real version of every such line is shown next to it.

This is part 1 of 4. It covers what doc 02 adds and the folder after it ([section 1](#1-what-doc-02-adds-and-where-it-lives-the-folder-after-doc-02)), what a Dockerfile is and how to read the output of a build ([section 2](#2-what-a-dockerfile-is-and-what-docker-build-does-with-it)), and the instructions `FROM`, `WORKDIR`, `COPY`, `ADD` and `RUN` ([section 3](#3-starting-the-image-from-workdir-copy-add-and-run)). Part 2 covers `ENV`, `ARG`, `LABEL`, `EXPOSE`, `USER`, `HEALTHCHECK`, `CMD` and `ENTRYPOINT`. Part 3 covers the build cache, `.dockerignore`, and image size. Part 4 covers multi-stage builds, the FastAPI Dockerfile, how the output was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 02 add, and what does the devops folder look like now? → [section 1](#1-what-doc-02-adds-and-where-it-lives-the-folder-after-doc-02)
- What is a Dockerfile, and what happens step by step when I run `docker build`? What do the lines of build output mean? → [section 2](#2-what-a-dockerfile-is-and-what-docker-build-does-with-it)
- What is the "build context", and what does the dot at the end of `docker build .` mean? → [section 2](#2-what-a-dockerfile-is-and-what-docker-build-does-with-it)
- What do `FROM`, `WORKDIR`, `COPY`, `ADD` and `RUN` each do, and what is the difference between `COPY` and `ADD`? → [section 3](#3-starting-the-image-from-workdir-copy-add-and-run)
- What is the difference between the shell form and the exec form of `RUN`? Why did `RUN echo hi` fail with "no such file or directory" for `/bin/sh`? → [section 3](#3-starting-the-image-from-workdir-copy-add-and-run)
- What are `ENV` and `ARG`, and how is a build-time value different from a run-time value? Why does `ARG` leak into the image history? → [section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- Does `EXPOSE` open a port? What is the difference between `EXPOSE`, `-p` and `-P`? → [section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- What do `USER` and `HEALTHCHECK` do, and what does an unhealthy container look like? → [section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)
- What is the difference between `CMD` and `ENTRYPOINT`? What is the shell form against the exec form of `CMD`, and why does it change how fast `docker stop` works? → [section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)
- Why does the order of the lines in a Dockerfile change how long a rebuild takes, and why is `requirements.txt` copied before the code? → [section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)
- What is `.dockerignore` for, and what leaks into an image without it? → [section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build)
- How big should an image be, what are `slim` and `alpine`, and why does deleting a file in a later line not make the image smaller? → [section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)
- What is a multi-stage build, and how much does it save? → [section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)
- What does the Dockerfile for the FastAPI app look like, line by line, and does it really run? → [section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)
- Which parts of this doc ran for real, and what is the stand-in image now? → [section 11](02%20dockerfiles%20and%20images_4.md#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions for this doc? → [section 12](02%20dockerfiles%20and%20images_4.md#12-interview-questions-and-practice-questions)

---

## 1. What doc 02 adds, and where it lives: the folder after doc 02

### Simple version

Doc 02 adds **four doc files** (this one is split in four parts), **five diagrams**, **one practice file** with eight solved questions, and a new folder, `docker/accounts-api/`, that holds the Docker files for the FastAPI app: a Dockerfile for a machine with internet, a second Dockerfile that was actually run in this session, a `.dockerignore` file, and `requirements.txt`.

### Real-life example

A recipe book gets its first real recipes. Doc 01 explained what a kitchen is. Doc 02 writes down the recipe for one dish (the Dockerfile), and keeps the shopping list (`requirements.txt`) and the "do not bring to the kitchen" list (`.dockerignore`) next to it.

### Real-world use case

In a real repository, the Dockerfile lives next to the application it builds, so anyone can build the same image with one command. The devops repo keeps its own copy here so that the lessons and the files they describe sit together.

### Technical deep dive — proven for real

**1. The folder after doc 02.** New files are marked NEW; nothing from doc 01 changed.

```
devops/
  docs/
    devops roadmap.md                       (unchanged)
    01 docker fundamentals_1..3.md          (unchanged)
    02 dockerfiles and images_1.md          NEW  this part
    02 dockerfiles and images_2.md          NEW
    02 dockerfiles and images_3.md          NEW
    02 dockerfiles and images_4.md          NEW
  diagrams/
    doc01_*.png                             (unchanged, 5 files)
    doc02_build_flow.png                    NEW
    doc02_cache_order.png                   NEW
    doc02_cmd_entrypoint.png                NEW
    doc02_shell_vs_exec.png                 NEW
    doc02_multi_stage.png                   NEW
  practice/
    01 docker fundamentals.sh               (unchanged)
    02 dockerfiles and images.sh            NEW  eight solved questions
  docker/
    accounts-api/
      Dockerfile                            NEW  for a machine with internet (not run here)
      Dockerfile.offline                    NEW  the one that was built and run in this session
      .dockerignore                         NEW
      requirements.txt                      NEW  the packages the app needs, pinned
```

**2. What is in `docker/accounts-api/` and what is not.** The four files above are everything the Docker side needs. The **application code itself** (the `app/` folder of docs 01 to 12 of the FastAPI series, the Accounts app) is not copied into this repository: a Dockerfile is built from a folder that contains the app, so to build the image you put these four files next to that `app/` folder. (The `Dockerfile.offline` version also needs the `wheels/` folder of pre-downloaded packages, which is why it is a description of what was run and not the file you would use.) [section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) explains both files line by line.

**3. The two Docker files, in one sentence each.** `Dockerfile` is the one to use on your own machine: it starts `FROM python:3.13-slim` and downloads packages with `pip install`. `Dockerfile.offline` is the same file adapted to the machine used here: it starts from the stand-in `pybase:2` and installs from the `wheels/` folder. Both were written from the same plan, but **only the offline one was run**; the other is marked as untested wherever it is shown.

### Connecting back

The simple version said doc 02 adds docs, diagrams, a practice file and a folder of Docker files for the FastAPI app. The tree shows each one, and says plainly which of the Docker files was run and which was not.

---

## 2. What a Dockerfile is, and what docker build does with it

### Simple version

A **Dockerfile** is a plain text file with a list of instructions for building an image, one instruction per line, from top to bottom: "start from this base, make this folder, copy these files in, run this command, and when a container starts, run this program". The command `docker build` reads the file and does the steps in order. Each step that changes files makes one new layer (doc 01 explained layers), and the result is an image.

### Real-life example

Flat-pack furniture instructions. Step 1: unpack the base board. Step 2: attach the legs. Step 3: attach the shelf. Anyone who follows the same steps with the same parts gets the same shelf. The Dockerfile is the instruction sheet, the build folder is the box of parts, and the finished image is the assembled shelf.

### Real-world use case

A team does not pass around a 250 MB image file. It keeps a few-hundred-byte Dockerfile in the code repository, and the build pipeline (doc 14 onward) runs `docker build` on every change. The Dockerfile is also documentation: reading it tells you exactly which Python, which packages and which command the production container uses.

### Technical deep dive — proven for real

![What docker build does](../diagrams/doc02_build_flow.png)

**How to read this diagram:** two things go into a build. On the left, the **build context** (blue) is the folder you name at the end of the command (the dot means "this folder"); it contains the files the Dockerfile may copy. Below it, the **Dockerfile** (purple) is the list of instructions. In the middle, **BuildKit** (amber), the build engine inside Docker, reads the instructions one at a time. For each step it first asks "have I already done exactly this step, with exactly these inputs?"; if yes it reuses the earlier result (a cache hit, [section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)), and if not it runs the step. In the column on the right, each step becomes one layer, stacked from step 1 at the bottom to step 5 at the top; the red one is the slow step (the package install). On the far right, the stack and the settings (CMD, ENV, EXPOSE) become the image. The note at the bottom says the build context is sent to the engine first, so `COPY` can only use files inside it.

**1. A first Dockerfile, built and run.** The Dockerfile has six lines. Next to it are the two tiny files it copies, `config.py` and `app.py`:

```
1  FROM pybase:2
2  WORKDIR /code
3  COPY config.py .
4  COPY app.py .
5  RUN echo "building"
6  CMD ["python3", "app.py"]
```

**What each line does:**

- Line 1, `FROM pybase:2`: the base. In a real project this is `FROM python:3.13-slim`.
- Line 2, `WORKDIR /code`: make the folder `/code` and make it the current folder.
- Lines 3 and 4, `COPY`: copy the two files from the build context into the current folder.
- Line 5, `RUN echo "building"`: run a command **while building** (it only prints a word here, to make the build step visible).
- Line 6, `CMD [...]`: the default command **when a container starts**. It is stored, not run, during the build.

Here is the build, with the build progress printed in full (`--progress=plain` asks for the long form instead of the animated one). The cache was emptied first so that every step really runs, and the time written at the end of some lines was cut off to keep them short:

```
$ docker build --progress=plain -t d1:1 .
#0 building with "default" instance using docker driver

#1 [internal] load build definition from Dockerfile
#1 transferring dockerfile: 142B done
#1 DONE

#2 [internal] load metadata for docker.io/library/pybase:2
#2 DONE

#3 [internal] load .dockerignore
#3 transferring context: 2B done
#3 DONE

#4 [1/5] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e
#4 resolve docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e done
#4 DONE

#5 [internal] load build context
#5 transferring context: 104B done
#5 DONE

#6 [2/5] WORKDIR /code
#6 DONE

#7 [3/5] COPY config.py .
#7 DONE

#8 [4/5] COPY app.py .
#8 DONE

#9 [5/5] RUN echo "building"
#9 building
#9 DONE

#10 exporting to image
#10 exporting layers done
#10 exporting manifest sha256:91f7c5bb4cfc31105e186bbc3dd76ebad9714ce80849d2844d7fa11e7cf1c2e4 done
#10 exporting config sha256:6cb647942d8f27c937ba38d902d536705a22cbfeeb5f5bc533879353e6406424 done
#10 exporting attestation manifest sha256:a1aafb07754c55a20e5b855759d0359d9de1af1267367037ca0656ff3cfa2944 done
#10 exporting manifest list sha256:c161fd7e6461e93d8e37d803d2c8df57c049896a6edc12735ee0c94f61f98b3b done
#10 naming to docker.io/library/d1:1 done
#10 unpacking to docker.io/library/d1:1 done
#10 DONE

$ docker run --rm d1:1
hello from app.py
```

**How to read this output, line by line.** Each block starts with `#` and a number: that is one "job" of the build. The jobs tagged `[internal]` are the build's own housekeeping, and the ones tagged `[1/5]` to `[5/5]` are the five Dockerfile steps (the `FROM` is step 1, and `CMD` is not counted because it only records a setting).

- `#1 [internal] load build definition from Dockerfile`: reads the Dockerfile (`transferring dockerfile: 142B` is its size, 142 bytes).
- `#2 [internal] load metadata for docker.io/library/pybase:2`: looks up the base image named in `FROM`. The full name shows the defaults from doc 01 filled in: registry `docker.io`, namespace `library`.
- `#3 [internal] load .dockerignore`: reads the `.dockerignore` file ([section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build)); `transferring context: 2B` means there is none, so the tiny size is an empty one.
- `#4 [1/5] FROM docker.io/library/pybase:2@sha256:a72c4e...`: step 1. The `@sha256:...` is the digest, the fixed fingerprint of the base image ([doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)), so the build records exactly which base it used.
- `#5 [internal] load build context` with `transferring context: 104B`: the engine receives the files of the build folder. The context here is 104 bytes: only two tiny files.
- `#6 [2/5] WORKDIR /code`, `#7 [3/5] COPY config.py .`, `#8 [4/5] COPY app.py .`: the next three steps. Each says `DONE`.
- `#9 [5/5] RUN echo "building"`: the step that runs a command. The line `#9 building` is what the command printed during the build. `DONE` after it means it ended with exit code 0.
- `#10 exporting to image`: all the layers are assembled into the image, which is named `d1:1` (from `-t d1:1`, "tag") and stored. The lines starting with `exporting manifest` and `exporting config` record the image's two description files by their digests.

The last lines are the proof: `docker run --rm d1:1` starts a container from the new image and prints `hello from app.py`, the text printed by the copied `app.py`, run by the default `CMD`.

**2. The command and its parts.** `docker build [options] PATH`. The `PATH` (the dot) is the **build context**. `-t NAME:TAG` gives the result a name. `-f FILE` picks a Dockerfile with another name (it is used for `Dockerfile.bad` and `Dockerfile.multi` later in this doc; without `-f`, Docker uses the file called `Dockerfile` in the context). `--progress=plain` prints the long form shown above. `--no-cache` forces every step to run again ([section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)), and `--target NAME` stops after a named stage ([section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)).

**3. Why the build context matters.** The whole folder named at the end of the command is sent to the engine, even files the Dockerfile never copies. A folder with a 60 MB log file in it sends 60 MB on every build. [section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build) shows this for real, and the fix.

### Connecting back

The simple version said the Dockerfile is a list of steps, done in order, each making a layer. The build output shows it: five numbered steps, `[1/5]` to `[5/5]`, each with `DONE`, the `RUN` step printing its own output, and the result being an image that runs the default command.

---

## 3. Starting the image: FROM, WORKDIR, COPY, ADD and RUN

### Simple version

Five instructions get nearly every image going. `FROM` says what to start from. `WORKDIR` makes a working folder and moves into it, so the following lines happen there. `COPY` brings files from your folder into the image. `ADD` is a copy with extras (it can unpack archives). `RUN` runs a command while the image is being built, usually to install things.

### Real-life example

Setting up a workshop. `FROM` is renting an empty workshop with the basic tools already in it. `WORKDIR` is choosing the workbench. `COPY` is carrying your materials from the car to the bench. `ADD` is carrying a sealed box and unpacking it on the bench as you place it. `RUN` is doing a job at the bench (sanding, gluing) that leaves its result behind for everyone who uses the workshop afterwards.

### Real-world use case

A typical Python service image starts `FROM python:3.13-slim`, sets `WORKDIR /code`, copies `requirements.txt` and runs `pip install` over it, then copies the application code. Those few lines are the backbone of almost every Python Dockerfile in the wild.

### Technical deep dive — proven for real

**1. `FROM`: the base.** `FROM image[:tag]` sets the base layer; every later layer sits on top. Image names follow the rules in [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared). `FROM scratch` means "no base at all" (the one-file image of [doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)). A Dockerfile can have several `FROM` lines, each starting a new **stage** ([section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)).

**2. `RUN`: two forms, and a real trap.** `RUN` runs a command during the build and keeps its file changes as a new layer. It has two forms. The **shell form**, `RUN echo hi`, is run through a shell: Docker runs `/bin/sh -c "echo hi"`. The **exec form**, `RUN ["echo", "hi"]`, is a list: the program is started directly, with no shell. That one difference is visible, and it was the first real surprise in this doc. The first attempt to build with `RUN echo hi` on the doc 01 stand-in failed:

```
$ cat Dockerfile
FROM pybase:1
RUN echo hi

runc run failed: unable to start container process: error during container init: exec: "/bin/sh": stat /bin/sh: no such file or directory
#5 ERROR: process "/bin/sh -c echo hi" did not complete successfully: exit code: 1

$ docker run --rm pybase:1 ls -l /bin /usr/bin/sh   (why: the shell Docker looks for is /bin/sh)
-rwxr-xr-x 1 root root 129648 Dec 27 10:56 /usr/bin/sh

/bin:
total 0
lrwxrwxrwx 1 root root 7 Dec 27 10:56 bin -> usr/bin

$ docker run --rm pybase:2 ls -l /bin   (pybase:2 is pybase:1 with /bin pointing at /usr/bin)
lrwxrwxrwx 1 root root 7 Dec 27 11:27 /bin -> usr/bin
```

**How to read this output:** the Dockerfile is two lines, `FROM pybase:1` and `RUN echo hi`. The build stops at step 5 with `ERROR: process "/bin/sh -c echo hi" did not complete successfully`, and the line above says why: `exec: "/bin/sh": stat /bin/sh: no such file or directory`. It shows what the shell form does: Docker looked for the program `/bin/sh` and the image did not have one **at that path**. The next command shows the cause in the image: the shell exists, but at `/usr/bin/sh`, and `/bin` is a folder with a stray link in it, not the link to `/usr/bin` that real Linux images have. The last command shows the repaired stand-in, `pybase:2`, where `/bin` is a link to `usr/bin`, as in Debian. This is the reason doc 02 uses `pybase:2`. The lesson is general: **every shell-form `RUN` needs `/bin/sh` inside the image**. An image built `FROM scratch` has none, so it must use the exec form or add a shell.

**3. Shell form against exec form: one line, three results.** A Dockerfile with the same message written three ways, building with the output filtered to the lines that matter:

```
$ cat Dockerfile
FROM pybase:2
RUN echo "shell form: home is $HOME"
RUN ["echo", "exec form: home is $HOME"]
RUN ["/bin/sh", "-c", "echo exec form with a shell: home is $HOME"]

$ docker build --progress=plain --no-cache . 2>&1 | grep "home is"
shell form: home is /root
exec form: home is $HOME
exec form with a shell: home is /root
```

**How to read this output:** the three `RUN` lines print `home is` followed by the variable `$HOME`. In the **shell form**, a shell runs the command, so `$HOME` is replaced by the shell with `/root`. In the plain **exec form**, there is no shell, so nothing replaces `$HOME`: `echo` prints the text exactly as written, `exec form: home is $HOME`. In the third line, the exec form is used to start a shell on purpose (`["/bin/sh", "-c", "..."]`), and then `$HOME` is replaced again. So the rule is: **if a command needs variables, pipes (`|`), `&&` or wildcards, it needs a shell**; use the shell form, or start the shell yourself in an exec form. The two forms matter even more for `CMD` ([section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)).

**4. `WORKDIR`, `COPY` and `ADD`, run for real.** One Dockerfile with several of each, then the image inspected (the `app.tar.gz` of the ADD line is a small archive made for the demo, holding a file called `note.txt`):

```
1  FROM pybase:2
2  WORKDIR /srv/app
3  COPY pkg /opt/a
4  COPY pkg/ /opt/b/
5  COPY plain.txt .
6  COPY plain.txt /opt/c/renamed.txt
7  ADD notes.tar.gz /opt/unpacked/
8  COPY --chown=1000:1000 plain.txt /opt/owned.txt
```

```
$ cat Dockerfile
FROM pybase:2
WORKDIR /srv/app
COPY pkg /opt/a
COPY pkg/ /opt/b/
COPY plain.txt .
COPY plain.txt /opt/c/renamed.txt
ADD notes.tar.gz /opt/unpacked/
COPY --chown=1000:1000 plain.txt /opt/owned.txt

$ docker run --rm cp:1 python3 -c "import os; print(os.getcwd())"
/srv/app

$ docker run --rm cp:1 ls /opt/a
mod.py
other.py
$ docker run --rm cp:1 ls /opt/b
mod.py
other.py
$ docker run --rm cp:1 ls /srv/app
plain.txt
$ docker run --rm cp:1 ls /opt/c
renamed.txt
$ docker run --rm cp:1 ls /opt/unpacked
note.txt

$ docker run --rm cp:1 python3 -c "import os; s=os.stat(\"/opt/owned.txt\"); print(s.st_uid, s.st_gid)"   (the file copied with --chown=1000:1000)
1000 1000
$ docker run --rm cp:1 python3 -c "import os; s=os.stat(\"/opt/c/renamed.txt\"); print(s.st_uid, s.st_gid)"   (a file copied without --chown)
0 0
```

**How to read this output, line by line:**

- Line 2, `WORKDIR /srv/app`: creates the folder and makes it the current folder. The first run prints `/srv/app`: that is where a container's program starts, and where the relative `.` of line 5 points. It was created even though no `RUN mkdir` made it: `WORKDIR` creates the folder when it does not exist.
- Lines 3 and 4, `COPY pkg /opt/a` and `COPY pkg/ /opt/b/`: `pkg` is a folder holding `mod.py` and `other.py`. With a folder as the source, `COPY` copies the **contents** of the folder, not the folder itself, so both `ls /opt/a` and `ls /opt/b` show `mod.py` and `other.py`. The trailing slash makes no difference to what is copied.
- Line 5, `COPY plain.txt .`: the destination `.` means the current folder (`/srv/app`), so `ls /srv/app` shows `plain.txt`.
- Line 6, `COPY plain.txt /opt/c/renamed.txt`: with a file name as the destination, the file is copied **and renamed**; the folder `/opt/c` is created on the way.
- Line 7, `ADD notes.tar.gz /opt/unpacked/`: this is what `ADD` does that `COPY` does not. It **unpacks** a local tar archive into the destination, so `ls /opt/unpacked` shows `note.txt`, the file inside the archive, and not the archive itself.
- Line 8, `COPY --chown=1000:1000 ...`: files copied in are owned by root (user 0, group 0) unless told otherwise. The last two commands show that the file copied with `--chown` is owned by user 1000 and group 1000 (`1000 1000`), and the one copied without it is owned by root (`0 0`). Ownership matters as soon as the container does not run as root ([section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)).

**5. When to use `COPY` and when `ADD`.** Use `COPY` for copying files, as the default: it does exactly what it says. `ADD` has two extra behaviours: it unpacks local tar archives (shown above), and it can take a web address as the source and download the file. Both are surprising when they happen by accident, which is why the Docker documentation recommends `COPY` unless you need exactly those features. The URL form was not run here (it needs the internet).

**6. `RUN` and the layer it leaves behind.** Every `RUN` that changes files adds a layer, and the layer keeps its files even if a later `RUN` deletes them. [section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) shows this for real, with sizes. The usual habit that follows from it: do the install and its cleanup **in the same `RUN`**, or use a multi-stage build ([section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)).

### Connecting back

The simple version said these five instructions get an image going: `FROM` chooses the start, `WORKDIR` the bench, `COPY` and `ADD` bring files in, `RUN` does jobs. The runs show each one: the shell that `RUN` needs (and the build that failed without it), the three results of one `echo` line, `WORKDIR` creating `/srv/app`, `COPY` copying the contents of a folder, `ADD` unpacking an archive, and `--chown` changing the owner from 0 to 1000.
