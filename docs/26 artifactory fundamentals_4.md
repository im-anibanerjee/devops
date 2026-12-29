# 26 — Artifact repositories and JFrog Artifactory, part 4 of 4: the neighbours, the evidence, and the interview

Part 3 ([part 3](26%20artifactory%20fundamentals_3.md)) covered permissions, scanning and keeping Artifactory running. This last part does three things. [section 9](#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries) puts Artifactory next to the things people compare it with (Docker Hub, Sonatype Nexus, the cloud registries) using only what the vendors' own documentation says. [section 10](#10-how-the-output-in-this-doc-was-actually-captured) is the honest account of what was run for real, what was a stand-in, what was a labelled sample and what was not run. [section 11](#11-interview-questions-and-practice-questions) is the exam: fourteen interview questions, a short "Artifactory in an interview" guide, and the practice questions of the practice file. [Doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) continues with the hands-on work: Docker, pip, the JFrog CLI and the Jenkinsfile.

**Common questions about this part, and where each one is answered:**

- Why not just use Docker Hub? → [section 9](#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries)
- How is Artifactory different from Nexus, Google Artifact Registry and Amazon ECR? → [section 9](#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries)
- What exactly ran here, and what is only a sample? → [section 10](#10-how-the-output-in-this-doc-was-actually-captured)
- What will an interviewer ask about Artifactory, and what do I say? → [section 11](#11-interview-questions-and-practice-questions)
- How do I describe my experience accurately if I used it only through Jenkins? → [section 11](#11-interview-questions-and-practice-questions)

---

## 9. Artifactory against Docker Hub, Nexus and the cloud registries

### Simple version

Several products store build results. **Docker Hub** is a public shop for container images. **Cloud registries** (Amazon ECR, Google Artifact Registry) are storage inside one cloud. **Nexus** is the closest rival: a repository manager from another company. **Artifactory** is a repository manager that holds **many package types in one place**, with build information, promotion and scanning around it. Which one fits depends on how many kinds of packages you keep and where your machines run.

### Real-life example

Four ways to keep tools. A public tool library (Docker Hub): free to borrow a few at a time, open to everyone, not yours. A tool store in the building of one big company (a cloud registry): convenient if you are a customer of that company, sells only some kinds of tools. A rival warehouse with the same layout (Nexus). And your own large warehouse with shelves for every kind of tool, a log of who took what and an inspector (Artifactory).

### Real-world use case

A team that only builds container images for one cloud may be happy with that cloud's registry. A team that builds images, Python wheels and Java jars, wants one login and one retention rule for all, wants to cache the public registries so builds do not depend on the internet, and wants the promoted release image to be provably the tested one: that is the case a repository manager is built for.

### Technical deep dive

**1. The comparison, from the vendors' own pages.** Each cell below comes from a page I read; I did not test any of these products here.

| | Artifactory | Docker Hub | Sonatype Nexus Repository | Google Artifact Registry | Amazon ECR |
|---|---|---|---|---|---|
| what it is | repository manager, many package types | public container registry (and private repositories) | repository manager, many formats | cloud service, many formats | cloud service, container images |
| own packages | local repositories | your repositories on the hub | **hosted** repositories | **standard** repositories | private repositories |
| cache of someone else's registry | **remote** repositories | not its job | **proxy** repositories | **remote** repositories (Docker Hub, Maven Central, PyPI and others) | **pull through cache** rules (several upstream registries) |
| one address in front | **virtual** repositories | no | **group** repositories | **virtual** repositories | no (a registry per account and region) |
| scanning | Xray (a separate product) | Docker's own scanning offers (not read here) | not read here | Artifact Analysis can scan cached packages | not read here |
| where it runs | self-hosted or JFrog's cloud | Docker's cloud | self-hosted or Sonatype's cloud | Google Cloud | AWS |

Sources: the Artifactory column is [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories); Nexus: its repository management page (https://help.sonatype.com/repomanager3/nexus-repository-administration/repository-management) says it supports hosted, proxy and group repositories; Google: the repository overview (https://docs.cloud.google.com/artifact-registry/docs/repositories) names the three modes (standard, remote, virtual) and says remote repositories act as proxies for sources such as Docker Hub, Maven Central and PyPI; AWS: the pull-through-cache page (https://docs.aws.amazon.com/AmazonECR/latest/userguide/pull-through-cache.html) says rules sync an upstream registry into your private registry, and the page also lists **tag immutability** as a repository setting. The same three ideas appear under three sets of names, which is the useful thing to say in an interview: **hosted/standard/local, proxy/remote, group/virtual**.

**2. The Docker Hub limit, and why companies proxy it.** The Docker documentation on pull limits (https://docs.docker.com/docker-hub/usage/pulls/) says: **100 pulls per 6 hours for an unauthenticated user per IPv4 address (or IPv6 /64 subnet)**, **200 per 6 hours for a logged-in free personal account**, and unlimited (fair use) for paid plans. A pull is counted per manifest, so a multi-architecture image counts once for each architecture; the replies carry the headers `ratelimit-limit` and `ratelimit-remaining`; over the limit the answer is HTTP `429`. Think about the consequence: forty build agents behind one office address all share the same 100. A remote repository (`docker-remote`) pulls from the hub **once** and serves everyone else from its cache, and it can log in to the hub with one paid account. This is the commonest practical reason to put a repository manager in front of the hub, and it comes before security in most companies' list. (The limits are a policy that can change; the numbers are those on the page when I read it, 2026-12-27.)

**3. Registries compared with repository managers.** A **registry** speaks one protocol (the Docker/OCI registry API) and stores images. A **repository manager** speaks many and adds the layers around the storage that [part 2](26%20artifactory%20fundamentals_2.md) covered: build info, properties, promotion, cleanup. For images only, a registry plus a good CI is often enough. The decision grows toward a repository manager when: more than one package type is stored; the company wants one place to set permissions, cleanup and scanning; builds must keep working when the internet or a public registry is down (a cache); or auditors ask "which exact bytes ran in production, and what tested them?".

**4. A shared lesson from Google's page.** The Google virtual repository overview (https://docs.cloud.google.com/artifact-registry/docs/repositories/virtual-overview) says that if `pip` is configured to search PyPI **and** a virtual repository, the package may come straight from PyPI because pip chooses the latest version regardless of source, and that configuring pip with **only** the virtual repository lets the server control the priority. That is exactly what the dependency-confusion run of [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) point 5 showed with two real servers. It is a property of **pip**, and any product has to be used the same way: **one address**.

**5. A decision table for the series.**

| situation | choice | why |
|---|---|---|
| a small team, images only, one cloud | the cloud's registry | fewer parts, built-in access control |
| images and Python wheels and jars, a CI server, a Kubernetes cluster | a repository manager (Artifactory or Nexus) | one place for rules, caching and promotion |
| must pass an audit about what ran in production | a repository manager with build info and scanning | the record of the build, the checksum, the scan |
| builds must not depend on the public internet | a remote repository or a pull-through cache | files already used keep installing |
| personal learning, nothing private | Docker Hub and PyPI directly | nothing to set up |

### Connecting back

Simple version: public library, one company's store, a rival warehouse, and your own warehouse with an inspector. Real-life example: the four ways to keep tools. Technical part: the table maps the same three ideas to each product's names; the Docker Hub limit explains why a remote repository comes first in practice; the Google note and the earlier pip run show the same lesson from two directions. In the series the choice is Artifactory, because the resume names it and because [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) needs the combination of Docker, pip and Jenkins in one product.

---

## 10. How the output in this doc was actually captured

### Simple version

This section lists, without decoration, **what was actually run** while writing this doc, **what was a stand-in** (a real program that does one part of Artifactory's job), **what is a documentation sample** (text copied in spirit from JFrog's pages, with its link, and not run) and **what was not run at all**. The rule behind it: a doc may state only what it proved.

### Real-life example

A test report for a new bridge. Some parts were tested with the real steel (real runs). Some with a small wooden model (stand-ins). Some are quoted from the manufacturer's handbook (samples). Some were not tested and the report says so. Nobody should walk on the bridge on the strength of the handbook alone.

### Real-world use case

Before relying on this doc on a real Artifactory, a reader should know that **no Artifactory ran here**. Every screen, every REST answer and every CLI output that belongs to Artifactory is a sample. The first run on a real server is the first real test of those details, and the lines below say which ones to check first.

### Technical deep dive

**1. What ran for real (the ideas Artifactory is built on).**

| thing | tool and version | where |
|---|---|---|
| checksums, md5, sha1, sha256 of a built wheel | `md5sum`, `sha1sum`, `sha256sum`, wheel built with `python -m build` | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| rebuilding the same source gives a different wheel; `SOURCE_DATE_EPOCH` fixes it | setuptools build, run three times | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| checksum-based storage | `filestore_demo.py`, SQLite and files | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| a PyPI index with upload, refusal of a second upload, the sha256 in the link | `pypiserver` 2.4.3 and `twine` | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| a mirror index, a private index, offline mode, shadowing, `mirror_whitelist`, non-volatile index | `devpi` | [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories), [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| dependency confusion | two `pypiserver` instances, `pip` | [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| a generic repository: PUT, GET, 401, 403, checksum deploy | `generic_repo.py` (stand-in), `curl` | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| a Maven layout | `javac`, `jar`, `maven_layout.py` | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| retention then garbage collection | `retention_demo.py` | [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| the permission model | `perm_eval.py` (stand-in) | [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) |
| two nodes on one folder | `generic_repo.py` twice | [section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live) |
| a dependency scan | `pip-audit` 2.10.1 against the Accounts API's `requirements.txt` and an old pin | [section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits) |
| the layers of the real image | `docker image inspect accounts-api:1.0` | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |

**2. What was a stand-in, and what it lacks.**

| real thing | stand-in | what it does not do |
|---|---|---|
| PyPI local repository | `pypiserver` | no virtual or remote repositories, no build info, no permission targets (a password file only) |
| PyPI remote and virtual repositories | `devpi` indexes with `bases` | a different product; the idea (cache plus private) is the same, the settings are not |
| generic repository | `generic_repo.py` | users in the script, a table in memory, no properties |
| Maven local repository | a layout written by a script | `mvn deploy` itself could not run, because Maven Central is not reachable here (the real error is shown in [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic)) |
| permission targets | `perm_eval.py` | my reading of the documented model; virtual repositories are not modelled |
| Xray | `pip-audit` | no indexing of images, no watches or policies, no blocking |
| HA cluster | two copies of the generic stand-in | no database, which is exactly what the run shows is missing |

**3. What is a documentation sample, with its source** (all labelled "sample from ..., not run here" where they appear): repository configuration JSON ([section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories), JFrog REST "Repository Configuration JSON"); PyPI client settings ([section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic), JFrog PyPI repositories page); Docker repository layout ([section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic), two JFrog help articles); Set Item Properties ([section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention)); build info fields ([section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention), JFrog "About Build Info" and "Build Upload"); build promotion and Docker promotion ([section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention), JFrog knowledge base and REST pages); `jf rt build-discard` and the Package Cleanup Policy API ([section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention)); permission target JSON and the Access API note ([section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)); access token creation ([section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)); blocked download status ([section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)); HA, filestore and replication descriptions ([section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live)); the Docker Hub, Nexus, Google and AWS facts ([section 9](#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries)).

**4. What was not run at all.** An Artifactory server of any kind (the JFrog download hosts and Docker Hub are blocked here and I did not look for ways around that). The web interface. `jf` (the JFrog CLI): its npm package only downloads the binary from a JFrog host, so it could not be installed ([doc 27 section 5](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#5-the-jfrog-cli)). Xray. Replication. An HA cluster. Access tokens against a real server. `mvn deploy` (blocked as shown). Nothing was entered anywhere as a real credential: the passwords and tokens in the runs (`made-up-pw-1` to `made-up-pw-6`, `made-up-token-abc123`, `testpw-not-real`) are test values.

**5. Which captures were re-run on the day the doc was finished.** The runs of `pypiserver` plus `twine`, the generic repository, the Maven layout, retention, permissions, two nodes, `pip-audit` and the Docker layers were run or re-run on 2026-12-27 in this workspace. The checksum, rebuild, filestore, `devpi` and dependency-confusion runs were captured earlier the same day by the first pass of this work with the same tools and were reused as they are; none of them involves Docker or a container, so the engine restarts that happened in between cannot have changed them. If two measurements ever disagree in this doc, the text says so; I found none.

**6. Surprises that were kept.** (a) `mvn` could not run at all: the first teaching moment is that build tools need their own plugin repository (an Artifactory remote of Maven Central is the usual fix, [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories)). (b) `pip --extra-index-url` installed `99.0.0` from the "public" index over the internal `1.0.0`: the dependency-confusion attack, reproduced. (c) Rebuilding gave a different wheel. (d) After `volatile=True` a different file replaced a released name on the `devpi` index. (e) Two nodes on a shared folder disagreed because a table was in memory.

### Connecting back

Simple version: what was proved, what stood in, what was quoted, what was skipped. Real-life example: the bridge report. Technical part: the tables map each claim to a tool and a section; the largest gap is the whole Artifactory product, and the samples fill it with sources. The first thing to verify on a real server: the URL shapes in [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) point 3, the promotion call in [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 3, and the token call in [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) point 4.

---

## 11. Interview questions and practice questions

### Simple version

This is the exam for the fundamentals of Artifactory: fourteen questions an interviewer may ask, each with a short answer and a link to the section that proves it; then a short guide on **how to talk about Artifactory in an interview**; then eight practice questions that you can run yourself.

### Real-life example

A mock interview with the answer sheet beside it. Cover the answers, say yours aloud, then follow the link of any weak answer.

### Real-world use case

The questions are not "what is Artifactory" alone. They are "why would a company run one", "what is the difference between a local and a virtual repository", "how do you stop an untested image from reaching production". The answers below are short versions of the walks in the doc.

### Technical deep dive

**1. Interview questions and short answers.**

| # | question | short answer | proof |
|---|---|---|---|
| 1 | What is an artifact repository, and why use one instead of a shared folder? | A server that stores build results by version with a checksum, permissions, build records and an audit trail. A share cannot promise that a name always means the same bytes. | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| 2 | What is a checksum and how is it used? | A fingerprint of the bytes (SHA-1, SHA-256, MD5). It verifies downloads, names the stored file, and lets identical bytes be stored once. | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| 3 | Explain local, remote and virtual repositories. | Local: you push to it. Remote: a caching proxy of someone else's repository. Virtual: one address that searches a list of local and remote repositories. | [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| 4 | Which repository does `docker push` to a virtual repository write to? | The virtual repository's **default deployment repository**; without one the push is refused. | [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| 5 | What is dependency confusion, and how do you stop it? | A public package with the same name as an internal one and a higher version gets installed when a client searches both. Give clients **one** address (the virtual repository), pin versions, and set the order or priority on the server. | [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| 6 | How does Artifactory store files? | Bytes once, named by SHA-1, in a filestore; a database maps paths to checksums. Copy and move are database operations; deleting frees disk only after garbage collection. | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 7 | What is build info? | A JSON record of a build: name and number, commit, modules with artifacts and their checksums. Published after the push; later used for scanning and promotion. | [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 8 | What is promotion, and why not build again for production? | Moving or copying a tested build to another repository (and recording the status) so the file that runs is the file that was tested; a rebuild gives different bytes. | [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention), [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| 9 | How do you keep the disk from filling up? | Cleanup policies (by age, last download, keep last N), build discard, and garbage collection; clean only the testing repository. | [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 10 | What is a permission target? | A rule that names repositories, path patterns, and the actions (read, write, annotate, delete, manage) of users and groups. | [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) |
| 11 | How should Jenkins authenticate, and what happened to API keys? | With a token of a robot user, stored as a Jenkins credential. New API keys can no longer be created from Artifactory 7.98; identity and reference tokens replace them. | [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) |
| 12 | What does Xray add? | Scans stored artifacts and builds against known vulnerabilities and licences, with watches, policies and violations; can block downloads and re-checks when new advisories appear. | [section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits) |
| 13 | High availability against replication? | HA: several nodes in one site sharing a database and a filestore. Replication or federation: copies of repositories at other sites. | [section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live) |
| 14 | Why put a remote repository in front of Docker Hub? | To avoid the pull limit (100 per 6 hours per unauthenticated IP, 200 for a free login), to keep builds working when the hub is slow, and to log what is pulled. | [section 9](#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries) |

**What each row means:** each answer can be said in two or three sentences; the last column links to the section that has the runs or samples behind it.

**2. Artifactory in an interview: how to say it.** *The 30-second answer:* "Artifactory is a binary repository manager: it stores what builds produce (Docker images, Python wheels, Java jars) with checksums, permissions and build records. In my pipeline Jenkins builds the image, pushes it with a tag made of the build number and the commit, publishes build info, and after tests and an approval the image is promoted to a release repository that production pulls from. Developers and the cluster use a virtual repository as the single address." *The whiteboard walk:* draw Jenkins, `docker-local`, `docker-release-local`, `docker-virtual`, the cluster with its pull secret, and a remote repository to the public registry; mark where promotion and Xray sit. *The honest limit:* "I used it through Jenkins and the CLI; the administration side (repository creation, permissions, HA) I know from the documentation and from running stand-ins of each idea." Saying exactly what you ran is better than claiming everything; the questions that follow ("what happens when the push fails halfway?") are answered by understanding the mechanism, as [part 2](26%20artifactory%20fundamentals_2.md) showed. *Three questions to expect at the end:* "How do you roll back?" (deploy the previous tag; it is still there because nothing was overwritten, [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)). "How do you know what is in production?" (the tag and digest, the build info, the scan). "What do you do when Artifactory is down?" (running Pods keep running; builds fail at the push; the cluster cannot pull new nodes' images, [section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live)).

**3. Practice questions (solved in the practice file).** The file `26 artifactory fundamentals.sh` in the practice folder has eight questions. Each is a few commands, a block of short notes, and the real output. They need only `bash`, `python3`, `pip` and `curl`; no Docker and no Artifactory.

| # | question | idea it trains | section |
|---|---|---|---|
| 1 | Print the md5, sha1 and sha256 of a small file, change one character, and print them again. | what a checksum is | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| 2 | Write the same zip file twice, once with the clock and once with a fixed time, and compare the hashes. | reproducible builds | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| 3 | Write a 16-line blob store keyed by sha1, deploy three files (two with the same bytes), and count blobs and rows. | checksum-based storage | [section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) |
| 4 | Start a 21-line HTTP server that accepts `PUT`, refuses to overwrite, and answers `GET` with a checksum header. | a generic repository | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| 5 | Build a wheel, serve it as a simple index with `http.server`, and install it with `pip --index-url`. | a PyPI repository | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) |
| 6 | Serve two indexes with the same package name and different versions and reproduce dependency confusion with `--extra-index-url`. | virtual repository need | [section 3](26%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) |
| 7 | Keep the last 2 of 5 versions with a retention rule, then run garbage collection and count files. | retention and GC | [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 8 | Write a permission table as JSON and check six requests against it. | permission targets | [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) |

**4. Questions to think about (not solved).**

- A cleanup policy deletes every package not downloaded for 180 days. Which of the series' repositories must it never touch, and why? ([section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 5.)
- The release repository forbids the `latest` path. How would a developer test an image without a tag? What could go wrong with a digest-only reference? ([section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) point 2, [doc 24 section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install).)
- Two Artifactory nodes share one disk but each keeps its own cache of the path table. Write the sequence of events that leads to a `404` for a file that exists. ([section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live) point 3.)
- A pipeline publishes build info before the push. What does the Build Upload page say will happen? ([section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 2, [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion).)

### Connecting back

Simple version: questions, a speaking guide and practice. Real-life example: the mock interview. Technical part: each answer maps to a section that holds a run or a sample; the guide tells you to say what you ran. Continue with [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md): the Docker client against a registry (a stand-in registry, run for real), pip against an authenticated index, the JFrog CLI and the two Artifactory stages of the Jenkinsfile.
