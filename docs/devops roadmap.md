# DevOps roadmap: Docker, microservices, Kubernetes, Jenkins and Artifactory (what the docs will cover, before any of them is written)

This is a plan, not a lesson. It lists every doc the `devops` folder would contain, what each one covers, what each one would prove for real and what it could not, and the decisions that are yours to make before anything else is written. Nothing in it has been built yet, and nothing in it claims an output.

**Common questions about this doc, and where each one is answered:**

- Where does the folder live, and what is inside it? → [section 1](#1-the-folder-and-how-it-is-organised)
- Which docs are planned, in what order, and how big is each? → [section 2](#2-the-docs-at-a-glance)
- What exactly does each Docker doc cover? → [section 3](#3-docker-docs-01-05)
- What do the microservices docs cover, and how do they connect to the FastAPI series? → [section 4](#4-microservices-docs-06-07)
- What does each Kubernetes doc cover? → [section 5](#5-kubernetes-docs-08-13)
- What do the Jenkins docs cover, and how do webhooks come back in? → [section 6](#6-jenkins-docs-14-16)
- What do the Artifactory docs cover? → [section 7](#7-artifactory-docs-17-18)
- What is the last doc for? → [section 8](#8-the-closing-doc-19)
- What can be run for real in the session, and what cannot? → [section 9](#9-what-can-be-run-for-real-and-what-cannot)
- What decisions do I have to make before the docs are written? → [section 10](#10-decisions-for-you)

---

## 1. The folder and how it is organised

### Simple version

One folder, `devops`, next to `python`, `sql`, `fast_api` and `react`. It is one GitHub repository, with the docs for all five tools inside it. The numbering is continuous (`01` to `19`), so the order of reading is the order of the numbers.

### Real-life example

A single binder with five coloured dividers (Docker, microservices, Kubernetes, Jenkins, Artifactory), where the pages are numbered straight through. You can open it at any divider, and the page numbers still tell you what comes before.

### Real-world use case

The five tools are used together: Jenkins builds a Docker image, Artifactory stores it, Kubernetes runs it. One repository keeps the links between the docs (for example, "the image built in doc 02 is the one deployed in doc 13") easy to follow and to click.

### Technical deep dive

The folder follows the same layout as `fast_api`, apart from the project, which waits for your decision in [section 10](#10-decisions-for-you):

```
D:\interview prep\devops\
    docs\          the numbered docs, split into _1, _2, ... when long
    diagrams\      PNG files only, flat, descriptive names
    practice\      one practice file per doc, like fast_api\practice
```

- The file names follow the series rule: `NN topic words.md`, lowercase, numbering starts at `01` (this plan file, `devops roadmap.md`, has no number, like `cli tool spec.md` in the Python repo).
- Every doc starts with "Common questions about this doc, and where each one is answered", every code piece is numbered with "What each part does", every diagram has a "How to read this diagram" note, and every "section N" reference is a link.
- Everything in the folder is tracked in git. The commit is made without attribution lines, and you push yourself, using the prompt that is handed over each time.

### Connecting back

- **The binder with five dividers** is the one folder with docs `01` to `19`. **Reading it in order** is following the numbers.

---

## 2. The docs at a glance

### Simple version

Nineteen docs, in six groups. Each one is split into parts (`_1`, `_2`, ...) when it gets long, the same as the FastAPI docs. The sizes below are a guess from the topics, and will change when a doc is actually written.

### Technical deep dive

| Doc | Topic | Group | Likely parts |
| --- | --- | --- | --- |
| 01 | Docker fundamentals: what a container is, images, layers, registries | Docker | 3 |
| 02 | Dockerfiles and images: every instruction, the build cache, multi-stage builds, image size | Docker | 4 |
| 03 | Docker networking and volumes | Docker | 3 |
| 04 | Docker Compose: the FastAPI app with PostgreSQL, health checks, environment and secrets | Docker | 4 |
| 05 | Docker security and production use | Docker | 3 |
| 06 | Microservices fundamentals: boundaries, communication, data, failure | Microservices | 4 |
| 07 | Microservices in practice: the wallet split into services behind a gateway | Microservices | 5 |
| 08 | Kubernetes fundamentals and architecture | Kubernetes | 4 |
| 09 | Pods, ReplicaSets and Deployments: rollouts, rollbacks, probes, resources | Kubernetes | 4 |
| 10 | Services, DNS, Ingress and network policy | Kubernetes | 4 |
| 11 | ConfigMaps, Secrets, volumes and StatefulSets | Kubernetes | 3 |
| 12 | `kubectl` and troubleshooting: reading what a cluster tells you | Kubernetes | 3 |
| 13 | Kubernetes for the FastAPI app: manifests, scaling, namespaces, RBAC, Helm | Kubernetes | 5 |
| 14 | CI/CD fundamentals and Jenkins architecture | Jenkins | 3 |
| 15 | The Jenkinsfile: declarative pipelines in depth | Jenkins | 4 |
| 16 | A Jenkins pipeline for the FastAPI app: test, build, push, deploy, triggered by a webhook | Jenkins | 4 |
| 17 | Artifact repositories and JFrog Artifactory: what, why, and the repository types | Artifactory | 3 |
| 18 | Artifactory with Docker, pip and Jenkins | Artifactory | 3 |
| 19 | The whole pipeline recapped, plus the interview questions that cut across all five tools | Closing | 4 |

About 70 files at the sizes above, roughly twice the 33 files the FastAPI docs folder holds today. The docs are written in groups, one group at a time, and you can stop after any group.

### Connecting back

- **The nineteen docs in six groups** are the table. **The likely parts** are a first guess, not a promise.

---

## 3. Docker docs (01-05)

### Simple version

Docker puts an app and everything it needs (Python, the libraries, the settings) into one sealed package called an image, and runs copies of it, called containers, that behave the same on any machine. These five docs go from "what is a container" to "how would I run this safely in production".

### Real-life example

A lunchbox. Whatever is packed in it at home is exactly what you eat at the office, whatever the office kitchen looks like. The image is the packed lunchbox, the container is the lunchbox opened and eaten from, and a registry is the shelf where packed lunchboxes are stored for others to pick up.

### Real-world use case

"It works on my machine" stops being an excuse: the same image runs on a laptop, in the test pipeline and on the production server. It is also how the FastAPI app from docs 01 to 13 of the other repo gets deployed anywhere.

### Technical deep dive

**Doc 01, Docker fundamentals.**

- What a container is, and is not: a normal process on the host, isolated with kernel features (namespaces for what it can see, cgroups for how much it can use), and not a small virtual machine. A comparison with virtual machines, with a diagram.
- The parts: the `docker` client, the daemon, `containerd` and `runc`, and what happens between typing `docker run` and a process starting.
- Images and layers: an image as a stack of read-only layers, the writable layer on top, why layers are shared between images.
- Registries and tags: Docker Hub, `name:tag`, and why `latest` is not a version.
- The everyday commands, each explained from zero: `run`, `ps`, `logs`, `exec`, `stop`, `rm`, `images`, `pull`.

**Doc 02, Dockerfiles and images.**

- Every instruction: `FROM`, `WORKDIR`, `COPY`, `RUN`, `ENV`, `ARG`, `EXPOSE`, `CMD`, `ENTRYPOINT` (and `CMD` against `ENTRYPOINT`, the classic interview question), `USER`, `HEALTHCHECK`.
- The build cache: how layer order decides whether a rebuild takes two seconds or two minutes, and why `requirements.txt` is copied before the code.
- `.dockerignore`.
- Multi-stage builds: a build stage that has the compilers, and a final stage that has only what the app needs, with the size difference measured.
- Image size and base images (`slim`, `alpine` and the catches of `alpine` with Python).
- The Dockerfile for the FastAPI app, line by line, in the style of the FastAPI docs.

**Doc 03, networking and volumes.**

- Port publishing (`-p 8000:8000`) and what "published" means; the bridge, host and none networks; containers finding each other by name on a user-defined network.
- Volumes against bind mounts against `tmpfs`: where the data lives, who owns it, and what happens to it when the container is removed.
- A real data-loss demonstration (a container without a volume) and the fix.

**Doc 04, Docker Compose.**

- A `compose.yaml` for the FastAPI app and PostgreSQL: services, networks, volumes, environment, `depends_on` with a health condition (and why plain `depends_on` does not wait for the database to be ready).
- Environment files and secrets; profiles; overriding settings for development against production.
- The app talking to the database by service name, and the first-start problem (the app starts before the database accepts connections).
- Running the existing test suite inside a container.

**Doc 05, security and production.**

- Running as a non-root user; read-only file systems; dropping capabilities; resource limits (`--memory`, `--cpus`).
- Secrets: what not to do (secrets in `ENV`, in the image history) and what to do.
- Image scanning (what a vulnerability scanner reports, and how to read it); pinning base image versions and digests.
- Logging to standard output; health checks; restart policies; what a container orchestrator expects from your container.

**Interview angle for the group.** `CMD` against `ENTRYPOINT`; why layer order matters; image against container; a volume against a bind mount; how two containers talk; why not to run as root. Your resume lists Docker, so these are the questions it invites.

### Connecting back

- **The lunchbox** is the image, and **the shelf** is the registry. **"Works the same everywhere"** is why the Dockerfile in doc 02 is the thing the later groups build on.

---

## 4. Microservices docs (06-07)

### Simple version

A microservices system is one big app cut into several small apps, each doing one job and each with its own data, talking to each other over the network. Doc 06 explains the idea and its costs, and doc 07 actually cuts an app up.

### Real-life example

A restaurant kitchen that, instead of one cook making everything, has a grill station, a salad station and a dessert station, each with its own fridge. Dinner is fast when the stations work together, but if the grill station stops answering, the waiter needs a plan.

### Real-world use case

Large teams can build and deploy their own service without waiting for everyone else, and a busy part (payments) can be scaled alone. The price is the network: calls can fail, be slow or arrive twice, which is the point at which the webhook ideas of the FastAPI series (doc 12: signatures, retries, idempotency) come back.

### Technical deep dive

**Doc 06, fundamentals.**

- Monolith against microservices: what each is good at, and when a monolith is the right answer (a common interview trap).
- Drawing boundaries: one service, one job, one database; why sharing a database breaks the idea.
- Communication: synchronous (HTTP/REST, gRPC) against asynchronous (queues, events, webhooks); a message broker in plain terms.
- The API gateway: one front door; authentication at the edge; routing.
- Data across services: no joins across databases, eventual consistency, and the saga pattern for "transfer money across two services".
- Resilience: timeouts, retries with backoff, the circuit breaker, idempotency keys (a revisit of doc 12 of the FastAPI series), and bulkheads.
- Finding services: service discovery, and how Docker and Kubernetes provide it.
- Observability: logs, metrics, traces, and a correlation id that travels with a request.
- Twelve-factor app rules, and the honest list of what gets harder.

**Doc 07, in practice.**

- The Shared Wallet from the FastAPI project, or the Accounts API, cut into two or three services (for example accounts, transfers, notifications) behind one gateway, with a real network call between them.
- A real failure: one service is stopped, and what the caller sees with and without a timeout, a retry and a circuit breaker.
- A correlation id passed through every call and shown in every log line (the same idea as `RequestTimingMiddleware` in doc 08 of the FastAPI series).
- A transfer that spans two services, and how a saga undoes a half-finished one.

**Interview angle.** Monolith against microservices trade-offs; how services find and call each other; how to handle a failed call; what a saga is; what the gateway is for.

### Connecting back

- **The kitchen with stations** is the split into services, and **the waiter's plan** is the timeout, retry and circuit breaker. **The correlation id** is the order slip that follows the dish from station to station.

---

## 5. Kubernetes docs (08-13)

### Simple version

Docker runs one container. Kubernetes runs hundreds across many machines, keeps them alive, replaces the ones that die, rolls out new versions without downtime and puts a stable address in front of them. You tell it what you want ("three copies of this image"), and it keeps making that true.

### Real-life example

A restaurant manager. You do not tell the manager how to staff each table; you say "always have three waiters on the floor". If one goes home sick, the manager calls in another, and you never gave that instruction.

### Real-world use case

The same cluster runs the FastAPI service, the database and the worker; a new version is rolled out a few copies at a time; traffic is moved only to copies that report themselves healthy; the number of copies grows when load grows.

### Technical deep dive

**Doc 08, fundamentals and architecture.**

- The declarative model and the reconciliation loop: desired state against actual state; the single idea behind everything else.
- The control plane (API server, `etcd`, scheduler, controller manager) and the nodes (`kubelet`, `kube-proxy`, the container runtime), with a diagram of what happens between `kubectl apply` and a running Pod.
- The objects and the YAML every object shares (`apiVersion`, `kind`, `metadata`, `spec`, `status`); labels and selectors; namespaces.
- A local cluster for learning (`kind` or `minikube`), and what each does.

**Doc 09, Pods, ReplicaSets and Deployments.**

- A Pod: one or more containers sharing a network and storage; why you rarely create Pods directly.
- ReplicaSets and Deployments: scaling; rolling updates (`maxSurge`, `maxUnavailable`), rollbacks, rollout history.
- Probes: liveness, readiness and startup, and what each one does to traffic and to restarts (the most asked Kubernetes question after "what is a Pod").
- Resource requests and limits: what the scheduler uses, what the kernel enforces, and `OOMKilled`.

**Doc 10, Services, Ingress and networking.**

- Why Pod addresses are not stable; Services (`ClusterIP`, `NodePort`, `LoadBalancer`) and how a Service finds its Pods through labels.
- Cluster DNS: `service.namespace.svc.cluster.local`.
- Ingress and an ingress controller: one entry point, host and path routing, TLS.
- Network policies: which Pods may talk to which.

**Doc 11, configuration, secrets and storage.**

- ConfigMaps and Secrets: environment variables against mounted files; why a Secret is encoded, not encrypted, by default.
- Volumes, PersistentVolumes, PersistentVolumeClaims and storage classes; StatefulSets, and why a database is not a Deployment.
- Jobs and CronJobs (the recurring-bills idea from the Shared Wallet project).

**Doc 12, `kubectl` and troubleshooting.**

- The commands that matter (`get`, `describe`, `logs`, `exec`, `port-forward`, `apply`, `rollout`, `top`), with what each answer means.
- The failures, one by one, each reproduced and fixed: `ImagePullBackOff`, `CrashLoopBackOff`, `Pending` (no room, or no storage), a failing readiness probe, `OOMKilled`, a Service with no endpoints because of a wrong label.
- A step-by-step method: events, then describe, then logs.

**Doc 13, Kubernetes for the FastAPI app.**

- Manifests for the app and its database, with the image from doc 02, the config from doc 11, the probes from doc 09 and the Service and Ingress from doc 10.
- Horizontal Pod Autoscaler; resource settings; namespaces for dev and prod; RBAC basics (roles, service accounts).
- Helm in plain terms: charts, values, releases, and what it adds over plain YAML.
- Running the Alembic migration as a Job before the new version starts.

**Interview angle.** Pod against Deployment against Service; probes; rolling update and rollback; what happens when a node dies; ConfigMap against Secret; how a request reaches a Pod. Your own notes say Kubernetes is real experience from an earlier project, so this group is also where you can attach the doc's vocabulary to the things you actually did.

### Connecting back

- **The manager who keeps three waiters on the floor** is the Deployment and its reconciliation loop. **"Call in another when one goes home"** is the controller replacing a failed Pod.

---

## 6. Jenkins docs (14-16)

### Simple version

Jenkins is a robot that watches your code. Whenever the code changes, it runs a list of steps (get the code, run the tests, build the image, deploy it) and tells you if any step fails. The list of steps is written in a file called a Jenkinsfile, which lives with the code.

### Real-life example

A factory quality line. Each time a new batch arrives, it passes through the same checks in the same order, and a batch that fails a check is stopped and reported before it reaches a customer.

### Real-world use case

Every push to the repository runs the tests automatically, a merge to the main branch builds and pushes an image, and a deploy to the test environment happens without anyone typing a command. The trigger is usually a webhook from the code host, which is exactly the receiving side of doc 12 of the FastAPI series, seen from the other end.

### Technical deep dive

**Doc 14, CI/CD fundamentals and Jenkins architecture.**

- Continuous integration, continuous delivery and continuous deployment: what each means and where the human is.
- Jenkins architecture: the controller and the agents (nodes, labels, executors), jobs against pipelines, plugins, credentials, the workspace.
- How a build is triggered: manual, polling, a webhook, a schedule; and why a webhook beats polling (the same argument as in doc 12 of the FastAPI series).
- Installing Jenkins for learning (in a container), and the first-run set-up.

**Doc 15, the Jenkinsfile in depth.**

- Declarative against scripted pipelines.
- `pipeline`, `agent` (any, label, docker), `stages`, `steps`, `post` (`always`, `success`, `failure`), `environment`, `parameters`, `options` (timeouts, retries), `when`, `parallel`, `input`.
- Credentials in a pipeline (`withCredentials`) and how Jenkins hides them in logs.
- Reading a console log; common failures.
- Shared libraries, in outline, and multibranch pipelines.

**Doc 16, a pipeline for the FastAPI app.**

- Stages: check out, install, lint, run the tests against a PostgreSQL service, build the Docker image, push it to Artifactory (doc 18), deploy to Kubernetes (doc 13).
- A webhook from GitHub to Jenkins, and what the request looks like; the signature check from doc 12, applied to a real CI trigger.
- Failure handling, notifications, and rollback when the deploy fails.

**Interview angle.** Declarative against scripted; what an agent is; how credentials are handled; how a pipeline is triggered; what you do when a build is flaky. Your resume lists Jenkins and CI/CD, so this group is the one to be able to explain stage by stage.

### Connecting back

- **The quality line** is the pipeline, **the batch** is a commit, and **the check that stops a bad batch** is a failing stage.

---

## 7. Artifactory docs (17-18)

### Simple version

When the pipeline builds something (a Docker image, a Python package), it has to be stored somewhere that the next step, and the production servers, can fetch it from. Artifactory is a managed warehouse for those built things, and for copies of outside packages too.

### Real-life example

A warehouse with a ledger. Finished products go on labelled shelves, the ledger records which batch each product came from, and the warehouse also keeps a stock of common parts bought from outside suppliers, so the factory never has to wait for a supplier's shop to open.

### Real-world use case

The pipeline pushes `wallet-api:1.4.2` to the registry in Artifactory. The test environment and then production pull that exact image, and a "promotion" moves it from the testing repository to the release repository only when it has passed. Python packages are fetched through Artifactory instead of directly from the internet.

### Technical deep dive

**Doc 17, artifact repositories and Artifactory.**

- Why not just keep builds on a file share: versions, immutability, checksums, access control, and the audit trail of "what exactly is running in production".
- The three repository types (local, remote, virtual) and why a virtual one is the address everyone uses.
- Package types: Docker, PyPI, Maven, generic; the layout and naming of each.
- Build info, properties, promotion between repositories, retention rules.
- Where Xray fits (scanning) in outline.

**Doc 18, Artifactory with Docker, pip and Jenkins.**

- `docker login`, `docker tag`, `docker push` and `docker pull` against an Artifactory registry; the repository path in an image name.
- `pip` configured to install through a virtual PyPI repository; publishing an internal package.
- The JFrog CLI, and an Artifactory step in the Jenkinsfile of doc 16, including the build info and the promotion.

**Interview angle.** Local against remote against virtual repository; why a company mirrors outside packages; what promotion is; how a pipeline authenticates. Your resume lists JFrog Artifactory, so expect the question "where did the image come from and how did it get there".

### Connecting back

- **The warehouse with a ledger** is the repository with its build info. **Moving a product from "testing" to "released" shelves** is promotion.

---

## 8. The closing doc (19)

### Simple version

One last doc that follows a single change all the way: a line of code changed, tested by Jenkins, built into an image, stored in Artifactory, deployed to Kubernetes and checked. Then the interview questions that cross all five tools.

### Technical deep dive

- A single diagram of the whole path, and a trace of one change through every stage, with the file and the doc where each stage was explained, in the style of the full-app recap (doc 13 of the FastAPI series).
- A "which tool answers which question" table (for example "where is this image stored?" is Artifactory, "how many copies are running?" is Kubernetes).
- Around forty interview questions across the five tools, and the common wrong answers to each.

### Connecting back

- **One change followed from code to production** ties the five dividers of the binder together.

---

## 9. What can be run for real, and what cannot

### Simple version

The FastAPI docs show real output because the app was run in the session. For these tools it is different, because some of them need things the session does not have. This section says which is which, so no doc claims more than it proved.

### Technical deep dive

What was found out when this plan was written (and not assumed):

| Thing | Result in the session |
| --- | --- |
| The Docker program and the Docker engine | Present, and the engine starts |
| Pulling an image from Docker Hub (needed even for a first `hello-world`) | Refused: the session's network settings do not allow that host |
| `kubectl`, `kind`, `minikube`, `helm` | Not installed; whether they could be downloaded has not been tried |
| Jenkins | Not installed; whether it could be downloaded has not been tried |
| Python, FastAPI, PostgreSQL, `uvicorn`, `pytest` | Available, and used for every doc of the FastAPI series |

What this means for each group:

| Group | What can be run for real in the session | What will be a command for you to run, with no output invented |
| --- | --- | --- |
| Docker (01-05) | Writing and checking Dockerfiles and Compose files; the app inside them, run as a normal process; the engine's own commands that do not need an image from the internet | Anything that pulls a base image (`docker build` of a `FROM python:...` file, `docker run`, `docker compose up`), unless the registry host is allowed (see [section 10](#10-decisions-for-you)) |
| Microservices (06-07) | All of it: the services are Python programs, the gateway, the failures, the timeouts and the saga can be run as processes with real output | Only the container packaging of the services |
| Kubernetes (08-13) | Manifests can be written and checked for structure; the concepts can be diagrammed | Everything that needs a cluster: `kubectl apply`, rollouts, probes failing, `CrashLoopBackOff`; you run these and paste the output back |
| Jenkins (14-16) | The Jenkinsfile can be written; the commands that each stage runs (lint, tests, build steps for the app) can be run one by one | The pipeline itself, in a real Jenkins; you paste the console log back |
| Artifactory (17-18) | Nothing that needs an Artifactory server | All commands against one (you would need one to log in to) |

In each doc the commands you run are marked as such, next to a clear note that the output is waiting for you to paste it in, and when you paste it, it goes into the doc exactly as it came. Output that I have not seen is never written in. If your own laptop has Docker Desktop, most of the Docker group can be run there at once.

### Connecting back

- **The FastAPI docs' "real output"** is possible here only where the session can really run the thing. **A marked command with no output** is the honest alternative for the rest.

---

## 10. Decisions for you

### Simple version

These are the choices that change what gets written. None of them has to be settled today; the first one (the order) is the only one needed to start.

### Technical deep dive

1. **The order.** The plan above goes Docker, microservices, Kubernetes, Jenkins, Artifactory, because each builds on the one before (Jenkins builds the image from doc 02 and deploys the manifests of doc 13). The alternative is to start with the tools your resume names (Docker, Jenkins, Artifactory) and put Kubernetes last.
2. **How many docs.** Nineteen is the full version. A shorter version would merge docs 04 and 05, 09 and 10, and 17 and 18 (about 15 docs).
3. **Whether microservices is its own group.** It is in the plan because you named it. If you would rather have it as a closing part of Kubernetes, docs 06 and 07 would move to after doc 13.
4. **Allowing Docker Hub for the session.** If the registry host the session was refused is allowed in your Claude settings (the settings are on claude.ai, under Settings, Capabilities, and on an organisation plan an administrator sets them), the Docker group could show real captured output instead of marked commands. It is your decision, and the docs can be written either way.
5. **What you have on your laptop.** If Docker Desktop is installed, `docker version` printed in a terminal would tell me, and the Docker group could be run there by you with output pasted back. The same goes for a local cluster (`kind` or Docker Desktop's built-in Kubernetes).
6. **The project.** Under the series rule each phase gets a standalone project with a spec first, then a live build. For this group the likely candidate is the Shared Wallet or the Accounts API containerised, put into a pipeline and deployed to a local cluster. It can wait until the concept docs are done, as it did for FastAPI.
7. **Git.** The folder needs `git init`, a first commit and a GitHub repository that you create; the commit and the prompt for pushing follow the usual rules.

### Connecting back

- **The first decision** is the order. Everything else can be answered as the docs are written.
