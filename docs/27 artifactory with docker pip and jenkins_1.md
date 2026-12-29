# 27 — Artifactory with Docker, pip and Jenkins, part 1 of 4: what doc 27 adds, and the Docker client against Artifactory (login, tag, push, pull)

This is doc 27 of the devops series, the second of the two Artifactory docs. [Doc 26](26%20artifactory%20fundamentals_1.md) explained what an artifact repository is and what JFrog Artifactory adds ([doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) local, remote and virtual repositories; [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) build info, properties, promotion; [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) users and tokens). The Jenkins docs ended with a pipeline that builds the image of the Accounts API ([doc 24 section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)) and pushes it to Artifactory ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)). Doc 19 deploys that image and needs a pull secret for it ([doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). This doc is where those promises are kept: **the Docker client against Artifactory, pip against Artifactory, the JFrog command line, and the two Artifactory stages of the Jenkinsfile.**

**What is real and what is stand-in.** There is **no Artifactory server here**: it cannot be downloaded (the JFrog and Docker Hub download hosts are blocked), and I did not try to get around that. The same is true for the `jf` command line (its npm package only downloads a binary from a blocked host), for Jenkins and for a Kubernetes cluster. So the doc has three kinds of evidence, each labelled where it appears. (1) **Real runs with stand-ins that speak the same protocols:** the real `docker` client against a 199-line registry written for this doc (`mini_registry.py`, the Docker registry HTTP API with token login), real `pip` and real `twine` against `pypiserver` with a password file, a real `Dockerfile`-built image, and the doc-21 Jenkins stand-in runner for the pipeline. (2) **Things built by a script from real data**, like the build-info record, which is labelled "built by a script, not by Artifactory". (3) **Labelled documentation samples** for everything that exists only in the real product (the `jf` output, the REST calls, the repository settings). Those are written as `sample from <source>, not run here`, with the source link and a line-by-line explanation.

This is part 1 of 4. It covers what doc 27 adds ([section 1](#1-what-doc-27-adds-and-where-it-lives-the-folder-after-doc-27)) and the Docker client against Artifactory ([section 2](#2-docker-login-tag-push-and-pull-against-artifactory)). Part 2 shows what the Docker client really sends, with the registry stand-in ([section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)), and pip and twine ([section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)). Part 3 covers the JFrog CLI ([section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli)) and the Jenkinsfile with build info and promotion ([section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)). Part 4 holds the capture account ([section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured)) and the interview and practice questions ([section 8](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#8-interview-questions-and-practice-questions)).

**Common questions about this doc, and where each one is answered:**

- What does doc 27 add, and where is every file shown? → [section 1](#1-what-doc-27-adds-and-where-it-lives-the-folder-after-doc-27)
- How do I read an image name such as `artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6`? → [section 2](#2-docker-login-tag-push-and-pull-against-artifactory)
- What does `docker login` store, and where? → [section 2](#2-docker-login-tag-push-and-pull-against-artifactory)
- Why does the second push print `Layer already exists`? → [section 2](#2-docker-login-tag-push-and-pull-against-artifactory)
- What does the Docker client really send over the network? → [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)
- How do I point pip at Artifactory and publish a package? → [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)
- What is the JFrog CLI for? → [section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli)
- What do the Jenkinsfile stages for Artifactory look like, and what are build info and promotion? → [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)
- Which parts were run for real, and what are the interview and practice questions? → [section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured), [section 8](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#8-interview-questions-and-practice-questions)
- Which repository does a push to the virtual repository land in? → [section 2](#2-docker-login-tag-push-and-pull-against-artifactory)
- How does the cluster get permission to pull the image (`artifactory-pull`)? → [section 2](#2-docker-login-tag-push-and-pull-against-artifactory)
- How do I pull Docker Hub images through Artifactory, and why would I? → [section 2](#2-docker-login-tag-push-and-pull-against-artifactory)

---

## 1. What doc 27 adds, and where it lives: the folder after doc 27

### Simple version

Doc 27 adds **four doc files**, **five diagrams**, **one practice file** with eight solved questions, and a handful of small files: a registry stand-in, two Jenkinsfiles, three client settings files, a tiny package, and a script that writes a build-info record. **Every file is printed in full inside the doc**, with its path and a line-by-line explanation, so the folder is not needed to follow along. The tree below is the map.

### Real-life example

The shelf in doc 26 was explained. Doc 27 is the day you actually put boxes on it: you get a badge (login), you write the shelf and the box name on the label (tag), you carry the box in (push), a colleague fetches it (pull), and the warehouse keeps a note of which delivery it came from (build info).

### Real-world use case

When a team joins a company that uses Artifactory, the first week is these files: a `pip.conf` or `.netrc` on every laptop and agent, a `docker login` in the pipeline, and a Jenkinsfile that pushes and promotes. An interviewer asks "walk me through how your pipeline gets an image into Artifactory"; the files below are that answer.

### Technical deep dive

**1. The folder after doc 27.** NEW marks what doc 27 adds; "doc 26" marks files that doc 26 added to the same tree.

```
devops/
  docs/
    26 artifactory fundamentals_1..4.md                    (doc 26)
    27 artifactory with docker pip and jenkins_1..4.md     NEW  this doc, four parts
  diagrams/
    doc26_*.png                                            (doc 26, nine diagrams)
    doc27_image_path.png                                   NEW
    doc27_push_sequence.png                                NEW
    doc27_pip_flow.png                                     NEW
    doc27_pipeline_artifactory.png                         NEW
    doc27_build_info.png                                   NEW
  practice/
    26 artifactory fundamentals.sh                         (doc 26)
    27 artifactory with docker pip and jenkins.sh          NEW  eight solved questions
  artifactory/
    accounts-utils/                                        (doc 26, version 1.0.0)
    maven-lib/, filestore_demo.py, generic_repo.py,
      maven_layout.py, retention_demo.py, permissions.json,
      perm_eval.py                                         (doc 26)
    mini_registry.py                                       NEW  the registry stand-in, 199 lines
    htpasswd                                               NEW  the password file of the pypiserver stand-in
    accounts-utils-1.1.0/                                  NEW  the package again, version 1.1.0 (what doc 27 publishes)
      pyproject.toml                                       NEW
      src/accounts_utils/__init__.py                       NEW
    pip.conf                                               NEW  where pip reads from
    netrc                                                  NEW  a login for pip, kept out of the command
    pypirc                                                 NEW  where twine publishes
    Jenkinsfile.artifactory                                NEW  the two Artifactory stages with jf (not run: no Jenkins, no jf)
    Jenkinsfile.standin                                    NEW  the same two stages with plain docker, run for real
    creds.txt                                              NEW  made-up credentials for the Jenkins stand-in runner
    tagcheck.sh                                            NEW  asks the registry stand-in which tags exist
    make_build_info.py                                     NEW  writes a build-info record from real layers and a real wheel
    build-info.json                                        NEW  its output
```

**What each part does:** the doc folder gets four parts and the practice file is one script. The artifactory folder is the "build source": it holds the files that the doc runs. It is **not delivered** as a separate folder: each file is printed in the doc, at the place named in the table below. The package folder appears twice (`accounts-utils` and `accounts-utils-1.1.0`) because doc 26 built version 1.0.0 and doc 27 publishes version 1.1.0 (a new version, because a release repository does not let the same version be replaced, [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention)).

**2. Where every file is shown.**

| file | shown in | what it proves |
|---|---|---|
| `mini_registry.py` | [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) point 1 | what the Docker client sends and expects |
| `pip.conf`, `netrc` | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) points 1 and 2 | how pip is pointed at one address with a login |
| `accounts-utils-1.1.0/pyproject.toml`, `__init__.py` | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) point 3 | the package that is published |
| `pypirc`, `htpasswd` | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) points 3 and 4 | how twine publishes, how the stand-in checks the login |
| `Jenkinsfile.artifactory` | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 1 | the two stages with the JFrog CLI |
| `Jenkinsfile.standin`, `creds.txt`, `tagcheck.sh` | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 3 | the same stages run for real against the stand-in |
| `make_build_info.py`, `build-info.json` | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 4 | the shape of a build-info record |

**3. The names doc 27 keeps from the series.** Host `artifactory.example.com` (a made-up name). Repositories: `docker-local` (where the pipeline pushes), `docker-release-local` (where a promoted image goes), `docker-remote` (cache of Docker Hub), `docker-virtual` (the one address), `pypi-local`, `pypi-remote`, `pypi-virtual`, `generic-local`, all from [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories). The Jenkins job is `accounts-api-pipeline`, the build name; the tag is `<build number>-<7 character commit id>`, for example `44-1dcebe6` ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)); the Jenkins credential is `registry-creds` ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)); the Kubernetes Secret is `artifactory-pull` ([doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). All passwords and tokens in this doc are made up (`made-up-pw-5`, `made-up-token-abc123`).

### Connecting back

The tree is the map, the table says where each file is explained, and the names are the ones the whole series has used, so a line in a Jenkinsfile can be traced back to the repository it uses ([doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories)) and forward to the cluster that pulls it ([doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)).

---

## 2. Docker login, tag, push and pull against Artifactory

### Simple version

To put an image into Artifactory you do three things with the normal Docker commands: **log in** (show your badge), **tag** (write the shelf and the name on the box), **push** (carry the box in). To use it you **pull** (fetch the box by its label). Nothing new to learn on the Docker side: the only new thing is the **address**, which now starts with the Artifactory host and a repository name.

### Real-life example

Posting a parcel. The name on the label has the town (host), the street (repository), the person (image name) and a flat number (tag). The post office checks your ID (login) before it takes the parcel. If a parcel with the same contents was posted before, they do not take the heavy contents again; they only write a new label ("Layer already exists").

### Real-world use case

The pipeline of doc 24 builds `accounts-api`, tags it `44-1dcebe6`, and pushes it to `artifactory.example.com/docker-virtual/accounts-api`. Then the cluster of doc 19 pulls the same name with a pull secret, and a release manager can see in Artifactory which build produced that image. A second use: every base image (`python:3.13-slim`) is pulled **through** Artifactory, so a Docker Hub outage or a pull limit does not stop the build.

### Technical deep dive

**1. Reading the image name.** Every Docker image name is `host/path/name:tag`. For Artifactory the path starts with the **repository key**.

![Reading an image name for Artifactory](../diagrams/doc27_image_path.png)

**How to read this diagram:** the top row is the name `artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6` cut into four boxes: the server (blue), the repository key (purple), the image name (green) and the tag (amber), joined by the characters Docker uses (`/` and `:`). Three purple arrows leave the repository key to the three repositories that sit behind the virtual one: `docker-local` (where pushes land, the default deployment repository), `docker-release-local` (promoted images only) and `docker-remote` (a cache of Docker Hub). The two grey notes say that the virtual repository stores nothing itself and that a push goes to its default deployment repository, which is a setting of the virtual repository.

The JFrog page on additional Docker information (https://docs.jfrog.com/artifactory/docs/additional-docker-information) lists three ways a Docker client can reach a repository on a self-managed server. They differ only in where the repository key goes:

| method | image name looks like | needs |
|---|---|---|
| repository path | `myartifactory.com/docker-local/image:tag` | nothing extra (the series uses this one) |
| subdomain | `docker-local.myartifactory.com/image:tag` | a DNS name per repository |
| port | `myartifactory.com:5001/image:tag` | one port per repository |

The same page gives the SaaS (hosted by JFrog) forms such as `acme.jfrog.io/docker-local`. It also says a repository key may not contain an underscore: use `docker-dev-local`, not `docker_dev_local`. That is why the series' names all use hyphens.

**2. `docker login`: what it stores.** Docker does not remember your password; it remembers a **base64 form of `user:password`** (or a token) in `~/.docker/config.json`, per registry host. The run uses the stand-in registry of [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), with a made-up user `deployer`, and a private `DOCKER_CONFIG` folder so that no real config is touched. Two logins: a wrong password and the right one, then the file and its decoded content.

```
$ echo not-the-right-password | docker login 127.0.0.1:21800 -u deployer --password-stdin 2>&1
Error response from daemon: Get "http://127.0.0.1:21800/v2/": unauthorized: bad username or password
$ echo made-up-pw-5 | docker login 127.0.0.1:21800 -u deployer --password-stdin 2>&1

WARNING! Your credentials are stored unencrypted in '/tmp/d18-work/dockercfg/config.json'.
Configure a credential helper to remove this warning. See
https://docs.docker.com/go/credential-store/

Login Succeeded
$ cat /tmp/d18-work/dockercfg/config.json
{
	"auths": {
		"127.0.0.1:21800": {
			"auth": "ZGVwbG95ZXI6bWFkZS11cC1wdy01"
		}
	}
}
$ python3 -c "import json,base64; a=json.load(open('/tmp/d18-work/dockercfg/config.json'))['auths']['127.0.0.1:21800']['auth']; print(base64.b64decode(a).decode())"
deployer:made-up-pw-5
```

**How to read this output:** (1) The first command pipes a wrong password into `docker login --password-stdin` (the safe way: the password does not show in the process list or the shell history). The answer is `unauthorized: bad username or password`: the registry said no and **nothing is stored**. (2) The second login with `made-up-pw-5` prints a warning and `Login Succeeded`. The warning says the credentials are kept **unencrypted** in the config file and recommends a credential helper (an operating-system store). (3) `cat config.json` shows the file: `auths`, then the registry host `127.0.0.1:21800`, then `auth`, a string of letters. (4) The last command decodes it with Python: `deployer:made-up-pw-5`. So the "secret" is a base64 text, which is **encoding, not encryption**: anyone who can read the file has the password. This is why a pipeline uses a token with the least permissions ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)), uses `docker logout` at the end, and why the doc-24 `push` stage runs `docker logout "$REGISTRY"` ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).

With the real product the command is the same word with a different host. From the JFrog Docker repository page (https://docs.jfrog.com/artifactory/docs/docker-repositories), **sample from docs.jfrog.com, not run here**:

```
docker login company.jfrog.io
```

The page also shows a variant for automation: ask the server for a token with `curl -u<USER>:<PASS> "https://<HOST>/artifactory/api/docker/<REPO>/<V1|V2>/auth"` and put it into the config file. And the JFrog CLI page (https://docs.jfrog.com/artifactory/docs/jf-docker) shows `echo "$MY_TOKEN" | docker login my-docker-registry.jfrog.io --username <USERNAME> --password-stdin` and advises stdin over the command line for secrets.

**What each part does:** `docker login` takes the host; `--username` or `-u` names the user; `--password-stdin` reads the password from the pipe. In Artifactory the "password" is best an **access token** or an identity token, not the account password ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)); API keys are deprecated, so a new setup should not use them.

**3. `docker tag`: a second name for the same image.** Tagging copies nothing. It adds a name to the same image id. The run:

```
$ docker images --filter reference=accounts-api
IMAGE               ID             DISK USAGE   CONTENT SIZE   EXTRA
accounts-api:1.0    3c820864134f        215MB         53.2MB        
accounts-api:test   ea9cd526e43c        253MB         70.2MB        
$ docker tag accounts-api:1.0 artifactory.example.com/docker-virtual/accounts-api:1.0
$ docker images --filter reference='artifactory.example.com/docker-virtual/accounts-api:1.0'
IMAGE                                                     ID             DISK USAGE   CONTENT SIZE   EXTRA
artifactory.example.com/docker-virtual/accounts-api:1.0   3c820864134f        215MB         53.2MB        
$ docker image inspect accounts-api:1.0 artifactory.example.com/docker-virtual/accounts-api:1.0 --format '{{.Id}}  {{.RepoTags}}' | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
sha256:3c820864134f...  [artifactory.example.com/docker-virtual/accounts-api:1.0 accounts-api:1.0]
sha256:3c820864134f...  [artifactory.example.com/docker-virtual/accounts-api:1.0 accounts-api:1.0]
```

**How to read this output:** (1) The first listing shows the two local images, `accounts-api:1.0` (the Dockerfile image of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) and `accounts-api:test` (the one with test tools, [doc 24 section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)). (2) `docker tag accounts-api:1.0 artifactory.example.com/docker-virtual/accounts-api:1.0` prints nothing: success is silent. (3) The next listing shows the new name with the **same image id** `3c820864134f`. (4) The last command prints the full id and the list of names (`RepoTags`) of both: the id is identical, so there is one image with two names. The Docker host now has a name that says **where it is going**; nothing has gone anywhere yet. That is why a tag for a push needs the host and repository in front: Docker decides the destination from the name.

**4. `docker push` and `docker pull`.** The next run uses the stand-in registry at `127.0.0.1:21800`, with the same repository path style as the series (`docker-virtual/accounts-api`). It pushes twice (the second time the same image), then pushes a second tag in the style of doc 24 (`44-1dcebe6`), asks the registry for the list of tags, removes the local copy and pulls it back.

```
$ docker push 127.0.0.1:21800/docker-virtual/accounts-api:1.0 2>&1 | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
The push refers to repository [127.0.0.1:21800/docker-virtual/accounts-api]
7b54d3d9343c: Waiting
2c974a4c12ff: Waiting
23f39afe7446: Waiting
44136fa355b3: Pushed
7b54d3d9343c: Pushed
2c974a4c12ff: Pushed
009609bde2a1: Pushed
144774027a40: Pushed
23f39afe7446: Pushed
1.0: digest: sha256:3c820864134f... size: 856
$ docker push 127.0.0.1:21800/docker-virtual/accounts-api:1.0 2>&1 | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
The push refers to repository [127.0.0.1:21800/docker-virtual/accounts-api]
7b54d3d9343c: Layer already exists
2c974a4c12ff: Already exists
23f39afe7446: Layer already exists
44136fa355b3: Already exists
144774027a40: Layer already exists
009609bde2a1: Layer already exists
1.0: digest: sha256:3c820864134f... size: 856
$ docker push 127.0.0.1:21800/docker-virtual/accounts-api:44-1dcebe6 2>&1 | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
The push refers to repository [127.0.0.1:21800/docker-virtual/accounts-api]
7b54d3d9343c: Layer already exists
44136fa355b3: Already exists
2c974a4c12ff: Already exists
23f39afe7446: Layer already exists
144774027a40: Layer already exists
009609bde2a1: Layer already exists
44-1dcebe6: digest: sha256:3c820864134f... size: 856
$ curl -s http://127.0.0.1:21800/v2/docker-virtual/accounts-api/tags/list -H "Authorization: Bearer $(curl -s -u deployer:made-up-pw-5 'http://127.0.0.1:21800/v2/token' | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')"
{"name": "docker-virtual/accounts-api", "tags": ["1.0", "44-1dcebe6"]}
$ docker pull 127.0.0.1:21800/docker-virtual/accounts-api:1.0 2>&1 | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
1.0: Pulling from docker-virtual/accounts-api
Digest: sha256:3c820864134f...
Status: Downloaded newer image for 127.0.0.1:21800/docker-virtual/accounts-api:1.0
127.0.0.1:21800/docker-virtual/accounts-api:1.0
$ docker image inspect 127.0.0.1:21800/docker-virtual/accounts-api:1.0 --format 'id: {{.Id}}{{println}}repo digests: {{.RepoDigests}}' | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/sha256:\1.../g'
id: sha256:3c820864134f...
repo digests: [127.0.0.1:21800/docker-virtual/accounts-api@sha256:3c820864134f... accounts-api@sha256:3c820864134f...]
```

**How to read this output:** (1) The first push prints `The push refers to repository [...]` (the destination, the host and the path without the tag), then one line per layer. `Waiting` means the layer is queued; `Pushed` means the bytes went over. The last line gives the tag (`1.0`), the **digest** (`sha256:3c82...`, the hash of the image manifest, the immutable name of exactly this image, [doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)) and the size of the manifest (856 bytes: the manifest is small, the layers are the 50 MB). (2) The second push of the same image prints `Layer already exists` or `Already exists` for **every** layer and pushes nothing: the registry already had those bytes (that is the checksum idea of [doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)). Both wordings appear in the same output; I think the cause is the containerd image store that this Docker 29 uses, but I did not test that. (3) The third push has a **new tag** (`44-1dcebe6`) for the same image: again nothing is sent and the digest line shows the **same** `sha256:3c82...`. A tag is a label on a manifest; two tags, one digest. (4) The `curl` line asks the registry for the list of tags with a token it first fetched: the answer is `{"name": "docker-virtual/accounts-api", "tags": ["1.0", "44-1dcebe6"]}`. (5) After the local tags were removed, `docker pull` prints `Pulling from`, the digest and `Downloaded newer image`. (6) The last command shows `repo digests`: the name with `@sha256:3c82...`, the way to refer to the image **by digest** ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)), which cannot change even if a tag is moved.

A finding worth keeping: the pull printed no layer download lines, because the layers were still in the local store from the earlier push; the registry log in [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) shows that only the manifest was asked for. A real pull on a fresh machine prints a `Pull complete` line per layer.

**What the same commands look like against the real product (sample from docs.jfrog.com, not run here).** The Docker repository page gives the three commands with placeholders:

```
docker tag <IMAGE_ID> <HOST>/<REPO>/<IMAGE>:<TAG>
docker push <HOST>/<REPO>/<IMAGE>:<TAG>
docker pull <HOST>/<REPO>/<IMAGE>:<TAG>
```

and an example `docker tag a1b2c3d4e5f6 company.jfrog.io/docker-local/froggy-app:v1.0.0`. **What each part does:** `<IMAGE_ID>` can also be a name; `<HOST>` is the server, `<REPO>` the repository key (here `docker-virtual`), `<IMAGE>` the image name and `<TAG>` the tag. For the Accounts API the three commands become `docker tag accounts-api:1.0 artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6`, then the same name with `push`, then with `pull`. The page also says that a multi-platform image is pushed with `docker buildx build --platform ... --push` (it names Artifactory 7.21.2 or newer for that) and that a client needs **read** permission to see image names and the right permission to push ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)).

