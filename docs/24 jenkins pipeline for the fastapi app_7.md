# 24 — A Jenkins pipeline for the FastAPI app, part 7 of 7: the whole Jenkinsfile, how it was captured, and the questions

The last part puts the pieces together. [section 12](#12-the-full-jenkinsfile-line-by-line) shows the whole Jenkinsfile and explains every line, with the names that the later docs (26 to 29) must keep. [section 13](#13-how-the-output-in-this-doc-was-actually-captured) is the honest account of what ran for real, what was a stand-in, what was a labelled sample and what was not run at all. [section 14](#14-interview-questions-and-practice-questions) has the interview questions and the practice questions.

**Common questions about this part, and where each one is answered:**

- What does every line of the Jenkinsfile do? → [section 12](#12-the-full-jenkinsfile-line-by-line)
- Which names must docs 26 to 29 keep? → [section 12](#12-the-full-jenkinsfile-line-by-line)
- What ran for real, what was a stand-in, what was a sample, what was not run? → [section 13](#13-how-the-output-in-this-doc-was-actually-captured)
- Which tools and versions were used, and what could not be obtained? → [section 13](#13-how-the-output-in-this-doc-was-actually-captured)
- Which interview questions does this doc prepare, and where is each answered? → [section 14](#14-interview-questions-and-practice-questions)

---

## 12. The full Jenkinsfile, line by line

### Simple version

This section puts the whole file in front of you and explains it **line by line**. It is a recipe with a header (where to run, how long to wait, which settings and secrets are there), a list of ten steps, and a closing part. Every earlier section explained one step; this one shows how they sit together in one file.

### Real-life example

The finished rota stuck on the kitchen wall: the top says which kitchen and for how long, then the ten tasks in order with who does what, then the last lines say what to do when something went wrong. Someone new can read it from top to bottom and know the whole evening.

### Real-world use case

When a pipeline breaks or must change (a new stage, a new registry), the team opens this one file. Reading it from top to bottom must be possible in ten minutes: that is why the long logic lives in small scripts (`ci/*.sh`) and the Jenkinsfile only says **what** and **when**.

### Technical deep dive — the whole file, checked in three ways

**1. The file.** This is `Jenkinsfile`, 170 lines, the root of the application repository. It was checked for Groovy syntax with a real Groovy compiler ([section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)), checked for structure by the linter of doc 21, run as Groovy in the mini runner of doc 21 (the stand-in, [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)), and its `sh` steps ran stage by stage with the stand-in runner ([section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)). It was **not run by a real Jenkins**.

```
  1  // declarative pipeline for the Accounts API (doc 24 of the devops series)
  2  pipeline {
  3      agent { label 'docker && python' }
  4
  5      options {
  6          timeout(time: 30, unit: 'MINUTES')
  7          timestamps()
  8          disableConcurrentBuilds()
  9          buildDiscarder(logRotator(numToKeepStr: '30'))
 10      }
 11
 12      parameters {
 13          string(name: 'DOCKERFILE', defaultValue: 'Dockerfile', description: 'Dockerfile to build')
 14          string(name: 'PUSHED_SHA', defaultValue: '', description: 'commit named by the webhook, empty for a manual build')
 15          string(name: 'DELIVERY_ID', defaultValue: '', description: 'X-GitHub-Delivery of the webhook that started this build')
 16      }
 17
 18      environment {
 19          APP         = 'accounts-api'
 20          REGISTRY    = 'artifactory.example.com'
 21          IMAGE       = "${REGISTRY}/docker-virtual/${APP}"
 22          PG_IMAGE    = 'postgres:16'
 23          PG_NAME     = "pg-${BUILD_TAG}"
 24          SMOKE_NAME  = "smoke-${BUILD_TAG}"
 25          PG_PASSWORD = 'testpw-not-real'
 26      }
 27
 28      stages {
 29          stage('Checkout') {
 30              steps {
 31                  checkout scm
 32                  script {
 33                      env.IMAGE_TAG = sh(returnStdout: true, script: 'ci/make_tag.sh').trim()
 34                      currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.IMAGE_TAG}"
 35                  }
 36                  sh '''
 37                      git log -1 --format='commit %h by %an: %s'
 38                      echo "image tag for this build: $IMAGE_TAG"
 39                  '''
 40              }
 41          }
 42
 43          stage('Install') {
 44              steps {
 45                  sh '''
 46                      python3 -m venv .venv
 47                      .venv/bin/pip install -r requirements.txt -r requirements-dev.txt
 48                      .venv/bin/pip list --format=freeze | wc -l
 49                  '''
 50              }
 51          }
 52
 53          stage('Lint') {
 54              steps {
 55                  sh '''
 56                      .venv/bin/ruff check app tests
 57                  '''
 58              }
 59          }
 60
 61          stage('Test') {
 62              steps {
 63                  sh '''
 64                      docker run -d --name "$PG_NAME" \
 65                          -e POSTGRES_PASSWORD="$PG_PASSWORD" -e POSTGRES_DB=fastapi_demo_test \
 66                          "$PG_IMAGE"
 67                      ci/wait_for_pg.sh "$PG_NAME"
 68                      PG_IP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$PG_NAME")
 69                      export DATABASE_URL="postgresql+asyncpg://postgres:${PG_PASSWORD}@${PG_IP}:5432/fastapi_demo_test"
 70                      mkdir -p reports
 71                      .venv/bin/pytest --junitxml=reports/junit.xml
 72                  '''
 73              }
 74              post {
 75                  always {
 76                      junit allowEmptyResults: true, testResults: 'reports/junit.xml'
 77                  }
 78              }
 79          }
 80
 81          stage('Build image') {
 82              steps {
 83                  sh '''
 84                      docker build -f "$DOCKERFILE" -t "$IMAGE:$IMAGE_TAG" \
 85                          --label org.opencontainers.image.revision="$GIT_COMMIT" \
 86                          --label org.opencontainers.image.version="$IMAGE_TAG" \
 87                          --label ci.build-number="$BUILD_NUMBER" \
 88                          .
 89                      docker image inspect "$IMAGE:$IMAGE_TAG" --format 'built {{.Id}} {{.Size}} bytes'
 90                  '''
 91              }
 92          }
 93
 94          stage('Smoke test') {
 95              steps {
 96                  sh 'ci/smoke_test.sh'
 97              }
 98          }
 99
100          stage('Push to Artifactory') {
101              when { expression { env.GIT_BRANCH == 'origin/main' } }
102              steps {
103                  withCredentials([usernamePassword(credentialsId: 'registry-creds',
104                                                    usernameVariable: 'REG_USER', passwordVariable: 'REG_PASS')]) {
105                      sh '''
106                          echo "$REG_PASS" | docker login "$REGISTRY" -u "$REG_USER" --password-stdin
107                          docker push "$IMAGE:$IMAGE_TAG"
108                          docker logout "$REGISTRY"
109                      '''
110                  }
111              }
112          }
113
114          stage('Deploy to dev') {
115              when { expression { env.GIT_BRANCH == 'origin/main' } }
116              steps {
117                  withCredentials([file(credentialsId: 'kubeconfig-file', variable: 'KUBECONFIG')]) {
118                      sh 'ci/deploy.sh accounts-dev'
119                  }
120              }
121          }
122
123          stage('Approve prod') {
124              when {
125                  beforeInput true
126                  expression { env.GIT_BRANCH == 'origin/main' }
127              }
128              options { timeout(time: 1, unit: 'HOURS') }
129              input {
130                  message 'Deploy this build to accounts-prod?'
131                  ok 'Deploy'
132                  submitter 'release-managers'
133                  submitterParameter 'APPROVER'
134              }
135              steps {
136                  echo "approved by ${env.APPROVER}"
137              }
138          }
139
140          stage('Deploy to prod') {
141              when { expression { env.GIT_BRANCH == 'origin/main' } }
142              steps {
143                  withCredentials([file(credentialsId: 'kubeconfig-prod-file', variable: 'KUBECONFIG')]) {
144                      sh 'ci/deploy.sh accounts-prod'
145                  }
146              }
147          }
148      }
149
150      post {
151          success {
152              slackSend channel: '#accounts-ci', color: 'good',
153                        message: "OK ${env.JOB_NAME} ${env.IMAGE_TAG} (${env.BUILD_URL})"
154          }
155          failure {
156              sh 'docker logs --tail 30 "$PG_NAME" || true'
157              mail to: 'accounts-team@example.com',
158                   subject: "FAILED ${env.JOB_NAME} #${env.BUILD_NUMBER}",
159                   body: "See ${env.BUILD_URL}console"
160              slackSend channel: '#accounts-ci', color: 'danger',
161                        message: "FAILED ${env.JOB_NAME} ${env.IMAGE_TAG} (${env.BUILD_URL})"
162          }
163          cleanup {
164              sh '''
165                  docker rm -f "$PG_NAME" "$SMOKE_NAME" || true
166                  docker image rm "$IMAGE:$IMAGE_TAG" || true
167              '''
168          }
169      }
170  }
```

**2. Line by line.**

- **Line 1** is a comment. **Line 2**, `pipeline {`, starts a **declarative** pipeline ([doc 22 section 2](22%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines)); the matching `}` is line 170.
- **Line 3**, `agent { label 'docker && python' }`: run on an agent that has **both** labels (`docker` for the Docker engine, `python` for Python 3.13; [doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)). Access to the Docker engine is a strong permission: the user that runs the build can start containers as root, so agents with the `docker` label should be dedicated ones ([doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)).
- **Lines 5 to 10**, `options`: a 30 minute timeout for the whole build, `timestamps()` (a time in front of every log line), `disableConcurrentBuilds()` and a history of 30 builds (explained in [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) point 8).
- **Lines 12 to 16**, `parameters`: three text parameters. `DOCKERFILE` chooses the Dockerfile (default `Dockerfile`; the stand-in runs set `Dockerfile.offline`). `PUSHED_SHA` and `DELIVERY_ID` are filled by the webhook receiver and recorded in the build ([section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) point 12). A manual "Build with Parameters" shows the three fields.
- **Lines 18 to 26**, `environment`: values available to every stage as environment variables. `APP` and `REGISTRY` are plain; `IMAGE` is built with `${...}` from them, so it is `artifactory.example.com/docker-virtual/accounts-api`; `PG_IMAGE` is the database image (`postgres:16`; the stand-in runs use `pgbase:1`); `PG_NAME` and `SMOKE_NAME` are container names made from `BUILD_TAG` (so two builds never share a container name); `PG_PASSWORD` is the made-up password of the **throwaway** test database. It is a value written in the file on purpose, because it protects nothing: the container lives for one build. **Real secrets are never written here**; they come from `withCredentials` (lines 103, 117, 143).
- **Line 28**, `stages {`, starts the list of stages (ending at line 148).
- **Lines 29 to 41**, `Checkout` ([section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install)): `checkout scm` gets the code of the repository the Jenkinsfile came from. The `script` block (lines 32 to 35) runs `ci/make_tag.sh`, keeps its printed text in `env.IMAGE_TAG` (setting an `env.` variable is how a value is handed to **later stages**) and sets the build's display name to `#44 44-1dcebe6`. Lines 36 to 39 print the commit and the tag.
- **Lines 43 to 51**, `Install`: the three commands of [section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) point 4 (a virtual environment, the pinned packages, a count).
- **Lines 53 to 59**, `Lint`: `ruff check app tests` ([section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).
- **Lines 61 to 79**, `Test`: the service container, the wait, the connection URL, pytest ([section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)). The stage's own `post` (lines 74 to 78) publishes the JUnit report with `allowEmptyResults: true`, so a build that failed before producing a report does not fail a second time here.
- **Lines 81 to 92**, `Build image`: `docker build` with three labels and an inspect ([section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)). The lines end with backslashes that Groovy joins ([section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) point 3).
- **Lines 94 to 98**, `Smoke test`: one line that calls `ci/smoke_test.sh` ([section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)).
- **Lines 100 to 112**, `Push to Artifactory` ([section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)): the `when` (line 101) restricts the stage to `origin/main`; `withCredentials` binds `registry-creds` to `REG_USER` and `REG_PASS` (lines 103 and 104); the **single-quoted** block (lines 105 to 109) logs in with `--password-stdin`, pushes and logs out.
- **Lines 114 to 121**, `Deploy to dev`: the same `when`; `withCredentials([file(credentialsId: 'kubeconfig-file', variable: 'KUBECONFIG')])` (line 117) writes the kubeconfig to a temporary file and sets `KUBECONFIG` to its path; `sh 'ci/deploy.sh accounts-dev'` (line 118).
- **Lines 123 to 138**, `Approve prod` ([doc 22 section 7](22%20the%20jenkinsfile_3.md#7-when-parallel-and-input)): `when` with `beforeInput true` (line 125) means "evaluate the condition **before** asking a human", so a branch that would skip the stage never waits; `options { timeout(time: 1, unit: 'HOURS') }` (line 128) aborts the question after an hour; the `input` directive (lines 129 to 134) has the question (`message`), the button text (`ok`), who may answer (`submitter 'release-managers'`) and `submitterParameter 'APPROVER'`, which stores the name of the person in `env.APPROVER`; line 136 prints it, so the log says who approved.
- **Lines 140 to 147**, `Deploy to prod`: the same as dev with the credential `kubeconfig-prod-file` and the namespace `accounts-prod`.
- **Lines 150 to 169**, `post`: `success`, `failure` and `cleanup` ([section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) points 2 and 3).

**3. Three rules the file follows.**

| rule | where in the file | why |
|---|---|---|
| secrets only through `withCredentials`, and in **single-quoted** `sh` blocks | lines 103 to 110, 117, 143 | Groovy does not interpolate a single-quoted string, so a secret never gets into a Groovy string or the build's recorded arguments ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)) |
| the logic is in scripts, the Jenkinsfile only says what and when | `ci/make_tag.sh`, `ci/wait_for_pg.sh`, `ci/smoke_test.sh`, `ci/deploy.sh` | a script can be run by hand and tested, a Groovy block cannot |
| things that cannot be undone come last and are guarded | lines 101, 115, 126, 141 (`when`), 123 to 138 (`input`) | a feature branch is built and tested but never pushed; production needs a person |

**4. What this file does not contain, on purpose.** No `latest` tag ([section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install)), no `retry`, no credentials in the text, no shared library (a team with many similar pipelines would move the repeated parts into one; [doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)), no parallel stages (lint and the tests could run side by side to save seconds; here they run one after another so the log reads in one line), and no promotion between Artifactory repositories ([doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) point 4).

**5. How a real Jenkins would find this file (labelled description, not run here).** A **Pipeline** job is set to "Pipeline script from SCM": the repository address `https://github.com/example/accounts-api.git`, the credential `git-https`, the branch and the script path `Jenkinsfile` ([doc 21 section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace) and [doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)). A **multibranch** job (`accounts-api-multibranch` in the earlier docs) would build every branch that has a Jenkinsfile, which is what the `when` conditions on `origin/main` are written for.

**6. The names that docs 26 to 29 must keep.**

| what | value |
|---|---|
| job | `accounts-api-pipeline` (multibranch variant `accounts-api-multibranch`) |
| stages, in order | `Checkout`, `Install`, `Lint`, `Test`, `Build image`, `Smoke test`, `Push to Artifactory`, `Deploy to dev`, `Approve prod`, `Deploy to prod` |
| image | `artifactory.example.com/docker-virtual/accounts-api:<build>-<sha7>`, for example `44-1dcebe6`; never `latest` |
| labels in the image | `org.opencontainers.image.revision`, `org.opencontainers.image.version`, `ci.build-number` |
| image contents | the app in `/code/app` and `/code/init_db.py` (for the Job `accounts-db-init` of [doc 19 section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)) |
| credential ids | `registry-creds`, `kubeconfig-file`, `kubeconfig-prod-file`, `git-https`, `api-token` |
| Kubernetes | namespaces `accounts-dev`, `accounts-prod`; Deployment `accounts-api`, container `accounts-api`; Job `accounts-db-init`; ServiceAccount `jenkins-deployer` |
| webhook | receiver endpoint `POST /github-webhook`, header `X-Hub-Signature-256`, trigger URL `/job/accounts-api-pipeline/buildWithParameters` with `PUSHED_SHA` and `DELIVERY_ID` |

**What each row means:** the first rows are the pipeline's own names; the image row is the one doc 27 pushes ([doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)) and doc 19 deploys ([doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)); the credential ids are the ones of [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them); the Kubernetes row is the set of names the pipeline relies on ([doc 19 section 6](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)); the last row is what the receiver ([section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)) and [doc 21 section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) agree on. If one of these changes, the Jenkinsfile and the other doc must change together.

### Connecting back

The simple version said the file is a recipe with a header, ten steps and a closing part. The line-by-line list follows that shape: lines 2 to 26 are the header (agent, options, parameters, environment), lines 28 to 148 the ten stages, lines 150 to 169 the closing part, and the three rules show what to look at first when reading someone else's Jenkinsfile. The rota example fits: a newcomer can read it top to bottom, because the long instructions live in small scripts next to it.

---

## 13. How the output in this doc was actually captured

### Simple version

This section is the honest account of the evidence. Some things were run for real, with real tools: the linter, the tests against a real PostgreSQL, the image build, the smoke test, the signature check. Some things were run with a **stand-in**: a hand-made helper in place of GitHub, Jenkins, a package server and `kubectl`. Some things are **samples**: output copied in spirit from official documentation, labelled with its source, because the real thing is not reachable here. And some things were not run at all.

### Real-life example

A test drive report for a car: the engine and brakes were tested on the road (real); the crash test was a dummy and a computer model (stand-in); the snow behaviour is quoted from the manufacturer's brochure (sample, with the page named); the trailer was not attached (not run). A reader needs all four columns.

### Real-world use case

A reviewer reading this doc before a real rollout must know which parts to re-check on their own Jenkins: the table below says that the Jenkinsfile was never run by a real Jenkins, so its first run there is the first real test of the Groovy-level behaviour (`withCredentials`, `input`, `when`, `junit`).

### Technical deep dive

**1. What ran for real.**

| thing | tool and version | where in the doc |
|---|---|---|
| source control | `git`, a local bare repository with six commits | [section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) |
| dependency install | `pip` into a virtual environment, Python 3.13.18, 34 packages | [section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |
| lint | `ruff` 0.17.8 (17 findings, then 1, then none) | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| tests | `pytest` 9.2.0 with `pytest-asyncio` 1.5.0, 24 tests against a real **PostgreSQL 16.16** server in a container | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| image build | `docker build` (BuildKit), Docker 29.10.2, labels read back with `docker image inspect` | [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it) |
| smoke test | the image started as a container, health waited for, four HTTP calls, wrong-password failure | [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| webhook signature | HMAC-SHA256 against GitHub's published test values; nine signed, tampered, wrong and missing requests; eight pytest tests | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| trigger call | a real HTTP `POST` from the receiver to a fake Jenkins, and the failure when Jenkins is down | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| deploy script | `ci/deploy.sh` run with `set -e` and its `if`, against the stub `kubectl` | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| Groovy syntax | a real Groovy compiler (3.0.25, the jar inside Gradle) on the Jenkinsfile and two damaged copies | [section 3](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) |

**2. What was a stand-in.**

| real thing | stand-in | what it does not do |
|---|---|---|
| GitHub | a bare git repository on disk | no webhooks, no pull requests, no HTTPS |
| Jenkins (server) | `tools/run_stage.py` (runs `sh` lines), and doc 21's mini runner (runs the file as Groovy) | no queue, no agents, no plugins, no credentials store; `run_stage.py` ignores `when`, `options`, `input`, `withCredentials` and notifications |
| Jenkins (web, for the trigger) | `fake_jenkins.py` | does not run anything; answers 201 |
| `python:3.13-slim` | `pybase:2` | same Python, no pip of its own (the pip inside the wheels folder is used) |
| `postgres:16` | `pgbase:1` | PostgreSQL 16.16 from this machine's files; `pg_isready` not on the `PATH` (the full path is passed) |
| package server (PyPI or Artifactory) | folders of pre-downloaded wheels | no resolver of its own: the folder must already hold every file |
| `kubectl` and the cluster | `tools/stub-bin/kubectl` | a state machine for three commands, labelled on every line; no Pods, no probes, no images |
| Slack and e-mail steps | `slackSend.groovy` and `mail.groovy` of the mini runner | print a line; send nothing |
| Artifactory | nothing: the `docker login`, `push`, `logout` lines are replaced by an echo | no registry was contacted |

**3. What was a labelled sample (not run here).**

| sample | source |
|---|---|
| the headers and rules of a GitHub webhook delivery | https://docs.github.com/en/webhooks/webhook-events-and-payloads, https://docs.github.com/en/webhooks/using-webhooks/validating-webhook-deliveries, https://docs.github.com/en/webhooks/using-webhooks/best-practices-for-using-webhooks |
| the output of `docker push` | https://docs.docker.com/reference/cli/docker/image/push/ |
| `docker login --password-stdin` | https://docs.docker.com/reference/cli/docker/login/ |
| the output of `kubectl set image` and `rollout status` | https://kubernetes.io/docs/concepts/workloads/controllers/deployment/ (the page's own example) |
| `kubectl rollout undo` and `history` | the sample of [doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) (from the same page) |
| `helm upgrade --install` and its flags | https://helm.sh/docs/helm/helm_upgrade/ (no output sample on that page; shown as a command only) |
| `slackSend` and its set-up | https://plugins.jenkins.io/slack/ |
| the `mail` step | https://www.jenkins.io/doc/pipeline/steps/workflow-basic-steps/ |

**4. What was not run at all.** A real Jenkins (the Jenkins program could not be obtained, [doc 21 section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up)); `withCredentials` with real credentials, `input` and `junit` in a real Jenkins; `docker login` and `docker push` to Artifactory; any `kubectl` or `helm` against a cluster; Slack and e-mail delivery; a GitHub webhook delivery from GitHub. Docker Hub and registries are blocked from this machine, and so are the other hosts not allowed by the network settings; nothing in this doc tried to get around that. (One `docker run` of an image that was not on the machine, made by mistake while capturing, tried to pull it from the made-up registry host and was refused by the network settings, which is the expected answer.)

**5. Findings that came out of the runs, kept on purpose.**

- Builds 41 to 43 each failed for a real reason, and each led to one commit ([section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).
- The smoke test caught a database problem that `healthy` and `/docs` did not ([section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)).
- The first Jenkinsfile threw away the database log before the failure step could read it; a stand-in that follows the documented `post` order found it, and the stand-in written for this doc had hidden it by running the blocks in another order ([section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)).
- Two measurements of the same stage disagree: `Test` took 40.2 s in build 44 and 22.7 s in build 46, with no change in the tests; the machine was shared. The timing diagram is one run, not a benchmark.
- The shared pytest wheels (pytest 9.1.1, no ruff, no `pytest-asyncio`) did not match the pins, so the seven wheels were downloaded with `pip` from PyPI (reachable through package managers) into a local folder ([section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).
- The doc-19 request (the image must contain `init_db.py`) needed one `COPY` line and one smoke-test line; it was answered in [section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it).

**6. Open doubts.**

- The **order of the `post` blocks** and the behaviour of `when`, `input` and `withCredentials` come from the Jenkins documentation and from a stand-in that implements them; a real Jenkins may differ in details (message wording, stage names in the log).
- `PUSHED_SHA` is recorded and not enforced ([section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) point 12).
- The receiver keeps delivery ids in the memory of one process; two copies would each accept the same delivery.
- The smoke test shares the database container with the `Test` stage ([section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) point 5).
- `--atomic` of Helm is described by [doc 19 section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases) and the current reference names the newer flag; neither was run.

**7. Tools and versions.** Docker 29.10.2; Python 3.13.18 (agent) and Python 3.13 in `pybase:2`; PostgreSQL 16.16; ruff 0.17.8; pytest 9.2.0; pytest-asyncio 1.5.0; receiver: FastAPI 0.168.5, uvicorn 0.55.0, httpx 0.29.0; Groovy 3.0.25 (compile check only); host ports used: 21601, 21602 and 21603 (receiver and fake Jenkins demos). The host-port range of this doc is 21600 to 21699.

**8. Clean-up.** Every container (`d16-pg-*`, `d16-smoke-*`), network, volume and image made for this doc was removed after the last capture, including the local `artifactory.example.com/docker-virtual/accounts-api:<tag>` images; the shared images (`pybase:1`, `pybase:2`, `pgbase:1`, `accounts-api:1.0`, `accounts-api:test`) were not touched. The scratch files under `/tmp/d16-*` are outside the series folder.

### Connecting back

The simple version said four kinds of evidence exist: real, stand-in, sample and not run. The four tables list them; the findings are the places where reality surprised the first draft; and the doubts say which statements a real Jenkins must still confirm. The car test-drive example fits: nobody should buy on the strength of the dummy crash test alone, and this doc never calls the stand-ins anything else.

---

## 14. Interview questions and practice questions

### Simple version

This is the exam: fifteen questions an interviewer might ask about a Jenkins pipeline for a Python web service, each with a short answer and a link to the section that proves it, then eight practice questions that you can run yourself.

### Real-life example

A mock interview with the answer sheet next to it. Cover the answers, say yours out loud, then check and follow the link where your answer was shaky.

### Real-world use case

In an interview for a DevOps role the question is rarely "what is a stage". It is "walk me through what happens from a push to a running Pod, and what happens when it fails". The answers below are short versions of that walk, each tied to evidence in this doc.

### Technical deep dive

**1. Interview questions and short answers.**

| # | question | short answer | proof |
|---|---|---|---|
| 1 | Walk me through a pipeline from a push to a deployed Pod. | A signed webhook starts the job; stages: checkout and tag, install, lint, test against a real database, build the image, smoke test it, push to the registry, deploy to dev, manual approval, deploy to prod. Cheap checks first, hard-to-undo steps last. | [section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod) |
| 2 | How do you name an image, and why not `latest`? | `<build number>-<7 char git sha>`, for example `44-1dcebe6`: unique per build, traceable to a commit, and an old tag is never overwritten, so a rollback is possible. | [section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |
| 3 | How do you run tests that need a database? | Start a throwaway container (a service container) per build with a build-specific name, wait with `pg_isready`, give the app its URL by environment variable, run pytest, remove the container in `post`. | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| 4 | A build fails with `No module named 'app'` only in CI. Why? | The repository root was not on the import path; locally an editor or `python -m pytest` adds it. Fix: `pythonpath = .` in `pytest.ini`. | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| 5 | What is a smoke test, and why not rely on the unit tests? | It starts the **image that will be shipped** and calls it. Unit tests run the source in-process and cannot see a missing file in the image or a bad database setting. | [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| 6 | The container is `healthy`, yet the app is broken. How? | The health check only opened `/docs`; the first call that needs the database returned 500. Health checks must test what matters. | [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| 7 | How do you secure a webhook endpoint? | Verify `X-Hub-Signature-256`: HMAC-SHA256 of the **raw body** with a shared secret, compared in constant time; HTTPS; reject with 401 before any work. | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| 8 | A webhook is delivered twice. What happens? | The receiver remembers `X-GitHub-Delivery` ids (only after the signature is good) and answers 200 `duplicate`; a failed trigger forgets the id so a redelivery can retry. | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| 9 | How do you log in to a registry from a pipeline without leaking the password? | `withCredentials` binds it to variables for one block, a **single-quoted** `sh` with `docker login --password-stdin`, and `docker logout` afterwards. | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| 10 | How does Jenkins deploy to Kubernetes, and with which rights? | `kubectl set image` on the existing Deployment, using a kubeconfig stored as a file credential for a ServiceAccount that may only patch Deployments in one namespace; one credential per environment. | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| 11 | What happens when the new Pods never become ready? | `rollout status` fails after the timeout, the script runs `rollout undo` and waits for the old version, and the stage still fails so people are told. | [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| 12 | What is the order of `post` conditions, and what mistake can it cause? | `always` first, `cleanup` last. Cleaning up in `always` before a `failure` step reads the container's log loses the evidence; use `cleanup`. | [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| 13 | Why keep logic in `ci/*.sh` and not in the Jenkinsfile? | A script can be run and tested by hand and read without Groovy; the Jenkinsfile says what and when. | [section 12](#12-the-full-jenkinsfile-line-by-line) |
| 14 | How do you stop a feature branch from deploying? | A `when { expression { env.GIT_BRANCH == 'origin/main' } }` on the push and deploy stages; the mini-runner run printed `skipped due to when conditional`. | [section 12](#12-the-full-jenkinsfile-line-by-line), [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| 15 | Where does the approval for production go, and what if nobody answers? | The `input` directive with a submitter group and a timeout; after the timeout the build is aborted and production is untouched. | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |

**What each row means:** each answer is two or three sentences you could say aloud; the last column links to the section that has the commands and outputs behind it, so a weak answer can be repaired there.

**2. Practice questions (solved in the practice file).** The file `24 jenkins pipeline for the fastapi app.sh` in the practice folder has eight questions. Each is a few commands, a block of short notes, and the real output. They need only `bash`, `python3`, `git` and `openssl`, and Docker for questions 5, 6 and 8 (the file says which image to use on your own machine: `postgres:16` and `python:3.13-slim` instead of `pgbase:1` and `pybase:2`).

| # | question | idea it trains | section |
|---|---|---|---|
| 1 | Make a tiny git repository and print the image tag `<build>-<sha7>` for two builds of one commit; see the error when the build number is missing. | the tag rule | [section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |
| 2 | Write a three-line shell block, run it with `set -e` and without, and see which lines run after a failure and what a trailing `true` fallback changes. | how a stage fails | [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| 3 | Sign a body with HMAC-SHA256 in Python and with `openssl`, check both agree and that one changed byte breaks it. | webhook signature | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| 4 | Write a 20-line receiver with the standard library only and send it a good, a tampered and an unsigned request. | verify, then act | [section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| 5 | Start a PostgreSQL container, wait with a loop until it is ready, run one query in it, remove it. | the service container | [section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container) |
| 6 | Start a container with a health check and wait in a loop until it is `healthy`. | the smoke-test wait | [section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| 7 | Write a deploy function with a fake `kubectl` and run the success path and the failure path (undo). | deploy and rollback | [section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |
| 8 | Reproduce the `post` order mistake with a real container: clean up before reading the log, then in the right order. | `post` order | [section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |

**3. Questions to think about (not solved).**

- Add a stage that scans the image before the push. Where does it go, and what does a failing scan do? (Hint: [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report), [doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits).)
- The pipeline builds on every push to `main`. What changes if the same job is a multibranch job, and which `when` lines stay as they are? ([doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines).)
- Two pushes arrive 10 seconds apart. Which commits are built, and what does the image tag of the second build say? ([section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) point 12.)
- What would you have to add so that a rollback can be started from Jenkins with a parameter `IMAGE_TAG` and no build? ([section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) point 7.)

### Connecting back

The simple version said this is the exam with the answer sheet. The fifteen answers walk the pipeline from the push to the rollback and each points to the evidence; the practice table says which idea each solved question trains. If an answer feels weak, follow its link to the section and run the command yourself: every stage here was run for real or says plainly that it was not.
