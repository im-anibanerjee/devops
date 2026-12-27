# 19 — The whole pipeline recapped, with interview questions across all five tools, part 1 of 6: the folder, the index of the series, and the whole path in one diagram

This is the last doc of the devops series. [Docs 01](01%20docker%20fundamentals_1.md) to [05](05%20docker%20security%20and%20production_1.md) taught Docker ([doc 01](01%20docker%20fundamentals_1.md) is the first), [docs 06](06%20microservices%20fundamentals_1.md) and [07](07%20microservices%20in%20practice_1.md) taught microservices ([doc 06](06%20microservices%20fundamentals_1.md)), [docs 08](08%20kubernetes%20fundamentals_1.md) to [13](13%20kubernetes%20for%20the%20fastapi%20app_1.md) taught Kubernetes ([doc 08](08%20kubernetes%20fundamentals_1.md)), [docs 14](14%20cicd%20and%20jenkins%20architecture_1.md) to [16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) taught Jenkins ([doc 14](14%20cicd%20and%20jenkins%20architecture_1.md)), and [docs 17](17%20artifactory%20fundamentals_1.md) and [18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) taught JFrog Artifactory ([doc 17](17%20artifactory%20fundamentals_1.md)). This doc teaches nothing new. It ties the five together: one change followed from a pushed commit to production, a table that says which tool answers which question, 73 interview questions (each with a plain answer, a technical answer and a link back to the section that taught it), the common wrong answers, and a practice file.

