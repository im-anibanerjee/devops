# 04 — Docker Compose: the FastAPI app with PostgreSQL, part 1 of 6: why Compose exists, and what a compose.yaml is made of

This is doc 04 of the devops series. [Doc 01](01%20docker%20fundamentals_1.md) explained what a container is, [doc 02](02%20dockerfiles%20and%20images_1.md) showed how to build an image such as the Accounts API image `accounts-api:1.0`, and [doc 03](03%20docker%20networking%20and%20volumes_1.md) explained how containers reach each other (networks) and keep data (volumes). Every one of those docs started containers with long `docker run` commands. This doc replaces the long commands with **one file**, `compose.yaml`, that describes the Accounts API, its PostgreSQL database, the network between them and the volume that holds the data, and starts the whole thing with one command. It then adds what a real stack needs: a database that is **ready** before the app uses it, settings and secrets that stay out of the file, a development setup and a production setup from the same base, and the pytest suite running in a container.

Everything in this doc was run for real on the Docker engine and Docker Compose version 5.8.1 of this workspace, and each output is pasted as it was printed, except where a line says otherwise. Docker Hub cannot be reached from this machine, so two **stand-ins** are used again: `pgbase:1` stands in for the official `postgres:16` image (it is PostgreSQL 16.16 built from files on this machine; [doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name) runs it), and `pybase:2` stands in for `python:3.13-slim` in the one Dockerfile that was built here. Wherever a real file would use the real image, the file says so in a comment and this doc says so in the text. The Accounts API image `accounts-api:1.0` is the real one built in [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line). All values (passwords, keys) are made up.

