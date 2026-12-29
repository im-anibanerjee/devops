# 18 — kubectl and troubleshooting, part 4 of 4: how it was captured, and the questions

Parts 1 to 3 ([part 1](18%20kubectl%20and%20troubleshooting_1.md), [part 2](18%20kubectl%20and%20troubleshooting_2.md), [part 3](18%20kubectl%20and%20troubleshooting_3.md)) gave the commands, the method and six failures with a broken and a fixed manifest each. None of it was applied to a cluster, because none exists on the machine used to write this doc. This last part does two jobs. [section 11](#11-how-the-output-in-this-doc-was-actually-captured) lists what was **run for real**, what was a **teaching simulation**, what was a **labelled documentation sample** and what was **not run at all**, so that you know how far each statement can be trusted. [section 12](#12-interview-questions-and-practice-questions) turns the doc into **interview questions** and points at the practice file. The next doc, [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md), applies the whole manifest set of the Accounts API and uses the method of this doc when something goes wrong ([doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [doc 19 section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)).

**Common questions about this part, and where each one is answered:**

- Which parts of this doc ran for real, and which are samples or simulations? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- Which Kubernetes version were the manifests validated against? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What surprised me while building this doc? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions on `kubectl` and troubleshooting? → [section 12](#12-interview-questions-and-practice-questions)
- Where are the practice questions, and what do they cover? → [section 12](#12-interview-questions-and-practice-questions)

---

## 11. How the output in this doc was actually captured

### Simple version

Everything in doc 18 is one of four kinds: **run for real** (a command or a program that was executed, with its output pasted), **a teaching simulation** (a small Python program applying a documented rule to the real manifests, labelled every time), **a documentation sample** (copied in spirit from kubernetes.io, labelled "sample from ..., not run here", with its link) and **not run at all**. You can use all four, as long as you know which one you are reading.

### Real-life example

A doctor's notes that separate "I measured this", "the textbook says this" and "I have not examined this". The notes are still useful; they just never pretend.

### Real-world use case

When a tutorial and your cluster disagree, the first question is whether the author ran that command. In this doc every `kubectl get`, `describe` and `events` listing is a sample, so a different column header on your cluster is not a sign that something is broken. The Docker runs (the exit code 137, the 404, the growing waits) were printed by the machine and are good evidence of how the same image behaves.

### Technical deep dive — what is what

**1. The machine and the tools.** The Docker engine (version 29.10.2) ran the Docker parts with the Accounts API image `accounts-api:1.0` of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) and the stand-in base image `pybase:2` (a Python 3.13 root file system imported with `docker import`; the real equivalent is `python:3.13-slim`). Containers and the stand-in registry used the host ports 21200 and 21201 (the range assigned to this doc, from its number before the renumbering, 12) and were removed after each capture. The Python tools ran with Python 3.13, `PyYAML` and the official `kubernetes` package. **There is no cluster, no `kubectl`, no `kind` and no `minikube`** ([doc 10 section 10](10%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) explains the options on your own machine).

**2. Validated against which Kubernetes version.** All fourteen manifest files of `kubernetes/troubleshooting/` (six cases; the Pending case has four files; the two `pvc` files and the two `06-noendpoints` files hold two objects each) were checked with `kubernetes-validate --strict` against the real API schemas of **Kubernetes 1.34 and 1.37**, the pair used by docs 10 to 16. The output is in the file `validate_both.txt`:

```
01-imagepull/broken.yaml passed for resource deployment/accounts-api against version 1.34
01-imagepull/fixed.yaml passed for resource deployment/accounts-api against version 1.34
02-crashloop/broken.yaml passed for resource deployment/accounts-api against version 1.34
02-crashloop/fixed.yaml passed for resource deployment/accounts-api against version 1.34
03-pending/broken-cpu.yaml passed for resource deployment/accounts-api against version 1.34
03-pending/broken-pvc.yaml passed for resource deployment/accounts-api against version 1.34
03-pending/broken-pvc.yaml passed for resource persistentvolumeclaim/accounts-audit against version 1.34
03-pending/fixed-cpu.yaml passed for resource deployment/accounts-api against version 1.34
03-pending/fixed-pvc.yaml passed for resource deployment/accounts-api against version 1.34
03-pending/fixed-pvc.yaml passed for resource persistentvolumeclaim/accounts-audit against version 1.34
04-readiness/broken.yaml passed for resource deployment/accounts-api against version 1.34
04-readiness/fixed.yaml passed for resource deployment/accounts-api against version 1.34
05-oom/broken.yaml passed for resource deployment/accounts-api against version 1.34
05-oom/fixed.yaml passed for resource deployment/accounts-api against version 1.34
06-noendpoints/broken.yaml passed for resource deployment/accounts-api against version 1.34
06-noendpoints/broken.yaml passed for resource service/accounts-api against version 1.34
06-noendpoints/fixed.yaml passed for resource deployment/accounts-api against version 1.34
06-noendpoints/fixed.yaml passed for resource service/accounts-api against version 1.34
01-imagepull/broken.yaml passed for resource deployment/accounts-api against version 1.37
01-imagepull/fixed.yaml passed for resource deployment/accounts-api against version 1.37
02-crashloop/broken.yaml passed for resource deployment/accounts-api against version 1.37
02-crashloop/fixed.yaml passed for resource deployment/accounts-api against version 1.37
03-pending/broken-cpu.yaml passed for resource deployment/accounts-api against version 1.37
03-pending/broken-pvc.yaml passed for resource deployment/accounts-api against version 1.37
03-pending/broken-pvc.yaml passed for resource persistentvolumeclaim/accounts-audit against version 1.37
03-pending/fixed-cpu.yaml passed for resource deployment/accounts-api against version 1.37
03-pending/fixed-pvc.yaml passed for resource deployment/accounts-api against version 1.37
03-pending/fixed-pvc.yaml passed for resource persistentvolumeclaim/accounts-audit against version 1.37
04-readiness/broken.yaml passed for resource deployment/accounts-api against version 1.37
04-readiness/fixed.yaml passed for resource deployment/accounts-api against version 1.37
05-oom/broken.yaml passed for resource deployment/accounts-api against version 1.37
05-oom/fixed.yaml passed for resource deployment/accounts-api against version 1.37
06-noendpoints/broken.yaml passed for resource deployment/accounts-api against version 1.37
06-noendpoints/broken.yaml passed for resource service/accounts-api against version 1.37
06-noendpoints/fixed.yaml passed for resource deployment/accounts-api against version 1.37
06-noendpoints/fixed.yaml passed for resource service/accounts-api against version 1.37
```

**How to read this output:** the first 18 lines are Kubernetes 1.34 and the last 18 are 1.37; each line is one object. A file with two documents gives two lines. Every line says `passed`, **including every `broken.yaml`**, and that is the first lesson of this doc: the validator checks shape and types, it cannot know that a tag does not exist, that `/health` returns 404 or that a selector names the wrong label. The names used in the files are the names of the other docs (namespace `accounts-dev`, Deployment and container `accounts-api`, label `app.kubernetes.io/name: accounts-api`, probes on `/docs`, the Service `accounts-api` of [doc 14](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)), so a broken file here differs from the manifest of [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) only in the one line that makes it broken.

**3. Run for real.**

| what | where | what the output proves |
|---|---|---|
| a tag that does not exist and a repository that needs a login, against a tiny stand-in registry started on port 21201 | [section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) | the two endings of the pull error: `not found` and `pull access denied` |
| a typo in the start command, exit code 3, and a container that always fails under `--restart on-failure` | [section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff) | the last words of a dead container, and waits that grow |
| `docker run --cpus 64` on a machine with fewer cores | [section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) | Docker refuses at once where Kubernetes keeps the Pod `Pending` |
| the Accounts API asked for `/docs` and `/health`; two containers with a health command on each | [section 8](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe) | 200 against 404; Docker marks `unhealthy` and keeps the container running |
| a Python program that grows by 5 MiB per step under a 64 MiB limit; the real image at 64 MiB and 96 MiB | [section 9](18%20kubectl%20and%20troubleshooting_3.md#9-oomkilled) | exit 137, `OOMKilled=true`, a log that just stops; the app idles at about 62 MiB and 64 MiB is on the edge |
| the Python client reading a made-up kubeconfig | [section 3](18%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to) | contexts, current context, the effect of choosing another |
| `kubernetes-validate --strict` on every file, and `diff` of each broken and fixed pair | every case | the broken files are valid; the difference is one or two lines |

**4. Teaching simulations** (Python; each says "TEACHING SIMULATION, not a cluster, not Kubernetes output" or states that it only reimplements a rule):

| program | what it applies | where |
|---|---|---|
| `schedule_fit.py` | the scheduler's room arithmetic: requests are added, limits and real use do not count; a claim for a missing storage class | [section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) |
| `selector_match.py` | the label rule: every key and value of the selector must be present and equal on the Pod | [section 10](18%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label) |
| `jsonpath_mini.py`, `explain_mini.py` | a path walked through a real manifest; field documentation read from the real client models | [section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) |
| `kubeconfig_check.py` | contexts of a file, read with the real Python client | [section 3](18%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to) |

The simulations read the **real manifests of the case** wherever there is one, so their numbers cannot drift from the files.

**5. Labelled documentation samples** (output not produced on this machine; each carries "sample from ..., not run here" and its link):

| sample | source |
|---|---|
| `kubectl get pod test-pod -o wide` | "Pod Scheduling Readiness", https://kubernetes.io/docs/concepts/scheduling-eviction/pod-scheduling-readiness/ |
| the events table of `kubectl describe pod`; `kubectl debug` with an ephemeral container | "Debug Running Pods", https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/ |
| `kubectl port-forward deployment/mongo 28015:27017` | "Use Port Forwarding to Access Applications in a Cluster", https://kubernetes.io/docs/tasks/access-application-cluster/port-forward-access-application-cluster/ |
| `kubectl rollout status` | "Performing a Rolling Update", https://kubernetes.io/docs/tasks/run-application/update-deployment-rolling/ |
| `kubectl top pod`, `get pod` showing `OOMKilled`, `lastState.terminated` | "Assign Memory Resources to Containers and Pods", https://kubernetes.io/docs/tasks/configure-pod-container/assign-memory-resource/ |
| `kubectl get pod` and `describe pod` of a Pod whose CPU request does not fit | "Assign CPU Resources to Containers and Pods", https://kubernetes.io/docs/tasks/configure-pod-container/assign-cpu-resource/ |
| `kubectl auth can-i create deployments` in two namespaces | "Authorization Overview", https://kubernetes.io/docs/reference/access-authn-authz/authorization/ |
| `kubectl get pods` with a restart count and back-off | "Pod Lifecycle", https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/ |

Each sample is short and carries its own caveat where the page's names or version differ from this series. A sample shows the **shape** of an answer; the numbers in it (ages, container ids, node names) belong to the page's cluster, not to the Accounts API.

**6. Not run at all** (needs a cluster; described from the documentation and said so where it appears):

| topic | where |
|---|---|
| real events, `describe` text and `logs --previous` from the Accounts API | [section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) and every case |
| the kubelet's back-off timer (10 s doubling to 300 s), measured only through a Docker imitation | [section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff) |
| the scheduler's decisions on a real cluster and the real text of `FailedScheduling` | [section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) |
| a failing readiness probe taking a Pod out of a Service, and the endpoints list changing | [section 8](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe), [section 10](18%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label) |
| `kubectl top` (needs a metrics add-on), eviction by node pressure | [section 9](18%20kubectl%20and%20troubleshooting_3.md#9-oomkilled) |
| `kubectl auth can-i` against a real API server (RBAC is the subject of [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)) | [section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) |

**7. Real surprises worth keeping.**

- **Every broken manifest passes the strict validator.** Doc 12 found the same for two other mistakes ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)); a cluster, or a test that runs the container, is the only judge of behaviour.
- **The Accounts API has no `/health` route**; the app answers 404 there and 200 on `/docs`, so the probes of every doc in this series use `/docs`.
- **The real app at a 64 MiB limit is on the edge.** It idles at about 62 MiB and runs at 96 MiB; at 64 MiB it was killed in one capture and still alive at the same moment in the earlier capture of the same command, so a limit that close to the idle use fails unpredictably, always with a normal-looking log.
- **Docker marks a container `unhealthy` and leaves it running**; Kubernetes does something different with the same fact (it removes the Pod from the Service, and for the liveness probe restarts it).
- The engine was restarted twice while the series was written; nothing in this doc states a fact about a running container that did not come from a run printed here.

### Connecting back

The simple version said the doc has four kinds of evidence. The tables give each kind its rows: the Docker runs for what one machine can prove, the simulations for the rules a scheduler and a Service apply, the samples with their links for what a cluster prints, and the last list for what only a cluster can show. The doctor's three kinds of note are the three tables.

---

## 12. Interview questions and practice questions

### Simple version

Twelve questions an interviewer could ask about `kubectl` and about Pods that do not work, with short answers in plain words, then the eight practice questions of the practice file. Each answer points to the section where the proof is.

### Real-life example

A driving test again: first the rules, then the practice. The rules here are the order in which you look at a broken Pod and what each word on the screen means.

### Real-world use case

These are the questions a team asks someone who says "I am on call for a Kubernetes app", and the answers work as a checklist the first time a Pod misbehaves in the middle of the night.

### Technical deep dive — twelve questions, then the practice file

**Interview questions.**

1. **A Pod does not work. What do you do first?** Read what the cluster already knows, in order: `kubectl get pods` for the state, `kubectl describe pod` (the events at the bottom), then `kubectl logs` (with `--previous` for a crashed container); guess only after that. ([section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs), [section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means))
2. **What do READY, STATUS and RESTARTS mean?** READY is containers ready over containers in the Pod; STATUS is a summary word (it can be a reason such as `CrashLoopBackOff`); RESTARTS counts container restarts. ([section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means))
3. **How does `kubectl` know which cluster it talks to, and how do you avoid hitting production?** A kubeconfig holds clusters, users and contexts; the current context decides the target; `--context` and `-n` change one command; `kubectl config current-context` before anything destructive. ([section 3](18%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to))
4. **What is `ImagePullBackOff` and what are the usual causes?** The kubelet cannot pull the image: a wrong name or tag (`not found`), a private registry without a pull secret (`pull access denied` or `unauthorized`), or a network problem. `ErrImagePull` is the first failure, the back-off is the wait before the next try. ([section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff))
5. **Why does `CrashLoopBackOff` get slower, and why do you need `--previous`?** The kubelet doubles the delay between restarts (10 s, 20 s, 40 s, up to 300 s) to protect the node; the current container may have just started, so the last words are in the log of the previous one. ([section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff))
6. **A Pod is `Pending`. What are the two big causes?** The scheduler found no node with enough unreserved requests (or taints, selectors, affinity), or the Pod needs a PersistentVolumeClaim that is not bound. `describe pod` shows `FailedScheduling` with the reason. ([section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage), [doc 16](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes))
7. **Do limits or requests decide where a Pod is placed?** Requests. The scheduler adds requests up; limits and real use do not count. ([section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage), [doc 12](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled))
8. **A Pod is Running but READY is 0/1. Why, and why does Kubernetes not restart it?** The readiness probe fails; readiness only takes the Pod out of the Service endpoints. Restarting is the job of the liveness probe. The Accounts API has no `/health`: a probe on it returns 404 and fails. ([section 8](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe), [doc 12](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup))
9. **What is exit code 137 and `OOMKilled`?** 128 + 9: the kernel sent SIGKILL because the container went over its memory limit. The log stops with no error. A CPU limit throttles instead of killing. ([section 9](18%20kubectl%20and%20troubleshooting_3.md#9-oomkilled), [doc 05](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count))
10. **A Service answers nobody but the Pods are healthy. How do you find out why?** `kubectl get endpoints` shows `<none>`; compare the Service `selector` with the Pod labels (`kubectl get pods --show-labels`, or `-l`). One wrong key, such as `app` instead of `app.kubernetes.io/name`, is enough. ([section 10](18%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label), [doc 14](14%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints))
11. **What does `kubectl describe` give you that `get -o yaml` does not?** The events: what the scheduler, kubelet and controllers did and complained about, in time order, next to a readable summary. ([section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means), [section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs))
12. **How can you check a manifest before it reaches the cluster?** `kubectl apply --dry-run=client` or `--dry-run=server`, `kubectl diff`, and offline schema validation (`kubernetes-validate --strict`). The validator proves shape only: every broken file of this doc passes it. ([section 11](#11-how-the-output-in-this-doc-was-actually-captured), [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line))

**The practice file.** `practice/18 kubectl and troubleshooting.sh` has eight solved questions. Each is a few shell commands, then a `try_it_out` block with the command and the output printed when it was run for real here (or a clearly labelled sample where a cluster would be needed). It starts from the stand-ins `pybase:2` and the app image `accounts-api:1.0`; on your own machine use `python:3.13-slim` and your own build of the image. The Python tools it calls are in `kubernetes/troubleshooting/tools/`.

1. Validate a broken and a fixed manifest, see the one line that differs, and read a documented `describe` events table.
2. See the two messages Docker prints for a missing tag and for a registry that needs a login.
3. Make a container crash, read its exit code and its last words, and measure the growing wait between restarts.
4. Do the scheduler's arithmetic for a Pod that asks for too much.
5. Show that a wrong readiness path gives a 404 from a healthy app, and that Docker marks the container unhealthy.
6. Get a container killed at its memory limit and read 137 and the `OOMKilled` flag.
7. Find out why a Service has no endpoints by comparing its selector with the Pod labels.
8. Read a kubeconfig, see which context is current, and see how a flag changes the target of one command.

### Connecting back

The simple version said twelve questions and eight practice questions, each pointing at its proof. The list follows the doc in order: the method and the commands (1 to 3), the failures that stop a Pod before it serves (4 to 6), the quiet ones (7 to 10), and the habits that prevent them (11 and 12). The practice file repeats the proofs with commands you can run yourself, and the driving-test rule holds: run them, do not just read them. Doc 19 puts the whole Accounts API on Kubernetes and gives you a manifest set where every one of these failures can be reproduced by changing one line ([doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [RBAC](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)).
