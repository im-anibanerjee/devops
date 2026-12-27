# 04 — Docker Compose: the FastAPI app with PostgreSQL, part 6 of 6: how the output was captured, and the questions

Part 5 ([part 5](04%20docker%20compose_5.md)) covered the development and production files and the commands. This last part lists exactly what ran for real in this doc, what was a stand-in, what was not run ([section 13](#13-how-the-output-in-this-doc-was-actually-captured)), and then gives the interview questions with short answers that link back to the proofs, and the eight solved practice questions ([section 14](#14-interview-questions-and-practice-questions)).

**Common questions about this part, and where each one is answered:**

- What was real, what was a stand-in, and what was not run? → [section 13](#13-how-the-output-in-this-doc-was-actually-captured)
- Which results surprised me while writing this doc? → [section 13](#13-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about Compose, and what are the short answers? → [section 14](#14-interview-questions-and-practice-questions)
- Where is the practice file, and what does each question practise? → [section 14](#14-interview-questions-and-practice-questions)

---

## 13. How the output in this doc was actually captured

### Simple version

Everything with a command and an output in this doc was **run for real** on the cloud workspace that wrote it, using a real Docker engine and real Docker Compose. Two images were stand-ins for the real ones, because Docker Hub cannot be reached from there. A few things were **not** run, and each one is named below.

### Real-life example

A test kitchen that cooks every recipe it describes, but with a stand-in ingredient where the real one is not available, and a note saying so, and a short list of dishes that were described and not cooked.

### Real-world use case

A reader who copies a command from a doc needs to know whether it was proven. This section is the honest list: what ran, what stood in for something, and what the reader must check on their own machine.

### Technical deep dive — what was run, and what was not

**1. The environment.** Docker engine 29.10.2 with the Compose plugin 5.8.1, on a shared Linux machine with 2 CPU cores, used by several agents at the same time. All names carry the prefix `d04-` (projects `d04-accounts`, `d04-naive`, `d04-secrets`, `d04-env`, and `d04p-` for the practice file) and all host ports are in the range 20400 to 20499 (20400 the API, 20401 the database in the dev override, 20402 the secrets variant, 20409 the manual run, 20410 to 20412 and 20481 to 20483 only appeared in `config` output and were not used by running containers). On your own machine the project name is `accounts` (or what you choose with `-p`) and the host ports are your own choice.

**2. What ran for real** (every one of these has its output in the doc):

| what | where |
|---|---|
| six `docker run` commands that start the same stack by hand | [section 2](04%20docker%20compose_1.md#2-why-compose-one-file-instead-of-a-page-of-docker-run-commands) |
| `docker compose config` of the real file, with names | [section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml), [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time) |
| the first start with `up -d --wait`, health log, start and finish times | [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| real calls to the API: register, token, create account, list, 401 | [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| `init_db.py` run twice (idempotent) and with a database that does not exist (retries, exit code 1) | [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| the naive file: failed init job, healthy API with 500 on every request, the eight first starts, the polling loop | [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| socket against network `pg_isready` during a first start | [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| substitution and precedence demo, `:?` errors | [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) |
| inspect of the plain-environment stack and of the secrets stack | [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) |
| profiles: `config --services`, `--profile`, `COMPOSE_PROFILES`, the `psql` run | [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked) |
| the `--no-cache` build of the test target, the 24 passing tests, the test against the wrong database | [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) |
| merge rules demo, merged `config` of dev and prod, the live reload, the production start with limits | [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) |
| every command of the table, `down` against `down -v` with the accounts | [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time) |
| the eight practice questions (printed by `docs/04/practice/gen.py`) | the practice file |

**3. What was a stand-in.**

| stand-in | real equivalent | what changes |
|---|---|---|
| `pgbase:1` (PostgreSQL 16.16 files from this machine on `pybase:2`) | `postgres:16` | no `pg_isready` on `PATH` (full path used); no `POSTGRES_PASSWORD_FILE`; the setup phase of the first start is the stand-in's own script, so the exact socket gap of [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) was measured on it and **not** on `postgres:16` |
| `pybase:2` (Python 3.13 files imported with `docker import`) | `python:3.13-slim` | no pip: pip runs from a wheel file; used only in `Dockerfile.offline` and the practice questions |
| pre-downloaded wheels in `shared/accounts-ctx/wheels` and `shared/accounts-tests-wheels` | `pip install` from the internet | the same packages and versions; pytest and its four dependencies were fetched with `pip download` on the host |
| `pull_policy: never` on every service | (omitted) | a missing image is an error, not a download |
| `Dockerfile.offline` | `Dockerfile` | only the base and the two pip lines differ |

The Accounts API image `accounts-api:1.0` and its tests are real. The database name, user and password (`testpw-not-real`) and every key are made up.

**4. What was not run.**

- The real `Dockerfile` (`FROM python:3.13-slim`): not built, the base cannot be pulled.
- The `postgres:16` image: its `POSTGRES_PASSWORD_FILE` setting, and its first-start setup server (the claim that it also starts a temporary server is the documented behaviour of the official image as I understand it; I did not read its entry script here).
- `configs:` (the secrets' cousin): described only. Secrets from an environment variable instead of a file: described only.
- `docker compose watch`, `--scale`, `docker compose down --rmi`, and deploying to another machine: not covered and not run.
- A restart after a machine reboot (`restart: unless-stopped`): not tested. One side observation: the Docker engine of this workspace was restarted by its owner during the work, and the stopped containers showed `Exited (255)` afterwards; I did not investigate that further.
- No labelled documentation sample was needed in this doc: everything shown was produced here.

**5. Surprises I kept.**

- The first-start failure was **not** certain: of eight first starts of the naive file, five were fine, one failed, two were slow ([section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)). A "works on my machine" bug in the wild.
- A healthy-looking API (`healthy`, `/docs` 200) failed every real request, because the check does not touch the database ([section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)).
- `docker compose start api` and `up -d` started the init job again, because it is a dependency ([section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)).
- The first build of the test image printed `CACHED` for the builder steps, because another agent had built identical steps on the shared engine. I repeated it with `--no-cache` to get the honest first-build times ([section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)).
- The tests passed against the real database too, and **deleted its data** ([section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)).
- Test run times varied a lot with the load of the shared machine: 20.0, 26.8, 35.3, 37.4 and 74.9 seconds for the same 24 tests. The numbers in the doc are the ones printed in each run; do not read them as a benchmark.
- Another agent's stack (`d05-accounts`, doc 05) reuses this compose file as its base, and showed up in an unfiltered `docker compose ls`; the doc's `ls` output is filtered to this project.

**6. Small edits of output.** A few outputs were trimmed to the relevant lines with `grep`, `tail` or `cut`, and the command shown says so. The build output of [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container) was reduced to its step lines by a small script. The `cd` line of the two small experiment scripts (`flaky.sh`, `hc_poll.sh`) was replaced by a comment; the rest is as run.

### Connecting back

The simple version said everything was run for real except where a stand-in or a note says otherwise. The tables list each real run with its section, each stand-in with its real equivalent and what changes, and each thing that was not run, and the surprises are kept because they are the lessons.

---

## 14. Interview questions and practice questions

### Simple version

Questions that an interviewer may ask about Compose, each with a short answer and a link to the section that proves it. At the end, eight solved practice questions you can run on your own machine.

### Real-life example

Flash cards: the question on the front, a two-line answer on the back, and a page number in the corner so you can read the whole story if the answer does not come back to you.

### Real-world use case

Compose questions show up in two shapes: "explain it" (what is `depends_on`, why a health check) and "debug it" ("the API container is up but every request fails; why?"). The answers below are written to be said aloud, in a minute.

### Technical deep dive — the questions

**1. What is Docker Compose, and when do you use it?** A tool that reads a YAML file describing several containers (services), networks and volumes and starts them with one command, on one machine. Use it for development, tests and small setups. For many machines use an orchestrator such as Kubernetes. → [section 2](04%20docker%20compose_1.md#2-why-compose-one-file-instead-of-a-page-of-docker-run-commands)

**2. What are the main parts of a `compose.yaml`?** `services` (the containers), `networks`, `volumes`, and optionally `secrets`, `configs` and a project `name`. A service has `image` or `build`, `environment`, `ports`, `volumes`, `networks`, `healthcheck`, `depends_on`, `restart`, `profiles`. → [section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml)

**3. How does the API reach the database in Compose?** By the **service name** (`db`) as the host name, found through the project network's built-in name lookup. No IP address is needed or stable. → [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) and [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)

**4. Does `depends_on` wait until the database is ready?** No. The plain form only orders the **start** of the containers. Use a `healthcheck` on the database and `depends_on` with `condition: service_healthy`. → [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)

**5. What are the `depends_on` conditions?** `service_started` (default), `service_healthy` (health check passes), `service_completed_successfully` (the other container exited with 0, for one-shot jobs). → [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)

**6. Who creates the tables, and how is it done here?** The app does not; a one-shot `init` service runs an idempotent script (`create_all` creates only missing tables) after the database is healthy, and the API depends on it. In a real project the tool is a migration system (Alembic), run the same way. → [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)

**7. What is the difference between `environment`, `env_file` and `.env`?** `environment` and `env_file` set variables **inside** the container (`environment` wins, later env files win). `.env` only feeds the `${...}` substitution in the compose file and is not passed to the container. → [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)

**8. Which value wins when a setting is given in several places?** For substitution: shell variable over `.env` over the `:-` default (and `--env-file` replaces `.env`). Inside the container: `docker compose run -e` over `environment` over `env_file` over the image's `ENV`. → [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)

**9. Is an environment variable a safe place for a password?** No: `docker inspect` and `docker compose config` print it. A compose secret mounts a file at `/run/secrets/NAME` and keeps the value out of the inspect output, but it is not encrypted and the program can read it. → [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) and [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)

**10. What is a profile?** A label on a service that keeps it off until the profile is activated (`--profile NAME` or `COMPOSE_PROFILES`). Used for tools and test runners that should not start with the stack. → [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked)

**11. How do you keep development and production settings apart?** One `compose.yaml` plus small override files: `compose.override.yaml` is read automatically (dev), `-f compose.yaml -f compose.prod.yaml` selects production. Single values are replaced, maps merged, lists added up (`!override` and `!reset` change that). → [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files)

**12. How do you run the tests in a container, and why a separate database?** A `test` target in the Dockerfile (runtime image plus pytest plus the tests) run as a profile service with `docker compose --profile test run --rm test`; the exit code is pytest's. The tests truncate tables, so they use their own database, because pointing them at the real one deleted its rows in the run of this doc. → [section 9](04%20docker%20compose_4.md#9-running-the-test-suite-inside-a-container)

**13. What is the difference between `docker compose down` and `down -v`?** `down` removes containers and the network and **keeps** the named volumes (your data survives); `down -v` removes the volumes too (the data is gone). → [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time) and [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix)

**14. `up`, `run` and `exec`: what is the difference?** `up` creates and starts the services of the file. `run` starts a **new one-off container** of a service (without its ports unless asked). `exec` runs a command **inside an already running** container. → [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time)

**15. The API container is `healthy` but every request returns 500. What do you check first?** Whether the health check really touches what the requests need: here `/docs` does not use the database. Check the API log (`logs api`: `relation does not exist` or connection errors), whether the init job ran (`ps -a`, `logs init`), and the database health. → [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)

**16. What is the Kubernetes equivalent of this stack?** A Deployment and Service for the API, a StatefulSet with a volume for the database, a Job for the table creation, probes instead of health conditions, a Secret instead of the secret file. → [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) and [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)

**The practice file.** `practice/04 docker compose.sh` holds eight solved questions, each a few commands, a short note, and the real output printed when it was run. They use small compose files created under `/tmp`:

| # | practice question | the idea it practises | section |
|---|---|---|---|
| 1 | write a compose file for a database, start it, look at it, remove it | the anatomy, project prefix, `down` keeps the volume | [section 3](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml) |
| 2 | two services find each other by service name | name lookup, `run` and `depends_on` | [section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| 3 | plain `depends_on` against a health condition | the first-start problem, in a deterministic version (a server that sleeps 4 seconds) | [section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| 4 | which value wins | `.env`, shell, `environment`, `env_file`, `run -e` | [section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins) |
| 5 | data survives `down`, not `down -v` | named volumes | [section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time) |
| 6 | merge a base file and an override | replace, merge, add up, `!override` | [section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) |
| 7 | a profile service | `config --services`, `--profile`, `run` | [section 8](04%20docker%20compose_4.md#8-profiles-services-that-only-start-when-asked) |
| 8 | environment variable against compose secret | what `docker inspect` shows | [section 7](04%20docker%20compose_4.md#7-secrets-what-docker-inspect-leaks-and-compose-secrets) |

The file's header says which stand-in images to replace on your own machine (`python:3.13-slim` for `pybase:2`, `postgres:16` for `pgbase:1`, and that `pull_policy: never` is only for the workspace). Doc 05 continues with the hardening of this stack ([doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)), and doc 07 uses Compose for a set of four small services ([doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)).

### Connecting back

The simple version said these are the questions an interviewer may ask, with short answers and links. Each answer above points to the run that proves it, so a vague answer can be backed with a specific result: the failed init job, the secret that inspect does not print, the accounts that survived `down` and vanished with `down -v`.
