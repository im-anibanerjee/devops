# 05 — Docker security and production use, part 3 of 4: scanning, pinning, and what production expects

Parts 1 and 2 ([part 1](05%20docker%20security%20and%20production_1.md), [part 2](05%20docker%20security%20and%20production_2.md)) locked the container and kept the secrets out of the image. This part is about the things you do **around** the image: checking it for known security problems ([section 6](#6-image-scanning-and-reading-a-vulnerability-report)), fixing which version of a base image and of each package you build from ([section 7](#7-pinning-base-image-versions-and-digests)), and the habits a production platform expects from a container: logs on standard output, health checks, restart policies, a tiny init process and a gentle stop ([section 8](#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)). The first two answer "what is inside my image, and will it be the same tomorrow?"; the third answers "what happens when it breaks at three in the morning?".

What ran for real: the Python scanner `pip-audit`, the pinning experiments (a base image that moves, a digest that does not), the package hashes, and every log, restart, zombie and signal test. What did **not** run: any image scanner (Trivy, Grype, Docker Scout were not available, so the one scanner report shown is a **labelled sample** from the Trivy documentation) and any registry (this machine cannot reach one, so digests are shown for local images only). Everything keeps the `d05-` prefix and host ports 20500 to 20599.

**Common questions about this part, and where each one is answered:**

- What does an image scanner look at, and what does it not find? → [section 6](#6-image-scanning-and-reading-a-vulnerability-report)
- How do I read a Trivy-style report: severity, installed and fixed version? → [section 6](#6-image-scanning-and-reading-a-vulnerability-report)
- Does `pip-audit` find anything in the Accounts API, and how do I know the scanner works? → [section 6](#6-image-scanning-and-reading-a-vulnerability-report)
- What is the difference between a tag and a digest, and which one should a `FROM` line use? → [section 7](#7-pinning-base-image-versions-and-digests)
- What happens to my build when the maintainer of a base image moves a tag? → [section 7](#7-pinning-base-image-versions-and-digests)
- How do I pin Python packages so that a changed file is refused? → [section 7](#7-pinning-base-image-versions-and-digests)
- Where should logs go, and what happens to a log file inside the container? → [section 8](#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)
- Which restart policy should I use, and does Docker restart an unhealthy container? → [section 8](#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)
- Why `--init`, and why does `docker stop` sometimes take ten seconds? → [section 8](#8-what-production-expects-logs-to-stdout-health-checks-restart-policies)

---

## 6. Image scanning, and reading a vulnerability report

### Simple version

Software is built from other people's software, and every so often someone finds a flaw in one of the pieces and gives it a public number (a **CVE**, for example `CVE-2024-12797`). A **scanner** reads the list of everything installed in your image, looks each name and version up in a database of known flaws, and prints the matches with a severity and the version that fixes it. It cannot find a flaw nobody has reported yet, and it says nothing about mistakes in your own code. It is a smoke detector, not a fire brigade: cheap, automatic, and worth having in every pipeline.

### Real-life example

A car recall list. The maker publishes "these parts, in these model years, are faulty; replace with this part". You check your car's parts list against it. A match means a visit to the garage; no match means only that no recall has been published yet for the parts you have.

### Real-world use case

A pipeline stage ([doc 24 section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)) scans every image after it is built and **fails the job** when a fixable high or critical problem is found, so a vulnerable image never reaches the registry. Artifactory's Xray scans what is stored there ([doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)), and the Jenkins security notes in [doc 21 section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller) say why the scan belongs in the pipeline and not on a developer's memory.

### Technical deep dive: proven for real, and one labelled sample

**1. What a scanner reads.** It cannot know what your program does; it reads **inventories**. For an image there are two: the operating system's package database (for Debian-based images, the file `/var/lib/dpkg/status`) and the language packages (for Python, a folder `NAME-VERSION.dist-info` per installed package). The capture counts what the Accounts API image holds:

```
# what a scanner reads inside an image: a list of installed packages. python packages are folders ending in .dist-info; operating system packages are listed in a dpkg status file
$ docker run --rm accounts-api:1.0 sh -c 'ls /usr/local/lib/python3.13/site-packages | grep -c "dist-info$"'
26

$ docker run --rm accounts-api:1.0 sh -c 'ls /usr/local/lib/python3.13/site-packages | grep "dist-info$" | head -6'
annotated_doc-0.0.7.dist-info
annotated_types-0.8.0.dist-info
anyio-4.16.0.dist-info
asyncpg-0.32.0.dist-info
bcrypt-5.1.0.dist-info
certifi-2026.11.20.dist-info

# the stand-in base has no operating system package database, so an operating system scan of it would have nothing to read
$ docker run --rm accounts-api:1.0 sh -c 'ls /var/lib/dpkg/status 2>&1; cat /etc/os-release 2>&1 | head -2'
ls: cannot access '/var/lib/dpkg/status': No such file or directory
cat: /etc/os-release: No such file or directory
```

**How to read this output:**

- The image has **26** Python packages installed, although `requirements.txt` names only 12: the other 14 are the packages those twelve need (the "dependencies of dependencies"). A scan of the 12 names alone misses them, which is why the second `pip-audit` run below reads the installed folder.
- Each folder name is `name-version.dist-info`: `anyio-4.16.0`, `asyncpg-0.32.0`. That pair is all the scanner needs for a lookup.
- This machine's stand-in base `pybase:2` has **no** `/var/lib/dpkg/status` and no `/etc/os-release`. A scanner would find no operating system packages to check, so a scan of this image here would say nothing about the system layer. That is a limit of the stand-in, not a good sign: the real `python:3.13-slim` is a Debian system with about a hundred such packages, and most findings in real reports come from that layer. Another reason image scanners could not be shown for real here.

**2. `pip-audit`, run for real.** `pip-audit` is a Python-only scanner from the Python Packaging Authority group. It is itself a Python package, so `pip` could install it here (PyPI is reachable through pip). It sends the package names and versions to a vulnerability service (by default the data behind PyPI) and prints matches:

```
# step 1: install the scanner (pip-audit is a python package, pypi is reachable here through pip)
$ /tmp/d05-work/auditvenv/bin/pip-audit --version
pip-audit 2.10.1

# step 2: audit the pinned list of the app (requirements.txt). --no-deps checks only the 12 names in the file
$ /tmp/d05-work/auditvenv/bin/pip-audit -r accounts-ctx/requirements.txt --no-deps --disable-pip 2>&1 | grep -v WARNING; echo exit code: ${PIPESTATUS[0]}
No known vulnerabilities found
exit code: 0

# step 3: audit what is really inside the image, including the packages pulled in by the 12 (copied out of the image with docker cp)
$ /tmp/d05-work/auditvenv/bin/pip-audit --path /tmp/d05-work/site 2>&1 | grep -v WARNING; echo exit code: ${PIPESTATUS[0]}
No known vulnerabilities found
exit code: 0

# step 4: a control. does the scanner find anything at all? two old versions with known problems, listed in a file, not installed
$ cat /tmp/d05-work/old-req.txt
jinja2==2.10
requests==2.19.0

$ /tmp/d05-work/auditvenv/bin/pip-audit -r /tmp/d05-work/old-req.txt --no-deps --disable-pip 2>&1 | grep -v WARNING | head -9
Found 22 known vulnerabilities in 2 packages
Name     Version ID              Fix Versions
-------- ------- --------------- ------------
jinja2   2.10    PYSEC-2021-66   2.11.3
jinja2   2.10    PYSEC-2019-217  2.10.1
jinja2   2.10    PYSEC-2019-217  2.10.1
jinja2   2.10    PYSEC-2021-66   2.11.3
jinja2   2.10    PYSEC-2026-1473 3.1.3
jinja2   2.10    PYSEC-2026-1474 3.1.4

$ /tmp/d05-work/auditvenv/bin/pip-audit -r /tmp/d05-work/old-req.txt --no-deps --disable-pip >/dev/null 2>&1; echo exit code: $?
exit code: 1

# step 5: ask for the other output format, which is easier for a pipeline to read (first 400 characters)
$ /tmp/d05-work/auditvenv/bin/pip-audit -r /tmp/d05-work/old-req.txt --no-deps --disable-pip -f json 2>/dev/null | head -c 400
{"dependencies": [{"name": "jinja2", "version": "2.10", "vulns": [{"id": "PYSEC-2021-66", "fix_versions": ["2.11.3"], "aliases": ["GHSA-g3rq-g295-4j3m", "CVE-2020-28493", "SNYK-PYTHON-JINJA2-1012994"], "description": "This affects the package jinja2 from 0.0.0 and before 2.11.3. The ReDoS vulnerability is mainly due to the `_punctuation_re regex` operator and its use of multiple wildcards. The las
```

**How to read this output:**

- Step 1: version 2.10.1 of the scanner, installed into a throw-away virtual environment so it does not touch the app.
- Step 2: `-r requirements.txt --no-deps` checks only the 12 pinned names and finds `No known vulnerabilities found`, exit code **0**. `--disable-pip` stops it from creating its own environment for dependency resolution.
- Step 3: `--path` points at the real installed packages, copied out of the image with `docker cp` (the folder holds all 26). Same answer, exit code 0. So, **on the day of the run, against that database**, the Accounts API image had no known flaw in its Python packages. Tomorrow's database may say otherwise; that is why scans run on every build and also on a schedule.
- Step 4 is the control, and the reason it exists matters. A scanner that prints "nothing found" is only useful if it **does** print something when there is something. A file with two old versions (`jinja2==2.10`, `requests==2.19.0`, nothing installed) gives `Found 22 known vulnerabilities in 2 packages`, a table with an ID (`PYSEC-2021-66`) and the **Fix Versions** column (`2.11.3`). Some IDs appear twice because the table has one row per package and advisory; I did not analyse why, and the count 22 is the scanner's own.
- Exit code **1** when something is found: that is the hook a pipeline uses. A shell step that runs `pip-audit` fails the stage when it returns anything but 0.
- Step 5: `-f json` gives the same facts for a program to read; each entry has the advisory ID, the fix versions and **aliases** such as `CVE-2020-28493`: one flaw often has several IDs (one per database).

**3. An image scanner report: a labelled sample.** Scanners that read whole images (Trivy, Grype, Docker Scout) were **not run** here: they are programs and databases that must be downloaded from hosts this machine cannot reach, and the Python package index is the only one it can use. What follows is a **sample copied in spirit from the Trivy documentation**, shown so that you can read a real report:

```
# sample from the Trivy documentation (reporting page, https://trivy.dev/dev/docs/configuration/reporting), not run here
# the command, the summary line, the column names and the two rows are from that page; I redrew the table with plain characters and shortened the titles
$ trivy image -f table golang:1.22.11-alpine3.20
Total: 6 (UNKNOWN: 2, LOW: 0, MEDIUM: 2, HIGH: 2, CRITICAL: 0)

Library     Vulnerability   Severity  Status  Installed Version  Fixed Version  Title
libcrypto3  CVE-2024-12797  HIGH      fixed   3.3.2-r1           3.3.3-r0       openssl: RFC7250 handshakes with unauthenticated servers ...
libcrypto3  CVE-2024-13176  MEDIUM    fixed   3.3.2-r1           3.3.2-r2       openssl: timing side-channel in ECDSA signature computation
```

**How to read this sample (it was not run here):**

- The first line names the command: `trivy image -f table IMAGE`, where `-f table` is the human-readable format (the default).
- `Total: 6 (UNKNOWN: 2, LOW: 0, MEDIUM: 2, HIGH: 2, CRITICAL: 0)` counts the findings by **severity**. Severity comes from the public scoring system CVSS (a number from 0 to 10, turned into the words LOW, MEDIUM, HIGH, CRITICAL). UNKNOWN means the databases give none.
- **Library** is the package, **Vulnerability** the CVE number, **Installed Version** what is in the image, **Fixed Version** the first release that repairs it. `Status: fixed` means a repair exists. A row with an empty fix column means nothing to upgrade to yet.
- The two sample rows are the same package, `libcrypto3` (part of OpenSSL, in an Alpine Linux base). Note what **kind** of finding this is: it is in the **base image's operating system layer**, not in the application. The cure is to rebuild on a newer base image, not to edit the app.

**4. Reading a report in practice.** A list of hundreds of rows is normal on an old image. Order your reading:

| question | why |
|---|---|
| Is there a **fixed version**? | If yes, upgrading (usually a newer base image tag, then a rebuild) closes it. If no, you can only accept the risk or switch base |
| Is it HIGH or CRITICAL? | Start there; the `--severity` option of Trivy filters a report to chosen levels |
| Is the package **used** by the app? | A flaw in a tool the container never runs matters less; a slim base ([doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run)) has fewer packages and so fewer rows |
| Is it reachable from outside? | A flaw in the web framework facing the network beats one in a build tool |
| Was it already there last week? | New findings between two builds are the useful signal |

In a pipeline the usual form is one line: the scanner exits non-zero when it finds at least one problem of the chosen severity, so the stage fails. Trivy has options for this (`--exit-code` together with `--severity`); this was **not** run here, it follows the same exit-code idea as the `pip-audit` run above.

**5. What a scan does not find.** Three things stay invisible: flaws nobody has reported (a "zero-day"), mistakes in your own code (a missing permission check), and **secrets baked into the image**, which most image scanners treat as a separate feature. The deleted `.env` of [section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) is exactly the kind of thing that the layer search found and a package scan would not. Scanning is one lock among the others, not a replacement for them: running as a normal user ([section 2](05%20docker%20security%20and%20production_1.md#2-running-as-a-non-root-user)), dropping capabilities ([section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) and pinning ([section 7](#7-pinning-base-image-versions-and-digests)) all limit what a flaw can do.

### Connecting back

The simple version said a scanner compares your installed list with a database of known flaws, and cannot find the unknown. The inventory run shows the list (26 packages, each a name and a version) and one gap (the stand-in has no operating system list). `pip-audit` shows both outcomes: nothing found for the Accounts API (exit 0), and 22 findings with fix versions for two old packages (exit 1), the control that proves the tool can speak. The recall list of the example is the database; the garage visit is the rebuild on a newer base.

---

## 7. Pinning base image versions and digests

### Simple version

Every `FROM python:3.13-slim` and every line in `requirements.txt` names something that other people keep updating. A **tag** (`3.13-slim`) is a name that the maintainer can move to a newer build at any time. A **digest** (`sha256:...`) is a fingerprint of the exact content, so it can never point to anything else. **Pinning** means writing down exactly which version you built from, so that the same file gives the same image next month, and a surprise change is something you choose, not something that happens to you.

### Real-life example

A recipe that says "flour" against one that says "this brand, this bag, batch 4471". The first tastes different when the mill changes its grain; the second always tastes the same, but nobody tells you when a better batch is out, so you must check the shelf yourself.

### Real-world use case

A build that worked on Friday and fails on Monday with no change in your repository is the classic symptom of an unpinned base. Security teams also want to know **exactly** which base image went into a release, to answer "were we affected?" when a flaw is announced. Registries and Kubernetes can refer to an image by digest ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)). Doc 27 pushes the image to Artifactory ([doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)).

### Technical deep dive: proven for real

![A tag moves, a digest does not](../diagrams/doc05_tag_vs_digest.png)

**How to read this diagram:** the grey boxes on the left are one **tag** (`base:stable`) on two different days. On Monday it points to release 1 (green, fingerprint beginning `19d3e7`); on Friday the maintainer publishes release 2 under the **same** name and the tag now points to the amber box (`64aa12`). The boxes on the right are two ways a downstream `FROM` line can name the base. The red one, `FROM base:stable`, follows the tag and silently gets release 2. The purple one adds the digest and keeps building from release 1 whatever happens to the tag. The note at the bottom says these are measured results, shown below.

**1. What a digest is.** An image is stored as a list of layers plus a small description file (a **manifest**, [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)). The **digest** is the sha256 hash (a fixed-length fingerprint computed from the bytes) of that description, written `sha256:` and 64 hexadecimal characters. Change one byte anywhere and the fingerprint changes completely; two different images cannot share one in practice. The capture lists the images of this doc with their digests, and shows that a base can be named by digest:

```
# the names of the images used in this doc, and their digests (the DIGEST column is for a registry digest)
$ docker images --digests --format 'table {{.Repository}}:{{.Tag}}\t{{.Digest}}\t{{.ID}}' | grep -E 'REPOSITORY|^(accounts-api:1.0|pybase:2|pgbase:1|d05-accounts)'
REPOSITORY:TAG                                                   DIGEST                                                                    IMAGE ID
d05-accounts-api:1.0-hardened                                    sha256:7ee426068a3a20139a7a3f962d6b3fb8d8f150309ba936c11e7688eaf9df8fd8   7ee426068a3a
pgbase:1                                                         sha256:bfed1b4fe48b0fb07c578aa63a080ded36f61d59c593b1fea5e14870dfa20561   bfed1b4fe48b
accounts-api:1.0                                                 sha256:3c820864134f263f81e34d06790b20b1fa7094ddb46ca7d3e65b5b6be8f06caf   3c820864134f
pybase:2                                                         sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e   a72c4e499215

$ docker image inspect pybase:2 --format 'Id={{.Id}}  RepoDigests={{.RepoDigests}}'
Id=sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e  RepoDigests=[pybase@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e]

# a base image named by digest builds. the digest here is the one the doc 02 build printed for pybase:2
$ docker build -q -f Dockerfile.digest -t d05-pin:digest . && docker run --rm d05-pin:digest
sha256:da6c81c37bc696829ef75aa69477c3cf326e79341444e35311c1d06da85d400a
built from a base named by its digest

# a digest that does not exist is refused, whatever the tag says (the message is shortened)
$ docker build -q -f Dockerfile.baddigest -t d05-pin:bad . 2>&1 | head -3 | cut -c1-230
Dockerfile.baddigest:1
--------------------
   1 | >>> FROM pybase:2@sha256:0000000000000000000000000000000000000000000000000000000000000000
```

**How to read this output:**

- `docker images --digests` adds the DIGEST column. For these local images the digest equals the image ID (`7ee426068a3a...` for the hardened image). A digest in a **registry** is the hash of the manifest as stored there and can differ from the local ID; that was not tested, because no registry could be reached (the Artifactory docs, [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), will show a push).
- `RepoDigests=[pybase@sha256:a72c4e49...]` is the form to copy into a `FROM` line: `name@sha256:...`.
- A Dockerfile whose first line is `FROM pybase:2@sha256:<the digest of pybase:2>` builds and runs (`built from a base named by its digest`).
- A digest that does not exist (64 zeros) is refused at the `FROM` line (the message is cut here to its first lines): a digest is a fact, not a hint. When both a tag and a digest are given, the digest is what is checked.

**2. The experiment: a maintainer moves the tag.** The capture simulates the maintainer with a small base image `d05-base:stable` that prints its release number. It builds release 1, makes three downstream Dockerfiles, then builds release 2 **under the same tag** and rebuilds each downstream image:

```
# a moving tag: today the tag d05-base:stable names release 1. a second local name, r1, is kept for it
$ docker build -q -t d05-base:stable drift >/dev/null; docker tag d05-base:stable d05-base:r1; docker image inspect d05-base:stable --format 'd05-base:stable -> {{.Id}}'; docker run --rm d05-base:stable cat /release.txt
d05-base:stable -> sha256:19d3e746988a852b9b24a0697192837f7423a7a6aa0f6b7bb83a6a89b6c1f5f1
release 1 of the base, built at 1798373627763599957

# three downstream Dockerfiles: by tag, by tag plus digest, by digest alone
$ grep FROM by_tag.Dockerfile by_digest.Dockerfile by_digest_only.Dockerfile
by_tag.Dockerfile:FROM d05-base:stable
by_digest.Dockerfile:FROM d05-base:r1@sha256:19d3e746988a852b9b24a0697192837f7423a7a6aa0f6b7bb83a6a89b6c1f5f1
by_digest_only.Dockerfile:FROM d05-base@sha256:19d3e746988a852b9b24a0697192837f7423a7a6aa0f6b7bb83a6a89b6c1f5f1

# the maintainer publishes release 2 under the same tag
$ docker build -q -t d05-base:stable drift >/dev/null; docker image inspect d05-base:stable --format 'd05-base:stable -> {{.Id}}'; docker run --rm d05-base:stable cat /release.txt
d05-base:stable -> sha256:64aa1277f63acde143d8d023ae11e9d60dc5c265af1629f1188ecc2b69a66d79
release 2 of the base, built at 1798373630267856817

# rebuild the downstream image: the tag follows the move, the tag plus digest does not
$ docker build -q -f by_tag.Dockerfile -t d05-down:tag . >/dev/null && docker run --rm d05-down:tag
release 2 of the base, built at 1798373630267856817

$ docker build -q -f by_digest.Dockerfile -t d05-down:digest . >/dev/null && docker run --rm d05-down:digest
release 1 of the base, built at 1798373627763599957

# the digest alone (no tag), and after the r1 name is removed: does the build still find release 1? print the exit code of each build
$ docker build -q --no-cache -f by_digest_only.Dockerfile -t d05-down:only . >/dev/null 2>&1; echo exit code: $?; docker run --rm d05-down:only
exit code: 0
release 1 of the base, built at 1798373627763599957

$ docker rmi d05-base:r1 >/dev/null 2>&1; docker image ls d05-base --format '{{.Repository}}:{{.Tag}}'; docker build -q --no-cache -f by_digest.Dockerfile -t d05-down:digest2 . >/dev/null 2>&1; echo exit code: $?; docker run --rm d05-down:digest2
d05-base:stable
exit code: 0
release 1 of the base, built at 1798373627763599957
```

**How to read this output:**

- First the tag `d05-base:stable` has image ID `19d3e746...` and prints `release 1 of the base`. A second local name `d05-base:r1` is kept for the old content.
- Release 2 is built under the same tag: the tag now has ID `64aa1277...` and prints `release 2`. **The tag moved; nothing else changed.**
- `by_tag.Dockerfile` (`FROM d05-base:stable`) rebuilds to **release 2**: the tag followed the move. This is the Friday-to-Monday surprise.
- `by_digest.Dockerfile` (`FROM d05-base:r1@sha256:19d3e746...`) still gives **release 1**.
- The digest alone, with no tag at all (`FROM d05-base@sha256:...`), also gives release 1 with exit code 0, built with `--no-cache` so no old build is reused. After the helper tag `r1` was **removed**, the tag-plus-digest Dockerfile built again with `--no-cache` and still printed release 1 (exit code 0): the content is found by the fingerprint, whatever names are left. One caution: this holds because the old image was still **stored** on this machine. On a clean machine the engine fetches by digest from the registry, and a registry may delete old content, so a pinned digest needs the registry to keep it.

**3. The trade-off, and the usual practice.**

| way to write `FROM` | what you get | cost |
|---|---|---|
| `python:latest` | whatever is newest, even a new major version | builds change without notice; a bad idea in production |
| `python:3.13-slim` (a **tag**) | newest 3.13 patch release, which brings security fixes | the base can change between two builds; usually acceptable, the image is re-scanned each build ([section 6](#6-image-scanning-and-reading-a-vulnerability-report)) |
| `python:3.13.1-slim` (a **precise tag**) | fewer surprises, still a name a maintainer could re-publish | you must bump it yourself |
| `python:3.13-slim@sha256:...` (**digest**) | exactly one image, forever | no automatic fixes: someone must update it, which is the job of a bot or a scheduled task |

A digest freezes the **security fixes** as well as the surprises. The practice in many teams: pin the digest, and let an update tool open a pull request when the maintainer publishes a new one, so each bump is a reviewed change with a pipeline run. I did not run such a tool here. Kubernetes accepts the same `image: name@sha256:...` form ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)), and the diagram's idea is why release pipelines record the digest of what they pushed ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).

**4. Pinning the Python packages, and fingerprints for them.** The same idea applies to `requirements.txt`. The Accounts API's file already uses exact versions (`==`, see the 12 names pinned in [doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), but a version number is again a name: someone can re-publish a **different file under the same version** (rare, and one of the attacks behind "supply chain" worries). `pip` can check a **hash** for each file, and with `--require-hashes` it refuses any file whose hash differs:

```
# pip can compute the fingerprint (sha256 hash) of a downloaded package file
$ python3 -m pip hash accounts-ctx/wheels/h11-0.16.0-py3-none-any.whl | sed 's#accounts-ctx/wheels/##'
h11-0.16.0-py3-none-any.whl:
--hash=sha256:63cf8bbe7522de3bf65932fda1d9c2772064ffb3dae62d55932da54b31cb6c86

# a requirements file with the hash next to the version
$ cat /tmp/d05-work/req-hash-good.txt
h11==0.16.0 \
    --hash=sha256:63cf8bbe7522de3bf65932fda1d9c2772064ffb3dae62d55932da54b31cb6c86

# install with --require-hashes: the right hash passes
$ python3 -m pip install --no-index --find-links accounts-ctx/wheels --require-hashes --no-deps --target /tmp/d05-work/hx -r /tmp/d05-work/req-hash-good.txt 2>&1 | tail -2
Successfully installed h11-0.16.0
WARNING: Running pip as the 'root' user can result in broken permissions and conflicting behaviour with the system package manager, possibly rendering your system unusable. It is recommended to use a virtual environment instead: https://pip.pypa.io/warnings/venv. Use the --root-user-action option if you know what you are doing and want to suppress this warning.

# a wrong hash (made up: 64 letters a) is refused, nothing is installed
$ python3 -m pip install --no-index --find-links accounts-ctx/wheels --require-hashes --no-deps --target /tmp/d05-work/hx2 -r /tmp/d05-work/req-hash-bad.txt 2>&1 | grep -E 'ERROR|Expected|Got' | cut -c1-140
ERROR: THESE PACKAGES DO NOT MATCH THE HASHES FROM THE REQUIREMENTS FILE. If you have updated the package versions, please update the hashes
        Expected sha256 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
             Got        63cf8bbe7522de3bf65932fda1d9c2772064ffb3dae62d55932da54b31cb6c86
```

**How to read this output:**

- `pip hash FILE` prints the sha256 of one downloaded package file (`h11-0.16.0-py3-none-any.whl`, one of the wheels used for the image).
- The requirements line `h11==0.16.0 \ --hash=sha256:63cf8b...` puts version and fingerprint together. With `--require-hashes` the install of the right file succeeds (`Successfully installed h11-0.16.0`; the long `WARNING` line under it is pip's usual note about running as root, unrelated to hashes).
- With a made-up hash (64 letters `a`) pip prints `THESE PACKAGES DO NOT MATCH THE HASHES` with `Expected sha256 aaaa...` and `Got 63cf8b...` and installs **nothing**. So a changed file is refused.
- `--require-hashes` is strict: every package, **including the dependencies of dependencies**, needs a hash line, which is why teams generate such files with a tool (`pip-compile --generate-hashes` from `pip-tools`) instead of typing them. That tool was **not** run here; the two-line file above was written by hand for one package only, to show the mechanism.

### Connecting back

The simple version said a tag is a movable name and a digest a fingerprint. The experiment shows the move: the same tag printed release 1, then release 2; the tag-only Dockerfile followed it, the digest Dockerfile did not, even after the helper tag was deleted. The recipe's "this brand, batch 4471" is `name@sha256:...`; the shelf you must check yourself is the update tool. For packages the same idea is `--hash`, and the wrong hash was refused with `Expected` and `Got` lines.

---

## 8. What production expects: logs to stdout, health checks, restart policies

### Simple version

A container in production is not watched by a person. The platform needs it to behave in five simple ways: **write its log to the screen** (standard output) and not to a file, **say whether it is healthy**, **be restarted** when it crashes, **let a tiny helper program run as process 1** so that nothing is left over or ignored, and **stop politely** when asked. The app does the work; these habits let the platform look after it.

### Real-life example

A night-shift shop assistant. Prices go on the shelf label where anyone can read them (logs to the screen, not in a private notebook). A light on the till says OK or not OK (health). If the assistant faints, the manager calls someone else in (restart). A shop door supervisor handles the visitors who walk out without telling anyone (init). At closing time the assistant counts the money and locks the till before leaving, instead of being carried out mid-sale (graceful stop).

### Real-world use case

Docker Compose with `restart: unless-stopped` and a log limit is the minimum for a single server ([doc 04 section 10](04%20docker%20compose_5.md#10-development-against-production-override-files) showed the production file). A Kubernetes cluster does each of the five by itself: it collects the output of every container ([doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) shows `kubectl logs`), probes the health endpoint ([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)), restarts failing containers ([doc 12 section 3](12%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)), sends SIGTERM at shutdown and waits a **grace period** before SIGKILL ([doc 12 section 3](12%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)). An app that follows these habits needs no change to run there.

### Technical deep dive: proven for real

**1. Logs go to standard output, and Docker keeps them.** Docker reads what process 1 writes to standard output (stdout) and standard error (stderr) and stores it with a **log driver**. This engine knows nine drivers and the default is `json-file`. The capture starts the hardened API, sends requests, and reads its log through Docker, and then compares a program that writes to a **file** inside the container:

```
# which log drivers does this engine know, and which one is the default
$ docker info --format 'log drivers: {{.Plugins.Log}}'
log drivers: [awslogs fluentd gcplogs gelf journald json-file local splunk syslog]

$ docker info --format 'default: {{.LoggingDriver}}'
default: json-file
```

```
# the app logs to stdout and stderr. send a few requests, then read the log through docker, no file needed
$ docker run -d --name d05-log --network d05-net -p 127.0.0.1:20500:8000 -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real -e VALID_API_KEY=api-key-not-real d05-accounts-api:1.0-hardened >/dev/null

$ docker logs --tail 6 d05-log
[137d5264-85bf-46a4-9ecc-d4df3a6a5a48] GET /docs -> 200 (24.66ms)
INFO:     172.22.0.1:47740 - "GET /docs HTTP/1.1" 200 OK
[3bb2321e-604d-4f00-b4ac-3867d9f6287e] GET /accounts/1 -> 200 (252.24ms)
INFO:     172.22.0.1:47746 - "GET /accounts/1 HTTP/1.1" 200 OK
[15a89c66-0a08-4c32-995b-17f227aea8ba] GET /accounts/99999 -> 404 (35.48ms)
INFO:     172.22.0.1:47760 - "GET /accounts/99999 HTTP/1.1" 404 Not Found

# where does docker keep them? the log driver of this container and the file on the host
$ docker inspect d05-log --format 'driver={{.HostConfig.LogConfig.Type}} options={{.HostConfig.LogConfig.Config}}'
driver=json-file options=map[]

$ ls -l $(docker inspect d05-log --format '{{.LogPath}}') | sed 's#/var/lib/docker/containers/[0-9a-f]*#.../CONTAINER_ID#'
-rw-r----- 1 root root 1319 Dec 27 12:15 .../CONTAINER_ID/86149f1c5257ff6cd1702d7fcc966d43e4924d93585e31f4771973d7d9d6319c-json.log

$ head -c 200 $(docker inspect d05-log --format '{{.LogPath}}'); echo
{"log":"INFO:     Started server process [1]\n","stream":"stderr","time":"2026-12-27T12:15:09.114030756Z"}
{"log":"INFO:     Waiting for application startup.\n","stream":"stderr","time":"2026-12-27T12

# the wrong way: a log file inside the container. docker logs shows only stdout, and the file grows in the writable layer
$ docker run --name d05-filelog -v /tmp/d05-work/filelogger.py:/f.py:ro accounts-api:1.0 python3 /f.py
to stdout: line 0
to stdout: line 1
to stdout: line 2

$ docker logs d05-filelog
to stdout: line 0
to stdout: line 1
to stdout: line 2

$ docker diff d05-filelog
A /f.py
C /tmp
A /tmp/app.log

$ docker cp d05-filelog:/tmp/app.log /tmp/d05-work/app.log && cat /tmp/d05-work/app.log
to the file: line 0
to the file: line 1
to the file: line 2
```

**How to read this output:**

- The first block: the engine has `awslogs fluentd gcplogs gelf journald json-file local splunk syslog` and the default is `json-file`. A driver decides where the lines go: a file on the host, the system journal, a logging service. The app does not change.
- `docker logs --tail 6 d05-log` shows the access lines that the app itself writes (`[id] GET /accounts/1 -> 200 (252.24ms)`, the request id from the FastAPI series logging) interleaved with uvicorn's `INFO:` lines. All of it was written to stdout or stderr. No log file was configured.
- Docker stores it on the host: `driver=json-file options=map[]` (no options, so no size limit, see below), and the file `...-json.log` has mode `-rw-r-----` owned by root. Each line is a small JSON object with the text, the **stream** (`stderr` for uvicorn's lines) and a timestamp. `docker logs` is a reader of that file.
- **The wrong way**, the `d05-filelog` container, writes three lines to stdout and three to a file. `docker logs` shows **only** the stdout lines. `docker diff` shows `A /tmp/app.log`: the file is a change in the container's writable layer, and it is found only by `docker cp` or by going inside. In a read-only container ([section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) a write to a path that is not a tmpfs or a volume fails; in Kubernetes nobody collects such a file; and when the container is removed, it disappears with it. The rule: **log to stdout and stderr; let the platform decide where it goes.**

**2. Log rotation: the default has no limit.** The next capture writes 300 lines of about 100 characters under two settings:

```
# default: no limit on the size of the log file
$ docker run -d --name d05-nolimit -v /tmp/d05-work/spam.py:/s.py:ro accounts-api:1.0 python3 /s.py >/dev/null; sleep 2; ls -l $(docker inspect d05-nolimit --format '{{.LogPath}}') | awk '{print $5, "bytes"}'; docker logs d05-nolimit | wc -l
51269 bytes
300

# with rotation: json-file driver, 10 kilobytes per file, keep 3 files
$ docker run -d --name d05-rot --log-driver json-file --log-opt max-size=10k --log-opt max-file=3 -v /tmp/d05-work/spam.py:/s.py:ro accounts-api:1.0 python3 /s.py >/dev/null; sleep 2; docker inspect d05-rot --format 'driver={{.HostConfig.LogConfig.Type}} options={{.HostConfig.LogConfig.Config}}'
driver=json-file options=map[max-file:3 max-size:10k]

$ ls -l $(dirname $(docker inspect d05-rot --format '{{.LogPath}}')) | grep json | awk '{print $5, $9}' | sed 's/^\([0-9]*\) [0-9a-f]\{12\}[0-9a-f]*/\1 ID/'
853 ID-json.log
10079 ID-json.log.1
10085 ID-json.log.2
3109 config.v2.json
1540 hostconfig.json

$ docker logs d05-rot | wc -l; docker logs d05-rot | head -1 | cut -c1-30; docker logs d05-rot | tail -1 | cut -c1-30
123
line 0177 xxxxxxxxxxxxxxxxxxxx
line 0299 xxxxxxxxxxxxxxxxxxxx
```

**How to read this output:**

- Default (no option): the log file keeps growing, 51269 bytes for 300 lines, and `docker logs` still returns all 300. With a chatty app and no limit the file eventually fills the host's disk; this is the most common way a Docker host dies slowly.
- With `--log-opt max-size=10k --log-opt max-file=3`, Docker keeps at most three files: the live one and two rotated ones (`...-json.log`, `.log.1`, `.log.2`, each near 10 000 bytes; the first is smaller because it is the newest and still filling). Older lines are **deleted**: `docker logs` now returns 123 lines, starting at `line 0177`, not at `line 0000`.
- So rotation bounds the disk use at about `max-size x max-file` and **costs the oldest lines**. In production the lines are also sent to a central system (the drivers above, or an agent) so that rotation does not lose history. The hardened Compose file uses `max-size: "10m"` and `max-file: "3"` ([section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)), and doc 04's `compose.prod.yaml` has the same idea.

**3. Restart policies: what each one does.** A **restart policy** tells the Docker daemon what to do when the container's process ends. The helper `tools/restarts.sh` runs a program that exits with a chosen code one second after it starts and reports every 3 seconds:

```
1  # run a container that exits with the given code after one second, under a restart policy, and report every 3 seconds
2  # usage: restarts.sh NAME POLICY EXIT_CODE
3  name=$1; policy=$2; code=$3
4  docker run -d --name "$name" --restart "$policy" accounts-api:1.0 sh -c "sleep 1; exit $code" >/dev/null
5  for t in 3 6 9 12; do
6    sleep 3
7    docker inspect "$name" --format "  after ${t}s: status={{.State.Status}} restarts={{.RestartCount}}"
8  done
9  docker rm -f "$name" >/dev/null
```

**What each part does:**

- Line 3 starts a container that sleeps one second and then exits with the code you give (`exit $code`), under the policy you give.
- Lines 4 to 7 wait 3 seconds, four times, and print the state and the **restart count** that Docker keeps.
- Line 8 removes the container.

```
# a program that always fails (exit code 1) one second after it starts, watched for 12 seconds under each policy
$ bash /tmp/d05-work/restarts.sh d05-rp no 1
  after 3s: status=exited restarts=0
  after 6s: status=exited restarts=0
  after 9s: status=exited restarts=0
  after 12s: status=exited restarts=0

$ bash /tmp/d05-work/restarts.sh d05-rp on-failure:3 1
  after 3s: status=running restarts=2
  after 6s: status=exited restarts=3
  after 9s: status=exited restarts=3
  after 12s: status=exited restarts=3

$ bash /tmp/d05-work/restarts.sh d05-rp always 1
  after 3s: status=running restarts=2
  after 6s: status=restarting restarts=4
  after 9s: status=restarting restarts=5
  after 12s: status=restarting restarts=6

$ bash /tmp/d05-work/restarts.sh d05-rp unless-stopped 1
  after 3s: status=running restarts=2
  after 6s: status=restarting restarts=4
  after 9s: status=restarting restarts=5
  after 12s: status=restarting restarts=6

# a program that ends normally (exit code 0)
$ bash /tmp/d05-work/restarts.sh d05-rp on-failure 0
  after 3s: status=exited restarts=0
  after 6s: status=exited restarts=0
  after 9s: status=exited restarts=0
  after 12s: status=exited restarts=0

$ bash /tmp/d05-work/restarts.sh d05-rp always 0
  after 3s: status=running restarts=2
  after 6s: status=restarting restarts=4
  after 9s: status=restarting restarts=5
  after 12s: status=restarting restarts=6
```

**How to read this output:**

| policy | program fails (exit 1) | program ends well (exit 0) |
|---|---|---|
| `no` (default) | stays `exited`, 0 restarts | stays `exited` |
| `on-failure:3` | restarted until the count reaches 3, then `exited` | not restarted |
| `always` | restarted again and again (`restarting`, 6 restarts after 12 s) | **also restarted**, forever |
| `unless-stopped` | the same as `always` | (same as `always`) |

- Between restarts Docker waits, and the wait grows (restarts: 2 after 3 s, 4 after 6 s, 5 after 9 s, 6 after 12 s): a small **back-off**, so a broken container does not spin the processor. The state `restarting` is that waiting time.
- `always` restarts even a program that **finished its job** and exited 0. That suits a server and not a one-time task (the `init` job of doc 04 must not be `always`).
- The difference between `always` and `unless-stopped`: after a **daemon restart** or a machine reboot, `always` starts a container you had stopped by hand; `unless-stopped` does not. I did not restart the daemon here (the shared engine must not be restarted), so that last point is from Docker's documentation, not from a run.

**4. What a restart policy does not do.** Two surprises, both measured:

```
# health check plus a restart policy: freeze the web server (kill -STOP) and watch. does docker restart an unhealthy container?
$ docker run -d --name d05-hc --restart always --health-interval 3s --health-timeout 2s --health-retries 2 --health-start-period 3s --network d05-net -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real d05-accounts-api:1.0-hardened >/dev/null

$ docker inspect d05-hc --format 'health={{.State.Health.Status}} status={{.State.Status}} restarts={{.RestartCount}}'
health=healthy status=running restarts=0

$ docker inspect d05-hc --format 'after freezing 14 s: health={{.State.Health.Status}} status={{.State.Status}} restarts={{.RestartCount}}'
after freezing 14 s: health=unhealthy status=running restarts=0

$ docker ps --filter name=d05-hc --format '{{.Status}}'
Up 24 seconds (unhealthy)

$ docker inspect d05-hc --format 'after unfreezing: health={{.State.Health.Status}} restarts={{.RestartCount}}'
after unfreezing: health=healthy restarts=0
```

**How to read this output (first block):**

- A container with `--restart always` and a health check (interval 3 s, 2 retries) is healthy. `kill -STOP` freezes the web server process (it is alive but answers nothing). After 14 seconds Docker says `health=unhealthy` and the `docker ps` line says `Up 24 seconds (unhealthy)`, but `restarts=0`: **Docker marks the container unhealthy and does nothing else.** After the process is unfrozen it turns `healthy` again.
- So on plain Docker, a health check is **information**, for Compose's `depends_on` ([doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)), for `docker ps`, and for tools around it. In Kubernetes there are two kinds of probe: a **liveness** probe makes the platform restart the container, a **readiness** probe takes it out of the load balancer ([doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)). That is where a health check starts to act.

Now the second surprise: in the real run of [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file), after `docker kill` the hardened container stayed down although its policy was `unless-stopped`. The helper `tools/killtest.sh` tests it:

```
 1  # start a container that would run for ten minutes, end it in the given way, and report after 5 seconds
 2  # usage: killtest.sh POLICY WAY      (WAY is: dockerkill, dockerstop or hostkill)
 3  policy=$1; way=$2
 4  docker run -d --name d05-kt --restart "$policy" accounts-api:1.0 sleep 600 >/dev/null
 5  sleep 12
 6  case $way in
 7    dockerkill) docker kill d05-kt >/dev/null ;;
 8    dockerstop) docker stop d05-kt >/dev/null ;;
 9    hostkill) kill -9 $(docker inspect -f '{{.State.Pid}}' d05-kt) ;;
10  esac
11  sleep 5
12  docker inspect d05-kt --format "policy=$policy way=$way -> status={{.State.Status}} restarts={{.RestartCount}}"
13  docker rm -f d05-kt >/dev/null
```

**What each part does:**

- Line 4 starts a ten-minute sleeper under the given policy; line 5 waits 12 seconds so it counts as a normal start.
- Lines 6 to 10 end it in one of three ways: `docker kill`, `docker stop`, or `kill -9` of the real process **from the host**, which is how a crash or the out-of-memory killer ends it.
- Lines 11 to 13 report five seconds later and remove it.

```
# why did the container stay down after docker kill? a ten minute sleeper, 12 seconds old, ended in three ways under two policies
# hostkill = kill -9 on the container process from the host, the way a crash or the out-of-memory killer ends it
policy=unless-stopped way=dockerkill -> status=exited restarts=0
policy=unless-stopped way=dockerstop -> status=exited restarts=0
policy=unless-stopped way=hostkill -> status=running restarts=1
policy=always way=dockerkill -> status=exited restarts=0
policy=always way=dockerstop -> status=exited restarts=0
policy=always way=hostkill -> status=running restarts=1
```

**How to read this output:** with both `unless-stopped` and `always`, a container ended by **`docker kill` or `docker stop` is not restarted** (`status=exited restarts=0`): Docker treats a command you typed as a decision. Only the host kill (`status=running restarts=1`), which imitates a crash, brings it back. This is why `docker kill` is **not** a faithful crash test. The first crash test of this doc used it and the container stayed down, which looked like a bug; the explanation is this result, and it is also why the real crash test is `kill -9` on the process or an out-of-memory kill ([section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count)).

**5. Process 1: zombies and signals, and `--init`.**

![init and zombies](../diagrams/doc05_init.png)

**How to read this diagram:** two columns. On the left (red) is a container whose process 1 is the application itself, which knows nothing about collecting orphans: three **zombie** entries stay in the process table, and `docker stop` sends the polite request SIGTERM that nobody reacts to, so Docker waits out the timeout and then kills (6.2 s, exit 137). On the right (green) process 1 is `docker-init` (a tiny program, `tini`), which waits for every orphan, and passes SIGTERM on, so the app stops in 0.2 s with exit 143. The note at the bottom says the Accounts API is safe either way because uvicorn handles SIGTERM itself; `--init` protects the programs that do not.

A **zombie** is a finished process whose parent has not yet read its exit status: it uses no memory, but it keeps an entry in the process table, and a table can fill up ([section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count), `--pids-limit`). The kernel gives orphans (processes whose parent ended) to **process 1**, which therefore has the job of collecting them, and of receiving signals, because the kernel gives process 1 **no default reaction** to a signal it has not set up a handler for. Two helper programs show both jobs:

```
 1  # make grandchildren that are left without a parent, the way shell scripts and some tools do
 2  import os
 3  import time
 4
 5  print("my pid is", os.getpid(), flush=True)
 6  for number in range(3):
 7      child = os.fork()
 8      if child == 0:
 9          grandchild = os.fork()
10          if grandchild == 0:
11              time.sleep(1)      # the grandchild lives one second, then ends
12              os._exit(0)
13          os._exit(0)            # the child ends at once, so the grandchild is an orphan
14      os.waitpid(child, 0)       # this program waits for its own children only
15  time.sleep(30)
```

**What each part does:**

- Lines 6 to 14 make three children; each child makes a grandchild that lives one second, and the child exits at once, so the grandchild loses its parent.
- Line 14 waits for its own child only. Line 15 keeps the program alive for 30 seconds so the table can be looked at.

```
# zombies: a grandchild ends after its parent did. who collects it? first without --init (python is process 1 and never waits for strangers)
$ docker run -d --name d05-z1 -v /tmp/d05-work/orphans.py:/o.py:ro -v /tmp/d05-work/psz.py:/psz.py:ro accounts-api:1.0 python3 /o.py >/dev/null; sleep 3; docker exec d05-z1 python3 /psz.py
pid   1 parent 0   state S  python3
pid   8 parent 1   state Z  python3
pid  10 parent 1   state Z  python3
pid  12 parent 1   state Z  python3
pid  13 parent 0   state R  python3

# the same program with --init: docker puts a tiny init program (tini) in front, as process 1
$ docker run -d --name d05-z2 --init -v /tmp/d05-work/orphans.py:/o.py:ro -v /tmp/d05-work/psz.py:/psz.py:ro accounts-api:1.0 python3 /o.py >/dev/null; sleep 3; docker exec d05-z2 python3 /psz.py
pid   1 parent 0   state S  docker-init
pid   6 parent 1   state S  python3
pid  13 parent 0   state R  python3

# signals: process 1 gets no default reaction to SIGTERM. a plain python program as process 1 ignores docker stop
$ docker run -d --name d05-sg1 -v /tmp/d05-work/sleeper.py:/s.py:ro accounts-api:1.0 python3 /s.py >/dev/null; sleep 1; S=$(date +%s.%N); docker stop -t 6 d05-sg1 >/dev/null; E=$(date +%s.%N); echo "docker stop took $(python3 -c "print(round($E-$S,1))") seconds, exit code $(docker inspect d05-sg1 --format '{{.State.ExitCode}}')"
docker stop took 6.2 seconds, exit code 137

# the same program with --init: tini passes SIGTERM on, and python reacts to it the normal way
$ docker run -d --name d05-sg2 --init -v /tmp/d05-work/sleeper.py:/s.py:ro accounts-api:1.0 python3 /s.py >/dev/null; sleep 1; S=$(date +%s.%N); docker stop -t 6 d05-sg2 >/dev/null; E=$(date +%s.%N); echo "docker stop took $(python3 -c "print(round($E-$S,1))") seconds, exit code $(docker inspect d05-sg2 --format '{{.State.ExitCode}}')"
docker stop took 0.2 seconds, exit code 143
```

**How to read this output:**

- Without `--init`, `psz.py` (a small program that lists every process with its parent and state) shows three entries in state **`Z`**, zombie, with parent 1: the Python program is process 1 and does not wait for strangers. The line `pid 13 parent 0` is `psz.py` itself, started by `docker exec`.
- With `--init`, process 1 is `docker-init`, and **no** `Z` line is left: the init collected the three orphans. The Python program is process 6.
- Signals: the sleeper has no signal handler. As process 1 it ignores SIGTERM, so `docker stop -t 6` waits the full timeout (**6.2 s**) and then SIGKILLs it (exit **137**). With `--init` the init passes SIGTERM on to the child, which then exits with the normal reaction (**0.2 s**, exit **143**, which is 128 plus 15, the number of SIGTERM).

```
# the hardened app, graceful stop: uvicorn handles SIGTERM itself, even as process 1 behind the entrypoint (the entrypoint replaced itself with exec)
$ docker run -d --name d05-gs --network d05-net -e DATABASE_URL=postgresql+asyncpg://accounts:testpw-not-real@d05-db:5432/accounts -e SECRET_KEY=secret-key-not-real d05-accounts-api:1.0-hardened >/dev/null

$ docker top d05-gs -o pid,ppid,user,args
PID                 PPID                USER                COMMAND
13595               13571               10001               python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000

$ S=$(date +%s.%N); docker stop d05-gs >/dev/null; E=$(date +%s.%N); echo "docker stop took $(python3 -c "print(round($E-$S,1))") seconds, exit code $(docker inspect d05-gs --format '{{.State.ExitCode}}')"
docker stop took 0.5 seconds, exit code 0

$ docker logs --tail 5 d05-gs
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
INFO:     Shutting down
INFO:     Waiting for application shutdown.
INFO:     Application shutdown complete.
INFO:     Finished server process [1]
```

**How to read this output:**

- The hardened app's `docker top` shows uvicorn as the only process of the container (PID and PPID are the host's numbers), running as user 10001. (In the compose setup of [section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) the same app has `/sbin/docker-init` in front of it.)
- `docker stop` took **0.5 s** with exit code **0**, and the log ends with `Shutting down`, `Waiting for application shutdown`, `Application shutdown complete`. uvicorn handled SIGTERM itself, finished the requests in progress, and exited normally. The entrypoint does not break this because it **replaces itself** (`os.execvp`) with uvicorn, so the signal reaches uvicorn, not a shell in between ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)). This is the reason for the exec form of `CMD` and for `exec` in entrypoint scripts.
- A **graceful stop** is therefore two cooperating things: the platform sends SIGTERM and waits (`docker stop -t`, `stop_grace_period`, Kubernetes' `terminationGracePeriodSeconds` in [doc 12 section 3](12%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)), and the app finishes its work and exits. An app that ignores the signal is killed when the wait ends, and the requests it was serving are lost.

**6. One process per container.** The habit behind all the above: a container runs **one main process** (here uvicorn), not a web server plus a database plus a cron daemon. Logs, health, restarts and signals each belong to process 1, and a container with three programs has no single answer. The Accounts API stack already follows it: the database, the app and the one-time table job are three containers ([doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line)); doc 07 takes the same rule to the design of whole services ([doc 07 section 2](07%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right)).

### Connecting back

The simple version listed five habits. Each one has its evidence: the log lines read through `docker logs` against the file that `docker logs` cannot see; the log file that grew without a limit and the rotation that bounded it (and dropped the oldest lines); restart policies with different endings (including `always` restarting a program that finished well); an unhealthy container that Docker left running; zombies and a stop that took 6.2 s against 0.2 s with `--init`; and uvicorn's clean 0.5 s stop with its shutdown messages. The night-shift assistant is the app, and the till light is the health check that, on plain Docker, only the manager reading it can act on.
