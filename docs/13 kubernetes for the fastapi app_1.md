# 13 — Kubernetes for the FastAPI app, part 1 of 6: the folder after doc 13, and the manifests line by line

This is doc 13 of the devops series, the last doc of the Kubernetes group. Docs [08](08%20kubernetes%20fundamentals_1.md) and [09](09%20pods%20and%20deployments_1.md) explained what Kubernetes is and how Pods and Deployments work, [doc 10](10%20services%20and%20ingress_1.md) explained Services and Ingress, [doc 11](11%20config%20secrets%20and%20storage_1.md) explained configuration, secrets, storage and Jobs, and [doc 12](12%20kubectl%20and%20troubleshooting_1.md) explained how to look at a cluster when something is wrong. Each of those showed one piece. This doc puts **all the pieces of the Accounts API together** (the FastAPI app of the FastAPI series, packed as an image in [doc 02](02%20dockerfiles%20and%20images_1.md)) into one set of manifest files, adds what was still missing (autoscaling, access rules, the job that creates the database tables) and then packs the same set as a **Helm chart**. The pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) deploys exactly these files ([doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)), and the recap of [doc 19](19%20the%20whole%20pipeline%20recap_1.md) walks through them again.

**What is real, what is a stand-in, and what is a sample.** No Kubernetes cluster exists on the machine used to write this series, and `kubectl`, `kind` and `helm` could not be installed ([doc 08](08%20kubernetes%20fundamentals_1.md) lists what could be: the Python `kubernetes` package and `kubernetes-validate`). So this doc has four kinds of evidence, always labelled. **Real:** every manifest was checked offline against the Kubernetes 1.34 and 1.37 schemas in strict mode and loaded into the official Python client models; a real script cross-checks all names across the files and fills the app's real `Settings` class from the ConfigMap and the Secret; a **new image tag** (`1.1`, the image of doc 02 plus one `COPY` line) was built for real, and with the real database stand-in the **schema Job's command ran as the Job would run it** (same user, read-only file system, same command), including the API answering 500 before the tables and 201 after. **Teaching simulations:** the autoscaler formula and the RBAC rule, each labelled. **My own hand rendering:** Helm is not installed, so the chart was rendered by a small program I wrote (Go's `text/template`, the engine Helm uses, plus my own versions of Helm's helper functions); it is **not Helm and not Helm output**, and every place it appears says so. **Documentation samples:** what a cluster or Helm prints (`kubectl get hpa`, `helm history`), copied in spirit from the official pages, each labelled `sample from <source>, not run here` with its link.

