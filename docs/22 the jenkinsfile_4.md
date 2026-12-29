# 22 — The Jenkinsfile, part 4 of 5: reading a console log, and shared libraries

Parts 1 to 3 wrote pipelines that work. This part is about the days they do not. First, how to **read a console log** and the failures that appear again and again, each one reproduced on purpose ([section 9](#9-reading-a-console-log-and-common-failures)). Second, how a team stops copying the same twenty lines into every Jenkinsfile: **shared libraries**, and **multibranch pipelines**, the job type that runs the Jenkinsfile of every branch ([section 10](#10-shared-libraries-and-multibranch-pipelines)). As before, every log was printed by the stand-in runner ([section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)), which is **not Jenkins**; every statement about what Jenkins does comes from its documentation ([section 12](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured) lists the pages).

**Common questions about this part, and where each one is answered:**

- A build is red. Where do I look first in the log? → [section 9](#9-reading-a-console-log-and-common-failures)
- What do "No such DSL method", "script returned exit code 127" and "No artifacts found" mean? → [section 9](#9-reading-a-console-log-and-common-failures)
- Why did my later stages say "skipped due to earlier failure(s)"? → [section 9](#9-reading-a-console-log-and-common-failures)
- Why does `always { } failure { }` on one line break the build? → [section 9](#9-reading-a-console-log-and-common-failures)
- What is a shared library, and what does `@Library('accounts-lib@v1.0') _` mean? → [section 10](#10-shared-libraries-and-multibranch-pipelines)
- What is a multibranch pipeline, and how does `BRANCH_NAME` get its value? → [section 10](#10-shared-libraries-and-multibranch-pipelines)

---

## 9. Reading a console log, and common failures

### Simple version

The console log is the diary of one build: every line says what Jenkins or a command did. When a build is red, you do not read the diary from the first page. You find the line that starts with **ERROR**, then read **upwards** to the command that ran just before it. That command, and its exit code, tell you what went wrong in nine cases out of ten.

### Real-life example

A smoke alarm goes off in a building. The security guard does not read the whole visitor book. He looks at the alarm panel (the red line: which floor), and then walks to that floor and looks at what was happening there just before (the lines above it). The panel says **where**; the room says **why**.

### Real-world use case

A developer pushes a change to the Accounts API and gets a red email. The email only says "build failed". She opens the console log, scrolls to the red `ERROR: script returned exit code 1`, reads the `+ python3 -m pytest -q tests` line above it, and sees a failing test name. Total time: one minute. Without the habit, she would read three hundred lines from the top. The same habit finds a missing tool on a new agent, a typo in a credential id and a step whose plugin is not installed: the ERROR line differs, the method is the same.

### Technical deep dive

![how to read a console log](../diagrams/doc22_log_anatomy.png)

**How to read this diagram:** every row is one line of a log on the left, with its meaning on the right of an arrow. Blue rows are the start (who started the build, which agent and workspace). Amber rows are stage markers: `[Pipeline] { (Test)` opens a stage and `[Pipeline] // stage` closes it. The green row is a command printed by `sh -x` with a `+` in front. The grey rows are the command's own output and the "skipped" line. The two red rows are the failure (`ERROR: script returned exit code 1`) and the result (`Finished: FAILURE`). The note at the bottom is the rule: find the ERROR line first, then read upward to the `+` line that ran just before it.

**1. Anatomy, on the most common failure: a tool that is not installed.** A pipeline that runs `terraform version` on an agent that has no Terraform. This is `learning/j09-failures/missing-tool.groovy`:

```
 1  pipeline {
 2      agent any
 3      stages {
 4          stage('Build') {
 5              steps {
 6                  sh 'terraform version'
 7              }
 8          }
 9      }
10  }
```

**What each line does:**

- Line 2: `agent any`, any agent will do (which is the cause: nobody checked that the agent has the tool).
- Line 4: one stage, named `Build`; it shows in the log as `{ (Build)`.
- Line 6: the only step, a shell command. Jenkins runs it through a shell with `-xe` (print each command with a `+`, stop at the first failure), which is why the `+` line appears in the log.

```
[minirunner] STAND-IN, not Jenkins. job=d15-missing-tool build=#1 workspace=/tmp/minirunner-home/jobs/d15-missing-tool/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-missing-tool/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Build)
[Pipeline] sh
+ terraform version
/tmp/minirunner-home/jobs/d15-missing-tool/workspace@tmp/script-4891102001450342671.sh: 1: terraform: not found
ERROR: script returned exit code 127
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:**

- `+ terraform version` is the command that was about to run (the `+` comes from `sh -x`).
- The next line is the **shell's own message**: `terraform: not found`. This line did not come from Jenkins; it came from the agent. The long path before it is the temporary script file the step made.
- `ERROR: script returned exit code 127` is **Jenkins' line**: the command ended with exit code 127. By convention 127 means "command not found", 126 means "found but not executable", 1 is a general failure, and 2 is often a wrong usage.
- `Finished: FAILURE` closes the log. The brackets `[Pipeline] }` and `// stage` show Jenkins unwinding the nested blocks, in reverse order of how they opened.
- The fix is not in the Jenkinsfile logic: either use an agent that has the tool (the `agent { label ... }` of [section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), the agent labels of [doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)) or run the step in a container image that has it ([doc 05](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) covers choosing and pinning an image).

**2. A failed stage makes the later stages skip.** Two stages: tests fail, then a deploy that must not run. This is `learning/j09-failures/skipped.groovy`:

```
 1  pipeline {
 2      agent any
 3      stages {
 4          stage('Test') {
 5              steps {
 6                  sh 'echo running tests; exit 2'
 7              }
 8          }
 9          stage('Deploy') {
10              steps {
11                  echo 'deploying'
12              }
13          }
14      }
15      post {
16          failure {
17              echo 'the build failed, nobody was told yet'
18          }
19      }
20  }
```

**What each line does:**

- Lines 4 to 8: the `Test` stage. Line 6 prints one line and then ends with `exit 2`, which makes the shell command fail on purpose.
- Lines 9 to 13: the `Deploy` stage. It is the thing that must not happen after a failed test.
- Lines 15 to 19: a `post { failure { ... } }` block ([section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)), which runs after all stages because the build failed.

```
[minirunner] STAND-IN, not Jenkins. job=d15-skipped build=#1 workspace=/tmp/minirunner-home/jobs/d15-skipped/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-skipped/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Test)
[Pipeline] sh
+ echo running tests
running tests
+ exit 2
ERROR: script returned exit code 2
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Deploy)
Stage "Deploy" skipped due to earlier failure(s)
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] echo
the build failed, nobody was told yet
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:**

- `ERROR: script returned exit code 2` ends the `Test` stage.
- `Stage "Deploy" skipped due to earlier failure(s)` is the proof of the rule: once a stage fails, the later stages are **not run**; Jenkins still prints a line for each so the log shows what did not happen. (The wording above is the stand-in's imitation of what Jenkins prints; read the real log of your Jenkins for the exact words.)
- The `post` block still ran (`the build failed, nobody was told yet`): `post` is the part of a pipeline that survives a failure, which is why cleanup and notification go there.

**3. Two blocks on one line.** The strangest failure in this list, because the Jenkinsfile looks right. Three files with deliberate mistakes are kept in `learning/lint-bad/`; the checker of [section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc) reads them. First `Jenkinsfile.bad1`, which has seven mistakes:

```
 1  pipeline {
 2      stages {
 3          stage('Build') {
 4              sh 'make'
 5          }
 6          stage('Build') {
 7              steps {
 8              }
 9          }
10      }
11      post {
12          alwayz {
13              echo 'x'
14          }
15          always { echo 'a' } failure { echo 'f' }
16      }
17  }
```

**What each line does:**

- Line 1 to 2: `pipeline {` followed directly by `stages`, with **no `agent`** line: mistake one.
- Lines 3 and 4: the `Build` stage puts `sh 'make'` straight in the stage, not in a `steps` block: mistakes two and three.
- Line 6: a second stage with the **same name** `Build`: mistake four. Lines 7 and 8: an empty `steps { }`: mistake five.
- Line 12: `alwayz`, a typo of `always`: mistake six.
- Line 15: `always { echo 'a' } failure { echo 'f' }`: **two blocks on one line**: mistake seven.

Then `Jenkinsfile.bad2`, a file that stops before its braces close:

```
1  pipeline {
2      agent any
3      stages {
4          stage('a') {
5              steps {
6                  sh 'x'
7              }
8          }
9      }
```

**What each line does:** it is a complete pipeline except for its last line: the `}` that closes line 1 is missing (the file has 9 lines, the stages and `agent` are fine). Then `Jenkinsfile.bad3`, a file with a secret in a double-quoted string:

```
 1  pipeline {
 2      agent any
 3      environment {
 4          REG = credentials('registry-creds')
 5      }
 6      stages {
 7          stage('Push') {
 8              steps {
 9                  sh "docker login -u ani -p ${REG_PSW} registry.example.com"
10              }
11          }
12      }
13  }
```

**What each line does:** lines 3 to 5 bind the credential `registry-creds` to `REG` ([section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)), which also makes `REG_USR` and `REG_PSW` exist. Line 9 is the problem: the string is in **double quotes**, so Groovy writes the password into the command before the shell starts.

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

- Each line is `file:line: ERROR: what is wrong`; the line number points at the Jenkinsfile line explained above (1, 3, 4, 6, 7, 12 and 15 for `bad1`).
- The last error of `bad1` is the point of this item. In Groovy `always { ... } failure { ... }` on one line is read as one expression, a call of `always` followed by a call of `failure` on its result, which fails when it runs. The stand-in's author met it as a crash with a null error, and the checker now says it in plain words. **Put every block on its own line.** The post example of [section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure) follows this rule.
- `bad2` is reported as `the { opened here is never closed`, with the line where the unclosed brace opened.
- `bad3` is not an error, it is a **warning**: the structure is valid, but a secret is copied into a command line ([section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) proves it).
- The count line ends each block; the checker exits with status 1 when it found an error, so it can be a first stage of a job that stops bad files before anything runs.

**4. A step that does not exist.** Steps come from Jenkins and its plugins; Groovy cannot invent them. This is `learning/j09-failures/unknown-step.groovy`:

```
 1  pipeline {
 2      agent any
 3      stages {
 4          stage('Notify') {
 5              steps {
 6                  slackSend message: 'build finished'
 7              }
 8          }
 9      }
10  }
```

**What each line does:** line 6 uses `slackSend`, a step that exists **only if the Slack plugin is installed** on the controller; the rest is the same skeleton as before.

```
[minirunner] STAND-IN, not Jenkins. job=d15-unknown-step build=#1 workspace=/tmp/minirunner-home/jobs/d15-unknown-step/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-unknown-step/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Notify)
ERROR: java.lang.NoSuchMethodError: No such DSL method 'slackSend' found among steps [archiveArtifacts, dir, echo, error, fileExists, input, junit, pwd, readFile, retry, script, sh, sleep, stash, string, timeout, timestamps, unstable, unstash, usernamePassword, withCredentials, withEnv, writeFile, file]
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:** `No such DSL method 'slackSend' found among steps [...]` is the stand-in's imitation of the real error; the real Jenkins message lists the steps its installed plugins provide, so **the list is a way to see which plugins you have**. If the step you meant is not in the list, either a plugin is missing (add it to the list of plugins of [doc 21 section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up)) or the name is wrong. The stand-in's list is shorter because it only implements the steps of [section 4](22%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools).

**5. A file pattern that matches nothing.** `archiveArtifacts` fails the build when its pattern matches no file. This is `learning/j09-failures/no-artifacts.groovy`:

```
 1  pipeline {
 2      agent any
 3      stages {
 4          stage('Package') {
 5              steps {
 6                  sh 'echo built > output.txt'
 7                  archiveArtifacts artifacts: 'dist/*.tar.gz'
 8              }
 9          }
10      }
11  }
```

**What each line does:** line 6 writes `output.txt` into the workspace; line 7 asks to archive `dist/*.tar.gz`, a path that was never created.

```
[minirunner] STAND-IN, not Jenkins. job=d15-no-artifacts build=#1 workspace=/tmp/minirunner-home/jobs/d15-no-artifacts/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-no-artifacts/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Package)
[Pipeline] sh
+ echo built
[Pipeline] archiveArtifacts
Archiving artifacts
ERROR: No artifacts found that match the file pattern "dist/*.tar.gz". Configuration error?
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:** the `+ echo built` line is fine. After it, `Archiving artifacts` is followed by `ERROR: No artifacts found that match the file pattern "dist/*.tar.gz". Configuration error?`. The message gives the pattern as written, so compare it with the files that are really in the workspace: a wrong folder, a build that wrote somewhere else, or a stage that ran on a different agent (files live in the workspace of **one** agent, which is why `stash` exists, [section 4](22%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)).

**6. A flaky step and `retry`.** `retry(3)` runs the inside again when it fails, up to three times. This is `learning/j09-failures/flaky.groovy`:

```
 1  pipeline {
 2      agent any
 3      stages {
 4          stage('Flaky') {
 5              steps {
 6                  retry(3) {
 7                      sh 'n=$(cat count.txt 2>/dev/null || echo 0); echo $((n+1)) > count.txt; echo "attempt $((n+1))"; [ "$n" -ge 2 ]'
 8                  }
 9              }
10          }
11      }
12  }
```

**What each line does:** line 6 wraps the step in `retry(3)`. Line 7 is one shell command: it reads a counter from `count.txt` (0 if there is none), adds one, writes it back, prints `attempt N`, and then `[ "$n" -ge 2 ]`: it **succeeds only when the counter had already reached 2**, so attempts 1 and 2 fail and attempt 3 succeeds.

```
[minirunner] STAND-IN, not Jenkins. job=d15-flaky build=#1 workspace=/tmp/minirunner-home/jobs/d15-flaky/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-flaky/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Flaky)
[Pipeline] retry
[Pipeline] sh
+ cat count.txt
+ echo 0
+ n=0
+ echo 1
+ echo attempt 1
attempt 1
+ [ 0 -ge 2 ]
ERROR: script returned exit code 1
Retrying
[Pipeline] sh
+ cat count.txt
+ n=1
+ echo 2
+ echo attempt 2
attempt 2
+ [ 1 -ge 2 ]
ERROR: script returned exit code 1
Retrying
[Pipeline] sh
+ cat count.txt
+ n=2
+ echo 3
+ echo attempt 3
attempt 3
+ [ 2 -ge 2 ]
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- Attempt 1: `attempt 1`, then `+ [ 0 -ge 2 ]` is false, so `ERROR: script returned exit code 1`, and the stand-in prints `Retrying`.
- Attempt 2 fails the same way (`+ [ 1 -ge 2 ]`). Attempt 3 runs `+ [ 2 -ge 2 ]`, which is true; the step ends without error and the build finishes as **SUCCESS**.
- The lesson for interviews: a build can be green **and** hide two failures. `retry` is right for something outside your control (a registry that sometimes answers late); used on a test it hides a real flaky test, and on a deploy it can run an action twice. Search the log for `Retrying` before trusting a green build that is slow.

**7. A credential id that does not exist.** Shown in [section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) (point 6): `ERROR: Could not find credentials entry with ID 'registry-token'`. The id is the only handle, so the first check is the **spelling of the id** against the list under Manage Jenkins; the second is the **scope** (a credential created in one folder is not visible from a job in another folder, as the Using credentials page explains).

**8. A build that never starts: stuck in the queue.** The stand-in has one agent that is always free, so it **cannot reproduce** this failure. Doc 21 modelled it with a small program ([doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels): a label nobody carries leaves the build waiting). What a real Jenkins prints is known from public reports, for example the thread [Still waiting to schedule task](https://community.jenkins.io/t/still-waiting-to-schedule-task-waiting-for-next-available-executor/10493) on the Jenkins community site. **Sample from that thread, not run here:** the log of a stuck build shows only the pair of lines `Still waiting to schedule task` and `Waiting for next available executor`, and then **nothing** until someone aborts or a `timeout` ends it. Read it like this: no error appears, because nothing failed, the build is simply not running yet. The causes, in order of how often they happen: the label in `agent { label '...' }` is misspelled; every agent with that label is offline; every executor of them is busy ([doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels) explains executors). The `timeout` option of [section 6](22%20the%20jenkinsfile_2.md#6-environment-parameters-and-options) bounds how long a build may wait.

**9. The table to keep.** What to look at first, by the line you see:

| line in the log | meaning | first thing to check |
|---|---|---|
| `terraform: not found` and `exit code 127` | the command is not installed on this agent | the agent label, or the container image |
| `exit code 1` after a `+` line | the command ran and failed | the lines printed by that command, just above |
| `No such DSL method '...'` | the step's plugin is missing, or a typo | the plugin list, the spelling |
| `Could not find credentials entry with ID` | wrong id or wrong scope | the id in Manage Jenkins, the folder |
| `No artifacts found that match the file pattern` | nothing at that path in this workspace | the path, and which agent ran the stage |
| `skipped due to earlier failure(s)` | an earlier stage failed | scroll up to the first ERROR, not this line |
| `Retrying` | `retry` ran the step again | why it fails the first time |
| two lines `Still waiting to schedule task` | no free agent has that label | label spelling, agents online, executors |
| `Aborted: ...` (in the stand-in) | a timeout or an `input` answer stopped the build | the `timeout` and `input` settings |

**10. The reading order, as a checklist.** First, the last line (`Finished: ...`). Second, the first `ERROR` from the top: later errors are often consequences. Third, the `+` line above it. Fourth, the lines of the command itself. Fifth, only then the Jenkinsfile. Parallel branches print their lines mixed together with a `[Name]` prefix, and the order of those lines changes from run to run ([section 7](22%20the%20jenkinsfile_3.md#7-when-parallel-and-input)), so read one branch at a time by its prefix.

### Connecting back

The simple version said "find the ERROR line and read upward". The diagram is the map of a log; the missing-tool run shows the method on the plainest failure; the skipped run proves that a failed stage stops the rest while `post` still runs; the lint run proves that one-line blocks are the one failure a normal reading of the file does not show; and the table lists each message with its first check. [section 10](#10-shared-libraries-and-multibranch-pipelines) (next) is about how teams avoid repeating the same steps in every file, and the job type that runs every branch.

---

## 10. Shared libraries and multibranch pipelines

### Simple version

A **shared library** is a folder of Jenkins steps kept in its own repository, so every pipeline can call them by name instead of copying the same lines. A **multibranch pipeline** is a job that looks into a repository, finds every branch that has a `Jenkinsfile`, and makes one job per branch, so each branch is built with the file it carries.

### Real-life example

A restaurant chain has one recipe book at head office (the library). Every kitchen calls "make the sauce" and gets the same sauce, and when head office improves the recipe, every kitchen benefits on the day it adopts the new edition. A kitchen that is afraid of surprises asks for edition 1.0 only. Multibranch is the head cook walking the whole building, finding every stove that has a recipe card on it, and starting a pot on each.

### Real-world use case

Ten services of the company build and push images the same way. The twenty lines (login, build, tag, push) live in one library step, `accountsBuild`, and a change to the way images are tagged is made once. Each service's Jenkinsfile is six lines. The library repository gets a tag, `v1.0`, and each Jenkinsfile asks for `@v1.0`, so a change on the library's `main` branch cannot break ten pipelines at once. The Accounts API repository is built by a multibranch job, `accounts-api-multibranch` ([doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)), so a feature branch with a Jenkinsfile change is built with its own change before it is merged.

### Technical deep dive

![shared library and multibranch](../diagrams/doc22_shared_multibranch.png)

**How to read this diagram:** on the left, a purple box is the shared library repository, with four boxes inside: `vars/accountsBuild.groovy` (becomes the step `accountsBuild`), `vars/notifyTeam.groovy` (becomes the step `notifyTeam`), `src/org/acme/Util.groovy` (classes you import) and `resources/` (files read with `libraryResource`). An arrow labelled "loads at start" leads from the library to the amber Jenkinsfile box in the middle, which starts with `@Library('accounts-lib@v1.0') _`. Below it a blue box, "multibranch job", scans the repository and makes one sub-job per branch that has a Jenkinsfile. On the right, three boxes (main in green, feature-login in amber, PR-42 in blue) are those sub-jobs, each reading the Jenkinsfile of its own branch. The note at the bottom says a pinned version keeps one team's change from breaking every pipeline at once.

**1. The layout of a library.** From the Shared Libraries page of the Jenkins documentation: `src` holds Groovy classes in Java-style package folders; `vars` holds scripts that become **global variables** (steps) whose name is the file name; `resources` holds other files, read with `libraryResource`. This repo's example library has only `vars`. This is `learning/lib-accounts/vars/accountsBuild.groovy`:

```
1  // a global variable of a shared library: the file name is the step name
2  def call(Map cfg = [:]) {
3      def name = cfg.name ?: 'accounts-api'
4      echo "shared library: building ${name}"
5      sh "echo \"image would be ${name}:${env.BUILD_NUMBER}\""
6  }
```

**What each line does:**

- Line 1: a comment. The file name, `accountsBuild`, **is** the name of the step.
- Line 2: `def call(Map cfg = [:])`. The method called `call` is what runs when a pipeline writes `accountsBuild name: 'accounts-api'`: Groovy turns `name: 'accounts-api'` into a map, and `[:]` is the default when no arguments are given.
- Line 3: `cfg.name ?: 'accounts-api'` reads the `name` argument and uses `'accounts-api'` when it is missing (the `?:` operator, "Elvis", means "this, or else that").
- Line 4: `echo` is an ordinary pipeline step, usable inside the library because the library runs inside the pipeline.
- Line 5: runs a shell command with **double quotes on purpose**: `${name}` and `${env.BUILD_NUMBER}` are expanded by Groovy, and neither is a secret. The inner `\"` are escaped quotes that reach the shell. It does not build an image (there is no Docker in this example); it prints what the image name would be, which is what the run shows.

This is `learning/lib-accounts/vars/notifyTeam.groovy`:

```
1  def call(String message) {
2      echo "NOTIFY (sample step, nothing is sent): ${message}"
3  }
```

**What each line does:**

- Line 1: `call(String message)`: one positional argument, so the step is used as `notifyTeam 'pipeline finished'`.
- Line 2: it only **prints** the message, and says so, because no chat system is connected here. In a real library this is where `slackSend` or a mail step would be (point 4 of [section 9](#9-reading-a-console-log-and-common-failures) showed what happens when that plugin is missing).

**2. The Jenkinsfile that uses them.** This is `learning/j10-lib/Jenkinsfile`:

```
 1  @Library('accounts-lib@v1.0') _
 2  pipeline {
 3      agent any
 4      stages {
 5          stage('Build') {
 6              steps {
 7                  accountsBuild name: 'accounts-api'
 8              }
 9          }
10      }
11      post {
12          always {
13              notifyTeam 'pipeline finished'
14          }
15      }
16  }
```

**What each line does:**

- Line 1: `@Library('accounts-lib@v1.0') _` loads the library named `accounts-lib` at version `v1.0`. The Shared Libraries page says the name must be configured on Jenkins, `@version` selects a branch, tag or commit, and the trailing `_` is there because an annotation needs something to attach to: with only global variables to load, nothing needs to be imported, so the underscore stands in. The name and the version in this file are samples; no real library by this name exists.
- Lines 2 to 4: the usual skeleton ([section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps)).
- Line 7: `accountsBuild name: 'accounts-api'` calls the library step defined above.
- Lines 11 to 15: a `post { always { ... } }` that calls `notifyTeam`, so the message is sent whatever the result.

```
[minirunner] STAND-IN, not Jenkins. job=d15-lib build=#1 workspace=/tmp/minirunner-home/jobs/d15-lib/workspace
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/minirunner-home/jobs/d15-lib/workspace
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Build)
[minirunner] global variable 'accountsBuild' loaded from /home/claude/work/series/docs/15/files/lib-accounts/vars/accountsBuild.groovy
[Pipeline] echo
shared library: building accounts-api
[Pipeline] sh
+ echo image would be accounts-api:1
image would be accounts-api:1
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[minirunner] global variable 'notifyTeam' loaded from /home/claude/work/series/docs/15/files/lib-accounts/vars/notifyTeam.groovy
[Pipeline] echo
NOTIFY (sample step, nothing is sent): pipeline finished
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
```

**How to read this output:**

- `[minirunner] global variable 'accountsBuild' loaded from ...` is the **stand-in's own note**, not a Jenkins line; it shows where the file was read from. Real Jenkins checks the library out from its repository at the pinned version.
- `shared library: building accounts-api` is the `echo` of line 4, and `+ echo image would be accounts-api:1` is the shell command of line 5, with `${env.BUILD_NUMBER}` replaced by `1` (the first build).
- The second note and `NOTIFY (sample step, nothing is sent): pipeline finished` appear inside the `Declarative: Post Actions` stage, proving that library steps work in `post` too.
- What the stand-in did **not** check: it ignores the version after `@` and has no Jenkins configuration, because it reads the library folder given with `--lib`. That the configuration exists, and that the version is real, can only be tested on a real Jenkins.

**3. How Jenkins is told about a library.** Not run here (it is a setting of a real controller), from the Shared Libraries page: under Manage Jenkins, System, a library is defined with a **name**, a **default version** and a **retrieval method** (Modern SCM is the preferred one). A library defined there globally is "trusted"; one defined on a folder is always run in the sandbox. The page also says that when a pipeline asks for no version, the default version is used, and that the pipeline can only override it if the setting "allow default version to be overridden" is on. A pipeline may also load a library in the middle of a run with the `library` step instead of the annotation.

**4. Why pin a version.** If the Jenkinsfile says `@Library('accounts-lib')` with no version, it follows the default, perhaps the `main` branch of the library: a bad merge there turns **every** pipeline red at the same time. With `@v1.0` a tag fixes the code each Jenkinsfile gets, and an upgrade is a deliberate edit of one line. The cost is that fixes reach teams only when they change the line; so teams keep a short note of what changed in each tag. This trade-off is a standard interview question.

**5. What belongs in a library, and what does not.** Put there: steps repeated in many repositories (build and push an image, notify, deploy with the same health check). Keep in the Jenkinsfile: what is specific to this repository (its stages, its parameters, its branch rules). A library is shared code: test it, and keep the steps small, with named arguments. A Jenkinsfile that is only one library call and nothing else hides the pipeline from the people who must debug it.

**6. Multibranch: one job, many branches.** Not run here (it needs a real controller and a Git server). From the Multibranch page of the Jenkins documentation: a Multibranch Pipeline is a project type that lets you use different Jenkinsfiles for different branches of the same project; you create the item, add a **branch source** (such as Git) with the repository location, and on saving Jenkins **scans** the repository and creates an item for each branch that has a Jenkinsfile. By default Jenkins does not look again for new or deleted branches unless an event arrives or a periodic scan is configured (the page gives every 30 minutes as an example); the remote trigger of [doc 21 section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) on a multibranch job starts a scan, not a build. Pull requests become jobs through the branch-source plugins (for example GitHub Branch Source), and an **Organization Folder** does the same for every repository of an organisation.

**7. The two variables a multibranch Jenkinsfile reads.** From the same page: `BRANCH_NAME` is the name of the branch being built, and `CHANGE_ID` is the identifier of a change request, such as a pull request number (so it exists only on pull-request builds). The stand-in provides `BRANCH_NAME` through `--branch`, which is how [section 7](22%20the%20jenkinsfile_3.md#7-when-parallel-and-input) proved `when { branch 'main' }`: the same file ran the deploy stage on `main` and skipped it on `feature-x`. Doc 24 builds on this: the job `accounts-api-multibranch` deploys to `accounts-dev` from `main` and `release-*`, and asks for approval before `accounts-prod` ([doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)).

**8. The interview comparison.**

| point | single pipeline job (`accounts-api-pipeline`) | multibranch (`accounts-api-multibranch`) |
|---|---|---|
| where the Jenkinsfile comes from | one branch named in the job | each branch's own copy |
| a new branch | nothing happens | a new sub-job after the next scan |
| a pull request | not built by itself | one sub-job per request (with a branch-source plugin) |
| what you test a Jenkinsfile change on | the branch the job points to | the branch that carries the change |
| good for | a single release line | teams that work in feature branches |
| remote trigger | `buildWithParameters` starts a build ([doc 21 section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)) | the same URL starts a scan |

### Connecting back

The simple version said "a library is a folder of steps with a name; a multibranch job runs the Jenkinsfile of every branch". The diagram shows both; the two library files and the Jenkinsfile show how a file name becomes a step name and how `@Library` pins a version; the run shows both library steps working, with the stand-in's limits said out loud. Part 5 shows the stand-in tools in full ([section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)) so that every output in this doc can be traced to code, then lists what was captured and what was not ([section 12](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured)).
