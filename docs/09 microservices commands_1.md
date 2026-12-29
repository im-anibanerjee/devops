# 09 — The commands behind the microservices docs, part 1 of 6: the folder, the table of commands, and curl

This is doc 09 of the devops series, a **commands doc**: no new idea, only the commands. [Doc 07](07%20microservices%20fundamentals_1.md) explained what microservices are (boundaries, calls, timeouts, retries, health checks, logs, correlation ids) and [doc 08](08%20microservices%20in%20practice_1.md) cut the Accounts API into four small services (gateway, accounts, transfers, notifications) that run as one Compose project. Both docs used a handful of command-line tools inside the stories: `curl` to call a service, `jq` to read the answer, `docker compose` to start the four services and read their logs, `openssl` to sign a webhook, and small scripts to wait, to measure and to trace. This doc takes those tools out of the stories and puts them side by side: what each command does, **what every word and flag of it means**, a real run, and the few that are worth knowing by heart. It is the page to open before an interview, or when you stand in front of a terminal and cannot remember the flag.

Everything was run for real on the machine of the series, against the four services of [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) (rebuilt from the same files, with their own image names and host ports so that nothing of doc 08 is touched, see [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)), and against a tiny test server of this doc ([section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full)). Four tools that engineers use a lot are **not installed** on this machine or in the service images: `nslookup`, `dig`, `ss` and `netstat`. They are explained, their flags are listed, and they are clearly labelled "not run here"; next to each, the doc shows what *was* run to answer the same question ([section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)). No output is ever invented.

