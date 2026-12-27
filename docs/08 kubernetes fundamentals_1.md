# 08 — Kubernetes fundamentals and architecture, part 1 of 5: why Kubernetes exists, and the one idea behind it

This is doc 08 of the devops series, and the first of the six Kubernetes docs (08 to 13). The Docker docs taught how to **build** and **run** a container: [doc 01](01%20docker%20fundamentals_1.md) explained what a container and an image are, [doc 02](02%20dockerfiles%20and%20images_1.md) built the image of the Accounts API (`accounts-api:1.0`), doc 03 added networks and volumes, doc 04 put the app and its database together with Docker Compose, and doc 05 hardened them. This doc starts the next question: what do you do when there are not three containers on one machine but hundreds, on many machines, and they have to stay alive, be updated without downtime and be found by each other? That is the job of **Kubernetes** (often written K8s: a K, eight letters, an s).

**What is real and what is stand-in in this doc.** The machine used to write it has Docker, but it has **no Kubernetes cluster and no `kubectl`**: neither can be installed here (the real search is in [section 11](08%20kubernetes%20fundamentals_5.md#11-how-the-output-in-this-doc-was-actually-captured) and in `board/provides_08.md`). So this doc does three honest things. (1) It runs for real everything that can be run without a cluster: the official Kubernetes Python client, `kubernetes-validate` (it checks YAML files against the real Kubernetes API schemas for versions 1.34 and 1.37), a Docker experiment that shows what Docker alone cannot do, and real parsing of a kubeconfig file. (2) Where an idea needs a cluster to be seen, it uses a small **teaching simulation in Python**, and every time one is shown it says so: the file starts with a comment *TEACHING SIMULATION, not a cluster, not Kubernetes output* (most also print it as the first line of their output) and the text around the output repeats it. (3) Where only a real cluster can print the output (`kind create cluster`, `kubectl get nodes`), it shows a **labelled documentation sample**, written from the official documentation, marked `sample from <source>, not run here`, with the link. Nothing is ever presented as having come from a cluster when it did not.

This is part 1 of 5. Part 1 covers the folder after doc 08 ([section 1](#1-what-doc-08-adds-and-where-it-lives-the-folder-after-doc-08)), why Kubernetes exists ([section 2](#2-why-kubernetes-what-docker-alone-cannot-do)) and the declarative model with its reconciliation loop ([section 3](#3-the-declarative-model-and-the-reconciliation-loop)). Part 2 covers the control plane and the nodes ([section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)) and what happens between `kubectl apply` and a running Pod ([section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod)). Part 3 covers the objects and their YAML skeleton ([section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)) and labels and selectors ([section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)). Part 4 covers namespaces, contexts and kubeconfig ([section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)) and reading the API ([section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)). Part 5 covers a local cluster for learning ([section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)), how the output was captured and the questions. Doc 09 ([Pods, ReplicaSets and Deployments](09%20pods%20and%20deployments_1.md)) then builds the first real workload.

**Common questions about this doc, and where each one is answered:**

- What does doc 08 add, and what does the devops folder look like now? → [section 1](#1-what-doc-08-adds-and-where-it-lives-the-folder-after-doc-08)
- Why do I need Kubernetes if I already have Docker and Docker Compose? What can Docker alone not do? → [section 2](#2-why-kubernetes-what-docker-alone-cannot-do)
- What does "declarative" mean, and what is the reconciliation loop that everything in Kubernetes is built on? → [section 3](#3-the-declarative-model-and-the-reconciliation-loop)
- What are the API server, etcd, the scheduler and the controller manager? What runs on a node (kubelet, kube-proxy, containerd)? → [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)
- What exactly happens, step by step, between `kubectl apply` and a running Pod? → [section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod)
- What do `apiVersion`, `kind`, `metadata`, `spec` and `status` mean, and why does every object have them? → [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)
- What are labels, selectors and annotations, and why does one wrong character break a Service? → [section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)
- What is a namespace, a context and the kubeconfig file? How do I know which cluster I am talking to? → [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)
- How do I find out which resources exist and which fields a manifest may have (`api-resources`, `explain`, schema validation)? → [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)
- How do I get a cluster on my own Windows laptop (kind, minikube, Docker Desktop) and what do I run first? → [section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)
- Which parts of this doc ran for real, which were simulations, which were documentation samples? → [section 11](08%20kubernetes%20fundamentals_5.md#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions for this doc? → [section 12](08%20kubernetes%20fundamentals_5.md#12-interview-questions-and-practice-questions)

---

## 1. What doc 08 adds, and where it lives: the folder after doc 08

### Simple version

Doc 08 adds **five doc files** (this doc is split in five parts), **nine diagrams**, **one practice file** with eight solved questions, and a new folder, `kubernetes/basics/`. The folder holds a first Kubernetes manifest (a Pod for the Accounts API), a Namespace, a made-up kubeconfig file, and small Python tools that were run to produce the proofs in this doc. Doc 09 adds to the same folder the Deployment manifest of the Accounts API.

### Real-life example

A new shelf in the same library. The Docker shelf is full (docs 01 to 05); the microservices shelf (docs 06 and 07) stands next to it. This doc puts the first books on the Kubernetes shelf, and leaves room: docs 10 to 13 will add their manifests in their own folders, `networking/`, `config/`, `troubleshooting/` and `accounts-api/`.

### Real-world use case

In a real project, Kubernetes manifests live in the same Git repository as the application, usually in a folder named `k8s/` or `deploy/`, so that a pipeline ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod)) can apply them. This devops repository keeps them under `kubernetes/` so that each lesson sits next to the files it explains.

### Technical deep dive

**1. The folder after doc 08.** NEW means added by this doc. Doc 09 adds more files to `kubernetes/basics/`, marked in its own folder section ([doc 09 section 1](09%20pods%20and%20deployments_1.md#1-what-doc-09-adds-and-where-it-lives-the-folder-after-doc-09)).

```
devops/
  docs/
    devops roadmap.md                              (unchanged)
    01 .. 07  (docs of the Docker and microservices groups)   (unchanged)
    08 kubernetes fundamentals_1..5.md             NEW  five parts
  diagrams/
    doc08_docker_vs_cluster.png                    NEW
    doc08_reconcile_loop.png                       NEW
    doc08_architecture.png                         NEW
    doc08_apply_flow.png                           NEW
    doc08_object_skeleton.png                      NEW
    doc08_labels_selectors.png                     NEW
    doc08_namespaces.png                           NEW
    doc08_kubeconfig.png                           NEW
    doc08_local_clusters.png                       NEW
  practice/
    08 kubernetes fundamentals.sh                  NEW  eight solved questions
  kubernetes/
    basics/                                        NEW  (docs 08 and 09 share it)
      namespace-accounts-dev.yaml                  NEW  the Namespace of the Accounts API
      pod-accounts-api.yaml                        NEW  a bare Pod for accounts-api:1.0
      kubeconfig-sample.yaml                       NEW  made-up kubeconfig, no credentials
      bad-missing-selector.yaml                    NEW  four broken manifests used to
      bad-unknown-field.yaml                       NEW  show what schema validation catches
      bad-apiversion.yaml                          NEW
      bad-unquoted-label.yaml                      NEW  a label value 1.0 that YAML reads as a number
      reconcile_sim.py                             NEW  teaching simulation: the control loop
      applyflow_sim.py                             NEW  teaching simulation: apply to running Pod
      selectors_demo.py                            NEW  label selector matching
      build_pod.py                                 NEW  Pod built with the Python client
      request_capture.py                           NEW  the HTTP requests kubectl would send
      explain_schema.py                            NEW  a small "explain" from the real schema
      yaml_pitfalls.py                             NEW  what YAML does to 1.0, no, 08:30 and similar
      api_versions.py                              NEW  which apiVersions the Python client knows
      kubeconfig_demo.py                           NEW  reads kubeconfig-sample.yaml
    accounts-api/  config/  networking/  troubleshooting/     (added by docs 10 to 13)
  docker/ microservices/                           (unchanged, docs 01 to 07)
```

**2. What is in `kubernetes/basics/` and what is not.** The three YAML files are real Kubernetes manifests (they were checked with `kubernetes-validate`, [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)). The Python files are **learning tools**, not part of the application: each one is labelled at its top as a teaching simulation or a teaching reimplementation when it is one. No file contains a real credential: the kubeconfig has made-up values (`AAAA-made-up-not-a-real-certificate`, `made-up-token-not-real`).

**3. What is deliberately not here.** There is no Dockerfile (the image is `accounts-api:1.0` from [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), no Deployment (doc 09, [the Deployment manifest](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)), no Service ([doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)) and no configuration or Secret ([doc 11 section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)).

### Connecting back

The simple version said doc 08 adds docs, diagrams, a practice file and a folder with a first Pod. The tree lists each one, says which are manifests and which are learning tools, and says what the next docs add to the same shelf.

---

## 2. Why Kubernetes: what Docker alone cannot do

### Simple version

Docker runs **one** container, on **one** machine, when **you** tell it to. That is enough for learning and for a small project. A real service needs more: three copies of it in case one fails, copies spread over several machines in case a machine fails, a new version rolled out one copy at a time so nobody sees downtime, and a stable address in front of the changing copies. Doing all of that by hand, with `docker run`, does not scale. **Kubernetes** is a program that does it for you: you describe what you want ("three copies of this image, healthy"), and it keeps making that true.

### Real-life example

A restaurant manager. You do not tell the manager how to staff each table, minute by minute. You say "always have three waiters on the floor". If one goes home sick, the manager calls in another, and you never gave that instruction. Docker alone is like hiring the three waiters yourself, one phone call each, and phoning again every time one leaves.

### Real-world use case

The same cluster runs the FastAPI service, its database and a worker. A new version of the API is rolled out a few copies at a time. Traffic goes only to copies that report themselves healthy. When load grows, the number of copies grows. When a machine dies at night, its containers start again on other machines before anyone wakes up. Almost every company with more than a handful of services ends up running something like this, and "explain what Kubernetes does and why" is the first Kubernetes interview question.

### Technical deep dive

![What Docker alone cannot do](../diagrams/doc08_docker_vs_cluster.png)

**How to read this diagram:** on the left, **Docker alone**: one host (grey) with three containers you started yourself with three separate `docker run` commands. Two are up, one is gone (red). Nothing notices; a restart policy only restarts a program that crashed, on the same machine. If the machine itself dies, all three are gone. On the right, **Kubernetes**: you declare one sentence at the top (purple: "3 copies of accounts-api:1.0") and the cluster keeps it true over three nodes (a node is one machine of the cluster). Node 3 dies (red); the cluster starts a replacement Pod on a node that is alive ("new Pod"). Rolling updates, scaling and spreading are done by the cluster, not by you.

**1. Docker alone, for real.** The run below was made on this machine's Docker engine (29.10.2), with the stand-in base image `pybase:2` ([doc 02 section 11](02%20dockerfiles%20and%20images_4.md#11-how-the-output-in-this-doc-was-actually-captured)) running Python's built-in web server. It tests four claims, one after another.

```
--- two containers whose program crashes after 3 seconds: one with no restart policy, one with --restart on-failure:3 ---
$ docker run -d --name d08-plain pybase:2 python3 -c "import time, sys; time.sleep(3); sys.exit(1)"
$ docker run -d --name d08-keeper --restart on-failure:3 pybase:2 python3 -c "import time, sys; time.sleep(3); sys.exit(1)"
$ docker inspect -f "{{.Name}} status={{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}} policy={{.HostConfig.RestartPolicy.Name}}" d08-plain d08-keeper
/d08-plain status=exited exit=1 restarts=0 policy=no
/d08-keeper status=running exit=0 restarts=3 policy=on-failure

--- a restart policy does not cover a container you stop or kill yourself ---
$ docker run -d --name d08-web --restart always -p 127.0.0.1:20801:8080 pybase:2 python3 -m http.server 8080
$ docker kill d08-web
d08-web
$ docker ps -a --filter name=^d08-web$ --format "table {{.Names}}\t{{.Status}}"
NAMES     STATUS
d08-web   Exited (137) 4 seconds ago

--- docker has no idea of "keep 3 copies": every copy is a separate command with its own name and port ---
$ docker run -d --name d08-copy1 -p 127.0.0.1:20802:8080 pybase:2 python3 -m http.server 8080
$ docker run -d --name d08-copy2 -p 127.0.0.1:20803:8080 pybase:2 python3 -m http.server 8080
$ docker run -d --name d08-copy3 -p 127.0.0.1:20804:8080 pybase:2 python3 -m http.server 8080
$ docker rm -f d08-copy2     (one copy is lost)
d08-copy2
$ docker ps --filter name=^d08-copy --format "table {{.Names}}\t{{.Status}}"
NAMES       STATUS
d08-copy3   Up 6 seconds
d08-copy1   Up 7 seconds

--- a new version has no gap-free way in: the name and the port are taken ---
$ docker run -d --name d08-copy1 -p 127.0.0.1:20802:8080 pybase:2 python3 -m http.server 8080
docker: Error response from daemon: Conflict. The container name "/d08-copy1" is already in use by container "a7727eb35b5146e1cbe2068aa030771bb398fe5b
```

**How to read this output:**

- **First block (two containers whose program crashes after 3 seconds).** `d08-plain` has no restart policy: after 12 seconds it is `status=exited exit=1 restarts=0`, finished and left alone. `d08-keeper` was started with `--restart on-failure:3`: it shows `restarts=3` and `status=running` (it was running its fourth try at that moment, and a policy of `on-failure:3` allows no more than three restarts). So Docker **can** restart a crashed program, but only on this machine and only up to a limit.
- **Second block (`--restart always`, then `docker kill`).** The container was killed by hand and stayed `Exited (137)`. A restart policy does not apply when you stop or kill the container yourself. This was a real surprise while writing the doc; it was kept because it shows that Docker's restart is a reaction to a crash, not a promise about how many copies should exist.
- **Third block ("keep 3 copies").** There is no such command. Three copies are three `docker run` commands, each with its own name and its own host port (20802, 20803, 20804; a published host port can be used by only one container). When `d08-copy2` was removed (as a stand-in for "its machine died"), nothing started a new one: two copies stay.
- **Fourth block (a new version).** Starting a new container with the same name fails with `Conflict. The container name "/d08-copy1" is already in use`. The same would happen for the port. To update without a gap you would have to invent a script that starts new containers on other ports, waits until they work, moves the traffic and removes the old ones. That script is what Kubernetes is.

**2. The list of jobs Docker alone leaves to you.** Each is a job a cluster takes over, and the section that covers it.

| job | with Docker alone | with Kubernetes | where |
|---|---|---|---|
| keep N copies running | you start N containers and watch them | declare `replicas: N` | [doc 09 ReplicaSets](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive) |
| replace a copy that died, also when its machine died | restart policy on the same machine only | the cluster starts a new Pod on any healthy node | [section 3](#3-the-declarative-model-and-the-reconciliation-loop) |
| roll out a new version without downtime | your own script | Deployment rolling update | [doc 09 rollouts](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) |
| send traffic only to copies that work | your own load balancer and checks | readiness probe and Service | [doc 09 probes](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), [doc 10 Services](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) |
| a stable address while copies come and go | fixed ports on one host | Service and cluster DNS | [doc 10 DNS](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) |
| put each copy where there is room | you choose the machine | the scheduler, using CPU and memory requests | [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster), [doc 09 resources](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) |
| keep passwords and settings out of images | `-e` flags and Compose files ([doc 04](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)) | ConfigMaps and Secrets | [doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) |
| store data that must survive | named volumes on one host ([doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)) | PersistentVolumes, StatefulSets | [doc 11](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) |

**3. Docker Compose is not the answer to all of it.** [Doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) describes the Accounts API and its database as one file for one machine; it is the right tool for development and tests. Compose has no idea of several machines, no rolling update with health checks that decide where traffic goes, and no replacement of a lost machine. Kubernetes keeps the same idea (a file describes the wanted state) and extends it to a group of machines.

**4. What Kubernetes does not do.** It does not build images (that is Docker or a CI job, [doc 02](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it), [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#6-building-the-docker-image-and-tagging-it)). It does not replace Docker as the thing that makes containers: on a node, a **container runtime** (almost always containerd, [doc 01 section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)) does that. It does not make a bad application good: if the app leaks memory or ignores its health endpoint, Kubernetes will restart it forever and report it faithfully ([doc 09](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled), [doc 12](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled)).

**5. One honest limit of this machine.** The diagram's right side (a cluster surviving a dead node) could **not** be run here, because no cluster can be obtained in this sandbox ([section 11](08%20kubernetes%20fundamentals_5.md#11-how-the-output-in-this-doc-was-actually-captured)). What is shown for it later is a simulation ([section 3](#3-the-declarative-model-and-the-reconciliation-loop)) and documentation samples. What is proven above is the left side: what Docker alone cannot do.

### Connecting back

The simple version said Docker runs one container when you tell it to, and Kubernetes keeps a promise you describe. The experiment shows the first half exactly: a crashed program restarted on one machine only, a hand-killed container left dead, "three copies" being three separate commands, and a new version blocked by a name conflict. The restaurant example maps the same way: Docker alone is phoning each waiter yourself. The table lists every job the manager takes over, each with the section that covers it.

---

## 3. The declarative model and the reconciliation loop

### Simple version

Kubernetes has one idea behind everything: you do not give it **commands**, you give it a **description of what you want**. "There should be three copies of this program." Then, all the time, a small program called a **controller** looks at what exists, compares it with what you asked for, and fixes the difference. If one copy is missing, it creates one. If a copy too many exists, it removes one. This is called a **reconciliation loop**: look, compare, act, and look again, forever.

### Real-life example

A thermostat. You do not tell the heating "switch on for ten minutes". You set 20 degrees. The thermostat measures the room (actual state), compares it with 20 (desired state), switches the heating on or off to close the gap, and measures again. If a window is opened and the room cools, you did not give any new instruction: the loop sees the difference and acts.

### Real-world use case

This is why a Kubernetes cluster heals itself without a person in the middle. A node dies at 3 am: the Pods on it are gone from the actual state, the desired state still says "3 copies", and the controller creates new Pods elsewhere. It is also why `kubectl apply` is safe to repeat: applying the same file again changes nothing, because desired and actual already match.

### Technical deep dive

![The reconciliation loop](../diagrams/doc08_reconcile_loop.png)

**How to read this diagram:** three boxes in a row. On the left, **desired state** (purple): what you declared, here `replicas: 3` in the `spec` of an object. On the right, **actual state** (blue): what really exists, here 2 Pods running. In the middle, **the controller** (amber) reads both (the two arrows labelled "reads"), works out the difference (1), acts (creates one Pod, the green box at the bottom), and goes back to step 1. The green arrow on the right closes the loop: the world changes (the new Pod starts, or another one dies) and the controller sees it on its next look. The note on the left says you change only the desired state, and the note below says the controller never asks "what happened?", it only compares what is with what should be.

**1. Imperative against declarative.** An **imperative** instruction says *how*: "start a container", "stop that one". A **declarative** description says *what*: "three copies of this image". With `docker run` you give the first kind; with a Kubernetes manifest you give the second kind. The difference matters most when something goes wrong: an instruction that fails leaves you to decide what to do, while a description that is not true yet is simply worked on until it is.

**2. Desired state, actual state, controller.** Every Kubernetes object has a **`spec`** (the desired state, written by you) and a **`status`** (the actual state, written by Kubernetes; [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)). A **controller** is a loop that watches objects of one kind and makes the world match their `spec`. The Deployment controller, the ReplicaSet controller, the Node controller and others are all small loops of this shape. They run together inside one program, the *controller manager* ([section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)).

**3. The loop, run for real as a teaching simulation.** The file below is a few lines of Python that model one controller: it keeps `desired["replicas"]` Pods in a list. It is a **teaching simulation**: it is not a cluster and not Kubernetes code, and its output says so on its first line.

```
 1  # TEACHING SIMULATION of a reconciliation loop. not a cluster, not kubernetes output.
 2  # it models one idea: compare desired state with actual state, then act to close the gap.
 3  import itertools
 4
 5  desired = {"replicas": 3}          # what the user declared (kept in etcd in a real cluster)
 6  actual = []                        # the pods that exist right now
 7  counter = itertools.count(1)
 8
 9  def new_pod():
10      return f"accounts-api-{next(counter):02d}"
11
12  def reconcile():
13      # one pass of the controller: look, compare, act
14      diff = desired["replicas"] - len(actual)
15      if diff > 0:
16          for _ in range(diff):
17              p = new_pod(); actual.append(p)
18              print(f"    controller: have {len(actual)-1}, want {desired['replicas']} -> create {p}")
19      elif diff < 0:
20          for _ in range(-diff):
21              p = actual.pop()
22              print(f"    controller: have {len(actual)+1}, want {desired['replicas']} -> delete {p}")
23      else:
24          print(f"    controller: have {len(actual)}, want {desired['replicas']} -> nothing to do")
25
26  events = [
27      ("the user applies replicas: 3", lambda: None),
28      ("a pod crashes (node problem)", lambda: actual.remove("accounts-api-02")),
29      ("the user changes replicas to 5", lambda: desired.update(replicas=5)),
30      ("two pods are deleted by mistake", lambda: [actual.pop(0), actual.pop(0)]),
31      ("the user changes replicas to 2", lambda: desired.update(replicas=2)),
32  ]
33  print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)")
34  for i, (what, act) in enumerate(events, 1):
35      print(f"tick {i}: {what}")
36      act()
37      print(f"    state before the loop runs: {sorted(actual)}")
38      reconcile()
39      print(f"    state after:  {sorted(actual)}")
```

**What each part does:**

- Lines 1 and 2: the label. The first words of the file, and of its output, say what it is not.
- Lines 5 to 7: the desired state (`replicas: 3`), the actual state (an empty list of Pods), and a counter used to name new Pods.
- Lines 9 and 10: `new_pod()` makes a name such as `accounts-api-01`.
- Lines 12 to 24: `reconcile()` is the controller: it computes `diff = desired - actual`. If `diff` is positive it creates Pods, if negative it deletes Pods, and if zero it does nothing. It never asks why the numbers differ.
- Lines 26 to 32: five events, one per tick: the first apply, a crash, a change to 5, two Pods deleted "by mistake", and a change to 2.
- Lines 33 to 39: for each event, change the world or the desired state, print what is there, run the loop once, print what is there afterwards.

```
TEACHING SIMULATION (python, not a cluster, not kubernetes output)
tick 1: the user applies replicas: 3
    state before the loop runs: []
    controller: have 0, want 3 -> create accounts-api-01
    controller: have 1, want 3 -> create accounts-api-02
    controller: have 2, want 3 -> create accounts-api-03
    state after:  ['accounts-api-01', 'accounts-api-02', 'accounts-api-03']
tick 2: a pod crashes (node problem)
    state before the loop runs: ['accounts-api-01', 'accounts-api-03']
    controller: have 2, want 3 -> create accounts-api-04
    state after:  ['accounts-api-01', 'accounts-api-03', 'accounts-api-04']
tick 3: the user changes replicas to 5
    state before the loop runs: ['accounts-api-01', 'accounts-api-03', 'accounts-api-04']
    controller: have 3, want 5 -> create accounts-api-05
    controller: have 4, want 5 -> create accounts-api-06
    state after:  ['accounts-api-01', 'accounts-api-03', 'accounts-api-04', 'accounts-api-05', 'accounts-api-06']
tick 4: two pods are deleted by mistake
    state before the loop runs: ['accounts-api-04', 'accounts-api-05', 'accounts-api-06']
    controller: have 3, want 5 -> create accounts-api-07
    controller: have 4, want 5 -> create accounts-api-08
    state after:  ['accounts-api-04', 'accounts-api-05', 'accounts-api-06', 'accounts-api-07', 'accounts-api-08']
tick 5: the user changes replicas to 2
    state before the loop runs: ['accounts-api-04', 'accounts-api-05', 'accounts-api-06', 'accounts-api-07', 'accounts-api-08']
    controller: have 5, want 2 -> delete accounts-api-08
    controller: have 4, want 2 -> delete accounts-api-07
    controller: have 3, want 2 -> delete accounts-api-06
    state after:  ['accounts-api-04', 'accounts-api-05']
```

**How to read this output** (it is a simulation: a model of the idea, not a recording of a cluster):

- **Tick 1**: nothing exists, the wanted number is 3, so the controller creates `accounts-api-01` to `03`. Creating, not "starting": each line says "have N, want 3".
- **Tick 2**: `accounts-api-02` crashed. The controller did not hear about a crash; it only saw "have 2, want 3" and created `accounts-api-04`. That is self-healing as a side effect of comparing numbers.
- **Tick 3**: the **user** changed the desired state to 5. Same controller, same code, two new Pods. A scale-up is just a different `spec`.
- **Tick 4**: two Pods were deleted by hand. The loop restores them (`07` and `08`), because the desired state is still 5. This is why deleting a Pod that belongs to a Deployment achieves nothing for long.
- **Tick 5**: desired state 2, actual 5, so three Pods are deleted. The controller works in both directions.

**4. What the simulation leaves out, on purpose.** A real controller does not poll in a fixed tick: it **watches** the API server and is woken by a change ([section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)). It works on objects stored in etcd, not on a Python list. It is slowed by real startup times and it must handle errors (a Pod that cannot be scheduled stays `Pending`, [doc 12](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)). And a Deployment does not create Pods itself: it creates a **ReplicaSet**, and the ReplicaSet creates Pods ([doc 09](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)). One real controller, one chain of loops.

**5. Level-triggered, not edge-triggered.** The simulation reacts to the *state* ("have 2, want 3"), not to the *event* ("a Pod died"). That property has a name: Kubernetes controllers are **level-triggered**. It is what makes them robust: if the controller itself was down for an hour and missed ten events, it still starts the next loop with the right answer, because it only needs the current state and the current wish.

**6. `kubectl apply` is declarative, `kubectl run` and `kubectl create` are imperative.** `kubectl apply -f file.yaml` says "make the cluster match this file" and can be run again and again. `kubectl create` fails if the object already exists, and `kubectl run`, `kubectl scale` and `kubectl set image` are one-off instructions. All are used in practice; the series uses `apply` for everything that must be repeatable, and the pipeline of doc 16 does the same.

### Connecting back

The simple version said you describe what you want and a controller fixes the difference, forever. The thermostat is the same loop in a house. The simulation shows it with Pods: a crash, a scale-up, a mistaken delete and a scale-down are all handled by one rule, "compare and close the gap", and the next section shows which real programs run those loops and where the desired state is kept.