**5. Which repository does a push to `docker-virtual` land in?** A virtual repository stores nothing; JFrog's settings for a virtual repository include a **default deployment repository**. The JFrog page on managing configuration entities (https://docs.jfrog.com/artifactory/docs/managing-configuration-entities) lists the field `defaultDeploymentRepo` as the default local repository for artifacts deployed to the virtual repository. A virtual Docker repository as JSON, built from the field names of the Repository Configuration JSON page (https://jfrog.com/help/r/jfrog-rest-apis/repository-configuration-json) and the Create Repository API (https://docs.jfrog.com/artifactory/reference/createrepository), **sample assembled from those pages, not run here**:

```
{
  "key": "docker-virtual",
  "rclass": "virtual",
  "packageType": "docker",
  "repositories": ["docker-local", "docker-release-local", "docker-remote"],
  "defaultDeploymentRepo": "docker-local"
}
```

**What each part does:** `key` is the repository name used in image names; `rclass` says virtual; `packageType` says Docker; `repositories` is the list searched on a pull, in order; `defaultDeploymentRepo` is where a push goes. It is sent with `PUT /artifactory/api/repositories/docker-virtual`. With this setting the pipeline pushes to `docker-virtual/accounts-api:44-1dcebe6` and the image lands in `docker-local`. A pull of the same name finds it there. After promotion the same image is **also** visible in `docker-release-local`, which is also a member of the virtual repository.

