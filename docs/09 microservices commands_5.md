# 09 — The commands behind the microservices docs, part 5 of 6: health checks, measuring latency, and following one request

Part 4 signed a request and read the logs. This part has three sections that finish the working day of a service debugger. [section 10](#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) asks "is it alive?" in four ways and shows what the answer does and does not prove. [section 11](#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99) asks "how fast is it, and what happens when ten people call at once?" with a small tool and the words p50, p95 and p99. [section 12](#12-following-one-request-through-the-gateway-and-three-services) asks "where did this one request go, and where did it fail?" and answers with a request id and the logs of all four services.

**Common questions about this part, and where each one is answered:**

- How do I check a service's health from outside, from inside the network, and through Docker? → [section 10](#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)
- Why does `curl -f` matter in a health check, and what exit code does a failing check give? → [section 10](#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)
- Why can the gateway say "ok" while a service behind it is dead? → [section 10](#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)
- What does `docker compose up -d --wait` do? → [section 10](#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows)
- What do p50, p95 and p99 mean, and why is the average not enough? → [section 11](#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)
- What happens to the numbers when I call ten at a time instead of one? → [section 11](#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)
- What does a frozen service do to the answers and the times? → [section 11](#11-measuring-latency-under-load-a-small-tool-p50-p95-and-p99)
- How do I follow one request through the gateway and three services? → [section 12](#12-following-one-request-through-the-gateway-and-three-services)
- What happens to the request id when the caller does not send one, or the call is rejected, or a service is down? → [section 12](#12-following-one-request-through-the-gateway-and-three-services)

---

## 10. Health checks: from the outside, from the inside, and what Docker knows

### Simple version

A **health check** is a tiny question that a service answers by itself: "are you alive?". It is asked by people (with `curl`), by Docker (every few seconds, from inside the container) and by scripts that must wait until a service is ready. Each way of asking has its own command, and each gives a yes or a no that a script can use through the exit code. But "alive" is a weak claim: a service can say "ok" while the service it depends on is dead. Knowing exactly what the check proves is part of knowing the command.

### Real-life example

A nurse at the door of a ward asks "are you awake?" and the patient answers "yes". That tells her the patient is awake. It does not tell her whether the patient can walk, or whether the patient's medicine has arrived from the pharmacy. A deeper check would be to ask the patient to stand up. The shallow check is quick and cheap, which is why it is asked all day; the deep check is asked less often, and costs more.

### Real-world use case

Orchestrators restart or remove an instance whose health check fails, and wait for a new instance to pass before they send traffic to it. In Docker this is the `HEALTHCHECK` of the image and the `healthy` word in `docker compose ps` ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)); in Kubernetes it is the liveness and readiness probes ([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)). Deployment scripts call a health URL after a release and fail the release if it does not come up. The commands below are those same checks, done by hand.

### Technical deep dive: proven for real

All runs use the four services of [section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down). Only the gateway publishes a port to the host; the other three are reached from inside the network.

**1. `curl -fsS -o /dev/null -w '%{http_code} in %{time_total}s\n' URL`: the health call from outside.**

- What it does: calls the health URL, prints the status and the time, and leaves an exit code that says whether the answer was a success.
- What every part means:

| Part | Meaning |
|---|---|
| `-f` | fail: a status of 400 or more becomes an exit code (22) instead of being printed as if it were fine ([section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)) |
| `-sS` | silent (no progress meter) but still print an error message when `curl` itself fails |
| `-o /dev/null` | throw the body away; a health check cares about the status |
| `-w '%{http_code} in %{time_total}s\n'` | after the transfer print the status and the total time; `\n` is the line break |
| `http://127.0.0.1:20900/healthz` | the gateway's health route, on the published port |
| `; echo "exit code $?"` | print the exit code of the previous command (`$?`) |

- Example and output (real run, then a call that fails):

```
# a health check call from the host: -f makes a failing status an exit code, -sS stays quiet but prints errors, -w prints the status
$ curl -fsS -o /dev/null -w '%{http_code} in %{time_total}s\n' http://127.0.0.1:20900/healthz; echo "exit code $?"
200 in 0.003574s
exit code 0

$ curl -fsS http://127.0.0.1:20900/nothing-here -H 'X-API-Key: key-made-up-test-value'; echo "exit code $?"
curl: (22) The requested URL returned error: 404
exit code 22
```

**How to read this output:** the first call answered `200` in 0.0036 seconds (3.6 milliseconds) and the exit code is 0. The second call asks for a path that does not exist; because of `-f`, `curl` prints one line, `The requested URL returned error: 404`, and exits with 22. Without `-f` the exit code would have been 0 even for the 404, and a script that tests only the exit code would have thought the service healthy.
- Remember: for a health check always use `-f` (or test `%{http_code}`) and always set `--max-time` ([section 4](09%20microservices%20commands_2.md#4-curl-when-things-go-wrong-time-limits-exit-codes-and-retries)), so that a service that accepts the connection and then says nothing does not hang your script.

**2. A health call from inside the network.**

- What it does: asks every service for its `/healthz` from the transfers container. The images have no `curl` ([section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)), so Python does the call.
- What every part means:

| Part | Meaning |
|---|---|
| `for s in accounts notifications transfers gateway; do ...; done` | repeat for each service name |
| `docker compose exec -T transfers` | run the command inside the running transfers container, with no terminal |
| `python3 -c "..."` | run the Python code in the quotes |
| `urllib.request.urlopen('http://$s:8000/healthz', timeout=2)` | an HTTP GET to the service name `$s` (the shell inserts the name, because the text is in double quotes); `8000` is the port inside the network; `timeout=2` gives up after 2 seconds |
| `.read().decode()` and `print(...)` | read the body bytes and print them as text |

- Example and output (real run):

```
# the services that have no published port are checked from inside, here from the transfers container, with python because curl is not in the image
$ for s in accounts notifications transfers gateway; do docker compose exec -T transfers python3 -c "import urllib.request; print(urllib.request.urlopen('http://$s:8000/healthz', timeout=2).read().decode())"; done
{"status":"ok","service":"accounts"}
{"status":"ok","service":"notifications"}
{"status":"ok","service":"transfers"}
{"status":"ok","service":"gateway","routes":["accounts","notifications","transfers"]}
```

**How to read this output:** four answers in the same JSON shape, each with `status` and the service name. The gateway's answer also lists its routes. This proves two things: each service is up, and the name of each one resolves and its port 8000 accepts a call **from another container**. That second proof is the one that a call from the host cannot give you ([section 7](09%20microservices%20commands_3.md#7-names-and-ports-who-is-on-the-network-does-a-name-resolve-is-a-port-open)).

**3. `docker inspect --format ...`: what Docker knows.**

- What it does: reads the health state that the engine itself keeps, because the image declares a `HEALTHCHECK` ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)).
- What every part means:

| Part | Meaning |
|---|---|
| `docker inspect NAME` | print everything the engine knows about the container, as JSON |
| `--format '{{.Name}} {{.State.Health.Status}} failing={{.State.Health.FailingStreak}}'` | a Go template: print the name, the health status (`starting`, `healthy` or `unhealthy`) and how many checks in a row have failed |
| `{{json .State.Health.Log}}` | the last results of the check, as JSON |
| `{{json .Config.Healthcheck}}` | the health check that the image defines |
| `\| jq -c '.[-1] \| {ExitCode, Output}'` | keep the last element of the list and two of its fields |
| `\| jq -c .` | print the JSON compactly on one line |

- Example and output (real run):

```
# what docker itself knows: the health check of the image (python, every 5 seconds) and its last result
$ for c in accounts notifications transfers gateway; do docker inspect --format '{{.Name}} {{.State.Health.Status}} failing={{.State.Health.FailingStreak}}' d09-accounts-$c-1; done
/d09-accounts-accounts-1 healthy failing=0
/d09-accounts-notifications-1 healthy failing=0
/d09-accounts-transfers-1 healthy failing=0
/d09-accounts-gateway-1 healthy failing=0

$ docker inspect --format '{{json .State.Health.Log}}' d09-accounts-accounts-1 | jq -c '.[-1] | {ExitCode, Output}'
{"ExitCode":0,"Output":""}

$ docker inspect --format '{{json .Config.Healthcheck}}' d09-accounts-accounts-1 | jq -c .
{"Test":["CMD","python3","-c","import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"],"Interval":5000000000,"Timeout":3000000000,"StartPeriod":5000000000,"Retries":3}
```

**How to read this output:** all four containers are `healthy` with a failing streak of 0. The last check result has exit code 0 and no output. The health check definition shows what Docker runs: a Python one-liner that calls the service's own `/healthz` on `127.0.0.1:8000`, every 5 seconds (`Interval` is in nanoseconds: 5000000000 is 5 seconds), giving up after 3 seconds, after a start period of 5 seconds in which failures do not count, and calling the container unhealthy after 3 failures in a row (`Retries`). This is why the logs of [section 9](09%20microservices%20commands_4.md#9-reading-the-logs-of-several-services) are full of `GET /healthz` lines from `127.0.0.1`: the check runs inside the container.
- Remember: the `HEALTHCHECK` runs **inside** the container, so it proves only that the service answers itself. It says nothing about the network between containers.

**4. `wait_healthy.sh`: wait until a URL answers, or give up.**

- What it does: asks a URL once per second until it answers with a success status, then prints how long it took; after the limit it prints a message and exits with 1. The script is shown in full in [section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full).
- What every part means:

| Part | Meaning |
|---|---|
| `wait_healthy.sh URL 10` | the URL to ask and the maximum number of seconds to wait (30 if omitted) |
| `until curl -fsS --max-time 2 -o /dev/null URL; do ...; done` | repeat the body until the `curl` call succeeds; `-f` makes a bad status a failure, `--max-time 2` stops a hanging call |
| `sleep 1` | wait one second between tries |
| `exit 1` | give up with a failing exit code, so that a calling script or a pipeline step fails |

- Example and output (real run, one URL that works and one that does not):

```
# a wait script: poll a url until it answers 2xx or give up (shown in full in the files section)
$ /tmp/d09-work/wait_healthy.sh http://127.0.0.1:20900/healthz 10; echo "exit code $?"
healthy after 0 s: http://127.0.0.1:20900/healthz
exit code 0

$ /tmp/d09-work/wait_healthy.sh http://127.0.0.1:20999/healthz 3; echo "exit code $?"
not healthy after 3 s: http://127.0.0.1:20999/healthz
exit code 1
```

**How to read this output:** the gateway answered on the first try, so the wait was 0 seconds and the exit code 0. Port 20999 has nothing behind it; after 3 seconds the script printed `not healthy after 3 s` and exited with 1. A deploy script uses exactly this: start the service, run `wait_healthy.sh`, and stop the release if the exit code is not 0.

**5. `docker compose up -d --wait`: start and wait in one command.**

- What it does: starts the services that are not running, and does not return until every service that has a health check is `healthy` (it fails if one becomes unhealthy).
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose up -d` | create and start the services in the background ([section 6](09%20microservices%20commands_3.md#6-the-compose-project-of-four-services-up-ps-exec-down)) |
| `--wait` | wait for the services to be running and healthy before returning |
| `> /dev/null 2>&1` | throw away the progress lines; only the exit code matters here |
| `echo "exit code $?"` | print the exit code |

- Example and output (real run; the project was already up, so nothing was created):

```
# up -d --wait: return only when every service with a health check is healthy (nothing changes here, the project is already up), then show the exit code
$ docker compose up -d --wait > /dev/null 2>&1; echo "exit code $?"
exit code 0

# the status column now says healthy for all four
$ docker compose ps --format 'table {{.Service}}\t{{.Status}}'
SERVICE         STATUS
accounts        Up 19 minutes (healthy)
gateway         Up 18 minutes (healthy)
notifications   Up 19 minutes (healthy)
transfers       Up 18 minutes (healthy)
```

**How to read this output:** the exit code is 0 and all four services show `(healthy)` in the status column. `--wait` is the short form of the script in block 4: it uses the health check of the image instead of an URL you choose. If you have no `HEALTHCHECK` in the image or the Compose file, `--wait` waits only for the container to be running.

**6. What "healthy" does not tell you: pausing a service.**

- What it does: `docker compose pause SERVICE` freezes all processes of the container (it keeps its memory and its network name, but does nothing), which is a clean way to simulate a hung dependency without stopping anything.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose pause accounts` / `unpause accounts` | freeze and thaw the accounts service |
| `docker compose ps --format 'table {{.Service}}\t{{.Status}}'` | the status of each service, as a table of two columns |
| `curl ... --max-time 12 .../accounts/1` | ask the gateway for an account, but never wait longer than 12 seconds |
| `-w '%{http_code}\n'` | print the status |
| `curl -fsS .../healthz \| jq -c .status` | the gateway's own health, reduced to one word |

- Example and output (real run):

```
# make a service unhealthy on purpose: pause the accounts container (frozen, so its health check cannot answer), wait for three failed checks
$ docker compose pause accounts
 Container d09-accounts-accounts-1 Paused 

$ docker inspect --format '{{.Name}} {{.State.Health.Status}} failing={{.State.Health.FailingStreak}}' d09-accounts-accounts-1
/d09-accounts-accounts-1 unhealthy failing=0

$ docker compose ps --format 'table {{.Service}}\t{{.Status}}'
SERVICE         STATUS
accounts        Up 2 minutes (Paused)
gateway         Up 2 minutes (healthy)
notifications   Up 2 minutes (healthy)
transfers       Up 2 minutes (healthy)

$ curl -sS -o /dev/null -w '%{http_code}\n' --max-time 12 http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value'
504

$ curl -fsS http://127.0.0.1:20900/healthz | jq -c .status
"ok"

# the gateway's own health check says ok although accounts is down: it only checks itself. a deeper check would call its dependencies
$ docker compose unpause accounts
 Container d09-accounts-accounts-1 Unpaused 

$ docker inspect --format '{{.Name}} {{.State.Health.Status}} failing={{.State.Health.FailingStreak}}' d09-accounts-accounts-1
/d09-accounts-accounts-1 healthy failing=0
```

**How to read this output:** after `pause`, Docker's own view of the accounts container says `unhealthy` (the check inside could not run), yet it reads `failing=0`, a number I did not look into further; the `ps` table, on the other hand, shows `Up 2 minutes (Paused)` for accounts and `healthy` for the three others. The gateway answers a read of an account with `504` (it waited for the frozen service and gave up), but the gateway's **own** health route still answers `"ok"`: its check asks only whether the gateway process is alive, not whether the services it depends on are. A deeper check, called a readiness check, would call those services too. The last two commands thaw the service, and its health returns to `healthy` with a streak of 0.
- Remember: a green health check proves that one process answers. To prove that the path works, make a real call through the gateway ([section 12](#12-following-one-request-through-the-gateway-and-three-services)), and decide deliberately whether a health route should check its dependencies. If it does, a small outage in a dependency can make every instance look dead at once.

### Connecting back

The simple version said there are several ways to ask "are you alive?", each with a command, and that "alive" is a weak claim. The runs showed the four ways (`curl -f` from outside, `python3` from inside, `docker inspect` for what the engine knows, `wait_healthy.sh` and `up --wait` for scripts) and the weak claim: the gateway was `ok` while a service behind it was frozen. The nurse story holds: asking "are you awake?" is cheap and frequent; standing up is the real test.

---

## 11. Measuring latency under load: a small tool, p50, p95 and p99

### Simple version

To know how fast a service is, you do not call it once; you call it many times and look at the spread of the times. Then you call it with several callers at once, because real services never get their calls one at a time. The result is described with **percentiles**: p50 is the time that half of the calls beat (the middle one), p95 is the time that 95 of 100 calls beat, p99 the time 99 of 100 beat. The **average** hides the slow calls; p99 and the maximum show them.

### Real-life example

A bus line says "the trip takes 25 minutes on average". Most days it is 20 minutes, one day in twenty a road is closed and it takes 50 minutes. Someone who has a train to catch does not care about the average: they care about the bad day. p50 is the usual trip, p95 is the bad day that comes one day in twenty, and the maximum is the worst day of the year.

### Real-world use case

Teams write their promises as percentiles: "p99 of the transfer call is under 300 ms". Before a release they run a load tool (`ab`, `wrk`, `hey`, `k6`, `locust` are the famous ones; none is installed here) against a test copy, to see that the numbers did not get worse. A small script like the one in this section is enough to see the shape: how latency grows with the number of simultaneous callers, and what happens when a dependency is down ([doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)).

### Technical deep dive: proven for real

The tool is `loadtest.py`, a script of 54 lines that uses only the Python standard library; it is shown in full, with every line explained, in [section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full). It sends N requests with C worker threads, measures each request with `time.perf_counter()`, then prints the minimum, average, p50, p95, p99 and maximum, and counts the statuses. The percentile rule it uses is the **nearest rank** rule: sort the times, take the value at position `ceil(p/100 × N)`. For N = 200, p95 is the 190th value; for N = 6, p95 and p99 both land on the 6th value, the maximum.

![what loadtest.py measured: p50, p95, p99 and max for four cases](../diagrams/doc09_latency.png)

**How to read this diagram:** each group of four bars is one run of the tool, with the shades from light to dark meaning p50, p95, p99 and max (the numbers are written next to the bars). The two top groups are the cheapest call, the gateway's own health check; the two bottom groups are a real read that goes through the gateway to the accounts service. Within each pair, the first group is one caller at a time, the second ten at once. Two things are visible: ten callers at once make every percentile bigger (the work is shared, and calls wait for each other), and within a group the bars grow to the right, so the slow end is several times the middle. The red sentence under the chart is the frozen-service run of block 3 below, whose bars would not fit.

**1. `loadtest.py URL -n N -c C`: one caller, then ten.**

- What it does: sends N requests to the URL, C at a time, and prints a summary.
- What every part means:

| Part | Meaning |
|---|---|
| `python3 loadtest.py` | run the script |
| `http://127.0.0.1:20900/healthz` | the URL to call: the cheapest route of the gateway |
| `-n 200` | 200 requests in total |
| `-c 1` / `-c 10` | the concurrency: 1 or 10 requests in flight at the same time |
| `requests ... concurrency ...` | echoes the settings |
| `wall time` and `throughput` | how long the whole run took, and requests divided by that time |
| `statuses 200:200` | how many answers had each status (`200:200` means 200 answers with status 200) |
| `latency ms min avg p50 p95 p99 max` | the distribution of the time of each request, in milliseconds |

- Example and output (real run):

```
# one request at a time against the cheapest call, the gateway's own health check
$ python3 /tmp/d09-work/loadtest.py http://127.0.0.1:20900/healthz -n 200 -c 1
url          http://127.0.0.1:20900/healthz
requests     200   concurrency 1
wall time    0.57 s   throughput 350.4 requests/s
statuses     200:200
latency ms   min 1.6  avg 2.8  p50 2.3  p95 5.7  p99 8.4  max 39.8

# ten at a time
$ python3 /tmp/d09-work/loadtest.py http://127.0.0.1:20900/healthz -n 500 -c 10
url          http://127.0.0.1:20900/healthz
requests     500   concurrency 10
wall time    0.69 s   throughput 721.4 requests/s
statuses     200:500
latency ms   min 3.2  avg 13.4  p50 13.1  p95 19.7  p99 24.0  max 43.9
```

**How to read this output:** with one caller, the typical request took 2.3 ms (p50), 5 in 100 took more than 5.7 ms (p95) and the slowest took 39.8 ms. With ten callers the throughput doubled (350 to 721 requests per second) but each request now takes longer: p50 is 13.1 ms. This is the rule of thumb known as **Little's law**: the number of requests in flight is about the throughput multiplied by the time each takes. Check: 721.4 requests/s × 0.0134 s is 9.7, close to the 10 callers; 350.4 × 0.0028 is 0.98, close to 1. The services and the tool share two CPU cores on this machine, so the numbers describe this machine only; do not compare them with any other.
- Remember: concurrency raises throughput only until the service is busy; after that the same work is just shared out, and every request waits longer.

**2. A real read, and a cross-check with `curl`.**

- What it does: the same tool against `/accounts/1`, which crosses two hops (gateway, then accounts), with the API key header; then five calls by `curl` to see the same quantity with another tool.
- What every part means:

| Part | Meaning |
|---|---|
| `-H 'X-API-Key: key-made-up-test-value'` | one extra request header, as in `curl -H`; the option can be repeated |
| `for i in 1 2 3 4 5; do curl ...; done` | five calls in a row |
| `-s -o /dev/null -w '%{time_total} '` | quiet, no body, print only the total time and a space (no newline) |
| `echo` | the final line break |

- Example and output (real run):

```
# a real read that crosses two hops (gateway, then accounts), with the api key header
$ python3 /tmp/d09-work/loadtest.py http://127.0.0.1:20900/accounts/1 -n 200 -c 1 -H 'X-API-Key: key-made-up-test-value'
url          http://127.0.0.1:20900/accounts/1
requests     200   concurrency 1
wall time    1.26 s   throughput 159.2 requests/s
statuses     200:200
latency ms   min 5.1  avg 6.2  p50 6.1  p95 7.3  p99 8.8  max 23.8

$ python3 /tmp/d09-work/loadtest.py http://127.0.0.1:20900/accounts/1 -n 500 -c 10 -H 'X-API-Key: key-made-up-test-value'
url          http://127.0.0.1:20900/accounts/1
requests     500   concurrency 10
wall time    2.31 s   throughput 216.7 requests/s
statuses     200:500
latency ms   min 15.4  avg 45.6  p50 44.6  p95 66.1  p99 78.7  max 90.2

# a cross-check with curl itself: five calls, total time of each
$ for i in 1 2 3 4 5; do curl -s -o /dev/null -w '%{time_total} ' http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value'; done; echo
0.008466 0.010295 0.007564 0.007385 0.006692 
```

**How to read this output:** one caller: p50 6.1 ms, p99 8.8 ms, 159 requests per second. Ten callers: p50 44.6 ms and p99 78.7 ms, and the throughput rose only from 159 to 217 requests per second, much less than the tenfold more callers would suggest: the two services are the limit, and the extra callers only queue. The `curl` cross-check gives 6.7 to 10.3 ms for single calls, the same order as the tool's 6.1 ms p50; the two clients are different programs (each `curl` is a new process and opens a new connection), so I do not expect them to agree to the decimal, and I have not tried to explain the small difference. The check that matters is that two tools agree on the size of the number.
- Remember: report the percentile **and** the concurrency. "p95 is 66 ms" means nothing until you say how many callers there were.

**3. The same load against a frozen service.**

- What it does: freezes the accounts container, then calls the gateway for an account six times, three at a time, with a longer client timeout so that the tool does not give up before the gateway does.
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose pause accounts` / `unpause accounts` | freeze and thaw the downstream service |
| `-n 6 -c 3` | six requests, three at a time |
| `--timeout 20` | the tool waits up to 20 seconds for each answer (the default is 5) |
| the last run with `-n 50 -c 5` | after the thaw, to prove that everything is back to normal |

- Example and output (real run):

```
# the same load while accounts is frozen: the statuses and the time change completely
$ docker compose pause accounts
 Container d09-accounts-accounts-1 Paused 

$ python3 /tmp/d09-work/loadtest.py http://127.0.0.1:20900/accounts/1 -n 6 -c 3 --timeout 20 -H 'X-API-Key: key-made-up-test-value'
url          http://127.0.0.1:20900/accounts/1
requests     6   concurrency 3
wall time    5.04 s   throughput 1.2 requests/s
statuses     503:6
latency ms   min 3.2  avg 2319.7  p50 4.2  p95 5022.9  p99 5022.9  max 5022.9

$ docker compose unpause accounts
 Container d09-accounts-accounts-1 Unpaused 

$ python3 /tmp/d09-work/loadtest.py http://127.0.0.1:20900/accounts/1 -n 50 -c 5 -H 'X-API-Key: key-made-up-test-value'
url          http://127.0.0.1:20900/accounts/1
requests     50   concurrency 5
wall time    0.24 s   throughput 206.3 requests/s
statuses     200:50
latency ms   min 10.6  avg 22.6  p50 19.1  p95 50.7  p99 66.7  max 66.7
```

**How to read this output:** every one of the six requests got `503`, not 504: the gateway's circuit breaker opened during the run, and an open breaker refuses calls at once instead of waiting ([doc 08 section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker)). The numbers show two groups: the median is 4.2 ms (a refusal is cheap), but the p95, p99 and maximum are all 5022.9 ms. With only six requests the nearest-rank p95 and p99 are both the sixth value, the maximum, so three numbers repeat. The average, 2319.7 ms, describes no request at all: not one call took anything near it. After the thaw, 50 requests at concurrency 5 are all `200` again with p50 19.1 ms. The gateway's own log explains the two groups:

```
# the gateway logs every move of its circuit breaker: after the load run of this section, read those lines
$ docker compose logs --no-log-prefix gateway | grep 'event=breaker' | cut -c1-110
18:34:13.847 service=gateway cid=cba37decbe16 event=breaker target=accounts state=closed->open
18:34:21.944 service=gateway cid=44f2dfda770c event=breaker target=accounts state=open->half_open
18:34:21.955 service=gateway cid=ca6f98944989 event=breaker target=accounts state=half_open->closed

# how many requests the open breaker refused at once, and how long the refused ones took at the gateway (ms=)
$ docker compose logs --no-log-prefix gateway | grep 'event=request' | grep 'status=503' | sed -E 's/.* ms=//' | sort -n | tr '\n' ' '; echo
1.1 1.4 1.5 4171.4 4678.0 5005.6 
```

**How to read this output:** the first command lists the three moves of the breaker, with their times. At 18:34:13 it went from `closed` to `open`; the setting is five failed attempts in a row (`BREAKER_FAILURES: "5"` in `compose.yaml`, counted since the last success), and three of those had been spent by the slow call of [section 10](#10-health-checks-from-the-outside-from-the-inside-and-what-docker-knows) just before. The first three requests of the run had started at the same moment and each waited for timeouts of about 2 seconds, which is the 4.2 to 5.0 seconds in the second command (these are the gateway's own times, the three biggest numbers). The three others arrived after the breaker opened and were refused in about a millisecond each (1.1, 1.4 and 1.5). Eight seconds later, when the load of the last run began, the breaker let one trial call through (`half_open`), the accounts service answered, and the breaker closed.
- Remember: the average of a bimodal set is a number nobody experienced. Look at the percentiles and the status counts together.

### Connecting back

The simple version said you call many times, then with several callers, and describe the spread with percentiles. The runs did that: one caller and ten, the cheap health call and the real two-hop read, and a frozen service. Little's law linked the three numbers (throughput, latency, concurrency), the `curl` loop confirmed the size of the tool's numbers, and the frozen run was the bus story's closed road: the median was fine and the tail was five seconds long.

---

## 12. Following one request through the gateway and three services

### Simple version

A request that goes through four services leaves a line in each service's log, and the four logs are separate. To read them as one story you need a label that every line of one request carries: the **request id**, also called the correlation id. The gateway creates the id (or accepts the caller's), passes it in a header to every service it calls, and every service writes it in every log line. Then one `grep` on that id, sorted by time, gives the whole journey.

### Real-life example

A parcel with a tracking number. The number is printed on the label when the parcel is accepted, and every depot scans it. When the parcel is late, you do not ask each depot "did you see a brown box?"; you ask the system for everything scanned under the one number, in time order, and the stop where it sits is the problem.

### Real-world use case

Every large service system does this, with more tools around it. The id travels in a header (`X-Request-ID`, `X-Correlation-ID`, or the `traceparent` header of the OpenTelemetry standard) and a log system or a tracing system (Jaeger, Zipkin, Grafana Tempo) shows the whole path as a timeline. The idea, and the first debugging step, are the ones done here by hand ([doc 07 section 9](07%20microservices%20fundamentals_4.md#9-observability-logs-metrics-traces-and-the-correlation-id), [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)): ask the user for the id of the failing request (it is in the reply header), then read everything under it.

### Technical deep dive: proven for real

The gateway of [doc 08](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) reads the header `X-Correlation-ID` if the caller sent one, makes a new 12-character id if not, forwards it to every service it calls, and returns it in the reply. Every service logs `cid=<id>` on every line.

![one request id through the gateway, the transfers service, accounts and notifications, and how trace.sh puts the logs back together](../diagrams/doc09_correlation_trace.png)

**How to read this diagram:** at the top, the blue box is the caller sending `X-Correlation-ID: d09-trace-0001`. The arrows go to the gateway (amber), to the transfers service (purple) and from it to accounts and notifications (green); each box says how many log lines that service wrote for this one request (2, 7, 4 and 2: 15 in all). The grey box at the bottom is the command that puts the lines back together, `docker compose logs --no-log-prefix | grep cid=... | sort`, with six of the 15 sorted lines as a sample. Notice that the last line in the sample is the gateway's: a service writes its `request` line when it has finished, so the caller's line comes after the lines of the services it called.

**1. A transfer with an id chosen by the caller.**

- What it does: makes a transfer of 2500 cents (25.00) from account 1 to account 2 through the gateway, with the id `d09-trace-0001`, and prints only the lines that matter.
- What every part means:

| Part | Meaning |
|---|---|
| `curl -sS -i -X POST http://127.0.0.1:20900/transfers` | send a POST; `-i` includes the status line and headers in the output |
| `-H 'X-API-Key: key-made-up-test-value'` | the gateway's API key (made up) |
| `-H 'Content-Type: application/json'` | tells the service the body is JSON |
| `-H 'X-Correlation-ID: d09-trace-0001'` | the request id, chosen by the caller (a real caller would leave it out, see block 3) |
| `-H 'Idempotency-Key: d09-idem-0001'` | a key that makes a repeat of this write safe, so a retry cannot move the money twice ([doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads)) |
| `-d '{"from_account_id":1,...}'` | the body |
| `\| grep -E '^HTTP\|^x-correlation-id\|^\{'` | keep the status line, the id header and the line that starts with `{` (the JSON body) |
| `trace.sh d09-trace-0001` | the script of block 2 |

- Example and output (real run):

```
# a transfer through the gateway, with a correlation id chosen by the caller (and an idempotency key, so that a retry could never move the money twice)
$ curl -sS -i -X POST http://127.0.0.1:20900/transfers -H 'X-API-Key: key-made-up-test-value' -H 'Content-Type: application/json' -H 'X-Correlation-ID: d09-trace-0001' -H 'Idempotency-Key: d09-idem-0001' -d '{"from_account_id":1,"to_account_id":2,"amount_cents":2500}' | grep -E '^HTTP|^x-correlation-id|^\{' 
HTTP/1.1 201 Created
x-correlation-id: d09-trace-0001
{"id":"90f3ecfa1c","from_id":1,"to_id":2,"amount_cents":2500,"state":"COMPLETED","reason":null,"correlation_id":"d09-trace-0001"}

# the trace: every log line of that id from all four services, in time order, then how many lines each service wrote
$ /tmp/d09-work/trace.sh d09-trace-0001
18:32:19.449 service=transfers cid=d09-trace-0001 event=transfer_state transfer_id=90f3ecfa1c state=PENDING reason=-
18:32:19.466 service=accounts cid=d09-trace-0001 event=moved kind=debit account=1 amount_cents=2500 transfer_id=90f3ecfa1c
18:32:19.467 service=accounts cid=d09-trace-0001 event=request method=POST path=/accounts/1/debit status=200 ms=4.0
18:32:19.469 service=transfers cid=d09-trace-0001 event=call target=accounts method=POST path=/accounts/1/debit attempt=1 outcome=ok ms=19
18:32:19.470 service=transfers cid=d09-trace-0001 event=transfer_state transfer_id=90f3ecfa1c state=DEBITED reason=-
18:32:19.473 service=accounts cid=d09-trace-0001 event=moved kind=credit account=2 amount_cents=2500 transfer_id=90f3ecfa1c
18:32:19.474 service=accounts cid=d09-trace-0001 event=request method=POST path=/accounts/2/credit status=200 ms=2.8
18:32:19.476 service=transfers cid=d09-trace-0001 event=call target=accounts method=POST path=/accounts/2/credit attempt=1 outcome=ok ms=5
18:32:19.477 service=transfers cid=d09-trace-0001 event=transfer_state transfer_id=90f3ecfa1c state=COMPLETED reason=-
18:32:19.485 service=notifications cid=d09-trace-0001 event=request method=POST path=/events status=200 ms=5.7
18:32:19.485 service=notifications cid=d09-trace-0001 event=stored event_id=90f3ecfa1c:COMPLETED transfer_id=90f3ecfa1c
18:32:19.486 service=transfers cid=d09-trace-0001 event=call target=notifications method=POST path=/events attempt=1 outcome=ok ms=9
18:32:19.488 service=transfers cid=d09-trace-0001 event=request method=POST path=/transfers status=201 ms=42.0
18:32:19.489 service=gateway cid=d09-trace-0001 event=call target=transfers method=POST path=/transfers attempt=1 outcome=ok ms=46
18:32:19.490 service=gateway cid=d09-trace-0001 event=request method=POST path=/transfers status=201 ms=47.3
--- lines per service
      7 transfers
      4 accounts
      2 notifications
      2 gateway
```

**How to read this output:** the reply is `201 Created` with the same id in the `x-correlation-id` header, and a JSON body with `state: COMPLETED`. The trace has 15 lines in time order. Read them as a story: the transfers service records `PENDING`; accounts debits account 1 (a call that accounts logs as 4.0 ms and transfers sees as 19 ms: the first call between two services also pays for opening the connection); transfers records `DEBITED`; accounts credits account 2; transfers records `COMPLETED`; transfers sends an event to notifications, which stores it; transfers answers the gateway (42.0 ms), and the gateway answers the caller (47.3 ms). The last section of the output counts the lines per service: 7, 4, 2 and 2.
- Remember: the id is the only thing that ties these 15 lines together. A service that forgets to log it, or a hop that forgets to pass the header, makes a hole in the story.

**2. `trace.sh ID`: the pipeline behind it.**

- What it does: collects the lines of one id from all the services, sorts them and counts them per service. The script is shown in full in [section 13](09%20microservices%20commands_6.md#13-every-helper-file-in-full).
- What every part means:

| Part | Meaning |
|---|---|
| `docker compose -p "$project" logs --no-log-prefix` | all logs of the project, with the service prefix removed (the lines carry `service=` themselves) |
| `2>/dev/null` | hide the progress messages of Compose |
| `\| grep "cid=$id"` | keep the lines of this id |
| `\| sort` | sort by text, which for lines that start with `HH:MM:SS.mmm` means by time (within one day) |
| `sed -E 's/.* service=([a-z]+) .*/\1/'` | reduce each line to its service name |
| `\| sort \| uniq -c \| sort -rn` | count each name, largest count first |

- Example and output: the second part of the run above, `--- lines per service` and the four counts.

**How to read this output:** the counts are the same as in the diagram: transfers wrote the most (7) because it also records the state of the transfer. If the count of a service is 0 where you expected lines, that service never saw the request.
- Remember: sorting by the first text works only when all the lines start with a time in the same format and the same time zone, as here. With logs that start differently, use the timestamps of `docker compose logs -t`.

**3. No id, and a rejected call.**

- What it does: shows what the gateway does when the caller sends no id, and that a rejected call still has an id.
- What every part means:

| Part | Meaning |
|---|---|
| `curl -sS -i URL -H 'X-API-Key: ...'` | a GET with the key and with no id header |
| `\| grep -i -E '^HTTP\|^x-correlation-id'` | keep the status line and the header; `-i` ignores case, because HTTP header names can come in any case |
| `-H 'X-API-Key: wrong'` | a wrong key: the gateway must refuse |

- Example and output (real run):

```
# a call with no id: the gateway makes one and returns it in the reply header
$ curl -sS -i http://127.0.0.1:20900/accounts/2 -H 'X-API-Key: key-made-up-test-value' | grep -i -E '^HTTP|^x-correlation-id'
HTTP/1.1 200 OK
x-correlation-id: 26a017fcd719

# a rejected call keeps its id too
$ curl -sS -i http://127.0.0.1:20900/accounts/2 -H 'X-API-Key: wrong' -H 'X-Correlation-ID: d09-trace-0002' | grep -i -E '^HTTP|^x-correlation-id'
HTTP/1.1 401 Unauthorized
x-correlation-id: d09-trace-0002

$ /tmp/d09-work/trace.sh d09-trace-0002
18:32:19.678 service=gateway cid=d09-trace-0002 event=rejected reason=bad or missing api key
18:32:19.678 service=gateway cid=d09-trace-0002 event=request method=GET path=/accounts/2 status=401 ms=0.7
--- lines per service
      2 gateway
```

**How to read this output:** with no id the gateway made one (`26a017fcd719`, 12 hex characters) and returned it, so a user who complains can read the id from the reply. A call with a wrong key gets `401 Unauthorized`, and still carries its id; the trace has two lines, both from the gateway: it logged `event=rejected reason=bad or missing api key` and then the `request` line with `status=401`. The other services have no line: the gateway refused the request before calling them, which is itself the answer to "did it reach the transfers service?".

**4. A failure, traced: pausing a service and reading what each hop did.**

- What it does: freezes the accounts service, calls the gateway for an account with an id, and reads the trace.
- What every part means:

| Part | Meaning |
|---|---|
| `curl -sS -i --max-time 15 -w '\n  total %{time_total}s\n'` | a call with a 15-second limit, and the total time printed at the end |
| `\| grep -i -E '^HTTP\|^x-correlation-id\|total\|error'` | keep the status, the id, the total line and the JSON error line |
| `docker compose pause accounts` | freeze the accounts container |
| `event=retry_wait ... seconds=0.37` | a pause chosen at random between 0 and a maximum, before the next attempt (backoff with jitter) |

- Example and output (real run):

```
# a failure traced: pause the accounts container, call through the gateway with an id, read what each hop did (the gateway waits 2 seconds per attempt and tries up to 3 times for a read)
$ docker compose pause accounts
 Container d09-accounts-accounts-1 Paused 

$ curl -sS -i --max-time 15 -w '\n  total %{time_total}s\n' http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value' -H 'X-Correlation-ID: d09-trace-0003' | grep -i -E '^HTTP|^x-correlation-id|total|error'
HTTP/1.1 504 Gateway Timeout
x-correlation-id: d09-trace-0003
{"error":"timeout","service":"accounts"}
  total 6.899700s

$ /tmp/d09-work/trace.sh d09-trace-0003
18:32:26.929 service=gateway cid=d09-trace-0003 event=call target=accounts method=GET path=/accounts/1 attempt=1 outcome=timeout ms=2002
18:32:26.929 service=gateway cid=d09-trace-0003 event=retry_wait target=accounts seconds=0.37
18:32:29.305 service=gateway cid=d09-trace-0003 event=call target=accounts method=GET path=/accounts/1 attempt=2 outcome=timeout ms=2003
18:32:29.305 service=gateway cid=d09-trace-0003 event=retry_wait target=accounts seconds=0.51
18:32:31.819 service=gateway cid=d09-trace-0003 event=call target=accounts method=GET path=/accounts/1 attempt=3 outcome=timeout ms=2004
18:32:31.819 service=gateway cid=d09-trace-0003 event=upstream_failed target=accounts kind=timeout
18:32:31.820 service=gateway cid=d09-trace-0003 event=request method=GET path=/accounts/1 status=504 ms=6894.7
--- lines per service
      7 gateway

$ docker compose unpause accounts
 Container d09-accounts-accounts-1 Unpaused 

# after the unpause the same call works again, and its trace is short
$ curl -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:20900/accounts/1 -H 'X-API-Key: key-made-up-test-value' -H 'X-Correlation-ID: d09-trace-0004'
200
```

**How to read this output:** the gateway answered `504 Gateway Timeout`, with the id, after 6.9 seconds. The trace has seven lines, all from the gateway, and they read like a diary of the wait: attempt 1 timed out after 2002 ms, then it waited 0.37 seconds, attempt 2 timed out after 2003 ms, waited 0.51 seconds, attempt 3 timed out after 2004 ms, and then `upstream_failed ... kind=timeout`. The final `request` line says `ms=6894.7`. Adding up gives 2.002 + 0.37 + 2.003 + 0.51 + 2.004 = 6.889 seconds, matching the 6.9 that `curl` measured. No accounts line exists for the id, because accounts was frozen and wrote nothing: **the absence of lines from a service is the finding**. After `unpause` a call with a new id (`d09-trace-0004`) answered 200.
- Remember: a tracing session has three questions in order: which service wrote the last line, how long did each hop take, and which service has no lines at all. The answers point at the failing service in the first minute.

### Connecting back

The simple version said one label on every line turns four logs into one story. The runs did that for a success (15 lines, four services), for a call that carries no id (the gateway makes one), for a rejection (two lines, one service) and for a failure (seven lines, and an absent service). The parcel-number story fits all four: the number is on the label, every depot scans it, and the stop where it sits, or the depot with no scan, is the answer. The last part prints every helper file in full, explains how the output was captured, and gives the questions.
