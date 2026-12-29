# 16 — ConfigMaps, Secrets, volumes and StatefulSets, part 5 of 5: how it was captured, and the questions

Parts 1 to 4 ([part 1](16%20config%20secrets%20and%20storage_1.md), [part 2](16%20config%20secrets%20and%20storage_2.md), [part 3](16%20config%20secrets%20and%20storage_3.md), [part 4](16%20config%20secrets%20and%20storage_4.md)) gave the Accounts API its settings, its secrets, its storage, its database identity and its one-shot tasks. Nothing in them was applied to a cluster, because none exists on the machine used to write this doc. This last part does two jobs. [section 9](#9-how-the-output-in-this-doc-was-actually-captured) lists, one by one, what was **run for real**, what was a **teaching simulation**, what was a **labelled documentation sample** and what was **not run at all**, so that you know how far each statement can be trusted. [section 10](#10-interview-questions-and-practice-questions) turns the doc into **interview questions** with short answers that each point to the section that proves them, and lists the **eight practice questions** of the practice file.

**Common questions about this part, and where each one is answered:**

- Which parts of this doc ran for real, and which are samples or simulations? → [section 9](#9-how-the-output-in-this-doc-was-actually-captured)
- Which Kubernetes version were the manifests validated against? → [section 9](#9-how-the-output-in-this-doc-was-actually-captured)
- What surprised me while building this doc? → [section 9](#9-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions on ConfigMaps, Secrets, volumes, StatefulSets and Jobs? → [section 10](#10-interview-questions-and-practice-questions)
- Where are the practice questions, and what do they cover? → [section 10](#10-interview-questions-and-practice-questions)

---

## 9. How the output in this doc was actually captured

### Simple version

Everything in doc 16 is one of four kinds: **run for real** (a command or a program that was executed, with its output pasted), **a teaching simulation** (a small Python program applying documented rules to made-up data, labelled every time), **a documentation sample** (copied in spirit from kubernetes.io, labelled "sample from ..., not run here", with its link) and **not run at all** (anything that needs a running cluster and has no sample). You can use all four, as long as you know which one you are reading.

### Real-life example

A travel guide that separates "I walked this street", "a local told me about this street" and "I have not been there". The guide is still useful; it just never pretends.

### Real-world use case

When a tutorial and your cluster disagree, the first question is whether the author ran that command. For example, the lines of a `kubectl get pvc` listing in this doc are a sample, so a slightly different column header on your machine is not a sign that your cluster is broken; the Docker runs, on the other hand, were printed by the machine and are good evidence of how Docker behaves.

### Technical deep dive — what is what

**1. The machine and the tools.** The Docker engine (version 29.10.2) ran the Docker parts, with the stand-in base image `pybase:2` (a Python 3.13 root file system imported with `docker import`; the real equivalent is `python:3.13-slim`, [doc 02](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run)) and the stand-in database image `pgbase:1` (PostgreSQL 16.16 built from this machine's files; the real equivalent is `postgres:16`). The Python tools ran with Python 3.13, `PyYAML`, the `kubernetes` client package, `cryptography` and `croniter`. **There is no cluster, no `kubectl`, no `kind` and no `minikube`** ([doc 10 section 10](10%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) and its tooling note say why); a short attempt through pip only found the client models and the offline validator described next. The machine uses cgroup v1 (a fact of this engine, relevant only to the memory limits of [doc 12](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)).

**2. Validated against which Kubernetes version.** Every manifest of `kubernetes/config/` was checked with `kubernetes-validate --strict` against the real API schemas of **Kubernetes 1.34 and 1.37** (the same pair as docs 10 to 14): 13 resources pass for each version, 26 results in all, pasted in the file `validate.txt` and listed below. `--strict` rejects fields that do not exist; plain mode lets them through. The check proves **shape and types only**. It did not see two things that a real cluster rejects or breaks on: `restartPolicy: Always` in a Job passes ([section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)), and nothing checks that a claim finds a volume ([section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)).

```
$ kubernetes-validate --strict -k 1.34 <every file under config/>
config/accounts-api-configmap.yaml passed for resource configmap/accounts-api-config against version 1.34
config/accounts-db-configmap.yaml passed for resource configmap/accounts-db-config against version 1.34
config/accounts-db-statefulset.yaml passed for resource statefulset/accounts-db against version 1.34
config/accounts-secrets.example.yaml passed for resource secret/accounts-api-secrets against version 1.34
config/accounts-secrets.example.yaml passed for resource secret/accounts-db-credentials against version 1.34
config/configmap-usage-pod.yaml passed for resource pod/config-demo against version 1.34
config/jobs/cronjob-recurring-bills.yaml passed for resource cronjob/recurring-bills against version 1.34
config/jobs/job-toy.yaml passed for resource job/toy-batch against version 1.34
config/volumes/emptydir-two-containers.yaml passed for resource pod/shared-scratch against version 1.34
config/volumes/pv-and-pvc.yaml passed for resource persistentvolume/pv-demo-1gi against version 1.34
config/volumes/pv-and-pvc.yaml passed for resource persistentvolumeclaim/pvc-demo against version 1.34
config/volumes/pv-and-pvc.yaml passed for resource pod/pvc-user against version 1.34
config/volumes/storageclass-example.yaml passed for resource storageclass/fast-example against version 1.34

$ kubernetes-validate --strict -k 1.37 <every file under config/>
config/accounts-api-configmap.yaml passed for resource configmap/accounts-api-config against version 1.37
config/accounts-db-configmap.yaml passed for resource configmap/accounts-db-config against version 1.37
config/accounts-db-statefulset.yaml passed for resource statefulset/accounts-db against version 1.37
config/accounts-secrets.example.yaml passed for resource secret/accounts-api-secrets against version 1.37
config/accounts-secrets.example.yaml passed for resource secret/accounts-db-credentials against version 1.37
config/configmap-usage-pod.yaml passed for resource pod/config-demo against version 1.37
config/jobs/cronjob-recurring-bills.yaml passed for resource cronjob/recurring-bills against version 1.37
config/jobs/job-toy.yaml passed for resource job/toy-batch against version 1.37
config/volumes/emptydir-two-containers.yaml passed for resource pod/shared-scratch against version 1.37
config/volumes/pv-and-pvc.yaml passed for resource persistentvolume/pv-demo-1gi against version 1.37
config/volumes/pv-and-pvc.yaml passed for resource persistentvolumeclaim/pvc-demo against version 1.37
config/volumes/pv-and-pvc.yaml passed for resource pod/pvc-user against version 1.37
config/volumes/storageclass-example.yaml passed for resource storageclass/fast-example against version 1.37
```

**How to read this output:** two blocks, one per version, one line per resource. A file with several documents, such as `pv-and-pvc.yaml` or `accounts-secrets.example.yaml`, gives one line per document. `passed for resource secret/accounts-api-secrets against version 1.34` says the object has a valid `apiVersion` and `kind` and its fields have the right names and types for that version. It says nothing about whether the values make sense. Both versions give the same 13 lines, so these manifests do not depend on a feature that changed between 1.34 and 1.37. Four deliberately broken files were also run ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)).

**3. Run for real.**

| what | where | what the output proves |
|---|---|---|
| a ConfigMap-shaped env file against a bind-mounted folder, edited while the program runs | [section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) | the file followed the edit, the environment value did not |
| one bind-mounted file edited in place and then replaced | [section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) | the container keeps the old file after a replace (a `subPath` trap) |
| an imitation of the kubelet's atomic folder swap, real files and symlinks | [section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) | why `..data` entries exist and why readers never see half a file |
| base64 against Fernet encryption, a `V1Secret` built with the real client model | [section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) | base64 needs no key; encryption does |
| a `--tmpfs` mount holding a made-up password | [section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) | a memory-backed mount, no disk volume created |
| two containers sharing a Docker volume, a read-only mount, a volume outliving containers, a `--tmpfs`, a bind mount | [section 4](16%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) | the Docker shapes of `emptyDir`, `readOnly`, persistent storage, `medium: Memory`, `hostPath` |
| the real `Settings` class of the Accounts API filled from the ConfigMap and Secret files; the StatefulSet against doc 14's headless Service | [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) | key names and types agree; names, labels, ports and claim name agree |
| `pgbase:1` on a volume that holds `lost+found`, with the data directory at the mount point and in a sub-folder | [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) | why `PGDATA` points at a sub-folder; the server runs as uid 999 |
| a database container replaced with the same volume and with a different volume | [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) | identity plus disk keeps the data |
| `--restart on-failure:3` with a script that fails on purpose | [section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs) | N retries mean N + 1 attempts |
| `croniter` on the real schedule with a fixed "now" | [section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs) | what `0 6 * * *` means on a calendar |

**4. Teaching simulations** (Python, each says "TEACHING SIMULATION, not a cluster, not Kubernetes output" in its first line):

| program | what it applies | made-up inputs |
|---|---|---|
| `pvc_binding_sim.py` ([section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)) | class, size, access modes and smallest fit; `Retain`; a Pending claim | three extra volumes and a 20 Gi claim |
| `statefulset_sim.py` ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)) | ordinal names, ordered start, claims kept on scale-down and reused | the 20 seconds to Ready |
| `job_sim.py` ([section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)) | `completions`, `parallelism`, `backoffLimit`; the three `concurrencyPolicy` values | the scripted Pod outcomes |

The simulations read the **real manifests** wherever there is one, so their numbers cannot drift from the files.

**5. Labelled documentation samples** (output not produced on this machine; each carries "sample from ..., not run here" and its link):

| sample | source |
|---|---|
| `kubectl create secret`, `get secrets`, `describe secret`, `get secret -o jsonpath`, `base64 --decode` ([section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)) | "Managing Secrets using kubectl", https://kubernetes.io/docs/tasks/configmap-secret/managing-secret-using-kubectl/ |
| `kubectl get pv` and `get pvc` before and after binding ([section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)) | "Configure a Pod to Use a PersistentVolume for Storage", https://kubernetes.io/docs/tasks/configure-pod-container/configure-persistent-volume-storage/ (the page loaded fully with the fetch tool) |
| `kubectl get pods -l app=nginx`, `nslookup web-0.nginx`, `kubectl delete pod` ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)) | "StatefulSet Basics", https://kubernetes.io/docs/tutorials/stateful-application/basic-stateful-set/ (the fetch tool returned only navigation for this page, so the lines come from **search-result excerpts**) |

