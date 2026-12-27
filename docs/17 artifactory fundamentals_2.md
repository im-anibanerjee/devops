# 17 — Artifact repositories and JFrog Artifactory, part 2 of 4: package types, and the metadata around a file

Part 1 ([part 1](17%20artifactory%20fundamentals_1.md)) explained why an artifact repository exists and the three repository classes. This part opens the repositories and looks at **what is inside** them. [section 4](#4-package-types-docker-pypi-maven-and-generic) covers the package types Ani's work touches (Docker, PyPI, Maven, generic): what each one stores, what the client sends, and what the files look like on disk. Most of it runs for real with stand-ins (a PyPI server, a Maven layout written by a script, a generic repository written in 70 lines); anything that only Artifactory does is a labelled sample with its source. [section 5](#5-build-info-properties-promotion-and-retention) covers the part that makes Artifactory more than a file server: properties, build info, promotion, and retention with cleanup.

**Common questions about this part, and where each one is answered:**

- What does a "package type" decide, and how do the four types differ? → [section 4](#4-package-types-docker-pypi-maven-and-generic)
- What does a PyPI repository look like to pip and twine, and what happens when I upload the same file twice? → [section 4](#4-package-types-docker-pypi-maven-and-generic)
- How does Maven store a library, and why are there `.sha1` files next to every file? → [section 4](#4-package-types-docker-pypi-maven-and-generic)
- What is a generic repository, and what is a checksum deploy? → [section 4](#4-package-types-docker-pypi-maven-and-generic)
- How is a Docker image stored? → [section 4](#4-package-types-docker-pypi-maven-and-generic)
- What are properties, build info and promotion? → [section 5](#5-build-info-properties-promotion-and-retention)
- Does promotion copy bytes? → [section 5](#5-build-info-properties-promotion-and-retention)
- Why does deleting an artifact not free the disk at once? → [section 5](#5-build-info-properties-promotion-and-retention)

---

## 4. Package types: Docker, PyPI, Maven and generic

### Simple version

A **package type** tells a repository **what kind of thing it holds and how to talk to it**. A Docker repository speaks the language of the `docker` command. A PyPI repository speaks the language of `pip`. A Maven repository speaks the language of `mvn`. A **generic** repository speaks plain web (`PUT` to store a file, `GET` to read it) and holds anything. The same server can host all four, each as its own repository with its own address.

### Real-life example

A post office with several counters. The parcel counter, the letter counter and the money-order counter each need a different form, but behind them is one building with one safe. The forms are the package types; the safe is the checksum-based filestore of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail).

### Real-world use case

The Accounts API team uses three types at once. The image goes to a Docker repository (`docker-virtual`, [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)). The shared helper library `accounts-utils` goes to a PyPI repository (`pypi-local`, read through `pypi-virtual`, [doc 18 section 4](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)). A release note or a zip of the OpenAPI file goes to `generic-local`. One login, one backup, one place to look.

### Technical deep dive

**1. What a package type decides.** Three things: the **layout** (where a file lives in the repository), the **protocol** (which URLs and headers the client uses), and the **metadata files** the repository generates by itself (indexes that tell the client what exists). Without the type, a repository would be a folder.

| type | client | what the client asks for | what the repository generates | where the checksum lives |
|---|---|---|---|---|
| Docker | `docker`, `podman`, Kubernetes | `/v2/<name>/manifests/<tag>`, `/v2/<name>/blobs/<digest>` | the manifest list per tag, the tag list | in the name: every layer is `sha256:<digest>` |
| PyPI | `pip`, `twine`, `uv` | `/simple/<package>/` (an HTML page of links) | the simple index page per package | in the link, after `#sha256=` |
| Maven | `mvn`, `gradle` | `/<group path>/<artifact>/<version>/<artifact>-<version>.jar` | `maven-metadata.xml` (list of versions) | a `.sha1` (and `.md5`, `.sha256`) file next to each file |
| generic | `curl`, `wget`, `jf` | any path you choose | nothing | a response header, `X-Checksum-Sha1` |

![Package layouts side by side](../diagrams/doc17_package_layouts.png)

**How to read this diagram:** four columns, one per package type, each a small folder tree. Docker (blue) is the only one where the names are digests: the image name is a folder, each tag folder holds a `manifest.json`, and the layer files named `sha256__<digest>` sit **next to** the tag folders, with a temporary `_uploads` folder for layers still arriving. PyPI (green) is a flat folder of files in the stand-in, served to clients as a generated `simple/` page whose links end in `#sha256=`. Maven (amber) has the long path made from the group name and a `maven-metadata.xml` at the artifact level, with checksum files beside each file. Generic (grey) has only the path you chose. The bottom notes say which layouts come from documentation and which from the stand-ins, and that in Artifactory all the bytes sit in the same checksum-addressed filestore.

**2. The shared names.** The series uses `docker-local`, `docker-release-local`, `docker-remote`, `docker-virtual` for Docker; `pypi-local`, `pypi-remote`, `pypi-virtual` for PyPI; `generic-local` for generic ([section 3](17%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories) point 6). There is **no Maven repository** in the series list, because the Accounts API is not a Java project. The Maven example here uses a made-up repository key, `libs-release-local`, only to show the layout.

**3. PyPI, run for real with a stand-in.** `pypiserver` is a small open-source program that serves a folder of wheels as a PyPI index and accepts uploads from `twine`. It is **not Artifactory**: it has no virtual or remote repositories, no build info, no permission targets (its only access control is a password file). It does the same two jobs a PyPI local repository does: **accept an upload** and **serve the simple index**. The upload below used the made-up users `deployer` (password `made-up-pw-1`) and a wrong password for contrast:

```
$ cd /tmp/d17-work/dist && /tmp/d17-venv/bin/twine upload --disable-progress-bar --non-interactive --repository-url http://127.0.0.1:21700/ -u deployer -p wrong-password accounts_utils-1.0.0-py3-none-any.whl 2>&1 | sed 's/ *$//'
Uploading distributions to http://127.0.0.1:21700/
Uploading accounts_utils-1.0.0-py3-none-any.whl
WARNING  Error during upload. Retry with the --verbose option for more details.
ERROR    HTTPError: 403 Forbidden from http://127.0.0.1:21700/
         Forbidden
$ cd /tmp/d17-work/dist && /tmp/d17-venv/bin/twine upload --disable-progress-bar --non-interactive --repository-url http://127.0.0.1:21700/ -u deployer -p made-up-pw-1 accounts_utils-1.0.0-py3-none-any.whl accounts_utils-1.0.0.tar.gz
Uploading distributions to http://127.0.0.1:21700/
Uploading accounts_utils-1.0.0-py3-none-any.whl
Uploading accounts_utils-1.0.0.tar.gz
$ ls -l /tmp/d17-work/pkgs-internal
total 8
-rw-r--r-- 1 root root 1418 Dec 27 18:10 accounts_utils-1.0.0-py3-none-any.whl
-rw-r--r-- 1 root root 1066 Dec 27 18:10 accounts_utils-1.0.0.tar.gz
$ curl -s http://127.0.0.1:21700/simple/
<!DOCTYPE html>
<html lang="en">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Simple Index</title>
    </head>
    <body>
        <h1>Simple Index</h1>
                <a href="accounts-utils/">accounts-utils</a><br>
    </body>
</html>
    
$ curl -s http://127.0.0.1:21700/simple/accounts-utils/
<!DOCTYPE html>
<html lang="en">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Links for accounts-utils</title>
    </head>
    <body>
        <h1>Links for accounts-utils</h1>
            <a href="/packages/accounts_utils-1.0.0-py3-none-any.whl#sha256=ef6e8c4a700886e422f76bb142a69a85474d6ee9bf5600709f6bfc6c18989bea">accounts_utils-1.0.0-py3-none-any.whl</a><br>
            <a href="/packages/accounts_utils-1.0.0.tar.gz#sha256=11bb78243245562c7356a1594e53a487e80d6a08355cb8e2040b5b611d428c42">accounts_utils-1.0.0.tar.gz</a><br>
    </body>
</html>
    
$ cd /tmp/d17-work/dist && /tmp/d17-venv/bin/twine upload --disable-progress-bar --non-interactive --repository-url http://127.0.0.1:21700/ -u deployer -p made-up-pw-1 accounts_utils-1.0.0-py3-none-any.whl 2>&1 | sed 's/ *$//'
Uploading distributions to http://127.0.0.1:21700/
Uploading accounts_utils-1.0.0-py3-none-any.whl
WARNING  Error during upload. Retry with the --verbose option for more details.
ERROR    HTTPError: 400 Bad Request from http://127.0.0.1:21700/
         Bad Request
```

**How to read this output:** the first `twine upload` uses a wrong password and fails: `403 Forbidden`; nothing was stored. The second uses the right password and uploads the wheel and the source archive: two `Uploading` lines and no error. `ls -l` shows the two files now sit in the server's folder (1418 and 1066 bytes, the same numbers as the build in [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)). `curl .../simple/` is the **index of all packages**: one link, `accounts-utils`. `curl .../simple/accounts-utils/` is the **page for one package**: one link per file, and after each file name the `#sha256=...` fragment, which is exactly the checksum `sha256sum` printed in [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) (`ef6e8c4a...` for the wheel). `pip` reads this page, picks a file, downloads it and compares the checksum. The last command uploads the wheel a **second time**: `400 Bad Request`. The server refuses to replace a file; that is the stand-in for the "no overwrite" rule of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) point 5.

The second stand-in, `devpi`, has a finer control over the same rule. These runs were made on the `ani/dev` index of [section 3](17%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories):

```
$ devpi --clientdir /tmp/d17-work/devpi-client use http://127.0.0.1:21702 2>&1 | head -2
Warning: insecure http host, trusted-host will be set for pip
using server: http://127.0.0.1:21702/ (not logged in)
$ devpi --clientdir /tmp/d17-work/devpi-client login root --password= 2>&1
logged in 'root', credentials valid for 10.00 hours
$ devpi --clientdir /tmp/d17-work/devpi-client user -c ani password=made-up-pw-2 2>&1
user created: ani
$ devpi --clientdir /tmp/d17-work/devpi-client login ani --password=made-up-pw-2 2>&1
logged in 'ani', credentials valid for 10.00 hours
$ devpi --clientdir /tmp/d17-work/devpi-client index -c dev bases=root/pypi 2>&1
http://127.0.0.1:21702/ani/dev?no_projects=:
  type=stage
  bases=root/pypi
  volatile=True
  acl_upload=ani
  acl_toxresult_upload=:ANONYMOUS:
  mirror_whitelist=
  mirror_whitelist_inheritance=intersection
$ devpi --clientdir /tmp/d17-work/devpi-client use ani/dev 2>&1 | head -2
Warning: insecure http host, trusted-host will be set for pip
current devpi index: http://127.0.0.1:21702/ani/dev (logged in as ani)
$ cd /tmp/d17-work/dist && devpi --clientdir /tmp/d17-work/devpi-client upload --from-dir . 2>&1
file_upload of accounts_utils-1.0.0-py3-none-any.whl to http://127.0.0.1:21702/ani/dev/
file_upload of accounts_utils-1.0.0.tar.gz to http://127.0.0.1:21702/ani/dev/
```

**How to read this output:** the client `devpi` points at the server (`use`), logs in as `root`, creates the user `ani`, logs in as `ani`, and creates an index `dev` whose `bases=root/pypi` (so it inherits the mirror of the public index, the "virtual" shape of [section 3](17%20artifactory%20fundamentals_1.md#3-local-remote-and-virtual-repositories)). The index listing shows its settings: `volatile=True`, `acl_upload=ani` (only `ani` may upload) and `mirror_whitelist=` empty (no public package name may be mixed in). The `upload --from-dir .` sends both files. Everything is made-up: the passwords are test values.

```
$ cd /tmp/d17-work/dist && devpi --clientdir /tmp/d17-work/devpi-client upload --from-dir . 2>&1 | head -3
file_upload of accounts_utils-1.0.0-py3-none-any.whl to http://127.0.0.1:21702/ani/dev/
file_upload of accounts_utils-1.0.0.tar.gz to http://127.0.0.1:21702/ani/dev/
$ devpi --clientdir /tmp/d17-work/devpi-client index ani/dev volatile=False 2>&1 | grep volatile
/ani/dev volatile=False
  volatile=False
$ cd /tmp/d17-work/dist && devpi --clientdir /tmp/d17-work/devpi-client upload --from-dir . 2>&1 | head -4
file_upload of accounts_utils-1.0.0-py3-none-any.whl to http://127.0.0.1:21702/ani/dev/
file_upload of accounts_utils-1.0.0.tar.gz to http://127.0.0.1:21702/ani/dev/
$ cd /tmp/d17-work/pkgrebuilt/dist && sha256sum *.whl | cut -c1-20 && devpi --clientdir /tmp/d17-work/devpi-client upload --from-dir . 2>&1 | head -6
c753d7b4d647b9a3bc15
409 FAIL file_upload of accounts_utils-1.0.0-py3-none-any.whl to http://127.0.0.1:21702/ani/dev/
accounts_utils-1.0.0-py3-none-any.whl already exists in non-volatile index
POST to http://127.0.0.1:21702/ani/dev/ FAILED
$ devpi --clientdir /tmp/d17-work/devpi-client index ani/dev volatile=True 2>&1 | grep volatile
/ani/dev volatile=True
  volatile=True
$ cd /tmp/d17-work/pkgrebuilt/dist && devpi --clientdir /tmp/d17-work/devpi-client upload --from-dir . 2>&1 | head -6
file_upload of accounts_utils-1.0.0-py3-none-any.whl to http://127.0.0.1:21702/ani/dev/
$ curl -s http://127.0.0.1:21702/ani/dev/+simple/accounts-utils/ | grep -o 'accounts_utils-1.0.0[a-z0-9._-]*#sha256=[0-9a-f]\{16\}'
accounts_utils-1.0.0.tar.gz#sha256=11bb78243245562c
accounts_utils-1.0.0-py3-none-any.whl#sha256=c753d7b4d647b9a3
```

**How to read this output:** with `volatile=True`, uploading the same files again prints only `file_upload` lines and no error (the same bytes). Then `volatile=False` is set. Uploading the **same** bytes still works. Then the **rebuilt** wheel (a different file, SHA-256 starting `c753d7b4...`, from the clock drift of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) point 3) is uploaded: `409 FAIL ... already exists in non-volatile index`. Setting `volatile=True` again lets the different bytes replace the file, and the index page shows the new checksum (`c753d7b4...`) where the old one (`ef6e8c4a...`) was. **That last line is the danger**: with overwrite allowed, a client that cached the old wheel by name and the new wheel on the server disagree, and the only protection is the checksum in the link. Artifactory's switch for the same situation is a permission (**Delete/Overwrite**, [section 6](17%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)), not an index flag.

**What Artifactory shows for PyPI (sample from the JFrog documentation, not run here).** From the JFrog PyPI repositories page (https://docs.jfrog.com/artifactory/docs/pypi-repositories): the URL for **installing** is `https://<host>/artifactory/api/pypi/<repo key>/simple`, and the URL for **publishing** is the same without `/simple`. The documented `.pypirc` entry for `twine` and the `pip.conf` entry are:

```
[distutils]
index-servers = <REPOSITORY_NAME>
[<REPO_NAME>]
repository: https://<YOUR_JFROG_DOMAIN>/artifactory/api/pypi/<REPOSITORY_NAME>
username: <USER>
password: <PASSWORD/TOKEN>

[global]
index-url = https://<USER>:<PASSWORD/TOKEN>@<YOUR_JFROG_DOMAIN>/artifactory/api/pypi/<REPO_NAME>/simple
```

**What each part does:** the first block is `~/.pypirc`, read by `twine`: `index-servers` names the entries, the bracket section named like the entry holds the upload `repository` URL (no `/simple`), the user and a password or access token. The second block is `pip.conf`: `index-url` carries the credentials in the URL and ends in `/simple`. Two notes from the same page: the page says `twine` does not work with `.netrc` credentials (pip does, and [doc 18 section 4](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package) runs it), and it does not say that uploads to a **virtual** repository are accepted, so the publish URL in the series names the **local** repository, `pypi-local`. Doc 18 shows both files with a real `pip` and `twine` against a stand-in ([doc 18 section 4](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)).

**4. Maven: the layout, with a script, because `mvn` could not run.** I tried the real thing first: `mvn deploy` on a one-class library. It could not even start, because Maven Central is not reachable from this machine (the first run below). That is a real finding, not an error to hide. So the layout was **written by a small script** that does what `mvn deploy` would write into a repository. The three inputs are shown in full. First the Maven project file, the `pom.xml`:

```
 1  <project xmlns="http://maven.apache.org/POM/4.0.0">
 2    <modelVersion>4.0.0</modelVersion>
 3    <groupId>com.example.accounts</groupId>
 4    <artifactId>accounts-utils</artifactId>
 5    <version>1.0.0</version>
 6    <packaging>jar</packaging>
 7    <distributionManagement>
 8      <repository>
 9        <id>libs-release-local</id>
10        <url>https://artifactory.example.com/artifactory/libs-release-local</url>
11      </repository>
12    </distributionManagement>
13  </project>
```

**What each line does:** line 3 to 5 are the **coordinates** every Maven artifact has: `groupId` (the owner, written like a reversed domain), `artifactId` (the name) and `version`. Together they are written `com.example.accounts:accounts-utils:1.0.0` and they decide the path. Line 6 says the result is a jar. Lines 7 to 12 say where `mvn deploy` sends it: a repository with the id `libs-release-local` at the shown URL (a made-up key on the made-up host).

The class that goes into the jar:

```
1  package com.example.accounts;
2
3  public final class Money {
4      private Money() {}
5      public static String format(long cents) {
6          return String.format("%d.%02d", cents / 100, cents % 100);
7      }
8  }
```

**What each line does:** line 1 is the package name, which matches the group. Line 3 declares a class that cannot be extended (`final`). Line 4 makes the constructor `private` so nobody creates an object: the class only holds a function. Lines 5 to 7 define `format`, which turns cents into text with two decimals, the same job as the Python helper of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail). `%d.%02d` prints the whole part, a dot, and the remainder padded to two digits.

The script that writes the repository layout:

```
 1  """what mvn deploy would write into a repository: a script written because mvn could not run here."""
 2  import hashlib, os, shutil, sys, datetime
 3
 4  REPO, JAR, POM = sys.argv[1], sys.argv[2], sys.argv[3]
 5  GROUP, ARTIFACT, VERSION = "com.example.accounts", "accounts-utils", "1.0.0"
 6  NOW = "20261227120000"
 7
 8
 9  def put(path, data):
10      os.makedirs(os.path.dirname(path), exist_ok=True)
11      open(path, "wb").write(data)
12      for algo in ("md5", "sha1", "sha256"):
13          open(f"{path}.{algo}", "w").write(hashlib.new(algo, data).hexdigest())
14
15
16  base = os.path.join(REPO, GROUP.replace(".", "/"), ARTIFACT)
17  put(os.path.join(base, VERSION, f"{ARTIFACT}-{VERSION}.jar"), open(JAR, "rb").read())
18  put(os.path.join(base, VERSION, f"{ARTIFACT}-{VERSION}.pom"), open(POM, "rb").read())
19  put(os.path.join(base, "maven-metadata.xml"), f"""<?xml version="1.0" encoding="UTF-8"?>
20  <metadata>
21    <groupId>{GROUP}</groupId>
22    <artifactId>{ARTIFACT}</artifactId>
23    <versioning>
24      <latest>{VERSION}</latest>
25      <release>{VERSION}</release>
26      <versions>
27        <version>{VERSION}</version>
28      </versions>
29      <lastUpdated>{NOW}</lastUpdated>
30    </versioning>
31  </metadata>
32  """.encode())
```

**What each line does:** line 4 reads three paths from the command line: the repository folder, the jar and the pom. Line 5 fixes the coordinates. Line 6 is a fixed time stamp, so the output does not change between runs. `put()` (lines 9 to 13) writes a file and then **three checksum files** next to it (`.md5`, `.sha1`, `.sha256`, lines 12 and 13): this is what Maven clients and repositories do. Line 16 builds the folder from the group (dots become slashes) and the artifact name. Lines 17 and 18 write the jar and the pom under the version folder. Lines 19 to 32 write `maven-metadata.xml`, the file Maven reads to learn which versions exist.

```
$ cd /home/claude/work/series/docs/17/files/maven-lib && mvn -B -q deploy 2>&1 | grep -E 'ERROR' | head -2 | cut -c1-260
[ERROR] Plugin org.apache.maven.plugins:maven-resources-plugin:3.3.1 or one of its dependencies could not be resolved:
[ERROR] 	The following artifacts could not be resolved: org.apache.maven.plugins:maven-resources-plugin:pom:3.3.1 (absent): Could not transfer artifact org.apache.maven.plugins:maven-resources-plugin:pom:3.3.1 from/to central (https://repo.maven.apache.org/mav
$ cd /tmp/d17-work/jarbuild2 && javac -d classes /home/claude/work/series/docs/17/files/maven-lib/src/main/java/com/example/accounts/Money.java 2>&1 | grep -v Picked; jar cf accounts-utils-1.0.0.jar -C classes . 2>&1 | grep -v Picked; jar tf accounts-utils-1.0.0.jar 2>&1 | grep -v Picked
META-INF/
META-INF/MANIFEST.MF
com/
com/example/
com/example/accounts/
com/example/accounts/Money.class
$ python3 /home/claude/work/series/docs/17/files/maven_layout.py /tmp/d17-work/maven-repo2 /tmp/d17-work/jarbuild2/accounts-utils-1.0.0.jar /home/claude/work/series/docs/17/files/maven-lib/pom.xml && cd /tmp/d17-work/maven-repo2 && find . -type f | sort
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.jar
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.jar.md5
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.jar.sha1
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.jar.sha256
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.pom
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.pom.md5
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.pom.sha1
./com/example/accounts/accounts-utils/1.0.0/accounts-utils-1.0.0.pom.sha256
./com/example/accounts/accounts-utils/maven-metadata.xml
./com/example/accounts/accounts-utils/maven-metadata.xml.md5
./com/example/accounts/accounts-utils/maven-metadata.xml.sha1
./com/example/accounts/accounts-utils/maven-metadata.xml.sha256
$ cd /tmp/d17-work/maven-repo2/com/example/accounts/accounts-utils && cat maven-metadata.xml
<?xml version="1.0" encoding="UTF-8"?>
<metadata>
  <groupId>com.example.accounts</groupId>
  <artifactId>accounts-utils</artifactId>
  <versioning>
    <latest>1.0.0</latest>
    <release>1.0.0</release>
    <versions>
      <version>1.0.0</version>
    </versions>
    <lastUpdated>20261227120000</lastUpdated>
  </versioning>
</metadata>
$ cd /tmp/d17-work/maven-repo2/com/example/accounts/accounts-utils/1.0.0 && cat accounts-utils-1.0.0.jar.sha1; echo; sha1sum accounts-utils-1.0.0.jar
a231f750c2faa42c09fbade052af59d3f537770c
a231f750c2faa42c09fbade052af59d3f537770c  accounts-utils-1.0.0.jar
```

**How to read this output:** (1) The real `mvn deploy` fails with two `[ERROR]` lines: it could not download the `maven-resources-plugin` from `central`. The tool needs the internet to fetch its own plugins, and Maven Central is blocked here, so the build never reached the upload step. (2) `javac` compiles the class and `jar cf` packs it; `jar tf` lists the six entries (the `META-INF` folder, the manifest, the folders and `Money.class`). (3) The script prints nothing and then `find` lists twelve files: the jar, the pom and the metadata, each with `.md5`, `.sha1` and `.sha256`. The path `com/example/accounts/accounts-utils/1.0.0/` is the coordinates turned into folders. (4) `maven-metadata.xml` lists `1.0.0` as `latest` and `release`; a build asking for "the newest release" reads this file. (5) The `.sha1` file holds the same 40 characters that `sha1sum` computes for the jar: that is how a Maven client **checks a download**. In Artifactory, a Maven local repository generates the `maven-metadata.xml` and the checksum files by itself on deploy; the layout is the same.

**5. Generic: plain `PUT` and `GET`, and the checksum deploy.** A generic repository has no protocol of its own beyond HTTP. Artifactory's own **Deploy Artifact** REST call is `PUT <host>/artifactory/<repo key>/<path>` with the bytes as the body, and **Deploy Artifact by Checksum** (JFrog documentation, https://docs.jfrog.com/artifactory/reference/deployArtifactByChecksum) sends the header `X-Checksum-Deploy: true` and a checksum header (`X-Checksum-Sha1`, `X-Checksum-Sha256`) **with no body**: if a file with that checksum is already stored, the new path is created at once; otherwise the answer is 404 and the client must send the bytes. The 70-line stand-in below implements those three behaviours (store, refuse overwrite for a user without the right, create from a checksum) so they can be seen for real. It is a stand-in: no virtual repositories, no database, users hard-coded in the script with made-up passwords.

```
 1  """stand-in for a generic repository: plain HTTP PUT and GET, files stored by sha1."""
 2  import base64, hashlib, json, os, sys
 3  from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
 4
 5  PORT, ROOT = int(sys.argv[1]), sys.argv[2]
 6  USERS = {"deployer": "made-up-pw-3", "admin": "made-up-pw-4"}   # made-up test values
 7  CAN_OVERWRITE = {"admin"}
 8  INDEX = os.path.join(ROOT, "index.json")
 9  index = json.load(open(INDEX)) if os.path.exists(INDEX) else {}   # repo path -> sha1
10
11
12  def blob_path(sha1):
13      return os.path.join(ROOT, "filestore", sha1[:2], sha1)
14
15
16  class Handler(BaseHTTPRequestHandler):
17      def reply(self, code, body=b"", headers=None):
18          self.send_response(code)
19          for k, v in (headers or {}).items():
20              self.send_header(k, v)
21          self.send_header("Content-Length", str(len(body)))
22          self.end_headers()
23          if self.command != "HEAD":
24              self.wfile.write(body)
25
26      def user(self):
27          h = self.headers.get("Authorization", "")
28          if h.startswith("Basic "):
29              name, _, pw = base64.b64decode(h[6:]).decode().partition(":")
30              if USERS.get(name) == pw:
31                  return name
32          return None
33
34      def do_GET(self):
35          sha1 = index.get(self.path)
36          if not sha1:
37              return self.reply(404, b"not found\n")
38          data = open(blob_path(sha1), "rb").read()
39          self.reply(200, data, {"X-Checksum-Sha1": sha1,
40                                 "X-Checksum-Sha256": hashlib.sha256(data).hexdigest()})
41      do_HEAD = do_GET
42
43      def do_PUT(self):
44          who = self.user()
45          if not who:
46              return self.reply(401, b"login needed\n", {"WWW-Authenticate": 'Basic realm="stand-in"'})
47          if self.path in index and who not in CAN_OVERWRITE:
48              return self.reply(403, b"stand-in rule: this user may deploy but not overwrite\n")
49          if self.headers.get("X-Checksum-Deploy") == "true":          # no body: only a checksum
50              sha1 = self.headers.get("X-Checksum-Sha1", "")
51              if not os.path.exists(blob_path(sha1)):
52                  return self.reply(404, b"no stored file has this checksum, upload the bytes\n")
53              index[self.path] = sha1
54              json.dump(index, open(INDEX, "w"))
55              return self.reply(201, b"created from a checksum, no bytes sent\n")
56          data = self.rfile.read(int(self.headers.get("Content-Length", 0)))
57          sha1 = hashlib.sha1(data).hexdigest()
58          os.makedirs(os.path.dirname(blob_path(sha1)), exist_ok=True)
59          open(blob_path(sha1), "wb").write(data)
60          existed = self.path in index
61          index[self.path] = sha1
62          json.dump(index, open(INDEX, "w"))
63          self.reply(200 if existed else 201, f"stored sha1={sha1}\n".encode())
64
65      def log_message(self, fmt, *args):
66          sys.stdout.write("%s %s -> %s\n" % (self.command, self.path, args[1]))
67          sys.stdout.flush()
68
69
70  ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
```

**What each line does:** line 5 reads the port and the folder from the command line. Lines 6 and 7 are two made-up users, and only `admin` may overwrite. Lines 8 and 9 load a small `index.json` mapping repository path to sha1 (the stand-in for the database of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) point 4). `blob_path` (line 12) puts the bytes in `filestore/<first two characters>/<sha1>`. `do_GET` (line 34) looks the path up and answers 200 with two checksum headers, or 404. `user()` (line 26) decodes the `Authorization: Basic` header. `do_PUT` (line 43) answers 401 without a login (lines 44 to 46); 403 when the path already exists and the user may not overwrite (lines 47 and 48); handles the **checksum deploy** (lines 49 to 55: 404 if the checksum is unknown, otherwise a new row and 201 "created from a checksum, no bytes sent"); and otherwise reads the body, stores it, and answers 201 for a new path or 200 for a replaced one (lines 56 to 63).

```
$ curl -s -o /dev/null -w '%{http_code}\n' -X PUT --data-binary @/tmp/d17-work/dist/accounts_utils-1.0.0-py3-none-any.whl http://127.0.0.1:21703/generic-local/wheels/accounts_utils-1.0.0-py3-none-any.whl
401
$ curl -s -w '%{http_code}\n' -u deployer:made-up-pw-3 -X PUT --data-binary @/tmp/d17-work/dist/accounts_utils-1.0.0-py3-none-any.whl http://127.0.0.1:21703/generic-local/wheels/accounts_utils-1.0.0-py3-none-any.whl
stored sha1=994bf4d6d538744f73659ff7f0b470a14d709b8e
201
$ curl -s -D - -o /tmp/d17-work/got-wheel.whl http://127.0.0.1:21703/generic-local/wheels/accounts_utils-1.0.0-py3-none-any.whl | head -5; sha1sum /tmp/d17-work/got-wheel.whl /tmp/d17-work/dist/accounts_utils-1.0.0-py3-none-any.whl
HTTP/1.0 200 OK
Server: BaseHTTP/0.6 Python/3.13.18
Date: Sun, 27 Dec 2026 18:10:36 GMT
X-Checksum-Sha1: 994bf4d6d538744f73659ff7f0b470a14d709b8e
X-Checksum-Sha256: ef6e8c4a700886e422f76bb142a69a85474d6ee9bf5600709f6bfc6c18989bea
994bf4d6d538744f73659ff7f0b470a14d709b8e  /tmp/d17-work/got-wheel.whl
994bf4d6d538744f73659ff7f0b470a14d709b8e  /tmp/d17-work/dist/accounts_utils-1.0.0-py3-none-any.whl
$ echo 'changed bytes' > /tmp/d17-work/other.bin; curl -s -w '%{http_code}\n' -u deployer:made-up-pw-3 -X PUT --data-binary @/tmp/d17-work/other.bin http://127.0.0.1:21703/generic-local/wheels/accounts_utils-1.0.0-py3-none-any.whl
stand-in rule: this user may deploy but not overwrite
403
$ curl -s -w '%{http_code}\n' -u admin:made-up-pw-4 -X PUT --data-binary @/tmp/d17-work/other.bin http://127.0.0.1:21703/generic-local/wheels/accounts_utils-1.0.0-py3-none-any.whl
stored sha1=07b4887b8e8a639fe34ad455f01bebe357e6d664
200
$ curl -s -w '%{http_code}\n' -u deployer:made-up-pw-3 -X PUT -H 'X-Checksum-Deploy: true' -H 'X-Checksum-Sha1: 0000000000000000000000000000000000000000' http://127.0.0.1:21703/generic-local/backup/ghost.bin
no stored file has this checksum, upload the bytes
404
$ curl -s -w '%{http_code}\n' -u deployer:made-up-pw-3 -X PUT -H 'X-Checksum-Deploy: true' -H "X-Checksum-Sha1: $(sha1sum /tmp/d17-work/other.bin | cut -d' ' -f1)" http://127.0.0.1:21703/generic-local/backup/other-copy.bin
created from a checksum, no bytes sent
201
$ cd /tmp/d17-work/generic && find . -type f | sort && python3 -c "import json; [print(k, '->', v[:12]) for k, v in json.load(open('index.json')).items()]"
./filestore/07/07b4887b8e8a639fe34ad455f01bebe357e6d664
./filestore/99/994bf4d6d538744f73659ff7f0b470a14d709b8e
./index.json
/generic-local/wheels/accounts_utils-1.0.0-py3-none-any.whl -> 07b4887b8e8a
/generic-local/backup/other-copy.bin -> 07b4887b8e8a
```

**How to read this output:** (1) A `PUT` without a user gets `401`. (2) With the user `deployer` the wheel is stored: the body says `stored sha1=994bf4d6...` and the code is `201`. (3) A `GET` shows the answer headers, including `X-Checksum-Sha1` and `X-Checksum-Sha256`, and `sha1sum` of the downloaded file equals that of the original (both lines are the same): **the download is verified by the checksum**. (4) A `PUT` of different bytes to the **same path** by `deployer` gets `403 ... may deploy but not overwrite`. (5) The same `PUT` by `admin` works and answers `200` (a replacement, not a creation). (6) A checksum deploy with a fake checksum gets `404`, "upload the bytes". (7) A checksum deploy with the real checksum of `other.bin` creates the new path `backup/other-copy.bin` with **no bytes sent**: `201`. (8) The last command lists the disk: two blobs only (`07...` and `99...`), and the index has two paths pointing at the same blob `07b4887b8e8a`. The old wheel (`99...`) is still there, with no path pointing to it: that is the "overwrite leaves the old bytes behind until garbage collection" case of [section 5](#5-build-info-properties-promotion-and-retention) point 4. In real Artifactory the checksum deploy is also what `jf` and Maven clients use first to avoid re-uploading large files (JFrog documentation, the page above); a JFrog knowledge-base article (linked in the sources of this section) describes a system property that makes the server check the deploy permission even for an identical checksum, which suggests that the shortcut needs care. I did not run it.

**6. Docker: an image is a manifest and layers named by digest.** The Docker client does not send "an image". It sends the **layers** (compressed archives) one by one, each named by its sha256 digest, then a small JSON **manifest** that lists them. Here is the real image of the series, read from the local engine:

```
$ docker image inspect accounts-api:1.0 --format 'id: {{.Id}}{{println}}repo digests: {{.RepoDigests}}{{println}}layers: {{len .RootFS.Layers}}'
id: sha256:3c820864134f263f81e34d06790b20b1fa7094ddb46ca7d3e65b5b6be8f06caf
repo digests: [accounts-api@sha256:3c820864134f263f81e34d06790b20b1fa7094ddb46ca7d3e65b5b6be8f06caf]
layers: 4
$ docker image inspect accounts-api:1.0 --format '{{range .RootFS.Layers}}{{println .}}{{end}}' | cut -c1-40
sha256:387231d57de88c9099f3065152142d84b
sha256:25f7092856306e25ef518174c76fc6631
sha256:aea10604f7af09e77978ade06ad77cf9b
sha256:4ed936320c4c5863e022f1b1707b2c8ce
```

**How to read this output:** `docker image inspect` prints the image id `sha256:3c82...` (the digest that Docker uses to refer to the image), the repo digest (the same value, because the image was imported with an index), and `layers: 4`. The second command lists the four layer digests (cut to 40 characters). Each layer is a file in a registry, named `sha256:<64 characters>`; **a registry that stores by checksum stores each one once**, even if ten images share it. The real wire protocol with a stand-in registry is shown in [doc 18 section 3](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real).

**How Artifactory lays a Docker repository out (JFrog help pages, not run here).** The JFrog help articles on the `_uploads` folder (https://jfrog.com/help/r/artifactory-what-is-the-uploads-folder-under-artifactory-docker-repositories) and on the "unknown blob" error (https://jfrog.com/help/r/artifactory-how-to-debug-unknown-blob-when-pulling-from-a-local-docker-repository) describe it this way: under the repository folder there is a folder per image name, in it one folder per tag holding `manifest.json` (and `list.manifest.json` for a multi-platform image), and next to the tags the layer files named `sha256__<digest>`. A folder `_uploads` holds layers that are still being uploaded: Docker pushes the layers first, then the manifest, and only when the manifest arrives can Artifactory know where each layer belongs and move it. The "unknown blob" error means a manifest names a layer that is missing in that repository. This is the picture to hold: **a tag is a small file that points at layer files**. [section 5](#5-build-info-properties-promotion-and-retention) uses it for promotion.

**7. Choosing a type: a short rule.** Use the type the client speaks; use **generic** only for files with no package manager (a zip of the OpenAPI spec, a data file). Do not put a wheel in a generic repository to "save setup": `pip` cannot read a generic repository, and the repository cannot generate the index page.

### Connecting back

Simple version: each package type is a counter with its own form. Real-life example: the post office with one safe. Technical part: the forms are the layouts and URL shapes in the table: the PyPI `simple/` page with `#sha256=`, the Maven path and `.sha1` files, the generic `PUT` and checksum headers, the Docker manifest and digest-named layers; the safe is the checksum store, where the same bytes appeared twice in `generic.txt` but lived once. Each stand-in was labelled with what it lacks. Next: [section 5](#5-build-info-properties-promotion-and-retention) adds the facts kept **about** each file.

---

## 5. Build info, properties, promotion and retention

### Simple version

Artifactory keeps three kinds of facts about a file besides the file: **properties** (small labels you attach, like `status=testing`), **build info** (which build made it, from which commit, from which inputs), and a **promotion** record (which stages it passed). **Promotion** moves a build from "tested" to "released" **without building it again**. **Retention** deletes old things so the disk does not fill up.

### Real-life example

A parcel in a warehouse. The parcel (the file) is never opened. A sticky label on it says "checked by Maria" (a property). A paper in the folder says which factory line made it and with which parts (build info). The parcel moves from the "incoming" shelf to the "ready to ship" shelf after the check (promotion): it is the same parcel, only the shelf changed. Once a year, a clerk throws out the old unshipped parcels (retention), but the shelf space frees only when the bin is emptied (garbage collection).

### Real-world use case

Build 44 of `accounts-api` goes through the pipeline of [doc 16 section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line): tests, dev deploy, an approval. At the approval point the pipeline calls promotion: image `44-1dcebe6` is copied from `docker-local` to `docker-release-local`. Production pulls only from `docker-release-local`, so **only an image that passed the checks can be deployed to production**, and nobody can push a fresh untested image there ([section 6](17%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)). Six months later a cleanup policy deletes builds older than 90 days from `docker-local` but keeps everything in `docker-release-local`.

### Technical deep dive

**1. Properties: labels on files.** A **property** is a key with one or more values attached to a file or folder in a repository. Pipelines write them (`build.number=44`, `status=testing`, `git.sha=1dcebe6`), people write them, and policies read them (a cleanup rule can say "delete the packages that carry `status=testing`"). **Sample from the JFrog REST documentation (Set Item Properties, https://docs.jfrog.com/artifactory/reference/setitemproperties), not run here:**

```
PUT /artifactory/api/storage/pypi-local/accounts-utils/1.1.0/accounts_utils-1.1.0-py3-none-any.whl?properties=build.number=44;status=testing
```

with the answer `204 No Content`. **What each part does:** `PUT` writes; the path `api/storage/<repo key>/<file path>` addresses one file; after `?properties=` comes `key=value`, several pairs separated by `;`. The documentation lists `204` as success, `404` if the file does not exist, and `403` if the user lacks the **annotate** permission ([section 6](17%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)). The path is mine; the shape is the documented one.

**2. Build info: the record of a build.** A **build** in Artifactory is a record with a **name** and a **number** (the series uses the Jenkins job name `accounts-api-pipeline` and the Jenkins `BUILD_NUMBER`). The record, **build info**, is a JSON document (the JFrog page "About Build Info", https://docs.jfrog.com/integrations/docs/about-build-info, calls it the metadata record that identifies a run and lists its modules, artifacts and dependencies). The fields the documentation (the Build Upload API page, https://docs.jfrog.com/integrations/reference/uploadBuild, and the open-source `build-info-go` schema) lists:

| field | meaning |
|---|---|
| `name`, `number` | the build's identity: job name and run number |
| `started` | start time, in the form `yyyy-MM-dd'T'HH:mm:ss.SSSZ` |
| `url` | link back to the CI run (the Jenkins build page) |
| `vcs` | commit: revision, repository URL, branch |
| `modules[]` | the things the build made: an `id` (for Docker `accounts-api:44-1dcebe6`, for PyPI `accounts-utils:1.1.0`), a `type`, and its `artifacts[]` and `dependencies[]` |
| `modules[].artifacts[]` | each file with `sha1`, `md5` (and `sha256`) and name |
| `properties` | the environment variables the CI run chose to record |

The Build Upload page states a rule worth remembering: **every artifact listed in a build must already exist in Artifactory with matching SHA1 and MD5 checksums**. That is why `docker push` (or `twine upload`) comes first and `build-publish` after, in the pipeline of [doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion). There, doc 18 builds a real build-info document from the real layers and the real wheel of the stand-in runs, and labels it "built by script, **not** by Artifactory".

**3. Promotion: change the status, keep the bytes.** The JFrog documentation of Build Promotion (https://docs.jfrog.com/artifactory/reference/promoteBuild) says it changes a build's status and can **move or copy** the build's artifacts (and optionally dependencies) to a target repository, and set properties on them; a privileged user is needed. The same page says the target can be a virtual repository (from version 5.7) and that any evidence attached to the build is deleted after the promotion. The REST call, from the JFrog knowledge-base article "How do I promote a build using the REST-API?" (https://jfrog.com/knowledge-base/how-do-i-promote-a-build-using-the-rest-api/), **sample, not run here**:

```
curl -u user:password -H "Content-type:application/json" --data-binary @promote.json -X POST "http://server:port/artifactory/api/build/promote/buildName/buildNumber"
```

```
{
  "status": "released",
  "ciUser": "admin",
  "dryRun": false,
  "targetRepo": "docker-release-local",
  "copy": true,
  "artifacts": true,
  "dependencies": false
}
```

**What each part does:** the first line is a `POST` to `api/build/promote/<build name>/<build number>` with the JSON file as body. In the JSON: `status` is the label stored in the build's history (the article's example value is `released`); `ciUser` records who triggered it from the CI system; `dryRun: true` would only simulate; `targetRepo` is where the contents go; `copy: true` copies and leaves the source in place, `false` moves; `artifacts` and `dependencies` choose what is included (the documentation says all artifacts are included by default and dependencies are not). The article's own example has `"targetRepo": "ext-snapshot-local"`, `"copy": false`, `"dependencies": true`, and a `scopes` list; the values above are my version for the series' repositories. For Docker there is also a direct call (JFrog REST, "Promote Docker Image", https://docs.jfrog.com/integrations/reference/promotedockerimage): `POST /artifactory/api/docker/<repoKey>/v2/promote` with `targetRepo`, `dockerRepository` (the image name) and an optional `copy`. Doc 18 uses the CLI form, `jf rt build-promote`.

![Promotion: the same bytes, a different shelf](../diagrams/doc17_promotion.png)

**How to read this diagram:** the top row reads left to right. Jenkins (blue) pushes build 44 to `docker-local` (amber), the testing shelf. The tests and the approval (blue) pass. Promotion (green arrow) then makes the same image visible in `docker-release-local` (green), the release shelf. The two lower arrows are the point: both shelves point to the **same blob** in the filestore (grey, sha256 3c82..., stored once), so promotion costs one database row, not a copy of 50 MB. The red dashed box at the bottom left says what promotion replaces: building again for production would give new bytes, while promotion keeps the image in production identical to the image that was tested.

**Why promotion is cheap: checksum storage.** The JFrog page on checksum-based storage (https://docs.jfrog.com/installation/docs/checksum-based-storage) says copy, move and delete are implemented mainly as database operations, not file operations. The stand-in showed the same effect with the checksum deploy in [section 4](#4-package-types-docker-pypi-maven-and-generic) point 5: `backup/other-copy.bin` was created from a checksum and **no bytes were sent**. The Docker stand-in of [doc 18 section 3](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real) shows it for images: pushing the same image to a second repository prints `Layer already exists` for every layer.

**4. Retention and cleanup: deleting rows first, files later.** Two different things happen, and mixing them up causes surprises. **Retention** (or cleanup policy) decides **which artifacts to remove**. **Garbage collection** decides **which stored bytes nobody points at any more** and frees the disk. The JFrog page on managing disk space (https://docs.jfrog.com/administration/docs/managing-disk-space-usage) says that when a user deletes a file, what is deleted is the reference in the database, and the physical file goes away when garbage collection runs; the garbage collection guide (https://jfrog.com/help/r/artifactory-artifactory-garbage-collection) says it compares the artifacts table with the binaries table to find binaries without an artifact. A stand-in with the same two steps, 55 lines, run for real:

```
 1  """stand-in for retention and garbage collection: delete the rows first, free the disk later."""
 2  import hashlib, os, sqlite3, sys
 3
 4  STORE = sys.argv[1]                                  # the "filestore" folder
 5  db = sqlite3.connect(os.path.join(STORE, "paths.db"))
 6  db.execute("create table if not exists paths (repo_path text primary key, sha1 text, version int)")
 7
 8
 9  def blob(sha1):
10      return os.path.join(STORE, sha1[:2], sha1)
11
12
13  def deploy(version, data):
14      sha1 = hashlib.sha1(data).hexdigest()
15      os.makedirs(os.path.dirname(blob(sha1)), exist_ok=True)
16      open(blob(sha1), "wb").write(data)
17      db.execute("insert or replace into paths values (?, ?, ?)",
18                 (f"docker-local/accounts-api/{version}/manifest.json", sha1, version))
19      db.commit()
20
21
22  def blobs_on_disk():
23      return sorted(f[:8] for d in os.listdir(STORE) if os.path.isdir(os.path.join(STORE, d))
24                    for f in os.listdir(os.path.join(STORE, d)))
25
26
27  def retention(keep_last):                            # remove the rows of old versions, never the files
28      old = db.execute("select repo_path from paths order by version desc limit -1 offset ?", (keep_last,)).fetchall()
29      for (p,) in old:
30          db.execute("delete from paths where repo_path = ?", (p,))
31          print("  retention removed row", p)
32      db.commit()
33
34
35  def garbage_collect():                               # remove files that no row points to
36      used = {r[0] for r in db.execute("select sha1 from paths")}
37      for d in os.listdir(STORE):
38          if os.path.isdir(os.path.join(STORE, d)):
39              for f in os.listdir(os.path.join(STORE, d)):
40                  if f not in used:
41                      os.remove(os.path.join(STORE, d, f))
42                      print("  gc removed file", f[:8])
43
44
45  for v in range(1, 6):
46      deploy(v, f"image bytes of build {v}\n".encode())
47  deploy(6, b"image bytes of build 1\n")               # build 6 has the same bytes as build 1
48  print("rows:", db.execute("select count(*) from paths").fetchone()[0], " files:", len(blobs_on_disk()))
49  print("retention, keep the last 3 versions:")
50  retention(3)
51  print("rows:", db.execute("select count(*) from paths").fetchone()[0], " files:", len(blobs_on_disk()), "(rows gone, disk not freed)")
52  print("garbage collection:")
53  garbage_collect()
54  print("rows:", db.execute("select count(*) from paths").fetchone()[0], " files:", len(blobs_on_disk()))
```

**What each line does:** lines 5 and 6 open a small database with a table of `repo_path`, `sha1` and `version`. `blob()` (line 9) gives the file path for a checksum. `deploy()` (line 13) writes the bytes and a row. `retention(keep_last)` (line 27) selects every row **except the newest `keep_last`** (`limit -1 offset ?` means "skip N, take the rest") and deletes **only the rows**. `garbage_collect()` (line 35) lists the checksums still in use and deletes every file whose name is not among them. Lines 45 to 47 deploy six builds: builds 1 to 5 have different bytes, and **build 6 has the same bytes as build 1**. Lines 48 to 54 print the counts before and after each step.

```
$ python3 /home/claude/work/series/docs/17/files/retention_demo.py /tmp/d17-work/ret
rows: 6  files: 5
retention, keep the last 3 versions:
  retention removed row docker-local/accounts-api/3/manifest.json
  retention removed row docker-local/accounts-api/2/manifest.json
  retention removed row docker-local/accounts-api/1/manifest.json
rows: 3  files: 5 (rows gone, disk not freed)
garbage collection:
  gc removed file 57c1a178
  gc removed file 3742bb75
rows: 3  files: 3
```

**How to read this output:** after six deploys there are six rows but **five** files, because builds 1 and 6 share one file (checksum storage again). Retention with `keep_last=3` removes the rows of builds 3, 2 and 1. Right after it the rows are 3 and the files are **still 5**: the disk was not freed. Garbage collection removes **two** files (`57c1a178` and `3742bb75`, the bytes of builds 2 and 3), and three remain. The file of build 1 was **not** removed: build 6 still points to it. This is the whole subject in one run: a retention rule that deletes many paths may free little space if other paths share the bytes, and a "deleted" file costs disk until the garbage collector runs.

Artifactory's real knobs, **samples from the JFrog documentation, not run here**. For builds, the CLI command `jf rt build-discard` (page https://docs.jfrog.com/artifactory/docs/build-integration) with the options `--max-builds`, `--max-days`, `--exclude-builds` and `--delete-artifacts`:

```
jf rt bdi accounts-api-pipeline --max-builds=10
jf rt bdi accounts-api-pipeline --max-days 7 --exclude-builds "b20,b21"
```

**What each line does:** the first keeps the newest 10 builds of that build name and removes the build-info records of the older ones; the second removes records older than 7 days but keeps builds 20 and 21. The page says at least one of `--max-builds` or `--max-days` is needed (without one, the call succeeds and removes nothing) and that `--delete-artifacts` makes the files go too, and its default is false. For packages, the Cleanup Policy REST API (page https://docs.jfrog.com/administration/reference/createPackageCleanupPolicy, available from Artifactory 7.98.2) takes a JSON policy; the page's own example, shortened, is:

```
POST /artifactory/api/cleanup/packages/policies/old-npm-cleanup
{
  "key": "old-npm-cleanup",
  "itemType": "package",
  "enabled": false,
  "skipTrashcan": false,
  "searchCriteria": {
    "packageTypes": ["npm"],
    "repos": ["npm-local"],
    "includedPackages": ["**"],
    "lastDownloadedBeforeInDays": 180,
    "keepLastNVersions": 3
  }
}
```

**What each line does:** `key` names the policy. `enabled` must be false or omitted when creating (the page says a true value makes the call fail), and the policy is enabled afterwards. `skipTrashcan: false` means deleted packages go to the Trash Can first (not removed at once), which is the safe default; `true` deletes permanently. `searchCriteria` is the filter: the package type, the repositories, which package names (`**` is all), `lastDownloadedBeforeInDays: 180` (not downloaded for 180 days) and `keepLastNVersions: 3` (always keep the 3 newest, which is the same idea as `keep_last` in the stand-in). The page says the package `itemType` values are not listed there, so `package` is the value its own example uses. For the series, a sensible policy is the one in the use case: `docker-local` keeps 30 days, `docker-release-local` is never cleaned.

**5. A last caution on Docker tags.** A cleanup that deletes a tag but not the layers leaves "orphan" layers that garbage collection removes later; a cleanup that deletes by "not downloaded since" can delete a tag that production still runs but never re-pulls. The JFrog cleanup page (https://docs.jfrog.com/administration/docs/cleanup-policies) warns against mixing conflicting criteria on the same Docker repository. In practice: clean only the **testing** repository (`docker-local`), never the release repository, and put a long-lived image (a base image that production runs for months) in the release repository **by promotion**, so the rule does not touch it.

### Connecting back

Simple version: labels, a record of the build, a status move, and a throw-away rule. Real-life example: the sticky label, the folder paper, the shelf change, and the bin that is emptied later. Technical part: properties are `key=value` pairs set with `PUT api/storage`; build info is the JSON of [doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion); promotion is `POST api/build/promote` with `targetRepo` and `copy`, cheap because bytes are shared (the `other-copy.bin` run); retention removes rows and garbage collection removes files (the retention run, with build 1 kept alive by build 6). Next: [part 3](17%20artifactory%20fundamentals_3.md) covers who may do any of this (users, permissions and tokens), the scanner Xray, and how Artifactory is kept running on several machines.