The stand-in registry cannot model this: it does not distinguish repositories, it keeps every path it is given. The Jenkins stand-in of [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) therefore pushes **directly** to `docker-local` and `docker-release-local`, which is what the real promotion produces, and I say so there.

**6. Docker Hub through `docker-remote`.** A remote repository fetches from an outside registry on the first request and keeps a copy. Docker Hub's own page on pull limits (https://docs.docker.com/docker-hub/usage/pulls/) says an unauthenticated client gets 100 pulls per six hours per IP address (a /64 for IPv6), an authenticated free account 200, and over the limit the answer is HTTP `429` with a `toomanyrequests` error ([doc 18 section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) shows where that string appears in Kubernetes). The JFrog Docker repository page says a remote repository proxies Docker Hub and recommends authenticating it to avoid rate limits. The change in a Dockerfile is only the host and path of the `FROM` line, **sample, not run here** (Docker Hub is blocked on this machine):

```
FROM artifactory.example.com/docker-virtual/python:3.13-slim
```

**What each part does:** this is the base image of [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) with the Artifactory host and the virtual repository added in front. The first build asks `docker-virtual`, which asks `docker-remote`, which asks Docker Hub once and keeps the layers; every later build, on any agent, is served from Artifactory. The base image of doc 05's pinning rule ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)) is then pinned in **one** place. The local stand-in images `pybase:2` and `pgbase:1` used in this series were made because Docker Hub could not be reached; they are not Artifactory.