The three samples are short on purpose. The Job and CronJob pages also returned only navigation with the fetch tool, and the search excerpts held manifests and field descriptions but no listing I could copy with confidence, so **no `kubectl get jobs` or `get cronjob` output is shown**; the field facts used in [section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs) (the `Allow` default, `backoffLimit` default 6, `failedJobsHistoryLimit` default 1, `suspend`) come from those pages' excerpts and the CronJob API reference.

**6. Not run at all** (needs a cluster or an outside service; described from the documentation and general knowledge, and said so where it appears):

| topic | where |
|---|---|
| the kubelet refreshing a mounted ConfigMap (the delay, the `subPath` exception) | [section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) |
| a Secret volume being memory-backed in a real Pod; encryption at rest; RBAC on Secrets; external secret managers; sealed secrets | [section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) |
| `emptyDir` eviction at `sizeLimit`; `hostPath` types | [section 4](16%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) |
| real binding, dynamic provisioning by a class, `WaitForFirstConsumer`, expansion, the default class | [section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes) |
| the StatefulSet controller itself, `persistentVolumeClaimRetentionPolicy`, ordered updates; PostgreSQL replication | [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) |
| the Job and CronJob controllers (back-off delays, `startingDeadlineSeconds`, `ttlSecondsAfterFinished`) | [section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs) |
| the official `postgres:16` image (Docker Hub is not reachable here), including the way it treats `PGDATA` and file ownership | [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) |

