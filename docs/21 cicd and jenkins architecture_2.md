# 21 — CI/CD fundamentals and Jenkins architecture, part 2 of 3: jobs, triggers and the measured webhook

Part 1 explained CI/CD and the controller, agents, executors and labels ([section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is), [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)). This part opens up **what a job is** ([section 4](#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)), lists **the ways a build starts** and shows the exact shape of the remote trigger URL that the webhook receiver of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) calls ([section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream)), and then **measures** polling against a webhook with a real git repository ([section 6](#6-why-a-webhook-beats-polling-measured)). As in part 1, no Jenkins ran: the measurements use real git and real `curl`; the web server is a labelled stand-in.

**Common questions about this part, and where each one is answered:**

- What is the difference between a freestyle job, a pipeline, a multibranch pipeline and an organization folder? → [section 4](#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)
- What do plugins, credentials and the workspace each hold, and where do they live? → [section 4](#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)
- What does `H/15 * * * *` mean, and why is the `H` there? → [section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream)
- Which URL does a script call to start a build, and what does it need? → [section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream)
- Why does the remote trigger use a user name and an API token instead of a password? → [section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream)
- How much faster is a webhook than polling, and what does polling cost? → [section 6](#6-why-a-webhook-beats-polling-measured)
- Why can polling start fewer builds than there were pushes? → [section 6](#6-why-a-webhook-beats-polling-measured)

---

## 4. Jobs against pipelines, plugins, credentials and the workspace

### Simple version

A **job** is a saved recipe in Jenkins: a name, what to run, and when. Every time the recipe runs, that run is a **build**, with a number (#1, #2, #3) and its own log. A **pipeline** job writes the recipe as a file (the Jenkinsfile) kept in git. **Plugins** are add-ons that give Jenkins its abilities (git, Docker, pipelines). **Credentials** are the passwords and keys Jenkins keeps in a locked box and hands to a build only when needed. The **workspace** is the folder on the worker where one job's files are laid out during a build.

### Real-life example

A job is a recipe card pinned in the kitchen; a build is one cooking of that recipe, with a ticket number. Plugins are the kitchen appliances: Jenkins arrives as an empty kitchen and each plugin adds an oven or a mixer. Credentials are the keys to the storeroom, kept in the manager's safe: the cook gets the key for the length of one task and the cook's apron has no pocket for it (the log hides it). The workspace is the cook's own table: each recipe gets a clean table, and what is left on it can help (or confuse) the next cooking.

### Real-world use case

A team has three kinds of work. A small utility script is built by a **freestyle** job someone clicked together years ago. The Accounts API has a **pipeline** job whose Jenkinsfile lives in the repository, so a pull request can change how the app is built and get reviewed. A larger service with many branches uses a **multibranch pipeline**: Jenkins finds every branch and pull request that has a Jenkinsfile and gives each its own build. All three use the same credentials store, so a registry password is kept in one place and never written into a file in git.

### Technical deep dive

![A job, its builds and its workspace](../diagrams/doc21_job_workspace.png)

**How to read this diagram:** the purple box on the left is the controller's `JENKINS_HOME` folder. Inside it, `jobs/accounts-api-pipeline/` holds `config.xml` (the job definition), `nextBuildNumber`, and a `builds/` folder with one numbered folder per build (log and results), plus `1/archive/` for kept artifacts. Beside the jobs are `credentials.xml` (encrypted), `plugins/`, `secrets/` and `users/`. The green box on the right is the agent's workspace: the checked-out `Jenkinsfile`, the code (`app/`, `tests/`), the result `report.xml` and a `workspace@tmp/` folder for step scripts. The black arrow says the code is fetched into the workspace for the run; the blue arrow says the log, the test report and the archived files are sent back to the controller. The amber box says a build is one run of the job, numbered, with a result, a log and the name of who started it.

**1. The kinds of job.** The Jenkins documentation names these in the Remote Access API page (a trigger on a Multibranch Pipeline or an Organization Folder starts a scan) and on the Pipeline pages:

| kind | where the steps are defined | what one run is | when to use it |
|---|---|---|---|
| freestyle project | clicked together in the web page (a list of build steps) | one build | old jobs, tiny utilities; hard to review, hard to copy |
| Pipeline | a script: pasted in the job ("Pipeline script"), or read from git ("Pipeline script from SCM") | one build, with stages | most jobs; prefer the version from git |
| Multibranch Pipeline | a `Jenkinsfile` in each branch of one repository | one build per branch or pull request | repositories where each branch should be tested on its own |
| Organization Folder | scans a whole organisation or account of a code host and creates a multibranch pipeline for each repository with a Jenkinsfile | many multibranch jobs | a team with dozens of repositories |

For the Accounts API the job is **`accounts-api-pipeline`** (the name every doc of the series uses). [Doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines) shows how a multibranch pipeline finds the Jenkinsfile of each branch.

**2. A pipeline job stores very little.** `config.xml` holds the definition (where to find the Jenkinsfile, what triggers the job); the real instructions are in git, fetched at the start of every build. That is why the Jenkinsfile can be reviewed, versioned and rolled back like code, and why "Pipeline script from SCM" is the form this series uses.

**3. Plugins.** Jenkins core is small; almost everything else is a plugin: pipelines, git, credentials binding, Docker support, test result display. Each plugin has an **id** (for example `workflow-aggregator` for the whole Pipeline suite, `git`, `docker-workflow`), shown on its page at plugins.jenkins.io. Installed plugins live in the `plugins/` folder of `JENKINS_HOME`. A missing plugin is the cause of the "No such DSL method" failure in [doc 22 section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures): the step belongs to a plugin that is not installed. [section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up) shows how the list of plugins is kept in a file next to the Dockerfile.

**4. Credentials.** The Jenkins documentation (Using credentials, fetched for this doc) lists the credential kinds: secret text, username and password, secret file, SSH username with private key, certificate, and Docker host certificate authentication. The documentation also says credentials are stored **encrypted on the controller**, that pipelines refer to them **only by credential id**, and that this makes the secret hard to expose to users. Two scopes exist: global (for a pipeline project and everything below it) and system (for Jenkins itself, for example mail or an agent connection). The ids used in this series are made up and fixed: `registry-creds` (username and password), `api-token` (secret text), `kubeconfig-file` (secret file), `git-https` (username and password). [Doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) shows how a pipeline uses them and how the log hides them.

**5. The workspace.** For each build the agent has a folder named after the job (`workspace/accounts-api-pipeline/`), where the code is checked out and the steps run. Files left there by an earlier build stay there until something deletes them, which explains "it works on the second run" surprises; the cure is to start from a clean folder or to clean up at the end (the `post { cleanup }` condition of [doc 22 section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)). A temporary folder next to it, `workspace@tmp`, holds the shell scripts the steps generate (the stand-in of doc 22 does the same, shown in [doc 22 section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps)). **Artifacts** that must outlive the workspace are copied by `archiveArtifacts` to the build's own folder on the controller (`builds/N/archive/`); anything bigger or longer-lived goes to an artifact repository such as Artifactory ([doc 26](26%20artifactory%20fundamentals_1.md)), which is why the Jenkins documentation advises off-loading files from the controller.

**6. The layout on disk, from the documentation.** The documentation pages "Configuring the System" and "Architecting for Scale" say that the `JENKINS_HOME` folder is the root where Jenkins keeps what it needs to build and archive, and that its default location differs by install method:

| install method | default JENKINS_HOME |
|---|---|
| running the `.war` file yourself | `~/.jenkins` |
| Debian or Ubuntu package | `/var/lib/jenkins` |
| Windows installer | `C:\ProgramData\Jenkins\.jenkins` |
| the official container image | `/var/jenkins_home` (the Docker install page mounts a volume there) |

(`sample from https://www.jenkins.io/doc/book/managing/system-configuration/ and https://www.jenkins.io/doc/book/installing/docker/, not run here`.) A configurable system property lets the `builds` folder of a job be moved elsewhere, for example to a faster disk; the page "Jenkins Features Controlled with System Properties" shows `jobs/JOB_NAME/builds`, which is the path in the diagram.

**7. What a real run leaves behind: the nearest thing that was run.** [Doc 22 section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps) shows the folder that the stand-in runner of doc 22 left for a real run of a small pipeline (`nextBuildNumber`, `lastResult`, `workspace/report.xml`, `builds/1/archive/`). It is **not** a real Jenkins folder and not every real file is there, but the shape (job folder, build numbers, archive, a workspace beside) is the one in the diagram.

### Connecting back

The simple version said "a job is a recipe, a build is one cooking, plugins are appliances, credentials are keys in a safe, the workspace is the cook's table". The table lists the four kinds of job, the numbered points say where each of the other four lives (`plugins/`, the encrypted credentials with the id as the only handle, the workspace on the agent, the archive on the controller), and the diagram draws both sides of the connection. [section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream) says how a build of such a job is started.

---

## 5. How a build starts: manual, polling, schedule and upstream

### Simple version

A build needs something to **start** it. Someone presses **Build Now**; or a **clock** starts it ("every night at 2"); or Jenkins **asks the code host** every few minutes whether there is anything new (**polling**); or the code host **calls Jenkins** the moment code is pushed (a **webhook**); or another job finishes and starts this one (**upstream**); or a script **calls Jenkins' web address** to start it. All of them end in the same waiting line.

### Real-life example

Five ways to get a pizza made. You walk in and ask (button). The shop bakes one every evening at six whether you are hungry or not (cron). A delivery boy phones the shop every five minutes asking "any new order?" (polling). The customer phones in the moment they order (webhook). When the dough is ready the dough room tells the pizza room to start (upstream). And a regular customer sends a signed order slip through the letterbox (the REST call with a token): the slip must carry a name and a valid stamp or it is thrown away.

### Real-world use case

The Accounts API pipeline starts when someone pushes to the repository (a webhook, [section 6](#6-why-a-webhook-beats-polling-measured)), and also every night at around 2 am, to catch breakage caused by something outside the code, such as a package that was updated upstream (cron). If the code host cannot reach the Jenkins server (for example, Jenkins is inside a company network), polling is the fallback. The webhook receiver of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) sits between the code host and Jenkins, checks the signature and then calls the **remote trigger URL** described below.

### Technical deep dive

![Five ways a build starts](../diagrams/doc21_triggers.png)

**How to read this diagram:** on the left, five boxes, one per way to start a build: a person (the Build Now button), cron (a clock), pollSCM (Jenkins asks the repository), webhook (the repository calls Jenkins) and upstream or REST (another job finishes, or a script posts to `/job/NAME/build`). All five arrows end in the same amber box, the build queue. From the queue, one arrow goes to an agent, which runs the Jenkinsfile. The note says that polling and cron start a build by the clock, a webhook by the event.

**1. The three triggers a Jenkinsfile can declare.** The Pipeline Syntax page lists exactly three: `cron`, `pollSCM` and `upstream`, and says that for pipelines connected to GitHub or Bitbucket, a trigger may be unnecessary because webhook-based integration is probably in place already. The examples from that page:

```
triggers { cron('H */4 * * 1-5') }
triggers { pollSCM('H */4 * * 1-5') }
triggers { upstream(upstreamProjects: 'job1,job2', threshold: hudson.model.Result.SUCCESS) }
```

(`sample from the Jenkins Pipeline Syntax page, https://www.jenkins.io/doc/book/pipeline/syntax/, not run here`.)

**What each line does:**

- Line 1: `cron` starts the job by the clock. The string is a cron line with five fields: minute, hour, day of month, month, day of week. `H */4 * * 1-5` means "at a hashed minute, every 4 hours, on days 1 to 5 of the week", which is Monday to Friday.
- Line 2: `pollSCM` has the same five fields, but at each time Jenkins does not build; it **asks the repository** whether something changed, and builds only if it did.
- Line 3: `upstream` starts this job when the named jobs (`job1`, `job2`) finish with at least the given result (`SUCCESS`).

The stand-in runner of [doc 22](22%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools) accepts a `triggers` block and says plainly `[minirunner] triggers block ignored: this stand-in has no scheduler`: no trigger was exercised by a scheduler in this doc.

**2. The five fields and the `H`.** A cron line is five fields; this table is the one to learn:

| line | when it starts |
|---|---|
| `0 2 * * *` | at 02:00 every day |
| `*/15 * * * *` | at minutes 0, 15, 30 and 45 of every hour |
| `H/15 * * * *` | every 15 minutes, at an offset chosen per job |
| `H H * * 1-5` | once a day on weekdays, at a minute and hour chosen per job |
| `45 9-16/2 * * 1-5` | at minute 45 of the hours 9, 11, 13 and 15 on weekdays (the example on the Pipeline Syntax page is written `cron('45 9-16/2 * * 1-5')`) |

The `H` stands for "hash": Jenkins replaces it with a number taken from the job's name, so that a hundred jobs with the same line do not all start in the same minute and flatten the controller. The imitation below shows the idea only (it uses a different hash than Jenkins, and this doc did not fetch Jenkins' own description of `H`; the point to remember is "spread the load"). It is `jenkins/model/cron_h_spread.py`:

```
 1  """teaching imitation of the H symbol in a Jenkins cron line. it is NOT the hash Jenkins uses.
 2  Jenkins replaces H with a number taken from a hash of the job name, so jobs with the same line
 3  do not all start at the same minute. this script uses crc32 of the job name to show the idea."""
 4  import zlib
 5
 6  jobs = [f"service-{c}-pipeline" for c in "abcdefghij"]
 7  print("line '*/15 * * * *' (no H): every job starts at the same minutes")
 8  for j in jobs[:3]:
 9      print(f"  {j:<20} minutes 0 15 30 45")
10  print("line 'H/15 * * * *' (H): each job gets its own offset inside the 15 minutes")
11  for j in jobs:
12      off = zlib.crc32(j.encode()) % 15
13      print(f"  {j:<20} minutes {off} {off + 15} {off + 30} {off + 45}")
```

**What each part does:**

- Lines 1 to 3 say it is an imitation, not Jenkins' hash. Line 4 imports `zlib`, which provides `crc32`.
- Line 6 makes ten job names, `service-a-pipeline` to `service-j-pipeline`.
- Lines 7 to 9 print the "no H" case: the same minutes (0, 15, 30, 45) for the first three jobs.
- Lines 10 to 13 print the "H" case for all ten: `crc32` of the name, modulo 15, is the job's offset, and the four start minutes are that offset plus 0, 15, 30 and 45.

```
line '*/15 * * * *' (no H): every job starts at the same minutes
  service-a-pipeline   minutes 0 15 30 45
  service-b-pipeline   minutes 0 15 30 45
  service-c-pipeline   minutes 0 15 30 45
line 'H/15 * * * *' (H): each job gets its own offset inside the 15 minutes
  service-a-pipeline   minutes 9 24 39 54
  service-b-pipeline   minutes 2 17 32 47
  service-c-pipeline   minutes 3 18 33 48
  service-d-pipeline   minutes 0 15 30 45
  service-e-pipeline   minutes 7 22 37 52
  service-f-pipeline   minutes 11 26 41 56
  service-g-pipeline   minutes 12 27 42 57
  service-h-pipeline   minutes 14 29 44 59
  service-i-pipeline   minutes 11 26 41 56
  service-j-pipeline   minutes 9 24 39 54
```

**How to read this output:** the first block shows three jobs that all start at 0, 15, 30 and 45: at those minutes the controller gets three builds at once (with a hundred jobs, a hundred). The second block shows ten jobs spread over offsets 0, 2, 3, 7, 9, 11, 12 and 14 (two pairs share an offset by chance): the same load, spread over the quarter hour. This is the whole reason for the `H`.

**3. Polling: what it costs and what it misses.** `pollSCM` is a loop: at every time the cron line names, Jenkins asks the repository for the latest commit and compares it with the last one it built. Two things follow. The wait between a push and the start of the build is anything from 0 up to the polling interval, and in real Jenkins the interval is minutes, not seconds. And every poll is a request to the code host, whether anything changed or not. [section 6](#6-why-a-webhook-beats-polling-measured) measures both. The Jenkins community has a long list of problems with polling (builds started twice, builds started with no change); one of the answers there is to stop polling and let the code host send events instead.

**4. Starting a build from a script: the remote trigger URL.** This is the part the webhook receiver of [doc 24 section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) uses. The Jenkins Remote Access API page (fetched for this doc) says: for a job **without parameters** perform an HTTP **POST** on `JENKINS_URL/job/JOB_NAME/build`; for a job **with parameters** use `buildWithParameters`, passing each parameter as `--data name=value`. The response carries a `Location` header that points at the **queue item** of the new build, not at the build itself, and for a multibranch pipeline or an organization folder the same URL triggers a **scan**. For the Accounts API the two URLs are:

| job | URL | method | what it needs |
|---|---|---|---|
| without parameters | `JENKINS_URL/job/accounts-api-pipeline/build` | POST | `--user USER:TOKEN` |
| with parameters (`BRANCH`, `GIT_SHA`) | `JENKINS_URL/job/accounts-api-pipeline/buildWithParameters` | POST | `--user USER:TOKEN` and `--data BRANCH=main --data GIT_SHA=1dcebe6` |

(`sample from https://www.jenkins.io/doc/book/using/remote-access-api/, not run here`; the job name is this series' own.) The user name and the **API token** go in an HTTP **basic authentication** header: the Jenkins page on scripted clients says to use basic authentication with the user name and the API token (`https://www.jenkins.io/doc/book/system-administration/authenticating-scripted-clients/`). Why a token and not the password? A token belongs to one user, can be created and revoked one at a time without changing the password, and (the CSRF page and the remote access page both say so) a request that uses an API token **does not need a CSRF crumb**; a client that logs in with a password has to fetch a crumb and a session cookie first. A third way, a **job token** (the option "Trigger builds remotely" in the job's configuration, called with `?token=TOKEN_NAME` on the URL), exists for jobs that must be triggerable by someone without a Jenkins account; a community answer notes that a build started that way shows "Started by remote host" in the log instead of a user name. This doc did not run that variant.

**5. The same URLs against a stand-in.** Since no Jenkins runs here, the calls are made against a **small web server written for this doc** that answers the documented URL shapes. It is **not Jenkins**: its status codes for the unauthorised and unknown-job cases are the stub's own choices (the documentation states only the 201 with a `Location` header for a started build). It is `jenkins/triggers/trigger_stub.py`:

```
 1  """stand-in for the build-trigger part of the Jenkins REST API. it is NOT Jenkins.
 2  it answers the same URL shapes the Jenkins docs describe for starting a build:
 3    POST /job/NAME/build                      a job without parameters
 4    POST /job/NAME/buildWithParameters?k=v    a job with parameters
 5  it checks HTTP basic authentication (user name and API token), answers 201 with a Location
 6  header that points at a queue item, and prints one line per request it receives."""
 7  import base64, sys
 8  from http.server import BaseHTTPRequestHandler, HTTPServer
 9  from urllib.parse import urlparse, parse_qs
10
11  USER, TOKEN = "ani", "api-token-not-real"        # made-up values
12  JOB = "accounts-api-pipeline"
13  queue_id = 100
14
15
16  class Handler(BaseHTTPRequestHandler):
17      def reply(self, code, text="", headers=None):
18          self.send_response(code)
19          for k, v in (headers or {}).items():
20              self.send_header(k, v)
21          self.end_headers()
22          self.wfile.write(text.encode())
23
24      def do_POST(self):
25          global queue_id
26          url = urlparse(self.path)
27          size = int(self.headers.get("Content-Length") or 0)
28          body = self.rfile.read(size).decode() if size else ""
29          want = "Basic " + base64.b64encode(f"{USER}:{TOKEN}".encode()).decode()
30          who = "anonymous"
31          if self.headers.get("Authorization") == want:
32              who = USER
33          print(f"[stub] POST {url.path} query={url.query!r} body={body!r} user={who}", flush=True)
34          if who == "anonymous":
35              return self.reply(401, "authentication required\n", {"WWW-Authenticate": 'Basic realm="stub"'})
36          if url.path not in (f"/job/{JOB}/build", f"/job/{JOB}/buildWithParameters"):
37              return self.reply(404, "no such job or endpoint\n")
38          params = {k: v[0] for k, v in parse_qs(url.query + "&" + body).items()}
39          queue_id += 1
40          print(f"[stub] queued item {queue_id} with parameters {params}", flush=True)
41          self.reply(201, "", {"Location": f"http://127.0.0.1:{self.server.server_port}/queue/item/{queue_id}/"})
42
43      def log_message(self, *a):
44          pass
45
46
47  if __name__ == "__main__":
48      HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
```

**What each part does:**

- Lines 1 to 6 say what it is: a stand-in for the build-trigger part, answering `POST /job/NAME/build` and `POST /job/NAME/buildWithParameters?k=v`, checking basic authentication, answering 201 with a `Location`.
- Lines 7 to 9 import the standard-library pieces: `base64` to build the expected header, the HTTP server classes, and URL parsing.
- Lines 11 to 13: made-up credentials (`ani` and `api-token-not-real`), the one job name `accounts-api-pipeline`, and a counter for queue item numbers that starts at 100.
- Lines 16 to 22: one handler class, with a helper `reply` that sends a status code, any headers, and a body.
- Lines 24 to 28: `do_POST` reads the path, the query string and the body (curl's `--data` arrives in the body).
- Lines 29 to 33: the expected header is `Basic ` followed by base64 of `user:token`; if the request's `Authorization` header equals it, the caller is `ani`, otherwise `anonymous`; one log line per request is printed.
- Lines 34 and 35: an anonymous caller gets **401** and a `WWW-Authenticate` header, which is how a server tells a client "log in".
- Lines 36 and 37: any path other than the two known ones gets **404**.
- Line 38: parameters are collected from the query string and the body together.
- Lines 39 to 41: a valid request gets the next queue number and a **201 Created** with a `Location` header, shaped like `/queue/item/101/`.
- Lines 43 and 44 silence the default access log; lines 47 and 48 start the server on the port given as the first argument.

The demo script that starts it and calls it (`jenkins/triggers/trigger_demo.sh`):

```
 1  #!/bin/bash
 2  # starts trigger_stub.py on a local port and calls it the way a webhook receiver would
 3  # usage: trigger_demo.sh PORT        everything is local, the stub stands in for Jenkins
 4  PORT=${1:-21401}
 5  HERE=$(cd "$(dirname "$0")" && pwd)
 6  python3 "$HERE/trigger_stub.py" "$PORT" &
 7  STUB=$!
 8  trap 'kill $STUB 2>/dev/null' EXIT
 9  for i in $(seq 1 30); do curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break; sleep 0.2; done
10  B="http://127.0.0.1:$PORT/job/accounts-api-pipeline"
11  show() { echo; echo "\$ $*"; "$@" -s -o /dev/null -D - | grep -E "^(HTTP|Location|WWW-Auth)"; }
12  show curl -X POST "$B/build"
13  show curl -X POST "$B/build" --user ani:wrong-token
14  show curl -X POST "$B/build" --user ani:api-token-not-real
15  show curl -X POST "$B/buildWithParameters" --user ani:api-token-not-real --data BRANCH=main --data GIT_SHA=1dcebe6
16  show curl -X POST "http://127.0.0.1:$PORT/job/other-job/build" --user ani:api-token-not-real
```

**What each part does:**

- Lines 1 to 3: what it is and the usage; the port defaults to 21401, inside doc 21's range.
- Lines 4 to 8: choose the port, find the folder of the script, start the stub in the background, remember its process id, and make sure it is killed when the script ends (`trap ... EXIT`).
- Line 9: wait up to 6 seconds until the stub answers a `GET`, so the first call does not race the start.
- Line 10 sets the base URL of the job. Line 11 defines `show`, which prints the command after a `$ ` and runs it quietly (`-s`, body to `/dev/null`) while printing the response headers (`-D -`) filtered to the status line, `Location` and `WWW-Authenticate`; the `$ ` line therefore leaves out the `-s -o /dev/null -D -` that `show` adds.
- Lines 12 to 16: five calls: no credentials; wrong token; the right token; the parameterised URL with two parameters; and a different job name.

```

$ curl -X POST http://127.0.0.1:21401/job/accounts-api-pipeline/build
[stub] POST /job/accounts-api-pipeline/build query='' body='' user=anonymous
HTTP/1.0 401 Unauthorized
WWW-Authenticate: Basic realm="stub"

$ curl -X POST http://127.0.0.1:21401/job/accounts-api-pipeline/build --user ani:wrong-token
[stub] POST /job/accounts-api-pipeline/build query='' body='' user=anonymous
HTTP/1.0 401 Unauthorized
WWW-Authenticate: Basic realm="stub"

$ curl -X POST http://127.0.0.1:21401/job/accounts-api-pipeline/build --user ani:api-token-not-real
[stub] POST /job/accounts-api-pipeline/build query='' body='' user=ani
[stub] queued item 101 with parameters {}
HTTP/1.0 201 Created
Location: http://127.0.0.1:21401/queue/item/101/

$ curl -X POST http://127.0.0.1:21401/job/accounts-api-pipeline/buildWithParameters --user ani:api-token-not-real --data BRANCH=main --data GIT_SHA=1dcebe6
[stub] POST /job/accounts-api-pipeline/buildWithParameters query='' body='BRANCH=main&GIT_SHA=1dcebe6' user=ani
[stub] queued item 102 with parameters {'BRANCH': 'main', 'GIT_SHA': '1dcebe6'}
HTTP/1.0 201 Created
Location: http://127.0.0.1:21401/queue/item/102/

$ curl -X POST http://127.0.0.1:21401/job/other-job/build --user ani:api-token-not-real
[stub] POST /job/other-job/build query='' body='' user=ani
HTTP/1.0 404 Not Found
```

**How to read this output:**

- Call 1 (no `--user`): the stub logs `user=anonymous` and answers `401 Unauthorized` with `WWW-Authenticate: Basic ...`. A real Jenkins protects its trigger URLs too, and a call without a user is refused, in its own way.
- Call 2 (right user, wrong token): also `anonymous` and 401. The server cannot tell "no token" from "bad token", and it should not say which.
- Call 3 (right token): the stub logs `user=ani`, queues item 101 with no parameters, and answers `201 Created` with `Location: http://127.0.0.1:21401/queue/item/101/`. In real Jenkins, the same kind of URL names the queue item, which becomes a build when an executor is free.
- Call 4: `buildWithParameters` with `BRANCH=main` and `GIT_SHA=1dcebe6`: the log line shows the body `BRANCH=main&GIT_SHA=1dcebe6` and the parameters as a dictionary, and item 102 is queued. These are the two parameters the receiver of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) passes.
- Call 5: another job name gets 404.

**6. The `upstream` and `cron` triggers in the same file.** For the Accounts API the sensible declaration is a nightly `cron('H 2 * * *')` plus the webhook, and no `pollSCM`. [Doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) does not enable any trigger inside the Jenkinsfile, because the webhook calls the URL above.

### Connecting back

The simple version said "six ways to start a build, one waiting line". The diagram draws five arrows into one queue; the table says what a cron line means and the `H` imitation shows why the symbol exists; the stand-in server shows the exact calls (URL, method, credentials, parameters, the `Location` header) that a script makes, with the answers a refused or accepted call gets. [section 6](#6-why-a-webhook-beats-polling-measured) now measures the difference between the clock-driven way (polling) and the event-driven way (webhook).

---

## 6. Why a webhook beats polling, measured

### Simple version

**Polling** is a person who walks to the mailbox every ten minutes to see whether a letter came. A **webhook** is the postman ringing your doorbell when he arrives. Walking to the mailbox costs effort even when nothing is there, and a letter can sit for up to ten minutes. The doorbell costs nothing when nothing comes and tells you at once when something does.

### Real-life example

Two neighbours wait for a parcel. One checks the porch every 4 minutes all day. The other asked the courier to ring the bell. Over a day the first neighbour makes 360 trips, finds the parcel on average two minutes after it arrived, and sometimes finds two parcels at once. The second makes no trips, and never waits.

### Real-world use case

A code host such as GitHub can be told: "when someone pushes, send an HTTP request to this address". The receiver of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) accepts that request, verifies the signature, and calls the remote trigger URL of [section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream). With a hundred repositories and polling every minute, Jenkins would make six thousand requests an hour to the code host just to hear "nothing new" almost every time; with webhooks it makes none, and every push starts a build within a second.

### Technical deep dive

![Measured: polling against a webhook](../diagrams/doc21_poll_vs_webhook.png)

**How to read this diagram:** each of the five rows is one push of a commit. The long amber bar is how many milliseconds passed until a polling loop (asking every 4 seconds) first saw that commit; the short green bar is how many milliseconds passed until the hook was called. Polling waits between about 1.6 and 3.5 seconds here, depending on where in the 4-second cycle the push fell; the hook waits about 26 to 28 milliseconds every time. The two notes say what the numbers mean: polling's wait is anywhere from 0 to the interval, and real Jenkins polls every few minutes, so the same gap there is minutes.

**1. The experiment.** It is one shell script, `jenkins/triggers/poll_vs_webhook.sh`, run for real. **What is real:** a git repository, a `git ls-remote` polling loop, a `post-receive` hook that git itself runs after every push, five real commits and pushes, and the timestamps. **What stands in:** the code host is a local bare repository (a repository with no working files, the kind a server keeps), and no Jenkins exists: "the build would start" is the moment the poller or the hook sees the commit. [Section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream)'s stand-in server plays the part of the trigger URL; here only the *waiting time before the request* is measured.

```
 1  #!/bin/bash
 2  # poll_vs_webhook.sh: measure how long a push waits before a build would start, with polling and with a push hook
 3  # everything is local and real except Jenkins: a bare git repository plays the code host,
 4  # git ls-remote in a loop plays "Poll SCM", and a post-receive hook plays the webhook
 5  # usage: poll_vs_webhook.sh [poll_interval_seconds]
 6  INTERVAL=${1:-4}
 7  W=$(mktemp -d /tmp/d14-trig.XXXXXX)
 8  cd "$W" || exit 1
 9  git init -q --bare host.git
10  git clone -q host.git dev 2>/dev/null
11  cd dev && git config user.email t@example.com && git config user.name tester
12  echo 0 > f.txt && git add f.txt && git commit -q -m first && git push -q origin HEAD:main 2>/dev/null
13  cd ..
14  now_ms() { date +%s%3N; }
15
16  # the webhook side: the host runs this by itself after every push, with "old new ref" on stdin
17  cat > host.git/hooks/post-receive <<HOOK
18  #!/bin/sh
19  while read old new ref; do echo "\$(date +%s%3N) \$new" >> $W/hook.log; done
20  HOOK
21  chmod +x host.git/hooks/post-receive
22
23  # the polling side: ask the host for the newest commit on main every INTERVAL seconds
24  : > poll.log
25  (
26    while [ ! -f stop ]; do
27      echo "$(now_ms) $(git ls-remote host.git refs/heads/main | cut -f1)" >> poll.log
28      sleep "$INTERVAL"
29    done
30  ) &
31  POLLER=$!
32
33  # five pushes at fixed pauses (seconds); two of them fall inside one poll interval on purpose
34  : > pushes.log; : > hook.log
35  cd dev
36  i=0
37  for pause in 1.3 2.9 0.6 3.7 1.1; do
38    sleep "$pause"; i=$((i + 1))
39    echo "$i" > f.txt && git add f.txt && git commit -q -m "change $i"
40    sha=$(git rev-parse HEAD)
41    echo "$(now_ms) $sha" >> ../pushes.log
42    git push -q origin HEAD:main 2>/dev/null
43  done
44  cd ..
45  sleep $((INTERVAL + 1))
46  touch stop; wait $POLLER 2>/dev/null
47
48  # the report: for every push, the first poll that sees it (or a newer commit) and the hook call for it
49  python3 - <<'PY'
50  pushes = [l.split() for l in open("pushes.log")]
51  polls = [l.split() for l in open("poll.log") if len(l.split()) == 2]
52  hooks = {h.split()[1]: int(h.split()[0]) for h in open("hook.log")}
53  shas = [s for _, s in pushes]
54  print(f"{'push':<5}{'polling_wait_ms':>17}{'webhook_wait_ms':>17}")
55  seen_builds = []
56  for n, (t, s) in enumerate(pushes):
57      t = int(t)
58      later = set(shas[n:])
59      first = next((int(pt), ph) for pt, ph in polls if int(pt) >= t and ph in later)
60      if first[1] not in seen_builds:
61          seen_builds.append(first[1])
62      print(f"{n + 1:<5}{first[0] - t:>17}{hooks[s] - t:>17}")
63  print()
64  print(f"polling asked the host {len(polls)} times and would start {len(seen_builds)} builds for {len(pushes)} pushes")
65  print(f"the hook was called {len(hooks)} times and would start {len(hooks)} builds for {len(pushes)} pushes")
66  PY
67  rm -rf "$W"
```

**What each part does:**

- Lines 1 to 5: comments saying what it measures, what is real and what stands in; the usage line says the poll interval is the first argument. Line 6 sets it (default 4 seconds).
- Lines 7 to 13: make a throw-away folder; create the bare repository `host.git` (the code host) and a clone `dev` (the developer's copy); make the first commit and push it, then go back up.
- Line 14 defines `now_ms`, the clock in milliseconds.
- Lines 16 to 21: the **webhook side**. Git runs `hooks/post-receive` on the host by itself after every push, with one line per updated branch on its input (`old new ref`). This hook appends the time and the new commit id to `hook.log`, which is all a real webhook does before it makes its HTTP request.
- Lines 23 to 31: the **polling side**. A loop, in the background, writes the time and the answer of `git ls-remote host.git refs/heads/main` (the commit id the host has for `main`) to `poll.log` every `INTERVAL` seconds, until a file named `stop` appears.
- Lines 33 to 43: five pushes, after pauses of 1.3, 2.9, 0.6, 3.7 and 1.1 seconds. Each commit is made, the time and commit id are recorded in `pushes.log`, then it is pushed. Two of the pauses are short on purpose, so two pushes can fall inside one poll interval.
- Lines 44 to 46: wait one more interval, stop the poller.
- Lines 48 to 66: a short python report (line 67 removes the throw-away folder). For each push it finds the first poll at or after the push that sees this commit **or a newer one**, and the hook call for the commit; it prints both waits, then counts the polls, the builds polling would start, and the hook calls.

```
push   polling_wait_ms  webhook_wait_ms
1                 2565               20
2                 3528               23
3                 2771               26
4                 2926               23
5                 1675               21

polling asked the host 4 times and would start 3 builds for 5 pushes
the hook was called 5 times and would start 5 builds for 5 pushes
```

**How to read this output:**

- Each row is one push: `polling_wait_ms` is the time until a poll saw it, `webhook_wait_ms` the time until the hook ran. Polling's numbers (1.6 to 3.5 seconds) all lie inside the 4-second interval, and they vary because a push lands at a different point of the cycle each time; the hook's numbers are all 26 to 28 milliseconds, the cost of git starting the hook script.
- The last two lines are the cost. The poller asked the host **4 times** and would have started **3 builds for 5 pushes**: pushes that landed between two polls were seen as one change, so one build covers more than one commit. The hook was called **5 times** for 5 pushes, one build each. Neither is "wrong", but they are different: with polling you cannot say "a build for every commit", and if something breaks, the culprit is one of several commits.
- The numbers are from this one run on this machine and will differ on yours; the shape (milliseconds against up to an interval, a build per push against fewer) will not. The comparison to real Jenkins is by scale: a real polling interval of 5 minutes (`H/5 * * * *`) means a wait of 0 to 5 minutes, and every poll is a request even when there is nothing new.

**2. What a webhook needs, and what can go wrong.** A webhook needs three things: the code host must be able to reach a URL on the Jenkins side (or on a receiver in front of it, as in [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)); the receiver must prove the call is genuine (a shared secret and a signature, as [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) shows with the signature check of the FastAPI series); and the trigger URL needs the user and token of [section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream). When Jenkins is behind a company firewall the code host cannot call it, and polling is the answer: polling needs only an outgoing connection. That is the interview answer to "why would you ever poll?".

**3. Polling and webhook together.** Many teams keep both: the webhook for speed and a slow `pollSCM('H/30 * * * *')` or a nightly `cron` as a safety net, in case a webhook is lost (a code host outage, a firewall change). Doc 24 keeps only the webhook and the nightly cron ([section 5](#5-how-a-build-starts-manual-polling-schedule-and-upstream), point 6).

### Connecting back

The simple version said "polling is walking to the mailbox, a webhook is the doorbell". The measurement gives the numbers: about 2.7 seconds on average against about 27 milliseconds, four requests that found news only some of the time against one call per push, and three builds against five. The `post-receive` hook shows that a "webhook" is no magic: the host runs a program (or sends a web request) at the moment of the push. [section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up) now shows how to set up the Jenkins that receives all this.
