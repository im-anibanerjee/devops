# 13 — Kubernetes for the FastAPI app, part 6 of 6: how it was captured, and the questions

Parts 1 to 5 ([part 1](13%20kubernetes%20for%20the%20fastapi%20app_1.md), [part 2](13%20kubernetes%20for%20the%20fastapi%20app_2.md), [part 3](13%20kubernetes%20for%20the%20fastapi%20app_3.md), [part 4](13%20kubernetes%20for%20the%20fastapi%20app_4.md), [part 5](13%20kubernetes%20for%20the%20fastapi%20app_5.md)) gave the manifests, the scaling, the roles, the schema Job and the Helm chart. None of it was applied to a cluster, because none exists on the machine used to write this doc, and Helm could not be installed. This part says, in one place, **which outputs are real, which come from a documentation page, and which come from a small program that imitates a rule**, then gives the interview questions and the practice file.

**Common questions about this part, and where each one is answered:**

- Which parts of this doc ran for real, and which are simulations or samples? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- Which Kubernetes versions were the manifests validated against? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- Was Helm run? Was `kubectl` run? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- What surprised me while building this doc? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions on this doc's topics? → [section 11](#11-interview-questions-and-practice-questions)
- Where are the practice questions, and what do they cover? → [section 11](#11-interview-questions-and-practice-questions)

---

## 10. How the output in this doc was actually captured

### Simple version

Everything in doc 13 is one of four kinds: **run for real** (a command or a program that was executed here, with its output pasted), **a teaching simulation** (a small Python program applying a documented rule to the real files of the folder, labelled every time), **a documentation sample** (output copied in shape from an official page, with the link and the words "not run here"), and **not run at all** (said in the text where it appears). The tables below list each kind with its place in the doc, so that you can tell, for any output you see, how much to trust it.

### Real-life example

A lab notebook that keeps three columns apart: "I measured this", "the textbook says this" and "I have not examined this". The notebook is still useful when two of the columns are thin, because it never mixes them up.

### Real-world use case

When a tutorial and your cluster disagree, the first question is whether the author ran the command. In this doc every `kubectl` and `helm` command is a sample, so a different column on your cluster is not a sign that something is broken. And when the Job of [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) behaves differently on your cluster from the Docker imitation, the label tells you which of the two was only an imitation.

### Technical deep dive — what is what

**1. The machine and the tools.** The Docker engine (version 29.10.2) ran the container parts with two images that already existed on the machine and two stand-in bases: the Accounts API image `accounts-api:1.0` of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line), the new image `d13-accounts-api:1.1` built for this doc, `pybase:2` (a Python 3.13 root file system imported with `docker import`, the stand-in for `python:3.13-slim`) and `pgbase:1` (the stand-in for `postgres:16`). Docker Hub could not be reached from the machine, so the stand-ins were made locally; the commands are the same with the real images. Containers used the names `d13-*`, the network `d13-net`, the volumes `d13-vol*` and the host port 21300 on `127.0.0.1` (the range reserved for this doc), and every one of them was removed after the capture. The Python parts used `kubernetes-validate` 1.37.0 (the schemas of Kubernetes 1.34 and 1.37), the Python client `kubernetes` 37.0.3, PyYAML, and Go 1.27 for the Helm renderer. The tools in the folder need `pyyaml`; `client_check.py` also needs the `kubernetes` client and `crosscheck_all.py` needs the packages of the app (it imports the real `Settings` class).

**2. Validated against which Kubernetes versions.** All 13 files of the folder were checked with `kubernetes-validate --strict` against Kubernetes **1.34** and **1.37**. The chart was rendered for dev and for prod with the hand-made renderer and the two results were checked as well. The numbers (13 files, 16 rendered objects for dev, 15 for prod, 50 objects in all per version) are in the output of `validate_all.sh` of [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line):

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

**How to read this output:** each line is one file or one rendered environment on one version, with the count of objects that passed and the count that did not. The last line adds them up: 50 objects passed, 0 did not. This proves only the **shape**: field names, types, required fields. It does not prove that the names agree with each other (that is the next check) or that anything behaves well. The three small edits in [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) show the limit: a misspelled field is caught, a wrong value with the right shape (`restartPolicy: Always` on a Job) is not.

**3. Run for real.**