The doc has six parts. Part 1 (this one): the folder ([section 1](#1-what-doc-09-adds-and-where-it-lives-the-folder-after-doc-09)), the table of commands to remember ([section 2](#2-the-commands-to-remember-one-table)) and `curl` for making and reading a call ([section 3](#3-curl-make-a-call-and-read-the-answer)). Part 2: `curl` when things go wrong, with time limits, exit codes and retries ([section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)), and reading JSON with `jq` ([section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool)). Part 3: the Compose project of four services ([section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)) and names and ports ([section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)). Part 4: signing and checking requests with `openssl` ([section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl)) and reading logs ([section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services)). Part 5: health checks ([section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)), measuring latency under load ([section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)) and following one request through the services ([section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services)). Part 6: every file in full ([section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full)), how the output was captured ([section 14](09%20microservices%20commands_6.md#14-how-the-output-was-captured-real-runs-labelled-samples-surprises)), and the questions ([section 15](09%20microservices%20commands_6.md#15-interview-questions-and-the-practice-file)).

**Common questions about this doc, and where each one is answered:**

- What does doc 09 add, and where does it live? → [section 1](#1-what-doc-09-adds-and-where-it-lives-the-folder-after-doc-09)
- Which commands should I know by heart, and where does the series explain the idea behind each? → [section 2](#2-the-commands-to-remember-one-table)
- How do I send a GET, a POST with a JSON body, a header, a login, and see exactly what was sent and received? → [section 3](#3-curl-make-a-call-and-read-the-answer)
- What do the `curl` exit codes 6, 7, 22, 28 mean, how do I set a time limit, and how does `--retry` really behave? → [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)
- How do I pick one field out of a JSON answer, or check a value in a script? → [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool)
- How do I start, stop and inspect the four services with `docker compose`? → [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)
- How does a container find another one by name, and how do I check a name or a port when `nslookup`, `ss` and `netstat` are missing? → [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)
- How is a webhook signed and checked with `openssl`, and what happens to a changed body, an old timestamp or a wrong secret? → [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl)
- How do I read the logs of several services at once and count things in them? → [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services)
- How do I write a health check call, and what does the health check of a service really prove? → [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)
- How do I measure latency and read p50, p95 and p99? → [section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)
- How do I follow one request through the gateway and three services with a request id? → [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services)
- What would an interviewer ask about these commands, and where are the solved practice questions? → [section 15](09%20microservices%20commands_6.md#15-interview-questions-and-the-practice-file)

---

## 1. What doc 09 adds, and where it lives: the folder after doc 09

### Simple version

Doc 09 adds **six doc files** (this doc is split in six parts), **five diagrams**, **one practice file** with eight solved questions, and one small folder, `microservices/commands/`, that holds seven helper files: a Compose override for the machine of the series, a tiny test server, a load tool, a wait script, a trace script, a port-listing script and a signing script. Nothing else changes: the files of [doc 07](07%20microservices%20fundamentals_1.md) and [doc 08](08%20microservices%20in%20practice_1.md) stay exactly as they were. Every helper file is printed in full in [section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full), so you can type it in from the page alone.

### Real-life example

A workshop that already has two big manuals (how a house is built, how it is wired) gets a pegboard of tools above the bench with the outline of each tool drawn on the board. The pegboard teaches nothing the manuals did not say. Its job is that when you need the pliers, you find the pliers.

### Real-world use case

Teams keep a page like this in their wiki ("the curl and compose commands we use to debug the services") because a service that misbehaves at night is debugged with exactly these commands: call it, read the answer, read the logs of the services in time order, check the health and the names. In an interview the same page answers "how would you find out which service is slow?" and "what does exit code 28 of curl mean?".

### Technical deep dive: proven for real

**1. The folder after doc 09.** NEW marks what this doc adds; the other lines are what earlier docs put there.

```
devops/
  docs/
    01 ... 08 ...                                     (unchanged)
    09 microservices commands_1.md                    NEW  this part
    09 microservices commands_2.md                    NEW
    09 microservices commands_3.md                    NEW
    09 microservices commands_4.md                    NEW
    09 microservices commands_5.md                    NEW
    09 microservices commands_6.md                    NEW
  diagrams/
    doc01_*.png ... doc08_*.png                       (unchanged)
    doc09_curl_anatomy.png                            NEW
    doc09_where_commands_run.png                      NEW
    doc09_hmac_steps.png                              NEW
    doc09_correlation_trace.png                       NEW
    doc09_latency.png                                 NEW
  practice/
    01 ... 08 ...                                     (unchanged)
    09 microservices commands.sh                      NEW  eight solved questions
  microservices/
    fundamentals/                                     (unchanged, doc 07)
    accounts-services/                                (unchanged, doc 08)
    commands/                                         NEW
      compose.d09.yaml                                NEW  override: own image names and ports on the machine of the series
      echo_server.py                                  NEW  tiny test server for the curl runs
      loadtest.py                                     NEW  n requests, c at a time, then p50, p95, p99
      wait_healthy.sh                                 NEW  poll a URL until it answers or give up
      trace.sh                                        NEW  all log lines of one request id, in time order
      listening.py                                    NEW  list the listening TCP ports of a container
      sign_and_send.sh                                NEW  sign a webhook body and post it
```

**How to read this output:** the tree is the structure of the notes repository after this doc. Only the seven files under `commands/` are files you would type; the doc parts, diagrams and practice file are the delivered result. The runs of this doc were made with the seven files copied to one scratch folder, so in the run files they appear as `/tmp/d09-work/NAME`; on your machine they are in `microservices/commands/`. Everything the demonstrations create in the engine starts with `d09-` (images, containers, networks and volumes) and every host port is between 20900 and 20999, so they cannot collide with the names of other docs ([doc 03 section 1](03%20docker%20networking%20and%20volumes_1.md#1-what-doc-03-adds-and-where-it-lives-the-folder-after-doc-03) explains why the series keeps such prefixes).

**2. What was and was not run.** Every command in this doc was run for real, except `nslookup`, `dig`, `ss` and `netstat`, which are not installed here. They are labelled "not run here" wherever they appear, and the full account is in [section 14](09%20microservices%20commands_6.md#14-how-the-output-was-captured-real-runs-labelled-samples-surprises).

### Connecting back

The simple version said the doc adds a pegboard and seven helper files, and changes nothing else. The tree shows exactly that: six doc parts, five diagrams, one practice file and one folder of seven small files. The real-life example said the pegboard teaches nothing new, and that holds: every tool here was already used in [doc 07](07%20microservices%20fundamentals_1.md) or [doc 08](08%20microservices%20in%20practice_1.md), and the table in the next section says where.

---

## 2. The commands to remember: one table

### Simple version

Out of everything the command line offers for talking to services, about thirty commands cover nearly every day of work. The table below lists them with one plain line each, the section of this doc that explains the command word by word, and the place in the series where the idea behind it was explained. If you learn only one section, learn this table.

### Real-life example

The emergency numbers on the fridge: fire, ambulance, the neighbour with the spare key. You do not read them as a story; you read them when you need them, and next to each number is one line that says when to call it.

### Real-world use case

The on-call sequence for "the transfer page is slow" is almost always the same: `curl -sS -w` with timing variables to see where the time goes, `docker compose ps` to see who is up, `docker compose logs --since` with a `grep` for the request id, `docker inspect` for the health state, a `loadtest` to see if it is the load. The table groups the commands so that this sequence is easy to find.

### Technical deep dive

**1. The table.** The first column is the command with its usual flags (words in capitals are what you replace). The second says what it does. The third points into this doc, where the command has its own block. The fourth points to where the series explains the idea behind it.

| Command | What it does in one line | Explained in | Where the series explains the idea |
|---|---|---|---|
| `curl URL` | send a GET and print the body | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 07 section 4](07%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks) |
| `curl -sS URL` | quiet (no progress meter) but still print errors | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 08 section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) |
| `curl -i URL` / `curl -I URL` | print status line and headers with the body / headers only (HEAD) | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 07 section 5](07%20microservices%20fundamentals_2.md#5-the-api-gateway-one-front-door) |
| `curl -v URL` | show the request sent (`>`) and the reply received (`<`) | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 07 section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id) |
| `curl -o FILE -w 'FORMAT' URL` | save the body; print chosen facts such as `%{http_code}` and `%{time_total}` | [section 3](#3-curl-make-a-call-and-read-the-answer), [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) | [doc 07 section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id) |
| `curl -X METHOD -H 'Name: value' URL` | choose the method and add a header | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) |
| `curl -d BODY` / `--json BODY` / `--data-binary @FILE` | send a request body; `--json` also sets the headers; `--data-binary` sends bytes unchanged | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) |
| `curl -u USER:PASS URL` | HTTP basic authentication | [section 3](#3-curl-make-a-call-and-read-the-answer) | [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) |
| `curl --max-time N` / `--connect-timeout N` | stop the whole call / only the connection after N seconds | [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) | [doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| `curl -f URL` and the exit codes 6, 7, 22, 28 | turn an HTTP error status into exit code 22; the codes for "no such host", "refused", "timed out" | [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) | [doc 08 section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) |
| `curl --retry N --retry-delay S --retry-connrefused` | repeat a failed call, wait between tries, also retry a refused connection | [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) | [doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| `jq .` / `jq -r '.[] \| .field'` | pretty-print JSON / pick a field as plain text | [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) | [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) |
| `jq 'select(...)'` / `jq 'map(.x) \| add'` / `jq length` | filter, sum and count | [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) | [doc 07 section 6](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga) |
| `jq -e FILTER` | exit code 1 when the result is false or null, for scripts | [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) | [doc 07 section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id) |
| `jq -n --arg k v '{k: $k}'` | build a JSON body safely from shell values | [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) | [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) |
| `python3 -m json.tool` | pretty-print JSON when `jq` is missing | [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool) | [doc 06 section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) |
| `docker compose config --services` / `ps` / `up -d` / `down` | list, show, start and stop the services of the project | [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down) | [doc 04 section 11](04%20docker%20compose_5.md#11-the-compose-commands-one-at-a-time), [doc 06 section 11](06%20docker%20commands_4.md#11-compose-up-down-ps-logs-exec-build-config-run) |
| `COMPOSE_PROJECT_NAME` and `COMPOSE_FILE` | environment variables that replace `-p` and a chain of `-f` | [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down) | [doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) |
| `docker compose exec -T SERVICE CMD` | run a command inside a running service, without a terminal | [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down), [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) | [doc 06 section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) |
| `docker network inspect NET --format ...` | who is on a network and with which address | [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) | [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) |
| name lookup from inside a container (`python3 -c "import socket ..."`; `nslookup`, `dig`, `getent hosts` where installed) | does this name resolve, and to which address | [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) | [doc 07 section 8](07%20microservices%20fundamentals_3.md#8-finding-services-service-discovery) |
| `nc -z HOST PORT` / `ss -ltn` / `netstat -ltn` / `listening.py` | is a port open / which ports listen | [section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open) | [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) |
| `openssl dgst -sha256 -hmac SECRET` | the HMAC-SHA256 fingerprint of what you feed it | [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl) | [doc 07 section 4](07%20microservices%20fundamentals_2.md#4-communication-synchronous-calls-queues-events-and-webhooks), [doc 08 section 3](08%20microservices%20in%20practice_2.md#3-the-three-services-file-by-file) |
| `openssl base64` / `openssl base64 -d` / `openssl rand -hex N` | encode, decode, make a random id | [section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl) | [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) |
| `docker compose logs [-f] [--since T] [--tail N] [--no-log-prefix] [-t] SERVICE...` | read the logs of one or all services | [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services) | [doc 07 section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id), [doc 06 section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) |
| `docker logs NAME` | the same through the container name | [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services) | [doc 06 section 8](06%20docker%20commands_3.md#8-looking-inside-a-running-container-logs-exec-cp-top-diff-stats-port) |
| `grep \| sed \| sort \| uniq -c \| awk` over logs | count and rank what the logs say | [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services) | [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) |
| `docker inspect --format '{{.State.Health.Status}}' NAME` | the health state Docker knows | [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) | [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem), [doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) |
| `docker compose pause SERVICE` / `unpause` | freeze a service to test what the others do | [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows), [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services) | [doc 08 section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) |
| `wait_healthy.sh URL [SECONDS]` | poll until a URL answers 2xx, or exit 1 | [section 10](09%20microservices%20commands_5.md#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) | [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| `loadtest.py URL -n N -c C` | N requests, C at a time, then min/avg/p50/p95/p99/max | [section 11](09%20microservices%20commands_5.md#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99) | [doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads) |
| `trace.sh REQUEST_ID` | every log line of one request id, in time order | [section 12](09%20microservices%20commands_5.md#12-following-one-request-through-the-gateway-and-three-services) | [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) |

**How to read this output:** read a row from left to right: the command, what it is for, the part of this doc with the word-by-word explanation, and the earlier doc that explains why you would want it. The `\|` inside a command is a pipe written inside a table cell (the backslash only keeps the table from breaking; you type a plain `|`). The group at the top is about making a call (`curl`), the middle about the project and its network (`docker compose`, `docker network`, names and ports), the bottom about what the services say and do (signing, logs, health, load, trace).

**2. Four words that appear in nearly every row.** An **HTTP status** is the three-digit answer of a service (200 worked, 404 not found, 503 unavailable). A **header** is one line of extra information before the body (`Content-Type: application/json`). A **timeout** is a limit on how long you wait. An **exit code** is the number a command leaves behind (0 means success) that a script can test with `$?`. Doc 09 is mostly about reading these four things correctly.

### Connecting back

The simple version promised about thirty commands, and the table has them in five groups. The fridge-door story fits: each row is a number and one line about when to call it. The next section starts with the command that appears in the first seven rows, `curl`.

---

## 3. curl: make a call and read the answer

### Simple version

`curl` is a browser without the window. You give it an address and it makes one request, then prints the answer. With a few words added it can send data, show the hidden parts of the conversation (the status line and the headers), save the answer in a file, or tell you how long each step took. It is the first tool to reach for when a service "does not work", because it shows exactly what the service says.

### Real-life example

Calling a shop on the phone to ask one thing. You say who you are (headers), what you want (method and address), maybe read out an order (body), and listen to the answer. With `-v` you would also hear the dial tone and the greeting, the parts a normal customer never notices but which tell a technician whether the line is broken or the shop is closed.

### Real-world use case

The first command in almost every bug report about a service is a `curl` line, because it can be pasted into a ticket and repeated by anyone. In [doc 08](08%20microservices%20in%20practice_1.md) the gateway, the four services and the health checks are all just HTTP, so `curl` reaches every one of them. In a pipeline the same command checks that a deployment answers (`curl -f` and its exit code, [section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)).

### Technical deep dive: proven for real

The runs of this section use the test server `echo_server.py` ([section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full)), which answers every method and describes the request it got, and the gateway of the four services ([section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down), host port 20900). All values are made up. The diagram shows one call split into what is sent and what is received, with the flags that act on each side.

![one curl call, the request it sends and the reply it prints, and the flags for each side](../diagrams/doc09_curl_anatomy.png)

**How to read this diagram:** the blue box on the left is the **request**, the text curl puts on the wire: a request line (method, path, version), then headers, then an empty line, then the body. The green box on the right is the **reply**: a status line, headers, an empty line, the body. The two arrows say which way each goes. Below the boxes, the left column lists the flags that shape the request (`-X`, the URL, `-H`, `-d`), and the right column lists the flags that decide what you see and how curl reacts to the reply (`-i`, `-s`, `-o`, `-w`, `-f`, `--max-time`, `--retry`). Curl adds a few headers of its own (`Host`, `User-Agent`, `Accept`), which the diagram leaves out.

**1. `curl URL`: the plainest call.**

- What it does: sends a GET to the address and prints the body of the answer.
- What every part means:

| Part | Meaning |
|---|---|
| `curl` | the program |
| `http://127.0.0.1:20902/hello` | the address: scheme (`http`), host (`127.0.0.1`, this computer), port (`20902`), path (`/hello`) |
| `curl --version \| head -1 \| cut -c1-46` | first line of the version output, cut to 46 characters, so the run shows which curl made it |

- Example and output (real run):

```
# curl version, the tool of this doc
$ curl --version | head -1 | cut -c1-46
curl 8.5.0 (x86_64-pc-linux-gnu) libcurl/8.5.0

# a plain get. the body is on the last line; the two lines before it are curl's progress meter on standard error, which it prints when the output is not a terminal
$ curl http://127.0.0.1:20902/hello
  % Total    % Received % Xferd  Average Speed   Time    Time     Time  Current
                                 Dload  Upload   Total   Spent    Left  Speed

  0     0    0     0    0     0      0      0 --:--:-- --:--:-- --:--:--     0
100   122  100   122    0     0  91044      0 --:--:-- --:--:-- --:--:--  119k
{"method": "GET", "path": "/hello", "body_bytes": 0, "body": "", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*"}}
```

**How to read this output:** the first line is the curl version (8.5.0). The plain call printed three kinds of text. The two header lines starting with `%` and the line of dashes are the **progress meter**, which curl writes to standard error when its output is not a terminal; the last line, `{"method": "GET", ...}`, is the body of the answer. The next command removes the meter.
- Remember: the progress meter is noise in scripts and logs. Add `-s` ([section 3](#3-curl-make-a-call-and-read-the-answer), item 2) almost always.

**2. `-s`, `-S`, `-i` and `-I`: quiet, but still tell me about errors, and show the headers.**

- What it does: `-s` hides the progress meter; `-i` prints the status line and headers before the body; `-I` sends a HEAD request, which asks for the headers only.
- What every part means:

| Part | Meaning |
|---|---|
| `-s` / `--silent` | no progress meter and no error messages |
| `-S` / `--show-error` | together with `-s`: still print an error message when the call fails (write `-sS`) |
| `-i` / `--include` | print the status line and the headers, then an empty line, then the body |
| `-I` / `--head` | send a HEAD request (same as GET, but the server sends no body) and print only the headers |

- Example and output (real run):

```
# -s hides the progress meter, -i shows the status line and headers before the body
$ curl -s -i http://127.0.0.1:20902/hello
HTTP/1.1 200 OK
Server: BaseHTTP/0.6 Python/3.13.18
Date: Tue, 29 Dec 2026 18:29:13 GMT
Content-Type: application/json
Content-Length: 122

{"method": "GET", "path": "/hello", "body_bytes": 0, "body": "", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*"}}

# -I sends a head request: headers only, no body
$ curl -s -I http://127.0.0.1:20902/hello
HTTP/1.1 200 OK
Server: BaseHTTP/0.6 Python/3.13.18
Date: Tue, 29 Dec 2026 18:29:13 GMT
Content-Type: application/json
Content-Length: 123
```

**How to read this output:** with `-s -i` the answer starts with the status line `HTTP/1.1 200 OK`, then the headers (who answered, when, the type of the body, its length), an empty line, and the body. The `-I` call shows the same headers and no body. Look at `Content-Length`: it is 122 for the GET and 123 for the HEAD. That is a tiny quirk of the test server (it counts the word `HEAD` as one character longer than `GET` when it describes the method); the lesson is that a HEAD reply does not carry a body, but it does carry the headers a GET would have had.
- Remember: `-sS` is the pair to type in scripts: quiet, but never silent about an error.

**3. `-o` and `-w`: save the body, print facts about the call.**

- What it does: `-o FILE` writes the body to a file instead of the screen; `-w 'FORMAT'` prints text after the transfer, with `%{name}` replaced by facts curl knows.
- What every part means:

| Part | Meaning |
|---|---|
| `-s` | no progress meter |
| `-o /tmp/d09-work/out.json` | write the body into this file; `-o /dev/null` throws the body away |
| `-w 'status %{http_code}, ...\n'` | after the call, print this text; `\n` is a line break |
| `%{http_code}` | the status number (200, 404, ...); `000` means no answer arrived |
| `%{size_download}` | how many body bytes arrived |
| `%{content_type}` | the `Content-Type` header of the reply |
| `&& ls -l ... \| awk '{print $5, $9}'` | after curl succeeds, show the size (5th column) and name (9th) of the saved file |

- Example and output (real run):

```
# -o saves the body in a file; -w prints chosen facts after the transfer
$ curl -s -o /tmp/d09-work/out.json -w 'status %{http_code}, %{size_download} bytes, type %{content_type}\n' http://127.0.0.1:20902/hello && ls -l /tmp/d09-work/out.json | awk '{print $5, $9}'
status 200, 122 bytes, type application/json
122 /tmp/d09-work/out.json
```

**How to read this output:** the first line is the text from `-w` (200, 122 bytes, JSON). The second line proves the file is on disk with the same 122 bytes. The `-o /dev/null -w '%{http_code}'` pair is the shortest way to ask "what status does this address give?" and is used in every later section.
- Remember: `-w` is how you read timings, status codes and sizes in scripts ([section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries) uses it for time).

**4. `-v`: show the conversation.**

- What it does: prints everything curl does: the connection steps, the request it sent and the reply it received.
- What every part means:

| Part | Meaning |
|---|---|
| `-v` / `--verbose` | print the conversation to standard error |
| `-s -o /dev/null` | no meter, body thrown away, so only the conversation remains |
| `2>&1` | send standard error (where `-v` writes) into the pipe |
| `grep -E '^[<>]\|Trying\|Connected'` | keep lines that start with `<` or `>` and the two connection notes; the unfiltered output also had a long note about proxy settings of this machine, which is not useful here |

- Example and output (real run):

```
# -v shows the request curl sent (lines with >) and the reply it got (lines with <); lines with * are curl's own notes
$ curl -v -s -o /dev/null http://127.0.0.1:20902/hello 2>&1 | grep -E '^[<>]|Trying|Connected'
*   Trying 127.0.0.1:20902...
* Connected to 127.0.0.1 (127.0.0.1) port 20902
> GET /hello HTTP/1.1
> Host: 127.0.0.1:20902
> User-Agent: curl/8.5.0
> Accept: */*
> 
< HTTP/1.1 200 OK
< Server: BaseHTTP/0.6 Python/3.13.18
< Date: Tue, 29 Dec 2026 18:29:13 GMT
< Content-Type: application/json
< Content-Length: 122
< 
```

**How to read this output:** lines starting with `*` are curl's own notes (it tried `127.0.0.1:20902` and connected). Lines starting with `>` are **what curl sent**: the request line `GET /hello HTTP/1.1`, then the headers `Host`, `User-Agent` and `Accept`, then an empty line. Lines starting with `<` are **what came back**: the status line and the headers. This is the view you want when the answer is not what you expected: it shows whether your header was really sent.
- Remember: `-v` writes to standard error, so `2>&1` is needed to pipe it.

**5. `-X` and `-H`: choose the method and add a header.**

- What it does: `-X` sets the HTTP method; `-H` adds one header. Repeat `-H` for several headers.
- What every part means:

| Part | Meaning |
|---|---|
| `-X DELETE` | use the method DELETE instead of GET (also `PUT`, `PATCH`, `POST`) |
| `-H 'X-Demo: one'` | send the header `X-Demo` with the value `one`; the quotes keep the space for the shell |
| `http://127.0.0.1:20902/things/7` | the address; the test server answers every method and repeats what it saw |

- Example and output (real run):

```
# methods with -X, a header with -H
$ curl -s -X DELETE -H 'X-Demo: one' http://127.0.0.1:20902/things/7
{"method": "DELETE", "path": "/things/7", "body_bytes": 0, "body": "", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*", "x-demo": "one"}}

$ curl -s -X PUT -H 'X-Demo: two' http://127.0.0.1:20902/things/7
{"method": "PUT", "path": "/things/7", "body_bytes": 0, "body": "", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*", "x-demo": "two"}}
```

**How to read this output:** the server describes the request it got: the `method` is the one you chose, the `path` is the one you typed, and under `headers` the `x-demo` header arrived with the value you set (servers write header names in lowercase here; HTTP header names are not case sensitive). The same two flags carry the API key to the gateway of [doc 08](08%20microservices%20in%20practice_1.md) (`-H 'X-API-Key: ...'`) and the correlation id of [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) (`-H 'X-Correlation-ID: ...'`).
- Remember: `-X` is only needed for methods other than GET and POST-with-a-body; `-d` already means POST ([section 3](#3-curl-make-a-call-and-read-the-answer), item 6).

**6. `-d`, `--json` and `--data-binary`: send a body.**

- What it does: sends data in the body of the request. `-d` sends text and sets a form content type; `--json` sets the JSON headers for you; `--data-binary` sends the bytes exactly as they are.
- What every part means:

| Part | Meaning |
|---|---|
| `-d '{"holder":"Asha"}'` | the body; this makes the call a POST (so `-X POST` is optional) |
| (no `Content-Type` given) | curl adds `Content-Type: application/x-www-form-urlencoded`, which is wrong for JSON |
| `-H 'Content-Type: application/json'` | tells the receiver the body is JSON; the usual fix |
| `--json '{"holder":"Ben"}'` | curl 7.82 and later: sends the body, `Content-Type: application/json` and `Accept: application/json` in one flag |
| `-d @FILE` | read the body from a file, but remove the line breaks |
| `--data-binary @FILE` | read the body from a file and send it exactly, line breaks included |
| `-d @-` | read the body from standard input (used with a pipe, [section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool)) |

- Example and output (real run, in three groups):

```
# post a json body: -d gives the body, curl then adds content-type: application/x-www-form-urlencoded unless you set your own
$ curl -s -X POST -d '{"holder":"Asha"}' http://127.0.0.1:20902/accounts
{"method": "POST", "path": "/accounts", "body_bytes": 17, "body": "{\"holder\":\"Asha\"}", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*", "content-type": "application/x-www-form-urlencoded"}}

$ curl -s -X POST -H 'Content-Type: application/json' -d '{"holder":"Asha"}' http://127.0.0.1:20902/accounts
{"method": "POST", "path": "/accounts", "body_bytes": 17, "body": "{\"holder\":\"Asha\"}", "headers": {"user-agent": "curl/8.5.0", "accept": "*/*", "content-type": "application/json"}}

# -d alone already means post, so -X POST is only needed to be explicit
$ curl -s -o /dev/null -w '%{http_code}\n' -d 'a=1' http://127.0.0.1:20902/accounts
200
```

```
# --json (curl 7.82 and later) sets both headers and the post for you
$ curl -s --json '{"holder":"Ben"}' http://127.0.0.1:20902/accounts
{"method": "POST", "path": "/accounts", "body_bytes": 16, "body": "{\"holder\":\"Ben\"}", "headers": {"user-agent": "curl/8.5.0", "content-type": "application/json", "accept": "application/json"}}
```

```
# a body from a file: -d @file removes the line breaks, --data-binary @file sends the file exactly
$ printf '{"a":1,\n"b":2}\n' > /tmp/d09-work/body.json; wc -c < /tmp/d09-work/body.json
15

$ curl -s -H 'Content-Type: application/json' -d @/tmp/d09-work/body.json http://127.0.0.1:20902/x | jq -c '{body_bytes, body}'
{"body_bytes":13,"body":"{\"a\":1,\"b\":2}"}

$ curl -s -H 'Content-Type: application/json' --data-binary @/tmp/d09-work/body.json http://127.0.0.1:20902/x | jq -c '{body_bytes, body}'
{"body_bytes":15,"body":"{\"a\":1,\n\"b\":2}\n"}
```

**How to read this output:** in the first run, the server saw `content-type: application/x-www-form-urlencoded` even though the body is JSON: that is curl's default for `-d`. The second command sets the header and the type becomes `application/json`. The third (status only) shows that `-d` alone already made it a POST (the test server answers 200 to any method). `--json` produced the right type by itself. In the file runs, the file is 15 bytes (`wc -c`) but `-d @file` delivered only **13** because it removed the line breaks, while `--data-binary @file` delivered all **15**. This matters whenever the bytes are signed ([section 8](09%20microservices%20commands_4.md#8-signing-and-checking-a-request-with-openssl)): a changed byte is a different signature.
- Remember: for JSON, use `--json` (or `-H 'Content-Type: application/json' -d`); for signed bodies and files, use `--data-binary`.

**7. `-G`: put `-d` pairs into the address instead.**

- What it does: with `-G`, the pairs given with `-d` are appended to the address as a query string and the call stays a GET.
- What every part means:

| Part | Meaning |
|---|---|
| `-G` / `--get` | send the `-d` data as a query string (`?a=1&b=2`) in a GET |
| `-d 'page=2' -d 'size=10'` | two key-value pairs, joined with `&` |
| `\| jq -c '{method, path}'` | keep only two fields of the JSON answer, in one line ([section 5](09%20microservices%20commands_2.md#5-reading-json-jq-and-python--m-jsontool)) |

- Example and output (real run):

```
# a get with query parameters: quote the url, the shell would treat & as a command separator; -G turns -d pairs into a query string
$ curl -s -G -d 'page=2' -d 'size=10' http://127.0.0.1:20902/list | jq -c '{method, path}'
{"method":"GET","path":"/list?page=2&size=10"}
```

**How to read this output:** the server received the path `/list?page=2&size=10` with the method GET: `-G` moved the pairs into the path. The comment in the run says to quote an address that contains `&`: unquoted, the shell would read `&` as "run in the background" and cut the address.
- Remember: quote every address that has `?` or `&` in it.

**8. `-u USER:PASSWORD`: basic authentication.**

- What it does: sends the header `Authorization: Basic ...` with the user and password encoded in base64. The made-up login of the test server is `demo` and `made-up-pass`.
- What every part means:

| Part | Meaning |
|---|---|
| `-u demo:made-up-pass` | user, a colon, password; curl base64-encodes `user:password` and sends `Authorization: Basic <that>` |
| `-H 'Authorization: Basic ZGVt...'` | the same header written by hand |
| `openssl base64` / `openssl base64 -d` | encode / decode base64 (the encoding of the header; `printf` instead of `echo` so that no newline is encoded) |
| `X-API-Key: ...` | the other common way: a key in a custom header, which is how the gateway of [doc 08 section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) authenticates callers |

- Example and output (real run):

```
# basic authentication: -u user:password makes curl send the header authorization: basic <base64 of user:password> (the password here is made up)
$ curl -sS -i http://127.0.0.1:20902/secret | head -4
HTTP/1.1 401 Unauthorized
Server: BaseHTTP/0.6 Python/3.13.18
Date: Tue, 29 Dec 2026 18:29:48 GMT
Content-Type: application/json

$ curl -sS -u demo:made-up-pass http://127.0.0.1:20902/secret
{"secret": "a made-up secret"}

$ printf 'demo:made-up-pass' | openssl base64
ZGVtbzptYWRlLXVwLXBhc3M=

$ curl -sS -H 'Authorization: Basic ZGVtbzptYWRlLXVwLXBhc3M=' http://127.0.0.1:20902/secret
{"secret": "a made-up secret"}
```

```
# base64 is an encoding, not encryption: anyone can reverse it
$ echo ZGVtbzptYWRlLXVwLXBhc3M= | openssl base64 -d; echo
demo:made-up-pass
```

```
# the gateway of doc 08 wants an api key in a header instead (the key is made up)
$ curl -sS -i http://127.0.0.1:20900/accounts | head -3
HTTP/1.1 401 Unauthorized
date: Tue, 29 Dec 2026 18:29:47 GMT
server: uvicorn

$ curl -sS -i http://127.0.0.1:20900/accounts -H 'X-API-Key: wrong' | head -1
HTTP/1.1 401 Unauthorized

$ curl -sS http://127.0.0.1:20900/accounts -H 'X-API-Key: key-made-up-test-value'
[]
```

**How to read this output:** without a login the server answers `401 Unauthorized`; with `-u` it answers with the secret. The header written by hand gives the same result, and `openssl base64` shows where the odd-looking text comes from; decoding it gives the password back, which is why **base64 is an encoding, not encryption**: anyone who sees the header can read the password (over plain HTTP, anyone on the network; so basic authentication is only acceptable inside HTTPS). The last three runs are the gateway of [doc 08](08%20microservices%20in%20practice_1.md): no key and a wrong key give 401, and the made-up key gives `[]`, an empty list of accounts (the list was still empty at that point of the run).
- Remember: never put a real password on a command line of a shared machine, because `ps` and the shell history show it ([doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).

### Connecting back

The simple version said `curl` is a browser without the window. The runs showed it: a plain call, the hidden status line and headers (`-i`, `-I`, `-v`), the choice of method and headers (`-X`, `-H`), three ways to send a body (`-d`, `--json`, `--data-binary`), a query string (`-G`) and two ways to log in (`-u` and a header with a key). The phone-call story fits: `-v` is the dial tone and the greeting. What is still missing is what happens when the call does not go well: the shop does not answer, answers slowly, or says "try later". That is the next section.
