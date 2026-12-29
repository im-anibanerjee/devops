# 24 — A Jenkins pipeline for the FastAPI app, part 1 of 7: the plan, how it was run here, and the first stages

This is doc 24 of the devops series, and the place where the earlier docs meet. Jenkins ([doc 21](21%20cicd%20and%20jenkins%20architecture_1.md) and [doc 22](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps)) is the robot; the image it builds is the one of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line); the PostgreSQL it tests against is the database of [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line); the registry it pushes to is Artifactory ([doc 26](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories), [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)); the cluster it deploys to is the one described in [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line); and the trigger is a webhook, the sending side of which Ani already built in doc 12 of the FastAPI series (that doc is in the other repository, so it is named here in words, not linked). This doc writes **one Jenkinsfile for the Accounts API** and proves each stage of it, one by one.

What is real and what is a stand-in matters more here than in any other doc, so it is said up front. **A real Jenkins could not be run on this machine** (Maven Central, where the Jenkins program is published, is refused by the network settings; [doc 22 section captured](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured) and the board of the series record the attempt). So the Jenkinsfile is checked in three other ways: a Groovy compiler checks its syntax, doc 21's mini runner executes it as Groovy (a stand-in, not Jenkins), and a small runner written for this doc runs its `sh` steps stage by stage. **Every command inside every stage was run for real**: `git`, `pip`, `ruff`, `pytest` against a PostgreSQL container, `docker build`, a smoke test of the built image, the webhook receiver with real signed requests. What could not run is marked: the push to Artifactory and the deploy to Kubernetes are labelled samples or stand-ins, and the notifications are samples. [section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured) lists all of it.

