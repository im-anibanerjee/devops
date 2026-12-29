# 21 — CI/CD fundamentals and Jenkins architecture, part 3 of 3: installing, securing, and what was really run

Parts 1 and 2 explained the architecture, the jobs and the triggers. This part shows **how Jenkins is installed for learning** and what the first start looks like ([section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)), the **security basics** that stop a build server from becoming the weakest door in the company ([section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)), a plain list of **what was run, what stood in and what was not run** ([section 9](#9-how-the-output-in-this-doc-was-actually-captured)), and the **interview questions** ([section 10](#10-interview-questions-and-practice-questions)). The install section is where the honest result of the attempt to get a real Jenkins is recorded: it could not be obtained, so the install commands are labelled samples.

**Common questions about this part, and where each one is answered:**

- How is Jenkins installed (war, package, container), and what does the first-run wizard ask? → [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)
- How do I keep the list of plugins in a file? → [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)
- What is the initial admin password and where is it? → [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)
- Why not run builds on the controller, and what do the permissions control? → [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
- Why is basic authentication sent over HTTPS only? → [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
- Did a real Jenkins run for this doc? → [section 9](#9-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask, and where is the answer proved? → [section 10](#10-interview-questions-and-practice-questions)

---

## 7. Installing Jenkins for learning and the first-run set-up

### Simple version

You can install Jenkins in three common ways: download one big file (the **war**) and start it with Java; install it as an operating-system **package** that runs as a service; or run it as a **container** from the official image. For learning, the container is the neatest: one command to start, one folder (a volume) that holds everything, and you can throw it away. The first time Jenkins starts it prints a **one-time password** in its log; you paste it into a web page, choose plugins, and make your own admin user.

### Real-life example

Opening a new shop. You can build the shop yourself from a kit (the war), hire a fitting company that installs it as part of the building (the package), or rent a pop-up shop that arrives on a lorry (the container). The pop-up is the quickest to open and the quickest to remove. On the first morning the shop gives you a one-time key in a sealed envelope (the initial admin password); you use it once to open the door, then register your own key.

### Real-world use case

A team runs Jenkins as a container on a company server (or a Kubernetes cluster), with `/var/jenkins_home` on a disk that is backed up ([volumes and backups in doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)). The container image, the plugin list and the start command live in git, so a new Jenkins can be rebuilt on a new server in minutes. A newcomer learns on a laptop with the same files.

### Technical deep dive

**1. What was tried here, and the result: a real Jenkins could not be obtained.** One normal attempt per route, no workaround, no other hosts probed:

```
openjdk version "21.0.13.1" 2026-11-17
Apache Maven 3.9.11 (3e54c93a704957b63ee3494413a2b544fd3d825b)
Docker version 29.10.2, build 57d3ebd
```

**How to read this output:** the three tools that would be needed are present: Java 21 (the WAR page of the Jenkins documentation asks for Java 21 or later, so the machine would have been able to run the war), Maven (to download the war and plugins from a Maven repository) and Docker (to run the official image).

```
$ curl -sS -I https://repo.maven.apache.org/maven2/org/jenkins-ci/main/jenkins-war/maven-metadata.xml
curl: (56) CONNECT tunnel failed, response 403
HTTP/1.1 403 Forbidden (agent proxy: no rule or network setting allows this host)

$ curl -sS -I https://repo.jenkins-ci.org/public/org/jenkins-ci/main/jenkins-war/maven-metadata.xml
curl: (56) CONNECT tunnel failed, response 403
HTTP/1.1 403 Forbidden (agent proxy: no rule or network setting allows this host)
```

**How to read this output:** each block is a request for the file list (`maven-metadata.xml`) of `jenkins-war`, once on Maven Central (`repo.maven.apache.org`) and once on the Jenkins project's own repository (`repo.jenkins-ci.org`). Both end in `403 Forbidden (agent proxy: no rule or network setting allows this host)`. This is a **policy block of this workspace**: the outgoing connection is refused before it reaches the host. It is not an error of the Jenkins project, and it does not say the files are absent.

```
[ERROR] No plugin found for prefix 'dependency' in the current project and in the plugin groups [org.apache.maven.plugins, org.codehaus.mojo] available from the repositories [local (/root/.m2/repository), central (https://repo.mav
[ERROR] 
[ERROR] To see the full stack trace of the errors, re-run Maven with the -e switch.
[ERROR] Re-run Maven using the -X switch to enable full debug logging.
```

**How to read this output:** the command `mvn dependency:get -Dartifact=org.jenkins-ci.main:jenkins-war:2.516.3:war` could not even start, because Maven first has to download its own `dependency` plugin from the same blocked host; the message "No plugin found for prefix 'dependency'" is that. (The version number in the command is the one asked for; the attempt never got far enough to check that it exists.)

```
Error response from daemon: failed to resolve reference "docker.io/jenkins/jenkins:lts-jdk21": failed to do request: Head "https://registry-1.docker.io/v2/jenkins/jenkins/manifests/lts-jdk21": Forbidden (agent proxy: no rule or network setting allows this host)
```

**How to read this output:** `docker pull jenkins/jenkins:lts-jdk21` is refused at the Docker Hub registry (`registry-1.docker.io`) with the same policy message, as the shared rules of this series said it would be. Conclusion, stated plainly: **no real Jenkins ran for doc 21, 22 or 24.** Everything Jenkins-specific below is a labelled sample from the documentation, and the stand-ins of [section 9](#9-how-the-output-in-this-doc-was-actually-captured) do the rest. If you run the commands below on your own machine, you will get a real Jenkins, and the first thing to compare is the first-run log of point 4.

**2. The three ways to install, from the Jenkins documentation.**

| way | command or step | where JENKINS_HOME ends up | note |
|---|---|---|---|
| war file | download the war, then `java -jar jenkins.war --httpPort=8080`; browse to `http://localhost:8080` | `~/.jenkins` | needs Java 21 or later (the WAR page); the log is written to standard output |
| operating-system package | install the package (Debian, Red Hat and others), a service starts Jenkins | `/var/lib/jenkins` on Debian, Ubuntu and Red Hat | the service owns the log and the port settings |
| container | `docker run` of the official image, volume on `/var/jenkins_home` | `/var/jenkins_home` in the container | the neatest for learning and for rebuilding |

(`sample from https://www.jenkins.io/doc/book/installing/war-file/, https://www.jenkins.io/doc/pipeline/tour/getting-started/ and https://www.jenkins.io/doc/book/managing/system-configuration/, not run here`.)

**3. The container way, the commands in the Jenkins documentation.** The Docker page of the documentation first makes a network, then starts a second container that provides a Docker daemon (Docker in Docker, so Jenkins pipelines can run `docker build`), then builds a Jenkins image that has the Docker command line, then runs it. The commands, copied from that page (`sample from https://www.jenkins.io/doc/book/installing/docker/, not run here`):

```
docker network create jenkins

docker run --name jenkins-docker --rm --detach \
  --privileged --network jenkins --network-alias docker \
  --env DOCKER_TLS_CERTDIR=/certs \
  --volume jenkins-docker-certs:/certs/client \
  --volume jenkins-data:/var/jenkins_home \
  --publish 2376:2376 \
  docker:dind --storage-driver overlay2

docker build -t myjenkins:2.580.3-1 .

docker run --name jenkins --restart=on-failure --detach \
  --network jenkins --env DOCKER_HOST=tcp://docker:2376 \
  --env DOCKER_CERT_PATH=/certs/client --env DOCKER_TLS_VERIFY=1 \
  --publish 8080:8080 --publish 50000:50000 \
  --volume jenkins-data:/var/jenkins_home \
  --volume jenkins-docker-certs:/certs/client:ro \
  myjenkins:2.580.3-1
```

**What each part does:**

- `docker network create jenkins` makes a user-defined network so that the two containers can find each other by name ([doc 03 section on DNS](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)): the Jenkins container reaches the Docker daemon at the name `docker`.
- The first `docker run` starts `docker:dind`, a container that runs a Docker daemon. `--privileged` is what Docker in Docker needs and is a strong permission ([doc 05](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges) explains why you grant it rarely); `--network-alias docker` gives it the name `docker`; `DOCKER_TLS_CERTDIR` makes it generate TLS certificates in `/certs`; the two volumes share those certificates and the Jenkins home; `--publish 2376:2376` publishes the daemon's TLS port; `--rm` removes the container when it stops.
- `docker build ... .` builds `myjenkins`, the official image plus the Docker command line and two plugins (the Dockerfile on that page uses `jenkins-plugin-cli --plugins "docker-workflow json-path-api"` after installing the CLI); this series' own, smaller Dockerfile is in point 5.
- The second `docker run` starts Jenkins: `--restart=on-failure` restarts it if it crashes; `--network jenkins` joins the network; the three `DOCKER_*` variables point the Docker CLI inside Jenkins at the daemon container over TLS; `--publish 8080:8080` publishes the web page and `--publish 50000:50000` the inbound agent port; the two volumes are the Jenkins home (`jenkins-data`) and the certificates, read-only (`:ro`).

**4. The first start and the unlock page.** On the first start Jenkins writes an **initial admin password** to its console log, between two lines of asterisks, and to the file `/var/jenkins_home/secrets/initialAdminPassword`. The Docker page gives the command to read it without a shell in the container: `docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword` (`sample from https://www.jenkins.io/doc/book/installing/docker/, not run here`). This is what the log looks like, **written in the shape the documentation describes, with a made-up password; not a log of a real Jenkins** (the Kubernetes page of the documentation prints the same wording, "Jenkins initial setup is required. An admin user has been created and a password generated"):

```
*************************************************************

Jenkins initial setup is required. An admin user has been created and a password generated.
Please use the following password to proceed to installation:

0123456789abcdef0123456789abcdef

This may also be found at: /var/jenkins_home/secrets/initialAdminPassword

*************************************************************
```

(`sample in the shape described by https://www.jenkins.io/doc/book/installing/kubernetes/, not run here; the password is made up`.)

**How to read this output:** the two asterisk lines frame the part to copy. The password on its own line is the one-time key; the last line says where it is stored. You open `http://localhost:8080`, paste it into **Unlock Jenkins**, and the wizard goes on with three steps, named in the documentation: **Customizing Jenkins with plugins** (install the suggested set, or pick), **Creating the first administrator user**, and the instance address. After that the initial password no longer matters: the admin user you created is the one to use.

**5. This series' own learning files for a controller.** Three small files make a Jenkins you can rebuild from git. They are samples: they were **not built or started** here, because the base image cannot be pulled. `jenkins/controller/plugins.txt` lists the plugins:

```
 1  # one plugin id per line; a plugin id is the short name shown on plugins.jenkins.io
 2  # no version after the id means: the newest version that fits this Jenkins
 3  workflow-aggregator
 4  git
 5  credentials-binding
 6  docker-workflow
 7  junit
 8  timestamper
 9  ws-cleanup
10  matrix-auth
```

**What each line does:**

- Lines 1 and 2 are comments: one plugin id per line (the id is the short name on the plugin's page at plugins.jenkins.io), and no version after the id means the newest version that fits. The format of the plugin-manager tool is `ID:version` per line, and a bare id is accepted (the tool's README shows both).
- `workflow-aggregator` is the whole Pipeline suite (it brings in the pipeline steps and the Jenkinsfile support). `git` lets a job fetch code from a git repository. `credentials-binding` provides `withCredentials` ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)). `docker-workflow` provides `agent { docker ... }` and the `docker` steps. `junit` shows test results ([doc 22 section 4](22%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)). `timestamper` puts a time in front of log lines. `ws-cleanup` deletes the workspace. `matrix-auth` is the permission matrix of [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller).

`jenkins/controller/Dockerfile` builds an image that has them:

```
1  # a learning Jenkins controller image: the official LTS image plus a fixed list of plugins
2  # sample in the shape of the Jenkins docs and the plugin-manager README, not built here: Docker Hub is blocked
3  FROM jenkins/jenkins:lts-jdk21
4  # skip the first-run wizard: the admin user is created by you, not by the wizard
5  ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false"
6  # copy the plugin list and let jenkins-plugin-cli download each plugin and its dependencies
7  COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
8  RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
```

**What each line does:**

- Lines 1 and 2: comments saying it is a learning image, in the shape of the Jenkins Docker documentation and the plugin-manager README, and not built here.
- Line 3: start from the official LTS image on Java 21 (`lts-jdk21`; the documentation says the `lts` tags carry the long-term-support release, which is the more stable line).
- Line 4: a comment that the next line skips the first-run wizard; line 5 sets the Java option `-Djenkins.install.runSetupWizard=false` (the property appears in several public Dockerfiles; this doc did not verify it against the Jenkins documentation, and note that with the wizard off **you must configure security yourself**, [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)).
- Lines 6 to 8: a comment, then copy the plugin list into the image at `/usr/share/jenkins/ref/plugins.txt` and run `jenkins-plugin-cli --plugin-file` on it, which downloads each plugin and its dependencies into the image. Putting plugins into the image, instead of clicking them in on a running Jenkins, means a rebuild gives the same Jenkins again.

`jenkins/controller/compose.yaml` starts it and gives it a volume:

```
 1  # a learning Jenkins controller: one container, one volume for JENKINS_HOME
 2  # sample: not started here, the image cannot be pulled from Docker Hub on the machine that wrote this doc
 3  name: d14-jenkins
 4  services:
 5    jenkins:
 6      image: jenkins/jenkins:lts-jdk21
 7      container_name: jenkins
 8      restart: unless-stopped
 9      ports:
10        - "8080:8080"      # the web page and the REST API
11        - "50000:50000"    # inbound agents connect here
12      volumes:
13        - jenkins_home:/var/jenkins_home
14  volumes:
15    jenkins_home:
```

**What each line does:**

- Lines 1 and 2: comments (a learning controller; not started here). Line 3, `name: d14-jenkins`, is the Compose project name ([doc 04](04%20docker%20compose_1.md#3-the-anatomy-of-a-composeyaml)).
- Lines 4 to 8: one service `jenkins`, from the official image, with `container_name: jenkins` and `restart: unless-stopped` so it comes back after a reboot.
- Lines 9 to 11: two published ports, 8080 (web page and REST API) and 50000 (inbound agents); a reader on their own machine would use these numbers (inside this series' workspace, host ports are kept in a range per doc; this file is a sample that was not started).
- Lines 12 and 13: the named volume `jenkins_home` is mounted at `/var/jenkins_home`, the Jenkins home folder, so jobs, builds, credentials and plugins survive a container removal ([doc 03](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data)). Lines 14 and 15 declare the volume.

What **was** checked, for real, is that the Compose file is valid and what its service defines:

```
compose.yaml is valid
['container_name', 'image', 'ports', 'restart', 'volumes']
```

**How to read this output:** `docker compose config --quiet` printed nothing and exited 0, and the message `compose.yaml is valid` is ours, so Compose parsed the file and found no error; the python line lists the keys of the `jenkins` service (`container_name`, `image`, `ports`, `restart`, `volumes`). Valid is not the same as running: no image was pulled.

**6. Backing it up.** Everything that matters is in `JENKINS_HOME`, so the backup is a copy of that folder (or of the volume, as [doc 03](03%20docker%20networking%20and%20volumes_4.md#9-backing-up-and-restoring-a-volume-with-a-throwaway-container) does for a database volume). Restore it into a new Jenkins of a similar version and the jobs and credentials come back; the credentials are encrypted with a key kept in the same home folder, so **the key and the encrypted file must travel together**.

### Connecting back

The simple version said "three ways to install; the container is the neatest; the first start prints a one-time password". The table lists the three ways; the commands of the documentation show the container way in full; the sample log shows the password block; the three learning files make the setup rebuildable from git, and the Compose check proves they are at least valid. The attempt records plainly that none of it could be started here. [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) turns to what must be done right after the first start.

---

## 8. Security basics: users, permissions and keeping builds off the controller

### Simple version

A build server holds the keys to everything: it can read your code, push images, and deploy to production. So it needs four locks. **Who are you** (log in). **What may you do** (permissions: some people can only look, some can start builds, only a few can change settings). **What may a build see** (passwords are kept in the credentials box and hidden in logs). **Where does the build run** (on a worker machine, never on the boss's own computer, because the boss's computer holds all the keys).

### Real-life example

A bank. Customers enter with a card (login). A cashier can count money but cannot open the vault (permissions). A cash-in-transit guard is given one specific bag for one trip and signs for it (a credential handed to one build). And the vault itself is in a different room from the counter where the public walks around (builds run on agents, not on the controller): even if someone misbehaves at the counter, the vault is not within reach.

### Real-world use case

A developer adds a line to a Jenkinsfile that runs `cat /var/jenkins_home/credentials.xml` (the pipeline is code, anyone with a pull request merged into the repository can change it). If that build runs **on the controller**, it can read the Jenkins home folder: the encrypted credentials and the key beside them, other jobs, user records. If it runs on an agent, it can read only that agent's files and the credentials the job was given. Setting the executors of the built-in node to 0 is the single change that moves every build to an agent.

### Technical deep dive

![Security basics](../diagrams/doc21_security.png)

**How to read this diagram:** the top row has four numbered boxes, left to right, each one a question: (1) who are you (login by local users, LDAP or single sign-on); (2) what may you do (a permission matrix: Overall, Job, Build and Credentials permissions); (3) what may the build see (the credentials store, masked in the log); (4) where does it run (on agents, not the controller: the built-in node has 0 executors). The two boxes at the bottom are the warnings: in red, a build script can read what its node can read (on the controller that means the Jenkins home: credentials, other jobs, users); in grey, scripts and API clients use an API token over HTTP basic authentication, and tokens can be revoked one by one. The note says every layer can be right and the system still unsafe if builds run on the controller.

**1. Login: turn security on.** The Managing Security page of the Jenkins documentation says that on any Jenkins that is not purely local, security must be enabled, and that by default anonymous users have no permissions. Users can come from Jenkins' own user database, or from other sources through plugins (LDAP and single sign-on are named in the diagram; this doc did not run them).

**2. Permissions: the authorization strategy.** The same page lists the strategies. Two are worth knowing for an interview: **"Logged in users can do anything"**, where every logged-in user gets full control, and **matrix-based security**, which gives granular control over which users and groups may perform which actions, and in which permissions are **additive** (grant, never subtract). The Matrix Authorization plugin page adds that it covers the lowest-level permissions, such as starting new builds, configuring items or deleting them, and that it exists in a **global** form and a **project-based** form, where a folder or job can have its own list and may or may not inherit from the global one. A sensible small setup: administrators can do everything; developers can view, build and cancel; a read-only group can only view; nobody anonymous can do anything. The `matrix-auth` plugin of [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)'s list is what offers this.

**3. API tokens and the CSRF crumb.** Scripts do not log in with a password. The documentation on scripted clients says to use HTTP basic authentication with the user name and an **API token**, and the Jenkins CSRF page says a request authenticated with an API token needs no crumb (since version 2.96). CSRF protection means Jenkins, for a state-changing request (a POST that starts a build or changes a setting), demands a one-time crumb that proves the request came from Jenkins' own page and not from another site the user happens to visit. What basic authentication really puts on the wire is a one-line demo, `jenkins/triggers/basic_auth_demo.sh`, run against the stand-in server of [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream):

```
 1  #!/bin/bash
 2  # shows what HTTP basic authentication really puts on the wire, against the trigger stub
 3  # usage: basic_auth_demo.sh PORT      the stub stands in for Jenkins, the credentials are made up
 4  PORT=${1:-21402}
 5  HERE=$(cd "$(dirname "$0")" && pwd)
 6  python3 "$HERE/trigger_stub.py" "$PORT" > /dev/null &
 7  STUB=$!
 8  trap 'kill $STUB 2>/dev/null' EXIT
 9  for i in $(seq 1 30); do curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break; sleep 0.2; done
10  URL="http://127.0.0.1:$PORT/job/accounts-api-pipeline/build"
11  echo "\$ curl -v -X POST $URL --user ani:api-token-not-real      (only the request lines are kept)"
12  curl -sv -o /dev/null -X POST "$URL" --user ani:api-token-not-real 2>&1 | grep -E "^> (POST|Authorization)"
13  HDR=$(curl -sv -o /dev/null -X POST "$URL" --user ani:api-token-not-real 2>&1 | grep "^> Authorization" | awk '{print $4}' | tr -d '\r')
14  echo
15  echo "\$ echo $HDR | base64 -d"
16  echo "$HDR" | base64 -d; echo
```

**What each part does:**

- Lines 1 to 3 are comments (what it shows; the usage; the made-up credentials). Lines 4 and 5 take the port (default 21402) and find the script's folder.
- Lines 6 to 8: start the stub quietly in the background and make sure it is killed at the end. Line 9 waits until it answers.
- Line 10 sets the URL, line 11 prints the command that will be shown, and line 12 runs `curl -v` against it with `--user`; `grep` keeps only the request line and the `Authorization` header (`curl -v` prefixes the lines it sends with `>`).
- Line 13 runs it again to capture the header's value (the part after `Basic `).
- Lines 14 to 16 print the decode command and decode the value with `base64 -d`.

```
$ curl -v -X POST http://127.0.0.1:21402/job/accounts-api-pipeline/build --user ani:api-token-not-real      (only the request lines are kept)
> POST /job/accounts-api-pipeline/build HTTP/1.1
> Authorization: Basic YW5pOmFwaS10b2tlbi1ub3QtcmVhbA==

$ echo YW5pOmFwaS10b2tlbi1ub3QtcmVhbA== | base64 -d
ani:api-token-not-real
```

**How to read this output:** curl sent `Authorization: Basic YW5pOmFwaS10b2tlbi1ub3QtcmVhbA==`. Decoding that with `base64 -d` gives `ani:api-token-not-real`, the user and the token **in clear**. Basic authentication is **encoding, not encryption**: anyone who can read the request can read the token. The conclusion is the rule of every Jenkins installation: serve Jenkins and its trigger URLs over **HTTPS** only (the TLS-ending proxy in front of Jenkins is a normal arrangement; [doc 14](14%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends) shows the Kubernetes side of it), and revoke a token that has leaked.

**4. Keep builds off the controller.** The Jenkins documentation (Controller Isolation) says that what happens in a build is controlled by people less trusted than a Jenkins administrator (users with job configuration permission, authors of build scripts, authors of test code), so builds should run on other nodes than the built-in node, and to do that: **set the number of executors of the built-in node to 0** and set up agents. The older wiki page on this adds the reason in one sentence: builds on the controller can read and change files in `JENKINS_HOME`, which can be used to install plugins, read credentials and create jobs. Part 1's queue simulation ([section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)) shows the other half of the bargain: with 0 executors you need agents, or the queue never moves.

**5. What a build may see.** A pipeline gets a credential only by its id and only for the block where it is bound ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)). The Jenkinsfile page of the documentation says that if a job prints a variable bound from a credential, Jenkins shows `****` in the log, and that this only **reduces accidental exposure**: it does not stop a determined user, so untrusted jobs should not be given trusted credentials. That is also why a pipeline defined by pull requests from strangers (a multibranch pipeline on an open repository) must not be able to use the production credentials.

**6. The cluster side.** When Jenkins deploys to Kubernetes it should do so as a user with only the permissions the deployment needs. [Doc 19](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) made the ServiceAccount `jenkins-deployer` for exactly that, with a Role that can patch Deployments in one namespace and nothing else; its kubeconfig is the secret file `kubeconfig-file` of [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace). A leaked token then costs one namespace, not the cluster.

| layer | question | what to set | where it is covered |
|---|---|---|---|
| login | who are you? | security enabled, no anonymous access | this section, point 1 |
| permissions | what may you do? | matrix: admins, developers (build), readers (view) | point 2 |
| API access | how do scripts get in? | API tokens over HTTPS, one per script, revoke when leaked | point 3 and [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream) |
| where builds run | can a build read the controller? | built-in node executors 0, agents | point 4 and [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels) |
| secrets in builds | what may a build see? | credentials by id, bound for one block, never in double quotes | point 5 and [doc 22](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) |
| the target | what may Jenkins change? | a ServiceAccount with a narrow Role | point 6 and [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) |

### Connecting back

The simple version said "four locks: who are you, what may you do, what may a build see, where does it run". The diagram draws them, the table adds the two the doc found along the way (API access and the target cluster), and the demo shows a real consequence of one of them: a token in basic authentication is readable by anyone who sees the request, so the lock only works over HTTPS. The queue simulation of [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels) and the 0-executor rule are the same fact seen from the speed side and from the security side.

---

## 9. How the output in this doc was actually captured

### Simple version

This section is the honest list: what was really run, what was a small stand-in that behaves like part of Jenkins, what is copied from the Jenkins documentation and not run, and what was not touched at all. The main result is: **a real Jenkins could not be obtained, so no real Jenkins output is in this doc.**

### Real-life example

A cookery author who could not get a particular oven for the test kitchen: she tests every other part of the recipe (the dough, the timing, the cooling) on a normal oven, writes "I could not test the baking step; this is the manufacturer's time and temperature" next to that step, and names the manufacturer's page. A reader knows exactly which step to double-check on their own oven.

### Real-world use case

Before a team trusts a how-to, someone asks "did you run this, and on what?" This table is the answer for doc 21. It also tells a reader who has a real Jenkins where to compare: the install log of [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up) and the remote trigger calls of [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream).

### Technical deep dive

**1. What ran for real.**

| what | where | what it proves |
|---|---|---|
| `java -version`, `mvn -v`, `docker --version` | [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up) | the tools needed for a war or an image exist here |
| `curl -I` of `jenkins-war` metadata on two hosts; `mvn dependency:get`; `docker pull jenkins/jenkins:lts-jdk21` | [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up) | all three routes to a real Jenkins are blocked (403) |
| `docker compose config --quiet` on `controller/compose.yaml`, and a PyYAML load | [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up) | the file is valid and defines what the doc says (it was not started) |
| `mini_ci.sh good` and `bad` (shell, pytest, tar) | [section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is) | a pipeline is commands with exit codes; a failure stops the line |
| `poll_vs_webhook.sh` (real git, a real `post-receive` hook, a real `git ls-remote` loop) | [section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured) | a hook is called in about 27 ms, polling waits up to its interval and merges pushes |
| `curl` with `--user` against the stub (four calls and a header decode) | [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream), [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) | the call shapes, the 401 and 201 answers, and that basic authentication is only encoding |

**2. What stood in (a stand-in is real code that imitates one part, labelled each time).**

| stand-in | stands for | difference that matters |
|---|---|---|
| `trigger_stub.py` | Jenkins' build-trigger URL | it answers 401 and 404 by its own rules; only the 201 with a `Location` header is documented. No queue, no build |
| `queue_model.py` | the build queue, executors and labels | a model of the rule "a build needs a free executor on a node with its label"; Jenkins' real scheduler has more rules |
| `cron_h_spread.py` | the `H` of a cron line | the idea (spread by job name) is right; the hash is not Jenkins' |
| `poll_vs_webhook.sh` | "Poll SCM" and a webhook | the code host is a local bare repository and the "build would start" moment is when the loop or the hook sees the commit |
| `mini_ci.sh` | a pipeline | exit codes and stage order only: no queue, no agents, no log page |
| the minirunner of [doc 22](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured) | the Jenkinsfile run (used by docs 22 and 24, not by this doc's outputs) | it runs a Jenkinsfile as Groovy and prints a log in the same layout; it is not Jenkins |

**3. Labelled documentation samples (copied in spirit, not run), with their sources.**

| sample | source |
|---|---|
| the Docker install commands (network, dind, build, run) and the `docker exec ... initialAdminPassword` command | https://www.jenkins.io/doc/book/installing/docker/ |
| the first-run log block (shape, made-up password) | wording from https://www.jenkins.io/doc/book/installing/kubernetes/ (as shown in a search excerpt: the page itself was not fetched whole) |
| `java -jar jenkins.war --httpPort=8080` and the Java 21 requirement | https://www.jenkins.io/doc/book/installing/war-file/ and https://www.jenkins.io/doc/pipeline/tour/getting-started/ (search excerpts) |
| JENKINS_HOME defaults; the folder layout `jobs/NAME/builds` | https://www.jenkins.io/doc/book/managing/system-configuration/ and https://www.jenkins.io/doc/book/managing/system-properties/ (search excerpts) |
| controller, node, executor, label, built-in node, executors 0 | https://www.jenkins.io/doc/book/managing/nodes/, https://www.jenkins.io/doc/book/using/using-agents/, https://www.jenkins.io/doc/book/glossary/, https://www.jenkins.io/doc/book/security/controller-isolation/ (search excerpts) |
| the three triggers and the `agent { label ... }` example | https://www.jenkins.io/doc/book/pipeline/syntax/ (fetched) |
| `/job/NAME/build`, `buildWithParameters`, the `Location` header, API token and crumb | https://www.jenkins.io/doc/book/using/remote-access-api/ (fetched), https://www.jenkins.io/doc/book/system-administration/authenticating-scripted-clients/ and https://www.jenkins.io/doc/book/security/csrf-protection/ (search excerpts) |
| credential kinds, scopes, encrypted storage | https://www.jenkins.io/doc/book/using/using-credentials/ (fetched) |
| security strategies and the matrix | https://www.jenkins.io/doc/book/managing/security/ and https://plugins.jenkins.io/matrix-auth/ (search excerpts) |
| the plugin-manager format `id:version` | https://github.com/jenkinsci/plugin-installation-manager-tool (search excerpt) |

Where a page was only seen as a search excerpt, the doc used only the sentences visible in the excerpt.

**4. What was not run at all.** A Jenkins controller or an agent of any kind; the setup wizard; a plugin install; the `jenkins/controller/Dockerfile` build; `docker compose up` of the controller; a real webhook from a code host; the remote trigger URL on a real Jenkins; LDAP or single sign-on; the permission matrix; a backup and restore of `JENKINS_HOME`; an agent connected over the inbound port.

**5. Doubts to carry into an interview, said plainly.** The measured 27 milliseconds of the hook and the 1.6 to 3.5 seconds of polling are from one run on a shared 2-core machine and will differ elsewhere; only their shape is the point. The queue model shows rules, not Jenkins' timing. `-Djenkins.install.runSetupWizard=false` was seen in public Dockerfiles but not verified against the Jenkins documentation. Whether the remote trigger answers exactly `201` with that header on every Jenkins version is what the documentation says; it was not tried against a real one.

### Connecting back

The simple version said "what was run, what stood in, what is copied, what was not touched". The four tables are those four lists. The one fact to remember: **no Jenkins ran; everything else that could run, did.** [Doc 22 section 12](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured) and [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured) list their own runs in the same four parts.

---

## 10. Interview questions and practice questions

### Simple version

Below are the questions an interviewer is likely to ask about CI/CD and the Jenkins architecture, with a short answer and the section that proves it, and then practice questions to try. The practice file has eight of them solved with real commands.

### Real-life example

A driving test has a theory part and a practical part. This section is the theory part: say the answer in your own words, then open the section and see the evidence.

### Real-world use case

Interviews for a Jenkins and CI/CD resume start with the vocabulary (controller, agent, executor, pipeline), move to "how does a build start", and end with "how would you keep it safe" and "what do you do when it is slow". The answers below are short on purpose.

### Technical deep dive

**1. Interview questions.**

1. **What is the difference between continuous integration, continuous delivery and continuous deployment?** CI builds and tests every change automatically. Delivery also packages and releases to a test or staging place, and a person approves production. Deployment removes the approval: every change that passes the checks reaches production. → [section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is)
2. **What does a pipeline do when a test fails?** The stage fails, the later stages are skipped, no artifact is produced, and the build is marked failed. The mini CI shows exactly this with exit codes. → [section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is)
3. **What is the Jenkins controller, and what is an agent?** The controller is the Jenkins service: web page, queue, scheduler, configuration, `JENKINS_HOME`. An agent is a machine or container that connects to it and runs builds. → [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)
4. **What is an executor, and what is a label?** An executor is a slot on a node that runs one build at a time. A label is free text on a node used to choose where a job runs (`linux`, `docker`). → [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)
5. **Why set the executors of the built-in node to 0?** So that builds do not slow the controller and cannot read `JENKINS_HOME` (credentials, jobs, users). Builds then run on agents. → [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels), [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
6. **Why does a build sit in the queue and never start?** No online node has the label it asks for, or all matching executors are busy. The queue model shows both. → [section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)
7. **What is a pipeline job, and how is it different from a freestyle job?** A pipeline's steps are a script (the Jenkinsfile) kept in git; a freestyle job's steps are clicked together in the web page. Pipelines are reviewable and versioned. → [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)
8. **What is a multibranch pipeline?** One repository with a Jenkinsfile in each branch; Jenkins scans it and builds each branch and pull request as its own job. → [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace)
9. **What are plugins, and what happens when one is missing?** Add-ons that provide almost all features. A step of a missing plugin fails with "No such DSL method". → [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace), [doc 22](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)
10. **How does Jenkins store credentials, and how does a pipeline use them?** Encrypted on the controller; a pipeline refers to them only by id and gets them bound to variables for one block. → [section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace), [doc 22](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
11. **What does `H/15 * * * *` mean?** Every 15 minutes, at an offset hashed from the job name, so jobs do not all start together. → [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)
12. **How can a build be started?** A person, cron, SCM polling, an upstream job, a webhook, or a REST call. → [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)
13. **How does a script start a build?** POST to `/job/NAME/build` (or `buildWithParameters` with `--data`) with basic authentication using a user name and an API token; the answer carries a `Location` header that points at the queue item. → [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream)
14. **Why an API token and not a password?** It is per user, revocable one by one, and a request with a token needs no CSRF crumb. → [section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream), [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
15. **Why is a webhook better than polling, and when would you still poll?** A webhook starts the build at once and costs no requests when nothing happens; polling waits up to its interval, asks every time, and can merge several pushes into one build. Poll when the code host cannot reach Jenkins. → [section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured)
16. **How do you install Jenkins, and what is the initial admin password?** War file with Java, an operating-system package, or the official container image with a volume on `/var/jenkins_home`. The one-time password is printed in the first log and stored in `secrets/initialAdminPassword`. → [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)
17. **What is matrix-based security?** An authorization strategy with fine permissions per user or group (start builds, configure, delete), additive, global or per project. → [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
18. **Is basic authentication safe?** Only over HTTPS: it is base64 encoding, which anyone who sees the request can decode. → [section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)
19. **What would you back up?** The `JENKINS_HOME` folder (or the volume), together with the key that encrypts the credentials. → [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up)
20. **Did you run Jenkins for these answers?** No: a real Jenkins could not be installed on the machine that wrote the docs; the answers are backed by documentation samples and small stand-ins, listed in [section 9](#9-how-the-output-in-this-doc-was-actually-captured).

**2. Practice questions.** The practice file `21 cicd and jenkins architecture.sh` has the first eight solved with real commands and outputs. Try them first without looking.

1. Write a shell script of three stages (lint, test, package) where a failing stage stops the rest, and show its output when the test fails. ([section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is))
2. Validate the compose file of [section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up) with `docker compose config` and list its services and volumes. ([section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up))
3. Run the queue model with the executors of the built-in node set to 0 and no agents. What happens to every job? ([section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels))
4. Show how a cron line with `H` spreads ten jobs over a quarter hour. ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream))
5. Make a bare git repository with a `post-receive` hook that writes a line when you push, and push once. ([section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured))
6. Call the trigger stub with a wrong token and with the right one, and say the two status codes. ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream))
7. Decode the `Authorization` header that curl sends with `--user`, and say why HTTPS matters. ([section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller))
8. Make a folder like a Jenkins home (`jobs/NAME/builds/1`, `workspace`), archive it with `tar`, and restore it elsewhere. ([section 7](#7-installing-jenkins-for-learning-and-the-first-run-set-up))
9. Write the `triggers` block of a Jenkinsfile for a job that runs nightly at a hashed minute and after job `accounts-api-lint` succeeds. ([section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream))
10. Explain in four sentences why a pipeline that builds on the controller is a risk, using the words controller, executor and credential. ([section 8](#8-security-basics-users-permissions-and-keeping-builds-off-the-controller))

### Connecting back

The simple version said "questions with short answers, each pointing to its proof". Twenty questions cover the vocabulary, the jobs, the triggers, the install and the security; ten practice questions cover the same ground by doing, and the practice file solves eight of them. [Doc 22](22%20the%20jenkinsfile_1.md) continues with the file that the job runs: the Jenkinsfile.