| what | where | what the output proves |
|---|---|---|
| `kubernetes-validate --strict` on all 13 files, on 1.34 and 1.37, and on the two rendered environments | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) | every object has the shape the API schema asks for |
| `python3 tools/client_check.py`: the Python client's own model classes load every object | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) | 50 objects, 0 fields lost on the way in, which is a second check of the field names |
| `python3 tools/crosscheck_all.py`: 29 checks on names, labels, ports, probes and the Secret keys, then the **real `Settings` class of the app** filled from the ConfigMap and the Secret | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) | the names agree; `30` arrives as `int`, `2` as `float`, secrets are hidden; the three secrets differ from the defaults of the class |
| `docker build` of `image/Dockerfile.offline` with the new `COPY init_db.py .` line, then `ls /code` in the old and the new image | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) | `accounts-api:1.0` holds `app` only; `d13-accounts-api:1.1` holds `app` and `init_db.py` |
| the schema Job imitated with `docker run` and the flags of `30-job-init-db.yaml` (non-root, read-only root, no capabilities, 192 MiB), started **before** the database | [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) | four attempts fail with `gaierror` (name unknown), one with `ConnectionRefusedError`, the sixth succeeds; exit code 0 |
| the API container with the flags of the Deployment, called before and after the Job | [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) | `/docs` answers 200 either way, `/register` answers 500 (`relation "users" does not exist`) before the Job and 201 then 400 after it |
| three small edits of the real files, validated (a misspelled HPA field, `restartPolicy: Always` on the Job, the namespace lines removed from the RBAC file) | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) | which mistakes the validator sees and which it does not |

The counts of attempts in the Job run (four then one then the success) depend on how fast PostgreSQL starts on that machine; the **order** is the lesson (name unknown, then refused, then ready), and the practice file prints it again with the counts normalised.

**4. Teaching simulations** (each prints "teaching simulation" or states that it only reimplements a documented rule; none of them is Kubernetes output):

| program | what it applies | where |
|---|---|---|
| `hpa_calc.py` | the HPA formula, the 10 percent band, the min and max, the policy of two Pods per minute and the 300 s scale-down window, with the numbers read from `23-api-hpa.yaml` | [section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) |
| `rbac_sim.py` | the rule "a request is allowed if some binding in that namespace gives a role with that verb on that resource"; reads `40-rbac.yaml` | [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) |
| `envfrom.py` | what `envFrom` does: every key of a ConfigMap or Secret becomes an environment variable, text only, Secret values decoded from base64 | [section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) |
| `env_table.py` | the differences between dev and prod, read from the chart rendered twice with the two values files | [section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod) |
| `helm_render.py` and `render.go` | the part of Helm's template language used by the chart (Go `text/template` plus the helper functions of the chart); **NOT Helm output**, said in the first line of every render | [section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) |
| `compare_chart.py` | renders the chart for dev and compares each object with the plain file of the same kind and name | [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) |

The simulations read the **real files of the folder**, so their numbers cannot drift from the manifests. Their limit is the same for all: they follow the rule of the documentation, not the code of the real component. The HPA controller, for example, also ignores Pods that are not ready yet and treats missing metrics specially ([section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) says so under the table).

**5. Labelled documentation samples** (output not produced on this machine; each carries "sample from ..., not run here" or "layout from ...", with its link):

| sample | source | where |
|---|---|---|
| the output of the HPA walkthrough: `kubectl get hpa`, the load generator and the replica count over time | "HorizontalPodAutoscaler Walkthrough", https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale-walkthrough/ | [section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) |
| `kubectl describe job pi`: Parallelism, Completions, Duration, Pods Statuses | "Jobs", https://kubernetes.io/docs/concepts/workloads/controllers/job/ | [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) |
| `helm install`: NAME, LAST DEPLOYED, NAMESPACE, STATUS, REVISION | "Using Helm", https://helm.sh/docs/intro/using_helm/ | [section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases) |
| the columns of `helm history` (REVISION, UPDATED, STATUS, CHART, APP VERSION, DESCRIPTION), with **made-up values** for the Accounts API | "helm history", https://helm.sh/docs/helm/helm_history/ | [section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases) |
| `kubectl auth can-i create deployments` in two namespaces | "Authorization Overview", https://kubernetes.io/docs/reference/access-authn-authz/authorization/ (shown in [doc 12](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)) | [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) |

