# 02 — Dockerfiles and images, part 4 of 4: multi-stage builds, the FastAPI Dockerfile, how it was captured, and the questions

This is the last part of doc 02. Part 3 ([part 3](02%20dockerfiles%20and%20images_3.md)) showed the build cache, `.dockerignore`, and where an image's bytes are. This part uses everything so far in one place: the **multi-stage build** that keeps build tools out of the final image ([section 9](#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)), then the complete **Dockerfile for the FastAPI Accounts app**, read line by line and run for real ([section 10](#10-the-dockerfile-for-the-fastapi-app-line-by-line)), an honest account of **how the output in this doc was captured** and what could not be run ([section 11](#11-how-the-output-in-this-doc-was-actually-captured)), and the **interview questions and practice questions** ([section 12](#12-interview-questions-and-practice-questions)).

**Common questions about this part, and where each one is answered:**

- What is a multi-stage build, and how much smaller is the result? → [section 9](#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)
- What does `COPY --from=builder` do? Why can't the final image see the builder's files? → [section 9](#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)
- What does the full Dockerfile of the FastAPI app look like, and what does each line do? → [section 10](#10-the-dockerfile-for-the-fastapi-app-line-by-line)
- Does the image really run? Can I check it is healthy, read its settings, and see which process is process 1? → [section 10](#10-the-dockerfile-for-the-fastapi-app-line-by-line)
- Can a build pass and the container still not work? → [section 10](#10-the-dockerfile-for-the-fastapi-app-line-by-line)
- Which parts of doc 02 were run for real, and which are from general knowledge? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What could an interviewer ask about Dockerfiles, and where are the practice questions? → [section 12](#12-interview-questions-and-practice-questions)

---

## 9. Multi-stage builds: keeping the build tools out of the final image

### Simple version

A multi-stage build is a Dockerfile with **more than one `FROM`**. Each `FROM` starts a new, separate image (a stage). The first stage is a messy workshop where you install and build things. The last stage is a clean room, and you carry only the finished product from the workshop into it with `COPY --from=`. Everything left in the workshop (tools, downloaded files, caches) is thrown away.

### Real-life example

Building a wooden chair in a garage and delivering it to a customer's living room. The garage has sawdust, saws and offcuts. You do not deliver the garage: you carry the finished chair into a clean room. Each stage is one room; `COPY --from=` is carrying the chair from one to the other.

### Real-world use case

A Python service that needs a compiler to build some packages uses a first stage with the compiler to build them, and a second stage with only Python and the built result. A Go or Rust service builds in a stage with the whole toolchain (hundreds of MB) and ends in a final image of a few MB, that holds one program. (This last sentence is general knowledge, not run here; the run below is a Python app.)

### Technical deep dive — proven for real

![A multi-stage build](../diagrams/doc02_multi_stage.png)

**How to read this diagram:** two stages side by side. The left box (amber) is **stage 1, the builder**: it starts `FROM pybase:2`, copies in the 15.5 MB of `wheels` and the `requirements.txt`, and runs the package install into a folder `/install`. The right box (green) is **stage 2, the final image**: it starts again `FROM pybase:2` (a new, clean base), receives only `/install` through the blue arrow (`COPY --from=builder`, 71.3 MB), and then copies the application code (205 kB). The builder alone would be a 252 MB image; the final image is 215 MB. The note under the picture says what stays behind: the `wheels/` folder and the leftovers of the install step never reach stage 2.

**1. The Dockerfile.** It has two `FROM` lines:

```
1   FROM pybase:2 AS builder
2   WORKDIR /build
3   COPY requirements.txt .
4   COPY wheels /wheels
5   RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt
6
7   FROM pybase:2
8   WORKDIR /code
9   COPY --from=builder /install /usr/local/lib/python3.13/site-packages
10  COPY app ./app
11  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What the new pieces do:**

- Line 1, `FROM pybase:2 AS builder`: `AS builder` **names** this stage, so that a later line can refer to it. (A stage can also be referred to by its number, starting at 0.)
- Line 5, `--target /install`: tells pip to put everything it installs in one folder, `/install`, instead of the Python's usual `site-packages`. That one folder is the "finished product" to carry over. (In the real project line, `--prefix=/install` plays the same role; see [section 10](#10-the-dockerfile-for-the-fastapi-app-line-by-line).)
- Line 7, a second `FROM pybase:2`: starts a **brand new image** from the base, with none of stage 1's files. Nothing above this line ends up in the final image unless a later line copies it.
- Line 9, `COPY --from=builder /install /usr/local/lib/python3.13/site-packages`: the key line. `--from=builder` says "the source is not my build folder but the filesystem of the stage called builder". It copies `/install` from there into the Python's package folder in the final image.

**2. It runs, and the builder's files are not in it.** The final image was started and checked, then the same checks were made on the builder stage alone (built with `--target builder`, which stops after that stage):

```
$ cat Dockerfile.multi
FROM pybase:2 AS builder
WORKDIR /build
COPY requirements.txt .
COPY wheels /wheels
RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt

FROM pybase:2
WORKDIR /code
COPY --from=builder /install /usr/local/lib/python3.13/site-packages
COPY app ./app
CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

$ docker run -d --name ms -p 8000:8000 size-multi:1
2a422f4db232
$ docker logs ms | tail -2
INFO:     Application startup complete.
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
$ curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/docs
200

$ docker run --rm size-builder:1 ls /wheels | head -3   (but it is in the builder stage)
annotated_doc-0.0.7-py3-none-any.whl
annotated_types-0.8.0-py3-none-any.whl
anyio-4.16.0-py3-none-any.whl
$ docker run --rm size-multi:1 ls /wheels   (the wheels never reached the final image)
ls: cannot access '/wheels': No such file or directory
```

**How to read this output:** the first block repeats the Dockerfile. The container started from the multi-stage image (`size-multi:1`) logs `Application startup complete`, and `curl` to `/docs` answers `200`: the app **works** even though it was installed in a different stage. The second block lists the `wheels` folder of the builder stage image (`size-builder:1`), which shows the pre-downloaded package files, and then tries the same `ls /wheels` on the final image: `No such file or directory`. The package files did their job in stage 1 and never travelled.

**3. The sizes, side by side.** All four images were built from the same folder:

```
$ docker images --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}" | grep -E "REPOSITORY|hello-scratch|pybase:2|size-"
```

| image | what it is | `docker images` size |
|---|---|---|
| `size-single:1` | one stage, wheels kept | 253 MB |
| `size-rm:1` | one stage, `/wheels` deleted in a later line | 253 MB |
| `size-builder:1` | the builder stage alone | 252 MB |
| `size-multi:1` | the multi-stage final image | 215 MB |
| `pybase:2` | the stand-in base alone | 124 MB |
| `hello-scratch:latest` | `FROM scratch`, one program | 1.14 MB |

and the layers of the two images that matter, from `docker history` (newest first, as in [section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)):

| `size-single:1` | `size-multi:1` |
|---|---|
| 0 B, `CMD` | 0 B, `CMD` |
| 205 kB, `COPY app ./app` | 205 kB, `COPY app ./app` |
| 76.3 MB, `RUN ... pip install` | 71.3 MB, `COPY /install ...` |
| 15.5 MB, `COPY wheels /wheels` | (not there) |
| 12.3 kB, `COPY requirements.txt .` | (not there) |
| 8.19 kB, `WORKDIR /code` | 8.19 kB, `WORKDIR /code` |
| 90.4 MB, the base | 90.4 MB, the base |

**How to read these two tables:** the multi-stage image is **38 MB smaller by `docker images` (215 against 253 MB)** and about **20.5 MB smaller by the layer sizes** (the single-stage `pip install` layer, 76.3 MB, plus the 15.5 MB `wheels` layer, 91.8 MB together, against one 71.3 MB layer). The note in [section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) still applies: the two ways of counting do not give the same total in this engine, but they agree that the multi-stage image is smaller. The 71.3 MB copied folder is 5 MB smaller than the 76.3 MB install layer; why was not investigated. Read the numbers as **modest, not dramatic: this app does not need a compiler**, so the build stage has little to throw away except the package files. The pattern earns much more when a build stage needs compilers, headers or a whole toolchain (general knowledge, not run here).

### Connecting back

The simple version said a multi-stage build is a messy workshop and a clean room, with the finished product carried across. The runs show it: the builder holds the `wheels` folder, the final image does not (`ls /wheels` fails), the app in the final image still serves `/docs` with 200, and the image is smaller (215 against 253 MB).

---

## 10. The Dockerfile for the FastAPI app, line by line

### Simple version

This is the Dockerfile that packages the **Accounts API**, the FastAPI app of the main series, so that anyone with Docker can start it with one command and get the same result. It uses everything in doc 02: a stage for installing, a clean stage for running, settings, a health check, and an exec-form start command.

### Real-life example

The boxed meal kit. The recipe card is the Dockerfile; the box contains the exact ingredients (pinned packages) and the instructions for the last step (the start command). Whoever opens the box gets the same dinner, on any kitchen.

### Real-world use case

The same Dockerfile is used on a developer's laptop, in the build pipeline (doc 14 onward), and by the platform that runs it in production (doc 08 onward). The people who run it need not know Python or FastAPI: they know `docker run`.

### Technical deep dive — proven for real

**1. Two files, one plan.** `docker/accounts-api/Dockerfile` is for a machine with internet. `docker/accounts-api/Dockerfile.offline` is the one that was **built and run** in this session, on a machine without internet. They have the same structure; the differences are marked below. First the one that was run, with line numbers, since the explanation refers to them:

```
 1  # stand-in base image pybase:2, the real project line is: FROM python:3.13-slim AS builder
 2  FROM pybase:2 AS builder
 3  WORKDIR /build
 4  # requirements first so this layer is cached until requirements change
 5  COPY requirements.txt .
 6  # wheels folder replaces the download from pypi, used because the build had no internet
 7  COPY wheels /wheels
 8  # install into a separate folder, the real project line is: RUN pip install --prefix=/install -r requirements.txt
 9  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt
10
11  # final image starts clean, nothing from the builder except /install
12  FROM pybase:2
13  ENV PYTHONUNBUFFERED=1 \
14      PYTHONDONTWRITEBYTECODE=1
15  WORKDIR /code
16  COPY --from=builder /install /usr/local/lib/python3.13/site-packages
17  # app code last, it changes most often
18  COPY app ./app
19  EXPOSE 8000
20  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
21    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
22  # exec form so uvicorn is process 1 and receives SIGTERM
23  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each line does:**

- Line 1: a comment saying the stand-in base is used and what the real line is. A line starting with `#` is ignored by Docker.
- Line 2, `FROM pybase:2 AS builder`: stage 1, named `builder`. In the real project, `FROM python:3.13-slim AS builder`.
- Line 3, `WORKDIR /build`: the folder the builder stage works in.
- Line 5, `COPY requirements.txt .`: copy only the package list first (the cache rule of [section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)).
- Line 7, `COPY wheels /wheels`: bring in the pre-downloaded packages. This line exists **only** because the machine had no internet; the real file does not have it.
- Line 9, `RUN python3 /wheels/pip-...whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt`: install every package in the list into `/install`. `--no-index` means "do not go to the internet", `--find-links /wheels` means "find the files in this folder". (pip is run straight from its own wheel file because the stand-in base has no pip installed.) The real line: `RUN pip install --no-cache-dir --prefix=/install -r requirements.txt`.
- Line 12, `FROM pybase:2`: stage 2, a clean image. This is the image that ships.
- Lines 13 and 14, `ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1` (the `\` at the end of line 13 continues the instruction on the next line): the first makes Python print its output at once instead of holding it back, so `docker logs` shows lines as they happen; the second stops Python from writing `.pyc` cache files into the image.
- Line 15, `WORKDIR /code`: the folder the app runs in.
- Line 16, `COPY --from=builder /install /usr/local/lib/python3.13/site-packages`: carry the installed packages from the builder into the Python in the final image ([section 9](#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image)).
- Line 18, `COPY app ./app`: the application code, **last**, so that a code change re-runs only this line.
- Line 19, `EXPOSE 8000`: documents the port the app listens on ([section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)). It does not publish it.
- Lines 20 and 21, `HEALTHCHECK ...`: every 10 seconds, fetch `/docs` from inside the container; 3 failed tests in a row mean unhealthy; failures in the first 5 seconds do not count.
- Line 23, `CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]`: start the web server `uvicorn`, serving the object `app` in the file `app/main.py`. In the **exec form** so that it is process 1 and gets SIGTERM ([section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)). `--host 0.0.0.0` makes it listen on **all** network addresses of the container; the default, `127.0.0.1`, would be reachable only from inside the container, and `-p` could not reach it.

**2. The real one, for a machine with internet (not run here):**

```
 1  # the version for a machine with internet, base image from docker hub
 2  FROM python:3.13-slim AS builder
 3  WORKDIR /build
 4  # requirements first so this layer is cached until requirements change
 5  COPY requirements.txt .
 6  # install into a separate folder that the final image copies
 7  RUN pip install --no-cache-dir --prefix=/install -r requirements.txt
 8
 9  # final image starts clean, nothing from the builder except /install
10  FROM python:3.13-slim
11  ENV PYTHONUNBUFFERED=1 \
12      PYTHONDONTWRITEBYTECODE=1
13  WORKDIR /code
14  COPY --from=builder /install /usr/local
15  # app code last, it changes most often
16  COPY app ./app
17  EXPOSE 8000
18  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
19    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
20  # exec form so uvicorn is process 1 and receives SIGTERM
21  CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**How it differs, line by line against the one above:** `FROM python:3.13-slim` replaces the stand-in on both `FROM` lines (lines 2 and 10); the `COPY wheels` line is gone; the install (line 7) downloads from the internet with `pip install --no-cache-dir --prefix=/install`, where `--prefix` puts the files under `/install/lib/python3.13/site-packages` and the scripts under `/install/bin`; line 14 then copies `/install` onto `/usr/local`, which merges both into the Python of the final image; the check (lines 18 and 19) and the start command (line 21) use `python`, the name the official Python image provides. **This version was not built or run**, since Docker Hub cannot be reached from here: it is written from the same plan, and the pattern is the usual one for Python images, but nothing in this doc proves it for your machine. Build it with `docker build -t accounts-api:1.0 .` next to the `app/` folder, and if something differs, the output of `docker build --progress=plain .` will say where.

**3. The checks of the run version.** The offline file was built into `accounts-api:1.0`, started, and inspected:

```
$ docker build -t accounts-api:1.0 .
$ docker images accounts-api --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}"
REPOSITORY     TAG       SIZE
accounts-api   1.0       215MB

$ docker run -d --name fin -p 8000:8000 -e SECRET_KEY=another-test-value accounts-api:1.0
15ae94037095
$ docker logs fin
INFO:     Application startup complete.
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
[358b0cb5-39e4-4c05-8f1c-8c398ce0302f] GET /docs -> 200 (0.29ms)
INFO:     127.0.0.1:39346 - "GET /docs HTTP/1.1" 200 OK
$ docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
NAMES     STATUS                   PORTS
fin       Up 7 seconds (healthy)   0.0.0.0:8000->8000/tcp
$ curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/docs
200
$ curl -s http://127.0.0.1:8000/openapi.json | python3 -c ...   (the routes the app serves)
GET     /accounts
POST    /accounts
GET     /accounts/{account_id}
POST    /accounts/{account_id}/withdraw
POST    /register
POST    /token
POST    /transfers
GET     /webhook-deliveries
POST    /webhook-subscriptions
GET     /webhook-subscriptions
POST    /webhooks/payments

$ docker exec fin python3 -c "from app.config import settings; print(settings.secret_key, settings.algorithm)"   (a setting from -e, and one left at its default)
another-test-value HS256

$ docker exec fin ps -ef   (uvicorn is process 1 of the container, because the CMD is in exec form)
UID          PID    PPID  C STIME TTY          TIME CMD
root           1       0 14 11:34 ?        00:00:01 python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000
root          18       0 50 11:34 ?        00:00:00 ps -ef
```

**How to read this output:**

- `docker images accounts-api` says the image is 215 MB (the same as `size-multi:1`: the same two-stage plan).
- The container was started with `-p 8000:8000` (publish) and `-e SECRET_KEY=another-test-value` (a made-up test value passed at run time, never written into the image). `docker logs` shows uvicorn reporting `Application startup complete` and a first request being logged from `127.0.0.1`, the address the health check uses, answered 200.
- `docker ps` says `Up 7 seconds (healthy)`: the check of lines 20 and 21 ran and passed, and the port mapping `0.0.0.0:8000->8000/tcp` shows the published port.
- `curl .../docs` answers `200`. The list of eleven routes comes from asking the running app for its `openapi.json` and printing each method and path: the Accounts app of the main series (accounts, transfers, webhooks) is really inside.
- `docker exec fin python3 -c "from app.config import settings; ..."` prints `another-test-value HS256`: `secret_key` came from the `-e` flag, and `algorithm` stayed at its default, `HS256`. So settings reach the app through environment variables, as part 2 explained.
- `docker exec fin ps -ef` shows uvicorn as **process 1**: because the `CMD` is in exec form, there is no shell in front of it.

**4. A passing build is not a working container: a real example.** The very first build of this image **succeeded**, and the container still died. The capture:

```
$ docker build -t accounts-api:test .   (builds fine: pip installed everything in requirements.txt)
$ docker run -d --name aa -p 8000:8000 accounts-api:test
$ docker ps -a --filter name=^aa$ --format "table {{.Names}}\t{{.Status}}"
NAMES     STATUS
aa        Exited (1) 7 seconds ago
$ docker logs aa 2>&1 | tail -3
  File "/usr/local/lib/python3.13/site-packages/sqlalchemy/util/concurrency.py", line 83, in _initialize
    raise ImportError(_ERROR_MESSAGE) from e
ImportError: The SQLAlchemy asyncio module requires that the Python 'greenlet' library is installed.  In order to ensure this dependency is available, use the 'sqlalchemy[asyncio]' install target:  'pip install sqlalchemy[asyncio]
```

**How to read this output:** `docker build` finished without an error, so a first look says "it worked". But `docker ps -a` shows the container `Exited (1) 7 seconds ago`, and its log ends with `ImportError: The SQLAlchemy asyncio module requires that the Python 'greenlet' library is installed`. The build only **installs** the packages in `requirements.txt`; it does not start the app. The list was missing one package that SQLAlchemy's asyncio part needs. The fix was one line in `requirements.txt` (`greenlet==3.5.6`), and the rebuild produced the image above. The lesson is the reason for the `HEALTHCHECK` and for running the image once after every build change: **the build proves the steps ran, not that the program works.**

**5. What this Dockerfile does not do yet.** It runs as root (there is no `USER` line, so the `USER` of [section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) is not applied), it has no secrets handling beyond passing `-e`, and it does not talk to a database: the Accounts app of the main series uses PostgreSQL. Doc 03 adds networks and volumes, doc 04 adds the database with Docker Compose, and doc 05 hardens the image (non-root user, secrets, scanning).

**The `requirements.txt` file in full.** The Dockerfile above copies this file and installs it. It is `docker/accounts-api/requirements.txt` in the build folder of the app, and it is shown here in full so that the doc can be followed without any other file:

```
1   fastapi==0.168.5
2   uvicorn==0.55.0
3   sqlalchemy==2.1.10
4   asyncpg==0.32.0
5   pydantic==2.13.5
6   pydantic-settings==2.16.4
7   PyJWT==2.15.0
8   bcrypt==5.1.0
9   httpx==0.29.0
10  websockets==17.4
11  python-multipart==0.0.36
12  greenlet==3.5.6
```

What each line does (every line is `package==exact version`, which is called **pinning**: the same versions are installed on every build, so a rebuild next month does not silently pull newer, possibly broken versions):

- Line 1, `fastapi`: the web framework that turns Python functions into HTTP endpoints.
- Line 2, `uvicorn`: the server program that listens on the port and hands requests to FastAPI.
- Line 3, `sqlalchemy`: the toolkit that talks to the database with Python objects instead of hand-written SQL.
- Line 4, `asyncpg`: the PostgreSQL driver used by SQLAlchemy in its asynchronous mode.
- Lines 5 and 6, `pydantic` and `pydantic-settings`: checking of incoming data, and reading settings from environment variables.
- Lines 7 and 8, `PyJWT` and `bcrypt`: login tokens, and password hashing.
- Line 9, `httpx`: a client for calling other web services, used by the tests.
- Line 10, `websockets`: support for WebSocket connections.
- Line 11, `python-multipart`: reading form uploads.
- Line 12, `greenlet`: a helper that SQLAlchemy's asynchronous mode needs.

### Connecting back

The simple version said this Dockerfile packages the Accounts API so one command starts it. The line-by-line read shows the pieces (stage 1 installs, stage 2 runs, code last, exec-form start); the run shows it working (healthy, 200, eleven routes, settings read from `-e`, uvicorn as process 1); and the first build shows the one lesson a green build cannot teach: the container still has to be run.

---

## 11. How the output in this doc was actually captured

### Simple version

Every output in doc 02 came from a real command run on a real Docker engine, except where the doc says otherwise. This section lists exactly what was real, what was changed to fit the machine, and what was **not** run.

### Real-life example

A restaurant review that says "I ate the soup and the bread, I did not order the dessert, and the kitchen was out of the fish so I had the chicken". You can trust the soup. You also know exactly what is missing.

### Real-world use case

When you follow a tutorial and your result differs, the first question is "what exactly did the author run?". A list like this one lets you tell a real difference from a typo.

### Technical deep dive — proven for real

**1. The engine.** Docker engine 29.10.2, with the containerd image store, on a Linux machine with no access to Docker Hub (the machine's network policy blocks it). Docker Compose was available but is not used until doc 04.

**2. What replaced what.**

| the real project | what was used here | why | effect on the results |
|---|---|---|---|
| `FROM python:3.13-slim` | `FROM pybase:2`, an image made from this machine's own Python 3.13 files (`docker import`), with `/bin` linked to `/usr/bin` and two system libraries added | Docker Hub could not be reached | sizes differ from the real image's; the behaviour of every instruction is the same |
| `pip install` downloading from the internet | packages **downloaded in advance** into `wheels/`, then `pip install --no-index --find-links /wheels` | no internet during the build | the install step takes a different time; it installs the same pinned versions |
| `pip` present in the image | pip run directly from its wheel file | the stand-in has no pip | none on the app; visible in line 9 of the offline Dockerfile |

`pybase:2` is `pybase:1` of doc 01 with two repairs found by real builds: `/bin` had to be a link to `/usr/bin` (otherwise the shell form of `RUN` failed, see [section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run)), and two libraries (`libgcc_s.so.1` and `libstdc++.so.6`) copied in from the host, which compiled packages such as `pydantic-core` and `greenlet` need. It is 124 MB by `docker images`.

**3. Real and shown as-is.** Every build and run output in parts 1 to 4, including the failures (the missing `/bin/sh`, the `PermissionError`, the container that exited with a missing `greenlet`), and every number (seconds, sizes, process numbers). Two small edits were made to the captured text: in the first build log of [section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it) the timing printed at the end of some lines was removed to keep the lines short, and in the cache outputs a small script condensed the build log to one line per step; the numbers in those lines are the ones the engine reported.

**4. Not run, and said so where it appears:**

- The real `Dockerfile` with `FROM python:3.13-slim` ([section 10](#10-the-dockerfile-for-the-fastapi-app-line-by-line)).
- Any size of `python:3.13-slim` or `python:3.13-alpine`, and any build on them ([section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)): the descriptions of what they are and the trade-offs are general knowledge.
- `ADD` with a web address, the `.dockerignore` form with `*` and `!` lines, and the `exec` pattern for a shell start command ([section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run), [section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build), [section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)).
- A vulnerability scan of the image (doc 05).
- The explanation of the "deleted file stays in the layer" marker ([section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image)): it follows from [doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of), and the layer was not opened here.

### Connecting back

The simple version said everything is real except what the doc says. The tables above list the three substitutions and the four categories of not-run, so that the soup and the dessert are clearly told apart.

---

## 12. Interview questions and practice questions

### Simple version

Ten questions an interviewer could ask about Dockerfiles, with short answers in plain words, then the eight practice questions in the practice file, each solved with real output.

### Real-life example

Like a driving test: first the questions about the rules (interview questions), then the actual driving (the practice file).

### Real-world use case

Questions on Dockerfiles come up in almost every devops, backend and cloud interview, usually as "walk me through how you would containerise this app" followed by "why did you write it that way?". The answers below are the "why".

### Technical deep dive — proven for real

**Interview questions, with short answers:**

1. **What is a Dockerfile, and what does `docker build` do with it?** A text file of instructions. `docker build` reads it top to bottom, runs each instruction on top of the previous result (one layer per instruction that changes files), and produces an image. The files it may copy are the **build context**. ([section 2](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it))
2. **What is the difference between `COPY` and `ADD`?** `COPY` copies files and folders. `ADD` also unpacks local tar archives and can fetch a URL. Prefer `COPY` unless you need those. ([section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run))
3. **What is the difference between `RUN`, `CMD` and `ENTRYPOINT`?** `RUN` executes **during the build** and its file changes become a layer. `CMD` and `ENTRYPOINT` are recorded and used **when a container starts**: `ENTRYPOINT` is the program, `CMD` its default arguments, and arguments after the image name replace `CMD` but not `ENTRYPOINT`. ([section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters))
4. **Shell form or exec form, and why?** Exec form (a list) starts your program as process 1, so it receives SIGTERM and `docker stop` is quick and clean. Shell form puts `/bin/sh` in front; the shell does not forward the signal, and `docker stop` waits 10 seconds and kills (exit code 137). ([section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters))
5. **What is the difference between `ENV` and `ARG`?** `ARG` exists only during the build and can be set with `--build-arg`; `ENV` is stored in the image and visible to the running program, and can be overridden with `-e`. Both are recorded in the image, so neither is a place for secrets. ([section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck))
6. **Does `EXPOSE` publish a port?** No: it only documents it. `-p` publishes on a chosen host port, `-P` publishes all exposed ports on random ones. ([section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck))
7. **Why copy `requirements.txt` before the code?** The build cache reuses a step if its inputs are the same and nothing above it changed. Packages change rarely and code often, so installing packages in an early layer means a code change reuses the install: 0.4 s against 7.8 s in the measurement. ([section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes))
8. **What is `.dockerignore`?** A list of paths not sent to the build. It makes builds faster and keeps files like `.env` out of `COPY . .`. ([section 7](02%20dockerfiles%20and%20images_3.md#7-the-dockerignore-file-what-stays-out-of-the-build))
9. **Why does deleting a file in a later `RUN` not shrink an image?** Layers only add; a later layer hides the file but the earlier layer still holds the bytes (253 MB with and without the deletion). Clean up in the same `RUN`, or use a multi-stage build. ([section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image))
10. **What is a multi-stage build and when do you use it?** Several `FROM` lines in one Dockerfile; `COPY --from=` carries only the finished product into a clean final stage. Use it whenever the build needs tools the running program does not (compilers, toolchains, package files). ([section 9](#9-multi-stage-builds-keeping-the-build-tools-out-of-the-final-image))

**The practice file.** `practice/02 dockerfiles and images.sh` has eight solved questions. Each is a few shell commands, followed by a `try_it_out` block with the command and the output printed when it was run for real here. It starts from the stand-in `pybase:2`; on your own machine, replace it with `python:3.13-slim`.

1. Build a six-line Dockerfile, read the build output step by step, and run the result.
2. Show the three results of `echo $HOME` in shell form, plain exec form, and exec form with a shell.
3. Prove that an `ARG` is invisible to the running program while an `ENV` is visible, and that `-e` overrides an `ENV`.
4. Show that `EXPOSE` alone leaves a port unreachable, and that `-P` makes it reachable.
5. Build three images and show the six combinations of `CMD` and `ENTRYPOINT`.
6. Measure the build cache: first build, rebuild, after a code change, and with the lines in the bad order.
7. Show what a `.dockerignore` keeps out of an image.
8. Build a multi-stage image and prove a file from the first stage is not in the final one.

### Connecting back

The simple version said the questions are the rules and the practice file is the driving. The ten answers each point back to the section with the measured proof, and the eight practice questions let you repeat the measurements on your own machine.
