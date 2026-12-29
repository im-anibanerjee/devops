# 18 — kubectl and troubleshooting, part 3 of 4: a failing readiness probe, OOMKilled, and a Service with no endpoints

Part 2 covered three failures that stop a Pod before it serves: the image ([section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff)), a crash loop ([section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)) and `Pending` ([section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)). This part covers three failures that look quieter. A Pod that is `Running` but never `Ready` ([section 8](#8-a-failing-readiness-probe)); a Pod that runs for a while and is then killed at its memory limit ([section 9](#9-oomkilled)); and a Service that has healthy Pods behind it but cannot find them ([section 10](#10-a-service-with-no-endpoints-the-wrong-label)). The last two are the ones that cause the longest outages, because every Pod looks fine in a quick look. The method is the one of [section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs), and the commands are those of [section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means). Real Docker runs with the same Accounts API image stand in for the cluster where they can; the cluster-side output is labelled.

**Common questions about this part, and where each one is answered:**

- A Pod is `Running` but READY says `0/1`: what is the readiness probe doing, and why does it not restart the Pod? → [section 8](#8-a-failing-readiness-probe)
- What counts as a passing HTTP probe, and why does a 404 fail? → [section 8](#8-a-failing-readiness-probe)
- What does a failing health check look like in Docker, and how is it different from Kubernetes? → [section 8](#8-a-failing-readiness-probe)
- What is exit code 137 and what is `OOMKilled`? → [section 9](#9-oomkilled)
- Why does the log of a killed container show no error? → [section 9](#9-oomkilled)
- How much memory does the Accounts API need, and what happens at a 64 MiB limit? → [section 9](#9-oomkilled)
- What is the difference between a CPU limit and a memory limit when the container asks for more? → [section 9](#9-oomkilled)
- A Service has Pods behind it but `kubectl get endpoints` shows `<none>`: why? → [section 10](#10-a-service-with-no-endpoints-the-wrong-label)
- How do I check a selector against Pod labels with two commands? → [section 10](#10-a-service-with-no-endpoints-the-wrong-label)

---

## 8. A failing readiness probe

### Simple version

A **readiness probe** is a question Kubernetes asks the running program again and again: "are you ready to take customers?". While the answer is yes, the Pod is on the list of places a Service sends traffic to. If the answer turns into no, Kubernetes **takes the Pod off the list** but **does not restart it**; it only stops sending customers. In `kubectl get pods` this looks like `STATUS Running` with `READY 0/1`. The usual cause is not a sick program but a **wrong question**: the probe asks for a page that does not exist.

### Real-life example

A shop assistant at the door asks "are you ready?" of each new cashier, by pointing at register number 7. If the shop has no register 7, the cashier cannot answer yes, however ready they are. The assistant keeps customers away from that cashier, but does not send them home. The shop has working cashiers and still turns customers away.

### Real-world use case

During a rolling update ([doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) the new Pods must become ready before the old Pods are removed. If the new version's probe cannot succeed (it asks for `/health` and the app only has `/docs`), the new Pods stay at `0/1`. With `maxUnavailable: 0` the old Pods keep serving, so users see nothing; the pipeline's `kubectl rollout status` waits and then fails after the progress deadline, and a good pipeline then runs `rollout undo` ([doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)).

### Technical deep dive

**1. The broken manifest.** The probe path was changed to `/health`:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/04-readiness && diff broken.yaml fixed.yaml
26c26
<               path: /health  # this app has no /health route
---
>               path: /docs
```

**How to read this output.** Line 26 of the Deployment is the `path` of the `readinessProbe` (the numbered file is in [section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff)). The `<` line asks for `/health`; the `>` line asks for `/docs`. The Accounts API has a `/docs` page (the FastAPI documentation page, the cheapest route to call) and **no `/health` route**. Many teams give an app a `/health` route, and then copy the habit to an app that does not have one. The file passes `kubernetes-validate --strict`: the path is only a string.

**2. What the app really answers, for real.** The same image, started in Docker, asked for both paths:

```
$ curl -s -o /dev/null -w '/docs   -> HTTP %{http_code}\n' http://127.0.0.1:21200/docs
/docs   -> HTTP 200
$ curl -s -o /dev/null -w '/health -> HTTP %{http_code}\n' http://127.0.0.1:21200/health
/health -> HTTP 404
$ curl -s http://127.0.0.1:21200/health
{"detail":"Not Found"}
```

**How to read this output.** `/docs` answers **HTTP 200**; `/health` answers **HTTP 404** with the body `{"detail":"Not Found"}` (FastAPI's standard answer for an unknown route). The server is perfectly healthy: it is the **question** that is wrong. Now the rule of the kubelet for an `httpGet` probe: a status of 200 or more and less than 400 counts as success, anything else, including a 404, is a failure (this rule is in https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/ ). So 404 means "not ready", forever.

**3. What the cluster prints.** Sample. The status line follows the shape the documentation uses, and the event follows the wording reported in the pages named under it, with the path and code of this case:

```
$ kubectl get pods -n accounts-dev
NAME                            READY   STATUS    RESTARTS   AGE
accounts-api-5c7b9d6f8-2hq9r    0/1     Running   0          3m
accounts-api-5c7b9d6f8-x8n4t    0/1     Running   0          3m

$ kubectl describe pod accounts-api-5c7b9d6f8-2hq9r -n accounts-dev
...
Events:
  Type     Reason     Age                  From     Message
  ----     ------     ----                 ----     -------
  Warning  Unhealthy  4s (x18 over 2m50s)  kubelet  Readiness probe failed: HTTP probe failed with statuscode: 404

$ kubectl rollout status deployment/accounts-api -n accounts-dev
Waiting for deployment "accounts-api" rollout to finish: 1 out of 2 new replicas have been updated...
```

*sample, wording after https://support.hashicorp.com/hc/en-us/articles/27916308586515 (the same message with status code 502) and https://github.com/bitnami/charts/issues/3886 (the `Unhealthy` event), and the rollout line from https://kubernetes.io/docs/tasks/run-application/update-deployment-rolling/ ; names and ages are illustrative; not run here.*

**How to read this output.** `STATUS Running` with `READY 0/1` and `RESTARTS 0` is the signature: the container is running (so the image and the program are fine), it is not ready, and nothing restarts. The event `Reason Unhealthy`, `Type Warning`, `From kubelet`, message `Readiness probe failed: HTTP probe failed with statuscode: 404` names the cause **and the code**; the count `(x18 over 2m50s)` shows the kubelet asking every few seconds. The last command shows the effect on a release: the rollout waits, because a new Pod that is not ready is not counted as available. If it never becomes ready, after `progressDeadlineSeconds` (600 seconds unless changed) the Deployment is marked as not progressing and `rollout status` ends with an error.

**4. What a failing probe does, and does not.** The Kubernetes documentation (https://kubernetes.io/docs/concepts/workloads/pods/probes/ ) says what the three probes do:

| probe | when it fails | what Kubernetes does |
|---|---|---|
| **readiness** | the Pod is not ready | removes the Pod's IP from the endpoints of every Service that selects it; **no restart** |
| **liveness** | the container is stuck | kills the container; the restart policy starts a new one (`RESTARTS` goes up) |
| **startup** | the app has not finished starting within its allowance | kills it; while it runs, the other two probes wait |

([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) owns this table and the timing fields; the Accounts API of [doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) sets all three on `/docs`.) The time from the first failure to "not ready" is `failureThreshold × periodSeconds`: with `periodSeconds: 5` and the default `failureThreshold: 3`, about 15 seconds. A readiness probe that fails does **not** restart anything, which is why a wrong readiness path looks so calm: no `CrashLoopBackOff`, no restarts, just `0/1`.

**5. The same idea in Docker, for real.** Docker's `HEALTHCHECK` ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)) is the nearest relative. Two containers of the same image were started with a health command that asks for `/health` (bad) and for `/docs` (good); the container's own built-in check was replaced with `--health-cmd`:

```
$ docker ps --filter name=^d12-hc --format 'table {{.Names}}\t{{.Status}}'
NAMES         STATUS
d12-hc-good   Up 6 seconds (healthy)
d12-hc-bad    Up 6 seconds (unhealthy)
$ docker inspect -f '{{.State.Health.Status}} failing-streak={{.State.Health.FailingStreak}}' d12-hc-bad
unhealthy failing-streak=2
$ docker inspect -f '{{range .State.Health.Log}}{{.Output}}{{end}}' d12-hc-bad | tail -2
urllib.error.HTTPError: HTTP Error 404: Not Found

$ docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}}' d12-hc-bad
running exit=0
```

**How to read this output.** `docker ps` shows `(healthy)` for the container whose check asks for `/docs` and `(unhealthy)` for the one that asks for `/health`. The first `inspect` line says `unhealthy failing-streak=2`: two failed checks in a row, which is exactly the number allowed by `--health-retries 2`, so the status has just turned `unhealthy` (an earlier capture of the same command, a few seconds later, showed a streak of 3: the streak keeps counting while the checks keep failing). The second prints what the check printed: the end of a Python traceback, `urllib.error.HTTPError: HTTP Error 404: Not Found`, the same 404 as the `curl` above. The last line is the important difference with Kubernetes: the unhealthy container is **still `running` with exit 0**. Docker only **labels** it; it does not stop sending traffic (Docker has no Service) and does not restart it (a plain `docker run` has no restart for health). Compose can order startup on health ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)), and Kubernetes goes further: the readiness result changes where traffic goes.

**6. The check list.** (1) `kubectl describe pod`: the `Unhealthy` event names the code or the network error. (2) Run the probe yourself from inside: `kubectl exec POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:8000/docs').status)"` (or `curl` if the image has it), and compare `/docs` and the path in the manifest. (3) `kubectl port-forward POD 8080:8000` and open the path in a browser. (4) Look at the other fields: `port` must be the container's port (a wrong port gives `connection refused`, not 404), `scheme` must match (HTTP against an HTTPS-only port fails), `timeoutSeconds` must be longer than the slowest answer, `initialDelaySeconds` or a **startup probe** must give a slow application time to start.

**7. The fix.** `path: /docs`, shown in the `diff` above. After `apply`, the new Pods report `1/1` within a few probe periods and the rollout completes.

### Connecting back

The simple version said a readiness probe is a question asked again and again, that a "no" removes the Pod from the list without restarting it, and that the usual cause is a wrong question. The `curl` shows the 404 of the wrong question and the 200 of the right one, the event shows the kubelet reporting it, and the Docker health states show the same mechanism with its label but without the traffic change. The shop assistant is the probe, register 7 is `/health`.

---

## 9. OOMKilled

### Simple version

Every container may be given a **memory limit**. The container may use memory up to that limit. If it tries to use more, the machine's kernel does not ask: it **kills the container's main process at once**. Kubernetes then shows `OOMKilled` (OOM means "out of memory") and exit code **137**. A killed program cannot write a goodbye message, so its log just **stops in the middle**, with no error. The fix is a correct limit, or a program that uses less.

### Real-life example

A box with a size limit at the post office. You may put items in until the box is full; one more item and the clerk does not say "careful", the lid is shut and the box is taken away. Whatever you were halfway through packing is just gone, and there is no note. The sizes written on the box before packing are the only warning.

### Real-world use case

A release of the Accounts API adds a library or a bigger in-memory cache. Locally it works. In the cluster, with a limit copied from an older release, Pods are killed every few minutes under load, `RESTARTS` climbs, and the log has no error. The first command that shows the truth is `kubectl describe pod`: `Last State: Terminated, Reason: OOMKilled, Exit Code: 137`.

### Technical deep dive

**1. The broken manifest.** The limit is 64 MiB, and the comment says why it is too low:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/05-oom && diff broken.yaml fixed.yaml
34c34
<               memory: 64Mi  # the app alone uses about 62 MiB
---
>               memory: 256Mi
```

**How to read this output.** `limits.memory` is the ceiling the **kernel** enforces for the container (through a control group, the same mechanism as `docker run --memory`, [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)). `Mi` is mebibyte, 1024 × 1024 bytes. The broken file allows 64 Mi, the fixed one 256 Mi. The comment on the broken line claims that the app alone uses about 62 MiB; the next two points measure that.

**2. A program that grows, for real.** A small Python program adds 5 MiB of memory every step and prints how much it holds; it runs in a container with a 64 MiB limit, and then with 256 MiB:

```
$ docker run --name d12-oom --memory 64m --memory-swap 64m -v /tmp/d12-cap/alloc.py:/alloc.py:ro pybase:2 python3 /alloc.py | tail -4; echo exit code: ${PIPESTATUS[0]}
holding 40 MiB
holding 45 MiB
holding 50 MiB
holding 55 MiB
exit code: 137
$ docker inspect -f 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}} Error=[{{.State.Error}}]' d12-oom
OOMKilled=true ExitCode=137 Error=[]
$ docker run --rm --memory 256m --memory-swap 256m -v /tmp/d12-cap/alloc.py:/alloc.py:ro pybase:2 python3 /alloc.py | tail -2
holding 200 MiB
finished without being killed
```

**How to read this output.** With a 64 MiB limit the program prints `holding 5 MiB`, `10 MiB` ... up to `55 MiB`, and then **nothing**: no error, no traceback, no "out of memory". (Only the last four lines are shown; the real log is all the lines up to 55.) The shell's exit code is **137**, which is 128 + 9, the signal number of `SIGKILL`: the program did not choose to stop, the kernel ended it. `docker inspect` confirms it in words: `OOMKilled=true ExitCode=137` and the `Error` field is empty. The program had printed 55 and was about to print 60 when its memory passed 64 MiB (the Python interpreter itself needs some, so the limit was crossed on the step after 55 MiB). The third command repeats the run with 256 MiB: all 40 steps (200 MiB) finish and the program prints `finished without being killed`, because 200 MiB plus the interpreter fits under 256 MiB.

![OOMKilled: memory grows in steps, the limit is a wall, the log just stops](../diagrams/doc18_oom.png)

**How to read this diagram:** each bar is one step of the program above, 5 MiB taller than the one before (amber), inside a grey box that is the container. The red dashed line is the limit, 64 MiB; it is a wall, not a warning. The last bar (red, 55 MiB) is the last number the program managed to print; the next step needed more than the wall allowed, and the kernel killed the process at that instant. The note at the bottom lists what you can read afterwards: exit code 137 (128 + 9, `SIGKILL`), `OOMKilled=true`, and nothing in the log. Memory is **not compressible**: unlike CPU, a program cannot "go slower" with less memory, so the only enforcement is the kill.

**3. The real application at 64 MiB and 96 MiB.** Now the real thing: the Accounts API image started with these limits and no requests at all:

```
$ docker run -d --name d12-app64 --memory 64m --memory-swap 64m accounts-api:1.0 >/dev/null; sleep 8; docker ps -a --filter name=^d12-app64 --format '{{.Names}}: {{.Status}}'; docker inspect -f 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}' d12-app64; docker logs d12-app64 2>&1 | tail -2
d12-app64: Exited (137) 3 seconds ago
OOMKilled=true ExitCode=137
INFO:     Application startup complete.
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
$ docker run -d --name d12-app96 --memory 96m --memory-swap 96m accounts-api:1.0 >/dev/null; sleep 8; docker ps -a --filter name=^d12-app96 --format '{{.Names}}: {{.Status}}'; docker stats --no-stream --format 'memory in use: {{.MemUsage}}' d12-app96; docker inspect -f 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}}' d12-app96
d12-app96: Up 8 seconds (healthy)
memory in use: 62.2MiB / 96MiB
OOMKilled=false ExitCode=0
```

**How to read this output.** With `--memory 64m` the container was **killed shortly after it started**: `Exited (137) 3 seconds ago`, `OOMKilled=true ExitCode=137`, and the last log lines are the normal start-up lines (`Application startup complete`, `Uvicorn running on ...`), with no error, exactly as the diagram predicts. With `--memory 96m` the same image runs: `Up 8 seconds (healthy)`, and `docker stats` reports `62.2MiB / 96MiB`, so the application **idles at about 62 MiB**. That number is the measured basis for the comment in the broken file: 64 MiB leaves under two MiB of headroom. One detail to keep as it is: the same 64 MiB command was captured twice. In the earlier capture, after the engine had been restarted, the container was still `Up 8 seconds (health: starting)` with `OOMKilled=false` when it was inspected; in the capture pasted above it was already dead. So 64 MiB is **at the edge**: whether the kill comes during start-up or a little later depends on the moment, not on a different setting. A limit that close to the idle use is a trap whichever way it falls. This is why real limits are set from measurement, with headroom (the Accounts API uses `requests.memory: 128Mi` and `limits.memory: 256Mi` in [doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) and [doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)).

**4. What the cluster prints.** The documentation of resource limits shows exactly this ending, for a test program that eats memory:

```
$ kubectl get pod memory-demo-2 --namespace=mem-example
NAME            READY     STATUS      RESTARTS   AGE
memory-demo-2   0/1       OOMKilled   1          24s

$ kubectl get pod memory-demo-2 --output=yaml --namespace=mem-example
...
    lastState:
      terminated:
        containerID: 65183c1877aaec2e8427bc95609cc52677a454b56fcb24340dbd22917c23b10f
        exitCode: 137
        finishedAt: 2017-06-20T20:52:19Z
        reason: OOMKilled
        startedAt: null
```

*sample from https://kubernetes.io/docs/tasks/configure-pod-container/assign-memory-resource/ , not run here (the page's own example Pod, with its own name; the YAML is shown without its original indentation).*

**How to read this output.** In `get pods` the `STATUS` column shows `OOMKilled` directly for a short moment; after a few restarts it changes to `CrashLoopBackOff` and the same fact moves to `Last State` ([section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)). `RESTARTS 1` says the container has already been restarted once. In the YAML, `status.containerStatuses[].lastState.terminated` is the record of the **previous** life: `exitCode: 137` (the SIGKILL, as in the Docker run above) and `reason: OOMKilled` (Kubernetes adds the word because the runtime reports that the kill came from the memory control group). `describe pod` prints the same two as `Last State: Terminated, Reason: OOMKilled, Exit Code: 137`. The page also shows a node-level line of the kernel log, `Memory cgroup out of memory: Kill process ... (stress) ...`, which names the process the kernel chose.

**5. Requests, limits, and what happens when each is crossed.**

| setting | what it is | when the container asks for more |
|---|---|---|
| `requests.memory` | the amount the scheduler **reserves** on a node when placing the Pod ([section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)) | nothing happens by itself; it only decides placement |
| `limits.memory` | the **ceiling** the kernel enforces | the container is **killed** (OOMKilled, exit 137) |
| `requests.cpu` | the amount reserved for placement and the share of CPU under contention | nothing happens |
| `limits.cpu` | the most CPU the container may use | the container is **slowed down** (throttled), never killed |

Also keep apart `OOMKilled` from **eviction**: when the *node* itself runs low on memory the kubelet may remove Pods (`Evicted`, with a message about node pressure); Pods that use more than they requested are chosen first. A Pod with requests equal to limits is the safest from eviction ([doc 12 section 8](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) covers the three quality-of-service classes). `kubectl top pod` ([section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)) shows the current use: a container using 90% of its limit is a warning. The same memory limit idea in Docker is [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count).

**6. The fix.** `limits.memory: 256Mi` (with a request of 128Mi, already in the file), as the `diff` shows. That is about four times the idle use, which leaves room for requests, the database driver's connection pool and the larger responses. If it still dies, measure (`kubectl top pod --containers`), find the real peak, and look for the cause (a cache with no size limit, a query that loads a whole table) before raising the number.

### Connecting back

The simple version said the kernel kills a container at its memory limit without asking, and the log just stops. The Python program shows the silent stop at 55 MiB with exit 137 and `OOMKilled=true`, the real Accounts API idles at 62 MiB and is killed at 64, and the documentation sample shows the cluster saying `OOMKilled` and `exitCode: 137`. The post office box holds: the size on the box is the limit, and the only warning is written before you start.

---

## 10. A Service with no endpoints: the wrong label

### Simple version

A **Service** is a stable address in front of a changing set of Pods. It finds its Pods by **labels**: the Service carries a **selector** ("send to Pods that have label X"), and every Pod that has that label is on the Service's list, called its **endpoints**. If the selector and the Pod labels do not match **exactly**, the list is empty and the Service has nobody to send traffic to, even though all the Pods are healthy and `Running`.

### Real-life example

A company switchboard that connects calls by department sticker. The switchboard is told "send sales calls to people wearing a blue 'sales' sticker". If everyone in sales actually wears a sticker that says 'Sales-team' instead, the switchboard finds nobody, and callers get silence, though the sales people are at their desks.

### Real-world use case

A team renames its labels from `app: accounts-api` to the recommended `app.kubernetes.io/name: accounts-api` in the Deployment but forgets the Service. Everything is green in `get pods`; the Ingress ([doc 14 section 7](14%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) answers `503` for every request because its backend Service has no endpoints. Or the labels were fine, but the Service was created in another namespace.

### Technical deep dive

**1. The broken manifest.** The Deployment labels its Pods with `app.kubernetes.io/name: accounts-api` (the label of [doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api), which doc 14's Services select, [doc 14 section 3](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)), and the Service uses the old label `app`:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/06-noendpoints && diff broken.yaml fixed.yaml
43c43
<     app: accounts-api  # the Pods carry app.kubernetes.io/name, not app
---
>     app.kubernetes.io/name: accounts-api
```

**How to read this output.** In the Service, `spec.selector` is the rule; the `<` line (broken) requires the label `app` with the value `accounts-api`, the `>` line (fixed) requires `app.kubernetes.io/name` with that value, which is what the Pods carry. A label is a key **and** a value; the key `app` is a different key from `app.kubernetes.io/name`, so a Pod that has the second does not have the first. If a selector lists several labels, a Pod must carry **all** of them ([doc 10 section 7](10%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)).

The broken file in full (path `kubernetes/troubleshooting/06-noendpoints/broken.yaml`; the Deployment is the same as in [section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff), and a Service follows it):

```
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8  spec:
 9    replicas: 2
10    selector:
11      matchLabels:
12        app.kubernetes.io/name: accounts-api
13    template:
14      metadata:
15        labels:
16          app.kubernetes.io/name: accounts-api
17      spec:
18        containers:
19          - name: accounts-api
20            image: artifactory.example.com/docker-virtual/accounts-api:1.0
21            ports:
22              - name: http
23                containerPort: 8000
24            readinessProbe:
25              httpGet:
26                path: /docs
27                port: http
28              periodSeconds: 5
29            resources:
30              requests:
31                cpu: 100m
32                memory: 128Mi
33              limits:
34                memory: 256Mi
35  ---
36  apiVersion: v1
37  kind: Service
38  metadata:
39    name: accounts-api
40    namespace: accounts-dev
41  spec:
42    selector:
43      app: accounts-api  # the Pods carry app.kubernetes.io/name, not app
44    ports:
45      - name: http
46        port: 80
47        targetPort: http
```

**What each part does:**

- Lines 1 to 34: the Deployment of the Accounts API; the Pods get the label `app.kubernetes.io/name: accounts-api` (line 16).
- Line 35, `---`: a second object follows. Lines 36 to 40: a `Service` called `accounts-api` in `accounts-dev`.
- Lines 41 and 42: `spec` and its `selector`. **Line 43 is the broken line**: it asks for the label `app: accounts-api`, which no Pod carries; the comment says so.
- Lines 44 to 47: the Service listens on port 80 (name `http`) and forwards to the container port named `http` (8000). The ports are right; only the selector is wrong.

The fixed file differs on line 43 only: `app.kubernetes.io/name: accounts-api`.

**2. Reading the two sides with the same tool.** The helper walks the broken file and prints the Service's selector and the Pods' labels, the two things to compare:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/jsonpath_mini.py 06-noendpoints/broken.yaml '{.spec.selector}' Service
{'app': 'accounts-api'}
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/jsonpath_mini.py 06-noendpoints/broken.yaml '{.spec.template.metadata.labels}' Deployment
{'app.kubernetes.io/name': 'accounts-api'}
```

**How to read this output.** The first command prints the selector of the Service, `{'app': 'accounts-api'}`; the second prints the labels of the Pod template, `{'app.kubernetes.io/name': 'accounts-api'}`. Side by side the mismatch is visible: the key on the left does not exist on the right. In a cluster the same two reads are `kubectl get svc accounts-api -n accounts-dev -o jsonpath='{.spec.selector}'` and `kubectl get pods -n accounts-dev --show-labels`.

**3. The matching rule, run for real.** `selector_match.py` is a **teaching simulation** (a cluster is not involved; it reimplements the rule that a Pod matches when **every** key=value of the selector is present and equal in its labels) and reads the very manifests of this case:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/selector_match.py 06-noendpoints/broken.yaml
Pod labels      : {'app.kubernetes.io/name': 'accounts-api'}
Service selector: {'app': 'accounts-api'}
  selector app=accounts-api: Pod label is <missing> -> NO MATCH
endpoints of Service accounts-api: <none>
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/selector_match.py 06-noendpoints/fixed.yaml
Pod labels      : {'app.kubernetes.io/name': 'accounts-api'}
Service selector: {'app.kubernetes.io/name': 'accounts-api'}
  selector app.kubernetes.io/name=accounts-api: Pod label is accounts-api -> match
endpoints of Service accounts-api: accounts-api-7d9f8c6b5-pod1, accounts-api-7d9f8c6b5-pod2
```

**How to read this output.** For the broken file, the selector `app=accounts-api` is compared with the Pod's labels: the label `app` is `<missing>`, so the result is `NO MATCH` and the endpoints are `<none>`. For the fixed file, `app.kubernetes.io/name=accounts-api` is present and equal, so both Pods (`pod1` and `pod2`, illustrative names for the two replicas) are endpoints. [doc 14 section 4](14%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) shows the same matching with more cases, including selectors with several labels.

The simulation in full (path `kubernetes/troubleshooting/tools/selector_match.py`):

```
 1  """
 2  TEACHING SIMULATION, not a cluster. it reproduces how a Service chooses Pods:
 3  a Pod matches when EVERY key=value of the Service selector is present, equal, in the Pod labels.
 4  it reads the Deployment and the Service from one manifest file and prints who matches.
 5  usage: python3 selector_match.py FILE.yaml
 6  """
 7  import sys
 8  import yaml
 9
10
11  def matches(selector, labels):
12      return bool(selector) and all(labels.get(k) == v for k, v in selector.items())
13
14
15  def main(path):
16      docs = [d for d in yaml.safe_load_all(open(path)) if d]
17      dep = next(d for d in docs if d["kind"] == "Deployment")
18      svc = next(d for d in docs if d["kind"] == "Service")
19      labels = dep["spec"]["template"]["metadata"]["labels"]
20      selector = svc["spec"]["selector"]
21      replicas = dep["spec"]["replicas"]
22      print("Pod labels      :", labels)
23      print("Service selector:", selector)
24      pods = [f"accounts-api-7d9f8c6b5-pod{i + 1}" for i in range(replicas)]
25      hit = [p for p in pods if matches(selector, labels)]
26      for k, v in selector.items():
27          have = labels.get(k, "<missing>")
28          print(f"  selector {k}={v}: Pod label is {have} -> {'match' if have == v else 'NO MATCH'}")
29      print(f"endpoints of Service {svc['metadata']['name']}: {', '.join(hit) if hit else '<none>'}")
30
31
32  if __name__ == "__main__":
33      main(sys.argv[1])
```

**What each line does:**

- Lines 1 to 6: the docstring states the rule and the label (a teaching simulation).
- Lines 7 and 8: `sys` and `yaml`. Lines 11 and 12, `matches`: a selector matches a label set when the selector is not empty and **every** key of it is present in the labels with the same value (`all(...)`). An empty selector matches nothing here, which is the Service rule when no selector is given.
- Lines 16 to 21: read the file, pick the Deployment and the Service, and take the Pod template's labels, the Service's selector and the number of replicas.
- Lines 22 and 23: print the two things to compare. Line 24: invent one Pod name per replica (names are illustrative). Line 25: keep the Pods that match.
- Lines 26 to 28: for each selector key, print the Pod's value of that label (`<missing>` if absent) and `match` or `NO MATCH`. This is the line-by-line comparison a person does by eye.
- Line 29: print the endpoints, or `<none>` if there are none. Lines 32 and 33: run `main` on the file named in the command line.



![Two ways a Service ends up with nobody to send traffic to](../diagrams/doc18_no_endpoints.png)

**How to read this diagram:** two columns, two different causes, the same symptom at the bottom (red boxes: `Endpoints: <none>`). Left column: the Service's selector matches the Pods, but the Pods are `0/1 Running` because their readiness probe fails ([section 8](#8-a-failing-readiness-probe)); not-ready Pods are left out of the endpoints, so the list is empty. Right column: the Pods are healthy (`1/1 Ready`, green) but the selector `app=accounts-api` matches none of them, because they carry `app.kubernetes.io/name`. The note at the very bottom is the working lesson: `get endpoints` alone shows the **same** `<none>` for both, and `get pods` tells them apart at once: `0/1` points at the probe, `1/1` points at the labels.

**4. What the cluster prints, and the check in two commands.** The commands, and the shape of the answer (the sample of the empty list itself is in [doc 14 section 3](14%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)):

```
kubectl get endpoints accounts-api -n accounts-dev       # NAME, ENDPOINTS (a list of ip:port, or <none>), AGE
kubectl describe service accounts-api -n accounts-dev    # shows "Selector:" and "Endpoints:"
kubectl get pods -n accounts-dev -l app=accounts-api     # use the Service's selector as a filter
```

**What each line does:**

- `get endpoints` prints one line per Service with the addresses of the Pods behind it; `<none>` means the list is empty. (Newer clusters keep the list in objects called `EndpointSlices`: `kubectl get endpointslices -l kubernetes.io/service-name=accounts-api`; `kubectl get endpoints` still works.)
- `describe service` prints the Service's `Selector:` and `Endpoints:` fields together, which is the fastest side-by-side: read both lines.
- The third command is the **proof by the cluster itself**: copy the Service's selector into `-l`. The broken selector `app=accounts-api` returns `No resources found`, while `-l app.kubernetes.io/name=accounts-api` returns the two Pods. If `-l` finds Pods, the Service should too.

**5. Other reasons for an empty or useless list.**

| what you see | cause |
|---|---|
| endpoints `<none>`, Pods `0/1` | readiness failing ([section 8](#8-a-failing-readiness-probe)) |
| endpoints `<none>`, Pods `1/1`, selector differs | the label mismatch of this section |
| endpoints `<none>`, no Pods at all | the Deployment has 0 replicas, or the Pods are `Pending` ([section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)) |
| endpoints present, but connection refused | `targetPort` does not match the port the app listens on ([doc 14 section 3](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)) |
| Service in `accounts-prod`, Pods in `accounts-dev` | a Service only selects Pods of **its own** namespace ([doc 10 section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)) |
| endpoints present, name does not resolve | DNS, not selectors ([doc 14 section 6](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)) |

**6. The fix.** Change the selector, as in the `diff` of point 1. A good habit that avoids the whole class: give every object of one application the same small set of labels from one template (the Helm chart of [doc 19 section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) does this with a shared helper), so a selector cannot drift from the Pod labels.

### Connecting back

The simple version said a Service finds Pods by labels and that an inexact match leaves the list empty. The two jsonpath reads show the two sides, the simulation applies the matching rule to the real files and gets `<none>` for the broken one and two endpoints for the fixed one, and the diagram separates this cause from the failing-probe cause by one column of `get pods`. The switchboard holds: the people were at their desks; the sticker was wrong.