This is part 1 of 6. It covers the folder ([section 1](#1-what-doc-13-adds-and-where-it-lives-the-folder-after-doc-13)) and the manifests ([section 2](#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)). Part 2 covers configuration and secrets ([section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)) and scaling ([section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)). Part 3 covers dev against prod ([section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)) and RBAC ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)). Part 4 covers the schema Job ([section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)) and Helm ([section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases)). Part 5 covers the chart file by file ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)). Part 6 covers how everything was captured and the questions ([section 10](13%20kubernetes%20for%20the%20fastapi%20app_6.md#10-how-the-output-in-this-doc-was-actually-captured), [section 11](13%20kubernetes%20for%20the%20fastapi%20app_6.md#11-interview-questions-and-practice-questions)).

**Common questions about this doc, and where each one is answered:**

- What does doc 13 add, and what does the devops folder look like now? → [section 1](#1-what-doc-13-adds-and-where-it-lives-the-folder-after-doc-13)
- Which objects does the Accounts API need on Kubernetes, and how do they point at each other? → [section 2](#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)
- How does doc 13's Deployment differ from the one of doc 09? → [section 2](#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)
- Why does `accounts-api:1.0` not work for the schema Job, and what is the fix? → [section 2](#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)
- How do I give the app its settings and secrets without putting passwords in Git? → [section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)
- How does the Horizontal Pod Autoscaler decide how many Pods to run? → [section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)
- What differs between `accounts-dev` and `accounts-prod`? → [section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)
- Who may deploy, who may only read, and how does `kubectl auth can-i` decide? → [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)
- How do the tables of the database get created, and what would Alembic change? → [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)
- What is Helm, and what do `install`, `upgrade` and `rollback` do? → [section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)
- Which interview questions does this doc prepare, and where are the practice questions? → [section 11](13%20kubernetes%20for%20the%20fastapi%20app_6.md#11-interview-questions-and-practice-questions)

---

## 1. What doc 13 adds, and where it lives: the folder after doc 13

### Simple version

Doc 13 adds one folder, `kubernetes/accounts-api/`, with eleven small YAML files (one idea per file, numbered so that they sort in the order you would apply them), an `image/` folder with the Dockerfile of the new image tag, a `chart/` folder with the Helm chart, and a `tools/` folder with the checking programs (the tools render the chart into a temporary `rendered/` folder when they need it and delete it again, so no generated file is part of the folder). Nothing from earlier docs changes; doc 13 **copies** a few of their files and says in each case what it changed.

### Real-life example

Moving house with a list. Each box in the van is labelled with its room (`00` namespaces, `10` database, `20` the application), the boxes are loaded in the order you will unpack them, and there is one extra box, the Helm chart, that holds the same furniture as a flat pack so you can build it in a bigger or smaller flat.

### Real-world use case

A new team member clones the repository and wants to run the Accounts API in their own namespace. They need to know which files make up the app, which of them hold secrets, and which are only examples. The folder answers that at a glance: `02-secrets.example.yaml` says "example" in its name, `tools/env_table.py` prints what the chart produces for each environment, and `tools/` holds the checks that prove the files agree with each other.

### Technical deep dive — the tree, and what is new

**1. The folder after doc 13.** `NEW` is added by doc 13; unchanged folders belong to the earlier docs.

```
devops/
  docs/                                            (the built docs, 01 to 13 so far)
  diagrams/                                        (PNG files, flat)
  practice/                                        (one practice file per doc; doc 13 adds 13 kubernetes for the fastapi app.sh)
  docker/                                          (docs 01 to 05: images, networking, Compose, hardening)
  kubernetes/
    basics/                                        (docs 08 and 09)
    networking/                                    (doc 10)
    config/                                        (doc 11)
    troubleshooting/                               (doc 12)
    accounts-api/                                  NEW (doc 13)
      00-namespaces.yaml                           accounts-dev and accounts-prod
      01-config.yaml                               ConfigMaps: app settings, database settings
      02-secrets.example.yaml                      Secrets, every value made up
      10-db-service.yaml                           headless Service accounts-db
      11-db-statefulset.yaml                       StatefulSet accounts-db (+ its disk)
      20-api-deployment.yaml                       Deployment accounts-api (doc 09's, extended)
      21-api-service.yaml                          Service accounts-api
      22-api-ingress.yaml                          Ingress accounts-api
      23-api-hpa.yaml                              HorizontalPodAutoscaler accounts-api
      30-job-init-db.yaml                          Job accounts-db-init (creates the tables)
      40-rbac.yaml                                 ServiceAccounts, Role, RoleBindings
      image/
        Dockerfile                                 the image accounts-api:1.1 (real python:3.13-slim lines, not run)
        Dockerfile.offline                         the same with the stand-in base (run)
      chart/accounts-api/                          the Helm chart
        Chart.yaml  values.yaml  values-dev.yaml  values-prod.yaml
        templates/                                 13 template files (one of them, _helpers.tpl, holds shared snippets)
      tools/                                       the checking programs of this doc
        crosscheck_all.py  client_check.py  validate_all.sh  compare_chart.py
        hpa_calc.py  rbac_sim.py  env_table.py  envfrom.py
        helm_render.py  render.go                  my own chart renderer, NOT Helm
  jenkins/  artifactory/  microservices/           (other docs)
```

**2. Why numbered names.** `kubectl apply -f DIR` reads the files of a folder in name order, so `00` (the namespaces) is applied before `01`, and so on. The numbers are a convenience; the only rule Kubernetes enforces is that a namespace must exist before anything is put into it ([section 2](#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) shows the order in a diagram).

**3. Plain files and a chart.** The eleven numbered files are **plain manifests**: what you would write by hand. None of them names a namespace (`metadata.namespace` is absent on purpose), so the same file is applied to dev with `-n accounts-dev` and to prod with `-n accounts-prod` ([doc 08 section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)). The chart in `chart/accounts-api/` produces the same objects from templates and values, and one of the checks of [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) proves that with the default values the two agree object by object.

**4. Which files hold secrets.** None holds a real secret. `02-secrets.example.yaml` holds made-up values (`testpw-not-real`, `made-up-api-key`), and `values.yaml` of the chart holds the same made-up values for the demonstration; the production values file sets `secrets.create: false` so that the real ones come from elsewhere ([section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)).

**5. What the other docs own.** The namespace file, the headless Service, the Service, the Ingress and the StatefulSet are the objects of docs 08, 10 and 11; the Deployment is the one of doc 09 ([doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)). This doc shows them once more as one set and records the **differences** with real `diff` runs, so a name cannot drift between docs without a check noticing.

### Connecting back

The simple version said eleven small files in a numbered order, plus an image folder, a chart and tools. The tree is that list: `00` to `40` are the boxes in unpacking order, `chart/` is the flat pack, `tools/` is the person who checks that every label on every box agrees. The plain files carry no namespace so that one set serves two flats, dev and prod.

---

## 2. The manifests for the Accounts API and PostgreSQL, line by line

### Simple version

The Accounts API needs **seventeen objects** in Kubernetes. Think of them in four groups: the **app** (a Deployment that runs two copies, a Service that gives them one address, an Ingress that lets the outside world in), the **settings** (a ConfigMap for ordinary values, Secrets for passwords), the **database** (a StatefulSet with its own disk and a headless Service that gives it a name) and the **helpers** (a Job that creates the tables, an autoscaler, and the access rules). Every object refers to another one **by name**, and a wrong name is a bug that no schema check can see, so a small script checks every name.

### Real-life example

A restaurant opening: the dining room (Deployment, two waiters), the front door and the host stand (Ingress and Service), the recipe book and the safe (ConfigMap and Secrets), the kitchen with its own pantry that stays when the cook changes (StatefulSet and disk), and the people who set up the tables before opening (Job). Each person is told whom to ask by name. If a waiter is told to ask "Mr. Smith" and the chef is called "Mr. Smyth", nothing says an error until a customer waits.

### Real-world use case

The pipeline of [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) runs `kubectl set image deployment/accounts-api accounts-api=<image>`. That command only works if the Deployment is called `accounts-api` **and** its container is called `accounts-api`, because `set image` names both. A set of manifests where those two names agree, where the Service finds the Pods by the labels the Pods really carry, and where the Job and the Deployment use the same image, is what lets the pipeline be three lines long.

### Technical deep dive — seventeen objects, the Deployment line by line, and what was checked

![The Accounts API on Kubernetes: who points at whom](../diagrams/doc13_object_map.png)

**How to read this diagram:** the top row is the road of a request: the blue **Ingress** (outside world) sends to the blue **Service** `accounts-api`, which picks the Pods of the purple **Deployment** by label (the arrow says `selector`); the amber **HPA** on the right changes how many Pods the Deployment has. In the middle row the green ConfigMap and Secret feed the Pods their settings, the grey ServiceAccount is the identity the Pods run as, the amber **Job** creates the tables, and the red **RBAC** box is the access rules for people and for Jenkins. The bottom row is the database: the blue headless Service gives the name `accounts-db`, the purple StatefulSet runs Pod `accounts-db-0`, and the green claim `data-accounts-db-0` is its disk. Two arrows end at the headless Service: the Job connects by that name, and `DATABASE_URL` in the Secret names it as the host.

**1. The Deployment of the Accounts API** (`kubernetes/accounts-api/20-api-deployment.yaml`). It is the file of [doc 09](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) with four additions:

```
 1  # the Deployment of doc 09 (basics/accounts-api-deployment.yaml) plus what the app needs to run for real:
 2  # a ServiceAccount, a pull secret, settings from the ConfigMap and the Secret, and an image that contains init_db.py
 3  apiVersion: apps/v1
 4  kind: Deployment
 5  metadata:
 6    name: accounts-api
 7    labels:
 8      app.kubernetes.io/name: accounts-api
 9      app.kubernetes.io/part-of: accounts
10  spec:
11    replicas: 2
12    revisionHistoryLimit: 5
13    strategy:
14      type: RollingUpdate
15      rollingUpdate:
16        maxSurge: 1
17        maxUnavailable: 0
18    selector:
19      matchLabels:
20        app.kubernetes.io/name: accounts-api
21    template:
22      metadata:
23        labels:
24          app.kubernetes.io/name: accounts-api
25          app.kubernetes.io/part-of: accounts
26          app.kubernetes.io/version: "1.1"
27      spec:
28        serviceAccountName: accounts-api
29        automountServiceAccountToken: false
30        imagePullSecrets:
31          - name: artifactory-pull
32        terminationGracePeriodSeconds: 30
33        securityContext:
34          runAsNonRoot: true
35          runAsUser: 10001
36          runAsGroup: 10001
37          seccompProfile:
38            type: RuntimeDefault
39        containers:
40          - name: accounts-api
41            image: artifactory.example.com/docker-virtual/accounts-api:1.1
42            imagePullPolicy: IfNotPresent
43            ports:
44              - name: http
45                containerPort: 8000
46            envFrom:
47              - configMapRef:
48                  name: accounts-api-config
49              - secretRef:
50                  name: accounts-api-secrets
51            resources:
52              requests:
53                cpu: 100m
54                memory: 128Mi
55              limits:
56                cpu: 500m
57                memory: 256Mi
58            startupProbe:
59              httpGet:
60                path: /docs
61                port: http
62              periodSeconds: 2
63              timeoutSeconds: 2
64              failureThreshold: 30
65            readinessProbe:
66              httpGet:
67                path: /docs
68                port: http
69              periodSeconds: 5
70              timeoutSeconds: 2
71              failureThreshold: 3
72            livenessProbe:
73              httpGet:
74                path: /docs
75                port: http
76              periodSeconds: 10
77              timeoutSeconds: 2
78              failureThreshold: 3
79            securityContext:
80              allowPrivilegeEscalation: false
81              readOnlyRootFilesystem: true
82              capabilities:
83                drop: ["ALL"]
84            volumeMounts:
85              - name: tmp
86                mountPath: /tmp
87        volumes:
88          - name: tmp
89            emptyDir:
90              sizeLimit: 16Mi
```

**What each part does:**

- Lines 1 and 2 are comments. Lines 3 to 9: a Deployment (`apps/v1`) named `accounts-api` with the two labels of the series. There is **no `namespace:` line**: `kubectl apply -n accounts-dev` decides it.
- Lines 11 to 17: two replicas and the rolling update of [doc 09](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history): never fewer than the wanted number (`maxUnavailable: 0`), one extra Pod while rolling (`maxSurge: 1`); `revisionHistoryLimit: 5` keeps five old ReplicaSets for `kubectl rollout undo` ([doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)).
- Lines 18 to 20: the **selector**, one label only (`app.kubernetes.io/name: accounts-api`). A selector cannot be changed after creation, so it holds the one label that never changes. Lines 23 to 26: the Pod template labels (the same two plus the version, `"1.1"`, in quotes so that YAML reads text and not a number, [doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)).
- Lines 28 to 31, **new**: `serviceAccountName: accounts-api` (the identity the Pod runs as, [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)), `automountServiceAccountToken: false` (the Pod does not get a token to the Kubernetes API, because the app never talks to it) and `imagePullSecrets` (the Secret `artifactory-pull` that lets the node pull from the private registry, [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)).
- Lines 32 to 38: the 30-second stop time and the Pod security settings of [doc 05](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file): not root, user and group 10001, the default seccomp filter.
- Lines 40 to 45: the container, still named `accounts-api` (the pipeline's `set image` needs it). The image is now `artifactory.example.com/docker-virtual/accounts-api:1.1` (**changed**: a registry path, doc 16's push target, and the tag `1.1`, explained in point 4). Port 8000 is named `http` so that probes and Services can use the name.
- Lines 46 to 50, **new**: `envFrom` puts every key of the ConfigMap `accounts-api-config` and of the Secret `accounts-api-secrets` into the container's environment ([section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)).
- Lines 51 to 57: requests and limits of [doc 09](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled). The CPU **request** matters twice: the scheduler uses it, and the autoscaler measures use against it ([section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)).
- Lines 58 to 78: three probes, all on `/docs` (the app has no `/health` route, [doc 12 section 8](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe)): the startup probe gives the app up to 60 seconds to start, the readiness probe decides whether the Pod gets traffic, the liveness probe restarts it if it stops answering ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).
- Lines 79 to 86: no privilege escalation, a read-only root file system, all Linux capabilities dropped ([doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)), and a small writable `/tmp`; lines 87 to 90 define that `/tmp` as an `emptyDir` (scratch space that lives as long as the Pod) limited to 16 Mi.

**2. What differs from doc 09, proven.** A real `diff` of the two files:

```
$ diff ../basics/accounts-api-deployment.yaml 20-api-deployment.yaml
0a1,2
> # the Deployment of doc 09 (basics/accounts-api-deployment.yaml) plus what the app needs to run for real:
> # a ServiceAccount, a pull secret, settings from the ConfigMap and the Secret, and an image that contains init_db.py
5d6
<   namespace: accounts-dev
25c26
<         app.kubernetes.io/version: "1.0"
---
>         app.kubernetes.io/version: "1.1"
26a28,31
>       serviceAccountName: accounts-api
>       automountServiceAccountToken: false
>       imagePullSecrets:
>         - name: artifactory-pull
36c41
<           image: accounts-api:1.0
---
>           image: artifactory.example.com/docker-virtual/accounts-api:1.1
40a46,50
>           envFrom:
>             - configMapRef:
>                 name: accounts-api-config
>             - secretRef:
>                 name: accounts-api-secrets
```

**How to read this output.** `diff OLD NEW`: lines starting with `>` exist only in the new file, `<` only in the old one, and the numbers like `26c26` say which lines changed. Four real changes: no namespace line (`5d6` and `<   namespace: accounts-dev`), the version label from `"1.0"` to `"1.1"`, the ServiceAccount and pull-secret lines (`26a28,31`), the registry image path with the new tag, and the `envFrom` block (`40a46,50`). **Everything else is doc 09's file unchanged**, including the probes, the resources and the security settings. Doc 09 asked ([doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)) that doc 13 either extend its file or say which lines changed and why; it extends the file, so the series has **one** Deployment of the Accounts API, with doc 09's CPU limit and startup probe.

**3. The database and the Service, copied from docs 10 and 11.** The StatefulSet, the headless Service, the Service and the Ingress are the files of those docs without their `namespace:` line. Real `diff` runs prove it:

```
$ diff ../config/accounts-db-statefulset.yaml 11-db-statefulset.yaml
0a1,2
> # the database of the Accounts API: same as doc 11 (config/accounts-db-statefulset.yaml) without the namespace line
> # image postgres:16 here; the practice runs used the stand-in pgbase:1
5d6
<   namespace: accounts-dev
```

```
$ diff ../networking/accounts-api-service.yaml 21-api-service.yaml; diff ../networking/accounts-api-ingress.yaml 22-api-ingress.yaml
0a1
> # the Service of doc 10 without the namespace line: the namespace comes from kubectl -n
5d5
<   namespace: accounts-dev
0a1
> # the Ingress of doc 10 without the namespace line. the class nginx is whatever controller your cluster runs
5d5
<   namespace: accounts-dev
```

**How to read this output.** Each `5d6` and `<   namespace: accounts-dev` says "the old file had a namespace line, the new one does not"; the `0a1` lines are the one comment added at the top. Nothing else differs: the StatefulSet still has `serviceName: accounts-db`, a readiness probe `pg_isready -h 127.0.0.1` (the finding of [doc 04](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem): during first start the socket answers before the network port), `PGDATA` in a sub-folder (a finding of [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)) and a 1 Gi claim `data` that becomes the claim `data-accounts-db-0`. The Ingress uses `ingressClassName: nginx`; **the class is whatever controller your cluster runs** (the community `ingress-nginx` controller was retired in 2026, so Traefik, HAProxy, a cloud controller or the Gateway API are common; [doc 10 section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls) explains). The Ingress also names the Secret `accounts-tls`, which is **not** in this folder: a certificate is made with `kubectl create secret tls` and never committed ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)).

The smallest of the copied files, the headless Service of the database (`kubernetes/accounts-api/10-db-service.yaml`), in full:

```
 1  # headless service of the database: no virtual ip, only a dns name for the StatefulSet pods
 2  # same as doc 10 (networking/accounts-db-headless-service.yaml) without the namespace line
 3  apiVersion: v1
 4  kind: Service
 5  metadata:
 6    name: accounts-db
 7    labels:
 8      app.kubernetes.io/name: accounts-db
 9      app.kubernetes.io/part-of: accounts
10  spec:
11    clusterIP: None
12    selector:
13      app.kubernetes.io/name: accounts-db
14    ports:
15      - name: postgres
16        protocol: TCP
17        port: 5432
18        targetPort: 5432
```

**What each line does:**

- Lines 1 and 2: comments saying where it comes from. Lines 3 and 4: a `Service` of the core API group. Lines 5 to 9: the name `accounts-db` (the host name inside `DATABASE_URL`) and the series' labels.
- Line 11, `clusterIP: None`: this is what makes the Service **headless**: it gets no virtual address; its name resolves straight to the address of the Pod behind it, and the StatefulSet's Pod also gets its own stable name `accounts-db-0.accounts-db` ([doc 10 section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)).
- Lines 12 and 13: the selector, the label of the StatefulSet's Pods (`app.kubernetes.io/name: accounts-db`, not the API's label). Lines 14 to 18: the port 5432, named `postgres`, sent to the container port 5432.

**4. The image: why a new tag.** The Job of [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) runs `python3 init_db.py` inside the app image, and the image of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) did not contain that script. A real check on both tags:

```
 1  # the same file for the machine that wrote this doc: no internet, so the base is the stand-in pybase:2 and the
 2  # packages come from the folder wheels/ (see doc 02). the only difference to Dockerfile is the base image and the install line
 3  # build: docker build -f Dockerfile.offline -t accounts-api:1.1 <path of shared/accounts-ctx>
 4  FROM pybase:2 AS builder
 5  WORKDIR /build
 6  COPY requirements.txt .
 7  COPY wheels /wheels
 8  RUN python3 /wheels/pip-26.3.1-py3-none-any.whl/pip install --no-index --find-links /wheels --target /install -r requirements.txt
 9
10  FROM pybase:2
11  ENV PYTHONUNBUFFERED=1 \
12      PYTHONDONTWRITEBYTECODE=1
13  WORKDIR /code
14  COPY --from=builder /install /usr/local/lib/python3.13/site-packages
15  COPY app ./app
16  # the one new line: the schema script, next to the app
17  COPY init_db.py .
18  EXPOSE 8000
19  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
20    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
21  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each part does:** lines 1 to 3 are comments (the stand-in base and the build command). Lines 4 to 8 are the **builder stage**: install the packages from the local `wheels/` folder into `/install`. Lines 10 to 15: the final stage starts from a clean base, sets two environment variables (`PYTHONUNBUFFERED` makes logs appear at once, `PYTHONDONTWRITEBYTECODE` stops Python writing `.pyc` files, which matters with a read-only file system) and copies the installed packages and the app. **Line 17 is the only new instruction** (line 16 is its comment), `COPY init_db.py .`, which puts the script next to the app in `/code` so that `from app.config import settings` works. Lines 18 to 21 are `EXPOSE`, the Docker `HEALTHCHECK` and the start command of doc 02, unchanged. The file `Dockerfile` next to it is the same with the real `python:3.13-slim` base and `pip install`; **it was not run here**.

That next file in full (`kubernetes/accounts-api/image/Dockerfile`), the one you would build on a machine with internet access:

```
 1  # the Accounts API image, tag 1.1: the Dockerfile of doc 02 plus ONE line, COPY init_db.py
 2  # the Kubernetes Job of doc 13 runs "python3 init_db.py" inside this image to create the tables
 3  # build context = the folder shared/accounts-ctx of the series (app/, init_db.py, requirements.txt)
 4  # this is the version for a machine with internet. it was NOT run here: see Dockerfile.offline
 5
 6  FROM python:3.13-slim AS builder
 7  WORKDIR /build
 8  COPY requirements.txt .
 9  RUN pip install --no-cache-dir --prefix=/install -r requirements.txt
10
11  FROM python:3.13-slim
12  ENV PYTHONUNBUFFERED=1 \
13      PYTHONDONTWRITEBYTECODE=1
14  WORKDIR /code
15  COPY --from=builder /install /usr/local
16  COPY app ./app
17  # the one new line: the schema script, next to the app, so that "from app.config import settings" works
18  COPY init_db.py .
19  EXPOSE 8000
20  HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
21    CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
22  CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**What each part does:**

- Lines 1 to 4: comments; line 3 says the build context is the `accounts-ctx` folder of the series (it holds `app/`, `init_db.py` and `requirements.txt`, the files of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)). **Line 4 is the honest label: this file was not run here.**
- Lines 6 to 9, the builder stage: start from the real `python:3.13-slim`, install the pinned packages into `/install` with `pip` (`--no-cache-dir` keeps the layer small, `--prefix` puts the files where the next stage can copy them).
- Lines 11 to 16: the final stage on a clean base, the two Python environment variables, the working folder `/code`, the packages copied from the builder and the app code. **Line 18, `COPY init_db.py .`, is the only line added to doc 02's Dockerfile**, with its comment on line 17.
- Lines 19 to 22: `EXPOSE 8000`, the Docker `HEALTHCHECK` on `/docs` and the start command, unchanged.

```
$ diff <(grep -v '^#' ../../../../shared/accounts-ctx/Dockerfile.offline) <(grep -v '^#' image/Dockerfile.offline)
12a13
> COPY init_db.py .
```

**How to read this output.** The only line that differs between the Dockerfile of doc 02 (comments removed) and the new one is `COPY init_db.py .` (line 13 after the comments are removed). The build ran for real on this machine as `d13-accounts-api:1.1` (the `d13-` prefix is only for the shared engine; on your machine call it `accounts-api:1.1`) and listing the code folder of both tags gives:

```
$ docker run --rm accounts-api:1.0 ls /code
app
$ docker run --rm d13-accounts-api:1.1 ls /code
app
init_db.py
$ docker history --no-trunc --format '{{.CreatedBy}}' d13-accounts-api:1.1 | grep -E 'COPY (app|init_db)' | sed 's/^COPY /COPY /; s/ in .*//' | head -3
COPY init_db.py . # buildkit
COPY app ./app # buildkit
$ docker images d13-accounts-api --format '{{.Repository}}:{{.Tag}}  {{.Size}}'
d13-accounts-api:1.1  215MB
$ docker images accounts-api --format '{{.Repository}}:{{.Tag}}  {{.Size}}'
accounts-api:1.0  215MB
accounts-api:test  253MB
```

**How to read this output.** The first command lists `/code` in the old image: `app` only. The second lists the new image: `app` and `init_db.py`. The `docker history` line shows the new layer made by `COPY init_db.py .`; both images are 215 MB (the script is a few kilobytes). This is why the manifests say tag `1.1`: **an image tag names one set of files; a new file means a new tag**. In real work the tag comes from the pipeline (`44-1dcebe6`, [doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#6-building-the-docker-image-and-tagging-it)) and the Job and the Deployment must carry the **same** tag, which the cross-check below verifies.

**5. Apply order.**

![kubectl apply -f DIR: the files go in name order, so the numbers are the order](../diagrams/doc13_apply_order.png)

**How to read this diagram:** seven boxes from left to right are the files in the order `kubectl apply -f DIR` reads them: `00` the namespaces (grey), `01 02` the ConfigMaps and the made-up Secrets (green), `10 11` the database (purple), `20` the API Deployment, `21 22 23` the Service, Ingress and autoscaler (blue), `30` the schema Job (amber) and `40` the access rules (red). The two boxes below say what is a rule and what is only a help. The **rule**: a namespace must exist before anything is put in it. The **help**: if a Pod starts before its Secret exists, Kubernetes does not fail the Pod for good; it waits and tries again ([doc 12 section 4](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) shows how that looks: `CreateContainerConfigError`). The Job at `30` runs after the Deployment but retries for up to 60 seconds until the database answers, and the API answers 500 on most routes until the Job has made the tables (measured in [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)).

The commands, for a cluster you own (**not run here**: there is none):

```
kubectl apply -f out/devops/kubernetes/accounts-api/00-namespaces.yaml
kubectl apply -n accounts-dev -f out/devops/kubernetes/accounts-api/
```

**What each part does:** the first line creates the two namespaces (that file is the only one that is not put "in" a namespace). The second applies every `.yaml` file of the folder into `accounts-dev`: `-n` supplies the namespace the files leave out. For production, `-n accounts-prod`, but the RBAC file needs one edit, explained in [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts). A real `kubectl apply` prints one line per object; no such output is shown here because nothing was applied to a cluster.

**6. The names, checked by a real script.** `tools/crosscheck_all.py` reads all eleven files and checks, one by one, what each name points at (the same approach as the checks of docs 10 and 11). It exits with an error if any check fails:

```
$ /usr/local/bin/python3 tools/crosscheck_all.py . ../../../../shared/accounts-ctx
19 objects in 11 files:
  00-namespaces.yaml         Namespace/accounts-dev
  00-namespaces.yaml         Namespace/accounts-prod
  01-config.yaml             ConfigMap/accounts-api-config
  01-config.yaml             ConfigMap/accounts-db-config
  02-secrets.example.yaml    Secret/accounts-api-secrets
  02-secrets.example.yaml    Secret/accounts-db-credentials
  02-secrets.example.yaml    Secret/artifactory-pull
  10-db-service.yaml         Service/accounts-db
  11-db-statefulset.yaml     StatefulSet/accounts-db
  20-api-deployment.yaml     Deployment/accounts-api
  21-api-service.yaml        Service/accounts-api
  22-api-ingress.yaml        Ingress/accounts-api
  23-api-hpa.yaml            HorizontalPodAutoscaler/accounts-api
  30-job-init-db.yaml        Job/accounts-db-init
  40-rbac.yaml               ServiceAccount/accounts-api
  40-rbac.yaml               ServiceAccount/jenkins-deployer
  40-rbac.yaml               Role/deployer
  40-rbac.yaml               RoleBinding/jenkins-deployer-is-deployer
  40-rbac.yaml               RoleBinding/developers-can-view

namespaces
  ok   no namespaced object names a namespace (kubectl -n / helm --namespace decides)

the API Deployment
  ok   selector matches the Pod template labels
  ok   container name is accounts-api (doc 16: kubectl set image deployment/accounts-api accounts-api=...)
  ok   probes use /docs on the named port http
  ok   image tag of the Job equals the image of the Deployment   [artifactory.example.com/docker-virtual/accounts-api:1.1]
  ok   envFrom names exist: ConfigMap accounts-api-config, Secret accounts-api-secrets
  ok   serviceAccountName exists   [accounts-api]
  ok   imagePullSecret exists
  ok   cpu request is set (the HPA needs it)   [100m]

Service, Ingress, HPA
  ok   Service selector selects the Pod template labels
  ok   Service targetPort 8000 = containerPort
  ok   Ingress backend is Service accounts-api, port name http exists
  ok   Ingress TLS secret accounts-tls is NOT in this folder (made with kubectl create secret tls)   [accounts-tls]
  ok   HPA targets Deployment accounts-api and minReplicas <= Deployment replicas <= maxReplicas

the database
  ok   StatefulSet serviceName is the headless Service
  ok   headless selector selects the StatefulSet Pods
  ok   headless port 5432 = container port
  ok   DATABASE_URL host:port is the headless Service   [accounts-db:5432/accounts]
  ok   DATABASE_URL user and database equal the db ConfigMap
  ok   DATABASE_URL password equals the db Secret
  ok   the claim of Pod 0 is data-accounts-db-0

the schema Job
  ok   Job reads DATABASE_URL from a key that exists   [accounts-api-secrets/DATABASE_URL]
  ok   Job command runs init_db.py, which exists in the build context
  ok   the Dockerfile has the COPY init_db.py line
  ok   Job restartPolicy is OnFailure (Always is not allowed in a Job)

RBAC
  ok   RoleBinding points at Role deployer and ServiceAccount jenkins-deployer, both in the file
  ok   the ServiceAccount subject names its namespace

the REAL Settings class of the app, filled only from the ConfigMap and the Secret
  ALGORITHM                    -> str    'HS256'
  ACCESS_TOKEN_EXPIRE_MINUTES  -> int    30
  WEBHOOK_TOLERANCE_SECONDS    -> int    300
  WEBHOOK_MAX_ATTEMPTS         -> int    5
  WEBHOOK_RETRY_BASE_SECONDS   -> float  2.0
  SECRET_KEY                   -> str    <hidden>
  VALID_API_KEY                -> str    <hidden>
  WEBHOOK_SECRET               -> str    <hidden>
  DATABASE_URL                 -> str    <hidden>
  ok   every key is a real field of Settings
  ok   the three secrets differ from the defaults of the class

29 of 29 checks ok
```

**How to read this output.** The first block lists the 17 objects in 11 files. After that every line is one check, `ok` or `FAIL`. Groups: **namespaces** (no namespaced object names one); **the API Deployment** (the selector selects the Pod labels, the container name is `accounts-api` as doc 16 needs, probes are on `/docs` through the port name `http`, the Job's image equals the Deployment's image, `envFrom` names exist, the ServiceAccount and the pull secret exist, the CPU request exists because the autoscaler needs it); **Service, Ingress, HPA** (the Service selects the Pod labels and its `targetPort 8000` is the container port, the Ingress backend is the Service and its port **name** `http` exists, the TLS Secret is deliberately absent, the autoscaler targets the Deployment and its minimum is not above the Deployment's replicas); **the database** (the StatefulSet's `serviceName` is the headless Service, the Service selects the StatefulSet's Pods, port 5432 agrees, `DATABASE_URL` points at `accounts-db:5432`, its user, database and password equal the database ConfigMap and Secret, the claim of Pod 0 is `data-accounts-db-0`); **the schema Job** (the key it reads exists, the command's script exists in the build context, the Dockerfile has the `COPY` line, the restart policy is `OnFailure`); **RBAC** (the RoleBinding's Role and ServiceAccount exist in the file, the ServiceAccount subject names its namespace). The last block is explained in [section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app). The result `29 of 29 checks ok` means the names agree **with each other**; it does not mean the application works, which only a cluster proves.

The script itself, in full (`kubernetes/accounts-api/tools/crosscheck_all.py`). It needs `pyyaml` and the packages of the app (it imports the app's real `Settings` class):

```
 1  # real check, no cluster: do the names in the 11 manifest files of doc 13 agree with each other, with doc 09, 10 and 11,
 2  # and do the ConfigMap and Secret fill the REAL Settings class of the Accounts API? (like the checks of docs 10 and 11)
 3  # usage: python3 crosscheck_all.py MANIFEST_DIR APP_DIR   (MANIFEST_DIR = this folder, APP_DIR = shared/accounts-ctx)
 4  import sys, os, glob, yaml
 5  D, APP = [os.path.abspath(a) for a in sys.argv[1:3]]
 6  objs = {}
 7  for f in sorted(glob.glob(f"{D}/*.yaml")):
 8      for d in yaml.safe_load_all(open(f)):
 9          if d: objs[(d["kind"], d["metadata"]["name"])] = (os.path.basename(f), d)
10  get = lambda k, n: objs[(k, n)][1]
11  results = []
12  def check(label, ok, detail=""):
13      results.append(ok)
14      print(f"  {'ok  ' if ok else 'FAIL'} {label}" + (f"   [{detail}]" if detail else ""))
15
16  print(f"{len(objs)} objects in {len(set(v[0] for v in objs.values()))} files:")
17  for (k, n), (f, _) in objs.items(): print(f"  {f:26} {k}/{n}")
18  dep, svc, ing = get("Deployment", "accounts-api"), get("Service", "accounts-api"), get("Ingress", "accounts-api")
19  hpa, job, sts, hl = get("HorizontalPodAutoscaler", "accounts-api"), get("Job", "accounts-db-init"), get("StatefulSet", "accounts-db"), get("Service", "accounts-db")
20  pod = dep["spec"]["template"]; c = pod["spec"]["containers"][0]; labels = pod["metadata"]["labels"]
21  print("\nnamespaces")
22  check("no namespaced object names a namespace (kubectl -n / helm --namespace decides)",
23        all("namespace" not in d["metadata"] for (k, n), (f, d) in objs.items() if k != "Namespace"))
24  print("\nthe API Deployment")
25  check("selector matches the Pod template labels", all(labels.get(k) == v for k, v in dep["spec"]["selector"]["matchLabels"].items()))
26  check("container name is accounts-api (doc 16: kubectl set image deployment/accounts-api accounts-api=...)", c["name"] == "accounts-api")
27  check("probes use /docs on the named port http", all(c[p]["httpGet"] == {"path": "/docs", "port": "http"} for p in ("startupProbe", "readinessProbe", "livenessProbe")))
28  check("image tag of the Job equals the image of the Deployment", job["spec"]["template"]["spec"]["containers"][0]["image"] == c["image"], c["image"])
29  check("envFrom names exist: ConfigMap accounts-api-config, Secret accounts-api-secrets", [list(e.values())[0]["name"] for e in c["envFrom"]] == ["accounts-api-config", "accounts-api-secrets"] and ("ConfigMap", "accounts-api-config") in objs and ("Secret", "accounts-api-secrets") in objs)
30  check("serviceAccountName exists", ("ServiceAccount", pod["spec"]["serviceAccountName"]) in objs, pod["spec"]["serviceAccountName"])
31  check("imagePullSecret exists", all(("Secret", s["name"]) in objs for s in pod["spec"]["imagePullSecrets"]))
32  check("cpu request is set (the HPA needs it)", "cpu" in c["resources"]["requests"], c["resources"]["requests"]["cpu"])
33  print("\nService, Ingress, HPA")
34  check("Service selector selects the Pod template labels", all(labels.get(k) == v for k, v in svc["spec"]["selector"].items()))
35  check("Service targetPort 8000 = containerPort", svc["spec"]["ports"][0]["targetPort"] == c["ports"][0]["containerPort"] == 8000)
36  check("Ingress backend is Service accounts-api, port name http exists", ing["spec"]["rules"][0]["http"]["paths"][0]["backend"]["service"] == {"name": "accounts-api", "port": {"name": "http"}} and svc["spec"]["ports"][0]["name"] == "http")
37  check("Ingress TLS secret accounts-tls is NOT in this folder (made with kubectl create secret tls)", ("Secret", ing["spec"]["tls"][0]["secretName"]) not in objs, ing["spec"]["tls"][0]["secretName"])
38  check("HPA targets Deployment accounts-api and minReplicas <= Deployment replicas <= maxReplicas", hpa["spec"]["scaleTargetRef"]["name"] == dep["metadata"]["name"] and hpa["spec"]["minReplicas"] <= dep["spec"]["replicas"] <= hpa["spec"]["maxReplicas"])
39  print("\nthe database")
40  tl = sts["spec"]["template"]["metadata"]["labels"]
41  check("StatefulSet serviceName is the headless Service", sts["spec"]["serviceName"] == hl["metadata"]["name"] and hl["spec"]["clusterIP"] == "None")
42  check("headless selector selects the StatefulSet Pods", all(tl.get(k) == v for k, v in hl["spec"]["selector"].items()))
43  check("headless port 5432 = container port", hl["spec"]["ports"][0]["port"] == sts["spec"]["template"]["spec"]["containers"][0]["ports"][0]["containerPort"] == 5432)
44  sec, cm = get("Secret", "accounts-api-secrets")["stringData"], get("ConfigMap", "accounts-db-config")["data"]
45  url = sec["DATABASE_URL"]
46  check("DATABASE_URL host:port is the headless Service", "@accounts-db:5432/" in url, url.split("@")[1])
47  check("DATABASE_URL user and database equal the db ConfigMap", f"//{cm['POSTGRES_USER']}:" in url and url.endswith("/" + cm["POSTGRES_DB"]))
48  check("DATABASE_URL password equals the db Secret", f":{get('Secret','accounts-db-credentials')['stringData']['POSTGRES_PASSWORD']}@" in url)
49  check("the claim of Pod 0 is data-accounts-db-0", f"{sts['spec']['volumeClaimTemplates'][0]['metadata']['name']}-{sts['metadata']['name']}-0" == "data-accounts-db-0")
50  print("\nthe schema Job")
51  jc = job["spec"]["template"]["spec"]["containers"][0]
52  ref = jc["env"][0]["valueFrom"]["secretKeyRef"]
53  check("Job reads DATABASE_URL from a key that exists", ref["key"] in sec and ref["name"] == "accounts-api-secrets", f"{ref['name']}/{ref['key']}")
54  check("Job command runs init_db.py, which exists in the build context", jc["command"][:2] == ["python3", "init_db.py"] and os.path.exists(f"{APP}/init_db.py"))
55  df = open(f"{D}/image/Dockerfile").read()
56  check("the Dockerfile has the COPY init_db.py line", "COPY init_db.py ." in df)
57  check("Job restartPolicy is OnFailure (Always is not allowed in a Job)", job["spec"]["template"]["spec"]["restartPolicy"] == "OnFailure")
58  print("\nRBAC")
59  rb = get("RoleBinding", "jenkins-deployer-is-deployer")
60  check("RoleBinding points at Role deployer and ServiceAccount jenkins-deployer, both in the file", ("Role", rb["roleRef"]["name"]) in objs and ("ServiceAccount", rb["subjects"][0]["name"]) in objs)
61  check("the ServiceAccount subject names its namespace", rb["subjects"][0].get("namespace") == "accounts-dev")
62  print("\nthe REAL Settings class of the app, filled only from the ConfigMap and the Secret")
63  env = {**get("ConfigMap", "accounts-api-config")["data"], **sec}
64  os.environ.update(env); os.chdir(APP); sys.path.insert(0, APP)
65  from app.config import Settings
66  s = Settings(_env_file=None)
67  for k in env:
68      v = getattr(s, k.lower())
69      print(f"  {k:28} -> {type(v).__name__:6} {'<hidden>' if k in sec else repr(v)}")
70  check("every key is a real field of Settings", all(k.lower() in Settings.model_fields for k in env))
71  check("the three secrets differ from the defaults of the class", s.secret_key != Settings.model_fields["secret_key"].default and s.valid_api_key != Settings.model_fields["valid_api_key"].default and s.webhook_secret != Settings.model_fields["webhook_secret"].default)
72  print(f"\n{sum(results)} of {len(results)} checks ok")
73  sys.exit(0 if all(results) else 1)
```

**What each part does:**

- Lines 1 to 3: the purpose and the usage (the folder of manifests and the folder of the app code). Line 4: the imports. Line 5: both paths become absolute.
- Lines 6 to 10: read every `*.yaml` file of the folder and store each object in a dictionary under the key `(kind, name)`, remembering which file it came from. `get(kind, name)` looks one up and fails with an error if it is missing, which is itself a check.
- Lines 11 to 14: `check(label, ok, detail)` prints `ok` or `FAIL` and records the result. Lines 16 and 17: print the list of objects and files.
- Lines 18 to 20: pick out the main objects and the Pod template of the Deployment (its container and labels) so the checks below stay short.
- Lines 21 to 32: the namespace check, then the checks of the API Deployment: the selector against the Pod labels, the container name, the probes, the Job's image, the names `envFrom` points at, the ServiceAccount, the pull secret and the CPU request.
- Lines 33 to 38: Service (selector, port), Ingress (backend name and port name, TLS Secret deliberately absent) and HPA (target and range).
- Lines 39 to 49: the database: `serviceName`, selector, port, the parts of `DATABASE_URL` (host, user, database, password) against the database's ConfigMap and Secret, and the claim name of Pod 0 built from `volumeClaimTemplates` name, StatefulSet name and the index 0.
- Lines 50 to 57: the Job (the Secret key it reads, the script it runs, the `COPY` line in the Dockerfile, the restart policy). Lines 58 to 61: the RBAC objects.
- Lines 62 to 71: build the real `Settings` class from the nine values and print each field's Python type (secrets hidden); two last checks (every key is a real field, the secrets differ from the class's defaults). Lines 72 and 73: print the total and exit with 0 only if every check passed, so a pipeline could use it.

**7. What offline validation proves, and what it cannot see.** Every file, plus the two rendered chart files of [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file), was validated with `kubernetes-validate --strict` against Kubernetes 1.34 and 1.37, and every object was loaded into the official Python client model and written back:

```
$ bash tools/validate_all.sh
k8s 1.34  00-namespaces.yaml            2 passed  0 not passed
k8s 1.34  01-config.yaml                2 passed  0 not passed
k8s 1.34  02-secrets.example.yaml       3 passed  0 not passed
k8s 1.34  10-db-service.yaml            1 passed  0 not passed
k8s 1.34  11-db-statefulset.yaml        1 passed  0 not passed
k8s 1.34  20-api-deployment.yaml        1 passed  0 not passed
k8s 1.34  21-api-service.yaml           1 passed  0 not passed
k8s 1.34  22-api-ingress.yaml           1 passed  0 not passed
k8s 1.34  23-api-hpa.yaml               1 passed  0 not passed
k8s 1.34  30-job-init-db.yaml           1 passed  0 not passed
k8s 1.34  40-rbac.yaml                  5 passed  0 not passed
k8s 1.34  rendered/accounts-dev.yaml   16 passed  0 not passed
k8s 1.34  rendered/accounts-prod.yaml  15 passed  0 not passed
k8s 1.34  TOTAL: 50 objects passed, 0 not passed
k8s 1.37  00-namespaces.yaml            2 passed  0 not passed
k8s 1.37  01-config.yaml                2 passed  0 not passed
k8s 1.37  02-secrets.example.yaml       3 passed  0 not passed
k8s 1.37  10-db-service.yaml            1 passed  0 not passed
k8s 1.37  11-db-statefulset.yaml        1 passed  0 not passed
k8s 1.37  20-api-deployment.yaml        1 passed  0 not passed
k8s 1.37  21-api-service.yaml           1 passed  0 not passed
k8s 1.37  22-api-ingress.yaml           1 passed  0 not passed
k8s 1.37  23-api-hpa.yaml               1 passed  0 not passed
k8s 1.37  30-job-init-db.yaml           1 passed  0 not passed
k8s 1.37  40-rbac.yaml                  5 passed  0 not passed
k8s 1.37  rendered/accounts-dev.yaml   16 passed  0 not passed
k8s 1.37  rendered/accounts-prod.yaml  15 passed  0 not passed
k8s 1.37  TOTAL: 50 objects passed, 0 not passed
```

**How to read this output.** One line per file and version: `00-namespaces.yaml  2 passed` means both objects of that file are valid objects of Kubernetes 1.34 (first block) and of 1.37 (second block): a real `apiVersion` and `kind`, required fields present, field names and types right. The totals are 50 objects per version and none failed. `rendered/accounts-dev.yaml` and `rendered/accounts-prod.yaml` are the chart's output for dev (16 objects) and prod (15 objects) from my own renderer ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)); the script makes them in a temporary folder and removes it when it ends. Since both versions pass, nothing here depends on a feature that changed between 1.34 and 1.37.

The script that produced it, in full (`kubernetes/accounts-api/tools/validate_all.sh`):

```
 1  #!/bin/bash
 2  # validates the plain files and the two rendered files against the real Kubernetes schemas (strict mode), for two versions
 3  # needs: pip install kubernetes-validate pyyaml
 4  cd "$(dirname "$0")/.."
 5  # render the chart for dev and prod into rendered/ (my own renderer, not Helm); the folder is removed when the script ends
 6  mkdir -p rendered; trap 'rm -rf rendered' EXIT
 7  for e in dev prod; do
 8    python3 tools/helm_render.py chart/accounts-api --namespace accounts-$e -f chart/accounts-api/values-$e.yaml --set image.tag=44-1dcebe6 > rendered/accounts-$e.yaml
 9  done
10  for v in 1.34 1.37; do
11    all=0; bad=0
12    for f in [0-9]*.yaml rendered/*.yaml; do
13      out=$(kubernetes-validate --strict -k $v "$f" 2>&1)
14      ok=$(echo "$out" | grep -c " passed for resource ")
15      no=$(echo "$out" | grep -vc " passed for resource ")
16      printf "k8s %s  %-28s %2d passed  %d not passed\n" $v "$f" $ok $no
17      all=$((all + ok)); bad=$((bad + no))
18    done
19    echo "k8s $v  TOTAL: $all objects passed, $bad not passed"
20  done
```

**What each line does:**

- Lines 1 to 3: the interpreter and what the script needs (`pip install kubernetes-validate pyyaml`). Line 4: go to the folder above `tools/`, wherever the script is started from.
- Lines 5 and 6: make a temporary `rendered/` folder and arrange (`trap ... EXIT`) that it is deleted when the script ends, even after an error. Lines 7 to 9: render the chart for `dev` and `prod` with my own renderer ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)), their values files and the image tag `44-1dcebe6`.
- Lines 10 to 20: for each of the two Kubernetes versions, validate every plain file and both rendered files with `--strict`, count the lines that say `passed for resource` and the lines that say anything else, print one row per file and a total per version.

And the check with the official Python client (`kubernetes/accounts-api/tools/client_check.py`):

```
 1  # loads every object of the plain files and of the two rendered files into the official Python client models
 2  # (V1Deployment, V1Job, ...), then serialises it back and compares: unknown or misspelled fields would be lost or raise an error.
 3  # usage: python3 client_check.py MANIFEST_DIR
 4  import sys, glob, json, yaml, os, subprocess, shutil
 5  from kubernetes import client
 6  D = sys.argv[1]
 7  # render the chart for dev and prod into D/rendered (my own renderer, not Helm); the folder is removed at the end
 8  os.makedirs(f"{D}/rendered", exist_ok=True)
 9  for e in ("dev", "prod"):
10      out = subprocess.run([sys.executable, f"{os.path.dirname(os.path.abspath(__file__))}/helm_render.py", f"{D}/chart/accounts-api", "--namespace", f"accounts-{e}",
11                            "-f", f"{D}/chart/accounts-api/values-{e}.yaml", "--set", "image.tag=44-1dcebe6"], capture_output=True, text=True, check=True).stdout
12      open(f"{D}/rendered/accounts-{e}.yaml", "w").write(out)
13  MODELS = {"Namespace": "V1Namespace", "ConfigMap": "V1ConfigMap", "Secret": "V1Secret", "Service": "V1Service", "StatefulSet": "V1StatefulSet",
14            "Deployment": "V1Deployment", "Ingress": "V1Ingress", "HorizontalPodAutoscaler": "V2HorizontalPodAutoscaler", "Job": "V1Job",
15            "ServiceAccount": "V1ServiceAccount", "Role": "V1Role", "RoleBinding": "V1RoleBinding", "PodDisruptionBudget": "V1PodDisruptionBudget"}
16  api = client.ApiClient()
17  def lost(a, b, path=""):                    # fields present in the file but missing after the round trip
18      out = []
19      if isinstance(a, dict):
20          for k, v in a.items():
21              if k not in b: out.append(f"{path}/{k}")
22              else: out += lost(v, b[k], f"{path}/{k}")
23      elif isinstance(a, list):
24          for i, (x, y) in enumerate(zip(a, b)): out += lost(x, y, f"{path}[{i}]")
25      return out
26  total = bad = 0
27  for f in sorted(glob.glob(f"{D}/[0-9]*.yaml") + glob.glob(f"{D}/rendered/*.yaml")):
28      n = 0
29      for d in yaml.safe_load_all(open(f)):
30          if not d: continue
31          n += 1; total += 1
32          obj = api.deserialize(json.dumps(d), MODELS[d["kind"]], "application/json")
33          back = api.sanitize_for_serialization(obj)
34          l = lost(d, back)
35          if l: bad += 1; print(f"  LOST in {os.path.basename(f)} {d['kind']}/{d['metadata']['name']}: {l}")
36      print(f"{os.path.relpath(f, D):32} {n:2} objects loaded into client models")
37  print(f"{total} objects, {bad} with fields lost in the round trip")
38  shutil.rmtree(f"{D}/rendered")
```

**What each part does:**

- Lines 1 to 3: purpose and usage. Lines 24 to 26: imports, and the folder given on the command line. Lines 27 to 32: render the chart for dev and prod into `rendered/` (removed again by the last line).
- Lines 33 to 36: a table from `kind` to the Python class of the official client (`V1Deployment`, `V1Job`, ...) and the client object that converts between JSON and these classes.
- Lines 37 to 45, `lost`: compares the original object with the one that went through the model and collects every path that exists in the file but not in the result (a misspelled field that the model does not know is dropped on the way, which is how it shows up).
- Lines 46 to 57: for every object of every file, load it into its model, write it back, run `lost`, print `LOST ...` if anything vanished, count the objects and print the total. Line 58: delete the temporary folder.

```
$ python tools/client_check.py . | tail -9
20-api-deployment.yaml            1 objects loaded into client models
21-api-service.yaml               1 objects loaded into client models
22-api-ingress.yaml               1 objects loaded into client models
23-api-hpa.yaml                   1 objects loaded into client models
30-job-init-db.yaml               1 objects loaded into client models
40-rbac.yaml                      5 objects loaded into client models
rendered/accounts-dev.yaml       16 objects loaded into client models
rendered/accounts-prod.yaml      15 objects loaded into client models
50 objects, 0 with fields lost in the round trip
```

**How to read this output.** Each object was read into a Python client model such as `V1Deployment` and written back to JSON; a field that the model does not know would be **lost** in that round trip and reported as `LOST`. None was: `50 objects, 0 with fields lost`.

Three real examples of what the validator **cannot** see, because they are mistakes of meaning and not of shape:

```
$ sed 's/averageUtilization/averageUtilisation/' 23-api-hpa.yaml > /tmp/d13-typo.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13-typo.yaml 2>&1 | tail -3 | cut -c1-200; kubernetes-validate -k 1.34 /tmp/d13-typo.yaml 2>&1 | tail -3 | cut -c1-200; rm /tmp/d13-typo.yaml
ERROR /tmp/d13-typo.yaml did not validate for resource horizontalpodautoscaler/accounts-api against version 1.34: spec.metrics.0.resource.target: Additional properties are not allowed ('averageUtilisa
INFO /tmp/d13-typo.yaml passed for resource horizontalpodautoscaler/accounts-api against version 1.34
```

**How to read this output.** In the HPA file `averageUtilization` was misspelled `averageUtilisation`. **With `--strict`** the validator fails the file (`Additional properties are not allowed`). **Without `--strict`** the same file **passes**, because unknown fields are ignored. The lesson is in the series' first doc about validation ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)): always use `--strict`.

```
$ sed 's/restartPolicy: OnFailure/restartPolicy: Always/' 30-job-init-db.yaml > /tmp/d13-always.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13-always.yaml 2>&1 | sed 's/ against version 1.34//'; rm /tmp/d13-always.yaml
INFO /tmp/d13-always.yaml passed for resource job/accounts-db-init
```

**How to read this output.** A Job with `restartPolicy: Always` is invalid in a real cluster (a Job must be `OnFailure` or `Never`, [doc 11 section 7](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs)), but the schema check says `passed`: that rule lives in the API server's validation code and not in the published schema.

```
$ sed '/namespace: accounts-dev/d' 40-rbac.yaml > /tmp/d13-nons.yaml; kubernetes-validate --strict -k 1.34 /tmp/d13-nons.yaml 2>&1 | sed 's/ against version 1.34//'; rm /tmp/d13-nons.yaml
INFO /tmp/d13-nons.yaml passed for resource serviceaccount/accounts-api
INFO /tmp/d13-nons.yaml passed for resource serviceaccount/jenkins-deployer
INFO /tmp/d13-nons.yaml passed for resource role/deployer
INFO /tmp/d13-nons.yaml passed for resource rolebinding/jenkins-deployer-is-deployer
INFO /tmp/d13-nons.yaml passed for resource rolebinding/developers-can-view
```

**How to read this output.** The RoleBinding subject `jenkins-deployer` was written without its `namespace:` line and the file still passes. Whether a real cluster accepts it is not proven here: the API documentation says the namespace field belongs to the subject, a search result shows a cluster rejecting a **ClusterRoleBinding** with `subjects[0].namespace: Required value`, and I found no proof either way for a RoleBinding. The file therefore always writes the namespace, which is correct in every case ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)).

Beyond these, nothing offline tells you whether the image exists in the registry, whether the Secret `accounts-tls` was created, whether the cluster has a metrics add-on for the autoscaler, or whether the Ingress class is installed. Those are cluster questions, and [doc 12 section 4](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) is the method for them.

### Connecting back

The simple version said seventeen objects in four groups that refer to each other by name. The diagram draws those references, the Deployment's line-by-line reading shows the four things doc 13 added to doc 09's file (ServiceAccount, pull secret, `envFrom`, registry image), the `diff` runs show the other files are doc 10's and doc 11's, and the cross-check script is the proof that the names agree. The restaurant holds: the staff all know each other by name, and the script is the manager who reads the list before the doors open. The validator is the building inspector: it can tell you the kitchen has a door, not whether the chef is called what the waiter thinks.
