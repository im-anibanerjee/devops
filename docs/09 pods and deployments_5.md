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
- Where is every helper file of this doc shown in full, line by line? → [section 10](#10-every-helper-file-of-this-doc-in-full)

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
- Lines 34 to 40: the one container, named `accounts-api` (the name the pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) and the commands of [doc 12](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) use), the image `accounts-api:1.0` (on a local cluster, loaded with `kind load docker-image`, [doc 08](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop); in the pipeline it becomes `artifactory.example.com/docker-virtual/accounts-api:1.0`), `IfNotPresent`, and the port **8000 named `http`**, so that probes and Services can say `http`.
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

**6. Where this file is extended.** [Doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) adds a Service that selects `app.kubernetes.io/name: accounts-api` and shows what happens when it selects nothing. [Doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) adds the settings of [doc 02](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) from a ConfigMap and a Secret. [Doc 12](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff) copies the file and breaks it in four ways to read the symptoms. [Doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) adds the database and the final version used by the pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes); its version differs in a few details (an image path in Artifactory, `envFrom`, a service account, and probes with fixed delays instead of a startup probe), and the names of point 2 stay the same.

### Connecting back

The simple version said the file runs two copies, replaces them one at a time, asks three questions, reserves and caps resources, and uses safe settings. The line-by-line list maps each of those sentences to its lines, and the map diagram points at the section that explains each block. The security table connects the file to the Docker flags of doc 05 and proves with a real run that the unchanged image survives all of them (and keeps one real surprise about `/tmp`). The validation run is the part to remember for interviews: strict mode catches the typo, nothing offline catches the two mistakes between fields, and that is why `--dry-run=server` exists. The job card holds: the other departments will each add a line to it later.

---

## 10. Every helper file of this doc, in full

### Simple version

