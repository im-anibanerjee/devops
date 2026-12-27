# 09 — Pods, ReplicaSets and Deployments, part 6 of 6: how the output was captured, and the questions

[Part 5](09%20pods%20and%20deployments_5.md) finished the Deployment of the Accounts API. This last part is two things. First the honest list of what was **run for real**, what was a **teaching simulation**, what was a **labelled documentation sample** and what was **not run at all**, because this doc was written on a machine with Docker but **no Kubernetes cluster**. Then the **interview questions** for the whole doc and the **practice questions** (the practice file `09 pods and deployments.sh`).

**Common questions about this part, and where each one is answered:**

- Which results in this doc are real, which are simulations and which are documentation samples? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What surprised me while capturing, and what did I keep on purpose? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- Which Kubernetes version were the manifests validated against? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions on Pods, ReplicaSets, Deployments, probes and resources, with short answers? → [section 12](#12-interview-questions-and-practice-questions)
- What are the eight practice questions and how do I run them? → [section 12](#12-interview-questions-and-practice-questions)

---

## 11. How the output in this doc was actually captured

### Simple version

Nothing in this doc is presented as something it is not. Some results were **really run** here: Docker containers that show the same ideas, and the official Kubernetes tools that check a file without a cluster. Some are **small Python programs** that play an idea (a rolling update, a probe timeline), and each says on its first line that it is a **teaching simulation**. Some are **samples copied in spirit from the official documentation**, because only a real cluster can print them, and each says `sample from <source>, not run here` and gives the link. And some things **were not run at all**, and this section names them.

### Real-life example

A guide to a mountain written by someone who could walk to the foot of it: "I measured the path to the foot myself (real runs), I drew the summit from a model (simulation), I copied the view from the summit from the tourist office's photograph and say whose it is (sample), and I did not climb it (not run)."

### Real-world use case

When your own cluster shows something different from a tutorial, the first question is what exactly the author ran. In an interview the same habit is useful: "I ran this part, I know that part from the documentation" is a stronger answer than a confident guess. The table of what ran is also the list of things to **repeat on your own kind or minikube cluster** ([doc 08](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)), which will show the real output next to the samples.

### Technical deep dive

**1. The tools, and the Kubernetes version.** The machine has Docker 29.10.2 (shared with other jobs, only containers with the prefix `d09-` and host ports 20900 to 20999 were used), Python 3.13 and a virtualenv with `kubernetes` 37.0.3 (the official client), `kubernetes-validate` 1.37.0 and PyYAML 6.0.5. There is **no `kubectl`, no `kind`, no `minikube` and no cluster** ([doc 08 section 12](08%20kubernetes%20fundamentals_5.md#12-how-the-output-in-this-doc-was-actually-captured) has the search). Every manifest was validated against Kubernetes **1.34** and **1.37**, in `--strict` mode. The machine uses **cgroup version 1**, which changes a file name in the memory and CPU runs ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)). The stand-in base image `pybase:2` (a Python 3.13 root file system) was used where a small Python image was needed; `accounts-api:1.0` is the real Accounts API image of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line).

**2. What ran for real.**

| what | where | tool |
|---|---|---|
| a Pod imitated with `--network container:` and a shared volume: refused call at one second, answer after ten, same host name and IP, shared file, init order | [section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage) | Docker with `accounts-api:1.0` and `pybase:2` |
| HTTP probes: 200, 404, connection refused, slow server with two timeouts, a frozen container (`docker pause`) | [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) | `probe_http.py` (an imitation of the kubelet's request) against the real app |
| start time of the Accounts API (three runs, and an earlier capture) | [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) | `startup_time.sh` |
| a Docker health check that fails: `unhealthy`, streak 5, `running=true`, `restarts=0` | [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) | Docker with `accounts-api:1.0` |
| memory limits (256m, 48m, 64m, 96m, 50m with a 200 MB request) and the cpu limit with the kernel's throttling counters | [section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) | Docker with `accounts-api:1.0` and `pybase:2` |
| the `securityContext` flags on the unchanged image, and the tmpfs permission surprise | [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) | Docker |
| strict validation of 6 good and 3 broken files against 1.34 and 1.37, and the same typo without `--strict` | [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) | `kubernetes-validate` 1.37.0 |
| the Deployment loaded into the official client's classes and read back | [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) | `kubernetes` 37.0.3 |
| the restart-policy behaviour of Docker | [section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy) | run in doc 08, reused here by link ([doc 08 section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do)) |

All of these runs were repeated in this session, because the Docker engine had been restarted since an earlier capture; the files in `runs/` are the repeated ones. The measurements moved a little (start time, the busy-loop timings), and where it matters both numbers are in the text.

**3. Teaching simulations and reimplementations (not clusters, not Kubernetes code).** Each prints or carries its label.

| what | where | file |
|---|---|---|
| what a ReplicaSet counts and acts on (four cases) | [section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive) | `rs_sim.py` |
| which edits of a Deployment create a new ReplicaSet (eight edits of the real manifest) | [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) | `template_change_sim.py` |
| the rolling update rounds for six settings, and `Recreate` | [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) | `rollout_sim.py` |
| the timeline of the three probes, seven scenarios including the Accounts API | [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) | `probe_timeline.py` |
| the QoS class from requests and limits (documented rule) | [section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) | `qos_class.py` |
| two rules the API server enforces but a schema cannot show | [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) | `check_deployment.py` |

What they leave out is said where each is shown. The real controller works on events and does not move in rounds; the real scheduler and eviction have many more rules; the real probes include `timeoutSeconds` on every request and small random start offsets.

**4. Labelled documentation samples (not run here).** Every one starts with the words "sample from ... not run here" or says "a sample" in the text before it, and gives its source:

| sample | where | source |
|---|---|---|
| `kubectl get pods` (READY `2/2`) | [section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage) | the page "Debug Running Pods" (https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/) |
| `Init:0/1` then `Running` | [section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy) | the page "Debug Init Containers" (https://kubernetes.io/docs/tasks/debug/debug-application/debug-init-containers/) |
| deleting a Pod of a ReplicaSet and the replacement | [section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive) | the ReplicaSet page (https://kubernetes.io/docs/concepts/workloads/controllers/replicaset/) |
| `apply`, `get deployments`, `scale`, and the three-object listing | [section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates), [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) | the Deployments page (https://kubernetes.io/docs/concepts/workloads/controllers/deployment/) |
| `set image`, `rollout status` | [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) | the task page "Update a Deployment Without Downtime" (https://kubernetes.io/docs/tasks/run-application/update-deployment-rolling/) |
| `rollout history`, `rollout undo` | [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) | the Deployments page (above) |
| the `Unhealthy` and `Killing` events of a failing probe | [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) | the page "Configure Liveness, Readiness and Startup Probes" (https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/) |
| the `FailedScheduling` event, the rule about `OOMKilled` | [section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) | the page "Resource Management for Pods and Containers" (https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/) |
| native sidecars stable since 1.33 | [section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy) | the page "Sidecar Containers" (https://kubernetes.io/docs/concepts/workloads/pods/sidecar-containers/) |

**An honest limit of these samples:** the page-reading tool could only read the headings and the first part of these pages, not their full bodies, so the samples were written from the **search excerpts of those pages** (which did contain the `rollout status` lines, the `get deployments` columns, the sidecar and restart statements and the defaults) and from the general documented behaviour. The `rollout history`, `describe` event and `OOMKilled` samples follow the documented fields and wording but their **exact column spacing may differ** from a current `kubectl`; names, hashes, ages and counts are examples everywhere. Nothing in a sample is claimed as a measurement.

**5. What was not run at all.** Any `kubectl` command against any cluster. The Pods `pod-sidecar.yaml` and `pod-init.yaml` (validated only: they use `busybox:1.37`, which cannot be pulled here). A real rolling update, a real rollback, real probes of a kubelet, a real eviction, a real `OOMKilled` event in Kubernetes (the Docker run proves the kernel half). Native sidecar containers (`initContainers` with `restartPolicy: Always`): described from the documentation, never validated or run. The behaviour of a Kubernetes `emptyDir` for a non-root user. Services, Ingress, ConfigMaps and the database ([doc 10](10%20services%20and%20ingress_1.md) to [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md)).

**6. Real surprises, kept on purpose.**

- **A call one second after the start was refused** ([section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)); the start took 1.3 to 1.7 s now and 4.9 to 7 s in an earlier capture ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)). It is the reason for the startup probe.
- **An idle 62 MiB app could not start under a 64 MB limit** ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)): start needs more than idle.
- **A tmpfs `/tmp` is owned by root with mode 755**, so a non-root user could not write there until `mode=1777` ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).
- **A Docker health check marks but does not restart** ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).
- **The validator accepts two real mistakes** (a selector that does not match the template, and both rollout numbers at zero) and, without `--strict`, accepts a typo too ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).
- **The imitation's own limit:** a Docker container that joined another's network keeps running after the holder is removed, which a Pod would not do ([section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)).

### Connecting back

The simple version said four kinds of result exist: real runs, simulations, samples and things not run. The tables list each with its section and, for samples, its link. The mountain guide holds: the foot of the mountain was measured (Docker and the validator), the summit was drawn from a model (the simulations), the view was copied from the tourist office (the samples), and the climb was not made (no cluster). The list of surprises is the list of places where reality was not what a first guess would say.

---

## 12. Interview questions and practice questions

### Simple version

Here are the questions an interviewer is likely to ask about Pods, ReplicaSets, Deployments, probes and resources, each with a **short answer** and a link to the section that proves it. Then come eight **practice questions** you can run yourself in a shell. Read the question, say the answer aloud in your own words, then check it against the link.

### Real-life example

A driving test again: first the questions about the rules (interview questions), then driving (the practice file on your machine).

### Real-world use case

"What happens when you update a Deployment?" and "what is the difference between liveness and readiness?" open most Kubernetes rounds. The notes say Kubernetes was real experience on an earlier project: attach these answers to the services you actually deployed there, and the answer becomes a story and not a definition.

### Technical deep dive

**Interview questions, with short answers:**

1. **What is a Pod, and why not just a container?** The smallest deployable unit: one or more containers that share one IP address, one set of ports, `localhost` and volumes, and are scheduled and deleted together on one node. A Pod is the unit that has an address and a lifecycle. ([section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage))
2. **When do you put two containers in one Pod?** Only when they must share a machine and a lifecycle and scale together: a sidecar (log shipper, proxy), an adapter, an init helper. An API and its database are separate Pods. ([section 2](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage))
3. **What is an init container, and what is a sidecar?** An init container runs to completion, in order, before the app containers start. A sidecar runs next to the app for the whole life of the Pod; since Kubernetes 1.33 a native sidecar is an init container with `restartPolicy: Always`. ([section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy))
4. **What are the Pod phases and the `restartPolicy` values?** `Pending`, `Running`, `Succeeded`, `Failed`, `Unknown`. `Always` (the default, required for Deployments), `OnFailure` and `Never` (Jobs). The kubelet restarts with an exponential back-off up to five minutes, which is what `CrashLoopBackOff` shows. ([section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy))
5. **What does a ReplicaSet do, and how does it find its Pods?** It keeps the number of Pods matching its label selector equal to `replicas`, creating from its template or deleting. It finds them by labels, so a bare Pod with the same label is counted and a typo in a label is invisible. ([section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive))
6. **What does a Deployment add to a ReplicaSet?** Rolling updates and rollback: for each new Pod template it creates a new ReplicaSet, moves the Pods over at a controlled pace and keeps the old ReplicaSets at zero for rollback. ([section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates))
7. **Which changes to a Deployment start a rollout?** Only changes to `spec.template` (image, env, resources, probes, Pod labels). Changing `replicas`, the strategy or the Deployment's own labels does not. ([section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates))
8. **Explain `maxSurge` and `maxUnavailable` with numbers.** With 2 replicas, `maxSurge 1` and `maxUnavailable 0`: at most 3 Pods in total, at least 2 ready at every moment; create one new, wait for ready, remove one old, repeat. Percentages: surge rounds up, unavailable rounds down (25 percent of 10 gives 3 and 2); the defaults are 25 percent each; both cannot be 0. ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history))
9. **How do you roll back, and what does the history show?** `kubectl rollout undo deployment/NAME` (or `--to-revision=N`): the old ReplicaSet is scaled up again and renumbered; `rollout history` lists revisions, kept up to `revisionHistoryLimit`. ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history))
10. **When would you use `Recreate`?** When two versions must never run together (an incompatible schema or lock); it stops all old Pods first, so there is a gap. ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history))
11. **What is the difference between liveness, readiness and startup probes?** Startup: has the app finished starting (holds the others back; failing restarts). Readiness: may it receive traffic now (failing removes it from the Service, no restart). Liveness: is it stuck for good (failing restarts the container). ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup))
12. **A new Pod is `Running` but `0/1` ready. Why?** Its readiness probe fails: a wrong path (the real run gave 404 on `/health`), a timeout shorter than the real response time, or the app not up yet. Read the `Unhealthy` events in `describe`. ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), [doc 12](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe))
13. **Why have a startup probe at all?** Without it a liveness probe with short periods kills a slow-starting app during its start and creates a loop. The startup probe gives a start budget (the Accounts API: 2 seconds times 30 failures is 60 seconds) and holds liveness and readiness back until it passes. ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup))
14. **What do requests and limits do?** The request is what the scheduler books on a node, and a weight for CPU under contention; the limit is a ceiling enforced by the kernel. ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled))
15. **What happens above a CPU limit, and above a memory limit?** CPU is throttled (slower, not killed); memory is killed by the kernel with `OOMKilled`, exit code 137 (128 + signal 9). ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled), [doc 12](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled))
16. **What are the QoS classes?** `Guaranteed` (requests equal to limits for CPU and memory in every container), `BestEffort` (nothing set), `Burstable` (the rest); they decide who is evicted first under node memory pressure. The Accounts API Deployment is Burstable. ([section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled))
17. **Walk me through your Deployment YAML.** Namespace, labels, two replicas, rolling update 1 and 0, one selector label equal to the template's, one container with a named port, three probes on `/docs`, requests and limits, a non-root security context with a read-only root file system and a `/tmp` volume. ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api))
18. **Your offline validation passes. Is the manifest right?** Not necessarily: a schema validator misses rules between fields (selector against template labels, both rollout numbers at zero) and cannot know about a wrong image or path. Use `--strict`, then `kubectl apply --dry-run=server` on a real cluster. ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api))

