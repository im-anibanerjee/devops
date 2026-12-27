# 15 — The Jenkinsfile, part 1 of 5: what a Jenkinsfile is, the two styles, and the skeleton every pipeline shares

This is doc 15 of the devops series. [Doc 14](14%20cicd%20and%20jenkins%20architecture_1.md) explained what Jenkins is made of (a controller, agents, executors, a queue, a workspace) and how a build starts. This doc is about the **file that tells Jenkins what to do once a build has started**: the Jenkinsfile. Doc 16 ([the full pipeline for the FastAPI app](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)) then writes a complete one for the Accounts API, so this doc teaches every piece with small examples and keeps the real pipeline for there. The Docker side that the pipeline calls is in [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) (the image of the Accounts API), [doc 04](04%20docker%20compose_1.md#1-what-doc-04-adds-and-where-it-lives-the-folder-after-doc-04) (Compose, used for the test database) and [doc 05](05%20docker%20security%20and%20production_1.md#1-what-doc-05-adds-and-where-it-lives-the-folder-after-doc-05) (running containers safely); the place the finished image goes is [doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#1-what-doc-18-adds-and-where-it-lives-the-folder-after-doc-18) (Artifactory).

**What is real here, and what is not, said first.** A real Jenkins could not be installed on the machine that wrote this doc: the only places that carry the Jenkins program and its plugins (the Maven Central and Jenkins download hosts) are blocked for it, and the attempt is recorded in [doc 14 section 9](14%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured). So **no line in this doc is a log printed by Jenkins**. Instead, two stand-ins were written and are used everywhere, and each captured output says which one made it:

- **`jenkinsfile_lint.py`**, a small checker that reads a declarative Jenkinsfile as text and checks its *shape* against the grammar on the Jenkins documentation (are there stages, does every stage have steps, is `alwayz` a real post condition). It proves a Jenkinsfile is well formed. It does not prove Jenkins would accept it.
- **`minirunner`**, a small program that evaluates the Jenkinsfile as real Groovy and runs every `sh` command **for real** on this machine, printing a log in the same layout Jenkins uses (the `[Pipeline]` lines and the `+` command lines). It is **not Jenkins**: it has no web page, no queue, no agents, no plugins, no sandbox. Lines it prints that are not copied from a command start with `[minirunner]`. Where a behaviour is Jenkins' own (for example how masking treats a reversed secret) the doc says "the stand-in does this, and this is what Jenkins documents", never "Jenkins printed this".

Where a real Jenkins log is shown, it is a **labelled documentation sample**, with its source. [section 12](15%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured) lists all of it.

This is part 1 of 5. It covers the folder after doc 15 ([section 1](#1-what-doc-15-adds-and-where-it-lives-the-folder-after-doc-15)), declarative against scripted pipelines ([section 2](#2-declarative-against-scripted-pipelines)), and the skeleton: `pipeline`, `agent`, `stages`, `steps` ([section 3](#3-pipeline-agent-stages-and-steps)). Part 2 covers the everyday steps, `post`, and `environment`, `parameters` and `options`. Part 3 covers `when`, `parallel`, `input` and credentials. Part 4 covers reading a console log and the common failures, and shared libraries and multibranch pipelines. Part 5 shows the two stand-in tools in full ([section 11](15%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)), how everything was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 15 add, and what does the devops folder look like now? → [section 1](#1-what-doc-15-adds-and-where-it-lives-the-folder-after-doc-15)
- What is the difference between a declarative and a scripted pipeline, and which one should I write? → [section 2](#2-declarative-against-scripted-pipelines)
- What are `pipeline`, `agent`, `stages`, `stage` and `steps`, and what do `agent any`, `agent none`, `agent { label }` and `agent { docker }` mean? → [section 3](#3-pipeline-agent-stages-and-steps)
- What do `sh`, `bat`, `stash`, `archiveArtifacts`, `junit` and `tools` do? → [section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)
- What are `post { always }`, `success`, `failure`, `changed`, `cleanup`, and in what order do they run? → [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)
- How do `environment`, `parameters` and `options` (timeout, retry, timestamps) work? → [section 6](15%20the%20jenkinsfile_2.md#6-environment-parameters-and-options)
- How do I run a stage only on one branch, run stages in parallel, or ask a person to approve? → [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)
- How does a pipeline use a password without printing it, and how far does masking go? → [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
- How do I read a console log, and what do the common failures look like? → [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)
- What is a shared library, and what is a multibranch pipeline? → [section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)
- What are the two stand-in tools, and what do they contain, line by line? → [section 11](15%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)
- Which parts were run for real and which are samples? → [section 12](15%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about all this? → [section 13](15%20the%20jenkinsfile_5.md#13-interview-questions-and-practice-questions)

---

## 1. What doc 15 adds, and where it lives: the folder after doc 15

### Simple version

Doc 15 adds **five doc files**, **seven diagrams**, **one practice file** with eight solved questions, and a new folder of **example Jenkinsfiles** (`jenkins/learning/`) plus the **stand-in tools** (`jenkins/minirunner/`) used to run and check them.

### Real-life example

A cookery book that has so far explained what a kitchen is (doc 14) now prints the recipe cards. Each card is small and tested on its own: one for boiling an egg, one for a cake. The big banquet menu (doc 16) comes later and reuses the cards.

### Real-world use case

In a real repository the Jenkinsfile sits at the top of the code, next to the `Dockerfile`, so a change to how the software is built is reviewed and versioned like any other change. The devops repo keeps the practice versions here so that the doc and the files it describes sit together.

### Technical deep dive

**1. The folder after doc 15.** NEW marks what this doc adds, "changed" what it edits, and everything else is unchanged. The tree is cut where other docs own the files (the `...` lines).

```
devops/
  docs/
    ...                                          (docs 01 to 14 unchanged)
    15 the jenkinsfile_1.md .. _5.md             NEW  this doc, five parts
  diagrams/
    ...
    doc15_styles.png                             NEW
    doc15_anatomy.png                            NEW
    doc15_post_order.png                         NEW
    doc15_flow.png                               NEW
    doc15_creds_flow.png                         NEW
    doc15_log_anatomy.png                        NEW
    doc15_shared_multibranch.png                 NEW
  practice/
    ...
    15 the jenkinsfile.sh                        NEW  eight solved questions
  jenkins/
    controller/ triggers/ model/                 (doc 14)
    accounts-api-pipeline/                       (doc 16)
    minirunner/                                  NEW  the stand-in tools
      minirunner.groovy                          NEW  runs a Jenkinsfile for real, as Groovy
      run.sh                                     NEW  starts it with the Groovy that ships inside Gradle
      jenkinsfile_lint.py                        NEW  checks the shape of a declarative Jenkinsfile
    learning/                                    NEW  the example pipelines of this doc
      j01-hello/Jenkinsfile                      NEW  the smallest declarative pipeline
      j02-scripted/Jenkinsfile                   NEW  the same job, scripted
      j03-accounts/Jenkinsfile                   NEW  the running example: lint, test, package
      j03-accounts/tests/test_inmemory.py        NEW  three real unit tests of the Accounts API
      j04-post/Jenkinsfile                       NEW  every post condition
      j05-envparams/Jenkinsfile                  NEW  environment, parameters, options
      j06-flow/Jenkinsfile                       NEW  when, parallel, input
      j07-creds/Jenkinsfile + credentials.txt    NEW  credentials (made-up values)
      j08-quotes/Jenkinsfile                     NEW  single against double quotes
      j09-failures/*.groovy                      NEW  six pipelines that fail on purpose
      j10-lib/Jenkinsfile                        NEW  uses a shared library
      j11-steps/Jenkinsfile                      NEW  the everyday steps: sh, stash, junit, archiveArtifacts
      j12-tools-triggers/Jenkinsfile             NEW  tools and triggers
      j13-when-expression/Jenkinsfile            NEW  when expression, true and false
      lint-bad/Jenkinsfile.bad1 .. bad3          NEW  three files with deliberate mistakes
      lib-accounts/vars/*.groovy                 NEW  the shared library
```

**2. What the example pipelines share.** They are small on purpose, and every one of them was run with the stand-in; the outputs are pasted in the sections that explain them. All credential values in them are made up (`secret123`, `another-test-value`) and say so.

**3. The one example that touches the real app.** `j03-accounts` runs three real unit tests of the Accounts API's in-memory repository (the app of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) and packs the code into a tarball. It does not use PostgreSQL, so it stays small; the pipeline that tests against a real database is [doc 16 section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container).

### Connecting back

The simple version said "four doc files, seven diagrams, a practice file, a folder of examples and tools". The tree lists each, and marks the tools as stand-ins so nobody mistakes the examples for output from Jenkins itself.

---

## 2. Declarative against scripted pipelines

### Simple version

Jenkins accepts a pipeline written in **two styles**. **Declarative** is a form with fixed boxes to fill in: "agent here, stages here, what to do afterwards here". **Scripted** is a blank page of programming (the Groovy language): you may write any logic, but nothing checks the shape for you. Most teams write declarative and drop into a little scripting only where they must.

### Real-life example

Declarative is a printed recipe card with headings: Ingredients, Steps, Serving. Anyone can read it and check nothing is missing before cooking starts. Scripted is cooking from your head: "if there is no butter, use oil, and repeat until golden". It is more flexible and easier to get wrong halfway through the meal.

### Real-world use case

A team writes `pipeline { ... }` for the usual build, test, deploy flow because a new colleague can read it in a minute, and because Jenkins reports a mistake in the structure **before** any stage runs. When one step needs a loop ("for each of these five services, build an image"), they put a `script { ... }` block inside the declarative file instead of rewriting the whole pipeline.

### Technical deep dive

![Declarative and scripted](../diagrams/doc15_styles.png)

**How to read this diagram:** on the left, the declarative shape: one `pipeline` block with an `agent`, a `stages` block holding `stage` blocks, and a `post` section, all in a fixed order that Jenkins checks. On the right, the scripted shape: a `node` block with `stage` blocks inside, and below it the note that any Groovy (`if`, `for`, `try / catch / finally`) may appear anywhere. The green notes say declarative is checked before it runs; the amber notes say scripted is only discovered to be wrong while it runs, and that cleanup you want to be certain (a `finally`) is yours to write.

**1. The same job in both styles.** This is the declarative one (`j01-hello`):

```
 1  // the smallest useful declarative pipeline
 2  pipeline {
 3      agent any
 4      stages {
 5          stage('Hello') {
 6              steps {
 7                  echo 'hello from a declarative pipeline'
 8                  sh 'echo "running as: $(id -un) in: $(pwd)"'
 9              }
10          }
11      }
12  }
```

**What each line does:**

- Line 1 is a comment (`//` starts one in Groovy; this doc keeps comments lowercase and short).
- Line 2, `pipeline {`: the outer box. A declarative file has exactly one.
- Line 3, `agent any`: run on any free machine ([section 3](#3-pipeline-agent-stages-and-steps) explains the choices).
- Line 4, `stages {`: the list of stages. At least one is required.
- Line 5, `stage('Hello') {`: one named stage, a labelled phase that shows up as a box in the Jenkins page.
- Line 6, `steps {`: the actual work of the stage.
- Line 7, `echo`: print a line into the build log.
- Line 8, `sh`: run a shell command on the agent. The `$(id -un)` and `$(pwd)` are expanded by the shell, because the string is in single quotes ([section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) explains why that matters).

This is the scripted version of the same job (`j02-scripted`):

```
1  // the same job as j01, written as a scripted pipeline
2  node {
3      stage('Hello') {
4          echo 'hello from a scripted pipeline'
5          sh 'echo "running as: $(id -un) in: $(pwd)"'
6      }
7  }
```

**What each line does:** `node {` asks for an agent (the scripted word for what `agent any` says); `stage('Hello') {` is the same labelled phase; `echo` and `sh` are the same steps, placed straight inside the stage because there is no `steps` box.

Both were run with the stand-in. The declarative run:

```
[minirunner] STAND-IN, not Jenkins. job=d15-hello build=#1 workspace=/tmp/minirunner-home/jobs/d15-hello/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-hello/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Hello)
[Pipeline] echo
hello from a declarative pipeline
[Pipeline] sh
+ id -un
+ pwd
+ echo running as: root in: /tmp/minirunner-home/jobs/d15-hello/workspace
running as: root in: /tmp/minirunner-home/jobs/d15-hello/workspace
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- Line 1 starts with `[minirunner]`: the stand-in announcing itself, the job name `d15-hello` and build number `#1`. A real Jenkins prints no such line. Line 2, `Started by minirunner`, is where a real log says who started the build (for example a user name or a push).
- `[Pipeline] Start of Pipeline`, `[Pipeline] node` and `Running on ... in ...`: the layout real Jenkins logs use. The path after `in` is the **workspace**, the folder on the agent where this job's files live ([doc 14 section 4](14%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)).
- `[Pipeline] { (Hello)`: the stage begins; the name is in brackets. Each `[Pipeline] }` and `[Pipeline] // stage` closes a block.
- `[Pipeline] echo` followed by the text: the `echo` step. `[Pipeline] sh` is the `sh` step, and the lines after it start with `+`: this is the shell printing each command before it runs (Jenkins starts `sh` scripts with the `-x` flag, which does this; the stand-in does the same). The line after the `+` line is the command's real output: `running as: root in: ...` is this machine's real user and folder.
- `Finished: SUCCESS` is the result line.

And the scripted run, with only its differences to read:

```
[minirunner] STAND-IN, not Jenkins. job=d15-scripted build=#1 workspace=/tmp/minirunner-home/jobs/d15-scripted/workspace
Started by minirunner
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-scripted/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Hello)
[Pipeline] echo
hello from a scripted pipeline
[Pipeline] sh
+ id -un
+ pwd
+ echo running as: root in: /tmp/minirunner-home/jobs/d15-scripted/workspace
running as: root in: /tmp/minirunner-home/jobs/d15-scripted/workspace
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
```

**How to read this output:** it has no `[Pipeline] stage` line before `{ (Hello)` from the `pipeline` wrapper, and no `Declarative:` stages. In a real Jenkins a declarative pipeline adds extra stages of its own (such as `Declarative: Checkout SCM` and `Declarative: Post Actions`, the second of which you will see in [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)); a scripted one adds nothing you did not write.

**2. What really differs.** A table of the points an interviewer asks about:

| point | declarative | scripted |
|---|---|---|
| shape | fixed: `pipeline`, `agent`, `stages`, `steps`, `post`... | free: `node { ... }` and any Groovy |
| when a mistake is found | before the run (Jenkins parses the whole file first) | while the run reaches it |
| cleanup after failure | `post { always { ... } }` | you write `try { } finally { }` |
| conditions and loops | `when { }` and `parallel { }`; for anything else a `script { }` block | plain Groovy `if` and `for` |
| asking a person | `input { }` directive on a stage | the `input` step anywhere |
| readability for a new person | high | depends on the author |
| first line of the file | `pipeline {` | `node {` (or just steps) |

**3. The checker proves the "mistake is found before the run" claim, on the stand-in.** Jenkins' own declarative parser is what finds the mistakes in a real Jenkins. This repo's checker does the same job for a subset of the grammar. Here it is on three files with deliberate mistakes (kept in `learning/lint-bad/`, shown in full in [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)):

```
Jenkinsfile.bad1:1: ERROR: pipeline has no agent (use agent any, or agent none and an agent in each stage)
Jenkinsfile.bad1:3: ERROR: stage 'Build' needs exactly one of steps, stages, parallel or matrix (found 0)
Jenkinsfile.bad1:4: ERROR: 'sh' is not allowed inside a stage
Jenkinsfile.bad1:6: ERROR: stage name 'Build' is used twice among the same siblings
Jenkinsfile.bad1:7: ERROR: steps block is empty (a stage needs at least one step)
Jenkinsfile.bad1:12: ERROR: 'alwayz' is not a post condition (allowed: aborted, always, changed, cleanup, failure, fixed, regression, success, unstable, unsuccessful)
Jenkinsfile.bad1:15: ERROR: two blocks on one line after 'always': Groovy reads them as one expression, put each on its own line
Jenkinsfile.bad1: FAILED (7 error(s), 0 warning(s), 1 stage(s))
Jenkinsfile.bad2:1: ERROR: the { opened here is never closed (reached the end of the file)
Jenkinsfile.bad2: FAILED (1 error(s), 0 warning(s), 0 stage(s))
Jenkinsfile.bad3:9: WARNING: double-quoted sh interpolates $REG in Groovy: a secret would be copied into the command line. Use single quotes so the shell expands it
Jenkinsfile.bad3: ok (0 error(s), 1 warning(s), 1 stage(s))
```

**How to read this output:**

- The first block is `Jenkinsfile.bad1`, which has several mistakes at once. Each line is `file:line: ERROR: what is wrong`. The first error says the pipeline has no `agent`; the next says the first stage has no `steps`/`stages`/`parallel` (it put `sh` directly in the stage, which is the most common beginner mistake), and the line after says `'sh' is not allowed inside a stage`; then a duplicate stage name; an empty `steps`; `alwayz`, which is not a post condition (the message lists the real ones); and, on the last line, two blocks written on one line.
- The last message is the interesting one. In Groovy, `always { ... } failure { ... }` on one line is read as one expression, `always({...}).failure({...})`, which fails when it runs. It was found while building the stand-in, where it crashed a real run with a null error, and the checker now reports it. Put every block on its own line.
- `Jenkinsfile.bad2` is a file that stops before its braces close; the message names the line where the unclosed `{` opened.
- `Jenkinsfile.bad3` has no structural error but gets a **warning** instead: a double-quoted `sh` string uses `${REG_PSW}`, a variable bound from a credential. [Section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) explains why that is a problem.
- The last line of each block counts errors, warnings and stages. The checker exits with status 1 when there is an error, so a Jenkins job could use it as a first quick stage.

**4. Declarative still allows scripting, in one place.** The `script { }` block inside `steps` accepts ordinary Groovy. This is the escape hatch the doc uses in [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure) (to decide by a parameter whether to fail). Keep these blocks short: a pipeline that is mostly `script` blocks has the drawbacks of both styles.

**5. Which to write.** Write declarative unless you have a reason not to. The reasons to use scripted are rare: logic that cannot be expressed with `when`, `parallel` and `matrix`, or an older job someone else wrote. A shared library ([section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)) is the usual place to hide the scripted part, so the Jenkinsfile stays declarative.

### Connecting back

The simple version said declarative is a form with fixed boxes and scripted is a blank page. The two files show the same job both ways; the table lists the trade; and the checker's output proves the claim that matters most: a fixed shape lets the mistake be found before anything runs.

---

## 3. pipeline, agent, stages and steps

### Simple version

Every declarative Jenkinsfile has the same skeleton. **`pipeline`** is the box around everything. **`agent`** says where it runs. **`stages`** holds the phases in order, each **`stage`** is one phase (build, test, package), and each stage has **`steps`**: the actual commands. After the stages, an optional **`post`** says what to do whatever happened.

### Real-life example

A factory line: the factory (`pipeline`), which hall it is in (`agent`), the stations in order (`stages`), and at each station the work done by hand (`steps`). At the end, a cleaning crew that runs whether the batch passed or not (`post`).

### Real-world use case

The first pipeline a team writes for a Python service has four stages, `Checkout`, `Lint`, `Test` and `Package`. When the `Test` stage turns red in the Jenkins page, everyone knows which phase failed without reading the log, and the stages that follow did not run. The running example below is exactly that for the Accounts API.

### Technical deep dive

![Anatomy of a declarative Jenkinsfile](../diagrams/doc15_anatomy.png)

**How to read this diagram:** the large purple box is `pipeline`. Inside it, the four blue boxes along the top are the directives that describe the run: `agent` (where), `environment` (variables and secrets), `options` and `parameters` (behaviour and inputs), `triggers` and `tools` (what starts it, which tool versions). The amber box `stages` holds three `stage` boxes in order; each has an optional grey `when` / `input` box (should this stage run, should a person approve) and a green `steps` box with the commands. The red box on the right is `post`, whose conditions (`always`, `success`, `failure`, `cleanup`) run after the stages. The note says `agent`, `when` and `post` may also sit inside one stage.

**1. The running example.** This is `j03-accounts`, a small CI pipeline for the Accounts API. It is the first of two pipelines for the same app: this one runs here, the full one is [doc 16 section 8](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line):

```
 1  // running example: a small CI pipeline for the Accounts API (the full one is doc 16)
 2  // the checkout stage copies files because there is no git server here
 3  pipeline {
 4      agent { label 'linux' }
 5      environment {
 6          APP_NAME = 'accounts-api'
 7          PYTHONDONTWRITEBYTECODE = '1'
 8      }
 9      stages {
10          stage('Checkout') {
11              steps {
12                  sh 'cp -r "$ACCOUNTS_SRC" .'
13                  sh 'cp -r "$TESTS_SRC" tests'
14                  sh 'ls'
15              }
16          }
17          stage('Lint') {
18              steps {
19                  sh 'python3 -m compileall -q app'
20              }
21          }
22          stage('Test') {
23              steps {
24                  sh 'PYTHONPATH=. python3 -m pytest -q -p no:cacheprovider tests --junitxml=report.xml'
25              }
26              post {
27                  always {
28                      junit 'report.xml'
29                  }
30              }
31          }
32          stage('Package') {
33              steps {
34                  sh 'tar -czf "$APP_NAME-$BUILD_NUMBER.tar.gz" app'
35                  archiveArtifacts artifacts: '*.tar.gz'
36              }
37          }
38      }
39      post {
40          success {
41              echo "build ${env.BUILD_NUMBER} of ${env.APP_NAME} is green"
42          }
43          failure {
44              echo "build ${env.BUILD_NUMBER} of ${env.APP_NAME} failed"
45          }
46      }
47  }
```

**What each part does:**

- Line 4, `agent { label 'linux' }`: run only on an agent that carries the label `linux` ([doc 14 section 3](14%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels) explained labels). If no such agent exists, the build waits in the queue, which is the failure described in [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures).
- Lines 5 to 8, `environment`: two variables every `sh` in the pipeline can read as `$APP_NAME` ([section 6](15%20the%20jenkinsfile_2.md#6-environment-parameters-and-options)).
- Lines 10 to 16, stage `Checkout`: here three `sh` steps copy the app and its tests into the workspace. In a real Jenkins this stage is `checkout scm` or happens automatically; the stand-in has no git server, so `cp` stands in for it, and the doc 16 pipeline uses the real thing.
- Lines 17 to 21, `Lint`: `python3 -m compileall` fails if any file has a syntax error, the smallest useful check.
- Lines 22 to 31, `Test`: runs pytest and writes `report.xml`. The `post { always { junit ... } }` inside the stage reads that file so Jenkins can show test results even when a test failed ([section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)).
- Lines 32 to 37, `Package`: makes a tarball named with the build number, then `archiveArtifacts` keeps it with the build.
- Lines 39 to 46, the closing `post`: one message on success and one on failure.

The test file the `Test` stage runs, `learning/j03-accounts/tests/test_inmemory.py` (three real tests of the in-memory repository of the Accounts API, the class of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)'s app that keeps accounts in a python dict instead of PostgreSQL):

```
 1  import asyncio
 2
 3  from app.repositories.in_memory import InMemoryAccountRepository
 4
 5
 6  def test_add_then_get():
 7      repo = InMemoryAccountRepository()
 8      made = asyncio.run(repo.add("ani", 10.0))
 9      found = asyncio.run(repo.get(made.id))
10      assert found.holder == "ani"
11      assert found.balance == 10.0
12
13
14  def test_list_respects_skip_and_limit():
15      repo = InMemoryAccountRepository()
16      for name in ["a", "b", "c"]:
17          asyncio.run(repo.add(name, 1.0))
18      page = asyncio.run(repo.list(skip=1, limit=1))
19      assert [a.holder for a in page] == ["b"]
20
21
22  def test_update_balance_missing_account_returns_none():
23      repo = InMemoryAccountRepository()
24      assert asyncio.run(repo.update_balance(99, 5.0)) is None
```

**What each part does:**

- Line 1 and 3: `asyncio` runs the async repository methods from a plain test function, and the repository class is imported from the app's `app.repositories.in_memory` module (the pipeline copies the app into the workspace and puts `.` on the Python path, line 24 of the Jenkinsfile).
- Lines 6 to 11, `test_add_then_get`: add an account for `ani` with balance 10.0, read it back by id, and check the holder and the balance.
- Lines 14 to 19, `test_list_respects_skip_and_limit`: add three accounts `a`, `b`, `c`, ask for one account after skipping one, and expect the holder `b`.
- Lines 22 to 24, `test_update_balance_missing_account_returns_none`: updating an account that does not exist must return `None`, not raise.

The stand-in run, on a machine with `ACCOUNTS_SRC` and `TESTS_SRC` pointing at copies of the app and its tests:

```
[minirunner] STAND-IN, not Jenkins. job=d15-accounts build=#1 workspace=/tmp/minirunner-home/jobs/d15-accounts/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent (label linux) in /tmp/minirunner-home/jobs/d15-accounts/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Checkout)
[Pipeline] sh
+ cp -r /tmp/d15-src/app .
[Pipeline] sh
+ cp -r /tmp/d15-src/tests tests
[Pipeline] sh
+ ls
app
tests
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Lint)
[Pipeline] sh
+ python3 -m compileall -q app
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Test)
[Pipeline] sh
+ PYTHONPATH=. python3 -m pytest -q -p no:cacheprovider tests --junitxml=report.xml
...                                                                      [100%]
3 passed in 0.02s
[Pipeline] junit
Recording test results
[minirunner] 3 test(s), 0 failed
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Package)
[Pipeline] sh
+ tar -czf accounts-api-1.tar.gz app
[Pipeline] archiveArtifacts
Archiving artifacts
[minirunner] archived 1 file(s) to /tmp/minirunner-home/jobs/d15-accounts/builds/1/archive
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] echo
build 1 of accounts-api is green
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- `Running on stand-in-agent (label linux) in ...`: the label of the `agent` line is shown. The stand-in has one agent and accepts any label; a real Jenkins would have matched `linux` against its nodes.
- The `Checkout` stage runs three `sh` steps; the `+ cp -r ...` lines are the commands, and `ls` prints `app` and `tests`: the workspace now holds the code. These are real commands on real files.
- `Lint` has no output: `compileall -q` is silent when every file compiles, and the step exits 0. Silence is success here.
- `Test` shows pytest's real output: three dots (three tests passed) and `3 passed`. Then `[Pipeline] junit` and `[minirunner] 3 test(s), 0 failed` is the stand-in reading `report.xml` ([section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)).
- `Package` makes `accounts-api-1.tar.gz` (the 1 is the build number) and archives it. The last stage, `Declarative: Post Actions`, ran the `success` block: `build 1 of accounts-api is green`. The failure block did not run.

What the job left behind in its folder (the stand-in's own "Jenkins home" for this job, a small imitation of [the layout in doc 14](14%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)):

```
./builds/1/archive/accounts-api-1.tar.gz
./lastResult
./nextBuildNumber
./workspace/accounts-api-1.tar.gz
./workspace/report.xml
```

**How to read this output:** `nextBuildNumber` is the counter that made the `1` in the tarball name (a real Jenkins keeps the same file per job); `lastResult` is what the stand-in uses to decide `changed` and `fixed` in [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure); `workspace/report.xml` is the test report and the tarball is in the workspace; `builds/1/archive/` is the copy `archiveArtifacts` made, kept with build 1 even after the workspace is wiped; the `workspace@tmp` folder is where the stand-in keeps the temporary shell scripts (a real Jenkins also keeps `workspace@tmp` beside the workspace).

**2. The `agent` choices.** The `agent` line decides where the stages run:

| agent line | meaning | typical use |
|---|---|---|
| `agent any` | any free agent (or the built-in node if allowed) | tiny pipelines, learning |
| `agent none` | no agent for the whole pipeline; every stage must choose its own | a pipeline whose first stage waits for a person (an `input`) and should not hold an executor |
| `agent { label 'linux' }` | only an agent that has this label | builds that need a tool installed on certain machines |
| `agent { docker { image 'python:3.13-slim' } }` | start this image as a container on an agent and run the steps inside it | builds that must not depend on what is installed on the agent; the tools come from the image |
| `agent { dockerfile true }` | build the `Dockerfile` in the repository and run inside the result | the build environment is itself versioned with the code |

`agent { docker ... }` needs Docker on the agent and the Docker Pipeline plugin ([doc 14 section 4](14%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)); the stand-in cannot start containers, so it prints `[minirunner] image ... is NOT started, host shell used`. The image would be run exactly as [doc 01](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time) runs any image, and `python:3.13-slim` is the real equivalent of the stand-in base image [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) used. How the container and the workspace share files is explained in the Docker Pipeline plugin documentation; it was not fetched or run for this doc, so this doc does not describe it.

**3. `stages` and `stage`.** Stages run **in order, one after another**; if one fails, the later ones are skipped (the log says so, as [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) shows). A stage must contain exactly one of `steps`, `stages` (nested stages), `parallel` ([section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)) or `matrix`. Stage names must be unique among their siblings (the real-world files in the table below reuse a name inside different parallel branches, which is allowed; this is why the checker compares siblings, not the whole file).

**4. `steps`.** A step is one action the pipeline can do (`sh`, `echo`, `archiveArtifacts`...). Steps are not Groovy methods you invent; they come from Jenkins and its plugins, which is why a step that is not installed fails with "No such DSL method" ([section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)). [Section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools) lists the everyday ones.

**5. A real Jenkinsfile found on this machine.** Two Jenkinsfiles written by other people happen to sit inside the `node_modules` of this machine's JavaScript tools (the packages `sshpk` and `asn1`). They are not part of this series, but they are real, so the checker was run on them:

```
/opt/npm-tools/node_modules/sshpk/Jenkinsfile: ok (0 error(s), 0 warning(s), 6 stage(s))
/opt/npm-tools/node_modules/asn1/Jenkinsfile: ok (0 error(s), 0 warning(s), 5 stage(s))
```

**How to read this output:** both files are accepted. The warning line, if shown, says why the checker did not judge something rather than failing it. These files use `agent none` with a per-stage `agent`, `parallel` with nested `stages` inside each branch, a shared library line `@Library('jenkins-joylib@v1.0.8') _` and a `post { always { ... } }`, so one run of the checker has covered most of the skeleton of this section on a file nobody wrote for this doc. (A first version of the checker rejected them for reusing the stage name `check` in different parallel branches; that was the checker's mistake, which is why it now compares names only among siblings.)

**6. Checking the example against the skeleton.** The checker on the running example and four others:

```
j01-hello/Jenkinsfile: ok (0 error(s), 0 warning(s), 1 stage(s))
j03-accounts/Jenkinsfile: ok (0 error(s), 0 warning(s), 4 stage(s))
j05-envparams/Jenkinsfile: ok (0 error(s), 0 warning(s), 3 stage(s))
j06-flow/Jenkinsfile: ok (0 error(s), 0 warning(s), 7 stage(s))
j07-creds/Jenkinsfile: ok (0 error(s), 0 warning(s), 3 stage(s))
```

**How to read this output:** each file is `ok` with its count of stages (`j03-accounts` has 4: Checkout, Lint, Test, Package; `j06-flow` has 7 because its three parallel branches are counted). Nothing was run by this check: it only says the shape is right.

### Connecting back

The simple version listed the skeleton: `pipeline`, `agent`, `stages`, `stage`, `steps`, `post`. The anatomy diagram draws it, `j03-accounts` is one real file built from exactly those parts, and its run shows each part doing its job: the `agent` label printed, the stages in order, the `post` block chosen by the result. [section 1](#1-what-doc-15-adds-and-where-it-lives-the-folder-after-doc-15) lists where the file lives, and [section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools) opens up what goes inside `steps`.