Facts that came from a documentation page but are not output: the HPA formula, the 10 percent tolerance, the 15 s sync period and the 300 s scale-down window ("Horizontal Pod Autoscaling", https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/ and https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/); "do not set `replicas` by hand when an HPA manages the Deployment" (https://kubernetes.io/docs/tasks/run-application/scale-deployment/); the way Helm keeps a release as Secrets in the release namespace and the hook rules (https://helm.sh/docs/topics/advanced/, https://helm.sh/docs/topics/charts_hooks/); and the remark that the built-in `view` role does not include Secrets (https://helm.sh/docs/v3/topics/rbac/ and the RBAC reference, https://kubernetes.io/docs/reference/access-authn-authz/rbac/). Several of these pages returned only their navigation to the fetch tool; for those, the fact was read from search-result excerpts of the same page, and [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) says so where it matters. The `view` role is shown there in **simplified** form, not as the page's full list.

**6. Not run at all** (needs a cluster or Helm; described from the documentation and said so where it appears):

| topic | where |
|---|---|
| every `kubectl get`, `describe`, `apply`, `rollout`, `auth can-i` and `logs` on the Accounts API | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) |
| `helm install`, `helm upgrade --install`, `helm rollback`, `helm lint`, `helm package`: Helm is **not installed**, and one attempt to fetch it through the Go module proxy failed because the host could not be resolved; nothing else was tried | [section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) |
| the Ingress controller, TLS and the class `nginx` (a controller is needed, as in [doc 10](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) |
| the HPA reading real CPU numbers from a metrics add-on | [section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) |
| a Job and a Deployment starting in the same cluster at the same moment, with a real scheduler and real image pulls | [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) |
| the real `Dockerfile` (it starts from `python:3.13-slim`, which could not be pulled); only `Dockerfile.offline` was built | [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) |

**7. Real surprises worth keeping.**

- **A green readiness probe does not mean the app works.** Without the tables `/docs` answers 200 (the probe path of every doc in this series), and `/register` answers 500. A cluster would show a `Ready` Pod serving errors: that is the reason the schema work is a Job that must finish **before** the rollout, and the reason a smoke test ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md)) calls `/register` and not only `/docs`.
- **The Job started first got through, because it waits.** `init_db.py --wait 60` turned a race (Job before database) into a short delay of six attempts. Without `--wait` the first attempt would have failed and the Job would have used one of its retries.
- **The first check "29 of 29 ok" printed a traceback.** While re-checking this doc the captured output of `crosscheck_all.py` turned out to be a Python error (`ModuleNotFoundError: pydantic_settings`), because the capture script put the wrong Python first in the path. The claim in the text had been written without looking at the output. It was fixed and re-run, and the output in [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) is the second run; the lesson is the one of [doc 12](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs): read the output you paste.
- **Rendered files are not kept.** The first version of the folder held a `rendered/` directory of 939 lines of generated YAML; it is gone, and the tools render into a temporary folder when they are run, so that the folder holds only what a person writes.
- **A typo in `averageUtilization` is caught; a wrong `restartPolicy` is not.** The schema is a spell checker, not a reviewer.
- The engine was restarted during the series; nothing in this doc states a fact about a running container that did not come from a run printed here.

### Connecting back