**What is real and what is stand-in in this doc.** Almost every sentence here points back to a section of [docs 01](01%20docker%20fundamentals_1.md) to [18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) where the thing was run or read, and says which. The honest summary is in the table of [section 11](19%20the%20whole%20pipeline%20recap_6.md#11-how-the-output-in-this-doc-was-actually-captured): Docker, Python, git, pip, pytest and PostgreSQL ran for real; Jenkins, Artifactory, Kubernetes and Helm were never installed on the machine that wrote the series, so everything specific to them is a labelled documentation sample or was run on a small stand-in. This doc adds no new claim of its own about those four tools. The only things run for this doc are a few counting commands over the docs and the practice file ([section 11](19%20the%20whole%20pipeline%20recap_6.md#11-how-the-output-in-this-doc-was-actually-captured)).

This is part 1 of 6. It covers the folder after doc 19 and the index of all nineteen docs ([section 1](#1-what-doc-19-adds-and-where-it-lives-the-folder-after-doc-19)) and the whole path from code to production in one diagram ([section 2](#2-one-change-from-code-to-production-the-whole-path-in-one-diagram)). Part 2 follows one change through every stage and gives the "which tool answers which question" table. Part 3 has the Docker and microservices questions, part 4 the Kubernetes and Jenkins questions, part 5 the Artifactory questions and the common wrong answers, and part 6 says what was run and has the practice questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 19 add, and which doc teaches what? → [section 1](#1-what-doc-19-adds-and-where-it-lives-the-folder-after-doc-19)
- What is the whole path from a changed line to a running Pod, in one picture? → [section 2](#2-one-change-from-code-to-production-the-whole-path-in-one-diagram)
- What happens to one commit, stage by stage, and which stages ran for real? → [section 3](19%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage)
- Which tool do I name when the question is "where is this image stored" or "how many copies run"? → [section 4](19%20the%20whole%20pipeline%20recap_2.md#4-which-tool-answers-which-question)
- What are the Docker interview questions, with answers and where each was taught? → [section 5](19%20the%20whole%20pipeline%20recap_3.md#5-interview-questions-docker)
- What are the microservices interview questions? → [section 6](19%20the%20whole%20pipeline%20recap_3.md#6-interview-questions-microservices)
- What are the Kubernetes interview questions? → [section 7](19%20the%20whole%20pipeline%20recap_4.md#7-interview-questions-kubernetes)
- What are the Jenkins interview questions? → [section 8](19%20the%20whole%20pipeline%20recap_4.md#8-interview-questions-jenkins)
- What are the Artifactory interview questions? → [section 9](19%20the%20whole%20pipeline%20recap_5.md#9-interview-questions-artifactory)
- Which wrong answers do candidates give most often, and what is the fix? → [section 10](19%20the%20whole%20pipeline%20recap_5.md#10-the-common-wrong-answers-and-how-to-fix-them)
- What was actually run for this doc, and what was only cross-referenced? → [section 11](19%20the%20whole%20pipeline%20recap_6.md#11-how-the-output-in-this-doc-was-actually-captured)
- How do I practise, and what do I say when I did not run the real tool? → [section 12](19%20the%20whole%20pipeline%20recap_6.md#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation)

---

## 1. What doc 19 adds, and where it lives: the folder after doc 19

### Simple version

Doc 19 adds **six doc files** (this one is split in six parts), **four diagrams** and **one practice file** with eight solved questions. It adds **no code folder**: every command shown in it is a one-line counting or checking command, and each is printed with its output. The doc also holds a single table of **all nineteen docs of the series**, so one page tells you what each doc proves and where it starts.

### Real-life example

The last page of a textbook: the index at the back. It does not teach a new chapter. It tells you where every chapter is, and next to it sits a list of exam questions that mix the chapters, because the exam does not follow the chapter order.

### Real-world use case

Two days before an interview, a candidate does not want to read nineteen docs. The table in this section is the map: "I am weak on Kubernetes probes" leads to [doc 09](09%20pods%20and%20deployments_1.md), "I forgot what a promotion is" leads to [doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md), and the interview-question sections of this doc lead from each question to the exact section that taught it.

### Technical deep dive

**1. The folder after doc 19.** NEW marks what doc 19 adds. [Docs 01](01%20docker%20fundamentals_1.md) to [18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) are unchanged (they were only rebuilt so that the links to doc 19 resolve).

```
devops/
  docs/
    devops roadmap.md                                  (unchanged)
    01 docker fundamentals_1..3.md                     (unchanged, 3 parts)
    02 dockerfiles and images_1..4.md                  (unchanged, 4 parts)
    03 docker networking and volumes_1..5.md           (unchanged, 5 parts)
    04 docker compose_1..6.md                          (unchanged, 6 parts)
    05 docker security and production_1..4.md          (unchanged, 4 parts)
    06 microservices fundamentals_1..4.md              (unchanged, 4 parts)
    07 microservices in practice_1..5.md               (unchanged, 5 parts)
    08 kubernetes fundamentals_1..5.md                 (unchanged, 5 parts)
    09 pods and deployments_1..6.md                    (unchanged, 6 parts)
    10 services and ingress_1..4.md                    (unchanged, 4 parts)
    11 config secrets and storage_1..5.md              (unchanged, 5 parts)
    12 kubectl and troubleshooting_1..4.md             (unchanged, 4 parts)
    13 kubernetes for the fastapi app_1..6.md          (unchanged, 6 parts)
    14 cicd and jenkins architecture_1..3.md           (unchanged, 3 parts)
    15 the jenkinsfile_1..5.md                         (unchanged, 5 parts)
    16 jenkins pipeline for the fastapi app_1..7.md    (unchanged, 7 parts)
    17 artifactory fundamentals_1..4.md                (unchanged, 4 parts)
    18 artifactory with docker pip and jenkins_1..4.md (unchanged, 4 parts)
    19 the whole pipeline recap_1..6.md                NEW  this doc, six parts
  diagrams/
    doc01_*.png to doc18_*.png                         (unchanged, 124 files)
    doc19_path.png                                     NEW  one change from code to production
    doc19_names.png                                    NEW  the same change under five names
    doc19_evidence.png                                 NEW  what ran for real, per stage
    doc19_who.png                                      NEW  which tool answers which question
  practice/
    01 ... 18 (one .sh file per doc)                   (unchanged)
    19 the whole pipeline recap.sh                     NEW  eight solved questions
```

**What each part does:** `docs/` holds the nineteen docs in reading order, `diagrams/` holds every picture the docs use (a doc points to its pictures with `../diagrams/...`), and `practice/` holds one shell file per doc with solved questions. Doc 19 adds one entry to each of the three. The folders `docker/`, `microservices/`, `kubernetes/`, `jenkins/` and `artifactory/` that earlier docs mention are **build sources** that stayed in the workspace that wrote the series; every file in them is printed in full inside the doc that uses it, so the reader recreates any file from the doc alone. Doc 19 uses no such file, so nothing of this doc lives in those folders.

**2. The index of the whole series.** One row per doc. "Parts" is the number of files the doc is split into. The last column links to part 1; each part ends with its own list of questions and where they are answered.

| doc | title | tool | parts | what it proves | start |
|---|---|---|---|---|---|
| 01 | Docker fundamentals | Docker | 3 | a container is an ordinary process with a limited view and budget; an image is read-only layers; registries, tags and digests; exit codes | [part 1](01%20docker%20fundamentals_1.md) |
| 02 | Dockerfiles and images | Docker | 4 | how a Dockerfile builds the Accounts API image; the build cache; image size; multi-stage builds | [part 1](02%20dockerfiles%20and%20images_1.md) |
| 03 | Docker networking and volumes | Docker | 5 | published ports, names on a user-defined network, the API reaching its database, named volumes against data loss, file ownership | [part 1](03%20docker%20networking%20and%20volumes_1.md) |
| 04 | Docker Compose | Docker | 6 | the API, PostgreSQL and a one-shot table job as one file; health ordering; env files, secrets, profiles, override files, tests in a container | [part 1](04%20docker%20compose_1.md) |
| 05 | Docker security and production use | Docker | 4 | non-root user, read-only file system, dropped capabilities, limits, secrets, scanning, digests, logs and restart policies | [part 1](05%20docker%20security%20and%20production_1.md) |
| 06 | Microservices fundamentals | Microservices | 4 | monolith against services, boundaries, communication, gateway, data and sagas, timeouts, retries, breakers, discovery, observability | [part 1](06%20microservices%20fundamentals_1.md) |
| 07 | Microservices in practice | Microservices | 5 | the Accounts API cut into a gateway and three services, a real failure with and without protection, one correlation id, a saga, Compose | [part 1](07%20microservices%20in%20practice_1.md) |
| 08 | Kubernetes fundamentals and architecture | Kubernetes | 5 | why Kubernetes, the reconciliation loop, control plane and nodes, the path of `apply`, objects, labels, namespaces, offline validation | [part 1](08%20kubernetes%20fundamentals_1.md) |
| 09 | Pods, ReplicaSets and Deployments | Kubernetes | 6 | Pods, ReplicaSets, rolling updates and rollback, three probes, requests and limits, the Deployment of the Accounts API | [part 1](09%20pods%20and%20deployments_1.md) |
| 10 | Services, DNS, Ingress and network policy | Kubernetes | 4 | stable addresses, endpoints, kube-proxy, cluster DNS, Ingress, TLS, which Pods may talk to which | [part 1](10%20services%20and%20ingress_1.md) |
| 11 | ConfigMaps, Secrets, volumes and StatefulSets | Kubernetes | 5 | settings and secrets, emptyDir to PVC, a database as a StatefulSet, Jobs and CronJobs | [part 1](11%20config%20secrets%20and%20storage_1.md) |
| 12 | kubectl and troubleshooting | Kubernetes | 4 | reading cluster state, a method (events, describe, logs), six broken cases from ImagePullBackOff to a Service with no endpoints | [part 1](12%20kubectl%20and%20troubleshooting_1.md) |
| 13 | Kubernetes for the FastAPI app | Kubernetes | 6 | the Accounts API and its database as manifests, config, autoscaling, dev and prod, RBAC, the schema Job, a Helm chart | [part 1](13%20kubernetes%20for%20the%20fastapi%20app_1.md) |
| 14 | CI/CD fundamentals and Jenkins architecture | Jenkins | 3 | integration, delivery and deployment; controller, agents, executors, labels; triggers; a webhook measured against polling; install; security | [part 1](14%20cicd%20and%20jenkins%20architecture_1.md) |
| 15 | The Jenkinsfile | Jenkins | 5 | declarative against scripted, steps, post, environment, when, parallel, input, credentials, reading logs, shared libraries; the stand-in runner | [part 1](15%20the%20jenkinsfile_1.md) |
| 16 | A Jenkins pipeline for the FastAPI app | Jenkins | 7 | the ten stages from a signed webhook to a deploy and a rollback, tag `44-1dcebe6`, tests against PostgreSQL, a smoke test | [part 1](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) |
| 17 | Artifact repositories and JFrog Artifactory | Artifactory | 4 | why not a file share, local, remote and virtual repositories, packages, build info, promotion, permissions, Xray, high availability | [part 1](17%20artifactory%20fundamentals_1.md) |
| 18 | Artifactory with Docker, pip and Jenkins | Artifactory | 4 | what `docker login`, `tag` and `push` send, pip through one address, the JFrog CLI, build info and promotion in a Jenkinsfile | [part 1](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) |
| 19 | The whole pipeline recapped | all five | 6 | how the pieces fit, one change traced, 73 interview questions with links back, wrong answers, practice | [part 1](19%20the%20whole%20pipeline%20recap_1.md) |

**How to read this table:** the "what it proves" column says what the doc showed by running or reading something, not what it mentions. A statement such as "a database as a StatefulSet" means that [doc 11](11%20config%20secrets%20and%20storage_1.md) explains it and checks the files offline; it does not mean a cluster ran it ([section 11](19%20the%20whole%20pipeline%20recap_6.md#11-how-the-output-in-this-doc-was-actually-captured) lists exactly what ran). The "tool" column is the divider of the binder the [roadmap](devops%20roadmap.md) describes. [Docs 06](06%20microservices%20fundamentals_1.md) and [07](07%20microservices%20in%20practice_1.md) are marked Microservices, not a tool: microservices is a way of cutting an application, which the five-tool framing of the title leaves as its own divider.

**3. Three ways to use the series.**

| you are | read | why |
|---|---|---|
| learning from zero | the docs in number order, then this doc | each doc starts from what the previous one proved |
| two weeks before an interview | the question sections of this doc ([section 5](19%20the%20whole%20pipeline%20recap_3.md#5-interview-questions-docker), [section 6](19%20the%20whole%20pipeline%20recap_3.md#6-interview-questions-microservices), [section 7](19%20the%20whole%20pipeline%20recap_4.md#7-interview-questions-kubernetes), [section 8](19%20the%20whole%20pipeline%20recap_4.md#8-interview-questions-jenkins), [section 9](19%20the%20whole%20pipeline%20recap_5.md#9-interview-questions-artifactory)), and follow the link under every answer you cannot give from memory | the links go straight to the proof |
| the night before | [section 3](19%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage) (one story that touches every tool), [section 10](19%20the%20whole%20pipeline%20recap_5.md#10-the-common-wrong-answers-and-how-to-fix-them) and the speaking guide in [section 12](19%20the%20whole%20pipeline%20recap_6.md#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation) | one story is easier to remember than seventy answers |

**4. The names the whole series shares.** A name that changes between docs is a bug, so these are fixed. They are the names used in every trace and answer below.

| what | value | first taught |
|---|---|---|
| sample app | the Accounts API (FastAPI), image `accounts-api:1.0` | [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) |
| Compose project, database, user | `accounts`, database `accounts`, user `accounts` (made-up password `testpw-not-real`) | [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line) |
| Kubernetes namespaces | `accounts-dev`, `accounts-prod` | [doc 08 section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file), [doc 13 section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod) |
| Kubernetes objects | Deployment and container `accounts-api`, Service `accounts-api`, StatefulSet `accounts-db`, Job `accounts-db-init` | [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) |
| Jenkins job | `accounts-api-pipeline` | [doc 14 section 4](14%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace), [doc 16 section 2](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod) |
| Artifactory host and repositories | `artifactory.example.com` (made up); `docker-local`, `docker-virtual`, `pypi-virtual` and the others | [doc 17 section 3](17%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| image path | `artifactory.example.com/docker-virtual/accounts-api:<build>-<sha7>`, for example `44-1dcebe6` | [doc 16 section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install), [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| Git repository (made up) | `https://github.com/example/accounts-api.git` | [doc 16 section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) |

### Connecting back

The simple version said doc 19 adds six files, four pictures, a practice file and one table of the whole series. The tree is the first; the index is the second; the three ways of reading say how to use them. The textbook-index example fits: nothing here is new teaching, and every row of the index is a door back into a doc that did the real work. The names table is the reason the trace in [section 3](19%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage) can use `accounts-api-pipeline`, `accounts-dev` and `44-1dcebe6` without explaining them again.

---

## 2. One change from code to production: the whole path in one diagram

### Simple version

A developer changes one line and pushes it. A signal wakes Jenkins. Jenkins checks the code, tests it, builds an image of the app and tries the image. The image is put in the store (Artifactory) under a name that carries the build number and the commit. Kubernetes is told to run that image first in a test space (`accounts-dev`), then, after a person says yes, in the real space (`accounts-prod`). If the new copies do not become healthy, the old version is put back.

### Real-life example

A bakery chain with one recipe book. A baker changes one line of a recipe and hands it in. The head office checks that the recipe still makes bread (tests), bakes one trial loaf and tastes it (smoke test), seals the loaf mix in a numbered box and puts it in the central warehouse (Artifactory). One shop gets the box first (dev). When the manager says yes, every shop gets the same numbered box, not a new batch made from scratch (promotion). If customers complain, the shops go back to the previous numbered box.

### Real-world use case

This is the path behind almost every team that ships a service in a container: a version-control push, a CI server, a registry or artifact repository, and an orchestrator. An interviewer who asks "walk me through your pipeline" wants this path told in order, with the tool at each step and the reason for the order. The cheap checks come first and the steps that are hard to undo come last ([doc 16 section 2](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod)).

### Technical deep dive

![One change from code to production: commit 1dcebe6, build 44](../diagrams/doc19_path.png)

**How to read this diagram:** start at the top left. Box 1 (blue) is the push: commit `1dcebe6` arrives on `main`. Box 2 (blue) is the webhook, a signed HTTP request that GitHub sends to a small receiver, which checks the signature and asks Jenkins to start the job. Box 3 (the large dashed amber frame) is Jenkins running build 44 of the job `accounts-api-pipeline`; inside it the six amber boxes are the stages that happen on the build agent: `Checkout` (which also makes the tag `44-1dcebe6`), `Install` (pinned packages), `Lint` (`ruff`), `Test` (`pytest` against a PostgreSQL container), `Build image` and `Smoke test` (the built image is started and called). A green arrow goes down to box 4 (green, Artifactory): the image is pushed as `docker-virtual/accounts-api:44-1dcebe6`. The second row runs right to left, the way the change travels: box 5 deploys to the dev namespace with `kubectl set image`, box 6 (amber) is the person who approves and the promotion that marks the same image released, and box 7 deploys the same image to the prod namespace. Box 8 (purple, bottom left) is what runs in the cluster: the Deployment `accounts-api`, its Service, and the Job `accounts-db-init` that made the tables first. Box 9 (red) is the way back, `kubectl rollout undo`, which the pipeline runs when a rollout stalls. The colours are the key at the top: blue is where the change travels, amber is Jenkins and people, green is Artifactory, purple is the cluster and red is the way back.

**1. The nine steps, with the tool and the doc that taught each.**

| step | what happens | tool | taught in |
|---|---|---|---|
| 1 push | a developer pushes commit `1dcebe6` to `main` of the repository | git | [doc 16 section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) |
| 2 webhook | GitHub sends a signed `POST`; the receiver checks `X-Hub-Signature-256` and calls the Jenkins trigger URL with an API token | HTTP, Jenkins | [doc 16 section 8](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check), [doc 14 section 5](14%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream), [doc 14 section 6](14%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured) |
| 3 Jenkins | the build waits in the queue for an agent with the right label, then the Jenkinsfile runs its stages in order | Jenkins | [doc 14 section 3](14%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels), [doc 15 section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), [doc 16 section 2](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod) |
| 3a Checkout, Install | one commit is checked out, the tag `44-1dcebe6` is made, packages are installed from pinned files | Jenkins, git, pip | [doc 16 section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |
| 3b Lint, Test | `ruff`, then 24 tests against a throwaway PostgreSQL container | `ruff`, pytest, Docker | [doc 16 section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| 3c Build image, Smoke test | `docker build` with labels; the image is started, waited for until healthy, and called | Docker | [doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it), [doc 16 section 7](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| 4 push | log in with a stored credential, push `docker-virtual/accounts-api:44-1dcebe6`, publish build info | Docker client, Artifactory | [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 5 deploy to dev | `kubectl set image` in `accounts-dev`, then `rollout status` | kubectl, Kubernetes | [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) |
| 6 approve and promote | a person answers the `input` question; Artifactory marks the build released | Jenkins, Artifactory | [doc 15 section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input), [doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 17 section 5](17%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 7 deploy to prod | the same command in `accounts-prod` with the prod credential | kubectl, Kubernetes | [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [doc 13 section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod) |
| 8 running | Pods behind a Service, probes decide who gets traffic, the Job made the tables, the database is a StatefulSet | Kubernetes | [doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api), [doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version), [doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) |
| 9 way back | `rollout undo` returns to the previous ReplicaSet | kubectl, Kubernetes | [doc 16 section 10](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback), [doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) |

**2. Why this order.** Three rules, each general and each shown in [doc 16 section 2](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod). **Cheapest check first:** `Lint` takes a fraction of a second, `Test` takes tens of seconds, so a typo is reported before anyone waits for the tests. **Build once, then test the thing you ship:** the image is built after the tests and then started and called, so the bytes that are pushed are the bytes that were tried; production gets those same bytes by promotion, not a rebuild ([doc 17 section 5](17%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention)). **Hard-to-undo steps last:** pushing a new tag is cheap, changing what users see is not, so production sits behind a person ([doc 14 section 2](14%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is) calls that person the difference between continuous delivery and continuous deployment).

**3. What the diagram leaves out, on purpose.** Three things are real in the series but are not stages of the pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md). The **Job `accounts-db-init`** creates the tables once per environment (or as a Helm hook), not on every build; the pipeline's job is to make sure the image contains `init_db.py` ([doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it), [doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)). The **promotion** is not one of the ten stages of the Jenkinsfile in [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md); it is the stage `Promote in Artifactory` that [doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) adds after `Approve prod` and before `Deploy to prod` ([doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)). And **microservices** is not a box: the Accounts API of this path is one image. [Docs 06](06%20microservices%20fundamentals_1.md) and [07](07%20microservices%20in%20practice_1.md) are about how such an application could be cut into several services, each of which would have its own image and its own run of the same path ([doc 07 section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)); nothing in the series ran that path for four images.

**4. What went where.** The same change is named five ways along the path (commit, build number, tag, digest, Pod image); [section 3](19%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage) follows those names. The diagram of [section 3](19%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage) also says, stage by stage, which boxes of this picture ran for real here and which were stand-ins or samples. Read that before you tell an interviewer that you "ran the pipeline": the honest sentence is in [section 12](19%20the%20whole%20pipeline%20recap_6.md#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation).

### Connecting back

The simple version said: push, signal, check, test, build, store, deploy to dev, approve, deploy to prod, go back if it stalls. The diagram has exactly those boxes in that order, and the table puts a tool and a doc next to each. The bakery example fits: the numbered box is the image tag, the warehouse is Artifactory, the trial loaf is the smoke test, and "every shop gets the same numbered box, not a new batch" is the reason production is promoted instead of rebuilt.

---
