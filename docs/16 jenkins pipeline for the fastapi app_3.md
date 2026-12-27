# 16 — A Jenkins pipeline for the FastAPI app, part 3 of 7: the image and the smoke test

Part 2 ([part 2](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md)) ended with the code checked: lint clean, 24 tests passed. This part turns it into the **image** that will be shipped ([section 6](#6-building-the-docker-image-and-tagging-it)) and then proves the image works by starting it and calling it ([section 7](#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)). Both stages ran for real: a real `docker build` and a real container. The stand-ins are the base image `pybase:2` (for `python:3.13-slim`) and the database image `pgbase:1` (for `postgres:16`).

**Common questions about this part, and where each one is answered:**

- Which file makes the image carry `init_db.py`, and who asked for it? → [section 6](#6-building-the-docker-image-and-tagging-it)
- Why are there two Dockerfiles, and what does `.dockerignore` keep out? → [section 6](#6-building-the-docker-image-and-tagging-it)
- What are the image labels for, and how do you read them back? → [section 6](#6-building-the-docker-image-and-tagging-it)
- What does the smoke test call, and what does it catch that the tests cannot? → [section 7](#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)
- Why is a `healthy` container not enough? → [section 7](#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)

---

## 6. Building the Docker image and tagging it

### Simple version

Once the checks pass, the pipeline builds the **image**: a sealed package containing the app and everything it needs to run, with a **name** made of the registry address and the tag (`artifactory.example.com/docker-virtual/accounts-api:46-7ee502b`). The package also carries three small **labels** that say which commit and build made it. One extra file, `init_db.py`, is copied in so a Kubernetes Job can create the database tables from inside the same image.

### Real-life example

A packing station: the product goes in a box, the box gets a shipping label (registry and tag) and a sticker inside with the batch number (the labels). Someone later asks "which batch is this?" and the answer is on the box, not in anyone's memory.

### Real-world use case

An incident: users report a bug on the dev cluster. The Pod's image is `accounts-api:46-7ee502b`. `docker image inspect` on that image prints the full commit id and the build number, so the team opens exactly that commit and that Jenkins build, without asking who deployed what.

### Technical deep dive — proven for real

**1. The Dockerfile that was built.** `Dockerfile.offline` is the two-stage Dockerfile of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) with the stand-in base image. This is the file as of the last commit:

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
19  # the schema script, the kubernetes Job of doc 13 runs it inside this image: python3 init_db.py
20  COPY init_db.py .
21  EXPOSE 8000
22  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
23    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
24  # exec form so uvicorn is process 1 and receives SIGTERM
25  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each line does:** line 1 is a comment that names the real line, `FROM python:3.13-slim AS builder`, because that base image cannot be pulled here. Line 2 starts the **builder** stage on the stand-in `pybase:2`. Lines 3 to 5 set the work folder and copy `requirements.txt` first, so this layer stays cached until the requirements change ([doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes)). Line 7 copies the folder of pre-downloaded wheels (replaces the download). Line 9 installs the packages into `/install`, with the pip that sits inside the wheels folder because the stand-in image has no pip. Line 12 starts the **final** stage from a clean base; lines 13 and 14 set two Python environment variables (print without buffering, no `.pyc` files). Line 15 sets the work folder `/code`. Line 16 copies only `/install` from the builder, so no build leftovers reach the final image. Line 18 copies the app code last, because it changes most often. **Lines 19 and 20 are new** (see point 2). Line 21 documents the port 8000. Lines 22 and 23 are the `HEALTHCHECK`: every 10 seconds Python opens `/docs` of the app, and three failures in a row make the container `unhealthy`. Line 25 starts `uvicorn` in exec form, so it is process 1 and gets the stop signal ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)).

The Dockerfile for a machine **with** internet differs in three places and was **not run here**, because `python:3.13-slim` cannot be pulled:

```
 1  # the Dockerfile for a machine with internet, the same plan as doc 02 section 10 (not run here: python:3.13-slim cannot be pulled)
 2  FROM python:3.13-slim AS builder
 3  WORKDIR /build
 4  COPY requirements.txt .
 5  RUN pip install --no-cache-dir --prefix=/install -r requirements.txt
 6
 7  FROM python:3.13-slim
 8  ENV PYTHONUNBUFFERED=1 \
 9      PYTHONDONTWRITEBYTECODE=1
10  WORKDIR /code
11  COPY --from=builder /install /usr/local
12  COPY app ./app
13  # the schema script, the kubernetes Job of doc 13 runs it inside this image: python3 init_db.py
14  COPY init_db.py .
15  EXPOSE 8000
16  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
17    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
18  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each part does:** it is the same plan: lines 2 to 5 are the builder (`pip install --no-cache-dir --prefix=/install`, so pip downloads from the package server and keeps no cache), lines 7 to 18 the final stage, with `/install` copied to `/usr/local`, where the real Python image looks for packages. The Jenkinsfile's parameter `DOCKERFILE` chooses between the two (default `Dockerfile`; the runs here set `Dockerfile.offline`).

**2. The extra line for doc 13: `init_db.py` in the image.** [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) runs the Kubernetes Job `accounts-db-init` with the command `python3 init_db.py --wait 60` inside the Accounts API image, to create the tables ([doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) wrote that script; the app has no migrations of its own). That only works if the image contains the script. The first builds (41 to 45, image `accounts-api:44-1dcebe6`) did not have it, which is the same state as the older `accounts-api:1.0` of doc 02. The commit `7ee502b` added **one `COPY` line** (lines 19 and 20 above; the first is the comment) to both Dockerfiles, and one `docker exec` line to the smoke test ([section 7](#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)) that runs the script once. The proof, from build 46:

```
$ docker run --rm --entrypoint ls artifactory.example.com/docker-virtual/accounts-api:46-7ee502b -l /code
total 8
drwxr-xr-x 7 root root 4096 Dec 27 17:44 app
-rw-r--r-- 1 root root 2220 Dec 27 17:43 init_db.py

$ docker run --rm --entrypoint ls accounts-api:1.0 -l /code   (the older image of doc 02, built before init_db.py existed)
total 4
drwxr-xr-x 6 root root 4096 Dec 27 11:33 app

$ docker image inspect artifactory.example.com/docker-virtual/accounts-api:46-7ee502b --format "{{json .Config.Labels}}"
{"ci.build-number":"46","org.opencontainers.image.revision":"7ee502b6a30c5c5e96caacfc3b0bae848a193c2e","org.opencontainers.image.version":"46-7ee502b"}
```

**How to read this output:** the first listing is `/code` in the new image: the `app` folder and `init_db.py` (2220 bytes). The second listing, for `accounts-api:1.0`, shows only `app`: that image was built before the file existed. The third command prints the three labels of the new image; point 4 explains them. The request came from doc 13 and is answered here ([section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) lists it with the other names for docs 17 to 19).

**3. The `.dockerignore`.** The build context is the whole repository folder; the file decides what is **not** sent to the Docker engine:

```
 1  .git
 2  .venv
 3  .env
 4  *.log
 5  __pycache__/
 6  *.pyc
 7  tests/
 8  reports/
 9  ci/
10  tools/
11  Jenkinsfile
12  Dockerfile*
13  .dockerignore
14  .ruff_cache
15  .pytest_cache
```

**What each line does:** lines 1 to 4 keep the git history, the virtual environment built by `Install`, an `.env` file (which could hold secrets) and log files out. Lines 5 and 6 keep Python caches out. Line 7 keeps `tests/` out of the image (tests are not shipped), line 8 the test reports, lines 9 and 10 the pipeline's own folders `ci/` and `tools/`, line 11 the Jenkinsfile, lines 12 and 13 the Dockerfiles themselves and `.dockerignore`, and lines 14 and 15 the ruff and pytest caches. Without `.venv` and `.git` in this list the context would be hundreds of megabytes and every build would start by copying them. The build log says `transferring context: 93.33kB` for build 44 (the wheels folder is the bulk of that).

**4. The `Build image` stage and its log.** The stage has two commands: a `docker build` with three labels, and a `docker image inspect` that prints the id and size.

```
docker build -f "$DOCKERFILE" -t "$IMAGE:$IMAGE_TAG" \
    --label org.opencontainers.image.revision="$GIT_COMMIT" \
    --label org.opencontainers.image.version="$IMAGE_TAG" \
    --label ci.build-number="$BUILD_NUMBER" \
    .
docker image inspect "$IMAGE:$IMAGE_TAG" --format 'built {{.Id}} {{.Size}} bytes'
```

**What each line does:** line 1 builds with the chosen Dockerfile (`-f`) and names the image (`-t`) as registry path plus tag; the trailing backslashes join the lines (Groovy does it first, [section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)). Lines 2 and 3 are two **standard labels** from the OCI image specification (the commit and the version) and line 4 is a label of our own. Line 5, the single dot, is the build context. Line 6 prints the image id and size, so the log proves what was made. This is the log of build 46 (internal bookkeeping lines of BuildKit, such as `#3 DONE 0.0s`, were cut to keep the file short):

```
[Pipeline] { (Build image)
+ docker build -f Dockerfile.offline -t artifactory.example.com/docker-virtual/accounts-api:46-7ee502b --label org.opencontainers.image.revision=7ee502b6a30c5c5e96caacfc3b0bae848a193c2e --label org.opencontainers.image.version=46-7ee502b --label ci.build-number=46 .
#0 building with "default" instance using docker driver
#1 [internal] load build definition from Dockerfile.offline
#2 [internal] load metadata for docker.io/library/pybase:2
#3 [internal] load .dockerignore
#4 [builder 1/5] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e
#5 [internal] load build context
#6 [stage-1 2/5] WORKDIR /code
#6 CACHED
#7 [builder 3/5] COPY requirements.txt .
#7 CACHED
#8 [builder 2/5] WORKDIR /build
#8 CACHED
#9 [builder 4/5] COPY wheels /wheels
#9 CACHED
#10 [builder 5/5] RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt
#10 CACHED
#11 [stage-1 3/5] COPY --from=builder /install /usr/local/lib/python3.13/site-packages
#11 CACHED
#12 [stage-1 4/5] COPY app ./app
#13 [stage-1 5/5] COPY init_db.py .
#14 exporting to image
#14 naming to artifactory.example.com/docker-virtual/accounts-api:46-7ee502b done
+ docker image inspect artifactory.example.com/docker-virtual/accounts-api:46-7ee502b --format built {{.Id}} {{.Size}} bytes
built sha256:9a8c0656666c658ca93cc38e66f25d4c4838005cbeba0c68e3bde43234104c34 215155657 bytes
[Pipeline] } (Build image) ok in 0.7s
```

**How to read this output:** the long `+ docker build` line is the joined command. `#4` to `#11` are the steps of the Dockerfile; the ones marked `CACHED` were reused from earlier builds (the packages, the base layers), which is why the whole stage took 0.8 seconds. `#12 COPY app ./app` and `#13 COPY init_db.py .` have **no** `CACHED` mark: the code changed, so those layers were rebuilt. `#14` names the image. The last line is the `docker image inspect` output: the image id and 215155657 bytes, about 215 MB. The stage of build 44 looked the same without the `#13` line and took 1.2 s.

**5. The labels, read back on the image of build 44.** The labels are inside the image, so they travel with it to the registry and to the cluster:

```
$ docker image inspect artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6 --format "{{json .Config.Labels}}"
{
    "ci.build-number": "44",
    "org.opencontainers.image.revision": "1dcebe61f3180da9036803c351d8bbbe6c60fc77",
    "org.opencontainers.image.version": "44-1dcebe6"
}

$ docker images --filter "reference=artifactory.example.com/*/*"
REPOSITORY                                            TAG          IMAGE ID       SIZE
artifactory.example.com/docker-virtual/accounts-api   44-1dcebe6   ebc2630883a3   215MB

$ docker images --filter "reference=accounts-api:*"   (the other images of the same app on this machine, not mine)
REPOSITORY     TAG       IMAGE ID       SIZE
accounts-api   1.0       3c820864134f   215MB
accounts-api   test      ea9cd526e43c   253MB
```

**How to read this output:** the first command prints the three labels of build 44: the 40-character commit id `1dcebe61...`, the tag `44-1dcebe6` and the build number `44`. The second lists images whose name starts with `artifactory.example.com/`: only the one that this build made, 215 MB. It exists **only locally**: it carries a registry name but was never pushed ([section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)). The third lists the two older images of the same app on this machine, which belong to other docs and were not touched.

**6. Why the tag is part of the name and why `post cleanup` removes the image.** A local image called `artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6` is just a name; Docker does not contact `artifactory.example.com` until `docker push` or `docker pull`. At the end of the build the `post cleanup` block runs `docker image rm "$IMAGE:$IMAGE_TAG" || true`, so the agent's disk does not fill with one image per build. The image is safe in the registry by then (on a real run), and the `|| true` means a missing image does not turn a good build red.

**7. A mistake that the log makes obvious.** With `IMAGE_TAG` empty the name becomes `accounts-api:` and Docker refuses it. The doc 14 mini runner printed it for real when the tag was not available (a stand-in run, labelled):

```
12:20:36  [Pipeline] { (Build image)
12:20:36  [Pipeline] sh
12:20:36  + docker build -f Dockerfile.offline -t artifactory.example.com/docker-virtual/accounts-api: --label org.opencontainers.image.revision= --label org.opencontainers.image.version= --label ci.build-number=1 .
12:20:37  ERROR: failed to build: invalid tag "artifactory.example.com/docker-virtual/accounts-api:": invalid reference format
12:20:37  ERROR: script returned exit code 1
StepFailure: script returned exit code 1
12:20:37  [Pipeline] }
12:20:37  [Pipeline] // stage
StepFailure: script returned exit code 1
12:20:37  [Pipeline] stage
12:20:37  [Pipeline] { (Smoke test)
12:20:37  Stage "Smoke test" skipped due to earlier failure(s)
12:20:37  [Pipeline] }
```

**How to read this output:** the `docker build` line ends the name with `:` and the labels have empty values. `invalid reference format` is Docker's message for a name that is not valid, and `script returned exit code 1` is Jenkins' wording that the `sh` step failed. The stages after it are marked skipped. This is why `ci/make_tag.sh` stops with an error when `BUILD_NUMBER` is missing ([section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install)): a loud failure at the start is better than a strange one in the middle.

### Connecting back

The simple version said the image is a sealed package with a name, labels and one extra file. The Dockerfile lines show how the package is made in two stages and why the code is copied last; the `COPY init_db.py` lines are the extra file that doc 13's Job needs, proved by listing `/code` in the new image and in the old one; and the labels in `docker image inspect` are the sticker with the batch number: commit `1dcebe61...` and build 44 can be read from the image itself.

---

## 7. The smoke test: start the image, wait for healthy, call it

### Simple version

A **smoke test** starts the finished package and checks that it really works, with a few calls like a user would make. The name comes from electronics: switch the device on and see whether smoke comes out. The tests of the previous stage ran the app **inside the test program**; the smoke test runs the **image that will be shipped**, in a real container, and talks to it over the network.

### Real-life example

The factory has tested every part of a kettle on a bench. The smoke test is filling the finished, boxed kettle with water, plugging it in and seeing that it boils. It catches a missing cable that no bench test of the parts could catch.

### Real-world use case

A Dockerfile change forgets to copy a folder that the app imports at start-up. The unit tests pass (they use the source folder), the build passes, and only a container made from the image crashes. The smoke test fails the build before the broken image is pushed.

### Technical deep dive — proven for real

**1. The script.** The stage is one line, `ci/smoke_test.sh`, and the logic is in the script so it can also be run by hand:

```
 1  #!/usr/bin/env bash
 2  # starts the image that was just built, waits for healthy, calls the api, always removes the container
 3  set -euo pipefail
 4  ref="${IMAGE}:${IMAGE_TAG}"
 5  ip() { docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$1"; }
 6  trap 'docker rm -f "$SMOKE_NAME" >/dev/null 2>&1 || true' EXIT
 7
 8  pg_ip="$(ip "$PG_NAME")"
 9  docker run -d --name "$SMOKE_NAME" \
10    -e DATABASE_URL="postgresql+asyncpg://postgres:${PG_PASSWORD}@${pg_ip}:5432/fastapi_demo_test" \
11    "$ref" >/dev/null
12
13  for i in $(seq 1 60); do
14    status="$(docker inspect -f '{{.State.Health.Status}}' "$SMOKE_NAME")"
15    echo "attempt $i: health is $status"
16    [ "$status" = "healthy" ] && break
17    [ "$status" = "unhealthy" ] && { docker logs --tail 30 "$SMOKE_NAME"; exit 1; }
18    sleep 2
19  done
20  [ "$status" = "healthy" ] || { echo "never became healthy" >&2; exit 1; }
21
22  # the image must carry init_db.py (the schema script of doc 04, run by the Job of doc 13): run it once, it is safe to repeat
23  docker exec "$SMOKE_NAME" python3 init_db.py
24
25  base="http://$(ip "$SMOKE_NAME"):8000"
26  user="smoke-${BUILD_NUMBER}"
27  curl -fsS -o /dev/null -w "GET /docs -> %{http_code}\n" "$base/docs"
28  curl -fsS -o /dev/null -w "POST /register -> %{http_code}\n" -H "Content-Type: application/json" \
29    -d "{\"username\":\"$user\",\"password\":\"smoke-password-1\"}" "$base/register"
30  token="$(curl -fsS -d "username=$user&password=smoke-password-1" "$base/token" | python3 -c 'import json,sys; print(json.load(sys.stdin)["access_token"])')"
31  echo "POST /token -> got a token of ${#token} characters"
32  curl -fsS -o /dev/null -w "GET /accounts (with the token) -> %{http_code}\n" -H "Authorization: Bearer $token" "$base/accounts"
33  echo "smoke test passed for $ref"
```

**What each line does:** line 1 is the shebang and line 2 the purpose. Line 3 stops at the first error. Line 4 builds the full image name from the two variables the Jenkinsfile exports. Line 5 defines a small function `ip` that prints the IP address of a container. Line 6 sets a **trap**: whatever happens, when the script exits, the smoke container is removed (the `>/dev/null 2>&1 || true` keeps the clean-up quiet and harmless). Line 8 finds the database container's address; lines 9 to 11 start the image in the background with `DATABASE_URL` pointing at that database. Lines 13 to 19 are a loop of at most 60 tries that ask Docker for the container's health state every 2 seconds, print it, stop on `healthy`, fail at once with the container log on `unhealthy`. Line 20 fails when the loop ended without `healthy`. Line 23 runs `init_db.py` **inside** the container: it proves the schema script is in the image and can reach the database; it is safe to repeat. Lines 25 and 26 prepare the address and a user name made from the build number. Lines 27 to 33 are the real calls: open `/docs` (the page FastAPI makes), register a user (`POST /register`), log in (`POST /token`) and keep the token, then call `GET /accounts` with the token. `curl -fsS` makes curl fail on an HTTP error (`-f`), stay quiet but show errors (`-sS`), and `-w` prints the status code. Line 33 prints the success line.

**2. The run.**

```
[Pipeline] { (Smoke test)
+ ci/smoke_test.sh
attempt 1: health is starting
attempt 2: health is starting
attempt 3: health is starting
attempt 4: health is healthy
GET /docs -> 200
POST /register -> 201
POST /token -> got a token of 128 characters
GET /accounts (with the token) -> 200
smoke test passed for artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
[Pipeline] } (Smoke test) ok in 8.5s
```

**How to read this output:** `ci/smoke_test.sh` is the command. The four `attempt` lines are the health loop: the container was `starting` three times (the `HEALTHCHECK` has a 5 second start period and a 10 second interval) and became `healthy` on the fourth look, about 8 seconds after the start. Then four calls, each with its status code: `/docs` answered 200; `POST /register` answered 201 (created); `POST /token` returned a token of 128 characters (the number, not the token, is printed on purpose: a token in a log is a leak); `GET /accounts` with the token answered 200. The last line names the exact image that passed. (This is the run of build 44, before the `init_db.py` line existed; build 46 printed the same lines plus `init_db: tables ready after 1 attempt(s): accounts, users` between the health loop and the calls.)

**3. Why "healthy" is not enough: a failure only the smoke test catches.** The `HEALTHCHECK` only opens `/docs`, which does not touch the database. To show what that means, the smoke test was run with a **wrong database password** (a made-up wrong value), on purpose. This is the script of build 44, run for real:

```
$ PG_PASSWORD=wrong-test-value ci/smoke_test.sh   (the app is given a wrong database password on purpose)
attempt 1: health is starting
attempt 2: health is starting
attempt 3: health is starting
attempt 4: health is healthy
GET /docs -> 200
curl: (22) The requested URL returned error: 500
POST /register -> 500
exit code 22
```

**How to read this output:** the container reached `healthy` and `/docs` returned 200, so Docker and a health check on `/docs` alone would call it fine. The first call that needs the database, `POST /register`, returned **500**; `curl -f` turns that into exit code 22 and the script stops. The same mistake with the script of build 46 (the `init_db.py` line was added since) stops one step earlier:

```
$ PG_PASSWORD=wrong-test-value ci/smoke_test.sh   (the app is given a wrong database password on purpose; script of build 46)
attempt 1: health is starting
attempt 2: health is starting
attempt 3: health is starting
attempt 4: health is healthy
Traceback (most recent call last):
[... about 150 lines of the Python traceback cut: asyncpg, SQLAlchemy and init_db.py frames ...]
sqlalchemy.exc.OperationalError: (sqlalchemy.dialects.postgresql.asyncpg.OperationalError) password authentication failed for user "postgres"
(Background on this error at: https://sqlalche.me/e/21/e3q8)
exit code 1
```

**How to read this output:** after `healthy`, `init_db.py` tries to connect and fails with `password authentication failed for user "postgres"`; the Python traceback is long (about 150 lines, cut) and its last line is the cause. The script ended with exit code 1 and printed none of the HTTP calls. Both versions fail the stage, which is the point; the newer one fails with a clearer reason. This is also the reason to keep a readiness probe in Kubernetes that checks the database ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)): "the process answers" and "the app works" are two different statements.

**4. What the smoke test must not do.** It must not depend on data that other builds leave behind (the user name carries the build number, and the database is thrown away with the build), it must not use real credentials (the password `smoke-password-1` is made up and the database is a throwaway), and it must not take long: 8.5 seconds in build 44, 8.0 in build 46. Longer checks (load, security scans) belong in other stages or other pipelines ([doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)).

**5. The database container is shared with the Test stage.** The smoke test uses the **same** PostgreSQL container that `Test` started (`PG_NAME`). That is why the tables already exist for `POST /register` in build 44 (the test session creates them, [section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)), and why `init_db.py` is run as a check in build 46. It also means the stages are not independent: `Smoke test` fails if the container was removed before it. The container is removed only in `post cleanup` at the very end ([section 10](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)).

**6. Where it fits in the timing.** The six stages that ran for real took 59 seconds in build 44, and 36 seconds in build 46:

![Where the time went in build 44](../diagrams/doc16_stage_times.png)

**How to read this diagram:** each row is a stage, each bar its duration in build 44. The `Test` bar (amber, 40.2 s) is by far the longest; `Install` (8.4 s) and `Smoke test` (8.5 s) are in blue; the fast stages (`Checkout` 0.3 s, `Lint` 0.0 s and `Build image` 1.2 s) are the short green ones. The note under the bars repeats the warning of [section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container): other jobs were running on the machine, so the numbers move from run to run. The order of the bars is the order of the stages, which is why a failure in `Lint` costs 5 seconds and a failure in `Smoke test` costs a minute.

### Connecting back

The simple version said a smoke test switches the finished device on and checks it. The script does that with the real image in a real container: it waits for `healthy`, runs the schema script, registers a user, logs in and calls a protected page. The failing run is the missing cable: `healthy` and `/docs` were fine, and only the call that needs the database showed the problem, which no test of the parts could have.
