# 29 — The whole pipeline recapped, with interview questions across all five tools, part 5 of 6: the Artifactory questions and the common wrong answers

Part 4 ([part 4](29%20the%20whole%20pipeline%20recap_4.md)) held the Kubernetes and Jenkins questions. This part holds the Artifactory questions ([section 9](#9-interview-questions-artifactory)), written in the same four-line form plus the proof-level line, and then the common wrong answers to questions about all five tools, each with the reason it is wrong and the fix ([section 10](#10-the-common-wrong-answers-and-how-to-fix-them)). The wrong answers are the ones the docs of this series corrected, so every fix links to a run or a reading.

**Common questions about this part, and where each one is answered:**

- Why Artifactory and not Docker Hub or a shared folder, and what are local, remote and virtual repositories? → [section 9](#9-interview-questions-artifactory)
- What do `docker login`, `tag` and `push` really do against a registry, and what is a digest? → [section 9](#9-interview-questions-artifactory)
- What are build info and promotion, and why does production not get a rebuild? → [section 9](#9-interview-questions-artifactory)
- How does the cluster pull from a private registry? → [section 9](#9-interview-questions-artifactory)
- Which answers do candidates get wrong most often, and what is the better answer? → [section 10](#10-the-common-wrong-answers-and-how-to-fix-them)

---

## 9. Interview questions: Artifactory

### Simple version

Fifteen questions about Artifactory, the store where the pipeline keeps the images and packages it makes. The answers come from [docs 26](26%20artifactory%20fundamentals_1.md) and [27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md). Artifactory itself could not be installed on the machine that wrote the series, so the answers rest on small stand-ins that speak the same protocols (a registry, a package index), on real checksum and storage experiments, and on the JFrog documentation, and each answer says which.

### Real-life example

A warehouse with numbered shelves and a logbook. Every box that comes in is weighed and stamped with a fingerprint; the logbook says which delivery it arrived with; the same box can be moved to the "released" shelf without being repacked; and only people with the right badge can put things in or take them out. A shared folder is a pile of boxes on the floor: you cannot be sure the box named "final" is the one that was tested.

### Real-world use case

Artifactory is on the resume. The usual questions are: what is it and why use it, how does a pipeline use it, how do you keep secrets and versions safe, and what happens when something breaks. The strongest answer uses the `accounts-api` pipeline as the example: tag `44-1dcebe6`, the repository `docker-virtual`, promotion after approval.

### Technical deep dive

**1. What backs these answers.** **Artifactory was not run.** It is not obtainable on the machine that wrote the series ([doc 26 section 10](26%20artifactory%20fundamentals_4.md#10-how-the-output-in-this-doc-was-actually-captured), [doc 27 section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured)). What ran for real: the Docker client (login, tag, push, pull) against a stand-in registry (`mini_registry.py`), pip and twine against a stand-in package index, checksum and storage experiments, a devpi mirror, a dependency-confusion demo, a retention and garbage-collection demo, a permission evaluator, and a Jenkins stage run by the stand-in runner. The build-info record was built by a script, not by `jf`. Everything that only the real product prints (repository JSON, `jf` output, the promotion call) is a labelled sample with a source link. The host `artifactory.example.com` is made up.

**2. The questions.**

**A1. What is Artifactory, and why not Docker Hub or a shared folder?**

- In plain words: it is a warehouse for everything your builds produce, with a fingerprint on every item, a record of where it came from and locks for who may touch it. A shared folder cannot promise that a name always means the same contents.
- With the terms: a **binary repository manager**: one place for Docker images, Python packages, Maven files and generic files, with checksums, permissions, build info, promotion and an audit trail. Docker Hub is a public registry for images with pull limits ([doc 26](26%20artifactory%20fundamentals_1.md) gives 100 pulls per 6 hours for an unauthenticated address and 200 for a free login); a remote repository in front of it avoids the limit, keeps builds working when the hub is slow and logs what is pulled.
- Taught in: [doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), [doc 26 section 9](26%20artifactory%20fundamentals_4.md#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries).
- If they push: "Nexus, ECR, Google?" The comparison table of [doc 26 section 9](26%20artifactory%20fundamentals_4.md#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries).
- Proof level: reading plus real checksum and storage experiments; the comparison is documentation.

**A2. What are local, remote and virtual repositories?**

- In plain words: local is your own shelf; remote is a copy-desk that fetches from someone else's shelf and keeps what it fetched; virtual is one front counter that looks on several shelves for you.
- With the terms: local: you push to it; remote: a caching proxy of another repository; virtual: one address that searches an ordered list of local and remote repositories. A `docker push` to a virtual repository writes to its **default deployment repository** and is refused if there is none. The series uses `docker-local`, `docker-release-local`, `docker-remote`, `docker-virtual`, `pypi-local`, `pypi-remote`, `pypi-virtual` and `generic-local`.
- Taught in: [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories).
- If they push: "Why give clients one address?" Dependency confusion (A5).
- Proof level: reading plus a real generic-repository server and a devpi mirror; the JSON of repositories is a sample.

**A3. How does Artifactory store files, and how do you keep the disk from filling up?**

- In plain words: each distinct file is stored once, named by its fingerprint; two paths with the same contents share one copy. Deleting something only frees the space later.
- With the terms: **checksum-based storage**: the bytes once, named by SHA-1, in a filestore; a database maps paths to checksums, so copy and move are database operations and deleting frees disk only after **garbage collection**. Keep the disk in check with cleanup policies (by age, last download, keep last N), build discard and GC, and clean only the testing repository, never the release repository.
- Taught in: [doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention).
- If they push: "What must retention not delete?" The release repository and as many builds as the oldest tag still running ([doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)).
- Proof level: a real filestore and retention demo written for the doc; the product's own screens are samples.

**A4. What package types did you use, and how do the layouts differ?**

- In plain words: the same warehouse speaks several languages: Docker for images, PyPI for Python, Maven for Java, and "generic" for anything else.
- With the terms: Docker repositories speak the registry API (path `host/repository/image:tag`); PyPI repositories serve an index that `pip` reads (`index-url`) and accept uploads from `twine`; Maven repositories follow a fixed path layout (group, artifact, version); generic repositories hold files by path. Each type has its own metadata.
- Taught in: [doc 26 section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic).
- If they push: "Could you show a Maven build?" `mvn` could not reach Maven Central here, so the Maven layout was produced by a script ([doc 26 section 10](26%20artifactory%20fundamentals_4.md#10-how-the-output-in-this-doc-was-actually-captured)).
- Proof level: pypiserver, twine and a Docker registry stand-in ran; the Maven layout was scripted.

**A5. What is dependency confusion, and how do you stop it?**

- In plain words: if the installer looks in two places and picks the highest version number, an outsider can publish a package with your internal name and a bigger number, and it wins.
- With the terms: a public package with the same name as an internal one and a higher version is installed when a client searches both indexes. The run: with `--extra-index-url`, version 99.0.0 beat 1.0.0. Fix: give clients **one** address (a virtual repository), keep the order or priority on the server, pin versions, and do not use `--extra-index-url`.
- Taught in: [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories), [doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package).
- If they push: "How does pip use the virtual address?" `index-url` in `pip.conf` or `PIP_INDEX_URL`, the login in `.netrc` or a masked variable.
- Proof level: real, against two local index servers.

**A6. How does the pipeline get an image into Artifactory?**

- In plain words: it logs in with a badge stored in Jenkins, puts the full address on the box label, and sends the box.
- With the terms: `docker login` with a credential (`withCredentials`, single-quoted `sh`, `--password-stdin`), `docker tag` to `artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6`, `docker push`, then publish **build info** (`jf docker push` and `jf rt build-publish` do the push and the record in one tool). The image name is host, repository key, image, tag. The repository key is the first path part after the host.
- Taught in: [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes).
- If they push: "Can you show the real push output?" The output in the docs is a sample from the Docker documentation for the real server and a real log for the stand-in ([doc 27 section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)).
- Proof level: the Docker client was real, the server was a stand-in; the Jenkinsfile with `jf` was only linted.

**A7. What does `docker login` store?**

- In plain words: it writes your username and password in a file on the computer, in a scrambled-looking but easily undone form.
- With the terms: a base64 `user:password` per host in `~/.docker/config.json`. Base64 is encoding, not encryption. So use a read-only token for pulls, a narrow token for pushes, and `docker logout` at the end of the job. The Kubernetes pull secret holds the same kind of JSON.
- Taught in: [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory).
- If they push: "How do you decode it?" One line of `base64 -d`; the practice question 2 of [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) does it.
- Proof level: real; computed with Python and shell, with made-up passwords.

**A8. What does the Docker client send when it pushes, and why does the second push move nothing?**

- In plain words: before sending a layer the client asks "do you already have this one?" by its fingerprint. If yes it skips it, so a second push only writes the label.
- With the terms: the first request gets a **401 challenge** that says where to get a token; the client exchanges the credential for a token and repeats the request with `Bearer`. For each layer it sends `HEAD /v2/<name>/blobs/sha256:...`; if the registry has it, nothing is uploaded ("Layer already exists"); then the manifest is `PUT` under the tag. An image built by BuildKit has two manifests (the image and a provenance attestation), so one image stored seven blobs. A read-only user got `insufficient_scope`. Docker tries HTTPS first and falls back to HTTP only for `127.0.0.0/8`.
- Taught in: [doc 27 section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real).
- If they push: "Artifactory's own wording?" Not seen; the stand-in's words follow the Docker token specification ([doc 27 section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured)).
- Proof level: real log of a real client against a stand-in.

**A9. Digest or tag: which one is the identity?**

- In plain words: the digest. A tag is a sticky note that can be moved to another box; the digest is the box's own fingerprint.
- With the terms: the digest is the sha256 of the image manifest; a tag is a movable pointer. One image can have many names: the second tag moves no layers. Pin by digest when the bytes must not change. In the pipeline, two builds of the same commit give two tags and two digests, which is why the tag includes the build number.
- Taught in: [doc 27 section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests), [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared).
- If they push: "Which would production run, and how do you know?" The tag the pipeline set (`44-1dcebe6`), and build info says which digest that was.
- Proof level: real, with Docker and the stand-in registry.

**A10. What is build info, and what is the JFrog CLI for?**

- In plain words: build info is the receipt of one pipeline run: what was built, from which commit, and the fingerprints of every file. The JFrog CLI is a helper that does the paperwork in one command.
- With the terms: a JSON record with the build name (`accounts-api-pipeline`), number, commit, modules and the sha1, sha256 and md5 of every artifact, published after the push; later used for scanning, for promotion and discard by build, and to trace a running image to a build. The CLI (`jf`) wraps the REST API: `jf config add`, `ping`, `docker push`, `rt build-publish`, `build-promote`, `build-discard`. The pipeline works without it but loses the build record. `--env-exclude` **replaces** the default list (`*password*;*psw*;*secret*;*key*;*token*;*auth*`), it does not extend it.
- Taught in: [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention), [doc 27 section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion).
- If they push: "Did you run `jf`?" No: it could not be installed; its output is a sample, and the build-info record was built by a script and checked against `sha1sum` and `md5sum`.
- Proof level: record built by a script from real layers and a real wheel; CLI output is a sample.

**A11. What is promotion, and why not rebuild for production?**

- In plain words: promotion moves the already-tested box to the "released" shelf. A rebuild would pack a new box that nobody tested.
- With the terms: promotion marks the build released and makes the same files visible in the release repository (`docker-release-local`); a rebuild gives different bytes and a different digest. In the pipeline the stage `Promote in Artifactory` sits after `Approve prod` and before `Deploy to prod`. In the [doc 26](26%20artifactory%20fundamentals_1.md) sample the release repository allows no overwrite and no delete, and its permission target excludes `**/latest/**`.
- Taught in: [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens).
- If they push: "A bad image was promoted?" Options: roll back to a known good tag; the choice that leaves a record is a new version, not an overwrite.
- Proof level: modelled by a second push of the same digest to a stand-in; the real promotion call is a sample. The stand-in shares blobs between paths, which makes a promotion look cheaper than on a registry that keeps blobs per repository.

**A12. How are users, permissions and tokens organised, and how should Jenkins log in?**

- In plain words: people and robots get badges; a rule says which badge opens which shelf for reading or writing; the robot's badge only opens what it needs.
- With the terms: users and groups, **permission targets** (repositories, path patterns and actions: read, write, annotate, delete, manage) and **access tokens**. In the [doc 26](26%20artifactory%20fundamentals_1.md) sample: `accounts-ci` for the pipeline user `jenkins-bot`, `accounts-release` (include `accounts-api/**`, exclude `**/latest/**`), and a read-only `k8s-puller`. Jenkins authenticates with a token of a robot user stored as a Jenkins credential; **new API keys can no longer be created** from Artifactory 7.98.
- Taught in: [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens), [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them).
- If they push: "Least privilege?" One token per purpose, scoped, with expiry.
- Proof level: a permission evaluator ran for real on the sample JSON; the product screens are samples.

**A13. How does the Kubernetes cluster pull from a private registry?**

- In plain words: the cluster needs its own badge, a read-only one, kept as a secret in each namespace.
- With the terms: a Secret of type `kubernetes.io/dockerconfigjson` (the pull secret `artifactory-pull`) named in `imagePullSecrets` of the Pod, one per namespace, made from a read-only user, not the CI account. Without it the Pod shows `ImagePullBackOff` with `pull access denied` or `unauthorized`.
- Taught in: [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app), [doc 18 section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff).
- If they push: "What if the pull secret came from the CI account?" Whoever reads the Secret can push; recreate it from the read-only user, and rotate the CI token.
- Proof level: the Secret's JSON was computed with Python; the Secret was never created (no `kubectl`); the `ImagePullBackOff` messages are from Docker and from samples.

**A14. How do you point pip at Artifactory, and what does `from versions: none` mean?**

- In plain words: you tell pip one address to ask, and give it the login. If the login is wrong pip does not say so; it only says it found nothing.
- With the terms: `index-url` of the virtual PyPI repository in `pip.conf` (or `PIP_INDEX_URL`), credentials in `.netrc` or a masked variable, never in the Dockerfile layers. A 401 is reported by pip as "from versions: none"; check the login first, then the repository name, the package name and whether the version was published to the local repository. Publishing uses `twine` with a `.pypirc`; a second upload of the same version is refused.
- Taught in: [doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package).
- If they push: "Token inside a Docker build?" Keep it out of the layers with a BuildKit secret mount ([doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).
- Proof level: real pip and twine against a stand-in index that checks a password file; Artifactory's own refusal wording was not seen.

**A15. What does Xray add, and how do high availability and replication differ?**

- In plain words: Xray is the inspector who checks the boxes in the warehouse against a list of known dangers. High availability is having several workers at one warehouse; replication is a second warehouse in another city.
- With the terms: **Xray** scans stored artifacts and builds for known vulnerabilities and licences, with watches, policies and violations, can block a download and re-checks when new advisories appear. **High availability** is several nodes in one site sharing a database and a filestore; **replication** or federation copies repositories to other sites. A node's own cache of the path table can be stale (the [doc 26](26%20artifactory%20fundamentals_1.md) two-node demo).
- Taught in: [doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits), [doc 26 section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live), [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report).
- If they push: "Did you run Xray?" No: nothing from Xray was run; every Xray output is a sample, and `pip-audit` was the scan that ran ([doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)).
- Proof level: two nodes on a shared folder were demonstrated for real; Xray and HA behaviour are documentation.

**3. How to use the questions.** A6, A9 and A11 form the story the interviewer wants: the pipeline pushes `44-1dcebe6`, the digest is the real identity, and the same bytes are promoted after approval. A10 and A13 are the follow-ups that show you have touched real systems. If you are asked "how long did you run Artifactory in production?", the true answer is in [section 12](29%20the%20whole%20pipeline%20recap_6.md#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation).

### Connecting back

The simple version promised fifteen questions on the store of the pipeline. A1 to A5 explain what it is, how it stores and which repository types exist; A6 to A9 are the wire: names, login, push, digest; A10 and A11 are what makes it more than a file server, build info and promotion; A12 to A14 are who may touch it and how the cluster and pip use it; A15 is Xray and scaling. The warehouse example maps to all of them: the fingerprint is the checksum and digest, the logbook is the build info, and the released shelf is the release repository.

---

## 10. The common wrong answers, and how to fix them

### Simple version

Some wrong answers come up again and again, because they sound right. This section lists them, one table per tool: the wrong answer, why it is wrong in one sentence, and the better answer with the doc that proved it. If you hear yourself saying one of the left-hand sentences in an interview, stop and use the right-hand one.

### Real-life example

A maths teacher's list of "mistakes to avoid on the exam": forgetting the minus sign, dividing instead of multiplying. Knowing the usual mistakes is half of avoiding them, because you notice the moment you start to make one.

### Real-world use case

An interviewer often gives a statement that is almost right and watches whether you correct it ("so a container is a small virtual machine, right?"). Spotting the near-miss, and replacing it with the exact version, is what a junior who has really worked with the tool does.

### Technical deep dive

**1. Docker.**

| common wrong answer | why it is wrong | better answer | proof |
|---|---|---|---|
| "A container is a lightweight virtual machine." | there is no guest kernel; it is a process | a process with a limited view (namespaces) and budget (cgroups) on the host kernel | [doc 01 section 3](01%20docker%20fundamentals_1.md#3-a-container-is-not-a-small-virtual-machine), [doc 01 section 4](01%20docker%20fundamentals_1.md#4-what-a-container-really-is-a-process-with-a-limited-view-and-a-limited-budget) |
| "`EXPOSE` opens the port." | it only records a number in the image | `-p` or `-P` publishes; without it `docker ps` shows `8000/tcp` and nothing reaches it | [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck), [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) |
| "`latest` is the newest version." | it is a tag like any other and can point anywhere | use a unique tag or a digest; the pipeline never uses `latest` | [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared), [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) |
| "Deleting the file in a later `RUN` shrinks the image." | layers only add; the earlier layer keeps the bytes | clean up in the same `RUN` or use a multi-stage build | [doc 02 section 8](02%20dockerfiles%20and%20images_3.md#8-image-size-base-images-and-why-deleting-a-file-does-not-shrink-an-image) |
| "`depends_on` waits until the database is ready." | the plain form orders starts only | health check plus `condition: service_healthy` | [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem) |
| "An `ARG` is safe for a password because it is gone after the build." | the `ARG` line stays in `docker history` | BuildKit secret mount for builds, mounted files or a store at run time | [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck), [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) |
| "`localhost` reaches the database container." | `localhost` is this container | the database container's name on a user-defined network | [doc 03 section 5](03%20docker%20networking%20and%20volumes_2.md#5-the-accounts-api-reaches-its-database-by-name) |
| "A restart policy restarts an unhealthy container." | Docker marks unhealthy and does nothing more; `docker kill` is not restarted either | restart policies react to exit; Kubernetes' liveness probe restarts | [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies) |

**2. Microservices.**

| common wrong answer | why it is wrong | better answer | proof |
|---|---|---|---|
| "Microservices are always better." | network calls, no shared transaction, more to run | start with a modular monolith; split where team or load forces it | [doc 07 section 2](07%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right) |
| "Services can share one database, it is simpler." | a column rename in one breaks another (shown) | each service owns its tables and others use its API | [doc 07 section 3](07%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) |
| "Retry every failure." | against a hung service three attempts took 3.06 s and tripled the load | retry reads, or writes with an idempotency key, with backoff and jitter; add a breaker | [doc 08 section 5](08%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) |
| "A timeout means the request did not happen." | the other side may have finished the work | use an idempotency key and read the state before repeating | [doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [doc 08 section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id) |
| "Use one database transaction across services." | they are separate databases | a saga with compensations and idempotent steps | [doc 07 section 6](07%20microservices%20fundamentals_2.md#6-data-across-services-eventual-consistency-and-the-saga), [doc 08 section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) |
| "The gateway checks the key, so the services need no other protection." | anything inside the network can still call a service | add network policies and keep the gateway free of business rules | [doc 08 section 4](08%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id), [doc 14 section 9](14%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which) |
| "Each service's own logs are enough." | one request crosses four services | a correlation id on every line | [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line) |

**3. Kubernetes.**

| common wrong answer | why it is wrong | better answer | proof |
|---|---|---|---|
| "A Pod is a container." | a Pod is one or more containers sharing an address and volumes | the smallest deployable unit | [doc 12 section 2](12%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage) |
| "A failing readiness probe restarts the Pod." | it only removes the Pod from the Service endpoints | liveness restarts; readiness controls traffic | [doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) |
| "A namespace isolates the network." | it scopes names, permissions and quotas | add a NetworkPolicy (and a network plugin that enforces it) | [doc 10 section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file), [doc 14 section 9](14%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which) |
| "A Secret is encrypted." | values are base64, reversible without a key | RBAC, encryption at rest, an external store; keep real values out of Git | [doc 16 section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) |
| "Changing the ConfigMap updates the running environment variables." | env values are copied when the container starts | roll out again (a checksum annotation does it), or mount as a file | [doc 16 section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files), [doc 19 section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) |
| "The limit decides where the Pod is placed." | the scheduler adds up requests | requests place, limits are ceilings; CPU throttles, memory kills (137) | [doc 12 section 8](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled), [doc 18 section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) |
| "A database is a Deployment with three replicas." | no stable names or per-Pod disks, and no replication | a StatefulSet with a headless Service and `volumeClaimTemplates`; replication is the database's job | [doc 16 section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) |
| "The Service has no endpoints, so restart the Pods." | the selector probably does not match the labels | compare `selector` with `--show-labels` | [doc 18 section 10](18%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label), [doc 14 section 4](14%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) |
| "The manifest passed validation, so it is right." | a schema checks shape, not the rules between fields | `--strict`, then `kubectl apply --dry-run=server` on a cluster | [doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api), [doc 18 section 11](18%20kubectl%20and%20troubleshooting_4.md#11-how-the-output-in-this-doc-was-actually-captured) |
| "Use the Pod IP." | it changes with every replacement | a Service and its DNS name | [doc 14 section 2](14%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable) |

**4. Jenkins.**

| common wrong answer | why it is wrong | better answer | proof |
|---|---|---|---|
| "Jenkins builds the code." | Jenkins runs other tools on agents and records what happened | it is the scheduler and recorder around `pip`, `docker`, `kubectl` | [doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels) |
| "Run builds on the built-in node, it is simpler." | builds could read `JENKINS_HOME` with the credentials | 0 executors on the built-in node; build on agents | [doc 21 section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) |
| "Put the password in a double-quoted `sh`; Jenkins masks it." | Groovy expands it into the command, and masking is exact text only | single-quoted `sh` with `withCredentials` | [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) |
| "Poll the repository every minute." | it waits, asks every time and merges pushes | a webhook with a checked signature | [doc 21 section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured), [doc 24 section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| "Clean up the containers in `always`." | `always` runs before `failure`, so the evidence is gone | clean up in `cleanup`, which runs last | [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback), [doc 22 section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure) |
| "The unit tests passed, so the image works." | tests run the source, not the image | a smoke test that starts the shipped image | [doc 24 section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it) |
| "Tag the image `latest`." | an old tag is overwritten and rollback is lost | build number plus commit | [doc 24 section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |
| "We ran the pipeline on Jenkins." (when it was a stand-in) | it was not a real Jenkins | say exactly what ran and what was read | [doc 21 section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured), [doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured) |

**5. Artifactory.**

| common wrong answer | why it is wrong | better answer | proof |
|---|---|---|---|
| "Artifactory is a file server." | no checksums, versions, permissions or build records | a binary repository manager | [doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| "A virtual repository stores files." | it is one address over other repositories | pushes go to its default deployment repository | [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| "Rebuild the image for production." | new bytes that were never tested | promote the tested image | [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| "The tag is the identity of the image." | a tag can move | the digest is | [doc 27 section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests) |
| "`docker login` encrypts the password." | it stores base64 | read-only tokens, `docker logout` | [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| "Add the internal index with `--extra-index-url`." | pip picks the highest version from any index (99.0.0 beat 1.0.0) | one virtual address as `index-url` | [doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package), [doc 26 section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| "`from versions: none` means the package does not exist." | a 401 shows this way | check the login first | [doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) |
| "Deleting an artifact frees the disk at once." | garbage collection frees it later | run GC; keep the release repository out of cleanup | [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| "The cluster can pull with the CI account." | whoever reads the Secret can push | a read-only user per namespace | [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| "Use an API key for Jenkins." | new API keys can no longer be created from 7.98 | a token of a robot user | [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) |

**How to read these tables:** the first column is the sentence to avoid, the second is the reason in one line, the third is what to say instead, and the last is the section that showed it. The rows marked with a number (3.06 s, 99.0.0 against 1.0.0, the Docker history line) are the ones where the doc ran an experiment, so you can say "I saw that".

**6. How to correct yourself in the room.** If you notice you gave a near-miss, say "let me be more exact" and give the better answer. That costs nothing and usually scores better than the first answer would have.

### Connecting back

The simple version said wrong answers sound right and that the fix is to know the near-misses. The five tables are those near-misses, each with the reason and the proof. The exam-mistakes example fits: the left column is the list of mistakes to avoid, the right column is the correct method, and the last column is the page of the textbook where it was shown.

---