The simple version said there are four kinds of evidence. The tables give each kind its rows: the Docker runs and the validators for what one machine can prove, the simulations for the rules the HPA, RBAC and `envFrom` apply, the samples with their links for what a cluster or Helm prints, and the "not run" list for the rest. The surprises are the reason for the care: two of them (the traceback hidden under "29 of 29" and the green probe over a broken app) are exactly the kind of mistake the label is there to prevent. Doc 14 and later build the pipeline on these files ([doc 14 section 3](14%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels), [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).

---

## 11. Interview questions and practice questions

### Simple version

Twelve questions an interviewer could ask about running a FastAPI app on Kubernetes (the manifests, the scaling, the roles, the schema Job and Helm), with short answers in plain words, then the eight practice questions of the practice file. Each answer points to the section where the proof is.

### Real-life example

A driving test again: first the rules, then the practice. The rules here are the order of the objects (rooms before contents), the names that must agree, and what each tool is for.

### Real-world use case

These are the questions a team asks someone who says "I deploy our app to Kubernetes with Jenkins and Helm". The answers also work as a checklist when you review a pull request that touches the manifests.

### Technical deep dive — twelve questions, then the practice file

**Interview questions.**

1. **Which objects does a small web app with a database need, and in which order do you apply them?** Namespace first, then the ConfigMap and Secrets, then the database (Service, StatefulSet), then the schema Job, then the Deployment, Service, Ingress and HPA. A Namespace must exist before anything inside it; a Pod that names a Secret that does not exist waits. ([section 1](13%20kubernetes%20for%20the%20fastapi%20app_1.md#1-what-doc-13-adds-and-where-it-lives-the-folder-after-doc-13), [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod))
2. **Why is the database a StatefulSet and not a Deployment?** Each replica needs a stable name and its own disk: the StatefulSet gives `accounts-db-0` and a claim `data-accounts-db-0` that survives the Pod, behind a headless Service. A Deployment's Pods are interchangeable and share one template. ([section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment))
3. **How does the app get its configuration, and where do the passwords go?** Plain settings in a ConfigMap, passwords and keys in a Secret, both read with `envFrom`. A Secret is base64, not encryption: protect it with RBAC, with encryption at rest, or an external secret store; never commit the real one. The example file holds made-up values. ([section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app), [doc 11](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted))
4. **What changes between dev and prod?** The namespace, and the values: replicas, sizes, the image tag, the host name. The files stay the same, the namespace is chosen with `-n` (or `helm --namespace`), which is why no file names a namespace. ([section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod), [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file))
5. **How does the Horizontal Pod Autoscaler decide the number of replicas?** `desired = ceil(current x current value / target value)`, using CPU use divided by the CPU **request**, inside a 10 percent band around the target, clamped between min and max, sped up by the policy and slowed down by the 300 s window on the way down. It needs a CPU request on the container and a metrics source. ([section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler))
6. **Why does the Deployment have no `replicas` line in the chart for prod?** When an HPA owns the count, a fixed `replicas` in the file would reset it on every apply and fight the autoscaler. The chart leaves the line out when the HPA is on, which is the one difference `compare_chart.py` reports. ([section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler), [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file))
7. **What are Role, RoleBinding and ServiceAccount, and what is the difference from the cluster versions?** A Role lists verbs on resources in one namespace; a RoleBinding gives it to a user, group or service account; a ServiceAccount is an identity for a program. ClusterRole and ClusterRoleBinding are the cluster-wide versions; a RoleBinding can also point at a ClusterRole, to use it in one namespace (the `view` example). ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts))
8. **How would you give Jenkins the minimum rights to deploy?** A dedicated ServiceAccount with a Role that allows only what the deploy needs (patch the Deployment, read Pods, create Jobs) in the target namespace, bound by a RoleBinding; no Secrets, no other namespace. Helm needs more, because it also stores its release as Secrets. ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts), [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes))
9. **Why create the database tables with a Job and not in the app's start-up code?** The app can run many replicas at once, and a rolling update starts new ones while old ones run: schema work from every Pod would race. A Job runs once, retries, has a clear success or failure, and the pipeline can wait for it before the rollout. For real schema changes over time you add a migration tool such as Alembic and run it the same way. ([section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version))
10. **What happens if the Job starts before the database is ready?** With `init_db.py --wait 60` it retries until the name resolves and the port answers, then creates the tables; without waiting, the container exits with an error and the Job's `backoffLimit` decides how many fresh Pods try again. `restartPolicy` of a Job Pod must be `OnFailure` or `Never`. ([section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version))
11. **What does Helm add to plain YAML, and what does a `release` and a `revision` mean?** Templates and values (one chart, many environments), and a record of each install or upgrade: the release is the named installation, each change adds a revision, `helm rollback` goes back to an older one. The chart of this doc is the plain files with holes plus `values-dev.yaml` and `values-prod.yaml`. ([section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file))
12. **How do you roll out a new image and go back if it is bad?** Pipeline: `helm upgrade --install accounts-api ... --set image.tag=<tag>`; with plain files `kubectl set image deployment/accounts-api accounts-api=<image>:<tag>` then `kubectl rollout status`; back with `helm rollback` or `kubectl rollout undo`. The names the pipeline needs (Deployment and container `accounts-api`) are fixed in [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line). ([section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [doc 09](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history), [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes))

Why `checksum/config` in the Pod template: a ConfigMap read through `envFrom` is read once, at start, so editing it alone changes nothing in the running Pods. The hash in the annotation changes with the ConfigMap, the Pod template changes, and the Deployment rolls. It is the question behind several of the answers above, and the practice file proves it with a render. ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file))

**The practice file.** `practice/13 kubernetes for the fastapi app.sh` has eight solved questions. Each is a few shell commands, then a `try_it_out` block with the command and the output printed when it was run for real here (or a clearly labelled sample where a cluster or Helm would be needed, with the link):

1. Check every manifest against the real Kubernetes schema, then break one on purpose and see which mistakes the validator finds.
2. Check the names of the eleven plain files against each other and against the real settings class of the app.
3. Turn the ConfigMap and the Secret into environment variables the way `envFrom` does.
4. Do the autoscaler arithmetic and let the small program check it, including the 10 percent band and the limits.
5. Ask who may do what with the roles of the doc, and see that a namespace is a boundary.
6. Create the database tables with a Job-like container before the app starts, and see what the app does without them (needs Docker).
7. Render the chart with other values and see the image tag change in two places and the checksum follow the ConfigMap.
8. Prove that the chart equals the plain files, and see the one difference on purpose.

### Connecting back

The simple version said twelve questions and eight practice questions, each pointing at its proof. The list follows the doc in order: the objects and the config (1 to 4), the scaling and the roles (5 to 8), the schema and the release (9 to 12). The extra answer about `checksum/config` closes the loop between the ConfigMap of [section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) and the chart of [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file). When one of these answers goes beyond what a section proved, the section says whether it was run, simulated or read from a page, and [section 10](#10-how-the-output-in-this-doc-was-actually-captured) lists them all.