**7. Real surprises worth keeping.**

- A mount of **one file** stops following the host the moment the file is replaced instead of edited; a real run with inode numbers ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)).
- `restartPolicy: Always` in a Job **passes** the strict schema check; the rule lives in the API server ([section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)).
- A mount point cannot be the PostgreSQL data directory when the disk holds `lost+found`; the container exits with code 1 and a clear message ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)).
- During a database's first start the temporary server answers on the **Unix socket** before the network port works, so the readiness probe uses `-h 127.0.0.1` (a finding of [doc 04](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem), reused in the manifest).
- The `statefulset_volume_survives.txt` capture begins with a line saying the first container was "already running from the test": that part was prepared by an earlier step of the same capture, and everything after it is the printed output. The practice file (question 7) repeats the experiment end to end.
- The engine was restarted twice while the series was written; nothing in this doc states a fact about a running container that did not come from a run printed here.

### Connecting back

The simple version said the doc has four kinds of evidence. The lists above give each kind its rows: the Docker runs and the real Python for the behaviours that can be proved on one machine; the three simulations for the controllers' counting rules; three short documented samples with their links, and the honest note about the pages that did not load; and the last list for everything that only a cluster can show. The travel guide's three kinds of street are the three tables.

---

## 10. Interview questions and practice questions

### Simple version

Thirteen questions an interviewer could ask about configuration, secrets, storage, databases and batch work in Kubernetes, with short answers in plain words, then the eight practice questions of the practice file. Each answer points to the section where the proof is.

### Real-life example

A driving test again: first the rules, then the practice. The rules here are what a cluster does every time a Pod needs a setting, a password, a disk or a one-time task.

### Real-world use case

These are the questions a team asks someone who says "I have deployed a database to Kubernetes" or "I have configured an app for several environments". The answers also work as a checklist when you review a pull request that touches a ConfigMap, a Secret or a StatefulSet.

### Technical deep dive — thirteen questions, then the practice file

**Interview questions.**

