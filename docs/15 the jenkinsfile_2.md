# 15 — The Jenkinsfile, part 2 of 5: the everyday steps, `post`, and `environment`, `parameters` and `options`

Part 1 explained the two styles and the skeleton (`pipeline`, `agent`, `stages`, `steps`, [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps)). This part fills the boxes: the steps used every day ([section 4](#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)), the `post` section that runs after the stages ([section 5](#5-post-always-success-and-failure)), and the three directives that shape a run: `environment`, `parameters` and `options` ([section 6](#6-environment-parameters-and-options)). As in part 1, every log in this part was printed by the stand-in runner described in [section 11](15%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc) (it runs every `sh` command for real; it is **not Jenkins**), and every statement about what **Jenkins** does comes from the Jenkins documentation and is marked with its source in [section 12](15%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured).

**Common questions about this part, and where each one is answered:**

- What do `sh`, `echo`, `dir`, `writeFile`, `stash`, `unstash`, `archiveArtifacts` and `junit` do? → [section 4](#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)
- What is the difference between `stash` and `archiveArtifacts`? → [section 4](#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)
- How do I get the output or the exit code of a shell command into the pipeline? → [section 4](#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)
- What does the `tools` directive do, and what is the `triggers` directive for? → [section 4](#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)
- Which `post` conditions exist, and in what order do they run? → [section 5](#5-post-always-success-and-failure)
- What is the difference between `always`, `success`, `failure`, `changed`, `fixed`, `regression` and `cleanup`? → [section 5](#5-post-always-success-and-failure)
- How do `environment`, `parameters` and `params.X` differ? → [section 6](#6-environment-parameters-and-options)
- What do `timeout`, `retry`, `timestamps` and `disableConcurrentBuilds` do? → [section 6](#6-environment-parameters-and-options)

---

## 4. The everyday steps: sh, stash, archiveArtifacts, junit and tools

### Simple version

A **step** is one thing the pipeline does: run a shell command (`sh`), print a line (`echo`), save a file for later (`stash` and `archiveArtifacts`), read test results (`junit`), change folder (`dir`). Steps are the verbs of a Jenkinsfile. Two directives sit next to them: `tools` (which versions of Maven, Gradle or Java to use) and `triggers` (what starts the build).

### Real-life example

A recipe's verbs: chop, boil, stir, taste. `sh` is "do this on the stove" and tells you if it burnt (an exit code). `stash` is "put the sauce in a box and carry it to the next kitchen"; `archiveArtifacts` is "keep a photo of the finished dish in the album for ever". `junit` is the taster writing down which dishes failed.

### Real-world use case

In the Accounts API pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#11-the-full-jenkinsfile-line-by-line) the verbs are: `sh` to run `pytest` and `docker build`; `junit` to publish the test report so the Jenkins page shows which tests failed; `archiveArtifacts` to keep the wheel and the report with the build; `stash` to hand the built files from a stage on one agent to a stage on another.

### Technical deep dive

**1. The steps of this section in one file.** This is `learning/j11-steps/Jenkinsfile`:

```
 1  // the everyday steps: sh with a result, writeFile, stash and unstash, junit, archiveArtifacts, dir
 2  pipeline {
 3      agent any
 4      stages {
 5          stage('Build') {
 6              steps {
 7                  sh 'mkdir -p dist && echo "build $BUILD_NUMBER" > dist/app.txt'
 8                  stash name: 'built', includes: 'dist/**'
 9              }
10          }
11          stage('Capture results') {
12              steps {
13                  script {
14                      def who = sh(script: 'id -un', returnStdout: true).trim()
15                      def code = sh(script: 'grep -q nothing-here dist/app.txt', returnStatus: true)
16                      echo "returnStdout gave: [${who}], returnStatus gave: ${code}"
17                  }
18              }
19          }
20          stage('Test') {
21              steps {
22                  dir('elsewhere') {
23                      unstash 'built'
24                      sh 'pwd; ls -R .'
25                  }
26                  writeFile file: 'results.xml', text: '''<testsuite name="demo" tests="3" failures="1">
27    <testcase name="a"/><testcase name="b"/><testcase name="c"><failure message="boom"/></testcase>
28  </testsuite>'''
29                  junit 'results.xml'
30              }
31          }
32          stage('Keep') {
33              steps {
34                  archiveArtifacts artifacts: 'dist/*.txt', fingerprint: true
35              }
36          }
37      }
38  }
```

**What each line does:**

- Line 1 is a comment listing the steps used. Lines 2 and 3 are the usual `pipeline` and `agent any`; line 4 opens `stages`.
- Lines 5 to 10, stage `Build`: line 7 makes a `dist` folder and writes a file `dist/app.txt` that contains the build number (`$BUILD_NUMBER` is an environment variable Jenkins sets, expanded by the shell because the string is in single quotes). Line 8, `stash name: 'built', includes: 'dist/**'`, saves every file under `dist` under the name `built`, **for use later in the same run**.
- Lines 11 to 19, stage `Capture results`: a `script { }` block (the escape hatch of [section 2](15%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines)) holds ordinary Groovy. Line 14 runs `id -un` with `returnStdout: true`, which makes `sh` **return the text the command printed** instead of printing it, and `.trim()` removes the trailing newline. Line 15 runs `grep -q nothing-here dist/app.txt` with `returnStatus: true`, which makes `sh` **return the exit code** instead of failing the stage when the code is not 0. Line 16 prints both.
- Lines 20 to 31, stage `Test`: `dir('elsewhere') { ... }` changes the folder for the steps inside it (line 22); `unstash 'built'` restores the saved files there (line 23); `pwd; ls -R .` shows where we are and what arrived (line 24). Lines 26 to 28 write a small test report, `results.xml`, with three test cases of which one fails, and line 29 reads it with `junit`.
- Lines 32 to 36, stage `Keep`: `archiveArtifacts artifacts: 'dist/*.txt', fingerprint: true` keeps the matching files with the build (the option `fingerprint: true` makes Jenkins record a checksum so it can tell which builds used the same file).

The stand-in run:

```
[minirunner] STAND-IN, not Jenkins. job=d15-steps build=#1 workspace=/tmp/minirunner-home/jobs/d15-steps/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-steps/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Build)
[Pipeline] sh
+ mkdir -p dist
+ echo build 1
[Pipeline] stash
Stashed 1 file(s)
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Capture results)
[Pipeline] sh
+ id -un
[Pipeline] sh
+ grep -q nothing-here dist/app.txt
[Pipeline] echo
returnStdout gave: [root], returnStatus gave: 1
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Test)
[Pipeline] dir
[Pipeline] unstash
[Pipeline] sh
+ pwd
/tmp/minirunner-home/jobs/d15-steps/workspace/elsewhere
+ ls -R .
.:
dist

./dist:
app.txt
[Pipeline] writeFile
[Pipeline] junit
Recording test results
[minirunner] 3 test(s), 1 failed -> build marked UNSTABLE
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Keep)
[Pipeline] archiveArtifacts
Archiving artifacts
[minirunner] archived 1 file(s) to /tmp/minirunner-home/jobs/d15-steps/builds/1/archive
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: UNSTABLE
```

**How to read this output:**

- `[Pipeline] sh` then `+ mkdir -p dist` and `+ echo build 1`: the two commands of line 7 (the `+` lines are printed by `sh -x`, so every command shows before it runs). `[Pipeline] stash` and `Stashed 1 file(s)`: the stand-in's version of the stash message.
- Stage `Capture results`: `+ id -un` and `+ grep -q nothing-here dist/app.txt` appear with **no output below them**: with `returnStdout` the output went into the variable, and with `returnStatus` the `grep` found nothing and gave code 1, but the stage did not fail. The `echo` shows the two results: `returnStdout gave: [root]` (the user on this machine) and `returnStatus gave: 1`.
- Stage `Test`: `[Pipeline] dir` and `[Pipeline] unstash`; `pwd` prints `.../workspace/elsewhere` (the folder changed) and `ls -R .` shows `dist/app.txt` arrived there. `[Pipeline] junit` then `Recording test results` and the stand-in's note `3 test(s), 1 failed -> build marked UNSTABLE`. Jenkins' own `junit` step is built around the same idea (failed tests make the build **unstable**, not failed: yellow, not red; not run here), and here the numbers come from the stand-in reading the XML.
- Stage `Keep`: `archiveArtifacts` copied the file to the build's archive folder, as [doc 14 section 4](14%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace) describes (`builds/1/archive/`).
- `Finished: UNSTABLE` is the result: no step failed, but a test did.

**2. The steps table.** What an interviewer expects you to know, with what ran above:

| step | what it does | notes |
|---|---|---|
| `sh 'cmd'` | run a shell command on the agent; fails the stage if the exit code is not 0 | `returnStdout: true` returns the output, `returnStatus: true` returns the code; Jenkins runs the script with `-x`, hence the `+` lines |
| `bat 'cmd'` | the same on a Windows agent | the stand-in refuses it: it only has `sh` |
| `echo 'text'` | print a line to the console log | |
| `error 'text'` | fail the build with a message | |
| `unstable 'text'` | mark the build unstable and go on | used in [section 5](#5-post-always-success-and-failure) |
| `sleep 5` | wait | |
| `dir('x') { }` | run the steps inside in folder `x` | |
| `writeFile`, `readFile`, `fileExists` | create, read and test files in the workspace | |
| `stash` / `unstash` | save files by name and restore them later **in the same build** | moves files between stages and between agents; gone when the build ends |
| `archiveArtifacts` | keep files with the build after it ends | `fingerprint: true` records checksums; `allowEmptyArchive` stops an empty match from failing |
| `junit 'report.xml'` | read test reports in JUnit XML and show results | failed tests make the build unstable |
| `retry(3) { }` | run the inside again up to 3 times if it fails | see [section 6](#6-environment-parameters-and-options) and [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) |
| `script { }` | ordinary Groovy inside a declarative stage | keep it short |
| `withEnv([...]) { }` | set environment variables for a block | |
| `withCredentials([...]) { }` | bind credentials for a block | [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) |

**3. `stash` against `archiveArtifacts`: the interview question.** Both save files, but for different readers. `stash` keeps files **for the rest of this build**, so a later stage (possibly on another agent) can `unstash` them; it disappears when the build finishes. `archiveArtifacts` keeps files **after the build**, with the build record, so a person (or another job) can download them later. A built image or a wheel that others need goes to an artifact repository ([doc 18](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md)), because the controller's disk is not a place to keep large files for ever.

**4. A step that does not exist.** Steps come from Jenkins and its plugins, not from Groovy; a step whose plugin is not installed fails with "No such DSL method" ([section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) shows the failure and the stand-in's imitation).

**5. The `tools` and `triggers` directives.** Two directives that are not steps but belong in the same file. `tools` asks Jenkins to put a configured tool on the PATH; the Pipeline Syntax page lists `maven`, `jdk` and `gradle`, says the name must match a tool configured under Manage Jenkins, and says `tools` is ignored with `agent none`. `triggers` declares what starts the build (`cron`, `pollSCM`, `upstream`; [doc 14 section 5](14%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)). This is `learning/j12-tools-triggers/Jenkinsfile`:

```
 1  // tools and triggers: which tool versions to use, and what starts the build
 2  pipeline {
 3      agent any
 4      tools {
 5          maven 'apache-maven-3.0.1'
 6      }
 7      triggers {
 8          cron('H */4 * * 1-5')
 9          pollSCM('H/5 * * * *')
10      }
11      stages {
12          stage('Build') {
13              steps {
14                  sh 'mvn -version | head -1'
15              }
16          }
17      }
18  }
```

**What each line does:**

- Lines 4 to 6: `tools { maven 'apache-maven-3.0.1' }` asks for the Maven installation that an administrator named `apache-maven-3.0.1` in Jenkins (the example name is from the documentation).
- Lines 7 to 10: `triggers { cron('H */4 * * 1-5') pollSCM('H/5 * * * *') }` starts the job every 4 hours on weekdays at a hashed minute, and also checks the repository every 5 minutes ([doc 14](14%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) explains the five fields and the `H`).
- Lines 11 to 17: one stage that runs `mvn -version | head -1`.

```
[minirunner] STAND-IN, not Jenkins. job=d15-tools build=#1 workspace=/tmp/minirunner-home/jobs/d15-tools/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[minirunner] tools block ignored: nothing is installed or put on PATH by this stand-in, the machine PATH is used
[minirunner] triggers block ignored: this stand-in has no scheduler, a build is started by hand
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-tools/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Build)
[Pipeline] sh
+ head -1
+ mvn -version
Apache Maven 3.9.11 (3e54c93a704957b63ee3494413a2b544fd3d825b)
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:** the two `[minirunner]` lines say, in the stand-in's own words, that it **ignored** the `tools` block (nothing is installed or put on the PATH) and the `triggers` block (it has no scheduler). The Maven shown, `Apache Maven 3.9.11`, is the Maven already on this machine's PATH, not `apache-maven-3.0.1`. In real Jenkins the tool would have been installed or found by name and put on the PATH. This is a clear case of what a stand-in cannot prove: the file is valid and the stage runs, but **nothing here shows Jenkins selecting a tool version**.

### Connecting back

The simple version said "steps are the verbs: run a command, save a file, read test results". The file uses seven of them in one run, and the log shows each: the `+` lines of `sh`, the two ways of getting a result back from `sh`, `unstash` putting files in another folder, `junit` marking the build unstable, `archiveArtifacts` keeping a file. The `tools` and `triggers` run is the honest counter-example: the stand-in ignores both, and says so. [section 5](#5-post-always-success-and-failure) covers what runs after the stages, whatever happened.

---

## 5. post: always, success and failure

### Simple version

`post` is the **"afterwards" box**: things to do when the stages are over, written once, in one place. Some run **always** (clean the table), some only on **success** (send a thank-you), some only on **failure** (call for help). There are ten conditions, and they run in a fixed order.

### Real-life example

After a dinner party the host does a list of jobs: always switch off the oven; if the meal was a success, post a photo; if the cake burnt, write down what went wrong; if this meal was worse than last week's, tell the chef; and last of all, put the key under the mat. The list is written once, and the host does the right items depending on how the evening went.

### Real-world use case

The pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#11-the-full-jenkinsfile-line-by-line) uses `post { always { ... } }` to publish test results and remove the temporary containers even when the tests failed, and `post { failure { ... } }` to tell the team. A team that keeps old workspaces on its agents adds `post { cleanup { ... } }` to wipe the workspace after everything else is done.

### Technical deep dive

![The post conditions and their order](../diagrams/doc15_post_order.png)

**How to read this diagram:** the ten grey boxes across the top are the conditions in the order Jenkins evaluates them (1 `always`, 2 `changed`, 3 `fixed`, 4 `regression`, 5 `aborted`, 6 `failure`, 7 `success`, 8 `unstable`, 9 `unsuccessful`, 10 `cleanup`). Each row underneath is one kind of build and shows which conditions fire for it (green `run`, grey `-`). In the top row, a success after a failure fires `always`, `changed`, `fixed`, `success` and `cleanup`. In the second row, a failure after a success fires `always`, `changed`, `regression`, `failure`, `unsuccessful` and `cleanup`. The third row is an unstable build after a success. The last row is a success after a success: only `always`, `success` and `cleanup`, because nothing changed. The note says `cleanup` always runs last and `unsuccessful` means anything but green.

**1. The conditions, from the documentation.** The Pipeline Syntax page lists these in this order: `always`, `changed`, `fixed`, `regression`, `aborted`, `failure`, `success`, `unstable`, `unsuccessful`, `cleanup`, and says the condition blocks run in the order shown. It says `cleanup` runs after every other condition has been evaluated, whatever the status.

| condition | runs when |
|---|---|
| `always` | every time |
| `changed` | the result differs from the previous build |
| `fixed` | this build is good and the previous one was not (failed or unstable) |
| `regression` | this build is worse than the previous one |
| `aborted` | the build was aborted (a person, a timeout, an `input` abort) |
| `failure` | the build failed |
| `success` | the build succeeded |
| `unstable` | tests failed, or `unstable()` was called |
| `unsuccessful` | anything other than success |
| `cleanup` | last, after all the others, whatever the status |

(The meanings of `fixed`, `regression` and `changed` are the ones the stand-in implements; a build is compared with the **previous** build of the same job, so the first build of a job has no `changed`.)

**2. One file that has every condition.** This is `learning/j04-post/Jenkinsfile`; it takes a choice parameter that decides how the build ends:

```
 1  // every post condition, so the order they run in can be read from the log
 2  pipeline {
 3      agent any
 4      parameters {
 5          choice(name: 'OUTCOME', choices: ['success', 'fail', 'unstable'], description: 'what the build should do')
 6      }
 7      stages {
 8          stage('Work') {
 9              steps {
10                  echo "asked for: ${params.OUTCOME}"
11                  script {
12                      if (params.OUTCOME == 'fail') {
13                          sh 'exit 3'
14                      }
15                      if (params.OUTCOME == 'unstable') {
16                          unstable('pretend a test failed')
17                      }
18                  }
19              }
20          }
21      }
22      post {
23          always {
24              echo 'post always: runs every time'
25          }
26          changed {
27              echo 'post changed: the result differs from the previous build'
28          }
29          fixed {
30              echo 'post fixed: this build is good and the previous one was not'
31          }
32          regression {
33              echo 'post regression: this build is worse than the previous one'
34          }
35          success {
36              echo 'post success'
37          }
38          unstable {
39              echo 'post unstable'
40          }
41          failure {
42              echo 'post failure'
43          }
44          unsuccessful {
45              echo 'post unsuccessful: not green'
46          }
47          cleanup {
48              echo 'post cleanup: runs last, after all the others'
49          }
50      }
51  }
```

**What each line does:**

- Lines 1 to 3: a comment, `pipeline`, `agent any`.
- Lines 4 to 6: a **parameter** `OUTCOME` of type `choice`, with the three choices `success`, `fail`, `unstable` ([section 6](#6-environment-parameters-and-options) explains parameters). The first choice is the default.
- Lines 7 to 21: one stage `Work`. Line 10 prints the choice. Inside `script { }`: if the choice is `fail`, `sh 'exit 3'` makes the stage fail with code 3 (line 13); if it is `unstable`, `unstable('pretend a test failed')` marks the build unstable and carries on (line 16).
- Lines 22 to 50: the `post` section with **nine** blocks, one for every condition except `aborted`, each block on its own lines (blocks written on one line fail, [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) point 3). Every block just prints which condition it is, so the order in the log is the order they ran. The last block is `cleanup` (lines 47 to 49).

The same job was run four times, in this order, so the "previous build" differs each time: a success (build 1), a failure (build 2), a success (build 3), an unstable (build 4).

Build 1, success, no previous build:

```
[minirunner] STAND-IN, not Jenkins. job=d15-post build=#1 workspace=/tmp/minirunner-home/jobs/d15-post/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-post/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Work)
[Pipeline] echo
asked for: success
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] echo
post always: runs every time
[Pipeline] echo
post success
[Pipeline] echo
post cleanup: runs last, after all the others
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:** after the stage `Work`, a stage named `Declarative: Post Actions` appears: a declarative pipeline makes it by itself ([section 2](15%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines)). Three blocks ran, in this order: `always`, `success`, `cleanup`. `changed`, `fixed` and `regression` did **not** run: there was no earlier build to compare with. The result is `SUCCESS`.

Build 2, failure after a success:

```
[minirunner] STAND-IN, not Jenkins. job=d15-post build=#2 workspace=/tmp/minirunner-home/jobs/d15-post/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-post/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Work)
[Pipeline] echo
asked for: fail
[Pipeline] sh
+ exit 3
ERROR: script returned exit code 3
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] echo
post always: runs every time
[Pipeline] echo
post changed: the result differs from the previous build
[Pipeline] echo
post regression: this build is worse than the previous one
[Pipeline] echo
post failure
[Pipeline] echo
post unsuccessful: not green
[Pipeline] echo
post cleanup: runs last, after all the others
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:** `sh 'exit 3'` printed `+ exit 3` then `ERROR: script returned exit code 3`, and the stage failed. The `post` stage then ran `always`, `changed` (the result differs from build 1), `regression` (worse than the previous build), `failure`, `unsuccessful` and `cleanup`, in that order. `success` did not run. This is the order to remember: `always` first, `cleanup` last.

Build 3, success after a failure:

```
[minirunner] STAND-IN, not Jenkins. job=d15-post build=#3 workspace=/tmp/minirunner-home/jobs/d15-post/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-post/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Work)
[Pipeline] echo
asked for: success
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] echo
post always: runs every time
[Pipeline] echo
post changed: the result differs from the previous build
[Pipeline] echo
post fixed: this build is good and the previous one was not
[Pipeline] echo
post success
[Pipeline] echo
post cleanup: runs last, after all the others
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:** `always`, `changed`, `fixed` (good, and the previous one was not), `success`, `cleanup`. Neither `regression` nor `failure` ran.

Build 4, unstable after a success:

```
[minirunner] STAND-IN, not Jenkins. job=d15-post build=#4 workspace=/tmp/minirunner-home/jobs/d15-post/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-post/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Work)
[Pipeline] echo
asked for: unstable
[Pipeline] unstable
WARNING: pretend a test failed
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] echo
post always: runs every time
[Pipeline] echo
post changed: the result differs from the previous build
[Pipeline] echo
post regression: this build is worse than the previous one
[Pipeline] echo
post unstable
[Pipeline] echo
post unsuccessful: not green
[Pipeline] echo
post cleanup: runs last, after all the others
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: UNSTABLE
```

**How to read this output:** `WARNING: pretend a test failed` is `unstable()`. The conditions that ran are `always`, `changed`, `regression`, `unstable`, `unsuccessful`, `cleanup`; `failure` did not run, because the build did not fail, and the result line says `Finished: UNSTABLE`. This is why `unsuccessful` exists: it catches both a failure and an unstable build with one block.

**3. `post` can sit in a stage too.** A `post` block inside a stage runs when that stage ends, before the next stage starts. The running example of [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps) uses this: `post { always { junit 'report.xml' } }` inside the `Test` stage, so the test report is read even when a test failed and the pipeline stops after the stage.

**4. What belongs in `post`, and what does not.** Put in `always`: publishing reports, stopping containers a stage started. In `failure`: telling people. In `cleanup`: deleting the workspace or temporary files, because it runs last and whatever happened. Do **not** put the deployment itself in `post { success }`: a failure in a `post` block is hard to read in the log, and the deploy is the main work of the pipeline, so it is a stage.

### Connecting back

The simple version said "post is the afterwards box with ten conditions in a fixed order". The diagram draws the order and which conditions fire for which result; the four runs prove it: build 1 fires three, build 2 six, build 3 five, build 4 six, with `always` first and `cleanup` last each time. The previous build matters for `changed`, `fixed` and `regression`: the stand-in keeps the last result in a file (`lastResult`, [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps)), a real Jenkins reads it from its build history. [section 6](#6-environment-parameters-and-options) now covers the directives the file just used: parameters, and the environment and options around them.

---

## 6. environment, parameters and options

### Simple version

Three directives give a pipeline its **settings**. **`environment`** sets variables that every step can read (a name, an image tag). **`parameters`** are questions asked when the build starts (which environment? a slow run?), with default answers, so the same Jenkinsfile can do different jobs. **`options`** are rules about the run itself: stop after 4 minutes (`timeout`), try again once (`retry`), put the time in front of each log line (`timestamps`), and do not run two builds of this job at once (`disableConcurrentBuilds`).

### Real-life example

A recipe card with a header: "Oven: 180 degrees" is `environment`. "How many people? (default 4)" is `parameters`: the cook answers before starting. "Stop and throw it away after 40 minutes" is `timeout`; "if the soufflé falls, try once more" is `retry`; "write the clock time next to each step" is `timestamps`; "only one cook in the kitchen at a time" is `disableConcurrentBuilds`.

### Real-world use case

The same Jenkinsfile deploys the Accounts API to `accounts-dev` by default, and to `accounts-prod` when someone starts it with the parameter `TARGET=prod` (the second deployment is guarded by an `input`, [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)). `timeout` makes sure a hung deploy does not hold an agent for ever. `buildDiscarder` keeps only the last ten builds so the controller's disk does not fill up.

### Technical deep dive

**1. One file with all three.** This is `learning/j05-envparams/Jenkinsfile`:

```
 1  // environment, parameters and options in one file
 2  pipeline {
 3      agent any
 4      options {
 5          timestamps()
 6          timeout(time: 4, unit: 'SECONDS')
 7          retry(1)
 8          disableConcurrentBuilds()
 9          buildDiscarder(logRotator(numToKeepStr: '10'))
10      }
11      parameters {
12          string(name: 'TARGET', defaultValue: 'dev', description: 'where to deploy')
13          booleanParam(name: 'SLOW', defaultValue: false, description: 'sleep longer than the timeout')
14      }
15      environment {
16          APP_NAME = 'accounts-api'
17          IMAGE = "registry.example.com/${APP_NAME}:${env.BUILD_NUMBER}"
18      }
19      stages {
20          stage('Show') {
21              environment {
22                  STAGE_ONLY = 'visible only in this stage'
23              }
24              steps {
25                  sh 'echo "app=$APP_NAME image=$IMAGE"'
26                  sh 'echo "target=$TARGET stage_only=$STAGE_ONLY"'
27                  echo "params.TARGET = ${params.TARGET}, SLOW = ${params.SLOW}"
28              }
29          }
30          stage('Check scope') {
31              steps {
32                  sh 'echo "stage_only here is: [${STAGE_ONLY:-empty}]"'
33              }
34          }
35          stage('Maybe slow') {
36              steps {
37                  script {
38                      if (params.SLOW) {
39                          sh 'sleep 30'
40                      }
41                  }
42                  echo 'finished in time'
43              }
44          }
45      }
46  }
```

**What each line does:**

- Lines 4 to 10, `options`: `timestamps()` puts the time in front of each log line; `timeout(time: 4, unit: 'SECONDS')` aborts the build after 4 seconds (a real pipeline would use minutes; seconds make the demonstration short); `retry(1)` is the retry option (with 1 it tries once and does not repeat: `retry(3)` would try up to three times); `disableConcurrentBuilds()` queues a second build of the same job until the first ends; `buildDiscarder(logRotator(numToKeepStr: '10'))` keeps the records of the last ten builds. All of these are on the options list of the Pipeline Syntax page.
- Lines 11 to 14, `parameters`: `string(name: 'TARGET', defaultValue: 'dev', ...)` is a text question with default `dev`; `booleanParam(name: 'SLOW', defaultValue: false, ...)` is a yes/no question with default no. The page lists the types `string`, `text`, `booleanParam`, `choice` and `password`.
- Lines 15 to 18, `environment`: `APP_NAME` is a plain value; `IMAGE` is built with Groovy's `${...}` from `APP_NAME` and `env.BUILD_NUMBER`. These become environment variables for every `sh` (`$APP_NAME`, `$IMAGE`).
- Lines 20 to 29, stage `Show`: it has its own `environment` with `STAGE_ONLY` (lines 21 to 23), visible only in this stage. Line 25 prints the two variables with the shell; line 26 prints `TARGET` (a parameter, also exported as an environment variable) and `STAGE_ONLY`; line 27 uses Groovy: `${params.TARGET}` and `${params.SLOW}`.
- Lines 30 to 34, stage `Check scope`: prints `STAGE_ONLY` with a shell default, to show it is **empty** here.
- Lines 35 to 44, stage `Maybe slow`: if `params.SLOW` is true it sleeps 30 seconds, which is longer than the 4-second timeout.

Run 1, the defaults (with the stand-in's `--timestamps` flag; the option `timestamps()` is also in the file):

```
[minirunner] STAND-IN, not Jenkins. job=d15-env build=#1 workspace=/tmp/minirunner-home/jobs/d15-env/workspace
Started by minirunner
17:31:59  [Pipeline] Start of Pipeline
17:31:59  [Pipeline] node
17:31:59  Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-env/workspace
17:31:59  [Pipeline] {
17:31:59  [Pipeline] timeout
17:31:59  [Pipeline] retry
17:31:59  [Pipeline] stage
17:31:59  [Pipeline] { (Show)
17:31:59  [Pipeline] sh
17:31:59  + echo app=accounts-api image=registry.example.com/accounts-api:1
17:31:59  app=accounts-api image=registry.example.com/accounts-api:1
17:31:59  [Pipeline] sh
17:31:59  + echo target=dev stage_only=visible only in this stage
17:31:59  target=dev stage_only=visible only in this stage
17:31:59  [Pipeline] echo
17:31:59  params.TARGET = dev, SLOW = false
17:31:59  [Pipeline] }
17:31:59  [Pipeline] // stage
17:31:59  [Pipeline] stage
17:31:59  [Pipeline] { (Check scope)
17:31:59  [Pipeline] sh
17:31:59  + echo stage_only here is: [empty]
17:31:59  stage_only here is: [empty]
17:31:59  [Pipeline] }
17:31:59  [Pipeline] // stage
17:31:59  [Pipeline] stage
17:31:59  [Pipeline] { (Maybe slow)
17:31:59  [Pipeline] echo
17:31:59  finished in time
17:31:59  [Pipeline] }
17:31:59  [Pipeline] // stage
17:31:59  [Pipeline] }
17:31:59  [Pipeline] // node
17:31:59  [Pipeline] End of Pipeline
17:31:59  Finished: SUCCESS
```

**How to read this output:**

- Every line after `Started by minirunner` starts with a clock time, because this run was started with the stand-in's `--timestamps` flag (the file also has `timestamps()`). The two lines at the top, the stand-in's own banner and `Started by minirunner`, are printed before anything else and have no time.
- `[Pipeline] timeout` and `[Pipeline] retry` are the two option wrappers around the stages: Jenkins prints a marker for each wrapper step.
- Stage `Show`: `image=registry.example.com/accounts-api:1`: the `1` is the build number, put in by `${env.BUILD_NUMBER}` in the `environment` block. The second `sh` prints `target=dev` (the parameter's default, visible to the shell as an environment variable) and `stage_only=visible only in this stage`.
- `params.TARGET = dev, SLOW = false`: the Groovy way of reading parameters.
- Stage `Check scope`: `stage_only here is: [empty]`: **the stage-level variable did not leak** into the next stage. Stage `Maybe slow`: `finished in time`.

Run 2, with the parameter `TARGET=prod`:

```
[minirunner] STAND-IN, not Jenkins. job=d15-env build=#2 workspace=/tmp/minirunner-home/jobs/d15-env/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-env/workspace
[Pipeline] {
17:32:02  [Pipeline] timeout
17:32:02  [Pipeline] retry
17:32:02  [Pipeline] stage
17:32:02  [Pipeline] { (Show)
17:32:02  [Pipeline] sh
17:32:02  + echo app=accounts-api image=registry.example.com/accounts-api:2
17:32:02  app=accounts-api image=registry.example.com/accounts-api:2
17:32:02  [Pipeline] sh
17:32:02  + echo target=prod stage_only=visible only in this stage
17:32:02  target=prod stage_only=visible only in this stage
17:32:02  [Pipeline] echo
17:32:02  params.TARGET = prod, SLOW = false
17:32:02  [Pipeline] }
17:32:02  [Pipeline] // stage
17:32:02  [Pipeline] stage
17:32:02  [Pipeline] { (Check scope)
17:32:02  [Pipeline] sh
17:32:02  + echo stage_only here is: [empty]
17:32:02  stage_only here is: [empty]
17:32:02  [Pipeline] }
17:32:02  [Pipeline] // stage
17:32:02  [Pipeline] stage
17:32:02  [Pipeline] { (Maybe slow)
17:32:02  [Pipeline] echo
17:32:02  finished in time
17:32:02  [Pipeline] }
17:32:02  [Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:** only two things changed: `image=...:2` (build number 2) and `target=prod`, `params.TARGET = prod`. The file did not change: **the same Jenkinsfile did a different job because of a parameter**. (The first lines have no times here: the stand-in was started without `--timestamps` this time, and the option `timestamps()` turned times on only from the `[Pipeline] timeout` line.)

Run 3, with `SLOW=true`, which makes a step longer than the timeout:

```
[minirunner] STAND-IN, not Jenkins. job=d15-env build=#3 workspace=/tmp/minirunner-home/jobs/d15-env/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-env/workspace
[Pipeline] {
17:32:05  [Pipeline] timeout
17:32:05  [Pipeline] retry
17:32:05  [Pipeline] stage
17:32:05  [Pipeline] { (Show)
17:32:05  [Pipeline] sh
17:32:05  + echo app=accounts-api image=registry.example.com/accounts-api:3
17:32:05  app=accounts-api image=registry.example.com/accounts-api:3
17:32:05  [Pipeline] sh
17:32:05  + echo target=dev stage_only=visible only in this stage
17:32:05  target=dev stage_only=visible only in this stage
17:32:05  [Pipeline] echo
17:32:05  params.TARGET = dev, SLOW = true
17:32:05  [Pipeline] }
17:32:05  [Pipeline] // stage
17:32:05  [Pipeline] stage
17:32:05  [Pipeline] { (Check scope)
17:32:05  [Pipeline] sh
17:32:05  + echo stage_only here is: [empty]
17:32:05  stage_only here is: [empty]
17:32:05  [Pipeline] }
17:32:05  [Pipeline] // stage
17:32:05  [Pipeline] stage
17:32:05  [Pipeline] { (Maybe slow)
17:32:05  [Pipeline] sh
17:32:05  + sleep 30
17:32:09  Aborted: timeout
17:32:09  [Pipeline] }
17:32:09  [Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: ABORTED
```

**How to read this output:** stage `Maybe slow` runs `sleep 30`; the build was **aborted** after 4 seconds (the times on `+ sleep 30` and on `Aborted: timeout` are four seconds apart) with the line `Aborted: timeout`, and the result is `Finished: ABORTED`, not `FAILURE`. A timeout is an abort, which matters to `post`: `aborted` runs, `failure` does not ([section 5](#5-post-always-success-and-failure)). (A first version of the stand-in printed a java stack trace here, from a reader thread that was still reading when the process was killed; that was a bug of the stand-in, fixed in [section 11](15%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc), and not a behaviour of Jenkins.)

**2. Where each setting can live, and who wins.**

| directive | at pipeline level | at stage level | read in a step |
|---|---|---|---|
| `environment` | all stages | that stage only | `$NAME` in `sh`, `env.NAME` or `${NAME}` in Groovy |
| `parameters` | yes (only at pipeline level) | no | `params.NAME` in Groovy, and `$NAME` in `sh` (exported as an environment variable) |
| `options` | whole pipeline (`timeout`, `retry`, `timestamps`, `buildDiscarder`...) | some options only (for example `timeout`, `retry`, `timestamps`) | not read: they wrap the run |

**3. Single against double quotes, once more.** `echo "IMAGE=${IMAGE}"` is expanded by **Groovy** before the shell sees it; `sh 'echo $IMAGE'` is expanded by the **shell**. For values that are not secret both work. For secrets only the second is safe; [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) proves why.

**4. `options` worth knowing for the interview.** `timeout` keeps a stuck build from holding an agent; `retry` is for flaky steps (and a smell if used everywhere, [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)); `disableConcurrentBuilds` stops two deploys of the same job overlapping (the Pipeline Syntax page notes the `abortPrevious: true` form, which aborts the running build instead of queueing); `buildDiscarder` bounds the disk use of old builds; `timestamps` makes the log readable when a step is slow.

### Connecting back

The simple version said "environment is the settings every step can read; parameters are questions asked at the start; options are rules about the run". The three runs prove it: run 1 shows `environment` values (and a stage variable that does not leak), run 2 shows a parameter changing what the same file does, and run 3 shows `timeout` ending a slow step as `ABORTED`. [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input) (part 3) turns to `when`, `parallel` and `input`: deciding which stages run, and asking a person.
