# 09 — Pods, ReplicaSets and Deployments, part 5 of 6: resources, and the Deployment of the Accounts API

[Part 4](09%20pods%20and%20deployments_4.md) covered the probes. This part covers the other two settings that every real container needs: **requests and limits** (how much CPU and memory a container is promised and how much it may use, and what happens when it goes over), and then the finished **Deployment manifest of the Accounts API**, line by line, with the checks that were run on it. The Docker side of limits is in [doc 05](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count); what a limit is at the kernel level is in [doc 01](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget); the file defined here is what [doc 10](10%20services%20and%20ingress_1.md), [doc 11](11%20config%20secrets%20and%20storage_1.md), [doc 12](12%20kubectl%20and%20troubleshooting_1.md) and [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md) build on.

**Common questions about this part, and where each one is answered:**

- What is the difference between a request and a limit? → [section 8](#8-resource-requests-and-limits-and-oomkilled)
- What does `500m` mean, and what is the difference between `Mi` and `M`? → [section 8](#8-resource-requests-and-limits-and-oomkilled)
- What happens when a container goes over its CPU limit, and over its memory limit? → [section 8](#8-resource-requests-and-limits-and-oomkilled)
- What is `OOMKilled`, and what does exit code 137 mean? → [section 8](#8-resource-requests-and-limits-and-oomkilled)
- What are the QoS classes Guaranteed, Burstable and BestEffort? → [section 8](#8-resource-requests-and-limits-and-oomkilled)
- How were the numbers 128Mi, 256Mi, 100m and 500m chosen? → [section 8](#8-resource-requests-and-limits-and-oomkilled)
- Where is the finished Deployment of the Accounts API, and what does every line do? → [section 9](#9-the-deployment-manifest-for-the-accounts-api)
- What is the `securityContext`, and how does it relate to the Docker flags of doc 05? → [section 9](#9-the-deployment-manifest-for-the-accounts-api)
- What does the offline validation prove, and what can it not see? → [section 9](#9-the-deployment-manifest-for-the-accounts-api)

---

## 8. Resource requests and limits, and OOMKilled

### Simple version

Every container needs CPU (thinking time) and memory (working space). Kubernetes lets you say two things about each. A **request** is what you **ask to be reserved**: the scheduler uses it to find a machine that has that much free, and promises it to you. A **limit** is the **ceiling**: the most the container may ever use. The two ceilings behave very differently. If a container wants **more CPU** than its limit, it is **slowed down** (like a car held at the speed limit): it keeps working, only slower. If it wants **more memory** than its limit, it is **killed** (like a suitcase that cannot hold more): memory cannot be squeezed, so the program is stopped, and the reason shown is `OOMKilled`.

### Real-life example

A hotel. A **request** is the room you booked: the hotel guarantees it, and refuses your booking if no such room is free (the scheduler says `Pending`). A **limit** is the rule of the house: the CPU rule is "the kitchen serves you as fast as it can, but if you order for twenty people, the cook serves you slowly so the others are not starved" (throttling). The memory rule is "the room holds 256 litres of luggage; a bigger bag does not go in, and the porter throws it out" (the kill).

### Real-world use case

Two of the most common production problems are about this section. A Pod stuck in `Pending` because nodes have no room (the sum of requests is too high), and a Pod that restarts every few minutes with `OOMKilled` because its limit is below what the program really needs ([doc 12](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled), [doc 12](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)). A third is invisible: an API that is slow in bursts because its CPU limit throttles it. In interviews: "what is the difference between requests and limits?", "what happens when a container exceeds its memory limit? and its CPU limit?" are standard.

### Technical deep dive

![Requests are for the scheduler, limits are for the kernel](../diagrams/doc09_requests_limits.png)

**How to read this diagram:** two panels. On the left (blue), **requests are used when placing the Pod**: a grey node with 2000m CPU (two cores) and 8 GiB of memory; Pod A and Pod B each request 100m (green); a new Pod requests 1900m (red). The scheduler **adds up the requests**: 100 + 100 + 1900 = 2100, which is more than 2000, so the new Pod does not fit this node and stays `Pending`. On the right (red), **limits are enforced while the container runs**: above the **CPU limit** of 500m (amber box) the process is **throttled**, paused for part of every 100 ms period, "slow, not killed"; above the **memory limit** of 256Mi (red box) the kernel kills the process, exit code 137, and the kubelet restarts it. The sentence at the bottom is the summary: CPU can be squeezed, memory cannot.

**1. The units.** CPU is measured in **cores**: `1` is one core, `0.5` is half a core, and `500m` ("500 millicores") is the same half. `100m` is a tenth of a core. Memory is measured in bytes with a suffix: **`Mi` and `Gi` are binary** (1 Mi = 1,048,576 bytes), `M` and `G` are decimal (1 M = 1,000,000). So `256Mi` = 268,435,456 bytes. Mixing them up, `256M` against `256Mi`, is a 5 percent difference that causes confusing OOM kills close to the line. The first block of the run below was started with Docker's `--memory 256m` and the kernel reported exactly **268435456** bytes for it: Docker's `m` means binary mebibytes, like Kubernetes `Mi`.

**2. Requests: the scheduler's arithmetic.** The scheduler ([doc 08](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)) places a Pod on a node whose **allocatable** CPU and memory minus the requests of the Pods already there is at least the new Pod's request. It looks at **requests, not at actual use**: a node can be nearly idle and still refuse a Pod because the booked amounts are full. That is the `Pending` of the diagram. On a cluster the reason is visible in the Pod's events; this is a **sample from the Kubernetes page "Resource Management for Pods and Containers"** (https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/), whose troubleshooting section names the `FailedScheduling` event and the reason `Insufficient cpu`/`Insufficient memory`; it is **not run here**, and the numbers are examples:

```
Events:
  Type     Reason            Age   From               Message
  ----     ------            ----  ----               -------
  Warning  FailedScheduling  23s   default-scheduler  0/1 nodes are available: 1 Insufficient cpu.
```

**How to read this output:** `Warning FailedScheduling` comes from the `default-scheduler`; `0/1 nodes are available` means the scheduler checked one node and none fits; `Insufficient cpu` is the resource that ran out. The fix is a smaller request, a bigger node or fewer Pods ([doc 12 section 7](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)).

**3. Limits are enforced by the kernel: the Docker mirror (real runs).** Kubernetes does not enforce limits itself: it passes them to the container runtime, which sets Linux **cgroups** ([doc 01](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget)), the same mechanism behind `docker run --memory` and `--cpus` ([doc 05](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)). `resources_demo.sh` ran the Accounts API and a small program on the Docker engine with such limits. Each block says what it imitates.

```
--- 1. memory: the app under a limit (what kubelet and the runtime set for resources.limits.memory) ---
$ docker run -d --name d09-mem --memory 256m accounts-api:1.0
$ docker exec d09-mem cat /sys/fs/cgroup/memory/memory.limit_in_bytes     (the limit as the kernel sees it)
268435456
$ docker stats --no-stream --format "{{.Name}} memory={{.MemUsage}} cpu={{.CPUPerc}}" d09-mem
d09-mem memory=62.3MiB / 256MiB cpu=0.19%

--- 2. memory: the same app at a limit that is too small ---
$ docker inspect -f ... d09-mem48m      (limit 48m)
  status=exited exit=137 OOMKilled=true restarts=0
$ docker inspect -f ... d09-mem64m      (limit 64m)
  status=exited exit=137 OOMKilled=true restarts=0
$ docker inspect -f ... d09-mem96m      (limit 96m)
  status=running exit=0 OOMKilled=false restarts=0

--- 3. memory: a program that asks for more than its limit ---
$ docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print(\"allocated\")"
shell exit code: 137
$ docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom
OOMKilled=true exit=137

--- 4. cpu: the same busy loop with no limit and with a quarter of a core ---
$ docker run --rm pybase:2 python3 -c "<busy loop>"
busy loop: wall clock 0.59 s, cpu time used 0.59 s
$ docker run --rm --cpus 0.25 pybase:2 python3 -c "<busy loop>; print the cpu.stat counters>"
busy loop: wall clock 3.06 s, cpu time used 0.77 s
nr_periods 32
nr_throttled 32
throttled_time 2290655141
nr_bursts 0
burst_time 0

--- 5. the arithmetic kubernetes uses to turn requests into cpu weights (cgroup v1 shares = millicores * 1024 / 1000) ---
request  100m  ->  cpu.shares 102
request  250m  ->  cpu.shares 256
request  500m  ->  cpu.shares 512
request 1000m  ->  cpu.shares 1024
```

**How to read this output:**

- **1. Memory, `--memory 256m`** (what `limits.memory: 256Mi` becomes): inside the container the kernel's own file shows **268435456** bytes, the 256 MiB of the limit (this machine uses cgroup version 1, so the file is `memory.limit_in_bytes`; on a machine with cgroup version 2 the file is named differently, `memory.max`). `docker stats` shows the idle Accounts API using about **62 MiB** of the 256: so the limit has about four times the idle need.
- **2. The same app at limits that are too small:** at **48m and 64m** the container ended `exited`, **exit 137, `OOMKilled=true`**; at **96m** it is `running`. A surprise worth keeping: the idle app used 62 MiB of 256, yet **64m was not enough** to start it: starting needs more memory than idling (imports, the OpenAPI schema being built, the file cache that cgroups also count). A limit has to be chosen from the **peak**, not from a look at a quiet process.
- **3. A program that asks for more than it may have:** `bytearray(200 MB)` under a 50 MB limit never printed `allocated`: the shell exit code is **137** and Docker reports `OOMKilled=true`. **137 = 128 + 9**: the process was ended by signal number 9 (SIGKILL), which is what the kernel's out-of-memory killer sends; the container is killed **instantly**, with no chance to handle a signal, which is why `OOMKilled` can lose a request that was in flight.
- **4. CPU, the same busy loop:** with no limit it ran **0.59 s of wall-clock time using 0.59 s of CPU**. With `--cpus 0.25` it still needed about **0.77 s of CPU** but took **3.06 s on the wall clock**, about four times as long, because it was allowed a quarter of a core. The counters from the kernel say why: `nr_periods 32` periods of 100 ms elapsed, `nr_throttled 32` of them ended with the process **throttled** (paused), and `throttled_time 2290655141` nanoseconds (**2.29 seconds**) were spent paused. The program was never killed: that is **throttling**. (A previous run of the same script gave 3.48 s and 24 of 36 periods throttled: the numbers move between runs, the shape does not.) In a web service this shows up as **slow responses in bursts**, not as errors.
- **5. The arithmetic of a CPU request:** a request does not reserve cores; it becomes a **weight**. On cgroup version 1 the kubelet turns millicores into `cpu.shares` with `shares = millicores × 1024 / 1000` (the formula is from the kubelet's source code, not from a documentation page; the block is only arithmetic). Under contention, a container with a request of 500m gets about **five times the CPU time of one with 100m**. With free CPU, a container may use more than its request, up to its limit.

**4. What Kubernetes does with an OOM kill.** The container is **terminated** with reason `OOMKilled` and exit code 137; the kubelet restarts it according to the restart policy ([section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)), with the growing delay, so a Pod whose limit is too low shows `OOMKilled` and then `CrashLoopBackOff`. The Kubernetes page above explains the difference this way: the `OOMKilled` reason shows that **the container tried to use more memory than its limit**, and memory limits are enforced reactively by the kernel, so an over-allocating container may not be killed at the very moment it crosses the line. A related but different event: if a **node** runs short of memory, the kubelet may **evict** whole Pods, starting with those that use more than they requested (next point). A sample of the status, **written from the documented fields, not run here**:

```
$ kubectl get pods -n accounts-dev
NAME                           READY   STATUS      RESTARTS      AGE
accounts-api-6d9c7b5f4-x2x8k   0/1     OOMKilled   3 (27s ago)   4m

$ kubectl describe pod accounts-api-6d9c7b5f4-x2x8k -n accounts-dev     (the part about the container)
    Last State:     Terminated
      Reason:       OOMKilled
      Exit Code:    137
    Restart Count:  3
```

**How to read this output:** `STATUS OOMKilled` is the reason of the last termination, shown while the container waits for its next restart; `RESTARTS 3 (27s ago)` says it was restarted three times and the last one 27 seconds ago. In `describe`, `Last State: Terminated` with `Reason: OOMKilled` and `Exit Code: 137` are the same facts; the 137 matches the exit code of the Docker run above. Which of the `Limits` of the container to raise, and how to tell a leak from a too-small limit, is [doc 12](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled).

**5. Quality of Service classes.** From the requests and limits Kubernetes derives a **QoS class** for each Pod; it decides who is evicted first when a node is short of memory (documented at https://kubernetes.io/docs/concepts/workloads/pods/pod-qos/). `Guaranteed`: every container has CPU and memory limits and requests equal to them. `BestEffort`: nothing set anywhere (the first to go). `Burstable`: everything in between. `qos_class.py` is a **teaching reimplementation of that documented rule** (not Kubernetes code); it reads the real manifest:

```
accounts-api-deployment.yaml: Burstable
no resources at all                                -> BestEffort
limits only (requests default to the limits)       -> Guaranteed
requests equal limits                              -> Guaranteed
requests only                                      -> Burstable
memory limit only, no cpu settings                 -> Burstable
```

**How to read this output:** the Accounts API Deployment (requests lower than limits) is **Burstable**. Below it, five variants of the same container: nothing set is `BestEffort`; **limits only** is `Guaranteed` because a missing request defaults to the limit; requests equal to limits is `Guaranteed`; requests only is `Burstable`; and a memory limit with no CPU settings is `Burstable` (every container needs **both** resources set to reach Guaranteed). A request lower than the limit gives a Pod room to use spare CPU and memory, at the price of being evicted before a Guaranteed Pod.

**6. How the numbers for the Accounts API were chosen, and what they are worth.** Requests **100m CPU and 128Mi memory**, limits **500m CPU and 256Mi memory**. The memory numbers come from the measurements above: about 62 MiB idle, a start that failed at 64m and passed at 96m, so a 128Mi request is about twice the idle need, and the 256Mi limit leaves about **2.7 times the 96m that was enough to start**. CPU: the idle app used 0.19 percent of a core, so 100m is a generous reservation, and 500m lets a burst use half a core. Be honest about the limits of that: **these were not measured under load**. The Accounts API handles real requests, password hashing and database calls ([doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), and its real peak is unknown until a load test and the metrics of a real cluster say so. They are a **starting point to be corrected by measurement**, not a recommendation. Two choices to know: many teams set **no CPU limit** (to avoid the throttling shown above) but keep a memory limit; [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)'s own version of this file does exactly that. This doc keeps both limits so that both effects can be explained and shown. And a namespace can set defaults and totals with a LimitRange and a ResourceQuota ([doc 08](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)).

**7. The Docker flags and the Kubernetes fields side by side.**

| Docker flag ([doc 05](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)) | Kubernetes field | what it does |
|---|---|---|
| `--memory 256m` | `resources.limits.memory: 256Mi` | kill above it (OOMKilled) |
| `--cpus 0.5` | `resources.limits.cpu: 500m` | throttle above it |
| `--cpu-shares` (a weight) | `resources.requests.cpu` | weight under contention, and the scheduler's booking |
| (no equivalent) | `resources.requests.memory` | the scheduler's booking; and who is evicted first |
| `--pids-limit 100` | (a node setting, not in the container spec) | cap on the number of processes |

### Connecting back

The simple version said a request is what you reserve and a limit is the ceiling, CPU slows down and memory kills. The diagram splits the world into "for the scheduler" and "for the kernel". The runs prove the kernel half with real measurements: the 268435456 bytes, the 137 and `OOMKilled=true`, and 0.59 s turning into 3.06 s with 2.29 s of throttling. The hotel holds: the booking is checked against free rooms (Pending), the luggage rule throws out the bag that does not fit (OOMKilled) and the kitchen simply serves you slower (throttled). The one surprise kept on purpose is that an idle 62 MiB app could not start under 64m.

---

## 9. The Deployment manifest for the Accounts API

### Simple version

This is the finished file: the **Deployment of the Accounts API**. It says: run **two copies** of the image `accounts-api:1.0` in the namespace `accounts-dev`; replace them **one at a time** when the image changes, never going below two ready; ask each copy three questions (**started? ready? alive?**) on the path `/docs`; reserve a little CPU and memory and cap both; and run the container with **safe settings** (not as root, no extra powers, a read-only file system with one writable scratch folder). Everything the other docs add (settings, secrets, the database, the Service) is deliberately **not** here yet.

### Real-life example

The job card handed to a team of two: where to work (namespace), who they are (labels), how many (two), how to swap a worker (one at a time), how to check each worker (three questions), what they may spend (requests and limits) and the safety rules of the workshop (security context). The other departments, the address of the shop (Service), the key cabinet (Secret) and the stockroom (database), will each add a line to the same card later.

### Real-world use case

This file is the template of almost every web service on Kubernetes. A pipeline edits one line of it per release, an operator reads it to see why a Pod restarts, a reviewer checks the limits and the probes. Being able to read it **line by line** and say why each setting is there is what separates "I have used Kubernetes" from "I understand a Deployment", and it is the answer to "walk me through the YAML of one of your services".

### Technical deep dive

![Where each part of the Deployment file is explained](../diagrams/doc09_manifest_map.png)

**How to read this diagram:** eight rows, each a block of the file on the left (coloured as in the rest of the series) with the place where it is explained on the right (grey). **metadata, replicas, selector** (purple): this doc's Deployments section, and doc 08 for labels. **strategy RollingUpdate 1 / 0** (amber): Rollouts and rollbacks. **template labels, same as the selector** (blue): doc 08 for labels and doc 10, where the Service selects them. **image accounts-api:1.0, port 8000** (green): doc 02 for the image, this doc for the Pod. **startup, readiness, liveness on /docs** (green): Probes. **resources** (amber): Resource requests and limits. **securityContext, tmp volume** (purple): the table in point 3 below and the Docker flags of doc 05. **not yet: env, ConfigMap, Secret** (grey): docs 11 and 13 add them.

**1. The file.** `accounts-api-deployment.yaml` (80 lines). It is in `kubernetes/basics/` and was validated against Kubernetes 1.34 and 1.37 in strict mode (point 4).

```
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8      app.kubernetes.io/part-of: accounts
 9  spec:
10    replicas: 2
11    revisionHistoryLimit: 5
12    strategy:
13      type: RollingUpdate
14      rollingUpdate:
15        maxSurge: 1
16        maxUnavailable: 0
17    selector:
18      matchLabels:
19        app.kubernetes.io/name: accounts-api
20    template:
21      metadata:
22        labels:
23          app.kubernetes.io/name: accounts-api
24          app.kubernetes.io/part-of: accounts
25          app.kubernetes.io/version: "1.0"
26      spec:
27        terminationGracePeriodSeconds: 30
28        securityContext:
29          runAsNonRoot: true
30          runAsUser: 10001
31          runAsGroup: 10001
32          seccompProfile:
33            type: RuntimeDefault
34        containers:
35          - name: accounts-api
36            image: accounts-api:1.0
37            imagePullPolicy: IfNotPresent
38            ports:
39              - name: http
40                containerPort: 8000
41            resources:
42              requests:
43                cpu: 100m
44                memory: 128Mi
45              limits:
46                cpu: 500m
47                memory: 256Mi
48            startupProbe:
49              httpGet:
50                path: /docs
51                port: http
52              periodSeconds: 2
53              timeoutSeconds: 2
54              failureThreshold: 30
55            readinessProbe:
56              httpGet:
57                path: /docs
58                port: http
59              periodSeconds: 5
60              timeoutSeconds: 2
61              failureThreshold: 3
62            livenessProbe:
63              httpGet:
64                path: /docs
65                port: http
66              periodSeconds: 10
67              timeoutSeconds: 2
68              failureThreshold: 3
69            securityContext:
70              allowPrivilegeEscalation: false
71              readOnlyRootFilesystem: true
72              capabilities:
73                drop: ["ALL"]
74            volumeMounts:
75              - name: tmp
76                mountPath: /tmp
77        volumes:
78          - name: tmp
79            emptyDir:
80              sizeLimit: 16Mi
```

**What each part does:**

- Lines 1 to 8: the kind, the **name** `accounts-api` and the **namespace** `accounts-dev` ([doc 08](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)); the Deployment's own labels, the recommended `app.kubernetes.io/` ones ([doc 08](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)).
- Lines 10 and 11: **two copies**; keep the **five** newest old ReplicaSets for rollback ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)).
- Lines 12 to 16: **RollingUpdate** with `maxSurge: 1` and `maxUnavailable: 0`: at most 3 Pods, at least 2 ready, at every moment ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)). This needs room for one extra Pod.
- Lines 17 to 19: the **selector**: **one** label, `app.kubernetes.io/name: accounts-api`. The Service of [doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) selects exactly this label. It cannot be changed later.
- Lines 20 to 25: the **Pod template** and its labels: the selector's label **plus** `part-of` and a `version` label. The `"1.0"` is in quotes because YAML would read a bare `1.0` as a number and the validator would reject it ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)). Adding or changing a label here is a template change, so it rolls out ([section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)).
- Line 27: `terminationGracePeriodSeconds: 30`, the wait between SIGTERM and SIGKILL ([section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)), written out so that it is visible.
- Lines 28 to 33: the **Pod-level security context** ([section 9](#9-the-deployment-manifest-for-the-accounts-api) point 3).
- Lines 34 to 40: the one container, named `accounts-api` (the name the pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) and the commands of [doc 12](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) use), the image `accounts-api:1.0` (on a local cluster, loaded with `kind load docker-image`, [doc 08](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop); in the pipeline it becomes `artifactory.example.com/docker-virtual/accounts-api:1.0`), `IfNotPresent`, and the port **8000 named `http`**, so that probes and Services can say `http`.
- Lines 41 to 47: **resources**, the numbers of [section 8](#8-resource-requests-and-limits-and-oomkilled).
- Lines 48 to 68: the **three probes** on `/docs`, port `http`, with the numbers worked out in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup): 60 s start budget, readiness every 5 s, liveness every 10 s.
- Lines 69 to 73: the **container-level security context**.
- Lines 74 to 80: a volume called `tmp` (an `emptyDir` with a size limit of 16 MiB) mounted at `/tmp`: the one writable place when the root file system is read-only.

**2. The names other docs rely on.** These are published to the other docs and must not change from doc to doc:

| what | value |
|---|---|
| namespace | `accounts-dev` (the file `namespace-accounts-dev.yaml`; `accounts-prod` is the production one) |
| Deployment and container name | `accounts-api` |
| selector (and the label to select with) | `app.kubernetes.io/name: accounts-api` |
| container port | 8000, named `http` |
| probes | startup, readiness, liveness: `httpGet /docs` on `http` |
| image | `accounts-api:1.0` |
| replicas / strategy | 2 / RollingUpdate, `maxSurge 1`, `maxUnavailable 0` |

**3. The security context: the Docker flags of doc 05, as Kubernetes fields.** [Doc 05](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) ran the Accounts API with a set of flags and listed their Kubernetes equivalents. Here they are in the file, and the same flags were run again, for real, on the **unchanged** `accounts-api:1.0` image (a Docker run, not a Pod):

| Docker flag ([doc 05](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user), [doc 05](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) | Kubernetes field | line of the file |
|---|---|---|
| `--user 10001:10001` | `securityContext.runAsUser: 10001`, `runAsGroup: 10001` | 30, 31 |
| (a check that the user is not root) | `runAsNonRoot: true`: the kubelet refuses to start a container that would run as root | 29 |
| default seccomp profile | `seccompProfile.type: RuntimeDefault` | 32 to 33 |
| `--security-opt no-new-privileges:true` | `allowPrivilegeEscalation: false` | 70 |
| `--read-only` | `readOnlyRootFilesystem: true` | 71 |
| `--cap-drop ALL` | `capabilities.drop: ["ALL"]` | 72 to 73 |
| `--tmpfs /tmp` | an `emptyDir` volume mounted at `/tmp` | 74 to 80 |

```
$ docker run -d --name d09-sec --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true -p 127.0.0.1:20904:8000 accounts-api:1.0
$ curl -s -o /dev/null -w "GET /docs -> %{http_code}\n" http://127.0.0.1:20904/docs
GET /docs -> 200
$ docker exec d09-sec id
uid=10001 gid=10001 groups=10001
$ docker inspect -f "user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}}" d09-sec
user=10001:10001 readonly=true capdrop=[ALL] secopt=[no-new-privileges:true]
$ docker exec d09-sec python3 -c "open(\"/code/x.txt\",\"w\")"     (writing to the root filesystem)
OSError: [Errno 30] Read-only file system: '/code/x.txt'
$ docker exec d09-sec python3 -c "open(\"/tmp/x.txt\",\"w\").write(\"ok\"); print(\"wrote /tmp/x.txt\")"     (writing to the tmpfs)
wrote /tmp/x.txt
```

**How to read this output:** with all of those flags the **unchanged** image still answers `GET /docs -> 200`; `id` says `uid=10001 gid=10001`; `docker inspect` confirms the settings (`readonly=true`, `capdrop=[ALL]`, `secopt=[no-new-privileges:true]`); a write to the application folder fails with `Read-only file system`, and a write to `/tmp` succeeds. The tmpfs here was started with `mode=1777`, because of this second run, a real surprise:

```
$ docker run -d --name d09-sec2 --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m accounts-api:1.0     (same, but the tmpfs has no mode=1777)
$ docker exec d09-sec2 ls -ld /tmp
drwxr-xr-x 2 root root 40 Dec 27 15:26 /tmp
$ docker exec d09-sec2 python3 -c "open(\"/tmp/x.txt\",\"w\")"
PermissionError: [Errno 13] Permission denied: '/tmp/x.txt'
```

**How to read this output:** without `mode=1777` Docker's tmpfs `/tmp` is owned by **root with mode 755** (`drwxr-xr-x 2 root root`), so the non-root user 10001 gets `Permission denied` when it writes there. The Accounts API **still answered `/docs`** in that first try, so it does not need `/tmp` to start; the scratch volume is a safety margin. What a Kubernetes `emptyDir` does about permissions for a non-root user was **not tested here** (there is no cluster); if a write to `/tmp` fails on a real cluster, the usual remedy is `fsGroup` in the Pod's security context. The honest limit of this proof: it shows that the **application** works under those settings in Docker, not that Kubernetes accepts the file; that is the next point.

**4. What was checked offline, and what each check can and cannot see.**

```
$ kubernetes-validate --strict -k 1.34 namespace-accounts-dev.yaml
INFO namespace-accounts-dev.yaml passed for resource namespace/accounts-dev against version 1.34
$ kubernetes-validate --strict -k 1.37 namespace-accounts-dev.yaml
INFO namespace-accounts-dev.yaml passed for resource namespace/accounts-dev against version 1.37
$ kubernetes-validate --strict -k 1.34 accounts-api-deployment.yaml
INFO accounts-api-deployment.yaml passed for resource deployment/accounts-api against version 1.34
$ kubernetes-validate --strict -k 1.37 accounts-api-deployment.yaml
INFO accounts-api-deployment.yaml passed for resource deployment/accounts-api against version 1.37
$ kubernetes-validate --strict -k 1.34 pod-sidecar.yaml
INFO pod-sidecar.yaml passed for resource pod/accounts-api-with-sidecar against version 1.34
$ kubernetes-validate --strict -k 1.37 pod-sidecar.yaml
INFO pod-sidecar.yaml passed for resource pod/accounts-api-with-sidecar against version 1.37
$ kubernetes-validate --strict -k 1.34 pod-init.yaml
INFO pod-init.yaml passed for resource pod/accounts-api-with-init against version 1.34
$ kubernetes-validate --strict -k 1.37 pod-init.yaml
INFO pod-init.yaml passed for resource pod/accounts-api-with-init against version 1.37
$ kubernetes-validate --strict -k 1.34 replicaset-demo.yaml
INFO replicaset-demo.yaml passed for resource replicaset/accounts-api-rs-demo against version 1.34
$ kubernetes-validate --strict -k 1.37 replicaset-demo.yaml
INFO replicaset-demo.yaml passed for resource replicaset/accounts-api-rs-demo against version 1.37
$ kubernetes-validate --strict -k 1.34 deployment-recreate.yaml
INFO deployment-recreate.yaml passed for resource deployment/accounts-api-recreate-demo against version 1.34
$ kubernetes-validate --strict -k 1.37 deployment-recreate.yaml
INFO deployment-recreate.yaml passed for resource deployment/accounts-api-recreate-demo against version 1.37
--- files that should fail, and files the schema cannot judge ---
$ kubernetes-validate --strict -k 1.34 bad-probe-typo.yaml
ERROR bad-probe-typo.yaml did not validate for resource deployment/accounts-api-bad against version 1.34: spec.template.spec.containers.0.readinessProbe: Additional properties are not allowed ('periodSecond' was unexpected)
exit code: 1
$ kubernetes-validate --strict -k 1.34 bad-both-zero.yaml
INFO bad-both-zero.yaml passed for resource deployment/accounts-api-bad against version 1.34
exit code: 0
$ kubernetes-validate --strict -k 1.34 bad-selector-mismatch.yaml
INFO bad-selector-mismatch.yaml passed for resource deployment/accounts-api-bad against version 1.34
exit code: 0
$ kubernetes-validate -k 1.34 bad-probe-typo.yaml    (without --strict)
INFO bad-probe-typo.yaml passed for resource deployment/accounts-api-bad against version 1.34
exit code: 0
```

**How to read this output:**

- Every good file passed `kubernetes-validate --strict` against **both 1.34 and 1.37**: the namespace, the Deployment, the two Pods, the bare ReplicaSet and the `Recreate` Deployment (twelve `INFO ... passed` lines: six files, two versions each; no error line among them).
- **`bad-probe-typo.yaml`** (a probe written `periodSecond` without the final s): **rejected in strict mode** (`Additional properties are not allowed ('periodSecond' was unexpected)`, exit code 1). **Without `--strict` the same file passes** (exit code 0): the validator ignores fields it does not know. Always use `--strict`.
- **`bad-both-zero.yaml`** (`maxSurge: 0` and `maxUnavailable: 0`) and **`bad-selector-mismatch.yaml`** (a selector that names `accounts-api` while the template says `account-api`) **both PASS**. These are real errors that the **API server** would refuse, but a JSON schema describes the **shape** of each field, not rules between two fields. A green offline validation is therefore **necessary, not sufficient**. Two reimplementations of the missing rules:

```
$ python3 check_deployment.py accounts-api-deployment.yaml deployment-recreate.yaml bad-both-zero.yaml bad-selector-mismatch.yaml
accounts-api-deployment.yaml: ok
deployment-recreate.yaml: ok
bad-both-zero.yaml: PROBLEM
    - maxSurge and maxUnavailable are both 0: the rollout could never move
bad-selector-mismatch.yaml: PROBLEM
    - selector {'app.kubernetes.io/name': 'accounts-api'} does not match the template labels {'app.kubernetes.io/name': 'account-api'}
```

**How to read this output:** `check_deployment.py` (a small reimplementation of two rules the API server enforces, not Kubernetes code) says `ok` for the real Deployment and for the `Recreate` one, and `PROBLEM` for the two broken files, with the reason: "maxSurge and maxUnavailable are both 0: the rollout could never move", and "selector ... does not match the template labels". On a cluster the real, complete check is `kubectl apply --dry-run=server -f file`, which asks the actual API server ([doc 08 section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)); it was not available here.

The last offline check loads the file into the **official client's classes** (a real use of the `kubernetes` Python package, no cluster):

```
type of the object: V1Deployment
name / namespace  : accounts-api / accounts-dev
replicas          : 2
strategy          : RollingUpdate maxSurge = 1 maxUnavailable = 0
selector          : {'app.kubernetes.io/name': 'accounts-api'}
container         : accounts-api accounts-api:1.0 port 8000 named http
requests / limits : {'cpu': '100m', 'memory': '128Mi'} / {'cpu': '500m', 'memory': '256Mi'}
startup_probe     : GET /docs port http every 2s, timeout 2s, failureThreshold 30
readiness_probe   : GET /docs port http every 5s, timeout 2s, failureThreshold 3
liveness_probe    : GET /docs port http every 10s, timeout 2s, failureThreshold 3
pod securityContext      : 10001 True RuntimeDefault
container securityContext: True False ['ALL']
round trip back to json keeps the camelCase names: ['maxSurge', 'maxUnavailable']
selector matches the template labels: True
a probe built without timeoutSeconds, read back by the client: timeout_seconds = None (the API server fills in its default, 1)
```

**How to read this output:** the file parsed into a real `V1Deployment` object, and its fields read back as Python attributes (snake_case names such as `max_surge`, which the client maps to the camelCase YAML names; the round trip at the end keeps `maxSurge` and `maxUnavailable`). The numbers match the file: 2 replicas, `RollingUpdate` 1 and 0, port 8000 named `http`, the three probes with their periods, both resource blocks, the `10001 True RuntimeDefault` of the Pod security context and `True False ['ALL']` of the container's (read-only root file system, no privilege escalation, all capabilities dropped). The last line shows why timing fields are written out in the file: a probe built without `timeoutSeconds` reads back as `None`, and only the API server fills in its default.

**5. Applying it, on a cluster: a labelled documentation sample.**

```
$ kubectl apply -f namespace-accounts-dev.yaml
namespace/accounts-dev created
$ kubectl apply -f accounts-api-deployment.yaml
deployment.apps/accounts-api created
$ kubectl get deployment,replicaset,pods -n accounts-dev
NAME                           READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/accounts-api   2/2     2            2           52s

NAME                                      DESIRED   CURRENT   READY   AGE
replicaset.apps/accounts-api-6d9c7b5f4    2         2         2       52s

NAME                                READY   STATUS    RESTARTS   AGE
pod/accounts-api-6d9c7b5f4-k2x7p    1/1     Running   0          52s
pod/accounts-api-6d9c7b5f4-r8w4m    1/1     Running   0          52s
```

**How to read this output:** a **sample, not run here**, in the layout of the Deployments page (https://kubernetes.io/docs/concepts/workloads/controllers/deployment/), with the Accounts API's names; the hash `6d9c7b5f4` and the suffixes are examples. The **namespace must exist first** (the file `namespace-accounts-dev.yaml`), otherwise the second command fails with "namespace not found". Then the whole chain of [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) appears in one listing: the Deployment (`2/2`), one ReplicaSet named after it with the template's hash (`DESIRED 2`, `CURRENT 2`, `READY 2`) and two Pods named after the ReplicaSet with random suffixes. A second ReplicaSet with `0` Pods would appear after the first rollout.

**6. Where this file is extended.** [Doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) adds a Service that selects `app.kubernetes.io/name: accounts-api` and shows what happens when it selects nothing. [Doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) adds the settings of [doc 02](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) from a ConfigMap and a Secret. [Doc 12](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff) copies the file and breaks it in four ways to read the symptoms. [Doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) adds the database and the final version used by the pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes); its version differs in a few details (an image path in Artifactory, `envFrom`, a service account, and probes with fixed delays instead of a startup probe), and the names of point 2 stay the same.

### Connecting back

The simple version said the file runs two copies, replaces them one at a time, asks three questions, reserves and caps resources, and uses safe settings. The line-by-line list maps each of those sentences to its lines, and the map diagram points at the section that explains each block. The security table connects the file to the Docker flags of doc 05 and proves with a real run that the unchanged image survives all of them (and keeps one real surprise about `/tmp`). The validation run is the part to remember for interviews: strict mode catches the typo, nothing offline catches the two mistakes between fields, and that is why `--dry-run=server` exists. The job card holds: the other departments will each add a line to it later.