**The practice questions.** The file `practice/09 pods and deployments.sh` has eight solved questions. Each is a few shell commands followed by `try_it_out` blocks: real output where the command can run without a cluster (Docker, the validator, the Python tools), and a clearly labelled `output (sample from <source>, not run here):` block where only a cluster could print it. It needs Docker for questions 1, 5 and 6 and `pip install kubernetes kubernetes-validate pyyaml` in a virtual environment for the others; on your own machine use `python:3.13-slim` wherever it says `pybase:2`. Run it from the `devops` folder of the repo.

1. Imitate a Pod with Docker: two containers that share `localhost`.
2. Work out a rolling update by hand and by program (10 replicas with 25 percent; 2 with 1 and 0), and see the case that cannot move.
3. See what a ReplicaSet counts, and which edits of a Deployment start a rollout.
4. Probe a web server the way a probe does (success, wrong path, refused, timeout) and read the probe timeline.
5. Show that a Docker health check only marks a container unhealthy.
6. Kill a container with a memory limit and slow one down with a CPU limit, and read the numbers.
7. Validate the Deployment and the broken files offline, and see which mistakes a schema cannot catch.
8. Roll out a new image, read the history and go back (labelled samples), and check the QoS class offline.

### Connecting back

The simple version said the section gives questions with short answers and eight practice questions. Each answer ends with the section that proves it, so a weak answer sends you to the right place: the numbers of a rolling update are in [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history), the three probes and their timeline in [section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), the memory kill and the throttling in [section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled), and the line-by-line file in [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api). The driving test holds: the questions are the rules, the practice file is the driving, and the samples in it are marked so that you know which parts only a real cluster can confirm.