Fifteen small files in `kubernetes/basics/` were used to prove things in this doc and were shown only in pieces: three broken Deployments, a script that runs the schema checker on every file, three small Python checkers (two rules a schema cannot see, the Quality of Service class, the official client's classes), a probe timeline simulation, a slow server, and six shell scripts that imitate a Pod, the probes, limits and security flags with plain Docker. This section shows every one of them complete, says what each line does, and says in which section it was used. After reading it you can recreate the folder from this doc alone. The main files (`accounts-api-deployment.yaml`, the Pods, the ReplicaSet, `rollout_sim.py` and the others) are shown in full in their own sections.

### Real-life example

A new bridge is tested with a set of checks: a model of the bridge to see where it bends (the simulations), a few trial weights (the Docker scripts), a checklist of rules the inspector's form cannot show (the Python checkers), and a few deliberately wrong blueprints to see whether the inspector notices (the three broken Deployments). Each of these is laid out here, line by line.

### Real-world use case

A pipeline that checks Kubernetes files before they reach a cluster has the same layers: a schema check on every file, extra checks for the rules between fields, a set of known-bad files that must fail, and, where a cluster is not available, small scripts or simulations that show the behaviour. In the real world the last step is `kubectl apply --dry-run=server`, which needs a cluster ([doc 08 section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)).

### Technical deep dive

All files are in `kubernetes/basics/` ([section 1](09%20pods%20and%20deployments_1.md#1-what-doc-09-adds-and-where-it-lives-the-folder-after-doc-09)); lines are counted from 1 at the top of each file. Nothing here ran on a cluster: the YAML files were checked with `kubernetes-validate` (Kubernetes 1.34 and 1.37), the Python files ran as plain Python, and the shell scripts ran with Docker on the shared engine using the stand-in `pybase:2` (real equivalent `python:3.13-slim`) and the real `accounts-api:1.0`. Host ports 20901 to 20904 are the workspace's range for this doc; on your own machine any free port will do, and the `d09-` prefix of names is the workspace's rule for the shared engine.

**1. `kubernetes/basics/bad-probe-typo.yaml` is a Deployment with a probe field spelled wrong.** Line 23 says `periodSecond` instead of `periodSeconds`. The validator rejects it with `--strict` and lets it pass without `--strict` ([section 9](#9-the-deployment-manifest-for-the-accounts-api)).

```
apiVersion: apps/v1
kind: Deployment
metadata:
  name: accounts-api-bad
  namespace: accounts-dev
spec:
  replicas: 2
  selector:
    matchLabels:
      app.kubernetes.io/name: accounts-api
  template:
    metadata:
      labels:
        app.kubernetes.io/name: accounts-api
    spec:
      containers:
        - name: accounts-api
          image: accounts-api:1.0
          readinessProbe:
            httpGet:
              path: /docs
              port: 8000
            periodSecond: 5
            failureThreshold: 3
```

**What each line does:**

- Lines 1 to 5 name the kind (`Deployment` of `apps/v1`), the name `accounts-api-bad` and the namespace `accounts-dev`.
- Lines 6 and 7 start the desired state with two replicas.
- Lines 8 to 10 are the selector: Pods with the label `app.kubernetes.io/name: accounts-api`.
- Lines 11 to 14 are the Pod template with the same label, so the selector matches.
- Lines 15 to 18 describe the container `accounts-api` from the image `accounts-api:1.0`.
- Lines 19 to 22 are a readiness probe that sends an HTTP GET to `/docs` on port 8000.
- Line 23, `periodSecond: 5`, is the **planted mistake**: the field is `periodSeconds`. Line 24 is a correct field, `failureThreshold: 3`.

**2. `kubernetes/basics/bad-both-zero.yaml` is a Deployment whose rolling update could never move.** `maxSurge: 0` and `maxUnavailable: 0` together forbid both an extra Pod and a missing Pod, so no step is possible. The API server refuses this, but the schema validator **passes** it, because the rule is between two fields ([section 9](#9-the-deployment-manifest-for-the-accounts-api); the arithmetic of the rolling update is [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)).

```
apiVersion: apps/v1
kind: Deployment
metadata:
  name: accounts-api-bad
  namespace: accounts-dev
spec:
  replicas: 2
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 0
      maxUnavailable: 0
  selector:
    matchLabels:
      app.kubernetes.io/name: accounts-api
  template:
    metadata:
      labels:
        app.kubernetes.io/name: accounts-api
    spec:
      containers:
        - name: accounts-api
          image: accounts-api:1.0
```

**What each line does:**

- Lines 1 to 5 are the kind, name and namespace, as above. Lines 6 and 7 start the desired state with two replicas.
- Lines 8 to 12 set the update strategy: `RollingUpdate`, with `maxSurge: 0` (line 11, no extra Pod) and `maxUnavailable: 0` (line 12, no missing Pod). Lines 11 and 12 together are the **planted mistake**.
- Lines 13 to 15 are the selector; lines 16 to 19 the template and its matching label.
- Lines 20 to 23 describe the container `accounts-api` from the image `accounts-api:1.0`.

**3. `kubernetes/basics/bad-selector-mismatch.yaml` is a Deployment whose selector does not match its own Pods.** The selector asks for `accounts-api` (line 10) and the template is labelled `account-api` (line 14), one letter short. The schema validator passes it; the API server would refuse it ([section 9](#9-the-deployment-manifest-for-the-accounts-api), and [doc 08 section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations) for labels and selectors).

```
apiVersion: apps/v1
kind: Deployment
metadata:
  name: accounts-api-bad
  namespace: accounts-dev
spec:
  replicas: 2
  selector:
    matchLabels:
      app.kubernetes.io/name: accounts-api
  template:
    metadata:
      labels:
        app.kubernetes.io/name: account-api
    spec:
      containers:
        - name: accounts-api
          image: accounts-api:1.0
```

**What each line does:**

- Lines 1 to 5 are the kind, name and namespace. Lines 6 and 7 start the desired state with two replicas.
- Lines 8 to 10 are the selector. Line 10 asks for the label value `accounts-api`.
- Lines 11 to 14 are the Pod template. Line 14 labels the Pods `account-api`: this is the **planted mistake**.
- Lines 15 to 18 describe the container `accounts-api` from the image `accounts-api:1.0`.

**4. `kubernetes/basics/validate_all.sh` runs the schema validator on every file of this doc.** Used in [section 9](#9-the-deployment-manifest-for-the-accounts-api). It is written for `bash` (line 4 uses `PIPESTATUS`, a bash feature), run from this folder, and needs the pip package `kubernetes-validate`. Its output is the run shown there.

```
V=${V:-kubernetes-validate}
for f in namespace-accounts-dev accounts-api-deployment pod-sidecar pod-init replicaset-demo deployment-recreate; do for v in 1.34 1.37; do echo "\$ kubernetes-validate --strict -k $v $f.yaml"; $V --strict -k $v $f.yaml 2>&1; done; done
echo "--- files that should fail, and files the schema cannot judge ---"
for f in bad-probe-typo bad-both-zero bad-selector-mismatch; do echo "\$ kubernetes-validate --strict -k 1.34 $f.yaml"; $V --strict -k 1.34 $f.yaml 2>&1 | cut -c1-260; echo "exit code: ${PIPESTATUS[0]}"; done
echo '$ kubernetes-validate -k 1.34 bad-probe-typo.yaml    (without --strict)'
$V -k 1.34 bad-probe-typo.yaml 2>&1 | cut -c1-200; echo "exit code: ${PIPESTATUS[0]}"
```

**What each line does:**

- Line 1 sets `V` to the validator command, unless the caller has already set `V` (for example to a full path).
- Line 2 loops over six good files and, for each, over two Kubernetes versions. It prints the command it is about to run (the `\$` writes a literal dollar sign), then runs the validator with `--strict` for that version, merging the error stream into the output.
- Line 3 prints a divider.
- Line 4 loops over the three broken Deployments: it prints the command, runs the validator with `--strict` for 1.34, cuts each output line to 260 characters, and prints the exit code of the validator itself (`${PIPESTATUS[0]}`, the first command of the pipe; without it the exit code of `cut` would be shown).
- Lines 5 and 6 repeat the check for `bad-probe-typo.yaml` without `--strict`, to show that the typo then passes.

**5. `kubernetes/basics/check_deployment.py` checks two rules a schema cannot express.** Used in [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) and [section 9](#9-the-deployment-manifest-for-the-accounts-api). It is a small reimplementation, not Kubernetes code. Usage: `python3 check_deployment.py file.yaml [more files]`; it needs PyYAML.

```
# checks two rules that the api server enforces but a json schema cannot express (a small reimplementation, not kubernetes code):
#   1. the selector must match the labels of the pod template
#   2. maxSurge and maxUnavailable must not both be zero
import sys, yaml

def check(path):
    problems = []
    for doc in yaml.safe_load_all(open(path)):
        if not doc or doc.get("kind") != "Deployment":
            continue
        spec = doc["spec"]
        want = spec["selector"].get("matchLabels", {})
        have = spec["template"]["metadata"].get("labels", {})
        missing = {k: v for k, v in want.items() if have.get(k) != v}
        if missing:
            problems.append(f"selector {want} does not match the template labels {have}")
        ru = spec.get("strategy", {}).get("rollingUpdate")
        if ru and ru.get("maxSurge", 1) in (0, "0%") and ru.get("maxUnavailable", 1) in (0, "0%"):
            problems.append("maxSurge and maxUnavailable are both 0: the rollout could never move")
    return problems

for p in sys.argv[1:]:
    bad = check(p)
    print(f"{p}: " + ("ok" if not bad else "PROBLEM"))
    for b in bad:
        print("    -", b)
```

**What each line does:**

- Lines 1 to 3 are comments naming the two rules: the selector must match the labels of the Pod template, and `maxSurge` and `maxUnavailable` must not both be zero.
- Line 4 imports `sys` and `yaml`. Line 6 defines `check(path)`, which returns a list of problems.
- Line 8 reads every YAML document of the file. Lines 9 and 10 skip empty documents and anything that is not a `Deployment`.
- Line 11 takes `spec`. Lines 12 and 13 take the labels the selector asks for and the labels the template has.
- Line 14 keeps the labels that are wanted but missing or different. Lines 15 and 16 turn that into a problem text.
- Line 17 reads `strategy.rollingUpdate` (empty if absent). Lines 18 and 19 test whether both numbers are 0 or `"0%"` (a missing number counts as 1, the Kubernetes default) and add the problem.
- Line 20 returns the problems.
- Lines 22 to 26 run the check on every file named on the command line and print `ok` or `PROBLEM`, followed by the reasons.

**6. `kubernetes/basics/client_models.py` loads the Deployment into the official Python client's classes.** Used in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) and [section 9](#9-the-deployment-manifest-for-the-accounts-api). It is a real use of the `kubernetes` Python package, not a cluster: nothing is sent anywhere. It reads `accounts-api-deployment.yaml` from the folder it is run in.

```
# loads the Deployment yaml into the official python client model V1Deployment and reads fields back as python attributes.
# a real use of the kubernetes python package (real models, real parser), not a cluster: nothing is sent anywhere.
import json, yaml
from kubernetes import client

doc = yaml.safe_load(open("accounts-api-deployment.yaml"))

# deserialize() takes json text, the type name and a content type
dep = client.ApiClient().deserialize(json.dumps(doc), "V1Deployment", "application/json")
print("type of the object:", type(dep).__name__)
print("name / namespace  :", dep.metadata.name, "/", dep.metadata.namespace)
print("replicas          :", dep.spec.replicas)
print("strategy          :", dep.spec.strategy.type, "maxSurge =", dep.spec.strategy.rolling_update.max_surge, "maxUnavailable =", dep.spec.strategy.rolling_update.max_unavailable)
print("selector          :", dep.spec.selector.match_labels)
pod = dep.spec.template.spec
c = pod.containers[0]
print("container         :", c.name, c.image, "port", c.ports[0].container_port, "named", c.ports[0].name)
print("requests / limits :", c.resources.requests, "/", c.resources.limits)
for kind in ("startup_probe", "readiness_probe", "liveness_probe"):
    p = getattr(c, kind)
    print(f"{kind:<16}  : GET {p.http_get.path} port {p.http_get.port} every {p.period_seconds}s, timeout {p.timeout_seconds}s, failureThreshold {p.failure_threshold}")
print("pod securityContext      :", pod.security_context.run_as_user, pod.security_context.run_as_non_root, pod.security_context.seccomp_profile.type)
print("container securityContext:", c.security_context.read_only_root_filesystem, c.security_context.allow_privilege_escalation, c.security_context.capabilities.drop)
back = client.ApiClient().sanitize_for_serialization(dep)
print("round trip back to json keeps the camelCase names:", sorted(back["spec"]["strategy"]["rollingUpdate"]))
print("selector matches the template labels:", all(dep.spec.template.metadata.labels.get(k) == v for k, v in dep.spec.selector.match_labels.items()))
unset = client.V1Probe(http_get=client.V1HTTPGetAction(path="/docs", port="http"), period_seconds=5)
print("a probe built without timeoutSeconds, read back by the client: timeout_seconds =", unset.timeout_seconds, "(the API server fills in its default, 1)")
```

**What each line does:**

- Lines 1 and 2 are comments: what the file does and that nothing goes to a cluster.
- Lines 3 and 4 import `json`, `yaml` and the client. Line 6 reads the Deployment file into a Python dictionary.
- Line 8 is a comment; line 9 turns the dictionary into a `V1Deployment` object: `deserialize` takes JSON text, the class name and the content type. A wrong field name or type would fail here.
- Lines 10 to 14 print the type, the name and namespace, the replicas, the update strategy with its two numbers, and the selector. Note that the client uses Python names (`max_surge`), while the file uses `maxSurge`.
- Lines 15 to 18 take the Pod's spec and its first container and print the name, image, port and the requests and limits.
- Lines 19 to 21 loop over the three probes and print path, port, period, timeout and failure threshold of each.
- Lines 22 and 23 print the Pod-level and container-level security settings.
- Lines 24 and 25 convert the object back to a dictionary and show that the camelCase names return.
- Line 26 checks that every selector label is in the template labels.
- Lines 27 and 28 build a probe without `timeoutSeconds` and show that the client leaves it empty (`None`): the API server, not the client, fills in the default of 1.

**7. `kubernetes/basics/qos_class.py` works out the Quality of Service class of a Pod.** Used in [section 8](#8-resource-requests-and-limits-and-oomkilled). It is a teaching reimplementation of the documented rule, not Kubernetes code.

```
# TEACHING REIMPLEMENTATION of the documented Quality of Service rule (not kubernetes code):
#   Guaranteed: every container has cpu and memory limits, and requests equal to the limits (a missing request defaults to the limit)
#   BestEffort: no container has any request or limit
#   Burstable:  everything else
import yaml, sys

def qos(containers):
    any_set = all_guaranteed = False
    guaranteed = True
    for c in containers:
        r = (c.get("resources") or {}).get("requests", {}) or {}
        l = (c.get("resources") or {}).get("limits", {}) or {}
        if r or l:
            any_set = True
        for res in ("cpu", "memory"):
            lim = l.get(res)
            req = r.get(res, lim)
            if lim is None or req != lim:
                guaranteed = False
    if not any_set:
        return "BestEffort"
    return "Guaranteed" if guaranteed else "Burstable"

def containers_of(doc):
    spec = doc["spec"]["template"]["spec"] if doc["kind"] == "Deployment" else doc["spec"]
    return spec["containers"]

doc = yaml.safe_load(open("accounts-api-deployment.yaml"))
print("accounts-api-deployment.yaml:", qos(containers_of(doc)))
variants = {
    "no resources at all": [{"name": "a"}],
    "limits only (requests default to the limits)": [{"name": "a", "resources": {"limits": {"cpu": "500m", "memory": "256Mi"}}}],
    "requests equal limits": [{"name": "a", "resources": {"requests": {"cpu": "500m", "memory": "256Mi"}, "limits": {"cpu": "500m", "memory": "256Mi"}}}],
    "requests only": [{"name": "a", "resources": {"requests": {"cpu": "100m", "memory": "128Mi"}}}],
    "memory limit only, no cpu settings": [{"name": "a", "resources": {"limits": {"memory": "256Mi"}}}],
}
for k, v in variants.items():
    print(f"{k:50} -> {qos(v)}")
```

**What each line does:**

- Lines 1 to 4 are comments: the three classes. `Guaranteed`: every container has CPU and memory limits and requests equal to them. `BestEffort`: nothing is set. `Burstable`: everything else.
- Line 5 imports `yaml` and `sys`. Line 7 defines `qos(containers)`.
- Lines 8 and 9 start two flags: whether any request or limit exists, and whether the Pod is still possibly `Guaranteed`.
- Lines 10 to 12 take each container's requests and limits (an empty dictionary when absent).
- Lines 13 and 14 note that something is set. Lines 15 to 19 test CPU and memory: a missing limit, or a request that differs from the limit, rules out `Guaranteed` (a missing request counts as equal to the limit, line 17).
- Lines 20 and 21 return `BestEffort` when nothing is set; line 22 returns `Guaranteed` or `Burstable`.
- Lines 24 to 26 find the containers in a Deployment (inside the template) or in a Pod.
- Lines 28 and 29 print the class of the real Deployment file.
- Lines 30 to 36 list five made-up variants: none, limits only, requests equal to limits, requests only, memory limit only. Lines 37 and 38 print the class of each.

**8. `kubernetes/basics/probe_timeline.py` works out when each probe acts.** Used in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup); It is a teaching simulation: not a cluster, not Kubernetes output. The rules it uses are in its comment (lines 1 to 7).

```
# TEACHING SIMULATION of probe timing. not a cluster, not kubernetes output.
# it works out WHEN a kubelet that follows the documented rules would act, for a container that is started at t=0,
# whose app answers /docs only from second "up_at" and stops answering at second "hang_at" (None = never).
# rules used: the first probe runs initialDelaySeconds after start, then every periodSeconds;
# failureThreshold failures IN A ROW trigger the action; one success resets the count;
# a liveness or readiness probe does not start until the startup probe has succeeded.
# a probe that takes longer than timeoutSeconds counts as a failure (here the app either answers at once or not at all).

def run(title, up_at, hang_at, startup=None, readiness=None, liveness=None, horizon=200):
    print(f"--- {title}")
    print(f"    app answers from t={up_at}s" + (f", hangs at t={hang_at}s" if hang_at else ""))
    answering = lambda t: t >= up_at and (hang_at is None or t < hang_at)
    gate_open_at = 0
    events = []
    def probes(name, cfg, start_t, action):
        fails, ok_since, t, state = 0, None, start_t + cfg["initialDelaySeconds"], None
        while t < horizon:
            if answering(t):
                fails = 0
                if state != "ok":
                    state = "ok"; events.append((t, f"{name} probe succeeds -> {action['ok']}"))
                    if name == "startup": return t
            else:
                fails += 1
                events.append((t, f"{name} probe fails ({fails} of {cfg['failureThreshold']})"))
                if fails >= cfg["failureThreshold"]:
                    events.append((t, f"{name} threshold reached -> {action['fail']}"))
                    return -t
            t += cfg["periodSeconds"]
        return None
    if startup:
        r = probes("startup", startup, 0, {"ok": "startup done, liveness and readiness may begin", "fail": "container is killed and restarted"})
        if r is None or r < 0:
            for t, e in events: print(f"    t={t:>4}s  {e}")
            print(); return
        gate_open_at = r
    if readiness:
        probes("readiness", readiness, gate_open_at, {"ok": "Pod is READY, added to the Service endpoints", "fail": "Pod is NOT READY, removed from the Service endpoints (container keeps running)"})
    if liveness:
        probes("liveness", liveness, gate_open_at, {"ok": "(nothing to do)", "fail": "container is KILLED and restarted"})
    for t, e in sorted(events, key=lambda x: x[0]): print(f"    t={t:>4}s  {e}")
    print()

print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
R = dict(initialDelaySeconds=0, periodSeconds=5, failureThreshold=3)
L = dict(initialDelaySeconds=0, periodSeconds=10, failureThreshold=3)
run("A. readiness probe only, the app needs 6 seconds to start", up_at=6, hang_at=None, readiness=R, horizon=30)
run("B. readiness probe only, the app hangs at t=105", up_at=6, hang_at=105, readiness=R, horizon=140)
run("C. liveness probe only, the app hangs at t=105", up_at=6, hang_at=105, liveness=L, horizon=140)
run("D. a too eager liveness probe (period 2, threshold 3, no startup probe), the app needs 6 seconds to start",
    up_at=6, hang_at=None, liveness=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=3), horizon=30)
run("E. the same eager liveness probe protected by a startup probe (period 2, threshold 30 = 60 s allowed)",
    up_at=6, hang_at=None, startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=30),
    liveness=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=3), readiness=R, horizon=30)
run("F. a startup probe that is too short (period 2, threshold 2 = 4 s allowed) for an app that needs 6 s",
    up_at=6, hang_at=None, startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=2), horizon=30)
run("G. the three probes of accounts-api-deployment.yaml (startup 2 s x 30, readiness 5 s x 3, liveness 10 s x 3), the app needs 6 s and hangs at t=105",
    up_at=6, hang_at=105,
    startup=dict(initialDelaySeconds=0, periodSeconds=2, failureThreshold=30),
    readiness=dict(initialDelaySeconds=0, periodSeconds=5, failureThreshold=3),
    liveness=dict(initialDelaySeconds=0, periodSeconds=10, failureThreshold=3), horizon=140)
```

**What each line does:**

- Lines 1 to 7 are comments: a simulation for a container started at time 0 whose app answers from second `up_at` and stops answering at `hang_at`; the rules are the first probe after `initialDelaySeconds`, then every `periodSeconds`; `failureThreshold` failures in a row trigger the action; one success resets the count; liveness and readiness wait for the startup probe; a probe that takes longer than the timeout is a failure.
- Line 9 defines `run` with a title, the two moments, the three optional probe settings and a time limit. Lines 10 and 11 print the title and the app's behaviour.
- Line 12 defines `answering(t)`: true when the app is up at second `t`. Line 13 is the moment liveness and readiness may begin (0 unless a startup probe holds them back). Line 14 is the list of events.
- Lines 15 to 30 define `probes`. Line 16 sets the failure count and the time of the first probe. Line 17 loops until the time limit. Lines 18 to 22: when the app answers, the failure count is reset and the first success is recorded; a startup probe returns the moment it succeeded. Lines 23 to 28: otherwise the failure is counted and recorded; when the threshold is reached the action is recorded and the function returns the moment as a negative number. Line 29 moves to the next probe time. Line 30 returns nothing when no decision was reached.
- Lines 31 to 36: if a startup probe exists, it runs first; when it fails or never succeeds, the events are printed and the run ends; otherwise its success time opens the gate for the other two.
- Lines 37 to 40 run the readiness probe (action: ready or not ready) and the liveness probe (action: kill and restart).
- Lines 41 and 42 print the events in time order and a blank line.
- Lines 44 to 46 print a heading and set two probe settings, `R` (readiness: every 5 s, 3 failures) and `L` (liveness: every 10 s, 3 failures).
- Lines 47 to 61 run seven scenarios: A readiness only, with an app that needs 6 seconds; B readiness with an app that hangs at 105; C liveness with the same hang; D a too eager liveness probe without a startup probe; E the same probe protected by a startup probe; F a startup probe that is too short; G the three probes of `accounts-api-deployment.yaml`.

**9. `kubernetes/basics/slow_server.py` answers after three seconds.** Used in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) to show a probe timeout. Stop it with `kill`.

```
# a tiny server that answers after 3 seconds, to show what a probe timeout looks like. stop it with kill.
import http.server, time
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        time.sleep(3)
        try:
            self.send_response(200); self.end_headers(); self.wfile.write(b"late")
        except BrokenPipeError:
            pass   # the prober gave up before the answer was ready
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", 20902), H).serve_forever()
```

**What each line does:**

- Line 1 is a comment. Line 2 imports the standard web server and `time`.
- Line 3 defines a request handler `H`. Line 4 handles every `GET`.
- Line 5 sleeps for 3 seconds before answering.
- Lines 6 to 9 send status 200 and the text `late`; if the caller gave up in the meantime, writing fails with `BrokenPipeError` and the error is ignored.
- Line 10 silences the request log.
- Line 11 starts a threaded server on `127.0.0.1` port 20902 and keeps it running.

**10. `kubernetes/basics/probe_demo.sh` imitates what a probe does, with Docker.** Used in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup). It needs `probe_http.py` (an imitation of an HTTP probe, shown in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)) and `slow_server.py` in the same folder.

```
set -u
D=$(cd "$(dirname "$0")" && pwd)
P=$D/probe_http.py
echo '$ docker run -d --name d09-api -p 127.0.0.1:20901:8000 accounts-api:1.0'
docker run -d --name d09-api -p 127.0.0.1:20901:8000 accounts-api:1.0 >/dev/null
sleep 6
echo '$ python3 probe_http.py http://127.0.0.1:20901/docs        (the path the manifest probes)'
python3 $P http://127.0.0.1:20901/docs
echo '$ python3 probe_http.py http://127.0.0.1:20901/health      (a path the app does not have)'
python3 $P http://127.0.0.1:20901/health
echo '$ python3 probe_http.py http://127.0.0.1:20999/docs        (nothing listens on that port)'
python3 $P http://127.0.0.1:20999/docs
echo '$ python3 slow_server.py &      (answers after 3 seconds)'
python3 $D/slow_server.py & SP=$!
sleep 1
echo '$ python3 probe_http.py http://127.0.0.1:20902/ 1           (probe timeout 1 second)'
python3 $P http://127.0.0.1:20902/ 1
echo '$ python3 probe_http.py http://127.0.0.1:20902/ 5           (probe timeout 5 seconds)'
python3 $P http://127.0.0.1:20902/ 5
kill $SP
echo
echo '--- a hung application: freeze the container with docker pause, probe again, unfreeze ---'
echo '$ docker pause d09-api'
docker pause d09-api
echo '$ python3 probe_http.py http://127.0.0.1:20901/docs'
python3 $P http://127.0.0.1:20901/docs
echo '$ docker unpause d09-api'
docker unpause d09-api
python3 $P http://127.0.0.1:20901/docs
echo
echo '$ docker logs d09-api 2>&1 | tail -4'
docker logs d09-api 2>&1 | tail -4
docker rm -f d09-api >/dev/null
```

**What each line does:**

- Line 1 makes unset variables an error. Line 2 finds the folder of the script. Line 3 names the probe imitation.
- Lines 4 and 5 print and run the Accounts API container on host port 20901. Line 6 waits 6 seconds for it to start.
- Lines 7 to 12 probe three targets: the real path `/docs`, a path the app does not have (`/health`), and a port where nothing listens.
- Lines 13 to 15 start the slow server in the background (saving its process number) and wait a second.
- Lines 16 to 19 probe the slow server with a 1-second and a 5-second timeout: the first fails, the second succeeds.
- Line 20 stops the slow server.
- Lines 22 to 26 freeze the API container with `docker pause` (a hung application) and probe again. Lines 27 to 29 unpause it and probe once more.
- Lines 31 and 32 show the last four lines of the container's log; line 33 removes the container.

**11. `kubernetes/basics/health_demo.sh` shows that Docker marks a container unhealthy but does not restart it.** Used in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup); a Kubernetes liveness probe would restart it.

```
# docker health checks on the accounts-api image: the same /docs check as the probes of the manifest, and a wrong path.
# docker only MARKS a container unhealthy; it does not restart it (a Kubernetes liveness probe does).
for name_path in good:/docs bad:/health; do
  n=${name_path%%:*}; p=${name_path#*:}
  echo "\$ docker run -d --name d09-hc-$n --health-cmd 'python3 -c \"...urlopen(http://127.0.0.1:8000$p)...\"' --health-interval 3s --health-retries 3 --health-timeout 3s accounts-api:1.0"
  docker run -d --name d09-hc-$n --health-cmd "python3 -c 'import urllib.request; urllib.request.urlopen(\"http://127.0.0.1:8000$p\", timeout=2)'" --health-interval 3s --health-retries 3 --health-timeout 3s --health-start-period 0s accounts-api:1.0 >/dev/null
done
sleep 20
echo '$ docker inspect -f "{{.Name}} health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc-good d09-hc-bad'
docker inspect -f "{{.Name}} health={{.State.Health.Status}} failingStreak={{.State.Health.FailingStreak}} running={{.State.Running}} restarts={{.RestartCount}}" d09-hc-good d09-hc-bad
echo '$ docker inspect -f "{{range .State.Health.Log}}{{.ExitCode}} {{end}}" d09-hc-bad     (exit code of each recent check)'
docker inspect -f "{{range .State.Health.Log}}{{.ExitCode}} {{end}}" d09-hc-bad
docker rm -f d09-hc-good d09-hc-bad >/dev/null
```

**What each line does:**

- Lines 1 and 2 are comments: the same `/docs` check as the manifest, and a wrong path; Docker only marks, it does not restart.
- Line 3 loops over two pairs, `good:/docs` and `bad:/health`. Line 4 splits each pair into a name and a path.
- Line 5 prints the command that follows (shortened). Line 6 starts a container with a health command that opens the URL, checks every 3 seconds, allows 3 failures and 3 seconds per check, with no start period.
- Line 8 waits 20 seconds.
- Lines 9 and 10 print each container's health status, failing streak, whether it still runs and its restart count (the Go-template text in quotes is replaced by values from the container's data).
- Lines 11 and 12 print the exit code of each recent check of the bad container. Line 13 removes both containers.

**12. `kubernetes/basics/startup_time.sh` measures how long the image needs until `/docs` answers.** Used in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) to measure the start time that the startup probe must allow for.

```
# measures how long the accounts-api image needs from "container started" to "GET /docs answers 200"
for run in 1 2 3; do
  docker rm -f d09-start >/dev/null 2>&1
  t0=$(date +%s.%N)
  docker run -d --name d09-start -p 127.0.0.1:20903:8000 accounts-api:1.0 >/dev/null
  while ! curl -s -o /dev/null -f --max-time 1 http://127.0.0.1:20903/docs; do sleep 0.1; done
  t1=$(date +%s.%N)
  echo "run $run: first answer 200 on /docs after $(python3 -c "print(round($t1 - $t0, 2))") seconds"
done
docker rm -f d09-start >/dev/null
```

**What each line does:**

- Line 1 is a comment. Line 2 repeats the measurement three times.
- Line 3 removes any container with the test name. Line 4 saves the start time in seconds with fractions.
- Line 5 starts the container on host port 20903.
- Line 6 asks `/docs` every 0.1 second until it answers with a success status (each try is limited to 1 second).
- Line 7 saves the end time. Line 8 prints the difference, rounded to two decimals, computed by Python.
- Line 10 removes the container.

**13. `kubernetes/basics/resources_demo.sh` shows memory and CPU limits at work with plain Docker.** Used in [section 8](#8-resource-requests-and-limits-and-oomkilled). Docker applies the same kernel mechanism (cgroups) that Kubernetes asks for with `resources.limits`. The paths under `/sys/fs/cgroup/` are those of the older cgroup layout of this machine.

```
set -u
WORK='import time
t = time.time(); c = time.process_time()
n = 0
for i in range(12_000_000):
    n += i
print("busy loop: wall clock", round(time.time() - t, 2), "s, cpu time used", round(time.process_time() - c, 2), "s")'
echo '--- 1. memory: the app under a limit (what kubelet and the runtime set for resources.limits.memory) ---'
echo '$ docker run -d --name d09-mem --memory 256m accounts-api:1.0'
docker run -d --name d09-mem --memory 256m accounts-api:1.0 >/dev/null
sleep 8
echo '$ docker exec d09-mem cat /sys/fs/cgroup/memory/memory.limit_in_bytes     (the limit as the kernel sees it)'
docker exec d09-mem cat /sys/fs/cgroup/memory/memory.limit_in_bytes
echo '$ docker stats --no-stream --format "{{.Name}} memory={{.MemUsage}} cpu={{.CPUPerc}}" d09-mem'
docker stats --no-stream --format "{{.Name}} memory={{.MemUsage}} cpu={{.CPUPerc}}" d09-mem
docker rm -f d09-mem >/dev/null
echo
echo '--- 2. memory: the same app at a limit that is too small ---'
for m in 48m 64m 96m; do
  docker run -d --name d09-mem$m --memory $m --memory-swap $m accounts-api:1.0 >/dev/null
  sleep 9
  echo "\$ docker inspect -f ... d09-mem$m      (limit $m)"
  docker inspect -f "  status={{.State.Status}} exit={{.State.ExitCode}} OOMKilled={{.State.OOMKilled}} restarts={{.RestartCount}}" d09-mem$m
  docker rm -f d09-mem$m >/dev/null
done
echo
echo '--- 3. memory: a program that asks for more than its limit ---'
echo '$ docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print(\"allocated\")"'
docker run --name d09-oom --memory 50m --memory-swap 50m pybase:2 python3 -c "x = bytearray(200*1024*1024); print('allocated')"
echo "shell exit code: $?"
echo '$ docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom'
docker inspect -f "OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}}" d09-oom
docker rm -f d09-oom >/dev/null
echo
echo '--- 4. cpu: the same busy loop with no limit and with a quarter of a core ---'
echo '$ docker run --rm pybase:2 python3 -c "<busy loop>"'
docker run --rm pybase:2 python3 -c "$WORK"
echo '$ docker run --rm --cpus 0.25 pybase:2 python3 -c "<busy loop>; print the cpu.stat counters>"'
docker run --rm --cpus 0.25 pybase:2 python3 -c "$WORK
print(open('/sys/fs/cgroup/cpu/cpu.stat').read().strip())"
echo
echo '--- 5. the arithmetic kubernetes uses to turn requests into cpu weights (cgroup v1 shares = millicores * 1024 / 1000) ---'
python3 -c "
for m in (100, 250, 500, 1000):
    print(f'request {m:>4}m  ->  cpu.shares {max(2, m*1024//1000)}')"
```

**What each line does:**

- Line 1 makes unset variables an error. Lines 2 to 7 store a small busy-loop program in the variable `WORK`: it adds twelve million numbers and prints the wall-clock time and the CPU time used.
- Lines 8 to 16, part 1: start the Accounts API with a 256 MB memory limit, wait 8 seconds, read the limit as the kernel sees it, print the memory in use and remove the container.
- Lines 18 to 25, part 2: for limits of 48 MB, 64 MB and 96 MB (swap set to the same value, so the container cannot use swap), start the app, wait 9 seconds and print its status, exit code, whether it was killed for lack of memory (`OOMKilled`) and its restart count.
- Lines 27 to 33, part 3: a program that asks for 200 MB under a 50 MB limit; print the shell's exit code and the `OOMKilled` flag and remove the container.
- Lines 35 to 40, part 4: the same busy loop with no limit, then with `--cpus 0.25`, printing the counters of the kernel's CPU accounting file after the second run.
- Lines 42 to 45, part 5: the arithmetic of CPU shares: a request in millicores times 1024 divided by 1000, with a minimum of 2, for four sizes.

**14. `kubernetes/basics/hardened_flags.sh` runs the Docker flags that become a `securityContext`.** Used in [section 9](#9-the-deployment-manifest-for-the-accounts-api), on the unchanged `accounts-api:1.0` image.

```
# the docker flags that become the securityContext of the manifest, run on the unchanged accounts-api:1.0 image
echo '$ docker run -d --name d09-sec --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true -p 127.0.0.1:20904:8000 accounts-api:1.0'
docker run -d --name d09-sec --user 10001:10001 --read-only --tmpfs /tmp:rw,noexec,nosuid,size=16m,mode=1777 --cap-drop ALL --security-opt no-new-privileges:true -p 127.0.0.1:20904:8000 accounts-api:1.0 >/dev/null
sleep 8
echo '$ curl -s -o /dev/null -w "GET /docs -> %{http_code}\n" http://127.0.0.1:20904/docs'
curl -s -o /dev/null -w "GET /docs -> %{http_code}\n" http://127.0.0.1:20904/docs
echo '$ docker exec d09-sec id'
docker exec d09-sec id
echo '$ docker inspect -f "user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}}" d09-sec'
docker inspect -f "user={{.Config.User}} readonly={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}}" d09-sec
echo '$ docker exec d09-sec python3 -c "open(\"/code/x.txt\",\"w\")"     (writing to the root filesystem)'
docker exec d09-sec python3 -c "open('/code/x.txt','w')" 2>&1 | tail -1
echo '$ docker exec d09-sec python3 -c "open(\"/tmp/x.txt\",\"w\").write(\"ok\"); print(\"wrote /tmp/x.txt\")"     (writing to the tmpfs)'
docker exec d09-sec python3 -c "open('/tmp/x.txt','w').write('ok'); print('wrote /tmp/x.txt')"
docker rm -f d09-sec >/dev/null
```

**What each line does:**

- Line 1 is a comment. Lines 2 and 3 print and run the container with `--user 10001:10001` (not root), `--read-only` (read-only root file system), `--tmpfs /tmp:...` (a small memory-backed folder where writes are allowed, with no execution), `--cap-drop ALL` (no extra capabilities) and `--security-opt no-new-privileges:true` (no gaining of rights), published on host port 20904.
- Line 4 waits 8 seconds. Lines 5 and 6 fetch `/docs` and print the status code.
- Lines 7 and 8 print the user and group the container runs as.
- Lines 9 and 10 print the stored settings: user, read-only flag, dropped capabilities and security options.
- Lines 11 and 12 try to write a file in `/code` (the read-only root) and keep the last line of the error.
- Lines 13 and 14 write a file in `/tmp` (the writable tmpfs) and print a confirmation.
- Line 15 removes the container.

**15. `kubernetes/basics/pod_emulation.sh` imitates a Pod with plain Docker.** Used in [section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage). It is an imitation: one container holds the network and the others join it, which is how containers of one Pod share an address. It is not a Kubernetes Pod.

```
set -u
echo '--- a Pod, imitated with plain docker: one container holds the network, the others join it (EMULATION, not a Kubernetes Pod) ---'
echo '$ docker volume create d09-shared'
docker volume create d09-shared
echo '$ docker run -d --name d09-pause -v d09-shared:/shared pybase:2 python3 -c "import time; time.sleep(3600)"'
docker run -d --name d09-pause -v d09-shared:/shared pybase:2 python3 -c "import time; time.sleep(3600)" >/dev/null
echo '$ docker run -d --name d09-api --network container:d09-pause -v d09-shared:/shared accounts-api:1.0'
docker run -d --name d09-api --network container:d09-pause -v d09-shared:/shared accounts-api:1.0 >/dev/null
sleep 1
echo
echo '--- one second after the start: the app is still starting, so a call to localhost:8000 is refused (the reason startup probes exist) ---'
echo '$ docker run --rm --network container:d09-pause pybase:2 python3 -c "...urlopen(\"http://127.0.0.1:8000/docs\")..."   (only the last line of the error is kept)'
docker run --rm --network container:d09-pause pybase:2 python3 -c "
import urllib.request
urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=3)" 2>&1 | tail -1
sleep 9
echo
echo '--- ten seconds later, the "sidecar": a second container with no port of its own, calling localhost:8000 ---'
echo '$ docker run --rm --network container:d09-pause pybase:2 python3 -c "...urlopen(\"http://127.0.0.1:8000/docs\")..."'
docker run --rm --network container:d09-pause pybase:2 python3 -c "
import urllib.request
r = urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=3)
print('sidecar got HTTP', r.status, 'from 127.0.0.1:8000')"
echo
echo '--- the same host name and IP address inside both containers ---'
echo '$ docker exec d09-pause hostname ; docker exec d09-api hostname'
docker exec d09-pause hostname; docker exec d09-api hostname
echo '$ docker exec d09-pause python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"  (and the same in d09-api)'
docker exec d09-pause python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"
docker exec d09-api python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"
echo '$ docker inspect -f "{{.Name}} network mode: {{.HostConfig.NetworkMode}}" d09-pause d09-api'
docker inspect -f "{{.Name}} network mode: {{.HostConfig.NetworkMode}}" d09-pause d09-api | cut -c1-90
echo
echo '--- a shared volume: one container writes, the other reads ---'
echo '$ docker exec d09-pause python3 -c "open(\"/shared/note.txt\",\"w\").write(\"written by container one\")"'
docker exec d09-pause python3 -c "open('/shared/note.txt','w').write('written by container one')"
echo '$ docker exec d09-api python3 -c "print(open(\"/shared/note.txt\").read())"'
docker exec d09-api python3 -c "print(open('/shared/note.txt').read())"
echo
echo '--- an "init container": runs to the end first, and only then does the app start ---'
docker rm -f d09-api >/dev/null
echo '$ docker run --rm -v d09-shared:/shared pybase:2 python3 -c "...write /shared/ready.txt, print init done..."'
docker run --rm -v d09-shared:/shared pybase:2 python3 -c "
open('/shared/ready.txt','w').write('schema is ready')
print('init container: wrote /shared/ready.txt, now exiting with code 0')"
echo '$ docker run --rm -v d09-shared:/shared pybase:2 python3 -c "print(open(\"/shared/ready.txt\").read())"   (the main container, started afterwards)'
docker run --rm -v d09-shared:/shared pybase:2 python3 -c "print('main container sees:', open('/shared/ready.txt').read())"
echo
echo '--- a limit of the imitation: remove the holder and see what happens to the joined container ---'
echo '$ docker run -d --name d09-api2 --network container:d09-pause accounts-api:1.0 ; docker rm -f d09-pause ; docker ps -a --filter name=^d09- ...'
docker run -d --name d09-api2 --network container:d09-pause accounts-api:1.0 >/dev/null
sleep 3
docker rm -f d09-pause >/dev/null
sleep 1
docker ps -a --filter name=^d09- --format "table {{.Names}}\t{{.Status}}"
docker rm -f d09-api d09-api2 d09-pause >/dev/null 2>&1; docker volume rm d09-shared >/dev/null
```

**What each line does:**

- Line 1 makes unset variables an error. Line 2 prints the title.
- Lines 3 and 4 create a volume `d09-shared`. Lines 5 and 6 start a "holder" container that only sleeps and owns the network (and mounts the volume).
- Lines 7 and 8 start the Accounts API with `--network container:d09-pause`: it joins the holder's network, and mounts the same volume.
- Line 9 waits one second.
- Lines 11 to 15: a second container joined to the same network calls `127.0.0.1:8000` one second after the start; the call is refused because the app is still starting (the reason startup probes exist). Only the last line of the error is kept.
- Line 16 waits 9 seconds. Lines 18 to 23 repeat the call from the joined container (the sidecar): now it prints `HTTP 200`.
- Lines 25 to 32 show that both containers have the same host name and the same address, and print the network mode of each.
- Lines 34 to 38 show the shared volume: one container writes a note and the other reads it.
- Lines 40 to 47 imitate an init container: a container that writes `ready.txt` into the shared volume and ends with code 0, then another container, started afterwards, reads it.
- Lines 49 to 55 show a limit of the imitation: a container is joined to the holder, the holder is removed, and the status table shows what happens to the joined container.
- Line 56 removes everything this script created.

### Connecting back

The simple version said these files are the bridge tests. The three broken Deployments are the wrong blueprints; the validator script and the two Python checkers are the inspector and the checklist, with the checker showing what the inspector's form cannot see; the simulations and Docker scripts are the models and trial weights that stand in for a cluster. Every file of the folder `kubernetes/basics/` that this doc uses is now on the page in full, so the sections of this doc can be repeated from it.
