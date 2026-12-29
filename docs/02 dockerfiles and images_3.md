# 02 — Dockerfiles and images, part 3 of 4: the build cache, .dockerignore, and image size

This is part 3 of doc 02. Part 2 ([part 2](02%20dockerfiles%20and%20images_2.md)) covered the settings instructions, `CMD` and `ENTRYPOINT`. This part is about **speed and size**: why the same one-line code change rebuilds in 0.4 seconds with one Dockerfile and in 7.8 seconds with another ([section 6](#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)), how a small file called `.dockerignore` keeps a 60 MB log file and a secrets file out of the build ([section 7](#7-the-dockerignore-file-what-stays-out-of-the-build)), and what an image is made of in bytes, including the surprising fact that deleting a file in a later line does not make the image smaller ([section 8](#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)).

Everything here was run for real on the engine of doc 01, with the stand-in base `pybase:2` and the pre-downloaded packages described in [part 1](02%20dockerfiles%20and%20images_1.md). The two things that could not be run (comparing `python:3.13-slim` and `alpine`) are marked where they come up.

**Common questions about this part, and where each one is answered:**

- What is the build cache, and when is a step reused? → [section 6](#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)
- Why is `requirements.txt` copied before the application code? → [section 6](#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)
- What does `CACHED` mean in the build output? How do I force a full rebuild? → [section 6](#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)
- What is `.dockerignore`, and what goes in it? → [section 7](#7-the-dockerignore-file-what-stays-out-of-the-build)
- What leaks into an image when there is no `.dockerignore`? → [section 7](#7-the-dockerignore-file-what-stays-out-of-the-build)
- Where do the bytes of an image come from? What does `docker history` show? → [section 8](#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)
- Why does `RUN rm` in a later line not make the image smaller? → [section 8](#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)
- What are `slim` and `alpine` base images, and what is `scratch`? → [section 8](#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)

---

## 6. The build cache: why the order of the lines decides how long a rebuild takes

### Simple version

Docker remembers every step it has built. When you build again, for each step it asks "have I done exactly this step before, on exactly this starting point?". If yes, it **reuses the old result** instead of running the step again, and prints `CACHED`. The catch: as soon as one step has to run again, **every step after it has to run again too**, because they sit on top of it. So the rule for a fast Dockerfile is: **put the lines that change rarely at the top, and the lines that change often at the bottom.**

### Real-life example

Baking a layered cake in a bakery that keeps finished layers in the fridge. Today's order is the same cake with different writing on top. The baker takes the sponge, the cream and the fruit layers out of the fridge (cache hits) and only does the writing (the one step that changed). If the order is changed so that the **bottom** layer is different, the baker has to rebuild that layer and every layer above it, even though their recipes did not change, because they were built on the old bottom.

### Real-world use case

A team runs the build on every commit. Python packages take minutes to install and change maybe once a week; code changes dozens of times a day. With the good order, the thousand builds between two package changes each take a few seconds, and only the build after a package change pays the full price. With the bad order every build pays it. The build servers in the pipeline (doc 21 onward) also keep a cache, so the same rule saves their time and money.

### Technical deep dive — proven for real

**1. The rule: how Docker decides a step is reused.** For a step to be reused, three things must be the same as in an earlier build: the step's **text** (the instruction, such as `RUN pip install -r requirements.txt`), the **layer below it** (so any change upstream breaks the chain), and, for `COPY` and `ADD`, the **contents of the files being copied** (Docker compares a checksum of them, not their dates). For `RUN`, the cache looks only at the text of the command, so `RUN pip install` is reused even if the package index has newer versions: the cache does not check the outside world. That is one reason `--no-cache` exists.

**2. The good order, measured.** The Dockerfile of the Accounts API app (explained fully in [section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), reduced to the single stage that matters here:

```
1  FROM pybase:2
2  WORKDIR /code
3  COPY requirements.txt .
4  COPY wheels /wheels
5  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels -r requirements.txt
6  COPY app ./app
7  CMD [...]
```

(Real project: line 4 does not exist and line 5 is `RUN pip install -r requirements.txt`; the `wheels` folder replaces the download because the machine had no internet.) It was built four times: from an empty cache, again with nothing changed, after adding one comment line to the application file `app/main.py`, and after adding one comment line to `requirements.txt`. A small script condensed the build output to one line per step: `ran N s` when the step really ran and took N seconds, or `CACHED` when it was reused. The total time is the wall-clock time of the whole `docker build` command.

```
=== GOOD ORDER (requirements and wheels first, app code last) ===

$ docker build -t cache-good:1 .    (first build, empty cache)
   ran 0.0 s  [1/6] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe
   ran 0.1 s  [2/6] WORKDIR /code
   ran 0.0 s  [3/6] COPY requirements.txt .
   ran 0.0 s  [4/6] COPY wheels /wheels
   ran 4.3 s  [5/6] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheel
   ran 0.0 s  [6/6] COPY app ./app
   total build time: 7.9 s

$ docker build -t cache-good:1 .    (second build, nothing changed)
   ran 0.0 s  [1/6] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe
      CACHED  [2/6] WORKDIR /code
      CACHED  [4/6] COPY wheels /wheels
      CACHED  [3/6] COPY requirements.txt .
      CACHED  [5/6] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheel
      CACHED  [6/6] COPY app ./app
   total build time: 0.3 s

$ echo "# edited" >> app/main.py ; docker build -t cache-good:1 .    (one line of app code changed)
   ran 0.0 s  [1/6] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe
      CACHED  [2/6] WORKDIR /code
      CACHED  [3/6] COPY requirements.txt .
      CACHED  [4/6] COPY wheels /wheels
      CACHED  [5/6] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheel
   ran 0.1 s  [6/6] COPY app ./app
   total build time: 0.4 s

$ echo "# edited" >> requirements.txt ; docker build -t cache-good:1 .    (requirements.txt changed)
   ran 0.0 s  [1/6] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe
      CACHED  [2/6] WORKDIR /code
   ran 0.0 s  [3/6] COPY requirements.txt .
   ran 0.0 s  [4/6] COPY wheels /wheels
   ran 4.3 s  [5/6] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheel
   ran 0.0 s  [6/6] COPY app ./app
   total build time: 7.8 s
```

**How to read this output:**

- **First build, empty cache:** every step ran. Step 5, the package install, took 4.3 seconds, and the whole build 7.9 seconds. (The `FROM` line says `ran 0.0 s` and not `CACHED` because resolving the base image is always done; it takes no real time.)
- **Second build, nothing changed:** all five steps after `FROM` say `CACHED` and the whole build took 0.3 seconds. Nothing was built; Docker only checked and confirmed. (The lines are not in numeric order, `[4/6]` before `[3/6]`: BuildKit prints steps as it finishes checking them, and checks the independent ones side by side.)
- **One line of application code changed:** steps 2 to 5 are `CACHED`, **including the 4.3-second package install**, and only step 6 (`COPY app ./app`) ran, in 0.1 seconds. The whole build took 0.4 seconds. This is the build a developer runs fifty times a day.
- **`requirements.txt` changed:** step 3 ran (its contents differ), and so, **because they come after it**, steps 4, 5 and 6 ran too, even though `wheels` and `app` were not touched. The package install ran again: 4.3 seconds, 7.8 seconds in all. This is the price of changing the packages, and it should be paid only when the packages change.

**3. The bad order, measured.** The same project with the code copied first:

```
=== BAD ORDER (COPY . . first, then the install: any change to any file re-runs the install) ===

$ cat Dockerfile.bad
FROM pybase:2
WORKDIR /code
COPY . .
RUN python3 /code/wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /code/wheels -r requirements.txt
CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

$ docker build -f Dockerfile.bad -t cache-bad:1 .    (first build)
   ran 0.0 s  [1/4] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe
      CACHED  [2/4] WORKDIR /code
   ran 0.1 s  [3/4] COPY . .
   ran 4.3 s  [4/4] RUN python3 /code/wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /
   total build time: 8.0 s

$ echo "# edited" >> app/main.py ; docker build -f Dockerfile.bad -t cache-bad:1 .    (the same one-line code change as above)
   ran 0.0 s  [1/4] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe
      CACHED  [2/4] WORKDIR /code
   ran 0.1 s  [3/4] COPY . .
   ran 4.3 s  [4/4] RUN python3 /code/wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /
   total build time: 7.8 s
```

**How to read this output:** the Dockerfile is `COPY . .` (everything, including the code) **before** the install. The first build is similar to the good one. Then the very same one-line change to `app/main.py` was made, as in the good-order test. This time step 3, `COPY . .`, has to run (a file inside what it copies changed), and so step 4, the package install, **runs again** too: 4.3 seconds spent re-installing packages that did not change, 7.8 seconds in total, against 0.4 seconds with the good order. Nothing was wrong with the packages; they were simply on top of a layer that changed.

![Layer order decides what a rebuild can reuse](../diagrams/doc02_cache_order.png)

**How to read this diagram:** the left column is the bad order, the right column the good order, both after the same one-line change to `app/main.py`. Each box is one step; green with `CACHED` means reused, red means it had to run again. On the left, `COPY . .` runs (red) and drags the package install (red, 4.3 s) with it, so the whole build is 7.8 s. On the right, the only red box is `COPY app` at the very bottom (0.1 s); everything above it, including the package install, is green, so the whole build is 0.4 s. The note under the left column is the rule: once a step changes, every step after it must run again.

**4. The recipe that follows.** Copy the file that lists the packages (`requirements.txt`), install the packages, **then** copy the code. In a Dockerfile: dependencies first, code last. For any Dockerfile, read it from the bottom: the lines that change most often (your code) belong at the bottom, and the lines that change least (the base image, the system packages) at the top.

**5. Controlling the cache.** `docker build --no-cache .` ignores the cache and runs every step (it was used to produce the output in [section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it), so that every step could be seen running). `docker builder prune` deletes the build cache to free disk space. A build that must pick up newer package versions needs either `--no-cache`, or a change to the text of the `RUN` line or of `requirements.txt` (for example pinned versions, which the project's `requirements.txt` has).

### Connecting back

The simple version said Docker reuses a step it has built before, and everything after a changed step runs again, so rarely changing lines go first. The measurements show it in seconds: the same one-line code change took 0.4 seconds with the code copied last and 7.8 seconds with the code copied first, and the `requirements.txt` change correctly paid the full 7.8 seconds in both.

---

## 7. The .dockerignore file: what stays out of the build

### Simple version

`.dockerignore` is a list of file and folder names that must **not** be sent to the build. It works like a "do not pack" list when moving house: old newspapers, the contents of the rubbish bin and your private diary stay behind. Without it, the build sends your whole folder, and a `COPY . .` puts all of it, secrets included, inside the image.

### Real-life example

A courier picks up a parcel from your desk. If you tell them "take everything on the desk", your lunch, your passwords sticky note and last year's receipts all go in the parcel. A packing list that says "only these three items" keeps the parcel small and private. `.dockerignore` is that list, and it is read **before** the parcel is picked up, so the ignored items are never even carried to the van.

### Real-world use case

Every project folder collects things an image must not contain: `.env` files with secrets, `.git` history, local virtual environments (`venv/`), test data, log files, editor settings, the Dockerfile itself. Almost every real repository has a `.dockerignore` next to its Dockerfile, for two reasons: **smaller, faster builds** (less is sent to the engine) and **nothing private ends up in an image that may be shared** through a registry.

### Technical deep dive — proven for real

**1. The test setup.** The build folder for the Accounts API was given three extra items: a `.env` file with made-up test values, a 60 MB `big.log` file of junk, and a `tests/` folder. A Dockerfile whose second line is `COPY . .` (the "copy everything" habit) was built **twice**: first with no `.dockerignore`, then with one. The `.dockerignore` file that was added has seven lines, one pattern per line:

```
.env
*.log
__pycache__/
*.pyc
tests/
Dockerfile*
.dockerignore
```

`.env` is the secrets file; `*.log` is every file ending in `.log`; `__pycache__/` and `*.pyc` are Python's compiled leftovers; `tests/` the tests; `Dockerfile*` any file whose name starts with Dockerfile; `.dockerignore` the list itself. The result:

```
the build folder has: app/  wheels/  requirements.txt  Dockerfile  .env  big.log (60 MB of junk)  tests/

$ ls -a
. .. .env Dockerfile Dockerfile.bad Dockerfile.copyall Dockerfile.health app big.log requirements.txt tests wheels 

--- WITHOUT a .dockerignore file ---
$ docker build -f Dockerfile.copyall -t ign:1 .   (the line about the build context)
transferring context: 60.02MB
$ docker run --rm ign:1   (what ended up inside the image, in /code)
. .. .env Dockerfile Dockerfile.bad Dockerfile.copyall Dockerfile.health app big.log requirements.txt tests wheels 
$ docker run --rm ign:1 python3 -c "print(open(\"/code/.env\").read())"   (the .env file went into the image)
SECRET_KEY=local-test-value-only
DATABASE_URL=postgresql+asyncpg://user:pass@localhost/db

--- WITH a .dockerignore file ---
$ cat .dockerignore
.env
*.log
__pycache__/
*.pyc
tests/
Dockerfile*
.dockerignore

$ docker build -f Dockerfile.copyall -t ign:2 .
transferring context: 4.51kB
$ docker run --rm ign:2
. .. app requirements.txt wheels 
```

**How to read this output:**

- **Without `.dockerignore`:** the build line `transferring context: 60.02MB` shows that 60 MB was sent to the engine, almost all of it the log file. Listing the folder inside the image (`ls -a` printed `.env`, `big.log`, `tests`, the Dockerfiles and the rest) shows **everything arrived inside the image**. The next run proves why that is dangerous: Python opens `/code/.env` inside the image and prints the secret values it holds (made-up test values here). Anyone who gets the image gets the file; a secret copied into an image stays in its layer **even if a later line deletes it** ([section 8](#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) shows why).
- **With `.dockerignore`:** the same Dockerfile now reports `transferring context: 4.51kB`, and `ls -a` inside the image shows only `app`, `requirements.txt` and `wheels`: no `.env`, no log file, no tests, no Dockerfiles.
- A caveat to read the two numbers fairly: BuildKit sends only the files that changed since it last saw the folder, and the 15 MB `wheels` folder had already been sent in earlier builds, so it is counted in neither number. The 60 MB log file is what the comparison is about; with the pre-downloaded packages counted too, the "without" number would be larger.

**2. Pattern basics.** One pattern per line. `*` matches any characters inside a name, `**` matches across folders, a pattern ending in `/` is a folder, and a line starting with `#` is a comment. `!name` re-includes something an earlier line excluded. The file must be called `.dockerignore` and sit in the **root of the build context** (the folder at the end of the `docker build` command). Note what was **not** in the list: `app/`, `requirements.txt` and `wheels/`: these are what the image needs.

**3. What a typical Python project ignores.** `.env` and other secrets files, `.git/`, `venv/` or `.venv/`, `__pycache__/` and `*.pyc`, `*.log`, test and documentation folders the image does not need, and `Dockerfile*` and `.dockerignore` themselves. A common safe habit is to list everything with `*` and then re-include only what is needed with `!` lines, so that a new secret file added next year is excluded by default. That variant was not run here; it follows from the `!` rule above.

### Connecting back

The simple version said `.dockerignore` stops files from being sent to the build and from landing in the image through `COPY . .`. The runs show both: 60.02 MB sent and a readable `.env` inside the image without it, and a 4.51 kB context with only `app`, `requirements.txt` and `wheels` inside with it.

---

## 8. Image size, base images, and why deleting a file does not shrink an image

### Simple version

An image is the sum of its layers, and **layers only ever add**. A later line that deletes a file does not remove the file from the earlier layer; it only hides it. So deleting does not make an image smaller. To make an image small: start from a small base, install only what is needed, and keep build tools in a separate stage that is thrown away ([section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)).

### Real-life example

A photo album with transparent sheets. Every sheet you add can cover something on the sheet below, but the thing underneath is still there and still adds to the weight. Taking a photo out would mean rebuilding the album without that sheet. "Deleting" a file in a later layer is a transparent sheet drawn over it.

### Real-world use case

Small images start faster (less to download on every new server), cost less in registry storage and network, and have less inside them to attack (doc 05). A team that ships an 800 MB image for a 5 MB program notices it every time a deploy has to pull it onto ten servers.

### Technical deep dive — proven for real

**1. Where the bytes are.** `docker images` shows one number per image; `docker history` shows the size of each layer. The single-stage image of the Accounts API (the Dockerfile of [section 6](#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes), built as `size-single:1`), newest layer first:

```
$ docker images --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}"      (an excerpt: three of the rows of the full capture in section 9)
REPOSITORY:TAG          SIZE
size-single:1           253MB
pybase:2                124MB
hello-scratch:latest    1.14MB
```

The table below shows the same image's layers, taken from `docker history` (the full capture, with the other images, is in [section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)):

| size | layer (instruction that made it) | what it is |
|---|---|---|
| 0 B | `CMD [...]` | only a setting, no files |
| 205 kB | `COPY app ./app` | the application code |
| 76.3 MB | `RUN ... pip install ...` | the installed packages |
| 15.5 MB | `COPY wheels /wheels` | the pre-downloaded package files (this folder only exists because there was no internet) |
| 12.3 kB | `COPY requirements.txt .` | one small text file |
| 8.19 kB | `WORKDIR /code` | the empty folder |
| 90.4 MB | (the base image) | the stand-in Python base |

**How to read this table:** read from the bottom up to follow the build. The base is 90.4 MB of the layers, the packages are 76.3 MB, and the code that you actually wrote is 205 kB, a quarter of one percent of the image. Most of an image is almost always **the base and the installed packages, not your own code**. That tells you where to save: a smaller base, fewer packages, no leftovers.

**An honest note about two numbers that disagree.** Adding the layer column gives about 182 MB (90.4 + 0.008 + 0.012 + 15.5 + 76.3 + 0.205), while `docker images` prints 253 MB for the same image, and the base alone is a 90.4 MB layer but a 124 MB image. In this engine (which uses containerd's image store) the two commands do not count the same thing; the capture does not say which counts what, so this doc does not guess. The numbers can still be compared **with themselves**: the comparisons below use the same command on both sides, and both commands agree on which image is smaller.

**2. The smallest possible image.** `hello-scratch`, from doc 01 ([doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)), is built `FROM scratch` (no base image at all) and holds one small program: **1.14 MB** in the table above, against 124 MB for the stand-in Python base. A container needs a kernel (it borrows the machine's) and the files its program needs, and nothing else. Real Python services cannot go this far because Python itself needs a runtime and libraries; this shows how much of a typical image is "the rest of an operating system".

**3. Deleting does not shrink: the experiment.** One Dockerfile installs the packages, then **deletes the `/wheels` folder in the next line**, hoping to give back the 15.5 MB. Its `RUN` deletes the folder with a Python one-liner, because the `rm` program does not run in this stand-in image:

```
1  FROM pybase:2
2  WORKDIR /code
3  COPY requirements.txt .
4  COPY wheels /wheels
5  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels -r requirements.txt
6  RUN python3 -c "import shutil; shutil.rmtree('/wheels')"
7  COPY app ./app
8  CMD [...]
```

| image | what changed | `docker images` size |
|---|---|---|
| `size-single:1` | no deletion | 253 MB |
| `size-rm:1` | deletes `/wheels` in line 6 | 253 MB |

**How to read this table:** the two images report **the same size**. The 15.5 MB folder was copied in by line 4, which made a layer, and layers are never edited afterwards. Line 6 added a new layer recording "this folder is gone", which hides the files from the container's view of the filesystem, but the bytes still sit in the layer from line 4, inside the image. (That the deleted files stay in the earlier layer follows from how layers work in [doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of); the hiding marker itself was not opened here.) The same thing is why a secret copied in by one line and deleted by the next is **still in the image**.

**4. How to really make it small.** Three habits, in the order of effect:

- **A smaller base.** The real `python:3.13-slim` is a trimmed Debian with Python; the real `python:3.13-alpine` is smaller still, built on Alpine Linux (a very small Linux distribution that uses a different standard C library, called musl, where Debian-based images use glibc). Both descriptions are general knowledge, not something run in this session; **the images could not be pulled or measured on this machine** (Docker Hub is blocked here), so no sizes are given for them in this doc. Know the trade-off: `alpine` images are small, but some Python packages that ship ready-made compiled files for glibc (a "wheel") have none for musl, and then pip has to compile them from source, which needs a compiler and takes longer, which can erase the saving. `slim` is the common middle way for Python services.
- **Do not leave leftovers in the same layer you create.** In a single `RUN`, install and clean up together (for example, a package manager's cache deleted in the same command), because a later `RUN` cannot give the space back (see the experiment above). For pip, `--no-cache-dir` stops pip from saving its download cache inside the image; it is on the real `Dockerfile` of [section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line).
- **A multi-stage build.** Do the messy work (install, compile) in one stage and copy only the result into a clean final stage. It is the strongest of the three, and it is the next section.

### Connecting back

The simple version said layers only add, so deleting a file in a later line cannot shrink an image. The experiment shows it: 253 MB with the deletion, 253 MB without. The history shows where the bytes really are (base and packages, not code), and the habits that follow (smaller base, no leftovers, and multi-stage builds in [section 9](02%20dockerfiles%20and%20images_4.md#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)) go after those.