1. **What is a ConfigMap, and how can a Pod use it?** An object that holds non-secret settings as key-value strings (up to 1 MiB). A Pod can take one key as an environment variable (`valueFrom.configMapKeyRef`), all keys as variables (`envFrom`), or all keys as files in a volume. ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files))
2. **If I change a ConfigMap, does the running app see it?** Environment variables **no**: they are copied in when the container starts, so a rollout is needed. Files in a mounted volume **yes**, after a delay, because the kubelet swaps the folder atomically; a `subPath` mount of one key is **never** refreshed. The Docker runs show both behaviours. ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files), [doc 12](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history))
3. **Why must ConfigMap values be quoted strings?** Because `data` holds strings: a bare `30` is rejected by the schema. The app converts text to its own types, as the real settings class showed. ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files), [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment))
4. **Is a Secret encrypted?** Not by default: its values are base64, which anyone can reverse without a key. Protection comes from RBAC (who may `get` it), optional encryption at rest of etcd, and keeping real values out of Git. ([section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), [doc 05](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do))
5. **What do real teams do for secrets?** Keep the value in an external manager (Vault or a cloud service) and sync or mount it into the Pod, or commit only an encrypted form (sealed secrets); the repository holds placeholders. ([section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), [doc 04](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins))
6. **What is the difference between `emptyDir`, `hostPath` and a PersistentVolumeClaim?** `emptyDir` is scratch space deleted with the Pod; `hostPath` is a folder of one node (data stays but tied to that node, and a risk); a claim is storage that outlives Pods. ([section 4](16%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives), [doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data))
7. **Explain PV, PVC and StorageClass.** A PV is a piece of storage in the cluster, a PVC is an application's request for size, modes and class, and the cluster binds them; a StorageClass names a provisioner that creates the PV on demand (dynamic provisioning). ([section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes))
8. **What are access modes and reclaim policies?** `ReadWriteOnce` (one node), `ReadOnlyMany`, `ReadWriteMany`, `ReadWriteOncePod`; and `Retain` (keep the disk) against `Delete` (delete the disk with the claim). ([section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes))
9. **My PVC is Pending. What do you check?** Whether any volume of that class is big enough with the right modes, whether the class has a provisioner and a default, whether `WaitForFirstConsumer` is waiting for a Pod, then `kubectl describe pvc` and its events. ([section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes), [doc 18](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage))
10. **Why is a database a StatefulSet and not a Deployment?** A StatefulSet gives each Pod a stable name, a stable DNS name through a headless Service and its own claim from `volumeClaimTemplates`, and starts and stops Pods in order; a Deployment's Pods are interchangeable and have no per-Pod disk. A StatefulSet does **not** replicate data. ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment), [doc 14](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal))
11. **What happens to the disks when you scale a StatefulSet down or delete it?** By default the claims are kept, so scaling back up reuses the old data; a retention policy field can change that. ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment))
12. **What is the difference between a Job and a CronJob, and what do `backoffLimit` and `concurrencyPolicy` do?** A Job runs Pods until the wanted number succeed; a CronJob creates Jobs on a schedule. `backoffLimit` is the number of retries before the Job is Failed (N + 1 attempts); `concurrencyPolicy` is `Allow`, `Forbid` or `Replace` for an overlap. A Job's `restartPolicy` must be `OnFailure` or `Never`. ([section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs))
13. **How do you create the database tables of the Accounts API in Kubernetes?** A Job that runs `init_db.py` once inside the app image, with retries until the database is reachable; the details are in [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version). ([section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs))

**The practice file.** `practice/16 config secrets and storage.sh` has eight solved questions. Each is a few shell commands, then a `try_it_out` block with the command and the output that was printed when it was run for real here (or a clearly labelled sample where a cluster would be needed). It starts from the stand-ins `pybase:2` and `pgbase:1`; on your own machine use `python:3.13-slim` and `postgres:16`. The Python tools it calls are in `kubernetes/config/tools/`.

1. Change an environment file and a mounted file while a program runs, and see which one follows.
2. Mount one file instead of a folder, edit it in place and then replace it, and see the update stop (with inode numbers).
3. Show that base64 is not encryption, and what real encryption looks like (with a documented sample of reading a secret back).
4. Keep a secret in memory only with a `tmpfs` mount, and see that no disk volume was made.
5. Share a folder between two containers, make it read-only for one, and see it outlive them.
6. Validate the storage manifests, break one, bind a claim to a volume on paper, and read a documented listing.
7. Replace a database container and keep the data, then give it a different disk; check the files agree with the real settings class; run the StatefulSet naming simulation.
8. Count retries like a Job with `--restart on-failure:N`, read the cron schedule of the real CronJob, and see that `restartPolicy: Always` passes the schema check.

### Connecting back

The simple version said thirteen questions and eight practice questions, each pointing at its proof. The list follows the doc in order: settings (1 to 3), secrets (4 and 5), volumes and claims (6 to 9), the database (10 and 11), and one-shot work (12 and 13). The practice file repeats the proofs with commands you can run yourself, and the driving-test rule holds: run them, do not just read them. Doc 19 puts these objects into the Accounts API's complete manifests ([doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [config](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)).
