# 11 — ConfigMaps, Secrets, volumes and StatefulSets, part 1 of 5: settings and secrets

This is doc 11 of the devops series. [Doc 09](09%20pods%20and%20deployments_1.md) built the Pods and Deployments, and [doc 10](10%20services%20and%20ingress_1.md) gave them stable addresses and names. This doc answers three questions that every real application raises: **where do the settings live** (ConfigMaps and Secrets, parts 1), **where does the data live** (volumes, claims and StatefulSets, parts 2 and 3) and **how do I run something once or on a timetable** (Jobs and CronJobs, part 3). In the Docker part of the series the same questions were answered with environment variables ([doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck), [doc 04 section 6](04%20docker%20compose_3.md#6-environment-variables-env-files-and-which-value-wins)), secrets ([doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)) and volumes ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)); this doc keeps pointing back to them, because Kubernetes keeps the ideas and changes the machinery.

**What is real and what is stand-in.** There is **no Kubernetes cluster** on the machine used to write this doc ([doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) explains what could and could not be installed). Nothing was applied to a cluster. Three kinds of evidence are used and labelled where they appear: (1) **real**: every manifest was checked offline with `kubernetes-validate --strict` against the real API schemas for Kubernetes 1.34 and 1.37; base64 against encryption is proved with real Python; and the **real Docker behaviours** that mirror each idea (an environment file against a mounted file, a tmpfs, a volume that outlives its container, a PostgreSQL database that keeps its data after the container is replaced, a container that is retried) were run on the shared Docker engine; (2) **teaching simulations**: small Python programs that apply the documented rules to made-up data, each one labelled "TEACHING SIMULATION, not a cluster, not Kubernetes output"; (3) **documentation samples**: outputs of `kubectl` commands copied in spirit from kubernetes.io, labelled "sample from ..., not run here", with the source link. Nothing is invented.

This part covers what doc 11 adds ([section 1](#1-what-doc-11-adds-and-where-it-lives-the-folder-after-doc-11)), ConfigMaps ([section 2](#2-configmaps-environment-variables-against-mounted-files)) and Secrets ([section 3](#3-secrets-encoded-is-not-encrypted)). Part 2 covers volumes, PersistentVolumes, claims and storage classes. Part 3 covers StatefulSets. Part 4 covers Jobs and CronJobs. Part 5 covers how the output was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 11 add, and what does the folder look like now? → [section 1](#1-what-doc-11-adds-and-where-it-lives-the-folder-after-doc-11)
- What is a ConfigMap, and what is the difference between putting its values in environment variables and mounting it as files? → [section 2](#2-configmaps-environment-variables-against-mounted-files)
- If I change a ConfigMap, does the running app see the change? → [section 2](#2-configmaps-environment-variables-against-mounted-files)
- What is a Secret, and is it encrypted? What is the difference between encoded and encrypted? → [section 3](#3-secrets-encoded-is-not-encrypted)
- Why must I not commit a Secret to git, and what do real teams use instead? → [section 3](#3-secrets-encoded-is-not-encrypted)
- What are `emptyDir`, `hostPath`, a PersistentVolume, a PersistentVolumeClaim and a StorageClass? → [section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) and [section 5](11%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)
- What happens to my data when a Pod is deleted? → [section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) and [section 5](11%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)
- What is a StatefulSet and why is a database not a Deployment? → [section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)
- What are a Job and a CronJob, and how do `backoffLimit` and `concurrencyPolicy` work? → [section 7](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)
- Which parts ran for real, and which are samples or simulations? → [section 9](11%20config%20secrets%20and%20storage_5.md#9-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions? → [section 10](11%20config%20secrets%20and%20storage_5.md#10-interview-questions-and-practice-questions)

---

## 1. What doc 11 adds, and where it lives: the folder after doc 11

### Simple version

Doc 11 adds **five doc files**, **six diagrams**, **one practice file** with eight solved questions, and a new folder of manifests, `kubernetes/config/`, with the settings, the secret placeholders, the database StatefulSet, the volume examples, the Jobs and the small Python tools that the doc and the practice file run. Every manifest passed offline validation; none was applied to a cluster, because there is none here.

### Real-life example

Doc 10 gave the street its addresses. Doc 11 adds three things to each house: the notice board with the day's settings (ConfigMap), the safe with the keys (Secret), and the storage unit that stays when the tenants move out (volume). It also adds the caretaker's schedule for jobs that run once or every morning (Job, CronJob).

### Real-world use case

In a real repository the config, the secrets (as placeholders, never real values) and the database manifests live next to the app's Deployment, so one `kubectl apply -f` creates the whole thing. The devops repo keeps its own copy under `kubernetes/config/`, and [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) assembles the final set for the FastAPI app.

### Technical deep dive — proven for real

**1. The folder after doc 11.** NEW marks what this doc adds; other docs add their own folders and are shown as one line each.

```
devops/
  docs/
    devops roadmap.md                          (unchanged)
    01 .. 10                                   (written by their own docs)
    11 config secrets and storage_1..5.md      NEW  this doc, five parts
  diagrams/
    doc11_config_paths.png                     NEW
    doc11_secret_layers.png                    NEW
    doc11_volume_kinds.png                     NEW
    doc11_pv_pvc_sc.png                        NEW
    doc11_statefulset.png                      NEW
    doc11_jobs_cron.png                        NEW
  practice/
    11 config secrets and storage.sh           NEW  eight solved questions
  kubernetes/
    config/                                    NEW  (this doc)
      accounts-api-configmap.yaml              NEW  ConfigMap accounts-api-config
      accounts-db-configmap.yaml               NEW  ConfigMap accounts-db-config
      accounts-secrets.example.yaml            NEW  Secrets with PLACEHOLDERS only
      configmap-usage-pod.yaml                 NEW  env, envFrom and volume, side by side
      accounts-db-statefulset.yaml             NEW  StatefulSet accounts-db (PostgreSQL)
      volumes/                                 NEW
        emptydir-two-containers.yaml  storageclass-example.yaml  pv-and-pvc.yaml
      jobs/                                    NEW
        job-toy.yaml  cronjob-recurring-bills.yaml
      tools/                                   NEW  Python and shell tools the doc and the practice file run
        secret_demo.py  atomic_symlink_swap.py  crosscheck_app.py  pvc_binding_sim.py  statefulset_sim.py
        job_sim.py  cron_next_runs.py  flaky.py  pgdata_demo.sh  tmpfs_check.py
    networking/                                (added by doc 10)
    accounts-api/                              (added by doc 13)
```

**2. The names these files agree on** (shared with the other docs through the board): namespace `accounts-dev`; ConfigMaps `accounts-api-config` and `accounts-db-config`; Secrets `accounts-api-secrets`, `accounts-db-credentials` and `accounts-tls` (the last one is the certificate Secret of [doc 10 section 8](10%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)); StatefulSet `accounts-db` with the headless Service `accounts-db` of [doc 10](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer); claim `data` which becomes the PersistentVolumeClaim `data-accounts-db-0`; CronJob `recurring-bills`.

**3. What the Secret file is, and is not.** `accounts-secrets.example.yaml` holds **placeholders** (`REPLACE-ME-...`). It exists to show the shape. No real value is in this repository, and [section 3](#3-secrets-encoded-is-not-encrypted) says why that is the rule.

**4. What was checked.** Every YAML file passes `kubernetes-validate --strict` for Kubernetes 1.34 and 1.37; the results are pasted in [section 9](11%20config%20secrets%20and%20storage_5.md#9-how-the-output-in-this-doc-was-actually-captured).

### Connecting back

The simple version said doc 11 adds docs, diagrams, a practice file and a folder of manifests that were checked but not applied. The tree shows each one, and the names list says which objects line up with the Service and Ingress of doc 10 and the Deployment of doc 09.

---

## 2. ConfigMaps: environment variables against mounted files

### Simple version

A **ConfigMap** is a small object that holds **settings as name-and-value pairs** (`ALGORITHM` is `HS256`). It lives in the cluster, **separate from the image**, so the same image runs in development and production with different settings. A Pod can take a ConfigMap in three ways: as **one environment variable** for one key, as **environment variables for every key** (`envFrom`), or as **files** in a folder (a mounted volume, one file per key). Environment variables are copied in when the container starts and never change afterwards; mounted files are refreshed by Kubernetes after a ConfigMap changes, after a short delay.

### Real-life example

A restaurant. The recipe book is the image: it never changes between branches. The **chalkboard of the day's specials** is the ConfigMap: each branch writes its own. A waiter who memorised the specials at the start of the shift (an environment variable) keeps saying yesterday's special until the next shift. A waiter who looks at the chalkboard each time (a mounted file) sees the change when it is wiped and rewritten.

### Real-world use case

The Accounts API reads `ALGORITHM`, `ACCESS_TOKEN_EXPIRE_MINUTES` and the webhook settings from environment variables ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) lists them). The non-secret ones go in `accounts-api-config`; the secret ones ([section 3](#3-secrets-encoded-is-not-encrypted)) go elsewhere. The development namespace can set a token life of 30 minutes while production sets 15, with the **same image** `accounts-api:1.0`, which is the twelve-factor rule of keeping configuration out of the build ([doc 06 section 10](06%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)).

### Technical deep dive — proven for real, with a simulation

![One ConfigMap, three ways into a Pod](../diagrams/doc11_config_paths.png)

**How to read this diagram:** the purple box on the left is the ConfigMap `accounts-api-config` with some of its keys. Three arrows lead to the three ways of using it. The two blue ways are environment variables: **`env`** (a single key, through `valueFrom.configMapKeyRef`) and **`envFrom`** (every key, through `configMapRef`). The green way is a **volume**, one file per key. On the right, each way has its update behaviour: the two environment ways are red, **frozen**, fixed when the container starts; the volume is green, **refreshed**, in about a minute. The two notes at the bottom say the same in words and add the exception: a mount made through `subPath` is never refreshed.

**1. The ConfigMap of the Accounts API** (`kubernetes/config/accounts-api-configmap.yaml`):

```
 1  apiVersion: v1
 2  kind: ConfigMap
 3  metadata:
 4    name: accounts-api-config
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8      app.kubernetes.io/part-of: accounts
 9  data:
10    ALGORITHM: "HS256"
11    ACCESS_TOKEN_EXPIRE_MINUTES: "30"
12    WEBHOOK_TOLERANCE_SECONDS: "300"
13    WEBHOOK_MAX_ATTEMPTS: "5"
14    WEBHOOK_RETRY_BASE_SECONDS: "2"
```

**What each line does:**

- Lines 1 and 2: `apiVersion: v1` and `kind: ConfigMap`: a core object ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)).
- Lines 3 to 8, `metadata`: the name that Pods will use to refer to it, the namespace, and labels.
- Line 9, `data`: the settings. Every value is a **string**: that is why the numbers are in quotes (lines 11 to 14). The documentation says `data` holds UTF-8 strings (a separate field, `binaryData`, holds base64 for binary content). A number without quotes is rejected by the schema check, shown next.
- The names are written exactly as the app expects its environment variables (`ALGORITHM` and so on), so `envFrom` can pass them through unchanged.

A deliberately wrong copy, with `ACCESS_TOKEN_EXPIRE_MINUTES: 30` written without quotes, was run through the validator (a real run), along with three other broken files that later sections use:

```
$ (accounts-db-statefulset.yaml with its selector block deleted)
$ kubernetes-validate --strict -k 1.34 ss-noselector.yaml
ERROR ss-noselector.yaml did not validate for resource statefulset/accounts-db against version 1.34: spec: 'selector' is a required property

$ (job-toy.yaml with backoffLimit spelled backofLimit)
$ kubernetes-validate --strict -k 1.34 job-typo.yaml
ERROR job-typo.yaml did not validate for resource job/toy-batch against version 1.34: spec: Additional properties are not allowed ('backofLimit' was unexpected)

$ (accounts-api-config ConfigMap with ACCESS_TOKEN_EXPIRE_MINUTES: 30 written without quotes)
$ kubernetes-validate --strict -k 1.34 cm-int.yaml
ERROR cm-int.yaml did not validate for resource configmap/accounts-api-config against version 1.34: data.ACCESS_TOKEN_EXPIRE_MINUTES: 30 is not of type 'string', 'null'

$ (job-toy.yaml with restartPolicy: Always, which the documentation says a Job may not use)
$ kubernetes-validate --strict -k 1.34 job-badrestart.yaml
INFO job-badrestart.yaml passed for resource job/toy-batch against version 1.34
```

**How to read this output:** four broken copies, each rejected or passed by `kubernetes-validate --strict -k 1.34`. (1) The StatefulSet with its `selector` block deleted: `'selector' is a required property`. (2) The Job with `backoffLimit` misspelled `backofLimit`: `Additional properties are not allowed`. (3) The ConfigMap with `30` instead of `"30"`: `data.ACCESS_TOKEN_EXPIRE_MINUTES: 30 is not of type 'string', 'null'`, which is the string rule. (4) The Job with `restartPolicy: Always` **passes** the schema check, although the documentation says a Job's Pod may only use `Never` or `OnFailure`: the schema only knows the field is a string, and the rule about which values a Job accepts is enforced by the API server when you apply it. So the validator catches shape and types, not every rule; a real cluster would still reject the fourth file.

**2. Three ways to use it, in one Pod** (`kubernetes/config/configmap-usage-pod.yaml`):

```
 1  apiVersion: v1
 2  kind: Pod
 3  metadata:
 4    name: config-demo
 5    namespace: accounts-dev
 6  spec:
 7    containers:
 8      - name: app
 9        image: python:3.13-slim
10        command: ["python", "-c", "import os,time; print(os.environ['ALGORITHM']); time.sleep(3600)"]
11        env:
12          - name: TOKEN_ALGORITHM
13            valueFrom:
14              configMapKeyRef:
15                name: accounts-api-config
16                key: ALGORITHM
17          - name: POSTGRES_PASSWORD
18            valueFrom:
19              secretKeyRef:
20                name: accounts-db-credentials
21                key: POSTGRES_PASSWORD
22        envFrom:
23          - configMapRef:
24              name: accounts-api-config
25          - secretRef:
26              name: accounts-api-secrets
27        volumeMounts:
28          - name: settings
29            mountPath: /etc/accounts
30            readOnly: true
31          - name: tls
32            mountPath: /etc/tls
33            readOnly: true
34    volumes:
35      - name: settings
36        configMap:
37          name: accounts-api-config
38      - name: tls
39        secret:
40          secretName: accounts-tls
41          defaultMode: 0400
```

**What each line does:**

- Lines 11 to 16, `env` with `configMapKeyRef`: one environment variable, `TOKEN_ALGORITHM` (a **new name**, which shows you can rename), takes the value of the key `ALGORITHM` of the ConfigMap `accounts-api-config`.
- Lines 17 to 21: the same shape with `secretKeyRef` for one key of a Secret ([section 3](#3-secrets-encoded-is-not-encrypted)): `POSTGRES_PASSWORD` from `accounts-db-credentials`.
- Lines 22 to 26, `envFrom`: **every key** of a ConfigMap (`configMapRef`) and of a Secret (`secretRef`) becomes an environment variable with the key as its name. This is the shortest way to give the Accounts API all of its settings; a key whose name is not a valid variable name is skipped.
- Lines 27 to 33, `volumeMounts`: two folders to mount in the container, both read-only: `/etc/accounts` from the volume `settings` and `/etc/tls` from the volume `tls`.
- Lines 34 to 41, `volumes`: `settings` is the ConfigMap (a folder with one file per key, so `/etc/accounts/ALGORITHM` contains `HS256`); `tls` is the Secret `accounts-tls`, with `defaultMode: 0400` (line 41), which makes the files readable only by their owner.

The documentation lists four uses of a ConfigMap: in a container's command and arguments, as environment variables, as files in a read-only volume, and by code that reads it through the Kubernetes API. The last is for programs that need to react to changes.

**3. The same difference, run for real in Docker.** Docker has the same two paths: `--env-file` (environment variables, copied in at start) and a bind-mounted folder ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)). A small Python program (`show.py`, 3 lines in a loop) prints one environment variable and the content of one file every two seconds. The container is started, and **while it runs** both the environment file and the file on the host are edited:

```
$ cat app.env conf/app.conf
GREETING=hello-v1
color=blue
$ docker run -d --name d11-cfg --env-file app.env -v $PWD/conf:/etc/app:ro d11-show:1
$ (while it runs) echo "GREETING=hello-v2" > app.env ; echo "color=green" > conf/app.conf
$ docker logs d11-cfg
[0] env GREETING='hello-v1'   file /etc/app/app.conf='color=blue'
[1] env GREETING='hello-v1'   file /etc/app/app.conf='color=green'
[2] env GREETING='hello-v1'   file /etc/app/app.conf='color=green'
```

**How to read this output:** the first two lines show the starting values: `GREETING=hello-v1` in `app.env` and `color=blue` in `conf/app.conf`. The container starts with `--env-file app.env` (the environment path) and `-v $PWD/conf:/etc/app:ro` (the mounted-files path, read-only like a ConfigMap volume). While it runs, both host files are edited to `hello-v2` and `green`. The log has three lines, one every two seconds. In line `[0]` both old values are seen. In lines `[1]` and `[2]` the **file shows `color=green`** (the mount follows the file) but the **environment variable still says `hello-v1`**: it was copied into the process when it started and nothing can change it from outside. That is exactly the difference in the diagram. To see the new environment value the container would have to be **restarted**; in Kubernetes that is a rollout of the Deployment ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)), and a common trick is to put a hash of the ConfigMap in a Pod template annotation so that a changed ConfigMap triggers one.

**4. A surprise worth knowing: a mount of one file did not update.** The previous run mounted a **folder**. Here the same idea is run with **one file** mounted directly (`-v $PWD/single.conf:/etc/app.conf:ro`), and edited in two different ways: once in place (`echo ... > file`, which writes into the same file) and once the way most editors and `sed -i` do it (write a new file and move it over the old name):

```
$ echo "color=blue" > single.conf
$ docker run -d --name d11-one -v $PWD/single.conf:/etc/app.conf:ro d11-show1:1      (ONE file mounted, not a folder)
$ ls -i single.conf      (inode number before)
933926 single.conf
$ echo "color=green" > single.conf         (rewrite the SAME file in place)
$ printf "color=red\n" > new.conf && mv new.conf single.conf      (replace the file with a NEW file, like most editors and sed -i do)
$ ls -i single.conf      (inode number after)
933929 single.conf
$ cat single.conf   (what the host now has)
color=red
$ docker logs d11-one   (what the container saw)
[0] /etc/app.conf='color=blue'
[1] /etc/app.conf='color=green'
[2] /etc/app.conf='color=green'
[3] /etc/app.conf='color=green'
```

**How to read this output:** `ls -i` prints the **inode number**, the identity of the file on disk: `933926` before and `933929` after the second edit, so the second edit made a **different file** with the same name. The container's log shows `blue` at `[0]`, `green` at `[1]` (the in-place edit, same file, was seen) and then `green` at `[2]` and `[3]` although the host now has `red`: the container's mount points at the **old file** (the old inode), which no longer has a name on the host. **Why this matters in Kubernetes:** a ConfigMap mounted as a whole folder is updated through a swap that the kubelet is built to handle (next paragraph), but a ConfigMap key mounted **through `subPath`** (one file into an existing folder) is a single-file mount of the same kind and is **not updated** after the first start. That is a documented limit and a classic trap; this run shows the mechanism behind it for plain Docker.

**5. How Kubernetes updates the folder: an atomic swap (imitation).** The kubelet does not edit the files in place, because a program could read half a file. This is a **teaching imitation built with real files and real symlinks; it is not kubelet code**. The folder holds each version in a timestamped directory, a symlink named `..data` points at the current version, and each visible file is a symlink through `..data`. To publish a new version it makes the new directory, builds a new symlink beside the old one, and **renames** it over `..data` (a rename is atomic: readers see the old or the new, never half):

```
 1  # imitates the technique the kubelet uses to update a mounted ConfigMap: a new timestamped folder, then ONE atomic symlink swap.
 2  # this is a TEACHING IMITATION built with real files and real symlinks; it is not kubelet code.
 3  import os, sys, tempfile, time
 4
 5  root = tempfile.mkdtemp(prefix="d11-cm-")
 6  def write_version(stamp, text):
 7      d = os.path.join(root, f"..{stamp}")
 8      os.makedirs(d)
 9      open(os.path.join(d, "app.conf"), "w").write(text)
10      return d
11
12  def publish(stamp):
13      # step 1: make the new symlink ..data_tmp -> ..STAMP ; step 2: rename it over ..data (rename is atomic)
14      tmp = os.path.join(root, "..data_tmp")
15      os.symlink(f"..{stamp}", tmp)
16      os.rename(tmp, os.path.join(root, "..data"))
17      link = os.path.join(root, "app.conf")
18      if not os.path.islink(link):
19          os.symlink(os.path.join("..data", "app.conf"), link)   # the visible file points through ..data
20
21  def show(title):
22      print(f"--- {title}")
23      for name in sorted(os.listdir(root)):
24          p = os.path.join(root, name)
25          print(f"  {name:22} {'-> ' + os.readlink(p) if os.path.islink(p) else '(folder)'}")
26      print("  reading app.conf :", repr(open(os.path.join(root, "app.conf")).read()))
27
28  write_version("2026_12_27_10", "color=blue\n"); publish("2026_12_27_10")
29  show("first version published")
30  held = open(os.path.join(root, "app.conf"))        # a program that keeps the file open
31  write_version("2026_12_27_11", "color=green\n"); publish("2026_12_27_11")
32  show("after the swap (new version published)")
33  print("  the program that kept the OLD file open still reads:", repr(held.read()))
```

**What each part does:**

- Lines 5 to 10, `write_version`: make a folder `..STAMP` inside a scratch directory and write the file `app.conf` in it.
- Lines 12 to 19, `publish`: lines 14 to 16 are the swap (a temporary symlink `..data_tmp` pointing at the new folder, then `os.rename` over `..data`); lines 17 to 19 create the visible `app.conf` symlink **once**, pointing through `..data/app.conf`, so it never has to change.
- Lines 21 to 26, `show`: list the directory entries and what each symlink points to, then read `app.conf`.
- Lines 28 to 33: publish a blue version, show it, open the file and **keep it open** (a program in the middle of reading), publish a green version, show again, and read from the kept handle.

```
--- first version published
  ..2026_12_27_10        (folder)
  ..data                 -> ..2026_12_27_10
  app.conf               -> ..data/app.conf
  reading app.conf : 'color=blue\n'
--- after the swap (new version published)
  ..2026_12_27_10        (folder)
  ..2026_12_27_11        (folder)
  ..data                 -> ..2026_12_27_11
  app.conf               -> ..data/app.conf
  reading app.conf : 'color=green\n'
  the program that kept the OLD file open still reads: 'color=blue\n'
```

**How to read this output:** after the first publish, the folder has `..2026_12_27_10` (the version), `..data` pointing to it, and `app.conf` pointing through `..data`; reading gives `color=blue`. After the second publish there are two version folders and `..data` now points at `..2026_12_27_11`, so reading `app.conf` gives `color=green`, **with no change to the `app.conf` link itself**. The program that had the old file open **still reads blue**: it holds the old file, which is complete and consistent, and gets the new content when it next opens the file. (The real kubelet also removes the old version folder; this imitation leaves it so that both are visible.) This is why a ConfigMap folder shows entries beginning with `..` inside a container, and why the update arrives after a delay: the documentation says the delay can be as long as the kubelet's sync period plus the time for the change to reach its cache.

**6. The other things to know.** The size limit of a ConfigMap is **1 MiB** (the documentation says to use a volume, a database or a file service for more). Values of a ConfigMap are **not secret** and are readable by anyone who can read the object. A ConfigMap can be marked `immutable` (available since Kubernetes 1.19), which protects against accidental edits and reduces load on the API server, at the price of needing a new name to change it. And the ConfigMap must exist **before** the Pod that uses it, or the Pod stays in `ContainerCreating` with an event saying the ConfigMap was not found ([doc 12](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) shows how to read that).

### Connecting back

The simple version said a ConfigMap holds settings apart from the image, used as environment variables or files, with only the files refreshed. The manifest and the Pod show the three paths; the Docker run proves the difference between a copied value and a followed file; the single-file run shows why `subPath` is a trap; and the symlink imitation shows the swap that makes a folder update safe.

---

## 3. Secrets: encoded is not encrypted

### Simple version

A **Secret** is a ConfigMap for sensitive values: passwords, tokens, API keys, TLS private keys. It is used in the same three ways (one variable, all variables, or files). The word is misleading, because **by default a Secret is not encrypted: its values are only base64-encoded**, a way of writing bytes as text that anyone can reverse without a key. What protects a Secret is **who is allowed to read it** (access rules, called RBAC), optionally **encryption of the storage** underneath (encryption at rest), and not leaking it into places like Git. For serious use, teams keep the real secrets in an **external secret manager** and let Kubernetes fetch them.

### Real-life example

A letter in a sealed envelope versus a letter written in a different alphabet. base64 is the **different alphabet**: anyone who knows the alphabet (everyone) reads it at once. Real encryption is the **sealed envelope with a lock**: no key, no reading. A Kubernetes Secret by default is a letter in another alphabet, pinned to a board that only certain people are allowed to approach.

### Real-world use case

The Accounts API needs `SECRET_KEY` (to sign login tokens), `VALID_API_KEY`, `WEBHOOK_SECRET` and the database password. A leaked `SECRET_KEY` lets an attacker forge tokens. So these go into Secrets (`accounts-api-secrets`, `accounts-db-credentials`), the YAML in the repository has **placeholders only**, and the real values are created by a person or a pipeline outside the repository: `kubectl create secret generic ...` from a protected place, or an external secret manager. [Doc 05](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) showed the Docker side of this (never in an image, never in `ENV` or `ARG`, use files or `_FILE` variables); Kubernetes has the same rule with different tools.

### Technical deep dive — proven for real

![A Secret: encoded for transport, protected by who may read it](../diagrams/doc11_secret_layers.png)

**How to read this diagram:** on the left, the value `testpw-not-real` (blue; a made-up value) is turned into `dGVzdHB3LW5vdC1yZWFs` by **base64** (amber), which changes only the spelling. The grey box, **API server + etcd**, is where the cluster stores it. Inside: the red box says it is **stored as base64**, plain unless **encryption at rest** (the green box, optional, needs a key) is turned on. To the right, two readers: the green **Pod** gets the value as an environment variable or a file; the red box, **anyone with `get secret`**, can decode it in one command. The notes at the bottom list the real protection: RBAC (who may read), encryption at rest, and an external secret manager. The first note says it plainly: base64 changes the spelling, with no key and no secrecy.

**1. The Secret file** (`kubernetes/config/accounts-secrets.example.yaml`, placeholders only):

```
 1  # an EXAMPLE with placeholders. never commit real values.
 2  # create the real objects with kubectl create secret, or from a secret manager (doc 11 section 3)
 3  apiVersion: v1
 4  kind: Secret
 5  metadata:
 6    name: accounts-api-secrets
 7    namespace: accounts-dev
 8  type: Opaque
 9  stringData:
10    SECRET_KEY: "REPLACE-ME-with-a-long-random-value"
11    VALID_API_KEY: "REPLACE-ME-api-key"
12    WEBHOOK_SECRET: "REPLACE-ME-webhook-secret"
13    DATABASE_URL: "postgresql+asyncpg://accounts:REPLACE-ME-db-password@accounts-db:5432/accounts"
14  ---
15  apiVersion: v1
16  kind: Secret
17  metadata:
18    name: accounts-db-credentials
19    namespace: accounts-dev
20  type: Opaque
21  stringData:
22    POSTGRES_PASSWORD: "REPLACE-ME-db-password"
```

**What each line does:**

- Lines 1 and 2: a comment saying this is an example with placeholders, and that real values are never committed.
- Lines 3 to 13: the Secret `accounts-api-secrets`. `type: Opaque` (line 8) is the general-purpose type: arbitrary named values.
- Lines 9 to 13: `stringData` holds the values **as plain text**; this is a convenience for writing the file: when the object is stored, the values end up in `data` as base64, and `stringData` is not returned when you read the object back. The placeholders begin with `REPLACE-ME` so that nobody mistakes them for real ones. `DATABASE_URL` shows a trap: **a password inside a URL**, so the whole URL is a secret and belongs in the Secret, not the ConfigMap.
- Lines 15 to 22: the second Secret (line 14 is the `---` separator), `accounts-db-credentials`, with `POSTGRES_PASSWORD`, used by the database StatefulSet ([section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)).

**2. The kinds of Secret.** The `type` is a promise about the keys. The documentation lists these built-in types: `Opaque` (anything), `kubernetes.io/tls` (the two keys `tls.crt` and `tls.key`, used by the Ingress of [doc 10](10%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)), `kubernetes.io/dockerconfigjson` (credentials for pulling images from a private registry, the form that Artifactory in [doc 17](17%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) and [doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) will need), `kubernetes.io/basic-auth`, `kubernetes.io/ssh-auth`, `kubernetes.io/service-account-token` and a few others.

**3. Encoded is not encrypted: real Python.** The proof needs no cluster. This program uses only made-up values; its step 3 builds a Secret with the real Kubernetes client model (the way the API would store it) and step 4 shows what real encryption looks like:

```
 1  # real python, made-up values only (none of these is a real credential).
 2  import base64, json
 3  from kubernetes import client
 4  from cryptography.fernet import Fernet
 5
 6  print("1. base64 is a reversible re-spelling, no key involved")
 7  for text in ["testpw-not-real", "admin"]:
 8      enc = base64.b64encode(text.encode()).decode()
 9      print(f"   {text!r:20} -> {enc!r:26} -> back: {base64.b64decode(enc).decode()!r}")
10  print("   the kubernetes.io docs example value, decoded with no key at all:")
11  print("   ", base64.b64decode("UyFCXCpkJHpEc2I9"), base64.b64decode("YWRtaW4="))
12
13  print("\n2. the trailing newline trap (echo adds one, echo -n does not)")
14  print("   echo  'testpw-not-real'    ->", base64.b64encode(b"testpw-not-real\n").decode())
15  print("   echo -n 'testpw-not-real'  ->", base64.b64encode(b"testpw-not-real").decode())
16
17  print("\n3. stringData against data: the API server turns stringData into base64 data")
18  string_data = {"POSTGRES_PASSWORD": "testpw-not-real"}
19  secret = client.V1Secret(api_version="v1", kind="Secret", metadata=client.V1ObjectMeta(name="accounts-db-credentials", namespace="accounts-dev"),
20                           type="Opaque", data={k: base64.b64encode(v.encode()).decode() for k, v in string_data.items()})
21  print(json.dumps(client.ApiClient().sanitize_for_serialization(secret), indent=2))
22
23  print("\n4. real encryption is different: it needs a key, and without the key the text is useless")
24  key = Fernet.generate_key()
25  token = Fernet(key).encrypt(b"testpw-not-real")
26  print("   ciphertext (first 40 chars):", token.decode()[:40] + "...")
27  try:
28      Fernet(Fernet.generate_key()).decrypt(token)
29  except Exception as e:
30      print("   decrypt with the wrong key ->", type(e).__name__)
31  print("   decrypt with the right key ->", Fernet(key).decrypt(token).decode())
```

**What each part does:**

- Lines 2 to 4: the `base64` and `json` modules, the Kubernetes client models (to build a real `V1Secret` object) and `Fernet`, a real symmetric-encryption recipe from the `cryptography` package.
- Lines 6 to 11, step 1: encode two values and decode them back with no key; line 11 decodes the two values from the Kubernetes documentation's own example (a password and a user name), to show they can be read by anyone who sees them.
- Lines 13 to 15, step 2: the same text with and without a trailing newline gives different base64.
- Lines 17 to 21, step 3: build the object that the API would hold, with `data` as base64, and print it as the JSON a client would see.
- Lines 23 to 31, step 4: make a random key, encrypt, try to decrypt with a **different** key (it fails), and decrypt with the right key.

```
1. base64 is a reversible re-spelling, no key involved
   'testpw-not-real'    -> 'dGVzdHB3LW5vdC1yZWFs'     -> back: 'testpw-not-real'
   'admin'              -> 'YWRtaW4='                 -> back: 'admin'
   the kubernetes.io docs example value, decoded with no key at all:
    b'S!B\\*d$zDsb=' b'admin'

2. the trailing newline trap (echo adds one, echo -n does not)
   echo  'testpw-not-real'    -> dGVzdHB3LW5vdC1yZWFsCg==
   echo -n 'testpw-not-real'  -> dGVzdHB3LW5vdC1yZWFs

3. stringData against data: the API server turns stringData into base64 data
{
  "apiVersion": "v1",
  "data": {
    "POSTGRES_PASSWORD": "dGVzdHB3LW5vdC1yZWFs"
  },
  "kind": "Secret",
  "metadata": {
    "name": "accounts-db-credentials",
    "namespace": "accounts-dev"
  },
  "type": "Opaque"
}

4. real encryption is different: it needs a key, and without the key the text is useless
   ciphertext (first 40 chars): gAAAAABrMP-CBMkByj8k89pqRPU0b7PadfAKm5Wl...
   decrypt with the wrong key -> InvalidToken
   decrypt with the right key -> testpw-not-real
```

**How to read this output:** step 1: `testpw-not-real` becomes `dGVzdHB3LW5vdC1yZWFs` and comes back with no key. The documentation's example value `UyFCXCpkJHpEc2I9` decodes at once to the text `S!B\*d$zDsb=` (the doubled backslash is how Python prints one backslash) and `YWRtaW4=` to `admin`. Step 2 is a trap that costs people hours: `echo 'testpw-not-real'` adds a **newline** to the text, so its base64 `dGVzdHB3LW5vdC1yZWFsCg==` is different from `echo -n` without it, and a password stored with the invisible newline does not match what the database expects. In step 3 the object has `type: Opaque` and the value only in base64 under `data`; the line "the API server turns `stringData` into base64 `data`" is the documented behaviour of that field, done by hand here because there is no API server. Step 4: the ciphertext is unreadable, the wrong key raises `InvalidToken`, and only the right key recovers the text. **That is the difference between encoding and encryption.**

**4. What the documentation says about protecting Secrets.** Secrets are stored **unencrypted in etcd by default**, and anyone with access to the API or to etcd can read or change them. The recommended steps are to enable **encryption at rest**, to use **RBAC** with least-privilege access to Secrets, to restrict a Secret to the containers that need it, and to consider an **external Secret store provider**. In outline:

| layer | what it does | what it does not do |
|---|---|---|
| **RBAC** (access rules, [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)) | decides who may `get` or `list` Secrets; a person who can create a Pod in a namespace can mount any Secret of it | does not protect the stored bytes |
| **encryption at rest** | the API server encrypts Secrets before writing them to etcd, with a key you configure (the key can sit in an external key service) | does not stop someone who may legitimately read the Secret through the API |
| **external secret manager** (HashiCorp Vault, a cloud provider's secret service) | the real value lives outside the cluster; an add-on (the External Secrets operator, the Secrets Store CSI driver) copies or mounts it into the Pod | adds a system to run, and the Pod still ends up holding the value |
| **sealed secrets** (an add-on that lets you commit an *encrypted* form) | the file in Git is encrypted with a key that only the cluster holds | the cluster key becomes the thing to protect |

None of these four was run here: they need a real cluster or an outside service, and are described from general knowledge and the documentation's list above.

**5. Why not commit a Secret to Git.** Git keeps history forever: a value committed once stays in every clone even after a later commit removes it, so the only real fix is to **replace the secret value**. base64 in a file is readable by anyone who can read the repository. So the rule of this series is that the repository holds placeholders, names and shapes, never values. The same rule was shown for images in [doc 05](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) (values in `ENV`, `ARG` or a copied file stay in the image history), and for the made-up values used in this doc (`testpw-not-real`, which is not any real password).

**6. How a Secret reaches the Pod, and the memory-backed folder.** The three paths are those of [section 2](#2-configmaps-environment-variables-against-mounted-files): `secretKeyRef` for one variable, `secretRef` in `envFrom` for all, and a `secret` volume for files. **Files are safer than variables**: an environment variable can show up in a crash report, in `docker inspect`-style output, or in a child process, while a file can be given a mode such as `0400` (the `defaultMode` of the usage Pod above). A Secret volume is meant to be a memory-backed folder rather than disk on the node; the documentation lookups here did not return that sentence, so this doc does not rely on it. The Docker equivalent of a memory-backed folder is a `--tmpfs` mount ([doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)); here is one for real, writing a made-up value into it:

```
$ docker run --rm --tmpfs /run/secrets:size=1m,mode=0700 -v $PWD/tmpfs_check.py:/t.py:ro pybase:2 python3 /t.py
overlay / overlay rw,relatime,lowerdir=/var/lib/docker/containerd/daemon/io.containerd.snapshotter.v1.overlayf
tmpfs /run/secrets tmpfs rw,nosuid,nodev,noexec,relatime,size=1024k,mode=700 0 0
file: testpw-not-real
$ docker volume ls --filter name=^d11-   (nothing was written to a disk volume)
DRIVER    VOLUME NAME
```

**How to read this output:** the program writes the file `/run/secrets/db_password` and prints the mount lines it finds. The first is the container's root file system (`overlay`, the ordinary layered disk of [doc 01](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)); the second is `tmpfs /run/secrets tmpfs rw,nosuid,nodev,noexec,relatime,size=1024k,mode=700`: a **memory-backed** mount of at most 1 MiB, readable only by its owner (`mode=700`), with no way to run programs from it (`noexec`). The file reads back `testpw-not-real`. The last two lines show that no Docker volume was created: nothing went to a disk; when the container ends, the memory is released.

**7. A real command and its documented output (sample).** What you would type to create a Secret without writing it in a file, and what the cluster prints. **Sample from the Kubernetes documentation, "Managing Secrets using kubectl", not run here** (https://kubernetes.io/docs/tasks/configmap-secret/managing-secret-using-kubectl/):

```
# sample from the Kubernetes documentation, "Managing Secrets using kubectl", not run here
# https://kubernetes.io/docs/tasks/configmap-secret/managing-secret-using-kubectl/
$ kubectl create secret generic db-user-pass \
    --from-literal=username=admin \
    --from-literal=password='S!B\*d$zDsb='
secret/db-user-pass created

$ kubectl get secrets
NAME              TYPE       DATA      AGE
db-user-pass      Opaque     2         51s

$ kubectl describe secret db-user-pass
Name:            db-user-pass
Namespace:       default
Labels:          <none>
Annotations:     <none>

Type:            Opaque

Data
====
password:    12 bytes
username:    5 bytes

$ kubectl get secret db-user-pass -o jsonpath='{.data}'
{ "password": "UyFCXCpkJHpEc2I9", "username": "YWRtaW4=" }

$ echo 'UyFCXCpkJHpEc2I9' | base64 --decode
S!B\*d$zDsb=
```

**How to read this output:** the first command creates a Secret named `db-user-pass` with two literal values (single quotes protect the special characters from the shell) and prints `secret/db-user-pass created`. `kubectl get secrets` shows `TYPE Opaque` and `DATA 2` (two keys). `kubectl describe secret` **does not print the values**, only their sizes: `password: 12 bytes`, `username: 5 bytes`; that is deliberate, so a casual `describe` does not leak. But `kubectl get secret ... -o jsonpath='{.data}'` prints the base64 values: `{ "password": "UyFCXCpkJHpEc2I9", "username": "YWRtaW4=" }`, and piping one into `base64 --decode` prints the real password `S!B\*d$zDsb=`. **That last step is the whole lesson:** anyone who is allowed to run `get secret` can read every value in two commands, which is why RBAC on Secrets matters more than the word "secret".

### Connecting back

The simple version said a Secret is a ConfigMap for sensitive values, that it is encoded, not encrypted, and that real protection comes from access rules, encryption at rest, an external manager, and keeping values out of Git. The Python program proves the first claim with the documentation's own example value; the table lists the layers and says which were not run; the `tmpfs` run shows what a memory-backed folder looks like; and the documented `kubectl` sample shows how short the road from `get secret` to the plain password is.