**7. The cluster pulls with `artifactory-pull`.** The Deployment of doc 19 names `imagePullSecrets: artifactory-pull` ([doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). That Secret has the type `kubernetes.io/dockerconfigjson` and holds the **same kind of JSON** that `docker login` wrote into `config.json`, as one value. `kubectl` is not installed here, so the Secret itself was not created. What can be run for real is the JSON that the Secret must contain, with the made-up login of doc 19:

```
$ python3 -c "import json, base64; u, p, s = 'ci-user', 'made-up-token', 'artifactory.example.com'; cfg = {'auths': {s: {'username': u, 'password': p, 'auth': base64.b64encode(f'{u}:{p}'.encode()).decode()}}}; print(json.dumps(cfg, indent=1)); print('secret value (base64 of the json):'); print(base64.b64encode(json.dumps(cfg).encode()).decode())"
{
 "auths": {
  "artifactory.example.com": {
   "username": "ci-user",
   "password": "made-up-token",
   "auth": "Y2ktdXNlcjptYWRlLXVwLXRva2Vu"
  }
 }
}
secret value (base64 of the json):
eyJhdXRocyI6IHsiYXJ0aWZhY3RvcnkuZXhhbXBsZS5jb20iOiB7InVzZXJuYW1lIjogImNpLXVzZXIiLCAicGFzc3dvcmQiOiAibWFkZS11cC10b2tlbiIsICJhdXRoIjogIlkya3RkWE5sY2pwdFlXUmxMWFZ3TFhSdmEyVnUifX19
```

**How to read this output:** (1) The command builds the structure the Docker client reads: `auths`, then the host, then `username`, `password` and `auth`, where `auth` is base64 of `ci-user:made-up-token` (`Y2ktdXNlcjptYWRlLXVwLXRva2Vu`), the same encoding the login run showed. (2) The last line is that JSON encoded again as base64, which is how it would sit in the `data` field of a Secret manifest. (3) Doc 19's example Secret wrote the same JSON without the `auth` field in `stringData`, which the kubelet accepts because it can build `auth` from `username` and `password`; I did not test that here, it is the behaviour described in the Kubernetes documentation for this Secret type. The command that makes the Secret in one line, **sample, not run here**:

```
kubectl create secret docker-registry artifactory-pull \
  --docker-server=artifactory.example.com \
  --docker-username=ci-user \
  --docker-password=made-up-token \
  --namespace accounts-dev
```

**What each part does:** `docker-registry` is the Secret kind; the name is `artifactory-pull`; the three `--docker-*` flags are the host, the user and the token; `--namespace` matters because a Secret exists only in one namespace, so **each** namespace that pulls (`accounts-dev` and `accounts-prod` here) needs its own copy. The user should be a read-only account (the `k8s-puller` of [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)), never the CI account that can push.

**8. Helm charts go to Artifactory too.** Doc 19 ended with "package the chart and push it to a chart repository" ([doc 19 section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases)). Artifactory holds Helm charts in two ways. From the Helm OCI page of JFrog (https://docs.jfrog.com/artifactory/docs/helm-oci-repositories), **sample, not run here** (Helm is not installed here):

```
helm package chart/accounts-api
helm push accounts-api-0.1.0.tgz oci://artifactory.example.com/helm-local
```

**What each part does:** `helm package` makes the `.tgz`; `helm push` with the `oci://` prefix stores the chart as an OCI artifact in a Helm OCI repository, `helm-local` here (a made-up name). The page says the `oci://` prefix is mandatory and that the user needs both **Deploy/Cache and Annotate** permissions on the target repository ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)). The older way is a classic Helm repository where the file is uploaded with `curl -u<USER>:<PASSWORD> -T <FILE> "https://<HOST>/artifactory/helm-local/<FILE>"` and Artifactory builds the `index.yaml` (page "Deploy Helm Charts via API").

### Connecting back

The simple version said "log in, tag, push, pull". Points 2 to 4 ran each of them for real against a stand-in that speaks the same registry protocol, and showed three things the simple version only hinted at: login stores a reversible text, a tag is only a name, and a second push moves no bytes because the registry checks each layer by its hash. Points 5 to 8 said where the real product differs (default deployment repository, remote cache for Docker Hub, pull secret, Helm) and labelled each as a documentation sample. The post office story maps one to one: ID check, label, parcel, "already have that" and the street address that starts with the repository key. [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) opens the box: what the Docker client sends over the wire.
