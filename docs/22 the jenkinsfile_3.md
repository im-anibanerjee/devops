# 22 — The Jenkinsfile, part 3 of 5: `when`, `parallel`, `input`, and credentials

Part 2 covered the steps, `post`, and the settings directives. This part covers **what runs, when, and who decides**: `when` skips a stage, `parallel` runs stages side by side, `input` waits for a person ([section 7](#7-when-parallel-and-input)); and then the part that needs the most care: **credentials**, how a pipeline uses a password without printing it, and how far the hiding goes ([section 8](#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)). As before, every log was printed by the stand-in runner ([section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)), which is **not Jenkins**; statements about Jenkins come from its documentation (listed in [section 12](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured)).

**Common questions about this part, and where each one is answered:**

- How do I run a stage only on the main branch, or only when a parameter is true? → [section 7](#7-when-parallel-and-input)
- What do `anyOf`, `allOf`, `not`, `expression`, `beforeAgent` and `beforeInput` mean? → [section 7](#7-when-parallel-and-input)
- How do I run stages in parallel, and what does `failFast` do? → [section 7](#7-when-parallel-and-input)
- How do I make a pipeline wait for a person to approve a deploy? → [section 7](#7-when-parallel-and-input)
- What is the difference between `withCredentials` and `credentials()`? → [section 8](#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
- How does Jenkins hide a secret in the log, and what slips through? → [section 8](#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
- Why must a secret never be in a double-quoted `sh` string? → [section 8](#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)

---

## 7. when, parallel and input

### Simple version

By default every stage runs, one after the other. Three tools change that. **`when`** puts a condition on a stage ("only on the main branch"): if the condition is false the stage is **skipped**, not failed. **`parallel`** runs several stages at the same time, to save waiting. **`input`** stops the pipeline and asks a person ("Deploy to production?") and waits for Proceed or Abort.

### Real-life example

A kitchen on a busy evening. The dessert is only made **when** it is a weekend (`when`). The starter, the soup and the salad are prepared by three cooks **in parallel**, because none needs the others. Before the dish goes out to a special guest the head chef must taste it and nod (`input`): the dish waits on the pass until the nod comes, or is thrown away if the chef refuses.

### Real-world use case

The Accounts API pipeline runs the unit tests, the lint and the documentation build in parallel (the wait is the slowest of the three, not their sum), deploys to `accounts-dev` on every `main` or `release-*` branch, and before the deploy to `accounts-prod` asks a named person to approve, with a timeout so the question does not wait for ever. Doc 24 uses `when` and `input` ([doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)).

### Technical deep dive

![when, parallel and input](../diagrams/doc22_flow.png)

**How to read this diagram:** from the left, a blue commit on branch `main` enters the amber stage "Unit and lint", which contains three parallel boxes (Unit, Lint, Docs); a red note below says that if one Lint step fails, `failFast true` stops the other branches. The arrow "all three must pass" leads to a green `when branch main` box: the condition is true, so the stage runs. The arrow continues to a purple `input: Deploy?` box that waits for a person to answer in the web page: Proceed goes on to the green "Deploy to prod" box, and Abort ends the build as ABORTED. A grey "Notify" box hangs below the `when` box with the label "skipped": its own `when` is "not main", which is false on `main`.

**1. One file with `when`, `parallel` and `input`.** This is `learning/j06-flow/Jenkinsfile`:

```
 1  // when, parallel and input
 2  pipeline {
 3      agent any
 4      stages {
 5          stage('Unit and lint') {
 6              parallel {
 7                  stage('Unit') {
 8                      steps {
 9                          sh 'sleep 1; echo unit tests passed'
10                      }
11                  }
12                  stage('Lint') {
13                      steps {
14                          sh 'sleep 1; echo lint passed'
15                      }
16                  }
17                  stage('Docs') {
18                      steps {
19                          sh 'sleep 1; echo docs built'
20                      }
21                  }
22              }
23          }
24          stage('Deploy to dev') {
25              when {
26                  anyOf {
27                      branch 'main'
28                      branch 'release-*'
29                  }
30              }
31              steps {
32                  echo 'deploying to dev'
33              }
34          }
35          stage('Deploy to prod') {
36              when {
37                  branch 'main'
38                  beforeInput true
39              }
40              input {
41                  message 'Deploy to production?'
42                  ok 'Deploy'
43              }
44              steps {
45                  echo 'deploying to prod'
46              }
47          }
48          stage('Notify') {
49              when {
50                  not {
51                      branch 'main'
52                  }
53              }
54              steps {
55                  echo 'not main: nothing was deployed to prod'
56              }
57          }
58      }
59  }
```

**What each line does:**

- Lines 5 to 23, stage `Unit and lint`: instead of `steps`, it holds `parallel { ... }` (line 6) with three nested stages `Unit` (7 to 11), `Lint` (12 to 16) and `Docs` (17 to 21), each with one `sh` that sleeps one second and prints a line. The three run **at the same time**.
- Lines 24 to 34, stage `Deploy to dev`: `when { anyOf { branch 'main'  branch 'release-*' } }` (lines 25 to 30): run only if the branch is `main` **or** matches `release-*`. If not, the stage is skipped.
- Lines 35 to 47, stage `Deploy to prod`: `when { branch 'main'  beforeInput true }` (lines 36 to 39) means "only on `main`, and check this **before** asking the question" (without `beforeInput`, the question would be asked even on branches where the stage will then be skipped). The `input { message 'Deploy to production?'  ok 'Deploy' }` block (lines 40 to 43) is the question and the label of the Proceed button.
- Lines 48 to 57, stage `Notify`: `when { not { branch 'main' } }`: the reverse; it runs on every branch except `main`.

**2. The conditions of `when`, from the documentation.** The Pipeline Syntax page lists these built-in conditions: `branch`, `buildingTag`, `changelog`, `changeset`, `changeRequest`, `environment`, `equals`, `expression`, `tag`, `not`, `allOf`, `anyOf` and `triggeredBy`. The three that matter most: `branch` (compares with the branch name; it is meant for multibranch jobs, [section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)), `environment` (an environment variable has a value) and `expression` (any Groovy that returns true or false). By default the conditions are evaluated **after** the stage's `agent` is entered; `beforeAgent true` evaluates them first (so no agent is held for a stage that will be skipped), `beforeInput true` evaluates them before an `input`, and `beforeOptions true` before the stage's `options`; the page notes that `beforeInput` overrides `beforeAgent`, and `beforeOptions` overrides both.

**3. Three runs of the same file, with different branches.** The stand-in takes the branch name from `--branch`; a multibranch Jenkins would set it from the branch it is building ([section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)).

Branch `feature-x`:

```
[minirunner] STAND-IN, not Jenkins. job=d15-flow build=#1 workspace=/tmp/minirunner-home/jobs/d15-flow/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-flow/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Unit and lint)
[Pipeline] parallel
[Unit] [Pipeline] stage
[Unit] [Pipeline] { (Unit)
[Docs] [Pipeline] stage
[Docs] [Pipeline] { (Docs)
[Lint] [Pipeline] stage
[Lint] [Pipeline] { (Lint)
[Lint] [Pipeline] sh
[Unit] [Pipeline] sh
[Docs] [Pipeline] sh
[Docs] + sleep 1
[Unit] + sleep 1
[Lint] + sleep 1
[Lint] + echo lint passed
[Lint] lint passed
[Docs] + echo docs built
[Docs] docs built
[Unit] + echo unit tests passed
[Unit] unit tests passed
[Lint] [Pipeline] }
[Lint] [Pipeline] // stage
[Docs] [Pipeline] }
[Docs] [Pipeline] // stage
[Unit] [Pipeline] }
[Unit] [Pipeline] // stage
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy to dev)
Stage "Deploy to dev" skipped due to when conditional
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy to prod)
Stage "Deploy to prod" skipped due to when conditional
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Notify)
[Pipeline] echo
not main: nothing was deployed to prod
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- `[Pipeline] parallel` opens the parallel block, and each line of a branch starts with its name in brackets: `[Unit]`, `[Docs]`, `[Lint]`. The three `+ sleep 1` lines appear together, because the three branches run at once; the whole block takes about one second, not three.
- The lines of the three branches **interleave**, and their order is not the same from run to run: when this doc was re-run, the lines of `Unit`, `Lint` and `Docs` came out in another order than in the first capture, with the same content. This is real concurrency and the reason to read a log of a parallel block by its `[name]` prefix.
- `Deploy to dev` and `Deploy to prod` each print `Stage "..." skipped due to when conditional`: `feature-x` is neither `main` nor `release-*`. A skipped stage is neither a pass nor a fail.
- `Notify` ran: `not main: nothing was deployed to prod`. The result is `SUCCESS`.

Branch `main`, with the person answering Proceed:

```
[minirunner] STAND-IN, not Jenkins. job=d15-flow build=#2 workspace=/tmp/minirunner-home/jobs/d15-flow/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-flow/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Unit and lint)
[Pipeline] parallel
[Unit] [Pipeline] stage
[Unit] [Pipeline] { (Unit)
[Unit] [Pipeline] sh
[Lint] [Pipeline] stage
[Docs] [Pipeline] stage
[Docs] [Pipeline] { (Docs)
[Docs] [Pipeline] sh
[Lint] [Pipeline] { (Lint)
[Lint] [Pipeline] sh
[Docs] + sleep 1
[Lint] + sleep 1
[Unit] + sleep 1
[Docs] + echo docs built
[Docs] docs built
[Lint] + echo lint passed
[Lint] lint passed
[Unit] + echo unit tests passed
[Unit] unit tests passed
[Lint] [Pipeline] }
[Unit] [Pipeline] }
[Docs] [Pipeline] }
[Docs] [Pipeline] // stage
[Lint] [Pipeline] // stage
[Unit] [Pipeline] // stage
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy to dev)
[Pipeline] echo
deploying to dev
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy to prod)
[Pipeline] input
Input requested: Deploy to production?
[minirunner] a real Jenkins pauses here until a person clicks Proceed or Abort. This runner answers with --input approve
Approved by stand-in
[Pipeline] echo
deploying to prod
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Notify)
Stage "Notify" skipped due to when conditional
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:** `Deploy to dev` ran (`deploying to dev`). In `Deploy to prod`, `[Pipeline] input` prints `Input requested: Deploy to production?`, and the stand-in's own note says what a real Jenkins does: it **pauses here until a person clicks Proceed or Abort**; the stand-in answers by itself with `--input approve` and prints `Approved by stand-in`. Then `deploying to prod` ran, and `Notify` was skipped (it is "not main"). In real Jenkins the build would wait at the `input` step for as long as it takes (hours, days) unless a `timeout` is placed on it.

Branch `main`, with the answer Abort:

```
[minirunner] STAND-IN, not Jenkins. job=d15-flow build=#3 workspace=/tmp/minirunner-home/jobs/d15-flow/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-flow/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Unit and lint)
[Pipeline] parallel
[Unit] [Pipeline] stage
[Unit] [Pipeline] { (Unit)
[Lint] [Pipeline] stage
[Lint] [Pipeline] { (Lint)
[Lint] [Pipeline] sh
[Unit] [Pipeline] sh
[Docs] [Pipeline] stage
[Docs] [Pipeline] { (Docs)
[Docs] [Pipeline] sh
[Unit] + sleep 1
[Lint] + sleep 1
[Docs] + sleep 1
[Unit] + echo unit tests passed
[Unit] unit tests passed
[Lint] + echo lint passed
[Lint] lint passed
[Lint] [Pipeline] }
[Lint] [Pipeline] // stage
[Unit] [Pipeline] }
[Unit] [Pipeline] // stage
[Docs] + echo docs built
[Docs] docs built
[Docs] [Pipeline] }
[Docs] [Pipeline] // stage
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy to dev)
[Pipeline] echo
deploying to dev
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy to prod)
[Pipeline] input
Input requested: Deploy to production?
[minirunner] a real Jenkins pauses here until a person clicks Proceed or Abort. This runner answers with --input abort
Aborted: input aborted
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Notify)
Stage "Notify" skipped due to earlier failure(s)
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: ABORTED
```

**How to read this output:** the same run up to the question; then `Aborted: input aborted`, the later stage `Notify` is `skipped due to earlier failure(s)`, and the result is `Finished: ABORTED`. Aborting is **not** a failure: `post { aborted { ... } }` would run, `post { failure { ... } }` would not ([section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)).

**4. `when` with an expression.** The `expression` condition takes any Groovy that gives true or false. The file `learning/j13-when-expression/Jenkinsfile` uses a boolean parameter:

```
 1  // when with an expression: a stage that runs only when a parameter says so
 2  pipeline {
 3      agent any
 4      parameters {
 5          booleanParam(name: 'DEPLOY', defaultValue: false, description: 'also run the deploy stage')
 6      }
 7      stages {
 8          stage('Test') {
 9              steps {
10                  echo 'tests passed'
11              }
12          }
13          stage('Deploy') {
14              when {
15                  expression { return params.DEPLOY }
16              }
17              steps {
18                  echo 'deploying'
19              }
20          }
21      }
22  }
```

**What each line does:**

- Lines 4 to 6: a boolean parameter `DEPLOY`, default false.
- Lines 8 to 12: stage `Test` always runs.
- Lines 13 to 20: stage `Deploy` has `when { expression { return params.DEPLOY } }` (lines 14 to 16): it runs only when the parameter is true.

Run with the default (`DEPLOY` false), then with `DEPLOY=true`:

```
[minirunner] STAND-IN, not Jenkins. job=d15-expr build=#1 workspace=/tmp/minirunner-home/jobs/d15-expr/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-expr/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Test)
[Pipeline] echo
tests passed
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy)
Stage "Deploy" skipped due to when conditional
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

```
[minirunner] STAND-IN, not Jenkins. job=d15-expr build=#2 workspace=/tmp/minirunner-home/jobs/d15-expr/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-expr/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Test)
[Pipeline] echo
tests passed
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy)
[Pipeline] echo
deploying
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:** in the first run `Stage "Deploy" skipped due to when conditional` and the result is `SUCCESS`; in the second the stage runs and prints `deploying`. This is how doc 24 can offer a "deploy to production" run without a separate job.

**5. `failFast` and a sample from the documentation.** In a `parallel` block, if one branch fails the others by default keep running until they finish. Adding `failFast true` to the stage that holds `parallel` (or `parallelsAlwaysFailFast()` in the pipeline `options`) aborts the other branches as soon as one fails. The page's example, shortened (`sample from https://www.jenkins.io/doc/book/pipeline/syntax/, not run here`; the stand-in does not implement `failFast`, so this was not run):

```
stage('Parallel Stage') {
    when { branch 'master' }
    failFast true
    parallel {
        stage('Branch A') { ... }
    }
}
```

**What each line does:** line 1 starts a stage; line 2 is a `when` (only on `master`); line 3, `failFast true`, says "if one branch fails, stop the others"; lines 4 and 5 open `parallel` with a nested stage; the `...` stands for the steps.

**6. `input` in more detail.** The `input` directive has the options `message` (required), `id`, `ok`, `submitter`, `submitterParameter` and `parameters` (the page lists them). `submitter "alice,bob"` limits who may press Proceed (the page's example), and `parameters` lets the person type values that the stage can use. Two habits matter in practice: put the question in its own stage with `agent none` at the pipeline level (so the build waits **without holding an executor**, a point from the architecture of [doc 21](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels): an executor is a scarce slot), and wrap it in a `timeout` so a forgotten question ends the build instead of waiting for ever. The stand-in cannot show either (it has no executors), so this is taught, not demonstrated.

### Connecting back

The simple version said "`when` skips, `parallel` runs side by side, `input` asks a person". The file does all three; the three runs show the skip (twice, with the exact line), the parallel block with its interleaved lines, and the question answered both ways, ending as SUCCESS or as ABORTED. The expression example shows the same skip driven by a parameter. [section 8](#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) turns to what pipelines must handle most carefully: secrets.

---

## 8. Credentials in a pipeline and how Jenkins hides them

### Simple version

A pipeline needs passwords (to log in to a registry, to deploy to a cluster) but the Jenkinsfile sits in git, where everyone can read it. So the passwords are kept in Jenkins' **credentials box**, and the Jenkinsfile only names a box by its **id** (`registry-creds`). When a step needs it, Jenkins hands the secret over for that step only and **replaces it with `****` if it shows up in the log**. The replacing works only for the exact text: if the pipeline prints the secret backwards, or in pieces, or encoded, the stars do not appear.

### Real-life example

A hotel safe. Guests do not carry the master key; the desk hands a guest a key card for one room, for one night. If the guest shouts the room number in the lobby, a guard replaces the shouted number in the CCTV transcript with beeps. But if the guest reads the number out backwards, or spells it letter by letter, the guard does not notice. The card is protection against **accident**, not against a guest who wants to leak the number.

### Real-world use case

The pipeline of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) logs in to Artifactory to push the image, and uses a kubeconfig file to deploy. The registry password, the Artifactory token and the kubeconfig live as credentials `registry-creds`, `kubeconfig-file` and `kubeconfig-prod-file`; the Jenkinsfile has none of their values. A developer who prints the password by mistake sees `****`; a developer who runs a build of a pull request from a stranger must not be able to use them at all ([doc 21 section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)).

### Technical deep dive

![A credential travels from the store to a step](../diagrams/doc22_creds_flow.png)

**How to read this diagram:** four boxes left to right. The purple credentials store holds the secret under an id (`registry-creds`, type username + password, encrypted on the controller). The amber `withCredentials` binds the secret to environment variables (`REG_USER`, `REG_PASS`) for the block only. The green `sh` step uses them (`docker login -u "$REG_USER" --password-stdin` reads `$REG_PASS`). The red console log shows `+ docker login -u ani` and replaces the secret text with `****`, by literal match. A red bar underneath says that double quotes put the secret **in the command line itself**: Groovy builds the string first. A small red box at the right lists what is **not caught**: reversed, split or base64 versions.

**1. The ids of this series.** Credentials are made in the web page and referred to by id. These are the ids all three Jenkins docs use (the values are made up and the doc says so each time):

| id | kind | used for | the doc that uses it |
|---|---|---|---|
| `registry-creds` | username and password | log in to the registry (Artifactory) to push the image | this doc, [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| `api-token` | secret text | a token for an HTTP call | this doc |
| `kubeconfig-file` | secret file | the kubeconfig of the `jenkins-deployer` ServiceAccount for `accounts-dev` ([doc 19](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)) | [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) |
| `kubeconfig-prod-file` | secret file | the same for `accounts-prod` | [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) |
| `git-https` | username and password | clone the repository | [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |

The kinds Jenkins offers are listed in [doc 21 section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace) (secret text, username and password, secret file, SSH key with a private key, certificate, Docker host certificate).

**2. Two ways to bind a credential.** The Jenkinsfile page of the documentation names both. The `credentials()` helper inside an `environment` block supports secret text, username and password, and secret file; other kinds need `withCredentials`. For a username and password it creates three variables: the base name holds `user:password`, and Jenkins also sets `NAME_USR` and `NAME_PSW`. For a secret file the variable holds the **path** of a temporary copy of the file.

The test file is `learning/j07-creds/Jenkinsfile`:

```
 1  // credentials: withCredentials, the credentials() helper and what the log shows
 2  pipeline {
 3      agent any
 4      environment {
 5          REGISTRY = credentials('registry-creds')
 6      }
 7      stages {
 8          stage('helper') {
 9              steps {
10                  sh 'echo "user=$REGISTRY_USR password=$REGISTRY_PSW"'
11              }
12          }
13          stage('bindings') {
14              steps {
15                  withCredentials([string(credentialsId: 'api-token', variable: 'TOKEN')]) {
16                      sh 'echo "token is $TOKEN"'
17                      sh 'echo "$TOKEN" | rev'
18                      sh 'echo "$TOKEN" | cut -c1-7'
19                      sh 'echo "$TOKEN" | base64'
20                  }
21                  withCredentials([file(credentialsId: 'kubeconfig-file', variable: 'KUBECONFIG_FILE')]) {
22                      sh 'wc -c < "$KUBECONFIG_FILE"'
23                  }
24              }
25          }
26          stage('after') {
27              steps {
28                  sh 'echo "outside the block TOKEN is: [${TOKEN:-unset}]"'
29              }
30          }
31      }
32  }
```

**What each line does:**

- Lines 4 to 6: `REGISTRY = credentials('registry-creds')` binds the username and password to `REGISTRY`, `REGISTRY_USR` and `REGISTRY_PSW` for the **whole pipeline**.
- Lines 8 to 12, stage `helper`: the shell prints the user and the password (`$REGISTRY_USR`, `$REGISTRY_PSW`): this is the first test of the masking.
- Lines 13 to 25, stage `bindings`: `withCredentials([string(credentialsId: 'api-token', variable: 'TOKEN')]) { ... }` binds the secret text to `TOKEN` for the block (lines 15 to 20). Inside, four ways of showing it: print it (line 16); reverse it with `rev` (line 17); cut the first 7 characters (line 18); base64 it (line 19). Lines 21 to 23: `file(credentialsId: 'kubeconfig-file', variable: 'KUBECONFIG_FILE')` binds the path of the temporary file, and `wc -c < "$KUBECONFIG_FILE"` counts its bytes.
- Lines 26 to 30, stage `after`: prints `TOKEN` again, **outside** the block.

The made-up credentials store for the stand-in is `learning/j07-creds/credentials.txt`:

```
1  # a made-up credentials store for the stand-in runner: id=type|value(s). all values are invented test values
2  registry-creds=usernamePassword|ani|secret123
3  api-token=string|another-test-value
4  kubeconfig-file=file|apiVersion: v1 (made-up kubeconfig text)
```

**What each line does:** line 1 says every value is invented; line 2 is the username-and-password entry (`ani`, `secret123`); line 3 is the secret-text entry (`another-test-value`); line 4 is the secret-file entry with a made-up one-line file. The format `id=type|value` is the stand-in's, not a Jenkins file: a real Jenkins keeps credentials encrypted in its home folder and offers a web page to add them.

```
[minirunner] STAND-IN, not Jenkins. job=d15-creds build=#1 workspace=/tmp/minirunner-home/jobs/d15-creds/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-creds/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (helper)
[Pipeline] sh
+ echo user=ani password=****
user=ani password=****
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (bindings)
[Pipeline] withCredentials
[Pipeline] sh
+ echo token is ****
token is ****
[Pipeline] sh
+ echo ****
+ rev
eulav-tset-rehtona
[Pipeline] sh
+ echo ****
+ cut -c1-7
another
[Pipeline] sh
+ echo ****
+ base64
YW5vdGhlci10ZXN0LXZhbHVlCg==
[Pipeline] withCredentials
[Pipeline] sh
+ wc -c
40
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (after)
[Pipeline] sh
+ echo outside the block TOKEN is: [unset]
outside the block TOKEN is: [unset]
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- Stage `helper`: the `+ echo user=ani password=****` line is the command **as printed by `sh -x`**, and the line under it is the output; both show `****` where the password `secret123` was. The user name `ani` is not hidden (the stand-in hides only the password).
- Stage `bindings`, line 1: `token is ****`: the secret text is hidden.
- The next three lines are the **limits of masking**: `eulav-tset-rehtona` is the secret **reversed**, `another` is its **first 7 characters**, and `YW5vdGhlci10ZXN0LXZhbHVlCg==` is its **base64**. None was replaced, because none equals the secret. The stand-in masks by literal match and so does the idea in the documentation, which says masking only reduces accidental exposure and does not stop a determined user. A community report on the Jenkins forum describes the same thing for a URL-encoded password.
- `wc -c` printed `40`: the secret file's text (the made-up line) was written to a temporary file and the variable held its path, so `wc` could read it.
- Stage `after`: `outside the block TOKEN is: [unset]`: the binding **ended with the block**.

**3. Single quotes against double quotes: the rule.** Groovy expands `${...}` in a **double-quoted** string **before** the command reaches the agent; a **single-quoted** string is passed as it is and the **shell** expands `$NAME` itself. The Jenkinsfile page of the documentation says never to interpolate credentials this way: the secret is copied into the command line, where tools such as `ps` can show it, and any shell metacharacter in it takes effect. The same reasoning applies to parameters typed by a user (injection). The pair of lines from the page (`sample from https://www.jenkins.io/doc/book/pipeline/jenkinsfile/, not run here`):

```
sh "curl -H 'Authorization: Bearer ${API_TOKEN}' https://example.com"      // wrong
sh 'curl -H "Authorization: Bearer ${API_TOKEN}" https://example.com'      // correct
```

**What each line does:** line 1 is **wrong**: Groovy (double quotes) puts the token into the command text before it is sent. Line 2 is **correct**: single quotes pass `${API_TOKEN}` through unchanged, and the shell on the agent reads the variable from its own environment. Real Jenkins also prints a warning when it sees the first form with a bound secret; a forum thread shows it (`sample from https://community.jenkins.io/t/pipeline-using-curl-and-issues-with-interploation-of-credentials/2269, not run here`): `Warning: A secret was passed to "sh" using Groovy String interpolation, which is insecure.` The stand-in does not print it, but the checker of [section 2](22%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines) gives a warning for the same pattern (the third file of that run).

**4. The difference, shown with ordinary variables.** The file `learning/j08-quotes/Jenkinsfile` proves the rule with harmless values (no secret in it):

```
 1  // single quotes against double quotes in sh: who expands the $ sign, Groovy or the shell
 2  pipeline {
 3      agent any
 4      environment {
 5          SHELL_VAR = 'from-the-environment'
 6      }
 7      stages {
 8          stage('quotes') {
 9              steps {
10                  script {
11                      def groovyVar = 'from-groovy'
12                      sh 'echo "single quotes: groovyVar=[$groovyVar] SHELL_VAR=[$SHELL_VAR]"'
13                      sh "echo \"double quotes: groovyVar=[$groovyVar] SHELL_VAR=[$SHELL_VAR]\""
14                      sh "echo \"double quotes, escaped: SHELL_VAR=[\$SHELL_VAR]\""
15                      def risky = 'hello; echo INJECTED'
16                      sh "echo ${risky}"
17                      sh 'echo "$RISKY_ENV"'
18                  }
19              }
20          }
21      }
22  }
```

**What each line does:**

- Lines 4 to 6: `SHELL_VAR` is an environment variable. Line 11: `groovyVar` is a plain Groovy variable, **not** in the environment.
- Line 12: single quotes: the shell expands `$groovyVar` (it does not exist for the shell: empty) and `$SHELL_VAR` (exists).
- Line 13: double quotes: Groovy expands both **before** the shell: `$groovyVar` gets its Groovy value, and `$SHELL_VAR` is expanded by Groovy too, from the environment.
- Line 14: double quotes with `\$SHELL_VAR`: the backslash stops Groovy, so the **shell** expands it.
- Lines 15 and 16: `risky` is `hello; echo INJECTED`; `sh "echo ${risky}"` puts the text into the command, so the shell sees **two commands**. Line 17 reads the same text from an **environment variable** with single quotes: the text stays a single word.

```
[minirunner] STAND-IN, not Jenkins. job=d15-quotes build=#1 workspace=/tmp/minirunner-home/jobs/d15-quotes/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-quotes/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (quotes)
[Pipeline] sh
+ echo single quotes: groovyVar=[] SHELL_VAR=[from-the-environment]
single quotes: groovyVar=[] SHELL_VAR=[from-the-environment]
[Pipeline] sh
+ echo double quotes: groovyVar=[from-groovy] SHELL_VAR=[from-the-environment]
double quotes: groovyVar=[from-groovy] SHELL_VAR=[from-the-environment]
[Pipeline] sh
+ echo double quotes, escaped: SHELL_VAR=[from-the-environment]
double quotes, escaped: SHELL_VAR=[from-the-environment]
[Pipeline] sh
+ echo hello
hello
+ echo INJECTED
INJECTED
[Pipeline] sh
+ echo hello; echo INJECTED
hello; echo INJECTED
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- Single quotes: `groovyVar=[]` (the shell never heard of it) and `SHELL_VAR=[from-the-environment]`. Double quotes: `groovyVar=[from-groovy]`: now Groovy supplied it. Escaped: `SHELL_VAR=[from-the-environment]` again from the shell.
- The `risky` case: the `+` lines show `+ echo hello` and `+ echo INJECTED`: **two commands ran**, and the second one was never written in the Jenkinsfile. The last case shows `+ echo hello; echo INJECTED` and the output `hello; echo INJECTED`: **one** command, the text printed as text. That is the injection problem in one picture; with a secret instead of a harmless string, the same mechanism puts the secret in the process list. The cure is to pass values to the shell through **environment variables** and **single quotes**.

**5. The patterns doc 24 and doc 27 use.** Not run here, because no registry and no cluster are reachable; the first is the pattern recommended by the single-quote rule, the second shows the secret-file variable:

```
withCredentials([usernamePassword(credentialsId: 'registry-creds', usernameVariable: 'REG_USER', passwordVariable: 'REG_PASS')]) {
    sh 'echo "$REG_PASS" | docker login artifactory.example.com -u "$REG_USER" --password-stdin'
}
withCredentials([file(credentialsId: 'kubeconfig-file', variable: 'KUBECONFIG')]) {
    sh 'kubectl -n accounts-dev rollout status deployment/accounts-api'
}
```

**What each line does:** line 1 binds the user name and password of `registry-creds` to `REG_USER` and `REG_PASS` for the block. Line 2 uses **single quotes**, so the shell reads the two variables; `--password-stdin` makes `docker login` read the password from its input and not from the command line ([doc 05](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) explains why a password in a command line leaks). Line 4 binds the secret file `kubeconfig-file`: the variable `KUBECONFIG` holds the path of a temporary copy, which `kubectl` reads by that name ([doc 18](18%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)). Line 5 runs `kubectl` in the dev namespace ([doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)).

**6. A credential that does not exist.** A wrong id fails the stage at once, before the block runs:

```
[minirunner] STAND-IN, not Jenkins. job=d15-wrong-cred-id build=#1 workspace=/tmp/minirunner-home/jobs/d15-wrong-cred-id/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-wrong-cred-id/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Push)
[Pipeline] withCredentials
ERROR: Could not find credentials entry with ID 'registry-token'
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:** `ERROR: Could not find credentials entry with ID 'registry-token'`, then the build ends as `FAILURE`. The id is the only handle, so a typo in it is the first thing to check ([section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) lists this failure with others).

### Connecting back

The simple version said "the Jenkinsfile names a box by id, Jenkins hands the secret over and hides it in the log, but only by exact text". The diagram draws the path; the run proves each part: the password replaced by `****`, the token replaced inside the block, and the three forms (reversed, first characters, base64) that slipped through. The quote files prove why double quotes are dangerous with a harmless string that ran two commands. [section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) (part 4) is about reading a log when something fails, and the common failures.