This is part 1 of 6. It covers what doc 04 adds and the folder after it ([section 1](#1-what-doc-04-adds-and-where-it-lives-the-folder-after-doc-04)), why Compose exists ([section 2](#2-why-compose-one-file-instead-of-a-page-of-docker-run-commands)), and the parts of a `compose.yaml` ([section 3](#3-the-anatomy-of-a-composeyaml)). Part 2 reads the Accounts stack line by line ([section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)). Part 3 shows the first-start problem for real and its fix, and explains environment variables. Part 4 covers secrets, profiles and running the tests in a container. Part 5 covers development and production override files and the commands one at a time. Part 6 says how the output was captured and holds the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 04 add, and what does the devops folder look like now? → [section 1](#1-what-doc-04-adds-and-where-it-lives-the-folder-after-doc-04)
- Why use Compose at all, when `docker run` works? → [section 2](#2-why-compose-one-file-instead-of-a-page-of-docker-run-commands)
- What are the top-level parts of a `compose.yaml`, and what do `services`, `networks`, `volumes`, `ports`, `restart`, `build` and `image` mean? → [section 3](#3-the-anatomy-of-a-composeyaml)
- How does the Accounts API reach PostgreSQL by name, and what are the stack's network and volume called? → [section 3](#3-the-anatomy-of-a-composeyaml) and [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)
- What does the full Accounts stack look like, line by line? → [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)
- Why did the app start before the database was ready, and what does `depends_on` really do? → [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)
- Who creates the tables, since the app does not? → [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) and [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)
- What are `environment`, `env_file` and `.env`, and which value wins? → [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)
- Is an environment variable a safe place for a password? What does `docker inspect` show? → [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets)
- What is a profile? → [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked)
- How do I keep development and production settings apart? → [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)
- How do I run the tests in a container without damaging my data? → [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)
- What do `up`, `down`, `down -v`, `ps`, `logs`, `exec`, `run`, `stop`, `build` and `config` do? Does my data survive `down`? → [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)
- What ran for real, and what was a stand-in? → [section 13](04%20docker%20compose_6.md#13-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask, and what are the practice questions? → [section 14](04%20docker%20compose_6.md#14-interview-questions-and-practice-questions)

---

## 1. What doc 04 adds, and where it lives: the folder after doc 04

### Simple version

Doc 04 adds **six doc files** (this one is split in six parts), **seven diagrams**, **one practice file** with eight solved questions, and a new folder, `docker/compose/accounts/`, with everything needed to start the Accounts API and its database with one command: the main `compose.yaml`, two settings files for development and production, an example settings file, the small script that creates the database tables, and a Dockerfile that can also run the tests.

### Real-life example

A restaurant that used to hand every waiter a long handwritten list ("put the tablecloth, then the cutlery, then call the kitchen") now has a single laminated card on the wall: "opening routine". Anyone can follow it, and it is the same every day. The compose file is the laminated card. The long `docker run` commands from docs 01 to 03 were the handwritten lists.

### Real-world use case

Most small teams run their development setup and their test pipeline with a compose file in the code repository: a new colleague clones the repository, copies `.env.example` to `.env`, runs `docker compose up`, and has the app, the database and the tools running in a minute. The same file is the starting point of a small production setup on one server. Doc 16 ([doc 16 section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)) runs the same tests inside the pipeline, and doc 13 ([doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)) shows the Kubernetes version of this stack.

### Technical deep dive — proven for real

**1. The folder after doc 04.** New files are marked NEW. The folders `docker/networking/` (doc 03) and `docker/hardened/` (doc 05) belong to the other docs written at the same time.

```
devops/
  docs/
    04 docker compose_1..6.md              NEW  six parts
  diagrams/
    doc04_compose_overview.png             NEW
    doc04_first_start.png                  NEW
    doc04_depends_chain.png                NEW
    doc04_env_precedence.png               NEW
    doc04_override_merge.png               NEW
    doc04_test_flow.png                    NEW
    doc04_down_vs_downv.png                NEW
  practice/
    04 docker compose.sh                   NEW  eight solved questions
  docker/
    accounts-api/                          (unchanged, doc 02)
    compose/
      accounts/
        compose.yaml                       NEW  the stack: db, init, api (+ profile services)
        compose.override.yaml              NEW  development settings, read automatically
        compose.prod.yaml                  NEW  production settings, added with -f
        compose.secrets.yaml               NEW  the same stack with the password as a compose secret
        compose.naive.yaml                 NEW  the BROKEN first-start version, kept to show the problem
        .env.example                       NEW  every setting with a made-up value
        .gitignore  .dockerignore          NEW
        init_db.py                         NEW  creates the two tables (a copy of the shared script)
        Dockerfile                         NEW  real, python:3.13-slim, stages builder, runtime, test (not run here)
        Dockerfile.offline                 NEW  the one that was built here (stand-in base, wheels)
        test-requirements.txt              NEW  pytest, pinned
        secrets/db_password.txt.example    NEW  made-up secret file
        examples/env-demo/                 NEW  a tiny stack that prints which setting wins
        examples/merge-demo/               NEW  how two compose files merge
        examples/first-start/              NEW  the two small scripts used in the first-start experiments
```

**2. What is not in the folder.** The application code (the `app/` folder), its `requirements.txt` and the tests are not copied into the devops repository: the compose file points at them with variables (`APP_CTX`, `TESTS_CTX` in `.env`). The `.env` file itself is not in the repository either, because it holds the real settings of one machine; `.env.example` is its template. This is the standard split and [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) shows why.

**3. The init script is shared.** The same `init_db.py` is also kept in `shared/accounts-ctx/` of the workspace because docs 13 and 16 need it too. It is explained in [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) and [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem).

### Connecting back

The simple version said doc 04 adds docs, diagrams, a practice file and a folder that starts the app and its database with one command. The tree shows each one, and says which files are real, which are only for demonstration (`compose.naive.yaml`, `examples/`), and which one was not run here (`Dockerfile`).

---

## 2. Why Compose: one file instead of a page of docker run commands

### Simple version

Starting the Accounts API with its database by hand takes **six commands**, in the right order, with long lists of options that must match exactly (the same network name, the same password in two places). One typo and nothing works, and the next person has to guess the options. Docker Compose lets you **write all of it down once, in a file**, and then say "start everything" or "stop everything" with one short command each.

### Real-life example

Cooking a meal from memory against cooking from a recipe card. From memory you forget that the oven must be hot before the dish goes in. The recipe card lists the ingredients, the quantities, the order and the timing, so anyone gets the same dinner, and when you change the recipe you change the card, not everybody's memory.

### Real-world use case

An interviewer asks "how do you run the app locally with its database?" The answer is not a list of `docker run` flags; it is "one compose file in the repository, `docker compose up`". The file is also reviewed in a pull request like code, so a change of the database version or of a port is visible in the history.

### Technical deep dive — proven for real

**1. The long way, run for real.** This is the Accounts API with PostgreSQL started with plain `docker run` commands, with the names of this doc (`d04-m-` stands for "manual"). The password, the database name and the port are made up:

```
$ docker network create d04-m-net
66cae36d10022b961bd18069d494795cee46679702202858635c18f87dc206f4
$ docker volume create d04-m-data
d04-m-data
$ docker run -d --name d04-m-db --network d04-m-net -v d04-m-data:/var/lib/postgresql/data -e POSTGRES_USER=accounts -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_DB=accounts pgbase:1
75023493ea415fb1354673181936a2b49115dd208404d87f07d3c39a7facf5ba
$ until docker exec d04-m-db /usr/lib/postgresql/16/bin/pg_isready -U accounts -d accounts; do sleep 1; done
/var/run/postgresql:5432 - no response
/var/run/postgresql:5432 - accepting connections
$ docker run --rm --network d04-m-net -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d04-m-db:5432/accounts -v "$PWD/init_db.py:/code/init_db.py:ro" accounts-api:1.0 python3 init_db.py
init_db: tables ready after 1 attempt(s): accounts, users
$ docker run -d --name d04-m-api --network d04-m-net -p 127.0.0.1:20409:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d04-m-db:5432/accounts -e SECRET_KEY=another-test-value-not-real -e VALID_API_KEY=made-up-api-key accounts-api:1.0
d8e50f847afc48fdae04f49b9445d1135c0f684b41093693bd91a2824cab96f4
$ curl -s -X POST http://127.0.0.1:20409/register -H 'content-type: application/json' -d '{"username":"ani","password":"testpw-not-real"}'
{"id":1,"username":"ani"}
$ docker ps --filter name=^d04-m- --format 'table {{.Names}}\t{{.Status}}'
NAMES       STATUS
d04-m-api   Up 4 seconds (health: starting)
d04-m-db    Up 7 seconds
```

**How to read this output, line by line:**

- `docker network create d04-m-net` and `docker volume create d04-m-data`: the private network and the named volume, created first because the containers use them ([doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) and [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)). Each prints its id or name.
- `docker run -d --name d04-m-db ...`: starts the database. `--network` joins the private network, `-v d04-m-data:/var/lib/postgresql/data` keeps the data in the volume, the three `-e` settings are the ones `pgbase:1` (and the real `postgres:16`) read. It prints the container id.
- `until docker exec ... pg_isready ...; do sleep 1; done`: the manual **wait**. `pg_isready` is PostgreSQL's own tool that asks "are you accepting connections?". The first answer is `no response` (the server is still preparing its files), the next is `accepting connections`. Without this loop, the next command would race the database. This loop is something a person has to remember to write, and [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) shows what happens without it.
- The next `docker run --rm ... python3 init_db.py`: a throwaway container of the API image runs the script that creates the tables. It prints `init_db: tables ready after 1 attempt(s): accounts, users`. The `-v "$PWD/init_db.py:/code/init_db.py:ro"` part puts the script inside the container because it is not in the image.
- `docker run -d --name d04-m-api ... -p 127.0.0.1:20409:8000 ...`: the API itself, with the database address (`@d04-m-db:5432` is the container name, found by the network's name lookup), and the made-up secret key and API key.
- The `curl` call registers a user and gets `{"id":1,"username":"ani"}` back, so the whole chain works. The last command shows two containers: the API `Up 4 seconds (health: starting)` (its own health check has not finished yet) and the database `Up 7 seconds`.

**2. What goes wrong with the long way.** Four things, all visible above. (a) The commands must run in order and the wait loop must be written by hand. (b) The same facts appear several times: the network name three times, the password twice, the database host once in a URL. (c) Nothing records the setup except a note somewhere; the next person guesses. (d) Cleaning up takes five more commands, and the network, the volume and each container each need their own (the cleanup of this run was `docker rm -f`, `docker network rm`, `docker volume rm`).

**3. The same stack in one file.** Compose turns each part into a line of a file. The mapping is the reason this doc exists:

| what you did by hand | where it lives in `compose.yaml` |
|---|---|
| `docker network create d04-m-net` | `networks:` at the bottom (one line, `backend:`); every service lists it |
| `docker volume create d04-m-data` | `volumes:` at the bottom (one line, `dbdata:`) |
| `docker run -d ... pgbase:1` | the `db:` service: `image`, `environment`, `volumes` |
| the `until ... pg_isready` loop | `healthcheck:` on `db`, plus `depends_on: condition: service_healthy` on the others |
| `docker run --rm ... init_db.py` | the `init:` service, a job that runs once and exits |
| `docker run -d ... -p ... accounts-api:1.0` | the `api:` service: `image`, `environment`, `ports` |
| `docker rm -f`, `network rm`, `volume rm` | `docker compose down` (and `down -v` for the volume) |

[section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) shows the file and reads it line by line.

**4. What Compose is, and is not.** Compose is a tool that reads the file and calls the **same Docker engine** you already use, with the same commands underneath. It does not add a new runtime. It is meant for **one machine**: development, tests, small setups. Running many copies across many machines, replacing failed machines and rolling out updates is the job of Kubernetes ([doc 08](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do)); [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) shows this same stack as Kubernetes objects.

### Connecting back

The simple version said the long way takes six commands that must match. The run shows them (a network, a volume, the database, a wait loop, the schema job, the API), the repeated names, and the order that a person has to remember. The table shows each command becoming a line of the file.

---

## 3. The anatomy of a compose.yaml

### Simple version

A `compose.yaml` is a text file with a few headings. Under `services` you list the programs to run (here `db`, `init` and `api`), and under each one you write its settings: which image, which environment variables, which ports, which health check. Two more headings, `networks` and `volumes`, name the private network and the storage the services use. Compose reads the file, creates whatever is missing, and starts the services in a sensible order.

### Real-life example

A floor plan for a small office. The `services` are the desks and what each person has on it. The `networks` are the phone lines that connect the desks. The `volumes` are the filing cabinets that stay in the office when a person goes home. The plan does not say how to do the work; it says what the office contains.

### Real-world use case

When a developer changes a port, adds a service (a cache, a mail catcher) or changes the database version, the change is a few lines in this file. Reviewing a change to the file is how a team reviews a change to the environment.

### Technical deep dive — proven for real

**1. The file is YAML.** YAML is a text format built from three shapes: a **map** (`name: value`, written as lines with the same indent), a **list** (lines starting with `- `), and plain **values**. Indent with spaces, never tabs, and use the same indent for the same level. Two examples from the real file of [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line): `image: accounts-api:1.0` is one entry in a map; `ports:` followed by one line `- "127.0.0.1:20400:8000"` is a list. A `#` starts a comment.

**2. The top-level keys.** Compose reads these:

| key | what it holds | in the Accounts file |
|---|---|---|
| `name` | the project name; every resource gets it as a prefix | `name: accounts` |
| `services` | the containers to run, one entry per service | `db`, `init`, `api`, and the profile services |
| `networks` | private networks | `backend` |
| `volumes` | named volumes | `dbdata` |
| `secrets` | files mounted as secrets ([section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets)) | only in `compose.secrets.yaml` |
| `configs` | like secrets, for non-secret files | not used here (see below) |

**3. The keys inside a service, and what each one does.** The ones used in this doc are in bold; the rest are listed because an interviewer may ask.

| key | meaning | where in this doc |
|---|---|---|
| **`image`** | the image to run, `name:tag` | [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| **`build`** | how to build an image from a Dockerfile instead (`context`, `dockerfile`, `target`) | the `test` service, [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) |
| **`pull_policy`** | `never` means do not try to pull from a registry (this machine cannot reach one) | every service |
| **`command`** / `entrypoint` | replace the image's `CMD` / `ENTRYPOINT` ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)) | `init`, `psql`, `testdb` |
| **`environment`** | variables set inside the container | [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) |
| `env_file` | variables read from files | [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) |
| **`ports`** | publish a container port on the host: `HOST:CONTAINER` ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)) | `api` |
| **`volumes`** | mount a named volume or a host path | `db`, `init` |
| **`networks`** | which networks the service joins | all services |
| **`healthcheck`** | the test command that decides "healthy" ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)) | `db`, [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| **`depends_on`** | start order, with an optional condition | [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| **`restart`** | what to do when the container stops: `no`, `on-failure`, `always`, `unless-stopped` | `api`, [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) |
| **`profiles`** | the service starts only when its profile is asked for | [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked) |
| `deploy.resources` | memory and CPU limits | [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) |
| `logging` | the log driver and its size limits | [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) |
| `secrets`, `configs` | give this service a secret or a config file | [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) |

**`configs`** are the cousin of secrets for files that are not secret (a settings file, an nginx configuration): Compose mounts the file read-only into the container, at `/` followed by the name by default. The Accounts stack has no such file, so `configs` was not run here; the Kubernetes equivalent is the ConfigMap ([doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)).

**4. A small file, line by line.** Before the real stack, this is the smallest useful file: the database alone, with a volume. It was not saved in the folder; it only shows the shape.

```
1  services:
2    db:
3      image: pgbase:1
4      environment:
5        POSTGRES_PASSWORD: testpw-not-real
6      volumes:
7        - dbdata:/var/lib/postgresql/data
8  volumes:
9    dbdata:
```

**What each line does:**

- Line 1, `services:`: the list of containers starts here.
- Line 2, `db:`: one service, named `db`. This name matters: it becomes the **host name** other containers use to reach it ([section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)).
- Line 3, `image: pgbase:1`: run this image. A real file writes `postgres:16`.
- Lines 4 and 5, `environment:` and the password: one variable, `POSTGRES_PASSWORD`, set inside the container (the image requires it).
- Lines 6 and 7, `volumes:` with a list entry: mount the named volume `dbdata` at the folder where PostgreSQL keeps its data.
- Lines 8 and 9, `volumes:` at the top level with `dbdata:` and nothing after it: **declares** the volume. The empty value means "create it with default settings". A volume used in a service must be declared here.

**5. Names get a project prefix.** Compose groups everything it creates under a **project** and puts the project name in front of each resource name. The file says `name: accounts`; the command line `-p d04-accounts` overrides it (this doc uses the prefix `d04-` for everything because the Docker engine is shared with other agents). The real file, printed by `docker compose config` (the command that shows the file after Compose has read it, with all variables filled in, see [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)), shows the effect (first lines):

```
$ docker compose -p d04-accounts -f compose.yaml config
name: d04-accounts
services:
  api:
    restart: unless-stopped
    environment:
      ACCESS_TOKEN_EXPIRE_MINUTES: "30"
      DATABASE_URL: postgresql+asyncpg://accounts:testpw-not-real@db:5432/accounts
      SECRET_KEY: another-test-value-not-real
      VALID_API_KEY: made-up-api-key
    image: accounts-api:1.0
    networks:
      backend: null
    pull_policy: never
    depends_on:
      db:
        condition: service_healthy
        required: true
      init:
        condition: service_completed_successfully
        required: true
    ports:
      - mode: ingress
        host_ip: 127.0.0.1
```

**How to read this output:** the first line, `name: d04-accounts`, shows that the command-line project name replaced the `name: accounts` of the file. Under `api:`, the `environment` block is already filled in (`DATABASE_URL`, the made-up password and keys, read from `.env`, [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)), `networks: backend: null` means "joined, with default settings", and `depends_on` has grown the long form with `condition` and `required: true` (a short list would have printed `condition: service_started`). The `ports` entry is the long form of `"127.0.0.1:20400:8000"`: `host_ip`, `published` (the host port, 20400) and `target` (the container port, 8000). At the end of the full output (shown in [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)), the network and the volume have their final names, `d04-accounts_backend` and `d04-accounts_dbdata`: **project name, underscore, name from the file**.

**6. The default network and finding services by name.** Compose creates a user-defined bridge network for the project (here the explicitly named `backend`), and every service on it can reach every other by its **service name**: the API reaches the database at `db:5432`. This is the name lookup of [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) (the embedded DNS of a user-defined network), only automatic: the service name is the name, and the service name does not change when the container is replaced. The default bridge of doc 03 never gives this; Compose never uses it. If a file names no network at all, Compose still creates one called `<project>_default`.

**7. `image` against `build`.** A service says either `image:` (use an image that already exists or pull it) or `build:` (build it from a Dockerfile and use the result). With both, `build` makes the image and `image` names it. This doc's stack uses `image: accounts-api:1.0` for the long-running services (the image is built once, [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line), and in real life pushed to a registry, [doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)) and `build:` only for the test image ([section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)).

### Connecting back

The simple version said a `compose.yaml` has a few headings, the services and what each one needs, plus a network and storage. The tables list the headings and the keys, the nine-line file shows the shape, the `config` output shows Compose filling in the long forms and the prefixed names, and the name lookup shows how the services find each other.
