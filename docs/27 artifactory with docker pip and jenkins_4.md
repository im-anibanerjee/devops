# 27 — Artifactory with Docker, pip and Jenkins, part 4 of 4: how the output was captured, and the interview and practice questions

Parts 1 to 3 explained the Docker client, pip, twine, the JFrog CLI and the Jenkinsfile stages against Artifactory. This last part does two things. [section 7](#7-how-the-output-in-this-doc-was-actually-captured) is the account of what was run for real, what was a stand-in, what was built by a script and what is only a labelled documentation sample, with the findings that surprised me. [section 8](#8-interview-questions-and-practice-questions) is the exam: interview questions with short answers and links, a guide on how to talk about Artifactory in an interview, and eight practice questions that you can run yourself.

**Common questions about this part, and where each one is answered:**

- Which outputs of doc 27 were real, and which were samples? → [section 7](#7-how-the-output-in-this-doc-was-actually-captured)
- What did the stand-ins stand in for, and what do they not show? → [section 7](#7-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about Artifactory with Docker, pip and Jenkins? → [section 8](#8-interview-questions-and-practice-questions)
- How do I talk about Artifactory if I only practised on stand-ins? → [section 8](#8-interview-questions-and-practice-questions)
- Which practice questions are in the practice file? → [section 8](#8-interview-questions-and-practice-questions)

---

## 7. How the output in this doc was actually captured

### Simple version

Doc 27 has four kinds of output. **Real:** the Docker client, pip, twine and the Jenkins stand-in runner, run in this workspace. **Stand-in:** the registry and the package index they talked to, which were not Artifactory. **Built by a script:** the build-info record. **Sample:** everything that exists only in the real product, copied in spirit from the JFrog documentation, with the link, and labelled "not run here". Nothing is invented.

### Real-life example

A driving instructor who has no real motorway nearby. The student drove on a closed track that has the same signs (the stand-in), read the rules of the motorway from the official book (the samples), and the log says which was which. Nobody claims the track is the motorway.

### Real-world use case

In an interview, "I ran this" and "I read this" are different claims and an interviewer can tell. This section lets Ani say exactly which is which: the conversation of `docker push` was observed on a stand-in; the promotion REST call and the `jf` output were read from JFrog's pages.

### Technical deep dive

**1. What ran, and with what.**

| piece | status | what stood in, and the difference |
|---|---|---|
| `docker login`, `tag`, `push`, `pull` (client side) | **real** | the real Docker 29 client, against the registry stand-in `mini_registry.py` on `127.0.0.1:21800`; no TLS, two users, one blob store for every path |
| the registry's log of requests | **real** | printed by the stand-in; Artifactory implements the same registry API, the log shows the conversation, not Artifactory's internals |
| a read-only user refused a push (`insufficient_scope`) | **real**, on the stand-in | the refusal and its words are the stand-in's, written to follow the Docker token specification; Artifactory's own words were not seen |
| `docker tag` of a local image to an Artifactory style name | **real** | the host is made up; nothing was sent to it |
| `pip` with `index-url`, `trusted-host`, `.netrc`, a login in the URL | **real** | `pypiserver` with a password file on `127.0.0.1:21801`; the public package `six` came by pypiserver's **redirect** to `pypi.org`, not from a cache |
| `twine check` and `twine upload`, and the refusal of a second upload | **real** | `pypiserver`; its refusal was `400`, Artifactory's answer for a forbidden overwrite was not seen |
| the wheel and the source archive of `accounts-utils` 1.1.0 | **real files** | made with `python -m build` earlier in the session; not rebuilt, so the checksums in the build info are the checksums of the uploaded file |
| the two Jenkins stages with plain Docker | **real run** on a **stand-in** Jenkins | the doc-22 runner (`minirunner`) reads the Jenkinsfile and runs each `sh`; it is not Jenkins |
| `Jenkinsfile.artifactory` (with `jf`) | **not run**, **linted** only | no Jenkins and no `jf` here; the stand-in lint says `ok` for both Jenkinsfiles |
| the promotion | **modelled** | a second push of the same digest to the second repository; real promotion is one API call inside the server |
| the build-info record | **built by a script** from real layers and a real wheel | its shape follows the JFrog page; it is not the output of `jf rt build-publish`; its checksums were checked against `sha1sum` and `md5sum` |
| the Kubernetes pull secret JSON | **computed for real**, Secret **not created** | `kubectl` is not installed; the base64 and JSON were made by a Python line |
| the `npm pack` look at `jfrog-cli-v2-jf` | **real** | the package was fetched and read, not run; its `bin/jf` is empty and `init.js` downloads from a blocked host |
| `jf` output, REST calls, repository JSON, Helm push, Docker Hub through `docker-remote`, promote API body | **sample** | each labelled `sample from <source>, not run here`, with the link, and a line-by-line explanation |
| Artifactory itself, Xray, Jenkins, Kubernetes, Helm | **not run** | not obtainable here; nothing about their behaviour is stated without a source |

**2. How the real runs were captured.** Each run is a short shell script that sets up a clean state, runs each command through a small recorder that writes `$ command` and its output to a file, and masks long ids. The registry stand-in and the `pypiserver` were started in the background, their process ids written to files, and **stopped by pid** at the end. The Docker config (`DOCKER_CONFIG`) and the pip home were private folders, so no real login was touched. The ports were `21800` (registry) and `21801` (package index) for the doc; `21810` and `21811` in the practice file. The same scripts were run **twice** (an earlier session and mine). The second run reproduced the first with three differences that mean nothing: the order of parallel `Pushed` lines, a column called `EXTRA` in `docker images`, and times. Docker objects that were created (local tags of the form `127.0.0.1:21800/...`) were removed by name after each run; the shared images `pybase:1`, `pybase:2`, `pgbase:1`, `accounts-api:1.0` and `accounts-api:test` were not touched.

**3. Findings that surprised me, kept on purpose.**

- **Docker tries HTTPS first.** Every conversation with the plain-HTTP stand-in starts with a request the stand-in cannot read (a TLS hello). Docker falls back to HTTP for `127.0.0.0/8` only if it gets a plain HTTP answer; the first version of the stand-in closed the connection and the client printed `EOF` ([section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) point 2).
- **Two wordings, `Layer already exists` and `Already exists`**, in one push output; I think it is the containerd image store of Docker 29 but did not test it ([section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) point 4).
- **An image built by BuildKit has two manifests**, the image and a provenance attestation, so a push of "one image" stores seven blobs, not five ([section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) point 4).
- **pip says `from versions: none` for a 401**, with no word about the login ([section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) point 1).
- **The JFrog pages disagree** on whether `jf config add` prints a line on success ([section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli) point 2). I show both and do not choose.
- **The default of `--env-exclude` is replaced, not extended.** My first draft of the Jenkinsfile lost two of the six patterns and the file was corrected ([section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 1; the practice file, question 7, shows the effect).
- **The stand-in shares blobs between repository paths**, which makes the "promotion" look cheaper than a registry that keeps blobs per repository would ([section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 3).

**4. Open doubts.** Not tested: how Artifactory answers a push by a user without rights (exact words); whether a Docker 29 push creates extra manifests in the Artifactory tree (the JFrog article says it can, I read it, I did not run it); the behaviour of a virtual PyPI repository for uploads; the `jf docker push` output, which the JFrog page does not show; whether `--copy=true` in `build-promote` also copies the tag layout of a Docker image the way the Docker promote API does (the page about the build promotion does not say it for Docker). Each is a question to ask when a real instance is available.

### Connecting back

The simple version said four kinds of output and nothing invented. The table is that promise in rows, with the difference between the stand-in and the product written in each row where it matters. The driving instructor story maps to point 1: closed track, official book, and a log that says which was which. Points 3 and 4 are where the track and the road may differ.

---

## 8. Interview questions and practice questions

### Simple version

This is the exam: sixteen interview questions with short answers, a guide for talking about Artifactory when your practice was on stand-ins, and eight practice questions in the practice file.

### Real-life example

A mock interview with a friend: the friend asks, you answer in four sentences, then you check the notes to see whether the answer was right, and later you try the exercises without looking.

### Real-world use case

Artifactory is on Ani's resume. The usual questions are: what is it, why use it, how does a pipeline use it, how do you keep secrets and versions safe, and what happens when it breaks. The table gives a short answer to each and points to the place in doc 26 or 27 that proves it.

### Technical deep dive

**1. Interview questions.**

| # | question | short answer | where |
|---|---|---|---|
| 1 | What is Artifactory, and why not just Docker Hub? | A binary repository manager: one place for Docker images, Python packages and other files, with checksums, permissions, build info and promotion. Docker Hub is a public registry for images with pull limits. | [doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), [doc 26 section 9](26%20artifactory%20fundamentals_4.md#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries) |
| 2 | Local, remote, virtual: what are they? | Local holds our own files; remote proxies and caches an outside registry; virtual is one address that searches several of them. | [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| 3 | How does the pipeline get an image into Artifactory? | Log in with a credential from Jenkins, tag with host/repository/name:tag, push (or `jf docker push` for build info), then publish build info. | [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 4 | What does `docker login` store? | A base64 `user:password` per host in `~/.docker/config.json`; it is encoding, not encryption, so use a read-only token and log out. | [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| 5 | Why does the second push move nothing? | The client asks `HEAD` for each layer by its sha256; the registry says it has it; only the manifest and tag are written. | [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) |
| 6 | What is the 401 before the token? | The registry's challenge: it says where to get a token; the client exchanges the credential and repeats the request with `Bearer`. | [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) |
| 7 | Digest or tag: which one is the identity? | The digest, the sha256 of the manifest; a tag is a movable label. Pin by digest when it must not change. | [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) |
| 8 | What is promotion, and why not rebuild for production? | It marks the build released and makes the same files visible in the release repository; a rebuild produces new bytes that were never tested. | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 9 | What is build info? | A record of one CI run: name, number, commit, modules and the checksums of every artifact; it lets you trace a running image to a build and promote or discard by build. | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 10 | How do you point pip at Artifactory? | `index-url` of the virtual PyPI repository in `pip.conf` or `PIP_INDEX_URL`, the login in `.netrc` or a masked environment variable. | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) |
| 11 | Why not `--extra-index-url`? | Pip takes the highest version from any index, so an outsider's package can win (dependency confusion); one virtual address keeps the order on the server. | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package), [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| 12 | `pip` says `from versions: none` for a package you know exists. What do you check? | The login first (a 401 shows as "none"), then the repository name, the package name and whether the version was published to the local repository. | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) |
| 13 | How does the cluster pull from a private registry? | A Secret of type `kubernetes.io/dockerconfigjson` named in `imagePullSecrets`, one per namespace, with a read-only user. | [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) |
| 14 | How do you keep secrets out of the pipeline and out of build info? | `withCredentials` (masked, not interpolated by Groovy), tokens with least permissions, `--env-exclude` patterns (including `*psw*` and `*auth*`), no secrets in the Dockerfile or the image. | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) |
| 15 | What is the JFrog CLI for? | A wrapper over the REST API that adds build info, checksum deploy and promotion in a few commands; the pipeline works without it but loses the build record. | [section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli) |
| 16 | How do you roll back, and what must retention not delete? | Redeploy a known good tag; keep the release repository and as many builds as the oldest tag still running. | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 6, [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback) |

**2. Artifactory in an interview: how to say it.** Use four steps for any question: **the problem** (what goes wrong without it), **the mechanism** (one or two sentences), **an example from your own project** (the `accounts-api` pipeline: tag `44-1dcebe6`, `docker-virtual`, promotion after approval), and **the limit** (what you did not do). Examples of the speaking pattern:

- "In our pipeline the build pushes `accounts-api:<build>-<commit>` to a virtual Docker repository, then a promotion step after the approval makes the same image visible in a release repository. The point is that production runs the bytes that were tested."
- On what you ran: "I practised the Docker and pip protocols against stand-in servers and read the Artifactory parts from JFrog's documentation; I have not administered a production instance." That is a strong answer, because it says what you can prove and does not pretend.
- When you do not know: "I would check the repository's permission target and the token scope first" is better than a guess about a product detail. Name the **first three things you would look at**, not the answer.
- Say the **numbers** you saw: 7 blobs for one image with its attestation, `Layer already exists` on the second push, a 401 before every token.

Keep the vocabulary exact: *repository key*, *virtual repository*, *default deployment repository*, *promotion*, *build info*, *access token*, *checksum-based storage*. If the interviewer uses a word you have not met, ask them what it means in their setup.

**3. Practice questions (solved in the practice file).** The file `27 artifactory with docker pip and jenkins.sh` in the practice folder has eight questions. Each is a few commands, a block of short notes and the real output. They need only `bash`, `python3`, `pip` and `curl`; question 4 also needs Docker. No Artifactory is needed.

| # | question | idea it trains | section |
|---|---|---|---|
| 1 | Cut an image name into host, repository, image and tag; handle a port and a missing tag. | the image path | [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| 2 | Build the auth string that `docker login` stores, decode it, and build the JSON of the pull secret. | what login stores | [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| 3 | Write a 21-line registry login in Python and walk 401, token and 200 with `curl`. | the token flow | [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) |
| 4 | Tag a local image with an Artifactory style name and show it is a second name for one image. | `docker tag` | [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| 5 | Run `pip` against an index that needs a login: see `from versions: none`, then use `.netrc`. | pip with a login | [section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) |
| 6 | Write a build-info record for two files with their checksums and check one against `sha1sum`. | build info | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 7 | Test which environment variable names an exclude list removes, and what a shorter list leaves in. | secrets in build info | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 8 | Check the order of Jenkinsfile stages (push, approve, promote, deploy) and look for a literal secret. | promotion placement | [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |

**4. Questions to think about (not solved).**

- The release repository allows no overwrite and no delete. A bad image was promoted. What are your options, and which one leaves a record? ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens), [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 5.)
- Two builds of the same commit produce two tags and two digests. Which one does production run, and how do you know? ([section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) point 4, [section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 4.)
- The cluster pull secret was made from the CI account by mistake. What can an attacker who reads it do, and how do you fix it without downtime? ([section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) point 7, [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens).)
- A Docker build installs packages from the virtual PyPI repository and needs a token. How do you keep the token out of the image layers? ([section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) point 6.)
- The promotion stage fails after the approval was given. Is the build released? What does the pipeline do next? ([section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 2.)

### Connecting back

The simple version promised sixteen questions, a guide and eight practice tasks. The table gives the short answers with their proofs; the speaking guide turns the "ran it" and "read it" difference of [section 7](#7-how-the-output-in-this-doc-was-actually-captured) into a habit; the practice file lets Ani repeat the small ideas (names, login, token flow, tags, pip login, build info, secrets, stage order) with real output. Doc 29 closes the series with a recap of the whole path, from [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared) to a pipeline that ships the image to Artifactory and a cluster that pulls it.
