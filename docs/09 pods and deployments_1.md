# 09 — Pods, ReplicaSets and Deployments, part 1 of 6: the Pod and its life

[Doc 08](08%20kubernetes%20fundamentals_1.md) explained why Kubernetes exists, how a cluster is built and how a manifest is read. It ended with one bare Pod for the Accounts API ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)). This doc builds on that Pod and turns it into something you could run in production: a **Deployment** that keeps two copies of the Accounts API alive, updates them without downtime, checks their health and limits their memory. The Docker side of the same ideas is in [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) (container life), [doc 03](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks) (shared networks), [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count) (limits) and [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck) (the `HEALTHCHECK`); [doc 10](10%20services%20and%20ingress_1.md) gives these Pods a stable address and [doc 11](11%20config%20secrets%20and%20storage_1.md) gives them settings.

**What is real and what is stand-in in this doc.** The machine used to write it has Docker, Python and the official Kubernetes Python tools, but **no cluster and no `kubectl`** (the search is in [doc 08 section 12](08%20kubernetes%20fundamentals_5.md#12-how-the-output-in-this-doc-was-actually-captured)). So: (1) everything that can be proven without a cluster was run for real: every manifest is checked with `kubernetes-validate` against Kubernetes 1.34 and 1.37 (strict mode) and loaded into the official client's classes; (2) the **Docker behaviours that mirror a Kubernetes idea** (a container that joins another container's network, a failing health check, a memory limit that kills with exit code 137, a restart policy, the same hardened flags as the `securityContext`) were run for real on the shared Docker engine, and each is labelled *an imitation with Docker, not a Pod* every time; (3) the **arithmetic** (rolling update rounds, probe timelines, label matching) is shown by small Python programs labelled **TEACHING SIMULATION, not a cluster, not Kubernetes output**; (4) the output that only a cluster can print (`kubectl get pods`, `describe`, `rollout status`) is shown as **labelled documentation samples** with a source link and a line-by-line explanation, written `sample from <source>, not run here`. The `captured` section ([section 11](09%20pods%20and%20deployments_6.md#11-how-the-output-in-this-doc-was-actually-captured)) lists all of it.

This is part 1 of 6. Part 1 covers the folder after doc 09 ([section 1](#1-what-doc-09-adds-and-where-it-lives-the-folder-after-doc-09)), the Pod ([section 2](#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)) and the Pod lifecycle with init containers, sidecars and restart policy ([section 3](#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)). Part 2 covers ReplicaSets ([section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)) and Deployments ([section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)). Part 3 covers rollouts and rollbacks ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)). Part 4 covers probes ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)). Part 5 covers requests and limits ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)) and the finished Deployment manifest ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)). Part 6 covers how the output was captured ([section 11](09%20pods%20and%20deployments_6.md#11-how-the-output-in-this-doc-was-actually-captured)) and the questions ([section 12](09%20pods%20and%20deployments_6.md#12-interview-questions-and-practice-questions)).

**Common questions about this doc, and where each one is answered:**

- What files does doc 09 add, and where do they live? → [section 1](#1-what-doc-09-adds-and-where-it-lives-the-folder-after-doc-09)
- What is a Pod, and why is it not just a container? → [section 2](#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)
- Why do the containers of one Pod share `localhost` and volumes? → [section 2](#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)
- What are an init container and a sidecar, and when does each run? → [section 3](#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)
- What do the Pod phases `Pending`, `Running`, `Succeeded` and `Failed` mean, and what is `restartPolicy`? → [section 3](#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)
- What does a ReplicaSet do that a bare Pod does not? → [section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)
- What does a Deployment add on top of a ReplicaSet, and how do I scale? → [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)
- What are `maxSurge` and `maxUnavailable`, with numbers? How do I roll back? → [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)
- What is the difference between liveness, readiness and startup probes, and what happens on a timeline when one fails? → [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)
- What is the difference between a CPU limit and a memory limit, and what is `OOMKilled`? → [section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)
- Where is the finished Deployment manifest of the Accounts API, line by line? → [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)
- Which parts ran for real and which are samples? → [section 11](09%20pods%20and%20deployments_6.md#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions? → [section 12](09%20pods%20and%20deployments_6.md#12-interview-questions-and-practice-questions)

---

## 1. What doc 09 adds, and where it lives: the folder after doc 09

### Simple version

Doc 09 adds **six doc files**, **ten diagrams**, **one practice file** with eight solved questions, and a handful of files in the shared folder `kubernetes/basics/`: the **Deployment of the Accounts API** (the main result, other docs point to it), two small Pods that show an init container and a sidecar, a Deployment that uses the `Recreate` strategy, three deliberately broken Deployments, and the small Python and shell tools that produced the proofs.

### Real-life example

The Kubernetes shelf started in doc 08 with one book (a Pod). This doc adds the book that every later doc opens first: the Deployment. Docs 10, 11, 12 and 13 do not start again from nothing; they add pages to this one file.

### Real-world use case

In a real repository the Deployment file is the most edited Kubernetes file: a pipeline changes its image line on every release ([doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)), a developer changes its replicas or limits, a reviewer reads the diff. Knowing exactly what each block of it does is the difference between editing it with confidence and copying it from a blog.

### Technical deep dive

**1. The folder after doc 09.** NEW means added by this doc.

```
devops/
  docs/
    09 pods and deployments_1..6.md                NEW  six parts
  diagrams/
    doc09_pod_shared.png                           NEW  containers of one Pod share network and volumes
    doc09_pod_lifecycle.png                        NEW  Pod phases and container states
    doc09_deploy_rs_pods.png                       NEW  Deployment owns ReplicaSets owns Pods
    doc09_rolling_update.png                       NEW  five rounds of a rolling update
    doc09_recreate_vs_rolling.png                  NEW  the gap of Recreate
    doc09_rollout_history.png                      NEW  revisions and rollback
    doc09_probe_timeline.png                       NEW  the probes of the Accounts API on a timeline
    doc09_probe_effects.png                        NEW  three probes, three consequences
    doc09_requests_limits.png                      NEW  requests for the scheduler, limits for the kernel
    doc09_manifest_map.png                         NEW  which part of the file is explained where
  practice/
    09 pods and deployments.sh                     NEW  eight solved questions
  kubernetes/
    basics/                                        (created by doc 08, shared)
      accounts-api-deployment.yaml                 NEW  THE Deployment of the Accounts API (namespace accounts-dev)
      pod-sidecar.yaml                             NEW  a Pod with two containers (a sidecar)
      pod-init.yaml                                NEW  a Pod with an init container and a shared volume
      replicaset-demo.yaml                         NEW  a bare ReplicaSet (two Pods)
      deployment-recreate.yaml                     NEW  a Deployment with strategy Recreate
      bad-probe-typo.yaml                          NEW  broken: periodSecond (the validator catches it)
      bad-both-zero.yaml                           NEW  broken: maxSurge 0 and maxUnavailable 0 (the validator does NOT catch it)
      bad-selector-mismatch.yaml                   NEW  broken: selector does not match the template (the validator does NOT catch it)
      validate_all.sh                              NEW  validates every file of this doc, with --strict, against 1.34 and 1.37
      client_models.py                             NEW  loads the Deployment into the official client's classes
      check_deployment.py                          NEW  two rules that a schema cannot express
      rollout_sim.py                               NEW  teaching simulation: rolling update arithmetic
      probe_timeline.py                            NEW  teaching simulation: when each probe acts
      rs_sim.py  template_change_sim.py            NEW  teaching simulations: what a ReplicaSet counts, which edits roll out
      qos_class.py                                 NEW  teaching reimplementation: the QoS class of a Pod
      probe_http.py  slow_server.py                NEW  a probe imitation and a slow server, for the Docker runs
      pod_emulation.sh  probe_demo.sh              NEW  Docker runs: a Pod imitated, probes imitated
      resources_demo.sh  startup_time.sh           NEW  Docker runs: limits, OOM kill, startup time
      health_demo.sh                               NEW  Docker run: a failing health check marks, it does not restart
      hardened_flags.sh                            NEW  Docker run: the securityContext flags on accounts-api:1.0
      (namespace-accounts-dev.yaml, pod-accounts-api.yaml and the doc 08 tools are unchanged)
    accounts-api/  config/  networking/  troubleshooting/     (added by docs 10 to 13)
  docker/ microservices/                           (unchanged, docs 01 to 07)
```

**2. Which file is the result and which are tools.** `accounts-api-deployment.yaml` is the result: it is validated against Kubernetes 1.34 and 1.37 and it is what [doc 10](10%20services%20and%20ingress_1.md) (the Service selects its Pods), [doc 11](11%20config%20secrets%20and%20storage_1.md), [doc 12](12%20kubectl%20and%20troubleshooting_1.md) (it breaks a copy on purpose) and [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md) (it adds configuration and the database) build on. The two Pods and the `Recreate` Deployment are small examples. The three `bad-` files are broken on purpose; [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) shows which of them a validator catches and which it cannot. The Python and shell files are **learning tools**; each says at its top whether it is a teaching simulation, a reimplementation or a real use of the official client. No file contains a real credential or a real secret.

**3. What is deliberately not in the Deployment yet.** No environment variables, no ConfigMap, no Secret and no database: the Accounts API image starts and answers `/docs` without a database ([section 11](09%20pods%20and%20deployments_6.md#11-how-the-output-in-this-doc-was-actually-captured) has the run), so the Deployment can be tested alone. [Doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) and [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) add the settings (`DATABASE_URL`, `SECRET_KEY`, which come from [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)); [doc 10](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) adds the Service.

### Connecting back

The simple version said doc 09 adds a Deployment, two small Pods, some tools, ten diagrams and a practice file. The tree lists each one and marks the broken files as broken; the three-way split (result, example, tool) tells you which files to read and which to run. The library picture holds: this is the book the next books open first.

---

## 2. The Pod: one or more containers sharing a network and storage

### Simple version

A **Pod** is the smallest thing Kubernetes runs. Most of the time a Pod holds **one container**: your program. But a Pod can hold **two or three containers that must live together**: they start together, run on the same machine, die together, use the **same network address** (they talk to each other on `localhost`) and can share **folders**. Think of the Pod as a small flat that the containers share: one front door (one IP address), one set of rooms (volumes), and the people inside (containers) can talk without leaving the flat.

### Real-life example

A food stall with a cook and a cashier. Customers see one stall with one address. The cook and the cashier hand things across the counter without going outside, and they open and close together. You would not put two stalls that serve different streets in one booth: they belong in separate booths. In the same way the Accounts API and its database are **two Pods**, but the API and a tiny helper that watches its log belong in **one**.

### Real-world use case

Almost every Pod in a real cluster has one main container. Two containers in a Pod appear in a few well-known patterns: a **sidecar** that ships the logs, handles TLS or refreshes a token for the main container; an **init container** that prepares something first (a file, a schema check, a wait for another service); an **adapter** that turns the app's metrics into another format. The question "why does Kubernetes have Pods and not just containers?" is asked in many interviews, and the answer is the shared network and shared volumes shown below.

### Technical deep dive

![A Pod: containers sharing one network address and the same volumes](../diagrams/doc09_pod_shared.png)

**How to read this diagram:** the large blue box is the Pod, with one IP address (the number `10.244.1.7` is an example). Inside it, two green boxes are containers: `accounts-api`, which listens on port 8000, and `docs-watcher`, the sidecar, which calls `127.0.0.1:8000/docs`. The green double arrow marked `localhost` is the point of the diagram: the two containers reach each other **inside** the Pod, with no network between them, because they share one network namespace (the same IP, the same ports, the same `localhost`). The amber box at the bottom is a volume that both containers may mount. On the right, a purple **init container** runs first, to the end, and the app containers start only after it exited with code 0; the grey box says every container of a Pod runs on the **same node**.

**1. What a Pod is, exactly.** A Pod is an object of `apiVersion: v1`, `kind: Pod` ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)). Its `spec.containers` is a **list**, so one Pod can have several containers. The scheduler ([doc 08 section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)) places the **whole Pod** on one node; the kubelet of that node starts all its containers. Three things belong to the **Pod**: its IP address, its volumes and its `restartPolicy`. Four things belong to each **container**: its image, its ports, its probes and its `resources`. Keep this split in mind; the manifest in [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) follows it.

**2. A Pod with two containers: the file.** This is the manifest `pod-sidecar.yaml`, validated (see [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)). The main container is the Accounts API image from [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line); the second container only calls the first one every 30 seconds.

```
 1  apiVersion: v1
 2  kind: Pod
 3  metadata:
 4    name: accounts-api-with-sidecar
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api-sidecar-demo
 8  spec:
 9    containers:
10      - name: accounts-api
11        image: accounts-api:1.0
12        imagePullPolicy: IfNotPresent
13        ports:
14          - name: http
15            containerPort: 8000
16      - name: docs-watcher
17        image: busybox:1.37
18        command: ["/bin/sh", "-c"]
19        args:
20          - while true; do wget -q -O /dev/null http://127.0.0.1:8000/docs && echo "docs ok" || echo "docs failing"; sleep 30; done
```

**What each part does:**

- Lines 1 to 7: an object of kind Pod in the namespace `accounts-dev` ([doc 08 section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)), with a label. The label here is different from the real Deployment's on purpose, so that this demo Pod can never be picked up by the Accounts API's Service.
- Lines 9 to 15: the first container. `imagePullPolicy: IfNotPresent` means "use the image if the node already has it" (a locally loaded image, see [doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)). The port is **named** `http` so that probes and Services can say `http` instead of `8000`.
- Lines 16 to 20: the second container, from a small image (`busybox:1.37`; this file was **validated but not run**, because Docker Hub is not reachable on the machine that wrote this doc). Its command is a shell loop that calls `http://127.0.0.1:8000/docs` and prints `docs ok` or `docs failing`. It has no port of its own and does not need one: it reaches the first container on `127.0.0.1`.

**3. The shared network, shown with Docker (an imitation, not a Pod).** A real Pod is created by the container runtime; a Docker container can imitate the idea with `--network container:NAME`, which makes a new container **join the network namespace** of an existing one ([doc 03](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks) explains namespaces and the bridge). The script `pod_emulation.sh` starts one container that does nothing but hold the network and a volume (the "flat"), then starts the Accounts API inside it, and then asks a third container, which has no port of its own, to call `127.0.0.1:8000/docs`. Every line is labelled in its own output as an imitation.

```
--- a Pod, imitated with plain docker: one container holds the network, the others join it (EMULATION, not a Kubernetes Pod) ---
$ docker volume create d09-shared
d09-shared
$ docker run -d --name d09-pause -v d09-shared:/shared pybase:2 python3 -c "import time; time.sleep(3600)"
$ docker run -d --name d09-api --network container:d09-pause -v d09-shared:/shared accounts-api:1.0

--- one second after the start: the app is still starting, so a call to localhost:8000 is refused (the reason startup probes exist) ---
$ docker run --rm --network container:d09-pause pybase:2 python3 -c "...urlopen(\"http://127.0.0.1:8000/docs\")..."   (only the last line of the error is kept)
urllib.error.URLError: <urlopen error [Errno 111] Connection refused>

--- ten seconds later, the "sidecar": a second container with no port of its own, calling localhost:8000 ---
$ docker run --rm --network container:d09-pause pybase:2 python3 -c "...urlopen(\"http://127.0.0.1:8000/docs\")..."
sidecar got HTTP 200 from 127.0.0.1:8000

--- the same host name and IP address inside both containers ---
$ docker exec d09-pause hostname ; docker exec d09-api hostname
3ce5a4d7f2bb
3ce5a4d7f2bb
$ docker exec d09-pause python3 -c "import socket; print(socket.gethostbyname(socket.gethostname()))"  (and the same in d09-api)
172.17.0.2
172.17.0.2
$ docker inspect -f "{{.Name}} network mode: {{.HostConfig.NetworkMode}}" d09-pause d09-api
/d09-pause network mode: bridge
/d09-api network mode: container:3ce5a4d7f2bbc9fe66446b9de619f5b69c9b19c7a6576362d5785620d

--- a shared volume: one container writes, the other reads ---
$ docker exec d09-pause python3 -c "open(\"/shared/note.txt\",\"w\").write(\"written by container one\")"
$ docker exec d09-api python3 -c "print(open(\"/shared/note.txt\").read())"
written by container one

--- an "init container": runs to the end first, and only then does the app start ---
$ docker run --rm -v d09-shared:/shared pybase:2 python3 -c "...write /shared/ready.txt, print init done..."
init container: wrote /shared/ready.txt, now exiting with code 0
$ docker run --rm -v d09-shared:/shared pybase:2 python3 -c "print(open(\"/shared/ready.txt\").read())"   (the main container, started afterwards)
main container sees: schema is ready

--- a limit of the imitation: remove the holder and see what happens to the joined container ---
$ docker run -d --name d09-api2 --network container:d09-pause accounts-api:1.0 ; docker rm -f d09-pause ; docker ps -a --filter name=^d09- ...
NAMES      STATUS
d09-api2   Up 4 seconds (health: starting)
```

**How to read this output:**

- The `d09-pause` container holds the network and a volume called `d09-shared`; `d09-api` joins both with `--network container:d09-pause -v d09-shared:/shared`. In a real Pod, the runtime creates a small helper container for the same job, commonly called the **pause container**; you never write it in a manifest (this is how the Kubernetes container runtimes work in general; it was not shown on a cluster here).
- **One second after the start**, a call to `127.0.0.1:8000` is refused: `Connection refused` (last line of the error). The application is still starting. Ten seconds later the same call from a different container with **no published port** gets `HTTP 200 from 127.0.0.1:8000`. That is the "same `localhost`" of the diagram, with a measurement behind it. The first, refused call is also the reason [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) exists: a freshly started container is running before it can answer.
- Both containers print the **same host name** (`3ce5a4d7f2bb`, the name of the container that holds the network) and the **same IP address** (`172.17.0.2`). The `network mode: container:...` line of the second one shows it joined the first. Your numbers will differ.
- **The shared volume:** one container writes `/shared/note.txt`, the other reads `written by container one`. In a manifest this is a `volumes:` entry mounted by both containers (an `emptyDir`, see [doc 11 section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) and [doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data) for the Docker equivalent).
- **The init container:** the next block runs a container to the end (`now exiting with code 0`) and only afterwards starts the "main" one, which sees `/shared/ready.txt`. That is the order of an init container.
- **A limit of the imitation (kept on purpose):** after the holder container was removed, the joined container `d09-api2` was **still running**. Docker lets a joined container survive its holder. A real Pod does not work like that: the kubelet and the runtime manage the Pod as one unit. So this is a good picture of the network sharing and a poor picture of the lifecycle.

**4. What is shared and what is not.**

| | shared by all containers of the Pod | separate for each container |
|---|---|---|
| network | the IP address, the port numbers (two containers cannot both listen on 8000), `localhost` | nothing: so no two containers of one Pod may use the same port |
| storage | the volumes listed in `spec.volumes`, if a container mounts them | the container's own file system (its image layers) |
| process ids | not shared by default | each container has its own |
| lifecycle | scheduled together on one node, one Pod IP, deleted together | each container starts, restarts and fails on its own (its restart count) |
| resources | a Pod's requests and limits are the sum of its containers' | `resources` are set per container ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)) |

**5. When to use two containers in one Pod, and when not.** Put two containers in one Pod only when they **must share a machine**, scale together and live and die together. A sidecar that ships the app's logs scales one-to-one with the app: one Pod. A database does not: it has its own scaling, storage and update rhythm, so it is a **separate** workload (a StatefulSet, [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)). "One process per container, one concern per Pod" is the rule of thumb. The Accounts API Deployment in [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) has one container.

**6. A bare Pod is not replaced.** If the node of a bare Pod dies, or someone deletes the Pod, **nothing recreates it**: a Pod is a single, disposable thing. Its restart policy only restarts the containers inside it, on the same node ([section 3](#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)). The thing that keeps N Pods alive is the next object, the ReplicaSet ([section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)), and in practice you create it through a Deployment ([section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)). This is why doc 08's reconciliation loop ([doc 08 section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop)) matters: a controller has to be there to compare "I want 2" with "I have 1".

**7. Looking at a Pod: a labelled documentation sample.** On a cluster, `kubectl get pods` is the first command:

```
$ kubectl get pods -n accounts-dev
NAME                        READY   STATUS    RESTARTS   AGE
accounts-api-with-sidecar   2/2     Running   0          41s
```

This is a **sample written from the documented layout of `kubectl get`** (the same columns are in the Kubernetes page "Debug Running Pods", https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/), **not run here**; the name and the age are examples. **READY `2/2`** means two of the two containers are ready (the first number counts ready containers, the second counts all of them); **STATUS `Running`** is the Pod phase ([section 3](#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)); **RESTARTS** counts how often the kubelet restarted a container of this Pod; **AGE** is the time since the Pod object was created. With one container the column reads `1/1`.

### Connecting back

The simple version said a Pod is a small flat shared by containers: one address, shared folders, one machine, together in life and death. The diagram draws the flat; the Docker imitation proves the two things that can be proven without a cluster: a second container reaches the first on `127.0.0.1` with no published port, and a volume is visible to both. The food stall holds: the stall (the Pod) has one address, while the database is a different stall, so it is a different Pod.

---

## 3. Pod lifecycle: phases, init containers, sidecars and restart policy

### Simple version

A Pod has a life with a few stages. First it is **Pending** (Kubernetes accepted it, but it is not running yet: it is waiting for a machine with room, for the image to download, or for its init containers). Then **Running** (it is on a machine and at least one container is alive). A Pod that is meant to finish, like a one-time job, ends as **Succeeded** or **Failed**. Inside a Pod, each container is **Waiting**, **Running** or **Terminated**. When a container stops, the **restart policy** decides whether it is started again: for a web service the answer is always yes, and the kubelet waits a little longer after each failure so that it does not hammer a broken program.

### Real-life example

A shift worker. Before the shift, a **setup person** (the init container) lays out the tools and leaves. Then the worker starts (Running). If the worker faints, a supervisor (the kubelet) wakes them up again, but waits one minute the first time, two the second, and so on, so that a worker who faints every minute does not exhaust everyone. If the worker is a **one-time contractor**, the job ends and the contractor leaves for good (Succeeded).

### Real-world use case

The status column is the first thing an engineer reads: `Pending` points at scheduling or images, `CrashLoopBackOff` at a program that keeps dying ([doc 12](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)), `Init:0/1` at an init container that has not finished. Init containers are used for "wait until the database accepts connections" and "download a file before the app starts"; sidecars for log shipping and proxies. The restart policy is why a crashed web service comes back by itself, and why a **Job** (a task that must finish, [doc 11 section 7](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)) uses a different one.

### Technical deep dive

![Pod phases and container states](../diagrams/doc09_pod_lifecycle.png)

**How to read this diagram:** the top row is the **phase** of the Pod, which is one word for the whole Pod. A Pod starts `Pending` (amber), becomes `Running` (green) once it is on a node and a container has started, and ends `Succeeded` (blue; every container ended with exit code 0 and will not restart) or `Failed` (red; every container ended and at least one failed). The red arrow shows that a Running Pod can also go straight to Failed. The grey sentence below says that Deployments use `restartPolicy: Always`, so the Pods they create stay Running or are replaced; Succeeded and Failed matter for Jobs. The bottom row is the **state of one container** inside a running Pod: `Waiting` (not running yet: pulling the image, or waiting out a restart delay), `Running`, `Terminated` (the process ended: exit code 0, an error, or `OOMKilled`). The orange arrow back to `Waiting` is the restart policy `Always`: the kubelet starts the container again, waiting longer after each failure.

**1. Phases (the one word for the whole Pod).** The Kubernetes documentation (https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/) lists `Pending`, `Running`, `Succeeded`, `Failed` and `Unknown` (the node cannot be asked). `Pending` includes the time before scheduling **and** the time spent pulling images and running init containers. Do not confuse the phase with the `STATUS` column of `kubectl get pods`: that column shows the phase **or** a more precise reason such as `CrashLoopBackOff`, `ImagePullBackOff` or `Init:0/1`, which are container-level reasons, not phases ([doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)).

**2. Init containers: the file.** An **init container** is listed under `spec.initContainers`. Init containers run **one after the other, each to the end (exit code 0)**, before any container of `spec.containers` starts. If one fails, it is retried according to the restart policy and the app containers never start. This is `pod-init.yaml`:

```
 1  apiVersion: v1
 2  kind: Pod
 3  metadata:
 4    name: accounts-api-with-init
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api-init-demo
 8  spec:
 9    restartPolicy: Always
10    volumes:
11      - name: work
12        emptyDir: {}
13    initContainers:
14      - name: prepare
15        image: busybox:1.37
16        command: ["/bin/sh", "-c", "echo 'schema is ready' > /work/ready.txt"]
17        volumeMounts:
18          - name: work
19            mountPath: /work
20    containers:
21      - name: accounts-api
22        image: accounts-api:1.0
23        imagePullPolicy: IfNotPresent
24        ports:
25          - name: http
26            containerPort: 8000
27        volumeMounts:
28          - name: work
29            mountPath: /work
30            readOnly: true
```

**What each part does:**

- Line 9: `restartPolicy: Always` is written out (it is the default) so that the line is visible.
- Lines 10 to 12: a volume called `work`, an `emptyDir`: an empty folder created when the Pod is placed on a node and deleted with the Pod ([doc 11 section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives)).
- Lines 13 to 19: the init container `prepare` writes `schema is ready` into `/work/ready.txt` and exits. In a real project this container might run a check or a copy; [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) explains why a **database migration** is better as a Job than as an init container of a Deployment with many copies.
- Lines 20 to 30: the app container mounts the **same** volume read-only. It starts only after `prepare` has exited with code 0, and it finds the file: the same order the Docker imitation showed in [section 2](#2-the-pod-one-or-more-containers-sharing-a-network-and-storage).

**3. What `kubectl get pods` shows while init containers run: a labelled documentation sample.**

```
$ kubectl get pods -n accounts-dev
NAME                      READY   STATUS     RESTARTS   AGE
accounts-api-with-init    0/1     Init:0/1   0          3s

$ kubectl get pods -n accounts-dev
NAME                      READY   STATUS    RESTARTS   AGE
accounts-api-with-init    1/1     Running   0          21s
```

This is a **sample, not run here**. The `STATUS` format `Init:0/1` ("0 of 1 init containers finished") is the one described in the Kubernetes page "Debug Init Containers" (https://kubernetes.io/docs/tasks/debug/debug-application/debug-init-containers/); the names and the times are examples. The first line says the Pod is `Pending` as a phase, but the column is more precise: it is still in the init stage, so `READY` is `0/1`. In the second block the init container is done and the app is running. `Init:Error` or `Init:CrashLoopBackOff` would mean the init container itself keeps failing.

**4. Sidecars.** A sidecar is a helper container that runs for the whole life of the Pod ([section 2](#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)). There are two ways to write one. The old way is a second entry under `containers:` (the file `pod-sidecar.yaml` above). The Kubernetes documentation (https://kubernetes.io/docs/concepts/workloads/pods/sidecar-containers/) says that **native sidecar containers** have been stable since Kubernetes **1.33**: a sidecar is written under `initContainers:` with `restartPolicy: Always`. Such a container starts **before** the app containers, keeps running next to them, is stopped **after** them when the Pod ends, and can have its own probes. This matters for jobs and for proxies that must be up before the app and down after it. Only the older form (`pod-sidecar.yaml`) was validated here; the native form is described from the documentation and was not validated or run.

**5. The restart policy.** `spec.restartPolicy` is a Pod-level field with three values:

| value | restarts a container that... | used by |
|---|---|---|
| `Always` (the default) | exited for any reason, even with exit code 0 | Deployments, ReplicaSets (a Deployment's Pod template **must** use it) |
| `OnFailure` | exited with a non-zero code | Jobs |
| `Never` | never | Jobs that must not be repeated; debugging |

The kubelet does not restart at once every time. The documentation (https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/) describes an **exponential back-off**: the delays grow (10 seconds, 20, 40 and so on, up to a cap of five minutes) and reset after the container has run well for a while. A container in that waiting stage shows `CrashLoopBackOff`: it is not a separate error, it is the **delay between restarts** of a container that keeps failing ([doc 12 section 6](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)). The restart policy only acts inside the Pod, **on the same node**; the Pod itself is not moved.

**6. The Docker mirror of the restart policy (a real run).** Docker has the same idea in `--restart`, and doc 05 ([doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)) showed it. Doc 08 ([doc 08 section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do)) ran two containers whose program crashes after three seconds: the one with `--restart on-failure:3` was restarted three times and then **left exited**, the one with no policy stayed `exited` with exit code 1. That is the shape of `OnFailure` with a limit, and it is also what a kubelet back-off does without the limit. One real finding from doc 08 carries over: `docker kill` on a container with `--restart always` left it exited with code 137, because Docker does not restart a container that **you** stopped. In Kubernetes the difference is who stops it: `kubectl delete pod` removes the object (and a ReplicaSet creates a new Pod, [section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)), while the kubelet restarts a **container** that crashed inside a Pod that still exists.

**7. How a Pod ends: SIGTERM, grace period, SIGKILL.** When a Pod is deleted or replaced during a rollout, the kubelet sends the main process of each container the signal **SIGTERM**, waits up to `terminationGracePeriodSeconds` (30 seconds by default) and then sends **SIGKILL**. A program that reacts to SIGTERM (uvicorn does) can finish its requests; a program that ignores it is killed after the wait with exit code 137. This is the same sequence as `docker stop` explained in [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) and in [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) (including why the exec form of `CMD` matters, [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)); the Deployment in [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) sets the value explicitly to 30.

### Connecting back

The simple version said a Pod goes from waiting to running to (maybe) finished, and that the restart policy wakes a stopped container up with growing delays. The diagram draws the two layers: the phase of the Pod above, the state of each container below. The shift worker holds: the init container is the setup person who leaves before the shift, the kubelet is the supervisor who waits longer after each fainting spell, and the Job is the contractor who is allowed to leave when the work is done. The Docker restart run was real; everything that needs a cluster (`Init:0/1`, `CrashLoopBackOff`) is a labelled sample and says so.
