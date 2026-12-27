# 09 — Pods, ReplicaSets and Deployments, part 4 of 6: probes

[Part 3](09%20pods%20and%20deployments_3.md) paced a rolling update with `maxSurge` and `maxUnavailable` and said it depends on an honest readiness probe. This part is that probe, and its two relatives. Kubernetes cannot look inside a program, so it **asks** it three different questions (startup, readiness, liveness), each with a different consequence. The part runs real HTTP requests against the Accounts API for each kind of failure, a real Docker health check, and then works the **timeline of a failure** out in numbers for the probes of the Accounts API Deployment ([part 5](09%20pods%20and%20deployments_5.md) shows the whole file).

**Common questions about this part, and where each one is answered:**

- What is the difference between liveness, readiness and startup probes? → [section 7](#7-probes-liveness-readiness-and-startup)
- What are the default numbers (`periodSeconds`, `timeoutSeconds`, `failureThreshold`)? → [section 7](#7-probes-liveness-readiness-and-startup)
- Why does the Accounts API use `/docs` for its probes, and what does a wrong path do? → [section 7](#7-probes-liveness-readiness-and-startup)
- When exactly does the kubelet stop sending traffic, and when does it restart the container (a timeline with numbers)? → [section 7](#7-probes-liveness-readiness-and-startup)
- Why can a liveness probe without a startup probe kill a healthy app? → [section 7](#7-probes-liveness-readiness-and-startup)
- Does a failing Docker health check restart the container? → [section 7](#7-probes-liveness-readiness-and-startup)

---

## 7. Probes: liveness, readiness and startup

### Simple version

Kubernetes cannot see inside your program, so it asks it questions. A **probe** is a question that the kubelet asks over and over: "are you up?". There are three kinds, and each has a different consequence for a wrong answer. The **startup probe** asks "have you finished starting?"; until it says yes, the other two are not asked. The **readiness probe** asks "can you take requests right now?"; if the answer is no, the Pod is taken **out of the line of Pods that receive traffic** (it is not killed). The **liveness probe** asks "are you stuck for good?"; if the answer is no several times in a row, the container is **killed and started again**. A probe that asks too early or too strictly makes healthy programs look broken, so the numbers matter.

### Real-life example

A restaurant kitchen. **Startup:** "has the kitchen finished opening?" (until yes, nobody asks anything else, otherwise the manager would call the fire brigade for an oven that is still heating). **Readiness:** "can the kitchen take another order now?" (if the cook is busy, the waiters stop sending customers for a moment; nobody is fired). **Liveness:** "is the cook asleep on the floor?" (if so for three checks in a row, the cook is replaced).

### Real-world use case

The readiness probe is what makes zero-downtime rollouts possible ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) and what removes a Pod from a Service while it is overloaded ([doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)); a wrong readiness probe is the number one reason for the Pod state `Running` with `0/1` ready ([doc 12](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe)). The liveness probe repairs programs that hang forever (a deadlock, a thread pool that is full), which a plain restart policy cannot see: the process is still alive, it just does not answer. The startup probe protects slow-starting programs (large Java applications, a model that loads) from a liveness probe that would kill them during start. "What is the difference between liveness and readiness?" is asked in almost every Kubernetes interview.

### Technical deep dive

![Three probes, three consequences](../diagrams/doc09_probe_effects.png)

**How to read this diagram:** the grey header row names the columns: the probe, the question it asks, what happens when it fails (after the failure threshold is reached) and what happens when it passes. **Startup** (amber): "has the app finished starting?"; failing means the container is killed and restarted, and until it passes the other two probes are held back; passing lets liveness and readiness start. **Readiness** (blue): "may it receive traffic now?"; failing removes the Pod from the Service endpoints but the container **keeps running, with no restart**; passing adds it back. **Liveness** (red): "is it stuck?"; failing makes the kubelet kill and restart the container (the restart policy then decides); passing does nothing. The sentence at the bottom is the rule to remember: readiness protects the users from a Pod that cannot answer yet; liveness repairs a Pod that will never answer again.

**1. What a probe looks like, and its numbers.** A probe is set per **container**. Three ways to ask exist: `httpGet` (an HTTP GET; the documented rule is that a status from 200 up to 399 is a success and anything else a failure), `tcpSocket` (can a connection be opened?), and `exec` (run a command in the container; exit code 0 is success). Newer versions also have `grpc`. Five numbers control the timing (defaults from the Kubernetes page "Configure Liveness, Readiness and Startup Probes", https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/):

| field | meaning | default |
|---|---|---|
| `initialDelaySeconds` | wait this long after the container started before the first probe | 0 |
| `periodSeconds` | time between two probes | 10 |
| `timeoutSeconds` | a probe that takes longer than this counts as failed | 1 |
| `successThreshold` | successes in a row needed to become OK again | 1 |
| `failureThreshold` | failures in a row that trigger the action | 3 |

All of this is in the Deployment of [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api); the official client, run offline, leaves a field `None` when you do not set it, and the API server fills in the default ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) shows the run `client_models.txt`). The Accounts API sets `timeoutSeconds: 2` on all three probes explicitly.

**2. Why the Accounts API probes `/docs`.** The Docker image has a `HEALTHCHECK` on the path `/docs` ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)), and the app has **no** `/health` endpoint: FastAPI serves the documentation page `/docs` as soon as the web server answers, without touching the database. So `/docs` answers "the web server is up" and nothing more. That is a deliberate, modest choice: a readiness probe that also checks the **database** would take **every** Pod out of service at the same moment when the database has a hiccup, turning a database problem into a total outage of the API; a liveness probe that checks the database would restart all Pods for nothing. Which checks belong where is a design decision; [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) adds the database and keeps the probes on `/docs`.

**3. What a probe sees: real HTTP requests (an imitation of the kubelet, not the kubelet).** `probe_http.py` does what the kubelet does for an `httpGet` probe: one GET, a timeout and a verdict by the rule above. `probe_demo.sh` ran the Accounts API on the Docker engine (`d09-api` on port 20901) and probed it in several ways:

```
 1  # does what the kubelet does for an httpGet probe: one GET request, a timeout, and a verdict.
 2  # rule (from the kubernetes documentation): any status from 200 to 399 is success, anything else is failure.
 3  # usage: python3 probe_http.py URL [timeout_seconds]   (the default timeout of a probe is 1 second)
 4  import sys, time, urllib.request, urllib.error, socket
 5
 6  url = sys.argv[1]
 7  timeout = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
 8  start = time.time()
 9  try:
10      with urllib.request.urlopen(url, timeout=timeout) as r:
11          code = r.status
12  except urllib.error.HTTPError as e:
13      code = e.code
14  except (urllib.error.URLError, socket.timeout, ConnectionError, TimeoutError) as e:
15      reason = getattr(e, "reason", e)
16      kind = "timeout" if "timed out" in str(reason) else "connection error"
17      print(f"probe {url}: FAILURE ({kind}: {reason}) after {time.time()-start:.1f}s")
18      sys.exit(1)
19  verdict = "SUCCESS" if 200 <= code < 400 else "FAILURE"
20  print(f"probe {url}: {verdict} (HTTP {code}) after {time.time()-start:.1f}s")
21  sys.exit(0 if verdict == "SUCCESS" else 1)
```

**What each part does:**

- Lines 6 and 7: the URL and the timeout (default 1 second, like a probe's `timeoutSeconds`).
- Lines 9 to 18: one request. An HTTP error status is caught and kept as a code (lines 12 and 13); a connection problem or a timeout is a failure with a reason (lines 14 to 18).
- Lines 19 to 21: the verdict, `SUCCESS` for 200 to 399, and the exit code.

```
$ docker run -d --name d09-api -p 127.0.0.1:20901:8000 accounts-api:1.0
$ python3 probe_http.py http://127.0.0.1:20901/docs        (the path the manifest probes)
probe http://127.0.0.1:20901/docs: SUCCESS (HTTP 200) after 0.0s
$ python3 probe_http.py http://127.0.0.1:20901/health      (a path the app does not have)
probe http://127.0.0.1:20901/health: FAILURE (HTTP 404) after 0.0s
$ python3 probe_http.py http://127.0.0.1:20999/docs        (nothing listens on that port)
probe http://127.0.0.1:20999/docs: FAILURE (connection error: [Errno 111] Connection refused) after 0.0s
$ python3 slow_server.py &      (answers after 3 seconds)
$ python3 probe_http.py http://127.0.0.1:20902/ 1           (probe timeout 1 second)
probe http://127.0.0.1:20902/: FAILURE (timeout: timed out) after 1.0s
$ python3 probe_http.py http://127.0.0.1:20902/ 5           (probe timeout 5 seconds)
probe http://127.0.0.1:20902/: SUCCESS (HTTP 200) after 3.0s

--- a hung application: freeze the container with docker pause, probe again, unfreeze ---
$ docker pause d09-api
d09-api
$ python3 probe_http.py http://127.0.0.1:20901/docs
probe http://127.0.0.1:20901/docs: FAILURE (timeout: timed out) after 1.0s
$ docker unpause d09-api
d09-api
probe http://127.0.0.1:20901/docs: SUCCESS (HTTP 200) after 0.0s

$ docker logs d09-api 2>&1 | tail -4
INFO:     172.17.0.1:50950 - "GET /health HTTP/1.1" 404 Not Found
[2e8bab6b-1e3b-4fe1-9d72-32717ae164d9] GET /docs -> 200 (0.47ms)
[1c951303-0181-4295-92c6-0031debf5f97] GET /docs -> 200 (0.23ms)
INFO:     172.17.0.1:37416 - "GET /docs HTTP/1.1" 200 OK
```

**How to read this output:**

- **`/docs` → `SUCCESS (HTTP 200)`:** the path the manifest probes. The `0.0s` shows it answers in milliseconds.
- **`/health` → `FAILURE (HTTP 404)`:** a path the app does not have. A probe with a wrong path **fails forever** while the application is perfectly fine: a readiness probe like that leaves the Pod at `Running`, `READY 0/1` for ever, and a liveness probe like that kills a healthy container every few minutes. The container log at the end of the output shows the 404 the app saw.
- **Port 20999 → `Connection refused`:** nothing listens there; this is also what a probe sees in the first moments of a container's life, before the server has bound its port (the same error as in [section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)).
- **The slow server (`slow_server.py`, which answers after 3 seconds):** with a **1-second timeout** the probe **fails after 1.0 s** (`timeout`); with a **5-second timeout** it **succeeds after 3.0 s**. The server was never broken, only slower than the probe's patience: a `timeoutSeconds` that is too small fails a busy but healthy app. A probe needs a margin over the real response time of the endpoint under load.
- **`docker pause` (a hung application):** the container was frozen, so it still exists but answers nothing: the probe **fails after 1.0 s with a timeout**. `docker unpause` and the next probe succeeds again. That is the case the liveness probe exists for: the process is alive, the program is not answering.

**4. How long does the container need to start? Two honest measurements.** `startup_time.sh` starts the Accounts API image and polls `/docs` until it answers 200:

```
$ bash startup_time.sh
run 1: first answer 200 on /docs after 1.65 seconds
run 2: first answer 200 on /docs after 1.33 seconds
run 3: first answer 200 on /docs after 1.66 seconds
```

**How to read this output:** three starts took **1.33 to 1.66 seconds** to first answer. An **earlier** capture of the same script on the same machine (kept in the folder as `startup_time_earlier.txt`) gave **4.92 to 7.02 seconds**. Both are real runs of the same image; I did not find out why they differ (my guess is that the machine was busy with other jobs the first time, but I did not measure that). The lesson is the spread, not the number: the start time of a container varies by a factor of four on one machine, and a cluster node under load is slower still. The probes of the manifest are therefore set so that the **start budget is 60 seconds**, not 2.

**5. The Docker mirror: a health check that fails (a real run).** Docker has a similar question, the `HEALTHCHECK` ([doc 04](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem), [doc 05](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)). `health_demo.sh` ran two containers of the image with the same check every 3 seconds, one on `/docs` and one on `/health`:

```
$ docker run -d --name d09-hc-good --health-cmd 'python3 -c "...urlopen(http://127.0.0.1:8000/docs)..."' --health-interval 3s --health-retries 3 --health-timeout 3s accounts-api:1.0
$ docker run -d --name d09-hc-bad --health-cmd 'python3 -c "...urlopen(http://127.0.0.1:8000/health)..."' --health-interval 3s --health-retries 3 --health-timeout 3s accounts-api:1.0
$ docker inspect -f "{{.Name}} health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc-good d09-hc-bad
/d09-hc-good health=healthy failingStreak=0 running=true restarts=0
/d09-hc-bad health=unhealthy failingStreak=5 running=true restarts=0
$ docker inspect -f "{{range .State.Health.Log}}{{.ExitCode}} {{end}}" d09-hc-bad     (exit code of each recent check)
1 1 1 1 1 
```

**How to read this output:** the first container is `health=healthy`, `failingStreak=0`. The second is `health=unhealthy` with a **failing streak of 5** (five checks in a row failed, exit code 1 each, last line), but **`running=true` and `restarts=0`**: Docker only **marks** the container unhealthy. It does not restart it and it does not stop it. That is the difference with a Kubernetes **liveness** probe, which kills and restarts the container, and with a **readiness** probe, which takes the Pod out of the Service. In Kubernetes the answer to the check has a **consequence**; in plain Docker it is a label that something else (Compose's `depends_on: condition: service_healthy`, or you) must act on.

**6. The three probes of the Accounts API, and what each number buys.** From the manifest ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)):

| probe | path | period | timeout | failure threshold | what the numbers mean |
|---|---|---|---|---|---|
| startup | `/docs` | 2 s | 2 s | 30 | the app has 2 × 30 = **60 seconds** to start; a first success ends it |
| readiness | `/docs` | 5 s | 2 s | 3 | a Pod leaves the Service after 3 failures in a row, about 10 to 15 seconds |
| liveness | `/docs` | 10 s | 2 s | 3 | the container is restarted after 3 failures in a row, about 20 to 30 seconds |

**7. The timeline of a failure, worked out.** The timing rule (documented): the first probe runs `initialDelaySeconds` after the container starts; then one probe every `periodSeconds`; `failureThreshold` failures **in a row** trigger the action, and one success resets the count. Liveness and readiness probes do not start until the startup probe has succeeded. So if the app **stops answering** at some moment and the probes fail at times `t1`, `t1 + P`, `t1 + 2P`, ..., the action happens at the **third failing probe**: `2 × P` after the first failed one. The first failed probe comes between 0 and `P` seconds after the freeze (it depends on where the probe clock is), and a probe on a frozen app also takes its timeout (2 s) to fail. So the time from the freeze to the action is between about **2P + timeout and 3P + timeout**.

For the Accounts API: readiness P = 5 → the Pod leaves the Service **about 10 to 15 seconds (plus 2 s)** after the freeze; liveness P = 10 → the container is killed **about 20 to 30 seconds (plus 2 s)** after the freeze. The order matters: **readiness acts first**, so traffic has already stopped by the time liveness restarts the container.

`probe_timeline.py` plays this rule, and it is a **TEACHING SIMULATION**, not a cluster: it takes the numbers of a probe, the second at which the app starts to answer and the second at which it hangs, and prints when each probe would act. The scenario `G` is the Accounts API itself (the app needs 6 seconds, and hangs at second 105):

```
 1  run("G. the three probes of accounts-api-deployment.yaml ...",
 2      up_at=6, hang_at=105,
 3      startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=30),
 4      readiness=dict(initialDelaySeconds=0, periodSeconds=5, failureThreshold=3),
 5      liveness=dict(initialDelaySeconds=0, periodSeconds=10, failureThreshold=3), horizon=140)
```

**What each part does:** line 2 sets the two moments of the story (the app answers from second 6; it freezes at second 105). Lines 3 to 5 are the three probes with the numbers of the manifest, in the same units as the YAML. `horizon` is how many seconds to simulate. The output of all seven scenarios:

```
TEACHING SIMULATION (python, not a cluster, not kubernetes output)

--- A. readiness probe only, the app needs 6 seconds to start
    app answers from t=6s
    t=   0s  readiness probe fails (1 of 3)
    t=   5s  readiness probe fails (2 of 3)
    t=  10s  readiness probe succeeds -> Pod is READY, added to the Service endpoints

--- B. readiness probe only, the app hangs at t=105
    app answers from t=6s, hangs at t=105s
    t=   0s  readiness probe fails (1 of 3)
    t=   5s  readiness probe fails (2 of 3)
    t=  10s  readiness probe succeeds -> Pod is READY, added to the Service endpoints
    t= 105s  readiness probe fails (1 of 3)
    t= 110s  readiness probe fails (2 of 3)
    t= 115s  readiness probe fails (3 of 3)
    t= 115s  readiness threshold reached -> Pod is NOT READY, removed from the Service endpoints (container keeps running)

--- C. liveness probe only, the app hangs at t=105
    app answers from t=6s, hangs at t=105s
    t=   0s  liveness probe fails (1 of 3)
    t=  10s  liveness probe succeeds -> (nothing to do)
    t= 110s  liveness probe fails (1 of 3)
    t= 120s  liveness probe fails (2 of 3)
    t= 130s  liveness probe fails (3 of 3)
    t= 130s  liveness threshold reached -> container is KILLED and restarted

--- D. a too eager liveness probe (period 2, threshold 3, no startup probe), the app needs 6 seconds to start
    app answers from t=6s
    t=   0s  liveness probe fails (1 of 3)
    t=   2s  liveness probe fails (2 of 3)
    t=   4s  liveness probe fails (3 of 3)
    t=   4s  liveness threshold reached -> container is KILLED and restarted

--- E. the same eager liveness probe protected by a startup probe (period 2, threshold 30 = 60 s allowed)
    app answers from t=6s
    t=   0s  startup probe fails (1 of 30)
    t=   2s  startup probe fails (2 of 30)
    t=   4s  startup probe fails (3 of 30)
    t=   6s  startup probe succeeds -> startup done, liveness and readiness may begin
    t=   6s  readiness probe succeeds -> Pod is READY, added to the Service endpoints
    t=   6s  liveness probe succeeds -> (nothing to do)

--- F. a startup probe that is too short (period 2, threshold 2 = 4 s allowed) for an app that needs 6 s
    app answers from t=6s
    t=   0s  startup probe fails (1 of 2)
    t=   2s  startup probe fails (2 of 2)
    t=   2s  startup threshold reached -> container is killed and restarted

--- G. the three probes of accounts-api-deployment.yaml (startup 2 s x 30, readiness 5 s x 3, liveness 10 s x 3), the app needs 6 s and hangs at t=105
    app answers from t=6s, hangs at t=105s
    t=   0s  startup probe fails (1 of 30)
    t=   2s  startup probe fails (2 of 30)
    t=   4s  startup probe fails (3 of 30)
    t=   6s  startup probe succeeds -> startup done, liveness and readiness may begin
    t=   6s  readiness probe succeeds -> Pod is READY, added to the Service endpoints
    t=   6s  liveness probe succeeds -> (nothing to do)
    t= 106s  readiness probe fails (1 of 3)
    t= 106s  liveness probe fails (1 of 3)
    t= 111s  readiness probe fails (2 of 3)
    t= 116s  readiness probe fails (3 of 3)
    t= 116s  readiness threshold reached -> Pod is NOT READY, removed from the Service endpoints (container keeps running)
    t= 116s  liveness probe fails (2 of 3)
    t= 126s  liveness probe fails (3 of 3)
    t= 126s  liveness threshold reached -> container is KILLED and restarted
```

**How to read this output (a simulation, not Kubernetes output):**

- **A:** readiness only, the app needs 6 seconds. The probes at 0 s and 5 s fail (the app is not ready: `1 of 3`, `2 of 3`), the one at 10 s succeeds and the Pod becomes READY. Two failures did not reach the threshold of 3, so nothing bad happened: the **threshold** is what absorbs a slow start, and it is also why a threshold of 1 would be dangerous.
- **B:** readiness only, the app hangs at second 105. Three failures (115 s) take the Pod out of the Service, and the container **keeps running**: nobody restarts it, so it stays out of service for ever. Readiness alone does not repair a hung program.
- **C:** liveness only, the same hang: three failures at 110, 120 and 130 s and the container is **killed and restarted** at 130 s; but traffic was sent to the hung Pod for 25 seconds before that.
- **D:** a **too eager liveness probe** (every 2 seconds, threshold 3) and no startup probe, on an app that needs 6 seconds: the third failure comes at **4 s**, before the app could answer, so the container is **killed during its own start**. Started again, it will be killed again: that is a **crash loop caused by the probe**, not by the app.
- **E:** the same eager liveness probe, protected by a startup probe (2 s × 30 = 60 s): the startup probe fails twice and succeeds at 6 s; only then do readiness and liveness begin, and both succeed at once.
- **F:** a startup probe that is **too short** (2 s × 2 = 4 s) for an app that needs 6 s: the container is killed at 2 s, with the same endless loop as D. The startup budget has to be **longer than the slowest real start**, which is why the manifest has 60 seconds when the measured starts took between 1.3 and 7 seconds ([section 7](#7-probes-liveness-readiness-and-startup), point 4).
- **G:** the Accounts API. The startup probe fails three times and succeeds at 6 s. At 105 s the app freezes; the first failed probes are at **106 s** (readiness fails 1 of 3; liveness fails 1 of 3), readiness fails again at 111 and 116, and at **116 s the Pod leaves the Service** (11 seconds after the freeze). Liveness fails at 116 and 126, and at **126 s the container is killed and restarted** (21 seconds after the freeze). Both numbers sit inside the worked range above (10 to 15 s and 20 to 30 s).

![The first 20 seconds of the Accounts API probes](../diagrams/doc09_probe_timeline.png)

**How to read this diagram:** the horizontal axis is the seconds after the container started, from 0 to 20. The row of marks above it is the **startup probe**, asking every 2 seconds: three red crosses (at 0, 2 and 4 s, the app is not up yet: `Connection refused`) and one green dot at 6 s, where the app first answers. Below the axis, the red box covers the time before the dot: **no traffic, no kills**, because readiness and liveness have not started. The green box starts at second 6: **readiness (every 5 s) and liveness (every 10 s) begin**. The grey sentence says the first readiness success at second 6 adds the Pod to the Service endpoints, and the red sentence says what would happen without the startup probe: a liveness probe running from second 0 would count three failures by second 4 and kill the container (scenario D above).

**8. What a failing probe looks like on a cluster: a labelled documentation sample.** The kubelet records every probe failure as an **event** of the Pod; `kubectl describe pod` lists them at the bottom:

```
Events:
  Type     Reason     Age                From     Message
  ----     ------     ----               ----     -------
  Warning  Unhealthy  12s (x3 over 32s)  kubelet  Readiness probe failed: HTTP probe failed with statuscode: 404
  Warning  Unhealthy  3s (x3 over 23s)   kubelet  Liveness probe failed: HTTP probe failed with statuscode: 404
  Normal   Killing    3s                 kubelet  Container accounts-api failed liveness probe, will be restarted
```

**How to read this output:** this is a **sample written from the documented messages** of the page "Configure Liveness, Readiness and Startup Probes" (https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/), **not run here**; the page shows the same `Unhealthy` and `Killing` reasons for its own example; the ages and counts here are examples, written for the case of the wrong path `/health` (the 404 of the run above). `Warning Unhealthy` is the kubelet reporting a failed probe, and `(x3 over 23s)` means the same event repeated three times in 23 seconds, the three failures of the threshold. `Normal Killing ... will be restarted` is the liveness action. Reading the **Reason** column from the top is the whole diagnosis, and [doc 12 section 8](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe) uses these lines.

**9. Rules of thumb that follow.** (1) Give a slow-starting app a **startup probe** with a budget longer than the slowest real start, instead of a big `initialDelaySeconds` on the others. (2) Keep the **liveness probe cheap and local** (does the process answer at all?), with a larger period and threshold than readiness, because a false alarm restarts the program. (3) Keep readiness **honest about whether this Pod can serve right now**, and decide deliberately whether it includes the database ([section 7](#7-probes-liveness-readiness-and-startup), point 2). (4) Set `timeoutSeconds` above the real response time under load. (5) Never use the same aggressive numbers for liveness as for readiness.

### Connecting back

The simple version said a probe is a question asked over and over, with a different consequence for each of the three kinds. The diagram lists the consequences; the Docker runs show the failure kinds (wrong path, nothing listening, too slow, frozen) with real requests, and show that Docker's own health check only labels a container while Kubernetes **acts**. The timeline simulation works the whole story out in numbers for the Accounts API: 11 seconds to leave the Service, 21 seconds to be restarted, and a 60-second budget so that the start is never mistaken for a failure. The kitchen holds: opening checks first, then "can you take an order" (readiness) and "are you asleep on the floor" (liveness), and a manager who calls the fire brigade during the opening checks is the too-eager liveness probe of scenario D.
