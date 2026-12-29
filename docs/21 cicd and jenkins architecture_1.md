# 21 — CI/CD fundamentals and Jenkins architecture, part 1 of 3: what CI/CD is, and what Jenkins is made of

This is doc 21 of the devops series, the first of the three Jenkins docs. The earlier docs built the things a pipeline will handle: the image of the Accounts API ([doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), the containers around it ([doc 04](04%20docker%20compose_1.md)), and the Kubernetes objects that run it ([doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)). This doc explains the machine that **connects them automatically**: what continuous integration and continuous delivery mean ([section 2](#2-continuous-integration-delivery-and-deployment-where-the-human-is)), what Jenkins is made of ([section 3](#3-jenkins-architecture-controller-agents-executors-and-labels)), how a build starts ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) and [section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured)), how to install Jenkins for learning ([section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up)) and how to keep it safe ([section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)). [Doc 22](22%20the%20jenkinsfile_1.md) then teaches the Jenkinsfile, and [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) writes the full pipeline for the Accounts API; [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) adds the artifact store (Artifactory) that the pipeline pushes to.

**What is real here, and what is not, said first.** The workspace that wrote this doc could not obtain a real Jenkins. The program (`jenkins.war`) and its plugins come from the Maven Central and Jenkins download hosts, and the Docker image comes from Docker Hub; all three are blocked for this workspace. The attempt, one normal try on each route and no workaround, is recorded in [section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up) and [section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured). So **no output in this doc was printed by Jenkins**. What was done instead:

- **Real commands that do what a pipeline does**: a hand-made mini CI in shell ([section 2](#2-continuous-integration-delivery-and-deployment-where-the-human-is)), a real git repository with a real `post-receive` hook and a real polling loop that measures webhook against polling ([section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured)), and real `curl` calls with an API token ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)).
- **Teaching simulations, labelled each time**: a python model of the build queue, executors and labels ([section 3](#3-jenkins-architecture-controller-agents-executors-and-labels)); an imitation of the `H` symbol in a cron line ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)); a small local web server that answers like Jenkins' build-trigger URL ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)). None of them is Jenkins.
- **Labelled documentation samples**: install commands and file shapes copied in spirit from the Jenkins documentation, each marked `sample from <source>, not run here`, with the link.

This is part 1 of 3. It covers the folder after doc 21 ([section 1](#1-what-doc-21-adds-and-where-it-lives-the-folder-after-doc-21)), CI/CD itself ([section 2](#2-continuous-integration-delivery-and-deployment-where-the-human-is)) and the architecture ([section 3](#3-jenkins-architecture-controller-agents-executors-and-labels)). Part 2 covers jobs, plugins, credentials and the workspace ([section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)), the ways a build starts ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)) and the measured comparison of polling against a webhook ([section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured)). Part 3 covers installing Jenkins ([section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up)), security ([section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)), how everything was captured ([section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured)) and the interview questions ([section 10](21%20cicd%20and%20jenkins%20architecture_3.md#10-interview-questions-and-practice-questions)).

**Common questions about this doc, and where each one is answered:**

- What does doc 21 add, and what does the devops folder look like now? → [section 1](#1-what-doc-21-adds-and-where-it-lives-the-folder-after-doc-21)
- What is the difference between continuous integration, continuous delivery and continuous deployment? → [section 2](#2-continuous-integration-delivery-and-deployment-where-the-human-is)
- What is a controller, an agent, a node, an executor and a label? → [section 3](#3-jenkins-architecture-controller-agents-executors-and-labels)
- Why should the controller run no builds itself? → [section 3](#3-jenkins-architecture-controller-agents-executors-and-labels) and [section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
- What is the difference between a freestyle job and a pipeline, and what do plugins, credentials and the workspace do? → [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)
- How can a build start (button, cron, polling, upstream job, REST call)? → [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)
- What does the URL `/job/accounts-api-pipeline/buildWithParameters` need to work? → [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)
- Why is a webhook better than polling, and by how much? → [section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured)
- How do I install Jenkins for learning, and what happens on first start? → [section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up)
- How do users, permissions and API tokens work? → [section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
- Which parts were run for real and which are samples? → [section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask? → [section 10](21%20cicd%20and%20jenkins%20architecture_3.md#10-interview-questions-and-practice-questions)

---

## 1. What doc 21 adds, and where it lives: the folder after doc 21

### Simple version

Doc 21 adds **three doc files**, **six diagrams**, **one practice file** with eight solved questions, and a folder `jenkins/` of small example files: a learning Jenkins setup (not run), four trigger demos (run) and three models (run).

### Real-life example

A new chapter in the cookery book that explains the kitchen: where the head cook stands, how orders arrive at the counter, who may open the safe. The chapter comes with three small gadgets (a timer that shows when each order was taken, a tiny order desk that checks the waiter's badge, a model of the order queue) so the reader can try the ideas with their own hands.

### Real-world use case

A team keeps the files that set up its Jenkins (the container definition, the list of plugins) in git, next to the pipelines. Rebuilding the whole Jenkins after a broken disk then takes one command, instead of a day of clicking through settings pages. The `controller/` folder below is the learning version of that habit.

### Technical deep dive

**1. The folder after doc 21.** NEW marks what this doc adds. The tree is cut where other docs own the files (the `...` lines).

```
devops/
  docs/
    ...                                              (docs 01 to 19 unchanged)
    21 cicd and jenkins architecture_1.md .. _3.md   NEW  this doc, three parts
  diagrams/
    ...
    doc21_cicd_ladder.png                            NEW
    doc21_architecture.png                           NEW
    doc21_job_workspace.png                          NEW
    doc21_triggers.png                               NEW
    doc21_poll_vs_webhook.png                        NEW
    doc21_security.png                               NEW
  practice/
    ...
    21 cicd and jenkins architecture.sh              NEW  eight solved questions
  jenkins/
    controller/                                      NEW  a learning Jenkins (samples, not run)
      Dockerfile                                     NEW  official image plus a plugin list
      plugins.txt                                    NEW  one plugin id per line
      compose.yaml                                   NEW  one container, one volume
    triggers/                                        NEW  how a build starts (run for real)
      poll_vs_webhook.sh                             NEW  git hook against polling, measured
      trigger_stub.py                                NEW  a stand-in for the build-trigger URL
      trigger_demo.sh                                NEW  curl calls against the stub
      basic_auth_demo.sh                             NEW  what basic authentication puts on the wire
    model/                                           NEW  teaching models (run for real)
      mini_ci.sh                                     NEW  CI by hand: commands that stop at the first failure
      queue_model.py                                 NEW  queue, executors and labels, simulated
      cron_h_spread.py                               NEW  the H symbol of a cron line, imitated
    minirunner/ learning/                            (doc 22)
    accounts-api-pipeline/                           (doc 24)
```

**2. Nothing needs to be copied to your own machine.** Every file in `jenkins/controller/`, `triggers/` and `model/` is shown in full, with its path, in the section that uses it, and explained line by line, so the doc alone is enough to recreate them. The folders are build sources in the workspace that wrote this doc; the documents, diagrams and the practice file are what is delivered.

**3. Ports.** Doc 21 owns the host ports 21400 to 21499. Only one is used, 21401 for the trigger stub of [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) (the series rule is `20000 + doc number * 100`, applied to the number this doc had before the renumbering, 14, which gives 21400; the range stays as it was assigned). Nothing in this doc publishes a container port, because no Jenkins container could be started.

### Connecting back

The simple version said "three doc files, six diagrams, a practice file and a folder of small examples". The tree lists each one and marks which are samples (`controller/`) and which were run (`triggers/`, `model/`), so nobody mistakes a sample for a result.

---

## 2. Continuous integration, delivery and deployment: where the human is

### Simple version

**Continuous integration (CI)** means: every time someone changes the code, a machine builds it and runs the tests at once, and says "good" or "broken". **Continuous delivery** means the change is also packaged and put into a place where it is ready to go live, and a person decides when to press the button. **Continuous deployment** removes the button: every change that passes all the checks goes live by itself.

### Real-life example

A bakery with five bakers who all add to one recipe book. Without CI, everyone edits for a week and on Friday they try to bake from the combined book: nothing works, and nobody knows whose change broke it. With CI, a tasting robot bakes a small loaf after every single edit and shouts "burnt" within minutes, so the baker who just edited knows the problem is in the last few lines. Delivery is the loaf already boxed and waiting at the door; deployment is the robot also carrying it to the shop.

### Real-world use case

A team merges code many times a day. Each merge starts a pipeline: install the packages, run the tests, build a Docker image, push it to a registry, update the Kubernetes Deployment in a test namespace. If the tests fail, the merge is flagged within minutes and the image is never built. This doc series follows exactly that for the Accounts API: tests in [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container), image in [the build section of doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it), push in [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), deploy in [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line).

### Technical deep dive

![CI, delivery and deployment](../diagrams/doc21_cicd_ladder.png)

**How to read this diagram:** the top row is one line of steps every team has: a commit, then build, test, package the image, deploy to staging, deploy to production. The three bars underneath say how far the machine goes without a person. The blue bar (continuous integration) covers build, test and package: all automatic. The purple bar (continuous delivery) goes automatically up to staging, and a dashed red box marks the one step where a person approves the production release. The green bar (continuous deployment) covers the whole line with no person: the tests are the only gate.

**1. The words, exactly.** The three terms are often mixed up, so an interviewer asks for them:

| term | what the machine does by itself | what a person does | typical question |
|---|---|---|---|
| continuous integration | builds and tests every change, merged into the shared branch often | fixes the build when it goes red | "how often do you merge?" |
| continuous delivery | CI, plus packages the result and deploys it to a test or staging place; the result is always releasable | decides when to release to production (a button, a tag) | "what if production needs a human approval?" |
| continuous deployment | everything above, plus releases to production with no approval | watches monitoring, owns the tests | "what protects production without a human?" |

The letters "CD" mean delivery in some companies and deployment in others, which is why the question "which CD do you mean?" is fair to ask back.

**2. What a pipeline really is: a list of commands where the first failure stops the rest.** Before any tool, here is CI done by hand, in about 25 lines of shell, so the idea is clear without Jenkins. The script makes a tiny project (one function and one test), then runs three stages: `lint`, `test`, `package`. Written to `jenkins/model/mini_ci.sh`:

```
 1  #!/bin/bash
 2  # mini_ci.sh: continuous integration by hand, with no Jenkins at all
 3  # a "pipeline" is only a list of commands where the first one that fails stops the rest
 4  # usage: mini_ci.sh good|bad      everything happens in a throw-away folder under /tmp
 5  MODE=${1:-good}
 6  W=$(mktemp -d /tmp/d14-ci.XXXXXX)
 7  cd "$W" || exit 1
 8
 9  # the "commit": a tiny project with one function and one test
10  cat > calc.py <<'PY'
11  def add(a, b):
12      return a + b
13  PY
14  cat > test_calc.py <<'PY'
15  from calc import add
16
17  def test_add():
18      assert add(2, 3) == 5
19  PY
20  [ "$MODE" = bad ] && sed -i 's/a + b/a - b/' calc.py      # the "bad commit": a typo in the code
21
22  stage() { echo; echo "=== stage: $1"; shift; "$@"; rc=$?; echo "=== exit code: $rc"; return $rc; }
23
24  stage "lint"    python3 -m compileall -q . || { echo "RESULT: FAILURE in lint, later stages skipped"; exit 1; }
25  stage "test"    python3 -m pytest -q -p no:cacheprovider test_calc.py || { echo "RESULT: FAILURE in test, later stages skipped"; exit 1; }
26  stage "package" tar -czf app-1.tar.gz calc.py || exit 1
27  ls -1 app-1.tar.gz
28  echo "RESULT: SUCCESS, an artifact exists"
29  cd / && rm -rf "$W"
```

**What each part does:**

- Lines 1 to 4 are comments saying what the script is and how to call it: `good` or `bad`.
- Lines 5 to 7 choose the mode (default `good`), make a throw-away folder under `/tmp` and move into it, so the script never touches anything else.
- Lines 9 to 19 are the "commit": `calc.py` has `add(a, b)`; `test_calc.py` checks that `add(2, 3)` is 5.
- Line 20 is the "bad commit": in `bad` mode, `sed` turns `a + b` into `a - b`, a typo in the code.
- Line 22 defines `stage`: print a title, run the command, print its exit code, and return that code. An exit code of 0 means success, anything else means failure; this is the only language between a build tool and the commands it runs.
- Lines 24 and 25 run the `lint` and `test` stages; `||` means "if it failed, then": print a RESULT line and `exit 1`, so the later stages never run. Line 26 packs the code into a tarball (the "artifact"); lines 27 and 28 show it exists and print the success line. Line 29 removes the throw-away folder.

The good run, then the bad run (both real; the `bad` run is shortened by nothing):

```

=== stage: lint
=== exit code: 0

=== stage: test
.                                                                        [100%]
1 passed in 0.01s
=== exit code: 0

=== stage: package
=== exit code: 0
app-1.tar.gz
RESULT: SUCCESS, an artifact exists
```

```

=== stage: lint
=== exit code: 0

=== stage: test
F                                                                        [100%]
=================================== FAILURES ===================================
___________________________________ test_add ___________________________________

    def test_add():
>       assert add(2, 3) == 5
E       assert -1 == 5
E        +  where -1 = add(2, 3)

test_calc.py:4: AssertionError
=========================== short test summary info ============================
FAILED test_calc.py::test_add - assert -1 == 5
1 failed in 0.01s
=== exit code: 1
RESULT: FAILURE in test, later stages skipped
```

**How to read this output:**

- In the good run each stage prints its title and `=== exit code: 0`. `lint` prints nothing else: `compileall -q` is silent when the code compiles. `test` prints pytest's one dot and `1 passed`. `package` prints nothing, and `ls` then shows the tarball `app-1.tar.gz`: the artifact. The last line says SUCCESS.
- In the bad run `lint` still passes, because `a - b` is perfectly valid Python: a syntax check cannot catch a wrong idea. `test` fails: pytest prints the failing line (`assert -1 == 5`, with `add(2, 3)` giving `-1`) and exits with code 1. The `||` branch prints `FAILURE in test, later stages skipped`, and the `package` stage never ran, so no broken artifact exists. This is the whole value of CI in one picture: **the broken change is stopped by the test, minutes after it was written, before anyone can ship it.**
- Jenkins does exactly this with more comfort: a web page showing which stage turned red, a saved log per build, a queue, many machines. The rest of the Jenkins docs add the comfort; the idea stays this small.

**3. Why teams do it (the reasons an interviewer expects).**

| reason | what it means in practice |
|---|---|
| fast feedback | a failing test is reported minutes after the change, while the author still remembers it |
| small changes | many small merges are easier to review and to undo than one big merge a month |
| repeatable | the build runs on a clean machine from the files in git, not on "my laptop with my settings" |
| one source of truth | the Jenkinsfile and the tests live in git; the build is reviewed like any other change |
| safe release | the same packaged image that passed the tests is the one that goes out, not a new build |

**4. The pipeline for this series, in one line.** Commit to git, then Jenkins: check out the code, run the tests ([doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)), build the image ([doc 02](02%20dockerfiles%20and%20images_1.md#2-what-a-dockerfile-is-and-what-docker-build-does-with-it)) and tag it with the build number and the short commit id, push it to Artifactory ([doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)), then update the Deployment in `accounts-dev` and wait for the rollout ([doc 12](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history), [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)). [Doc 29](29%20the%20whole%20pipeline%20recap_1.md#2-one-change-from-code-to-production-the-whole-path-in-one-diagram) traces the whole path once more at the end.

**5. Where Jenkins sits among the tools.** Jenkins is a CI/CD **server you run yourself**. GitHub Actions and GitLab CI are the same idea offered as a service next to the code host, written as YAML files; none of them is covered here, because the resume names Jenkins. The concepts of this doc (a trigger, a queue, an agent, stages, an artifact, credentials) carry over to the others, which is the useful thing to say in an interview.

### Connecting back

The simple version said "CI builds and tests every change; delivery adds a person pressing the button; deployment removes the button". The diagram shows the three bars on one line of steps, the table gives the exact definitions, and `mini_ci.sh` proves the mechanism with real output: the same commands, the first failure stops the line, and no artifact exists from a broken change.

---

## 3. Jenkins architecture: controller, agents, executors and labels

### Simple version

Jenkins has **one boss and many workers**. The boss is the **controller**: it shows the web page, keeps the list of jobs and the waiting line, and decides who does what. The workers are **agents**: machines (or containers) that actually run the build. Each worker has a number of **executors**, which are its hands: one executor can do one build at a time. Workers wear **labels** such as `linux` or `docker` so the boss can pick one that has the right tools.

### Real-life example

A restaurant. The manager (controller) takes orders, writes them on tickets in a rack (the queue), and keeps the recipe books. The kitchens (agents) cook. A kitchen with two cooks has two executors. A ticket says "needs the pizza oven", and the manager only gives it to a kitchen with a sticker "pizza oven" (a label). A good manager does not cook: if the manager is busy at the stove, nobody answers the phone.

### Real-world use case

A company starts with Jenkins on one server, builds on the same server, and it works until twenty projects build at once: the web page becomes slow and one build that fills the disk stops everyone. The fix is the architecture below: the controller does no building (executors set to 0), and a pool of agents, some labelled `docker` for image builds and some `k8s` for deployments, does the work. If the queue grows, add agents.

### Technical deep dive

![Jenkins architecture](../diagrams/doc21_architecture.png)

**How to read this diagram:** the large purple box on the left is the controller. Inside it, from the top: the web page and REST API on port 8080; the build queue where requests wait for a free executor; `JENKINS_HOME`, the folder that holds the jobs, builds, credentials and plugins; and, in red, the note that the built-in node has 0 executors. The grey arrows go from the queue to three green boxes on the right, the agents. Each agent shows its labels (`linux, python`, `linux, docker`, `k8s`), its executors (the small amber boxes: two, two, one) and that it holds a workspace. The controller decides which executor gets which build; the agent does the work.

**1. The vocabulary, from the Jenkins documentation.** These are the exact words an interview uses (the sources are listed in [section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured)):

| word | meaning | source |
|---|---|---|
| controller | the Jenkins service itself: web server, "brain" that decides how, when and where to run tasks; configuration, authorization and authentication run on it | [Managing Nodes](https://www.jenkins.io/doc/book/managing/nodes/) |
| node | a machine on which build agents run; the controller is one node, the **built-in node**, and agents are the others | [Glossary](https://www.jenkins.io/doc/book/glossary/) |
| agent | a machine or container that connects to the controller and runs tasks when told to | [Glossary](https://www.jenkins.io/doc/book/glossary/) |
| executor | a slot on a node that can run one task; the number of executors is how many tasks run at the same time on that node | [Using Jenkins agents](https://www.jenkins.io/doc/book/using/using-agents/) |
| label | free text on an agent (for example `linux` or `docker`) used to choose where a job runs | [Glossary](https://www.jenkins.io/doc/book/glossary/) |
| queue | the waiting line: a build request waits here until a node with a matching label has a free executor | explained in the model below |
| workspace | the folder on the agent where one job's files are checked out and built | [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace) |

The built-in node was called the "master node" before Jenkins 2.307 and the label `master` is still seen on old installations (the glossary says so). Old tutorials and interview questions still say "master"; the current word is **controller**.

**2. Why executors on the built-in node should be 0.** The Jenkins documentation says (Using Jenkins agents; Controller Isolation) to set the number of executors on the built-in node to 0, so the controller is not slowed down by builds, and so that build scripts cannot read the files of the Jenkins home folder. The first reason is about stability, the second about security, and [section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) comes back to it.

**3. Labels in a Jenkinsfile.** A pipeline asks for a label in its `agent` line. This is the example from the Pipeline Syntax page:

```
agent { label 'my-defined-label' }
```

(`sample from the Jenkins Pipeline Syntax page, https://www.jenkins.io/doc/book/pipeline/syntax/, not run here`.) [Doc 22 section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps) explains the `agent` line in full and shows the stand-in log line `Running on stand-in-agent (label linux)`.

**4. The queue, executors and labels, simulated.** The real queue cannot be shown without a real Jenkins, so here is a **teaching simulation** (a python model, labelled; not Jenkins, not Jenkins' algorithm: it only keeps the rule "a build runs on a free executor of a node that carries the label it needs"). It is `jenkins/model/queue_model.py`:

```
 1  """teaching simulation of the Jenkins build queue. it is NOT Jenkins.
 2  a job is (name, label it needs, minutes it runs). a node has a label list and a number of executors.
 3  every minute the controller gives each waiting job to a free executor on a node that carries its label."""
 4
 5  def run(title, nodes, jobs):
 6      print(f"== {title}")
 7      for n, labels, ex in nodes:
 8          print(f"   node {n:<10} labels={','.join(labels):<14} executors={ex}")
 9      free = {n: ex for n, labels, ex in nodes}
10      labels_of = {n: labels for n, labels, ex in nodes}
11      queue = [dict(name=j[0], label=j[1], mins=j[2], waited=0) for j in jobs]
12      running, done, t = [], [], 0
13      while (queue or running) and t < 40:
14          for r in list(running):
15              if r["end"] == t:
16                  running.remove(r); free[r["node"]] += 1; done.append(r)
17                  print(f"   t={t:>2}  finished {r['name']:<9} (waited {r['waited']} min in the queue)")
18          for q in list(queue):
19              node = next((n for n in free if free[n] > 0 and q["label"] in labels_of[n]), None)
20              if node:
21                  queue.remove(q); free[node] -= 1
22                  q.update(node=node, end=t + q["mins"]); running.append(q)
23                  print(f"   t={t:>2}  start    {q['name']:<9} on {node}")
24              else:
25                  q["waited"] += 1
26          if t == 0 and queue:
27              for q in queue:
28                  ok = any(q["label"] in l for _, l, _ in nodes)
29                  why = "no node has this label at all: it will wait for ever" if not ok else "every matching executor is busy"
30                  print(f"   t= 0  waiting  {q['name']:<9} needs label '{q['label']}': {why}")
31          t += 1
32      for q in queue:
33          print(f"   t={t:>2}  still waiting: {q['name']} (label '{q['label']}')")
34      print()
35
36
37  jobs = [("build-a", "linux", 3), ("build-b", "linux", 3), ("build-c", "linux", 3), ("image-d", "docker", 2), ("deploy-e", "k8s", 1)]
38  run("1: only the built-in node, 1 executor", [("built-in", ["built-in", "linux", "docker"], 1)], jobs)
39  run("2: built-in has 0 executors, two agents with 1 executor each", [("built-in", ["built-in"], 0), ("agent-1", ["linux"], 1), ("agent-2", ["linux", "docker"], 1)], jobs)
40  run("3: add an agent that carries the label k8s and give agent-1 two executors", [("built-in", ["built-in"], 0), ("agent-1", ["linux"], 2), ("agent-2", ["linux", "docker"], 1), ("agent-3", ["k8s"], 1)], jobs)
```

**What each part does:**

- Lines 1 to 3 are the doc string: its first line says this is a simulation and not Jenkins; then a job is defined as (name, label, minutes) and a node as (labels, executors).
- Line 5 defines `run`, which takes a title, a list of nodes and a list of jobs. Lines 6 to 8 print the title and the node table.
- Lines 9 to 11 keep, per node, how many executors are free and which labels it carries, and turn the jobs into queue entries with a waiting counter.
- Lines 12 and 13 start the clock (it stops at minute 40). Lines 14 to 17 are the first half of each simulated minute: a finished build frees its executor and prints a line.
- Lines 18 to 25 are the second half: each waiting job takes a free executor on any node that carries its label (and prints `start`), or waits one more minute (its `waited` counter grows).
- Lines 26 to 30 print, at minute 0, why a job is still waiting: either every matching executor is busy, or **no node has the label at all**, in which case it waits for ever. Line 31 moves the clock on; lines 32 and 33 print what was still waiting when the simulation stopped.
- Line 37 is the five jobs (three `linux` builds of 3 minutes, an image build needing `docker` and a deploy needing `k8s`); lines 38 to 40 are the three setups that are run.

The three runs:

```
== 1: only the built-in node, 1 executor
   node built-in   labels=built-in,linux,docker executors=1
   t= 0  start    build-a   on built-in
   t= 0  waiting  build-b   needs label 'linux': every matching executor is busy
   t= 0  waiting  build-c   needs label 'linux': every matching executor is busy
   t= 0  waiting  image-d   needs label 'docker': every matching executor is busy
   t= 0  waiting  deploy-e  needs label 'k8s': no node has this label at all: it will wait for ever
   t= 3  finished build-a   (waited 0 min in the queue)
   t= 3  start    build-b   on built-in
   t= 6  finished build-b   (waited 3 min in the queue)
   t= 6  start    build-c   on built-in
   t= 9  finished build-c   (waited 6 min in the queue)
   t= 9  start    image-d   on built-in
   t=11  finished image-d   (waited 9 min in the queue)
   t=40  still waiting: deploy-e (label 'k8s')

== 2: built-in has 0 executors, two agents with 1 executor each
   node built-in   labels=built-in       executors=0
   node agent-1    labels=linux          executors=1
   node agent-2    labels=linux,docker   executors=1
   t= 0  start    build-a   on agent-1
   t= 0  start    build-b   on agent-2
   t= 0  waiting  build-c   needs label 'linux': every matching executor is busy
   t= 0  waiting  image-d   needs label 'docker': every matching executor is busy
   t= 0  waiting  deploy-e  needs label 'k8s': no node has this label at all: it will wait for ever
   t= 3  finished build-a   (waited 0 min in the queue)
   t= 3  finished build-b   (waited 0 min in the queue)
   t= 3  start    build-c   on agent-1
   t= 3  start    image-d   on agent-2
   t= 5  finished image-d   (waited 3 min in the queue)
   t= 6  finished build-c   (waited 3 min in the queue)
   t=40  still waiting: deploy-e (label 'k8s')

== 3: add an agent that carries the label k8s and give agent-1 two executors
   node built-in   labels=built-in       executors=0
   node agent-1    labels=linux          executors=2
   node agent-2    labels=linux,docker   executors=1
   node agent-3    labels=k8s            executors=1
   t= 0  start    build-a   on agent-1
   t= 0  start    build-b   on agent-1
   t= 0  start    build-c   on agent-2
   t= 0  start    deploy-e  on agent-3
   t= 0  waiting  image-d   needs label 'docker': every matching executor is busy
   t= 1  finished deploy-e  (waited 0 min in the queue)
   t= 3  finished build-a   (waited 0 min in the queue)
   t= 3  finished build-b   (waited 0 min in the queue)
   t= 3  finished build-c   (waited 0 min in the queue)
   t= 3  start    image-d   on agent-2
   t= 5  finished image-d   (waited 3 min in the queue)
```

**How to read this output:**

- **Setup 1** is the beginner's Jenkins: one node, the built-in one, one executor. Four jobs wait their turn: `build-b` waits 3 minutes, `build-c` 6, `image-d` 9, and `deploy-e` needs the label `k8s` that no node carries, so it **waits for ever** (the simulation prints "still waiting" at minute 40). This is the real failure "the build is stuck in the queue" that [doc 22 section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) describes: Jenkins waits for a node that does not exist.
- **Setup 2** has 0 executors on the built-in node and two agents with one executor each: two builds start at once and nothing waits more than 3 minutes. Still, `deploy-e` waits for ever.
- **Setup 3** gives `agent-1` two executors and adds `agent-3` with the label `k8s`: `deploy-e` starts at minute 0 and finishes at minute 1, three builds run together, and only `image-d` waits 3 minutes (its label `docker` is carried only by `agent-2`, which was busy with `build-c`). The lesson in an interview: **more executors shorten the queue, labels decide who is eligible, and a label nobody carries blocks a job for ever.**

**5. How an agent connects.** The Docker install page of Jenkins publishes two ports: 8080 for the web page and 50000, described there as the inbound agent port (optional). An agent that connects in to the controller uses the second. The agent is a small Java program that keeps the connection open and runs what the controller sends. A container can act as an agent as well: this is the idea behind the `agent { docker ... }` line of [doc 22](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), where the build steps run inside a container started from an image. None of it could be run here, because no Jenkins and no agent were available.

### Connecting back

The simple version said "one boss, many workers, hands, and stickers". The diagram draws them: the controller with its queue and home folder, three agents with executors and labels. The simulation proves the three rules that matter: more executors shorten the wait, labels decide eligibility, and a label nobody carries means the build never starts. [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace) opens up what a job is and what lives in the workspace; [section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) explains why the red box (0 executors) is a security rule and not only a speed rule.
