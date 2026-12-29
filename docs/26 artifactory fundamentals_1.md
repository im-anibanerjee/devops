# 26 — Artifact repositories and JFrog Artifactory, part 1 of 4: what an artifact repository is, why a file share is not enough, and local, remote and virtual repositories

This is doc 26 of the devops series. [Doc 01](01%20docker%20fundamentals_1.md) introduced the registry as the place images are pushed to and pulled from ([doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)), [doc 02](02%20dockerfiles%20and%20images_1.md) built the Accounts API image that would be stored there ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), and the Jenkins docs ([doc 21 section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) ended with a pipeline stage that pushes that image to **Artifactory**, the product from JFrog that Ani's resume lists. This doc explains what an artifact repository is and what Artifactory adds. [Doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) then uses it for real work: Docker push and pull, pip, the JFrog command line and the Jenkinsfile.

**What is real and what is stand-in.** There is **no Artifactory server here**: it is not installed, the JFrog hosts cannot be reached, and I did not try to get around that. So this doc has three kinds of evidence, each labelled where it appears. (1) **Real runs of the ideas Artifactory is built on:** checksums with `sha1sum` and `sha256sum`, a wheel rebuilt twice to show why checksums drift, a small content-addressed file store, pip against real index servers (`pypiserver`, `devpi`), a dependency-confusion attack reproduced for real, and the Maven repository layout. (2) **Stand-ins**, which are real programs that do one job of Artifactory: a plain `pypiserver` for a PyPI repository, `devpi` for a virtual PyPI repository with a remote cache, a 70-line HTTP server for a generic repository. Each says what it is missing. (3) **Labelled documentation samples** for everything that only exists inside Artifactory (the web screens, the REST API, build info, promotion, permission targets, Xray). Those are written as `sample from <source>, not run here` with the link, and explained line by line.

This is part 1 of 4. It covers what doc 26 adds ([section 1](#1-what-doc-26-adds-and-where-it-lives-the-folder-after-doc-26)), why a file share is not enough ([section 2](#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)) and the three kinds of repository ([section 3](#3-local-remote-and-virtual-repositories)). Part 2 covers package types and the metadata Artifactory keeps around a file (build info, properties, promotion). Part 3 covers users, permissions, Xray and high availability. Part 4 compares Artifactory with Docker Hub, Nexus and the cloud registries, and lists the interview questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 26 add, and what does the folder look like now? → [section 1](#1-what-doc-26-adds-and-where-it-lives-the-folder-after-doc-26)
- What is an artifact, and why not keep build results on a shared folder? → [section 2](#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)
- What is a checksum, and why does Artifactory store files by checksum? → [section 2](#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)
- What do local, remote and virtual repositories mean, and which one do I push to? → [section 3](#3-local-remote-and-virtual-repositories)
- What happens when two repositories hold the same package name (dependency confusion)? → [section 3](#3-local-remote-and-virtual-repositories)
- What is the difference between Docker, PyPI, Maven and generic repositories? → [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic)
- What are build info, properties and promotion? → [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention)
- How are users, groups, permissions and access tokens set up? → [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)
- Where does Xray fit? → [section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)
- What changes when Artifactory runs on several nodes, and where do the files live? → [section 8](26%20artifactory%20fundamentals_3.md#8-high-availability-replication-and-where-the-files-really-live)
- How does Artifactory compare with Docker Hub, Nexus and the cloud registries? → [section 9](26%20artifactory%20fundamentals_4.md#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries)
- Which parts ran for real, which were stand-ins, which were samples? → [section 10](26%20artifactory%20fundamentals_4.md#10-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and practice questions? → [section 11](26%20artifactory%20fundamentals_4.md#11-interview-questions-and-practice-questions)

---

## 1. What doc 26 adds, and where it lives: the folder after doc 26

### Simple version

Doc 26 adds **four doc files**, **nine diagrams**, **one practice file** with eight solved questions, and a tree of small programs and sample packages (the folder `artifactory/`) that prove the ideas. **Every one of those files is printed in full inside the doc**, so Ani does not need the folder: the tree below is the map, and the files can be recreated from the doc text alone. Doc 27 adds more files to the same tree.

### Real-life example

A shared drawer in an office. Doc 24 put one finished product (the image) into the drawer at the end of the line. This doc opens the drawer and looks at how a proper one is built: labels, a lock, a log of who put what in, and a rule that nobody may swap a boxed item for a different one with the same label.

### Real-world use case

Every company that ships software has a place where build results live between "the build finished" and "it runs in production". Putting the files that teach the idea next to the notes means that when Ani opens the folder in an interview he can point at a file and say what it proves.

### Technical deep dive

**1. The folder after doc 26.** NEW marks what this doc adds, "(doc 27)" marks files that doc 27 puts in the same folder. Other docs of the series add their own folders; they are shown as one line.

```
devops/
  docs/
    devops roadmap.md                            (unchanged)
    01 .. 16                                     (written by their own docs)
    26 artifactory fundamentals_1..4.md          NEW  this doc, four parts
    27 artifactory with docker pip and jenkins_1..4.md   (doc 27)
  diagrams/
    doc26_file_share_vs_repository.png           NEW
    doc26_checksum_storage.png                   NEW
    doc26_three_repository_types.png             NEW
    doc26_virtual_resolution.png                 NEW
    doc26_package_layouts.png                    NEW
    doc26_promotion.png                          NEW
    doc26_permissions.png                        NEW
    doc26_xray.png                               NEW
    doc26_ha_replication.png                     NEW
  practice/
    26 artifactory fundamentals.sh               NEW  eight solved questions
    27 artifactory with docker pip and jenkins.sh   (doc 27)
  artifactory/
    accounts-utils/                              NEW  a tiny made-up Python package, the thing that gets published
      pyproject.toml                             NEW
      src/accounts_utils/__init__.py             NEW
    maven-lib/                                   NEW  a tiny made-up Java library, for the Maven layout
      pom.xml                                    NEW
      src/main/java/com/example/accounts/Money.java   NEW
    filestore_demo.py                            NEW  checksum-based storage in 36 lines
    generic_repo.py                              NEW  a generic repository stand-in (HTTP PUT and GET)
    maven_layout.py                              NEW  writes a Maven repository layout
    mini_registry.py, pip.conf, netrc, pypirc, make_build_info.py, build-info.json,
    Jenkinsfile.artifactory, Jenkinsfile.standin (doc 27)
```

**2. What is in `artifactory/` and why.** On the cloud workspace these files are only **build sources**: the series delivers docs, diagrams and practice files, not example folders, so each file is shown in full where it is used (`pyproject.toml` and `__init__.py` in [section 2](#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), `generic_repo.py` and the Maven files in [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic)). `accounts-utils/` is an invented Python package (one function, `format_money`) that stands for "a library the company wrote and does not want on the public PyPI". Every PyPI experiment in this doc and in [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) publishes it. `maven-lib/` is the Java equivalent, used only to show the Maven layout. The three `.py` files are stand-ins: small enough to read in one sitting, and each one is explained in the section that uses it.

**3. The Accounts API stays where it was.** The image `accounts-api:1.0` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)) is not copied here. Its Artifactory name, `artifactory.example.com/docker-virtual/accounts-api:1.0`, is the shared name from the series contract, and doc 27 ([doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)) tags and pushes to it.

### Connecting back

Simple version: a new folder with the things that prove the ideas. Real-life example: the drawer of the office is opened and its parts are named. Real-world use case: a repository of notes where every concept has a file next to it. The folder tree is the map of which file belongs to which section: `filestore_demo.py` to [section 2](#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail), `generic_repo.py` and `maven_layout.py` to [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic).

---

## 2. Why not a file share: versions, immutability, checksums and the audit trail

### Simple version

An **artifact** is anything a build produces and something else needs later: a Docker image, a Python wheel, a Java jar, a zip. An **artifact repository** is a server that stores artifacts, remembers which build made them, and lets only the right people put things in or take things out. A shared folder can hold files, but it cannot promise that the file named `app-1.0.zip` today is the same file as yesterday.

### Real-life example

A library against a shelf in a corridor. The shelf holds the books, and anyone can swap a book for a different one with the same cover. The library has a catalogue (what exists), a stamp card (who borrowed what), locked cabinets (who may add books), and a rule that a book with a given number is never replaced by a different one. The artifact repository is the library.

### Real-world use case

Jenkins ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) builds `accounts-api` build number 44 and pushes the image. Three weeks later a bug appears in production and the team must know **exactly** which bytes are running, which commit they came from, which tests passed, and must be able to get the same bytes again. With a file share that is a guess. With a repository it is a lookup.

### Technical deep dive

**1. What a file share cannot promise.** The diagram puts the two side by side. A share has paths and bytes, nothing else.

![A file share against an artifact repository](../diagrams/doc26_file_share_vs_repository.png)

**How to read this diagram:** the left half is a plain file share (grey). Three problems are marked in red: anyone with write access can overwrite `app-1.0.zip` with different bytes and nothing records it; there is no list of which build, commit or test produced the file; and no tool can say who downloaded it. The right half is an artifact repository (green). The same path is kept, but next to it the repository keeps a checksum (a fingerprint of the bytes), the properties that describe it, the build it came from, and an access log. The arrow from left to right is "what you get by moving to a repository".

**2. A checksum is a fingerprint of the bytes.** A **hash function** reads every byte of a file and produces a fixed-length number. Change one byte and the number changes completely; the same bytes always give the same number. SHA-1 gives 40 hexadecimal characters, SHA-256 gives 64, MD5 gives 32 (MD5 and SHA-1 are old and can be forged on purpose, so security checks use SHA-256; Artifactory records all three). Here is the wheel of the made-up package `accounts-utils` (```
 1  [build-system]
 2  requires = ["setuptools>=68"]
 3  build-backend = "setuptools.build_meta"
 4
 5  [project]
 6  name = "accounts-utils"
 7  version = "1.0.0"
 8  description = "small internal helpers of the Accounts API (made-up example package)"
 9  requires-python = ">=3.9"
10
11  [tool.setuptools.packages.find]
12  where = ["src"]
```), built for real:

```
 1  [build-system]
 2  requires = ["setuptools>=68"]
 3  build-backend = "setuptools.build_meta"
 4
 5  [project]
 6  name = "accounts-utils"
 7  version = "1.0.0"
 8  description = "small internal helpers of the Accounts API (made-up example package)"
 9  requires-python = ">=3.9"
10
11  [tool.setuptools.packages.find]
12  where = ["src"]
```

**What each line does:** `[build-system]` tells the build tool to use `setuptools`. `name` and `version` are the two words that identify the package on every index. `requires-python` limits where it installs. `where = ["src"]` says the code lives under `src/`. The package code is the second file, `src/accounts_utils/__init__.py`:

```
1  """accounts_utils: tiny internal helpers (stand-in for a company package)."""
2
3  SOURCE = "internal"
4
5
6  def format_money(cents: int) -> str:
7      return f"{cents // 100}.{cents % 100:02d}"
```

**What each line does:** line 1 is the docstring that describes the module. Line 3 defines `SOURCE`, a word that says where this copy came from; the dependency-confusion run in [section 3](#3-local-remote-and-virtual-repositories) prints it to tell the internal copy from the outsider's. `format_money` (lines 6 and 7) turns cents into a text with two decimals: `12345` becomes `123.45`. The `//` is whole-number division and `%` is the remainder; `:02d` pads the remainder to two digits.

```
$ cd /tmp/d17-work/dist && ls -l
total 8
-rw-r--r-- 1 root root 1418 Dec 27 12:06 accounts_utils-1.0.0-py3-none-any.whl
-rw-r--r-- 1 root root 1066 Dec 27 12:06 accounts_utils-1.0.0.tar.gz
$ cd /tmp/d17-work/dist && md5sum accounts_utils-1.0.0-py3-none-any.whl && sha1sum accounts_utils-1.0.0-py3-none-any.whl && sha256sum accounts_utils-1.0.0-py3-none-any.whl
24217db1eaf012fecab589c566983784  accounts_utils-1.0.0-py3-none-any.whl
994bf4d6d538744f73659ff7f0b470a14d709b8e  accounts_utils-1.0.0-py3-none-any.whl
ef6e8c4a700886e422f76bb142a69a85474d6ee9bf5600709f6bfc6c18989bea  accounts_utils-1.0.0-py3-none-any.whl
```

**How to read this output:** `ls -l` shows the two files `python -m build` made: a **wheel** (`.whl`, a ready-to-install zip) of 1418 bytes and a **source distribution** (`.tar.gz`) of 1066 bytes. The three `*sum` commands print one fingerprint each of the same wheel: 32 characters for MD5, 40 for SHA-1 (`994bf4d6...`), 64 for SHA-256 (`ef6e8c4a...`). I will use the first characters of these as names for this file in the rest of the doc.

**3. Rebuilding the same source does not give the same file.** This is the first real surprise, and it is why "build again" is not an acceptable way to get an artifact back.

```
$ cd /tmp/d17-work/pkg1 && sha256sum dist/*.whl | cut -c1-64
3cc27e153cae47079328f98a36a5e488a01e454ceea2edf1fcdc63fd631f7794
$ cd /tmp/d17-work/pkg1 && sleep 2 && rm -rf build dist src/accounts_utils.egg-info && /tmp/d17-venv/bin/python -m build --no-isolation --wheel -q >/dev/null 2>&1; sha256sum dist/*.whl | cut -c1-64
480ddad51b528be985ea7b2a9d6a51103dd41dccfe2c27b5f8b732b4b0cbd2de
$ cd /tmp/d17-work/pkg1 && export SOURCE_DATE_EPOCH=1700000000 && for i in 1 2; do sleep 2; rm -rf build dist src/accounts_utils.egg-info; /tmp/d17-venv/bin/python -m build --no-isolation --wheel -q >/dev/null 2>&1; sha256sum dist/*.whl | cut -c1-64; done
ef6e8c4a700886e422f76bb142a69a85474d6ee9bf5600709f6bfc6c18989bea
ef6e8c4a700886e422f76bb142a69a85474d6ee9bf5600709f6bfc6c18989bea
```

**How to read this output:** the first line is the SHA-256 of a wheel built from a source tree. The second command waits 2 seconds, deletes everything and builds again **from the same source**: the SHA-256 is different (`3cc27e15...` against `480ddad5...`). The only change was the clock: a wheel is a zip file and a zip stores the time of each file inside it. The third command sets `SOURCE_DATE_EPOCH=1700000000` (an environment variable that reproducible-build tools honour: it tells them to use that fixed time) and builds twice: both give `ef6e8c4a...`, the same fingerprint as the first wheel above. So a build can be made reproducible, but it is a deliberate effort. The practical conclusion for a pipeline: **build once, store the result, and promote that stored file**, never "build again for production". That sentence is the reason the repository exists, and [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) shows how promotion keeps it true.

**4. Checksum-based storage.** Artifactory's storage design (the JFrog page is linked below) is: a file's bytes are stored once, under the SHA-1 of the bytes; a database keeps a table from the repository path to that SHA-1. Two consequences follow. If the same bytes are deployed to ten repositories, they take the disk space of one. And a path **cannot silently point to different bytes**, because the pointer is the checksum. The idea is in 36 lines in ```
 1  """stand-in for checksum-based storage: one blob store plus one table of paths."""
 2  import hashlib, os, sqlite3, sys
 3
 4  STORE = sys.argv[1]            # the "filestore" folder
 5  db = sqlite3.connect(os.path.join(STORE, "paths.db"))
 6  db.execute("create table if not exists paths (repo_path text primary key, sha1 text)")
 7
 8
 9  def deploy(repo_path, data):
10      sha1 = hashlib.sha1(data).hexdigest()
11      blob = os.path.join(STORE, sha1[:2], sha1)       # first two characters = folder
12      if os.path.exists(blob):
13          note = "blob already stored, only a new row"
14      else:
15          os.makedirs(os.path.dirname(blob), exist_ok=True)
16          open(blob, "wb").write(data)
17          note = "new blob written"
18      db.execute("insert or replace into paths values (?, ?)", (repo_path, sha1))
19      db.commit()
20      print(f"deploy {repo_path:<45} sha1={sha1[:12]}...  {note}")
21
22
23  wheel = open(sys.argv[2], "rb").read()
24  deploy("pypi-local/accounts-utils/1.0.0/accounts_utils-1.0.0-py3-none-any.whl", wheel)
25  deploy("generic-local/backup/accounts_utils-copy.whl", wheel)       # same bytes, other path
26  deploy("generic-local/notes/readme.txt", b"hello from the filestore demo\n")
27
28  print("\nrows in the path table:")
29  for row in db.execute("select repo_path, substr(sha1,1,12) from paths order by 1"):
30      print("  ", row[0], "->", row[1] + "...")
31  print("\nblobs on disk (folder = first two characters of the sha1):")
32  for d in sorted(os.listdir(STORE)):
33      p = os.path.join(STORE, d)
34      if os.path.isdir(p):
35          for f in sorted(os.listdir(p)):
36              print("  ", f"{d}/{f[:12]}...", os.path.getsize(os.path.join(p, f)), "bytes")
```:

```
 1  """stand-in for checksum-based storage: one blob store plus one table of paths."""
 2  import hashlib, os, sqlite3, sys
 3
 4  STORE = sys.argv[1]            # the "filestore" folder
 5  db = sqlite3.connect(os.path.join(STORE, "paths.db"))
 6  db.execute("create table if not exists paths (repo_path text primary key, sha1 text)")
 7
 8
 9  def deploy(repo_path, data):
10      sha1 = hashlib.sha1(data).hexdigest()
11      blob = os.path.join(STORE, sha1[:2], sha1)       # first two characters = folder
12      if os.path.exists(blob):
13          note = "blob already stored, only a new row"
14      else:
15          os.makedirs(os.path.dirname(blob), exist_ok=True)
16          open(blob, "wb").write(data)
17          note = "new blob written"
18      db.execute("insert or replace into paths values (?, ?)", (repo_path, sha1))
19      db.commit()
20      print(f"deploy {repo_path:<45} sha1={sha1[:12]}...  {note}")
21
22
23  wheel = open(sys.argv[2], "rb").read()
24  deploy("pypi-local/accounts-utils/1.0.0/accounts_utils-1.0.0-py3-none-any.whl", wheel)
25  deploy("generic-local/backup/accounts_utils-copy.whl", wheel)       # same bytes, other path
26  deploy("generic-local/notes/readme.txt", b"hello from the filestore demo\n")
27
28  print("\nrows in the path table:")
29  for row in db.execute("select repo_path, substr(sha1,1,12) from paths order by 1"):
30      print("  ", row[0], "->", row[1] + "...")
31  print("\nblobs on disk (folder = first two characters of the sha1):")
32  for d in sorted(os.listdir(STORE)):
33      p = os.path.join(STORE, d)
34      if os.path.isdir(p):
35          for f in sorted(os.listdir(p)):
36              print("  ", f"{d}/{f[:12]}...", os.path.getsize(os.path.join(p, f)), "bytes")
```

**What each line does:** line 5 opens a small SQLite database and line 6 creates its one table, `paths`, mapping a repository path to a sha1. `deploy()` (line 9) computes the SHA-1 of the bytes (line 10); builds the blob path from the **first two characters** as folder and the full SHA-1 as file name (line 11); writes the bytes only if that file does not exist yet (lines 12 to 17); then writes the row `repo_path -> sha1` (line 18) and prints one line (line 20). The three calls on lines 24 to 26 deploy the same wheel twice under different paths and one small text file. The loops from line 28 on list the rows and the files on disk.

```
$ cd /tmp/d17-work && python3 /home/claude/work/series/docs/17/files/filestore_demo.py /tmp/d17-work/fs /tmp/d17-work/dist/accounts_utils-1.0.0-py3-none-any.whl
deploy pypi-local/accounts-utils/1.0.0/accounts_utils-1.0.0-py3-none-any.whl sha1=994bf4d6d538...  new blob written
deploy generic-local/backup/accounts_utils-copy.whl  sha1=994bf4d6d538...  blob already stored, only a new row
deploy generic-local/notes/readme.txt                sha1=d9fb817cbb6b...  new blob written

rows in the path table:
   generic-local/backup/accounts_utils-copy.whl -> 994bf4d6d538...
   generic-local/notes/readme.txt -> d9fb817cbb6b...
   pypi-local/accounts-utils/1.0.0/accounts_utils-1.0.0-py3-none-any.whl -> 994bf4d6d538...

blobs on disk (folder = first two characters of the sha1):
   99/994bf4d6d538... 1418 bytes
   d9/d9fb817cbb6b... 30 bytes
```

**How to read this output:** the first deploy writes a new blob (`994bf4d6d538...`). The second deploy is the **same bytes under another path** (`generic-local/backup/...`): the line says `blob already stored, only a new row`. The third is a different file and gets its own blob. The table has three rows, but the disk has only two blobs, in folders `99` and `d9` (the first two characters of each SHA-1). This is a stand-in for the design the JFrog documentation describes, not Artifactory's code; for example the real one also stores SHA-256 and uses a configurable filestore, and removes blobs nobody points at by a periodic garbage collection.

![Checksum-based storage: many paths, one blob](../diagrams/doc26_checksum_storage.png)

**How to read this diagram:** at the top are three repository paths (blue): the wheel in `pypi-local`, a copy in `generic-local/backup`, and the readme. Each has an arrow into the **database** (purple), which holds the path-to-checksum table. From the database the arrows go to the **filestore** (green) where each distinct checksum is one file in a folder named after its first two characters. Two arrows end on the same blob: that is the deduplication. The note says what happens on a "deploy" of a file whose checksum is already stored (see [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) for the checksum deploy that sends no bytes at all).

**5. Immutability is a permission, not a law of nature.** The JFrog documentation on preventing overwrites (https://jfrog.com/help/r/artifactory-preventing-artifact-overwrites-in-artifactory) describes it in this way: a user who has deploy permission but not the **Delete/Overwrite** permission on a repository can create a new file but cannot replace an existing one. That is the whole mechanism: it lives in the permission target ([section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)). The stand-ins below show the same behaviour, each with the knob that controls it:

| stand-in | what it refuses | the knob | proof |
|---|---|---|---|
| `pypiserver` (a PyPI index) | re-upload of a file that exists, HTTP 400 | `--overwrite` allows it | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) point 3 |
| `devpi` non-volatile index | upload of **different** bytes under an existing file name, HTTP 409; identical bytes are accepted | `volatile=True` allows it | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) point 3 |
| `generic_repo.py` | overwrite by a user without the overwrite right, HTTP 403 | the user list in the script | [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) point 5 |
| Artifactory (documented, not run here) | overwrite without the Delete/Overwrite permission | the permission target | [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens) |

**6. The audit trail.** Beyond bytes, a repository keeps **who and when** (the deploying user, the time), **what for** (properties, build info) and **who took it** (download statistics). None of these can be shown from a stand-in, so they are covered by the samples in [section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) and [section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens). What the stand-ins do show is that the part Artifactory is built around, "the same name always means the same bytes", is a behaviour, with a switch that decides whether it is enforced.

**7. Where this fits in the pipeline.** Source code goes into Git ([doc 21 section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is)); builds go into the artifact repository; deployments read from the artifact repository ([doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) shows the Kubernetes side). The repository is the **hand-over point** between "built" and "deployed": the Jenkins pipeline of [doc 24 section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) pushes to it, and the pods of [doc 18 section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) pull from it.

### Connecting back

Simple version: an artifact repository stores build results with a label and a lock. Real-life example: the library with a catalogue and a rule against swapping books. Technical part: the label is the checksum (the SHA-1 or SHA-256 that `sha1sum` printed), the catalogue is the database table, and the lock is the missing Delete/Overwrite permission; the rebuild run shows why a lock is needed (a rebuild is a different file). For how the pipeline uses this, see [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes).

---

## 3. Local, remote and virtual repositories

### Simple version

Artifactory has three kinds of repository. A **local** repository is a shelf you own: you push to it. A **remote** repository is a copy shelf for somebody else's library: it fetches from the outside on first request and keeps a cache. A **virtual** repository is a front desk with one address that looks through several shelves for you. Clients talk to the virtual one.

### Real-life example

A school. Each class has its own cupboard (local) for what the class made. The school also has a stock of textbooks borrowed from the city library (remote): the first time a student asks for a title, the librarian fetches it and keeps a copy. The reception desk (virtual) is where everyone asks; reception looks in the class cupboards first and in the textbook stock second. Students never need to know which cupboard a book came from.

### Real-world use case

The Accounts API team has the repositories of the series contract: `docker-local`, `pypi-local`, `pypi-remote`, `pypi-virtual`, `docker-virtual`, `generic-local`. A developer's `pip.conf` points at **one** address, `pypi-virtual`; it serves the company's own `accounts-utils` (from `pypi-local`) and every public package (from `pypi-remote`, a cache of pypi.org). The day pypi.org is down, the cached packages still install ([doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)).

### Technical deep dive

**1. The three types in one picture.**

![Local, remote and virtual repositories](../diagrams/doc26_three_repository_types.png)

**How to read this diagram:** three columns. The **local** repository (amber) takes uploads from Jenkins and developers and holds the files itself. The **remote** repository (blue) has an arrow to the public internet (the source such as pypi.org) and a cache of what was already asked for. The **virtual** repository (purple) has arrows to one local and one remote repository; the client at the bottom talks only to the virtual one. The labels on the arrows are what goes through them: `deploy` into local, `first request fetches, later requests served from the cache` into remote, `search in this order` from virtual.

**2. Local: where your builds go.** A local repository is storage you control, with a package type (Docker, PyPI, Maven, generic and about thirty more). Creating one is one REST call. The next block is **sample from the JFrog REST API documentation (Repository Configuration JSON, https://jfrog.com/help/r/jfrog-rest-apis/repository-configuration-json), not run here**; the key names are the ones the documentation shows for a local Docker repository, with my repository key:

```
PUT /artifactory/api/repositories/docker-local
Content-Type: application/vnd.org.jfrog.artifactory.repositories.LocalRepositoryConfiguration+json

{
  "key": "docker-local",
  "rclass": "local",
  "packageType": "docker",
  "description": "images built by Jenkins, before release",
  "includesPattern": "**/*",
  "excludesPattern": ""
}
```

**What each line does:** the request line creates (or replaces) the repository whose key (its name) is `docker-local`. The `Content-Type` is a vendor media type that tells the server which shape the body has (local, remote or virtual). `key` repeats the name. `rclass` is the **class**: `local`, `remote`, `virtual`. `packageType` decides the layout and which client protocol the repository speaks. `includesPattern` and `excludesPattern` are path filters (`**/*` allows everything). The same repository is created in the web UI by "Administration, Repositories, Create a Repository, Local" and choosing the package type; both routes make the same object. **Name tip from the JFrog documentation (https://jfrog.com/help/r/jfrog-artifactory-documentation/create-a-docker-repository):** use dashes, not underscores (`docker-dev-local`, not `docker_dev_local`); the series uses the same style.

**3. Remote: a caching proxy.** A remote repository has a `url` (the upstream, for PyPI `https://pypi.org`) and keeps what has been downloaded through it. From the JFrog remote repositories page (https://docs.jfrog.com/artifactory/docs/remote-repositories): the first request fetches the file and stores it; later requests are served from the cache; **metadata** (index pages that list versions) is re-checked after the *metadata retrieval cache period* (default 2 hours for most types, 6 hours for Docker in the documentation I read); and an **offline** setting makes a remote serve only what it already holds. Why it matters: the build does not depend on the internet for packages it has used before, and every download is recorded. The Docker Hub limits ([section 9](26%20artifactory%20fundamentals_4.md#9-artifactory-against-docker-hub-nexus-and-the-cloud-registries)) are one reason Docker remote repositories are common.

The **real working model** of a remote repository, for pip, is `devpi`, which I ran (a stand-in, not Artifactory: same idea, different product). Its built-in index `root/pypi` mirrors pypi.org. Because pypi.org is not reachable here, the mirror fetched through the sandbox's package proxy, which is itself a form of remote cache:

```
$ /tmp/d17-work/vB/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21702/ani/dev/+simple/ accounts-utils six 2>&1 | grep -E 'Looking|Downloading|Collecting|Successfully'
Looking in indexes: http://127.0.0.1:21702/ani/dev/+simple/
Collecting accounts-utils
  Downloading accounts_utils-1.0.0-py3-none-any.whl (1.4 kB)
Collecting six
  Downloading six-1.17.0-py2.py3-none-any.whl (11 kB)
Successfully installed accounts-utils-1.0.0 six-1.17.0
$ /tmp/d17-work/vB/bin/python -c 'import accounts_utils, six; print(accounts_utils.SOURCE, six.__version__)'
internal 1.17.0
$ find /tmp/d17-work/devpi-data -type f \( -name '*.whl' -o -name '*.tar.gz' \) | sed 's#/tmp/d17-work/devpi-data/##' | sort
+files/ani/dev/+f/11b/b78243245562c/accounts_utils-1.0.0.tar.gz
+files/ani/dev/+f/ef6/e8c4a700886e4/accounts_utils-1.0.0-py3-none-any.whl
+files/root/pypi/+f/472/1f391ed90541f/six-1.17.0-py2.py3-none-any.whl
```

**How to read this output:** the pip client is pointed at **one** address, the `devpi` index `ani/dev`. `Collecting accounts-utils` is answered by the private upload (`1.0.0`, 1.4 kB, the `internal` package). `Collecting six` is not in the private index; the index's **base** `root/pypi` (the mirror) supplies `six-1.17.0`. The last Python line prints `internal 1.17.0`: the first word is the `SOURCE` value of our package. The `find` at the end lists the storage on the server: the private files under `+files/ani/dev/` and the cached mirror file under `+files/root/pypi/`, in folders named after the **first characters of the file's SHA-256**. That is checksum-based storage again (compare [section 2](#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) point 4). `devpi` calls this stacking "bases"; Artifactory calls the same shape a virtual repository over a local and a remote repository. Also visible: `six` was fetched **once** from upstream, and the next run needs no outside access.

```
$ ps -o args= -p 22032 | grep -o 'offline-mode'
offline-mode
$ /tmp/d17-work/vD/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21702/ani/dev/+simple/ 'six==1.17.0' 2>&1 | grep -E 'Downloading|Successfully|ERROR'
  Downloading six-1.17.0-py2.py3-none-any.whl (11 kB)
Successfully installed six-1.17.0
$ /tmp/d17-work/vD/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21702/ani/dev/+simple/ idna 2>&1 | grep -E 'Downloading|Successfully|ERROR'
ERROR: Could not find a version that satisfies the requirement idna (from versions: none)
ERROR: No matching distribution found for idna
```

**How to read this output:** the server was restarted in `--offline-mode` (the first line confirms the flag is in its command line). `six==1.17.0`, which is cached, installs. `idna`, never requested before, fails with `from versions: none`: the mirror cannot fetch it. This is what Artifactory's **offline** and "assumed offline" settings (remote repository page above) do: serve the cache and refuse to fetch.

**4. Virtual: one address in front of many.** A virtual repository holds no files. It is a **list of other repositories** with a rule for choosing between them. From the JFrog virtual repositories page (https://docs.jfrog.com/artifactory/docs/virtual-repositories): when a client asks for a path, Artifactory looks in the **local** repositories of the list first, then the **remote caches**, then the remotes themselves, and within each group follows the order of the list. A virtual repository also has a **default deployment repository**: pushes to a virtual repository are accepted only if one is set, and they land there. In the series, `docker-virtual` contains `docker-local`, `docker-release-local` and `docker-remote`, with `docker-local` as default deployment, so `docker push artifactory.example.com/docker-virtual/accounts-api:1.0` ends in `docker-local`.

![Virtual repository resolution](../diagrams/doc26_virtual_resolution.png)

**How to read this diagram:** a client (blue) asks the virtual repository `pypi-virtual` (purple) for `accounts-utils`. The numbers show the order: 1, look in `pypi-local` (green); it has the package, so the search stops. For a second request, `six`, step 1 finds nothing in `pypi-local`, step 2 asks the cache of `pypi-remote`, and step 3 (only if the cache is empty) fetches from the public index. The bottom note says that the order inside each group is the order of the list, and that a **Priority Resolution** setting (JFrog documentation, Other Settings, https://jfrog.com/help/r/jfrog-artifactory-documentation/other-settings) can make a chosen repository win whatever the group.

The sample below is **sample from the JFrog REST API documentation (Repository Configuration JSON), not run here**, and shows the shape of the virtual repository:

```
{
  "key": "pypi-virtual",
  "rclass": "virtual",
  "packageType": "pypi",
  "repositories": ["pypi-local", "pypi-remote"],
  "defaultDeploymentRepo": "pypi-local"
}
```

**What each line does:** `rclass: virtual` makes it a list. `repositories` is the list, **in the order of lookup**. `defaultDeploymentRepo` is where an upload sent to the virtual address goes; without it, `twine upload` to the virtual repository fails, and the upload must go to `pypi-local` directly ([doc 27 section 4](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) shows both).

**5. The danger of searching several places: dependency confusion.** If a client asks several indexes for the same package name, it must decide whose copy is right. `pip` does **not** use the first index that has the name. With `--extra-index-url` it collects the candidates from **every** index and takes the **highest version**. That is the attack called dependency confusion: someone publishes `accounts-utils 99.0.0` on the public index, and every machine that lists both indexes installs it. I reproduced it for real with two `pypiserver` instances: the "internal" one on port 21700 (version 1.0.0) and a "public" one on port 21701 that holds the outsider's `99.0.0`.

```
$ /tmp/d17-work/vA/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21700/simple/ accounts-utils 2>&1 | tail -3; /tmp/d17-work/vA/bin/python -c 'import accounts_utils as a; print(a.SOURCE)'; /tmp/d17-work/vA/bin/pip uninstall -y -q accounts-utils
  Downloading accounts_utils-1.0.0-py3-none-any.whl (1.4 kB)
Installing collected packages: accounts-utils
Successfully installed accounts-utils-1.0.0
internal
$ /tmp/d17-work/vA/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21700/simple/ --extra-index-url http://127.0.0.1:21701/simple/ accounts-utils 2>&1 | tail -3; /tmp/d17-work/vA/bin/python -c 'import accounts_utils as a; print(a.SOURCE)'; /tmp/d17-work/vA/bin/pip uninstall -y -q accounts-utils
  Downloading accounts_utils-99.0.0-py3-none-any.whl (1.5 kB)
Installing collected packages: accounts-utils
Successfully installed accounts-utils-99.0.0
public index (an outsider published this name)
$ /tmp/d17-work/vA/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21701/simple/ --extra-index-url http://127.0.0.1:21700/simple/ 'accounts-utils<2' 2>&1 | tail -3; /tmp/d17-work/vA/bin/python -c 'import accounts_utils as a; print(a.SOURCE)'; /tmp/d17-work/vA/bin/pip uninstall -y -q accounts-utils
  Downloading accounts_utils-1.0.0-py3-none-any.whl (1.4 kB)
Installing collected packages: accounts-utils
Successfully installed accounts-utils-1.0.0
internal
$ /tmp/d17-work/vA/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21700/simple/ --extra-index-url http://127.0.0.1:21701/simple/ 'accounts-utils==1.0.0' 2>&1 | tail -3; /tmp/d17-work/vA/bin/python -c 'import accounts_utils as a; print(a.SOURCE)'; /tmp/d17-work/vA/bin/pip uninstall -y -q accounts-utils
  Downloading accounts_utils-1.0.0-py3-none-any.whl (1.4 kB)
Installing collected packages: accounts-utils
Successfully installed accounts-utils-1.0.0
internal
```

**How to read this output:** four installs of the same name. (1) Only the internal index: `accounts-utils-1.0.0`, and the program prints `internal`. (2) `--index-url` internal plus `--extra-index-url` public: pip downloads **99.0.0** and the program prints `public index (an outsider published this name)`. The order of the two options did not matter, the version did. (3) Public first, internal as extra, with the constraint `accounts-utils<2`: pip picks the internal `1.0.0` because 99 is excluded. (4) An exact pin `==1.0.0`: internal again. So two defences are visible: a **version pin** (the habit of [doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests), which also has `--require-hashes` for a stronger lock) and the **design defence**: give the client **one** address, a virtual repository, and let the server decide. The design defence has a nuance I tested too: devpi has an explicit control, `mirror_whitelist`.

```
$ cd /tmp/d17-work/pkgsix/dist && devpi --clientdir /tmp/d17-work/devpi-client upload --from-dir . 2>&1
file_upload of six-0.0.1-py3-none-any.whl to http://127.0.0.1:21702/ani/dev/
$ /tmp/d17-work/vC/bin/pip download --no-deps --no-cache-dir -d /tmp/d17-work/dl1 --index-url http://127.0.0.1:21702/ani/dev/+simple/ 'six==1.17.0' 2>&1 | tail -3
Looking in indexes: http://127.0.0.1:21702/ani/dev/+simple/
ERROR: Could not find a version that satisfies the requirement six==1.17.0 (from versions: 0.0.1)
ERROR: No matching distribution found for six==1.17.0
$ /tmp/d17-work/vC/bin/pip install --no-cache-dir --index-url http://127.0.0.1:21702/ani/dev/+simple/ six 2>&1 | grep -E 'Downloading|Successfully'
  Downloading six-0.0.1-py3-none-any.whl (1.3 kB)
Successfully installed six-0.0.1
$ devpi --clientdir /tmp/d17-work/devpi-client index ani/dev mirror_whitelist=six 2>&1 | grep -E 'mirror_whitelist'
/ani/dev mirror_whitelist=six
  mirror_whitelist=six
  mirror_whitelist_inheritance=intersection
$ /tmp/d17-work/vC/bin/pip install --no-cache-dir --upgrade --index-url http://127.0.0.1:21702/ani/dev/+simple/ six 2>&1 | grep -E 'Downloading|Successfully'
  Downloading six-1.17.0-py2.py3-none-any.whl (11 kB)
      Successfully uninstalled six-0.0.1
Successfully installed six-1.17.0
```

**How to read this output:** a private package named `six` (version `0.0.1`, a stand-in for a squatted name) is uploaded to the private `ani/dev` index. A request for `six==1.17.0` fails: `from versions: 0.0.1`. The private name **shadows** the public one: once the index holds a project of that name, devpi does not mix in the mirror's versions. A plain `pip install six` installs the private `0.0.1`. After `mirror_whitelist=six` is set on the index, the upgrade installs the public `1.17.0`: the owner has said explicitly "for this name, mixing is allowed". The devpi page for the project says that no releases from `root/pypi` are included until it is whitelisted. This is the safe default: **an internal name wins over a public name unless you say otherwise.** Artifactory's equivalent is a configuration choice (Priority Resolution and the order of the list; I did not find the JFrog page claiming that it prevents dependency confusion by itself, so I do not claim it): the safe habit is to use one virtual address, keep internal packages in a repository that is listed with priority, and pin versions.

**6. Naming and counts.** A tidy set looks like: one local repository per stage (`docker-local` for fresh builds, `docker-release-local` for promoted ones), one remote per upstream, one virtual per package type that clients use. Developers get read-only access to the virtual one; only Jenkins' account may deploy ([section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)). The `docker-release-local` repository is the one added in [doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) for promotion ([doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)).

### Connecting back

Simple version: shelf, copy shelf, front desk. Real-life example: class cupboards, the textbook stock borrowed from the city library, and reception. Technical part: the local shelf took uploads; the remote shelf was `devpi`'s mirror of the public index, cached on first request and served offline afterwards; the front desk was the virtual index, and the attack in the dependency-confusion run is what happens when two desks are searched with a "highest version wins" rule. Forward: [section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) covers the layouts per package type.