This is part 1 of 7. It covers what doc 24 adds ([section 1](#1-what-doc-24-adds-and-where-it-lives-the-folder-after-doc-24)), the plan of the whole pipeline ([section 2](#2-the-plan-from-a-push-to-a-deployed-pod)), how the pipeline was run on a machine with no Jenkins ([section 3](#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)), and the first stages: checkout, the image tag and install ([section 4](#4-checkout-the-image-tag-and-install)). Part 2 ([part 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md)) covers lint and the tests against a PostgreSQL container, part 3 ([part 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md)) the image build and the smoke test, part 4 ([part 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md)) the webhook receiver, part 5 ([part 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md)) the push, the deploy, failure handling and rollback, part 6 ([part 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_6.md)) the helper files that exist only for this machine, shown in full, and part 7 ([part 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md)) the whole Jenkinsfile line by line, how the output was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 24 add, and what does the devops folder look like now? → [section 1](#1-what-doc-24-adds-and-where-it-lives-the-folder-after-doc-24)
- What are the stages of a pipeline for the FastAPI app, in what order, and why that order? → [section 2](#2-the-plan-from-a-push-to-a-deployed-pod)
- There was no Jenkins here: what exactly was run, and what is a stand-in? → [section 3](#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)
- How is the image tag made, and why is it `44-1dcebe6` and never `latest`? → [section 4](#4-checkout-the-image-tag-and-install)
- How does the pipeline install dependencies, and what changes with a package server in front? → [section 4](#4-checkout-the-image-tag-and-install)
- What does the lint stage catch, and why did it fail twice on the first two builds? → [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)
- How do you run the tests against a real PostgreSQL inside a pipeline? Why did build 43 fail with "No module named app"? → [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)
- How is the image built and labelled, and what does `docker images` show afterwards? → [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)
- What is a smoke test, and why is a healthy container not enough? → [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)
- How does a GitHub webhook start the build, and what is checked on the way? → [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)
- How does the image get to Artifactory and the new version to Kubernetes? → [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)
- What happens when a stage fails, who is told, and how does a bad deploy roll back? → [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)
- What does the whole Jenkinsfile look like, line by line? → [section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)
- Where is every other file of this doc shown in full (the receiver, the stand-in runner, the stub `kubectl`)? → [section 11](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_6.md#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)
- Which parts ran for real, which were stand-ins, which were samples? → [section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions for this doc? → [section 14](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#14-interview-questions-and-practice-questions)

---

## 1. What doc 24 adds, and where it lives: the folder after doc 24

### Simple version

Doc 24 adds **five doc files** (this one is split in seven parts), **eight diagrams**, **one practice file** with eight solved questions, and a new folder, `jenkins/accounts-api-pipeline/`. That folder is what you would copy into the root of the Accounts API repository to get the pipeline: the `Jenkinsfile`, the small scripts it calls, the settings for the linter and the tests, and two Dockerfiles. Next to those files it holds the **webhook receiver** (a small real program) and the tools used to run everything here without Jenkins. **The folder itself is not copied to your laptop: every file in it is shown in full, with a line-by-line explanation, in one of the sections of this doc** (the table in point 2 says which), so the doc alone is enough to recreate it.

### Real-life example

A restaurant that already has a kitchen (docs 01 to 05), a delivery van fleet (docs 10 to 19) and a warehouse (docs 26 and 27) now writes the **rota**: who does what, in which order, each time an order comes in, and what to do when the oven breaks. The rota does not cook anything. It says when each person acts, and it is stuck on the kitchen wall, next to the recipes.

### Real-world use case

In a real team the `Jenkinsfile` lives in the application repository, next to `Dockerfile` and `requirements.txt`, so the pipeline changes in the same pull request as the code it builds ([doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines) says how Jenkins finds it). The devops repository of these notes keeps a copy here, so the lessons and the files they explain sit together.

### Technical deep dive — proven for real

**1. The folder after doc 24.** New files are marked NEW. Nothing from the earlier docs changed.

```
devops/
  docs/
    devops roadmap.md                                  (unchanged)
    01 .. 15 ...                                       (written by the other docs of the series)
    24 jenkins pipeline for the fastapi app_1.md       NEW  this part
    24 jenkins pipeline for the fastapi app_2.md       NEW
    24 jenkins pipeline for the fastapi app_3.md       NEW
    24 jenkins pipeline for the fastapi app_4.md       NEW
    24 jenkins pipeline for the fastapi app_5.md       NEW
    24 jenkins pipeline for the fastapi app_6.md       NEW
    24 jenkins pipeline for the fastapi app_7.md       NEW
  diagrams/
    doc24_pipeline_overview.png                        NEW
    doc24_build_history.png                            NEW
    doc24_tag_flow.png                                 NEW
    doc24_test_stage.png                               NEW
    doc24_stage_times.png                              NEW
    doc24_receiver_flow.png                            NEW
    doc24_failure_paths.png                            NEW
    doc24_rollback.png                                 NEW
  practice/
    24 jenkins pipeline for the fastapi app.sh         NEW  eight solved questions
  jenkins/
    minirunner/                                        (doc 21: the stand-in runner, unchanged)
    accounts-api-pipeline/                             NEW  everything doc 24 adds
      Jenkinsfile                                      NEW  the pipeline, goes in the root of the app repository
      Dockerfile                                       NEW  for a machine with internet (python:3.13-slim), not run here
      Dockerfile.offline                               NEW  the one that was built here (pybase:2 and the wheels folder)
      .dockerignore                                    NEW
      requirements-dev.txt                             NEW  pytest, pytest-asyncio, ruff, pinned
      pyproject.toml                                   NEW  ruff settings
      pytest.ini                                       NEW  pytest settings
      ci/
        make_tag.sh  wait_for_pg.sh  smoke_test.sh  deploy.sh      NEW  the stage scripts
    (init_db.py is not in this folder: it is the schema script of doc 04, copied into the repository root and the image)
      webhook-receiver/
        receiver.py  requirements.txt                  NEW  the real receiver (FastAPI)
        test_receiver.py                               NEW  eight pytest tests of it
        sign_and_send.py                               NEW  sends a signed (or tampered) request
        fake_jenkins.py                                NEW  stand-in for the Jenkins side
      payloads/
        ping.json  push_main.json  push_feature.json  push_deleted.json   NEW  made-up, shortened payloads
      tools/
        make_demo_repo.sh                              NEW  builds the stand-in for GitHub (a bare repository)
        run_stage.py                                   NEW  stand-in runner: runs the sh steps of the Jenkinsfile
        run_in_minirunner.sh                           NEW  runs the Jenkinsfile in doc 21's minirunner
        minirunner-lib/vars/                           NEW  checkout, slackSend, mail stand-ins for it
        stub-bin/kubectl                               NEW  stand-in for kubectl (not Kubernetes)
        groovy_syntax_check.sh / .groovy               NEW  compiles a file to find Groovy syntax errors
        webhook_demo.sh  webhook_demo_jenkins.sh       NEW  the signed-request demos of the webhook section
        continuation.groovy                            NEW  shows how Groovy joins lines that end with a backslash
```

**2. Where each file of the folder is shown in full.**

| file or folder | shown in full in |
|---|---|
| `Jenkinsfile` | [section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) (and its stages one by one in [section 4](#4-checkout-the-image-tag-and-install), [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container), [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it), [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it), [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) |
| `ci/make_tag.sh` | [section 4](#4-checkout-the-image-tag-and-install) |
| `requirements-dev.txt`, `pyproject.toml`, `pytest.ini`, `ci/wait_for_pg.sh` | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| `Dockerfile`, `Dockerfile.offline`, `.dockerignore` | [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it) |
| `ci/smoke_test.sh` | [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| `ci/deploy.sh` | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| `webhook-receiver/` (`receiver.py`, `requirements.txt`, `sign_and_send.py`, `test_receiver.py`, `fake_jenkins.py`) and `payloads/` | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| `tools/` (the stand-in runner, the stub `kubectl`, the demo repository script, the Groovy checks, the demo scripts) | [section 11](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_6.md#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full) |

**3. What goes where in a real repository.** The files in the root of `accounts-api-pipeline/` (`Jenkinsfile`, `Dockerfile`, `Dockerfile.offline`, `.dockerignore`, `requirements-dev.txt`, `pyproject.toml`, `pytest.ini`) and the `ci/` folder sit **next to** the `app/` and `tests/` folders of the Accounts API. The `webhook-receiver/` is a separate small service that runs anywhere the internet can reach (it is not part of the app). The `tools/` folder and the `payloads/` folder exist only for this machine and these notes.

**4. The two Dockerfiles.** `Dockerfile` is the plan of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) for a machine with internet (`FROM python:3.13-slim`); it was **not run here** because that base image cannot be pulled. `Dockerfile.offline` is the file that was built (`FROM pybase:2`, packages from the `wheels/` folder); it is a copy of `shared/accounts-ctx/Dockerfile.offline` used by doc 02, doc 04 and doc 19. The Jenkinsfile has a parameter, `DOCKERFILE`, so the same pipeline can build either ([section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)).

**5. Where the real versions of the stand-ins are.** Every stand-in has a real counterpart, named next to it in [section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured): the bare git repository stands in for GitHub, the mini runner and `run_stage.py` for Jenkins, `pybase:2` and `pgbase:1` for `python:3.13-slim` and `postgres:16`, `tools/stub-bin/kubectl` for `kubectl`, and `fake_jenkins.py` for the Jenkins web server.

### Connecting back

The simple version said doc 24 adds docs, diagrams, a practice file and one folder with the pipeline in it. The tree shows each, marks what is new, and says which files belong in the application repository (the rota on the kitchen wall) and which belong only to these notes.

---

## 2. The plan: from a push to a deployed Pod

### Simple version

The pipeline is a list of ten stages that start with a push to GitHub and end with a new version running in Kubernetes. The cheap checks come first (is the code well-formed, do the tests pass) and the expensive, hard-to-undo steps come last (push an image, change what is running). If any stage fails, the pipeline stops there and says so, and nothing after it happens.

### Real-life example

A parcel leaving a warehouse. First someone checks the label, then the box is weighed, then it is sealed, then it is put on the van, then the van drives to the customer. Nobody puts a parcel with a wrong label on the van, because the label check is the cheapest step and it comes first.

### Real-world use case

A developer merges a pull request. Within minutes the tests have run against a real database, an image carrying that exact commit has been built and checked, it is stored in the registry under a tag nobody else can reuse, and the test environment runs it. If production is the next step, a person presses one button. When something breaks, the log says which stage and which line, and the previous version can be put back with one command.

### Technical deep dive — proven for real

![The pipeline of the Accounts API](../diagrams/doc24_pipeline_overview.png)

**How to read this diagram:** along the top, a push to GitHub (blue) sends a **signed** request to the receiver (amber, [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)), which checks it and **triggers** the Jenkins job `accounts-api-pipeline`. Jenkins runs the Jenkinsfile, the row of ten boxes. Grey boxes prepare the workspace (checkout, install). Amber boxes check and build (lint, test, build image, smoke test). Purple boxes change something outside the build (push to the registry, deploy to the dev cluster, deploy to the prod cluster), and the blue box in the row is the one human decision, the approval before production. Below, three boxes say what each group needs: the green box on the left (checkout to smoke test) needs only things this machine has and **ran for real**; the two dashed purple boxes need a registry and a cluster, which do not exist here, so they are labelled samples and stand-ins. A failing stage stops every stage to its right.

**1. The ten stages, in order.** The stage names are the exact names used in the Jenkinsfile and in the logs of this doc. Each one links to the section that proves it.

| # | stage | what it does | ran here for real? | where |
|---|---|---|---|---|
| 1 | `Checkout` | gets the code at one commit, computes the image tag | yes (a local git repository) | [section 4](#4-checkout-the-image-tag-and-install) |
| 2 | `Install` | creates a virtual environment, installs the pinned packages | yes (from pre-downloaded wheels) | [section 4](#4-checkout-the-image-tag-and-install) |
| 3 | `Lint` | `ruff check` on the app and the tests | yes | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| 4 | `Test` | starts a PostgreSQL container, runs pytest against it | yes | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| 5 | `Build image` | `docker build`, tag, labels | yes | [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it) |
| 6 | `Smoke test` | runs the built image, waits for healthy, calls the API | yes | [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| 7 | `Push to Artifactory` | `docker login`, `docker push` | no: labelled sample (no registry reachable) | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| 8 | `Deploy to dev` | `kubectl set image`, `rollout status`, undo on failure | the script ran for real against a stand-in `kubectl` | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| 9 | `Approve prod` | a person says yes (`input`) | no (sample) | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| 10 | `Deploy to prod` | the same deploy script, other namespace | same as 8 | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |

**2. Why this order.** Three rules decide it, and each is a general habit, not a choice of this doc.

- **Cheapest check first.** `Lint` takes a fraction of a second and `Test` takes 25 to 40 seconds ([the timing diagram](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) shows the numbers), so lint runs first: a typo is reported before anyone waits for the tests. The first three builds of [section 3](#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) show it for real: builds 41 and 42 stopped in lint after 5 seconds.
- **Build once, then test the thing you will ship.** The image is built after the tests pass and then started and called (`Smoke test`), so the file that is pushed is the one that was checked. The tests run on the agent's Python, the smoke test runs the image: they catch different mistakes ([section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) shows one that only the smoke test can catch).
- **Hard-to-undo steps last.** Pushing an image is cheap to repeat (the tag is new each time) but deploying changes what users see, and production is behind a human. Doc 21 calls that last human step the difference between continuous delivery and continuous deployment ([doc 21 section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is)).

**3. What starts a build.** Normally a webhook from GitHub ([section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)); a person can also press "Build with Parameters" in Jenkins, which is how the two Dockerfiles can be chosen. The doc 21 comparison of manual, polling, webhook and schedule triggers is in [doc 21 section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream).

**4. Where each part of the Jenkinsfile comes from.** The vocabulary used from here on (`pipeline`, `agent`, `environment`, `stages`, `post`, `when`, `input`) is explained in [doc 22 section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), [doc 22 section 6](22%20the%20jenkinsfile_2.md#6-environment-parameters-and-options) and [doc 22 section 7](22%20the%20jenkinsfile_3.md#7-when-parallel-and-input); doc 24 uses it and does not explain it again. The line-by-line walk is in [section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line).

**5. What this pipeline does not do (on purpose).** It does not run database migrations, because the Accounts API has none: the tables are created by `Base.metadata.create_all` in the tests and by the init script of [doc 04](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line); the Job that creates them in the cluster is in [doc 19 section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version). It does not scan the image for vulnerabilities (that is [doc 05](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report) and Xray, [doc 26](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)) and it does not promote the image between Artifactory repositories (that is [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), which says where the promotion stage goes: after `Approve prod`, before `Deploy to prod`).

### Connecting back

The simple version said the pipeline is a list of stages, cheap checks first, hard-to-undo steps last, and a failure stops it. The diagram and the table show the ten stages in order, the three rules explain the order, and the green and dashed boxes say which of them ran for real in this session.

---

## 3. How the pipeline was run here: the demo repository and the stand-in runner

### Simple version

Jenkins was not available on this machine, so the stages were run **one by one by hand-made helpers**, using the real commands from the real Jenkinsfile. The helpers are clearly labelled stand-ins, and each of them does only a small job: a stand-in for GitHub (a local git repository), a stand-in for Jenkins (a script that runs the Jenkinsfile's shell steps), and a stand-in for `kubectl`. This section says what each one does and does not do, then shows the builds that came out of it.

### Real-life example

A driving lesson on a closed car park with no other cars. The steering wheel, the pedals and the gears are real, and the car really moves. The traffic is missing, so the lesson cannot say what a busy road feels like. Everything the car does by itself is real; everything that needs other cars is described, not shown.

### Real-world use case

Teams do exactly this when a pipeline is hard to test: they run each stage's commands on their own machine first, in the same order, before the first run in Jenkins. A pipeline whose shell steps already work by hand fails far less often on its first run.

### Technical deep dive — proven for real

**1. The stand-in for GitHub.** `tools/make_demo_repo.sh` creates a **bare git repository** (a repository with no working folder, the kind a server holds) at `/tmp/d16-repo/accounts-api.git` and six commits in it. The Accounts API source and its tests are copied in from the shared folders, together with the pipeline files of [section 1](#1-what-doc-24-adds-and-where-it-lives-the-folder-after-doc-24). The real project would use `https://github.com/example/accounts-api.git` (a made-up address; nothing in this doc contacts it).

```
$ git -C accounts-api.git log --oneline --decorate   (the bare repository that stands in for GitHub)
e8adbd6 (HEAD -> main) pipeline: remove the containers in post cleanup, after the failure steps have read their log
7ee502b image: copy init_db.py into /code, check it in the smoke test, approval with the input directive
1dcebe6 tests: put the repository root on the python path
9ea027e (tag: lint-clean) lint: drop the default type argument of AsyncGenerator
471977d (tag: lint-config) lint: configure ruff for fastapi, use datetime.UTC
96e26a9 (tag: first-import) import the accounts api, its tests and the pipeline files

$ git -C accounts-api.git tag
first-import
lint-clean
lint-config
```

**How to read this output:** the six commits are the history the builds ran against. `first-import` is the starting point: the app, the tests and the pipeline files, with no ruff settings. `lint-config` adds `pyproject.toml` with the ruff settings and lets ruff fix the three findings it can fix by itself. `lint-clean` removes one more finding (explained in [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)). `1dcebe6` fixes how pytest finds the app. Commit `7ee502b` adds `init_db.py` to the image because doc 19 asked for it ([section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)), and rewrites the `Approve prod` stage with the `input` directive. The newest commit, `e8adbd6`, is `main`: it moves the clean-up of the containers from `post always` to `post cleanup` after a stand-in run showed the failure notification could not read the database log ([section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)). The tags are only there so a build can be started from an older commit. Commits 2 to 4 exist because a real build failed (the next table); commits 5 and 6 because another doc needed something and because a run found a mistake.

**2. The stand-in for Jenkins, in two forms.** `tools/run_stage.py` is a small program written for this doc. It reads the real `Jenkinsfile`, finds each `stage('...')`, and runs the `sh` steps of the stage **in order, for real**, in a workspace folder, with the variables Jenkins sets (`BUILD_NUMBER`, `BUILD_TAG`, `GIT_COMMIT`, `GIT_BRANCH`). It prints a log shaped like a Jenkins log (`[Pipeline] { (Lint)`). It runs shell lines with `/bin/sh -xe`, which is what Jenkins does too, so the `+ command` lines in the logs are the same kind of lines a real console log has. What it does **not** do: it does not run Groovy, it ignores `when`, `options`, `agent`, `input`, `withCredentials` and the notification steps, it has no queue, no agents and no plugins, and it replaces the lines that need a registry (`docker login`, `docker push`) by an echo. Doc 21's `minirunner` is the second form: it executes the Jenkinsfile as **real Groovy** and honours `when`, `post` and `input`; [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) shows one run of it. Neither is Jenkins and neither claims to be.

**3. One Groovy detail that matters for the logs.** Many `sh` blocks in the Jenkinsfile end a line with a backslash to continue a long command. Inside a Groovy string in single triple quotes, a backslash at the end of a line is joined with the next line by **Groovy**, before the shell sees it. The proof, run with the Groovy jar that ships inside Gradle:

```
$ groovy continuation.groovy
2 line(s):
echo one     two
echo three
```

**How to read this output:** the string in the script has three lines, the first ending with a backslash (`echo one \` then `    two`). Groovy reports **2 lines**, and the first one is `echo one     two`: the backslash and the line break are gone and the indentation of the next line is kept. So the shell receives one long line, and `+ docker build ...` shows up as one long line in the logs below. `run_stage.py` copies this behaviour. This is also why a Jenkinsfile that works in a terminal can print differently in Jenkins.

**4. The stand-in for `kubectl`.** `tools/stub-bin/kubectl` accepts the three commands the deploy script uses (`set image`, `rollout status`, `rollout undo`) and keeps a tiny state file, so the **shell logic of `ci/deploy.sh` can run for real** (`set -e`, the `if` around `rollout status`, the undo). Every line it prints begins with `[stand-in kubectl, not Kubernetes]` or is a copy of the shapes shown on the Kubernetes documentation page ([section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) says which). It knows nothing about clusters, images or Pods.

**5. Two syntax checks of the Jenkinsfile, run for real.** First, a Groovy compile with the jar inside Gradle (`tools/groovy_syntax_check.sh`), which finds syntax errors and runs nothing; the same command on two deliberately damaged copies shows it works:

```
$ tools/groovy_syntax_check.sh Jenkinsfile
groovy syntax OK: Jenkinsfile

$ tools/groovy_syntax_check.sh broken-Jenkinsfile   (the line "stages {" changed to "stages " )
groovy syntax ERROR: startup failed:
d16-broken1.groovy: 170: Unexpected input: '{\n        success {\n            slackSend channel: '#accou[... the rest of the file up to the end, cut ...' @ line 170, column 1.
   }
   ^

1 error


$ tools/groovy_syntax_check.sh broken2   (the last closing brace removed)
groovy syntax ERROR: startup failed:
d16-broken2.groovy: 2: Unexpected input: '{' @ line 2, column 10.
   pipeline {
            ^

1 error
```

**How to read this output:** the first command says `groovy syntax OK` for the real file. In the second, the line `stages {` was changed to `stages ` (the opening brace removed) and the compiler reports an unexpected input at line 170 (the last line of the file) with a caret under the stray brace. In the third, the last closing brace was removed and the compiler reports the problem at line 2, `pipeline {`, because that block is never closed. This proves one thing only: the file is valid **Groovy**. It does not prove that it is a valid **declarative pipeline** (for that, a Jenkins is needed). The second check is doc 21's structural linter: `jenkinsfile_lint.py ../accounts-api-pipeline/Jenkinsfile` printed `ok (0 error(s), 0 warning(s), 10 stage(s))`, which says the file has one `pipeline` block, an `agent`, `stages` with ten named stages, and only the directives that the linter knows.

**6. The builds that came out of it.** The runner was started once for each state of the repository. Builds 41 to 43 each stopped at a real failure and each led to one commit; build 44 is the first that passed all stages, build 45 is a deliberate deploy failure, and builds 46 and 47 are the runs of the two last commits. (Build 43 was run twice: the table and [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) show the second run, made after the clean-up change of the last commit; the first run had the same failure.)

| build | repository state | result | what stopped it | section |
|---|---|---|---|---|
| #41 | `first-import` | failed in `Lint` after 5 s | ruff found 17 problems | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| #42 | `lint-config` | failed in `Lint` after 5 s | ruff found 1 more problem | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| #43 | `lint-clean` | failed in `Test` after 6 s | `No module named 'app'` | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| #44 | `main` (`1dcebe6`) | passed all ten stages (push and deploy as stand-ins) | nothing | [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it) to [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| #45 | `main` (`1dcebe6`) | failed in `Deploy to dev`, then rolled back | a stand-in rollout that never got ready | [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| #46 | `7ee502b` | passed all ten stages (push and deploy as stand-ins) | nothing; this build has `init_db.py` in the image | [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it), [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| #47 | `main` (`e8adbd6`) | passed all ten stages (push and deploy as stand-ins) | nothing; the last commit, with `post cleanup` | [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |

![The builds and where each stopped](../diagrams/doc24_build_history.png)

**How to read this diagram:** each row is one build and each square one stage, left to right. Green squares passed. The red square is the stage that failed, and every grey square to its right **never ran**, which is the "a failure stops everything after it" rule made visible. Build 41 and 42 fail at the third square (`Lint`), build 43 at the fourth (`Test`), and build 44 is green all the way. The `Push` and `Deploy` squares of build 44 are green because the stand-in runner ran their steps, not because anything was pushed or deployed; the note at the bottom says so.

**7. What the machine could not do, as a finding.** Doc 21 tried to get a Jenkins program through Maven and was refused by the network settings ([doc 22 section captured](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured)); the series did not try to get around that. Every Jenkins-specific output in the docs is therefore either a stand-in's output (labelled) or a labelled documentation sample.

### Connecting back

The simple version said the stages were run by hand-made helpers, each doing one small job. The section lists the four helpers (a bare repository for GitHub, two runners for Jenkins, a stub for `kubectl`), says in each case what it does not do, shows that the Jenkinsfile compiles as Groovy, and lists the seven builds the helpers produced. The driving-lesson example fits: the pedals were real, the traffic was not.

---

## 4. Checkout, the image tag and Install

### Simple version

The first two stages get the pipeline ready. `Checkout` gets exactly one version of the code and gives this build a **name** for the image it will make: the build number and the first seven letters of the commit, like `44-1dcebe6`. `Install` makes a clean private folder of Python packages (a virtual environment) and installs the exact pinned versions into it, so the tests run on the same packages every time.

### Real-life example

A chef's first two steps before cooking: take the recipe card out of the box (checkout, and write the date and card number on the order slip), and lay out exactly the ingredients the card lists, from the shelf and not from memory (install, from pinned versions).

### Real-world use case

When production misbehaves at 3 a.m., the question is "which commit is running?". If every image is named after the build and the commit that made it, the answer is in the Pod's image name. If the image is called `latest`, the answer is "nobody knows without opening three systems".

### Technical deep dive — proven for real

**1. The `Checkout` stage.** In the Jenkinsfile it has three parts: `checkout scm` (get the code of the repository this Jenkinsfile came from), a `script` block that runs `ci/make_tag.sh` and stores its output in `env.IMAGE_TAG`, and a short `sh` that prints the commit and the tag. This is the log of build 44, produced by `run_stage.py` (its `checkout` step is a `git clone` of the stand-in repository):

```
[Pipeline] { (Checkout)
[Pipeline] checkout (stand-in: git clone of the repository into the workspace)
Cloning into '.'...
done.
[stand-in runner] copied /home/claude/work/series/shared/accounts-ctx/wheels into the workspace as wheels (not in git)
[Pipeline] env.IMAGE_TAG = 44-1dcebe6  (from: ci/make_tag.sh)
+ git log -1 --format=commit %h by %an: %s
commit 1dcebe6 by Ani Example: tests: put the repository root on the python path
+ echo image tag for this build: 44-1dcebe6
image tag for this build: 44-1dcebe6
[Pipeline] } (Checkout) ok in 0.3s
```

**How to read this output:** `[Pipeline] { (Checkout)` opens the stage. The first lines are the clone; the next line says the wheels folder was copied into the workspace, because the pre-downloaded packages are **not in git** (a real pipeline would not need this line; it would download from a package server, see point 4). `env.IMAGE_TAG = 44-1dcebe6` is the result of `ci/make_tag.sh`, which printed the build number, a dash, and the first seven characters of the commit id. The `+ git log -1 ...` line is `sh -x` echoing the command before running it (the quotes are removed by the trace); the line under it is the commit that was checked out: short id `1dcebe6`, author, and message, which is the last commit of the table above. `} (Checkout) ok in 0.2s` closes the stage with its duration.

**2. The tag: one rule, shown for real.** The script `ci/make_tag.sh` has two real lines of logic: fail if `BUILD_NUMBER` is not set, and print `<number>-<short sha>`.

```
1  #!/usr/bin/env bash
2  # prints the image tag: <build number>-<7 character git sha>, for example 42-3f9c1ab
3  set -euo pipefail
4  : "${BUILD_NUMBER:?BUILD_NUMBER is not set}"
5  echo "${BUILD_NUMBER}-$(git rev-parse --short=7 HEAD)"
```

**What each line does:**

- Line 1 is a comment, `#!/usr/bin/env bash` was not needed for a one-line comment first, so the file starts with a comment that states the rule: the tag is `<build number>-<7 character git sha>`.
- Line 3, `set -euo pipefail`: stop at the first error (`-e`), treat an unset variable as an error (`-u`), and let a failure inside a pipe fail the whole line (`pipefail`).
- Line 4, `: "${BUILD_NUMBER:?...}"`: the `:` command does nothing; the `${VAR:?message}` form makes the shell stop with the message when `BUILD_NUMBER` is empty or unset. It is the cheap way to turn "I forgot to set a variable" into a clear error.
- Line 5: `git rev-parse --short=7 HEAD` prints the first seven characters of the current commit.

```
$ ci/make_tag.sh   (BUILD_NUMBER=44, the head of main)
44-1dcebe6
$ BUILD_NUMBER=45 ci/make_tag.sh   (same commit, next build)
45-1dcebe6
$ ci/make_tag.sh   (BUILD_NUMBER not set)
ci/make_tag.sh: line 4: BUILD_NUMBER: BUILD_NUMBER is not set
exit code 1
```

**How to read this output:** for build 44 the tag is `44-1dcebe6`. For build 45 on the **same commit** it is `45-1dcebe6`: the build number is what makes two builds of one commit different images, so a rebuild never overwrites an earlier image. With `BUILD_NUMBER` unset the script stops with the message and exit code 1. The message text is what the shell prints for the `:?` form (the variable name appears twice because the message was written as the variable name).

![One tag per build](../diagrams/doc24_tag_flow.png)

**How to read this diagram:** on the left, the two inputs: Jenkins knows the build number (amber), git knows the commit (blue). The purple box in the middle is the script that joins them into one string. On the right, the same string is used in three places, all green: it names the image at build time, it is stored **inside** the image as a label ([section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)), and it is the value `kubectl set image` uses at deploy time ([section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)). The note at the bottom is the rule that gives the tag its value: a new build always makes a new tag, so nothing is ever overwritten.

**3. Why not `latest`, and why not only the sha.** `latest` is a tag that **moves**: every push replaces what it points to, so a deployment that says `latest` cannot say which version it runs and cannot go back (the registry no longer has the old one under that name). Only the git sha would be unique per commit but a rebuild of the same commit (for example after a base image update) would overwrite the earlier image, and Artifactory repositories can be configured to refuse that ([doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)). The build number in front keeps tags unique; the sha makes the tag traceable to a commit. [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) makes the same argument for the base image of a Dockerfile.

**4. The `Install` stage.** It creates a virtual environment in the workspace and installs the pinned packages of the app (`requirements.txt`, the file of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) and of the pipeline (`requirements-dev.txt`: `pytest==9.2.0`, `pytest-asyncio==1.5.0`, `ruff==0.17.8`). The stage has three lines:

```
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt -r requirements-dev.txt
.venv/bin/pip list --format=freeze | wc -l
```

**What each line does:** the first creates the private environment in `.venv` (a folder of its own Python and its own packages, so the build never touches the agent's system Python). The second installs both lists, **by path**: `.venv/bin/pip` is used instead of activating the environment, because an activation script prints a lot of noise under `sh -x` and has to be repeated in every `sh` step. The third counts the installed packages, a cheap sanity check that something was installed.

```
[Pipeline] { (Install)
+ python3 -m venv .venv
+ .venv/bin/pip install -r requirements.txt -r requirements-dev.txt
Looking in links: wheels, /tmp/d16-devwheels
Processing ./wheels/fastapi-0.168.5-py3-none-any.whl (from -r requirements.txt (line 1))
Processing ./wheels/uvicorn-0.55.0-py3-none-any.whl (from -r requirements.txt (line 2))
Processing ./wheels/sqlalchemy-2.1.10-cp313-cp313-manylinux2014_x86_64.manylinux_2_17_x86_64.manylinux_2_28_x86_64.whl (from -r requirements.txt (line 3))
[... 30 more 'Processing' lines cut ...]
Installing collected packages: websockets, typing-extensions, ruff, python-multipart, python-dotenv, PyJWT, pygments, pluggy, packaging, iniconfig, idna, h11, greenlet, click, certifi, bcrypt, asyncpg, annotated-types, annotated-doc, uvicorn, typing-inspection, sqlalchemy, pytest, pydantic-core, opentelemetry-api, httpcore, anyio, starlette, pytest-asyncio, pydantic, httpx, pydantic-settings, fastapi

Successfully installed PyJWT-2.15.0 annotated-doc-0.0.7 annotated-types-0.8.0 anyio-4.16.0 asyncpg-0.32.0 bcrypt-5.1.0 certifi-2026.11.20 click-8.5.1 fastapi-0.168.5 greenlet-3.5.6 h11-0.16.0 httpcore-1.0.9 httpx-0.29.0 idna-3.22 iniconfig-2.3.1 opentelemetry-api-1.46.2 packaging-26.4 pluggy-1.7.0 pydantic-2.13.5 pydantic-core-2.46.5 pydantic-settings-2.16.4 pygments-2.21.1 pytest-9.2.0 pytest-asyncio-1.5.0 python-dotenv-1.2.5 python-multipart-0.0.36 ruff-0.17.8 sqlalchemy-2.1.10 starlette-1.11.2 typing-extensions-4.16.0 typing-inspection-0.4.5 uvicorn-0.55.0 websockets-17.4
+ .venv/bin/pip list --format=freeze
+ wc -l
34
[Pipeline] } (Install) ok in 8.4s
```

**How to read this output:** `Looking in links: wheels, /tmp/d16-devwheels` says where pip looked: two folders of pre-downloaded packages (wheels), and nothing else. That is the stand-in for a package server. Each `Processing ./wheels/...whl` line is pip taking one package from the folder; the `(from -r requirements.txt (line 1))` part says which requirement asked for it. `Installing collected packages` is the actual install, and `Successfully installed` lists what is now in `.venv`. Then `34` is the number of packages (`pip list | wc -l`). The stage took 4.8 seconds in this capture.

**5. How pip was pointed at the folders.** The command in the Jenkinsfile is plain `pip install -r ...` with **no flags**. The two folders were given through environment variables that pip reads by itself: `PIP_NO_INDEX=1` (do not contact an index) and `PIP_FIND_LINKS="wheels /tmp/d16-devwheels"` (look in these folders). That is the point of the design: the Jenkinsfile stays the same on the real agent, where `PIP_INDEX_URL` would point at Artifactory instead (the real setting is in [doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package), and it was **not run here**). A sample of that setting, in the shape doc 27 shows it: `PIP_INDEX_URL=https://$ART_USER:$ART_PASS@artifactory.example.com/artifactory/api/pypi/pypi-virtual/simple`, set from credentials with `withCredentials` ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)), never typed into the file.

**6. What `Install` costs, and the cache.** Here the stage takes about 5 seconds because the wheels are local. Against a real package server it is a download, and many teams keep the `.venv` between builds when `requirements.txt` has not changed. The same idea for images is the layer cache of [doc 02 section 6](02%20dockerfiles%20and%20images_3.md#6-the-build-cache-why-the-order-of-the-lines-decides-how-long-a-rebuild-takes): the order "requirements first, code last" is why `Build image` took 1 second in build 44 ([section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)).

### Connecting back

The simple version said the first two stages get one version of the code, give the build a name, and install pinned packages. The log shows the commit that was checked out, the tag `44-1dcebe6` made from the build number and the sha (and `45-1dcebe6` for the next build of the same commit), and an install that used only two folders of wheels and ended with 34 packages. The 3 a.m. example is the reason for the tag: the Pod's image name says which build and which commit are running.
