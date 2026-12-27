# 17 — Artifact repositories and JFrog Artifactory, part 3 of 4: who may do what, scanning, and keeping it running

Part 2 ([part 2](17%20artifactory%20fundamentals_2.md)) covered what is stored and the facts kept about it. This part covers three questions an interviewer asks next. **Who may read, write or delete?** ([section 6](#6-users-groups-permissions-and-access-tokens): users, groups, permission targets, access tokens, and why API keys are going away.) **What if a stored package has a known security hole?** ([section 7](#7-where-xray-fits): where the scanner Xray fits, with a real scanner of a different make run as a stand-in.) **What if the server dies, or the team is on two continents?** ([section 8](#8-high-availability-replication-and-where-the-files-really-live): nodes, database, filestore, replication, and a real run that shows why nodes need a shared database and not only a shared disk.)

**Common questions about this part, and where each one is answered:**

- What is a permission target, and which actions exist? → [section 6](#6-users-groups-permissions-and-access-tokens)
- Who should be allowed to push, to promote, to delete, to pull in the cluster? → [section 6](#6-users-groups-permissions-and-access-tokens)
- What is an access token, and what replaces an API key? → [section 6](#6-users-groups-permissions-and-access-tokens)
- What does Xray do and what is a watch, a policy and a violation? → [section 7](#7-where-xray-fits)
- Can Xray stop a download? → [section 7](#7-where-xray-fits)
- What is the difference between high availability, replication and federation? → [section 8](#8-high-availability-replication-and-where-the-files-really-live)
- Where do the files really live, and what must be backed up? → [section 8](#8-high-availability-replication-and-where-the-files-really-live)

---

## 6. Users, groups, permissions and access tokens

### Simple version

Artifactory decides **who** you are (a user, a group, or a token) and then **what you may do** to **which repositories and paths** (read, write, annotate, delete, manage). The rulebook is a list of **permission targets**. A good setup gives each person or robot only what its job needs: Jenkins may push, developers may only read, the Kubernetes cluster may only pull from the release shelf, and nobody except an administrator may delete.

### Real-life example

A building with key cards. The delivery person's card opens the loading door and the goods-in room, and nothing else. The shop assistant's card opens the shop floor. The manager's card opens everything. Nobody has a card that opens "the safe" except the owner. The card does not say who you are; the building's list says which doors that card opens.

### Real-world use case

The Accounts API pipeline logs in as the **robot user** `jenkins-bot`. If that password leaks, the attacker can push new images to `docker-local`, and cannot delete anything, and cannot touch `docker-release-local` except through promotion. The cluster's pull secret ([doc 13 section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)) belongs to a different robot, `k8s-puller`, that can only read the release shelf: if it leaks, the attacker can download images and change nothing.

### Technical deep dive

**1. Identity: users, groups, and tokens.** A **user** is an account (a person or a robot). A **group** is a named set of users, so rules can say "all developers". A **token** is a credential for a user or group that can have an expiry and a limited scope, and that can be revoked without changing the user's password. The JFrog access-token page (https://docs.jfrog.com/administration/docs/access-tokens) says tokens are scoped: access to the REST API is always given, and the **scope** can add group memberships; a token has a subject (whose identity it carries), an audience (which service accepts it) and an expiry. The series uses three made-up groups and four made-up users:

| name | kind | what it stands for | rights (below) |
|---|---|---|---|
| `ci-deployers` | group | the CI robots | read, write, annotate on the testing repositories and on the release repository |
| `developers` | group | the people | read |
| `runtime-pullers` | group | machines that run the software | read on the release repository only |
| `jenkins-bot` | user in `ci-deployers` | the Jenkins login (credential id `registry-creds`, [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) | as its group |
| `ani` | user in `developers` | a developer | as his group |
| `k8s-puller` | user in `runtime-pullers` | the login inside the pull secret `artifactory-pull` | as its group |
| `admin` | user, administrator | the owner of the server | everything |

**2. The permission target: repositories, path patterns, actions.** In Artifactory a **permission target** names a set of repositories, optional path patterns inside them, and, per user and per group, the **actions** allowed. The JFrog REST page "Security Configuration JSON" (https://jfrog.com/help/r/jfrog-rest-apis/security-configuration-json) shows the shape, and the Create Permission page (https://docs.jfrog.com/administration/reference/createpermission) lists the action names: `read`, `write`, `annotate`, `delete`, `manage`, `managedXrayMeta`, `distribute`. Read them as: **read** downloads; **write** deploys a new file; **annotate** sets properties ([section 5](17%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 1); **delete** deletes **and overwrites**; **manage** edits the permission target itself. A **sample, not run here**, in the shape of the documented permission target, with the series' names (the documented example is named `java-developers` with other repositories):

```
PUT /artifactory/api/v2/security/permissions/accounts-release
Content-Type: application/json

{
  "name": "accounts-release",
  "repo": {
    "include-patterns": ["accounts-api/**"],
    "exclude-patterns": ["**/latest/**"],
    "repositories": ["docker-release-local"],
    "actions": {
      "users": {},
      "groups": {
        "ci-deployers": ["read", "write", "annotate"],
        "runtime-pullers": ["read"],
        "developers": ["read"]
      }
    }
  }
}
```

**What each part does:** `PUT .../v2/security/permissions/<name>` creates or replaces the target named in the path (the page says it needs an administrator and Artifactory Pro). `include-patterns` and `exclude-patterns` are path filters inside the repository (`**` crosses folders): this target applies only to `accounts-api/...` and never to a path that has a `latest` folder, which is the series' rule of "no `latest` tag" ([doc 16 section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install)). `repositories` lists the repositories it covers. Under `actions`, `users` and `groups` map a name to the list of allowed actions. Nothing here lists `delete`, so nobody but an administrator can delete or overwrite in this repository: that is the immutability of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) point 5 as a rule. The JFrog documentation notes that this REST interface is being replaced by the Access API (`/access/api/v2/permissions`, deprecations page, https://docs.jfrog.com/integrations/docs/deprecated-jfrog-apis); that newer call uses a different JSON shape (`resources.artifact.actions` and `targets` with `include_patterns`) and capital-letter action names such as `READ`. The idea is the same.

![Permission targets: users and groups, repositories, actions](../diagrams/doc17_permissions.png)

**How to read this diagram:** each row is one permission target. In the left box (blue) are the groups and the actions they get. In the middle box (purple) is the permission target. In the right box is the set of repositories it covers (amber for the testing shelf and the caches, green for the release shelf). Row 1, `accounts-ci`: `ci-deployers` have `read, write, annotate` and `developers` have `read` on `docker-local`, `pypi-local` and `generic-local`. Row 2, `accounts-release`: the same CI group may write, while `runtime-pullers` and `developers` only read, and only paths under `accounts-api/**` and never `**/latest/**`. Row 3, `accounts-caches`: everyone only reads `docker-remote` and `pypi-remote`. The red note at the bottom says that no group has `delete`: only the administrator, who is outside the targets, can delete or overwrite.

**3. The model, run for real as a stand-in.** The rules are easier to learn by asking questions of them. `perm_eval.py` below applies the documented model (target, repositories, path patterns, actions per user and group) to a list of questions. It is a **stand-in**: it imitates the documented JSON shape and my reading of how targets combine, it is not Artifactory's code, and I did not check every corner of the real evaluation (for example how a virtual repository is checked is **not** modelled; the model lists only local and remote repositories). First the data, as one JSON file with the made-up users and the three targets:

```
 1  {
 2    "users": {
 3      "jenkins-bot": ["ci-deployers"],
 4      "ani": ["developers"],
 5      "k8s-puller": ["runtime-pullers"],
 6      "admin": []
 7    },
 8    "admins": ["admin"],
 9    "targets": [
10      {
11        "name": "accounts-ci",
12        "repo": {
13          "include-patterns": ["**"],
14          "exclude-patterns": [],
15          "repositories": ["docker-local", "pypi-local", "generic-local"],
16          "actions": {
17            "users": {},
18            "groups": {"ci-deployers": ["read", "write", "annotate"], "developers": ["read"]}
19          }
20        }
21      },
22      {
23        "name": "accounts-release",
24        "repo": {
25          "include-patterns": ["accounts-api/**"],
26          "exclude-patterns": ["**/latest/**"],
27          "repositories": ["docker-release-local"],
28          "actions": {
29            "users": {},
30            "groups": {"ci-deployers": ["read", "write", "annotate"], "runtime-pullers": ["read"], "developers": ["read"]}
31          }
32        }
33      },
34      {
35        "name": "accounts-caches",
36        "repo": {
37          "include-patterns": ["**"],
38          "exclude-patterns": [],
39          "repositories": ["docker-remote", "pypi-remote"],
40          "actions": {
41            "users": {},
42            "groups": {"ci-deployers": ["read"], "developers": ["read"], "runtime-pullers": ["read"]}
43          }
44        }
45      }
46    ]
47  }
```

**What each part does:** `users` maps each user to its groups (`admin` has none and is listed in `admins`). Each entry of `targets` copies the documented shape: `repo.include-patterns`, `exclude-patterns`, `repositories`, `actions.users` and `actions.groups`. `accounts-ci` covers the three local repositories where the pipeline pushes; `accounts-release` is limited to `accounts-api/**` and excludes `**/latest/**`; `accounts-caches` gives read to the caches so a client resolving through them can read.

```
 1  """stand-in that applies the documented permission-target model: repositories, path patterns, actions per user and group.
 2  it imitates the documented shape of the json, it is not artifactory code."""
 3  import json, re, sys
 4
 5  CFG = json.load(open(sys.argv[1]))
 6
 7
 8  def pattern_to_regex(p):                         # ** crosses folders, * stays inside one folder
 9      out = ""
10      i = 0
11      while i < len(p):
12          if p[i:i + 2] == "**":
13              out += ".*"; i += 2
14          elif p[i] == "*":
15              out += "[^/]*"; i += 1
16          else:
17              out += re.escape(p[i]); i += 1
18      return re.compile("^" + out + "$")
19
20
21  def allowed(user, action, repo, path):
22      if user in CFG["admins"]:
23          return True, "admin"
24      groups = CFG["users"].get(user, [])
25      for t in CFG["targets"]:
26          r = t["repo"]
27          if repo not in r["repositories"]:
28              continue
29          if not any(pattern_to_regex(p).match(path) for p in r["include-patterns"]):
30              continue
31          if any(pattern_to_regex(p).match(path) for p in r["exclude-patterns"]):
32              return False, f"path excluded by target {t['name']}"
33          acts = set(r["actions"]["users"].get(user, []))
34          for g in groups:
35              acts |= set(r["actions"]["groups"].get(g, []))
36          if action in acts:
37              return True, f"target {t['name']}"
38      return False, "no target grants it"
39
40
41  CASES = [
42      ("jenkins-bot", "write", "docker-local", "accounts-api/44-1dcebe6/manifest.json"),
43      ("jenkins-bot", "delete", "docker-local", "accounts-api/44-1dcebe6/manifest.json"),
44      ("ani", "write", "docker-local", "accounts-api/44-1dcebe6/manifest.json"),
45      ("ani", "read", "docker-local", "accounts-api/44-1dcebe6/manifest.json"),
46      ("k8s-puller", "read", "docker-release-local", "accounts-api/44-1dcebe6/manifest.json"),
47      ("k8s-puller", "read", "docker-local", "accounts-api/44-1dcebe6/manifest.json"),
48      ("jenkins-bot", "write", "docker-release-local", "accounts-api/44-1dcebe6/manifest.json"),
49      ("jenkins-bot", "write", "docker-release-local", "accounts-api/latest/manifest.json"),
50      ("jenkins-bot", "write", "pypi-remote", "accounts-utils/1.1.0/accounts_utils-1.1.0-py3-none-any.whl"),
51      ("anonymous", "read", "docker-release-local", "accounts-api/44-1dcebe6/manifest.json"),
52      ("admin", "delete", "docker-local", "accounts-api/44-1dcebe6/manifest.json"),
53  ]
54  print(f"{'user':<12} {'action':<7} {'repository':<21} {'path':<52} result")
55  for u, a, repo, path in CASES:
56      ok, why = allowed(u, a, repo, path)
57      print(f"{u:<12} {a:<7} {repo:<21} {path[:50]:<52} {'ALLOW' if ok else 'DENY '} ({why})")
```

**What each line does:** line 5 loads the JSON. `pattern_to_regex` (line 8) turns an Ant-style path pattern into a regular expression: `**` matches across folders, `*` stays inside one folder. `allowed()` (line 21) answers one question: an administrator may do anything (line 22); otherwise it looks at every target whose repository list contains the repository, whose include pattern matches the path, and **returns "no" as soon as an exclude pattern matches** (the `latest` rule); it then collects the actions of the user and of the user's groups and says yes only if the asked action is among them. `CASES` (line 41) holds eleven questions, and the loop from line 55 prints one line each.

```
$ python3 /home/claude/work/series/docs/17/files/perm_eval.py /home/claude/work/series/docs/17/files/permissions.json
user         action  repository            path                                                 result
jenkins-bot  write   docker-local          accounts-api/44-1dcebe6/manifest.json                ALLOW (target accounts-ci)
jenkins-bot  delete  docker-local          accounts-api/44-1dcebe6/manifest.json                DENY  (no target grants it)
ani          write   docker-local          accounts-api/44-1dcebe6/manifest.json                DENY  (no target grants it)
ani          read    docker-local          accounts-api/44-1dcebe6/manifest.json                ALLOW (target accounts-ci)
k8s-puller   read    docker-release-local  accounts-api/44-1dcebe6/manifest.json                ALLOW (target accounts-release)
k8s-puller   read    docker-local          accounts-api/44-1dcebe6/manifest.json                DENY  (no target grants it)
jenkins-bot  write   docker-release-local  accounts-api/44-1dcebe6/manifest.json                ALLOW (target accounts-release)
jenkins-bot  write   docker-release-local  accounts-api/latest/manifest.json                    DENY  (path excluded by target accounts-release)
jenkins-bot  write   pypi-remote           accounts-utils/1.1.0/accounts_utils-1.1.0-py3-none   DENY  (no target grants it)
anonymous    read    docker-release-local  accounts-api/44-1dcebe6/manifest.json                DENY  (no target grants it)
admin        delete  docker-local          accounts-api/44-1dcebe6/manifest.json                ALLOW (admin)
```

**How to read this output:** each line is one question and its answer. (1) `jenkins-bot` may **write** a new manifest to `docker-local`: yes. (2) The same user may **delete** it: no, because no target grants `delete` to the group. (3) `ani` may not write, (4) may read. (5) `k8s-puller` may read the release shelf, (6) may not read the testing shelf. (7) `jenkins-bot` may write to `docker-release-local`: yes, **that is the permission promotion needs** ([section 5](17%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 3). (8) The same user writing a path under `latest/` is refused by the exclude pattern. (9) `jenkins-bot` may not deploy into a remote cache: a cache is filled by downloads, not by uploads. (10) An anonymous user is refused. (11) The administrator may delete. The point is that **every "no" has a reason you can print**, which is how an administrator debugs a `403` in real life.

**4. Access tokens.** Passwords are bad credentials for robots: they do not expire, they cannot be limited, and changing one breaks every machine that uses it. A token fixes the three problems. **Sample from the JFrog documentation, not run here** (Create Token, https://docs.jfrog.com/administration/reference/access-tokens): the call is `POST /access/api/v1/tokens`, which the page shows with a bearer token or with `login:password` credentials:

```
curl -H "Authorization: Bearer <valid access token>" -XPOST "http://localhost:8082/access/api/v1/tokens" -d "scope=applied-permissions/user"
```

and the answer, with the page's placeholders:

```
{
  "token_id": "<id>",
  "access_token": "<access-token>",
  "refresh_token": "<refresh-token>",
  "expires_in": "<seconds>",
  "scope": "applied-permissions/user",
  "token_type": "access_token"
}
```

**What each part does:** the request is a form `POST` (`-d "scope=..."`). The scope `applied-permissions/user` means "the same rights as the user who asks"; a scope of `applied-permissions/groups:<group>` limits the token to a group's rights (the page shows the group form, and says only administrators may set any scope, while ordinary users can create only user-scoped, "identity", tokens). In the answer, `access_token` is the secret text you use as a password (it is a JWT, a signed text that carries the subject and the expiry; the JFrog page says such tokens can be long); `expires_in` is the lifetime in seconds; `refresh_token` appears only for a refreshable token. The JFrog CLI has the same function as `jf atc` ("access-token-create").

**API keys are going away.** An older credential, the **API key**, was a long-lived secret per user. The JFrog documentation (https://docs.jfrog.com/user-management/docs/api-key) says JFrog recommends not using API keys and that from Artifactory 7.98 new API keys cannot be created; it names **identity tokens** and **reference tokens** as the replacement. The reasons given include: one key per user, not manageable by administrators, revoked for all clients at once. So the series uses made-up **tokens** wherever a password slot appears (`secret123` and `made-up-token-abc123` are test values only), and in an interview the safe answer to "how does Jenkins authenticate to Artifactory?" is "with a token of a robot user, stored as a Jenkins credential, not with a personal password or an API key".

**Where a token goes.** Docker: `docker login` takes the token as the password ([doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)). pip: the token goes in the URL or `.netrc` as the password ([doc 18 section 4](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#4-pip-through-a-virtual-pypi-repository-and-publishing-a-package)). Kubernetes: the same user and token go into the pull secret `artifactory-pull` ([doc 13 section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). All three were exercised against stand-in servers in doc 18 with made-up values; the same Basic-authentication header carries them.

**5. Least privilege as a checklist.** (a) One robot per job type, not one shared admin. (b) The robot that **pushes** cannot delete or overwrite. (c) The robot that **runs** (the cluster) can only read the release shelf. (d) Humans read; changes come through the pipeline. (e) Tokens expire and are rotated; a leaked token is revoked without touching others. (f) Anonymous access is off (the Docker documentation says anonymous access needs an explicit switch under Administration, Security, General, https://docs.jfrog.com/artifactory/docs/docker-repositories).

### Connecting back

Simple version: who you are, then what you may do to which repository. Real-life example: the key cards and the door list. Technical part: the key card is a token or a password for a user; the door list is the permission target (repositories, patterns, actions); the stand-in printed the reason for every yes and no, including the `latest` rule and the missing `delete` action that make the release shelf immutable. Next: [section 7](#7-where-xray-fits).

---

## 7. Where Xray fits

### Simple version

**Xray** is the part of the JFrog platform that **looks inside** the stored artifacts and compares what it finds with a list of known security problems. It does not store anything. You tell it which repositories and builds to watch (a **watch**), which problems matter (a **policy**), and what to do when it finds one (warn, fail a build, or **block the download**). A finding is a **violation**.

### Real-life example

A food inspector at the warehouse. The inspector does not make or ship goods. They open boxes, read the ingredients, and compare them with a list of recalled ingredients. A box with a recalled ingredient gets a red sticker; the rule may say "red-sticker boxes may not leave the building". The list of recalls is updated every day, so a box that was fine yesterday can get a sticker today without anyone touching it.

### Real-world use case

The pipeline pushes `accounts-api:44-1dcebe6`. Xray scans the layers, finds that one Python package in the image has a published vulnerability, and marks the image. A policy says "block the download of images with a critical finding": the Kubernetes pull of that image now fails, so the image cannot reach production even if someone tries to promote it. Next week a new vulnerability is published for a package already in a release image from last month; Xray re-checks what it already indexed and reports it, which a one-time scan in the pipeline could never do.

### Technical deep dive

**1. The pieces.** From the JFrog Xray documentation on watches (https://docs.jfrog.com/security/docs/watches-in-jfrog-xray): a **watch** is the scope (repositories, builds, release bundles, projects) to monitor, and **policies** assigned to it decide what counts as a violation (security, license compliance or operational risk). The documentation on continuous monitoring (https://docs.jfrog.com/security/docs/continuous-monitoring) says that when the vulnerability database gets new data, Xray finds which already-indexed artifacts are affected and updates their reports.

![Where Xray sits](../diagrams/doc17_xray.png)

**How to read this diagram:** Jenkins (blue, left) pushes to Artifactory (green, middle) and later pulls from it. Artifactory tells Xray (purple, right) about each **new artifact** (green arrow). Xray indexes it (opens the archive and lists the components inside, down to nested files) and compares the list with a vulnerability and license database (grey, top right, arrow pointing down into Xray). The red arrow coming back is the **violation**, and, if a policy says so, **block download**. The red box at the bottom, "what the client sees", shows the result: a blocked or forbidden error that does not name the policy. The grey italic note says no Xray ran here and the page is documentation.

**2. A real scanner, as a stand-in: `pip-audit`.** Xray is not available here. A scanner of a different make is, and doc 05 used it already ([doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report)). `pip-audit` is a free Python tool that takes a list of pinned packages and asks a public advisory service whether any of those versions has a known vulnerability. It does the same **kind of comparison** as Xray's security policy for Python packages; it does not index images or enforce anything. First the Accounts API's real `requirements.txt` ([doc 02 section 10](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)), then a deliberately old pin:

```
$ /tmp/d17-venv-audit/bin/pip-audit -r /home/claude/work/series/shared/accounts-ctx/requirements.txt --no-deps --disable-pip 2>&1 | tail -15; echo exit=${PIPESTATUS[0]}
WARNING:pip_audit._cli:--no-deps is supported, but users are encouraged to fully hash their pinned dependencies
WARNING:pip_audit._cli:Consider using a tool like `pip-compile`: https://pip-tools.readthedocs.io/en/latest/#using-hashes
No known vulnerabilities found
exit=0
$ cat /tmp/d17-work/aud/old-requirements.txt; /tmp/d17-venv-audit/bin/pip-audit -r /tmp/d17-work/aud/old-requirements.txt --no-deps --disable-pip 2>&1 | grep -v WARNING | cut -c1-150; echo exit=${PIPESTATUS[0]}
requests==2.19.0
Found 10 known vulnerabilities in 1 package
Name     Version ID              Fix Versions
-------- ------- --------------- ------------
requests 2.19.0  PYSEC-2018-28   2.20.0
requests 2.19.0  PYSEC-2018-28   2.20.0
requests 2.19.0  PYSEC-2023-74   2.31.0
requests 2.19.0  PYSEC-2023-74   2.31.0
requests 2.19.0  PYSEC-2026-1873 2.32.0
requests 2.19.0  PYSEC-2026-1872 2.32.4
requests 2.19.0  PYSEC-2026-2275 2.33.0
requests 2.19.0  PYSEC-2026-1873 2.32.0
requests 2.19.0  PYSEC-2026-1872 2.32.4
requests 2.19.0  PYSEC-2026-2275 2.33.0
exit=1
```

**How to read this output:** the first command scans the twelve pinned names of the Accounts API; the output says `No known vulnerabilities found` and the exit code is `0`. (The `WARNING` lines say the scan checked only the names listed, `--no-deps`, and that hashes would be stronger; [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report) point 2 scans the full set of 26 installed packages.) The second scan is of a one-line file that pins `requests==2.19.0`, a version from 2018. The output is a table of **name, version, advisory id, fixed-in version**: `PYSEC-2018-28` is fixed in `2.20.0`, and the later ids need `2.31.0`, `2.32.0`, `2.32.4` or `2.33.0`. The tool printed each row twice (I did not investigate why). The exit code is `1`, **the signal a pipeline stage uses to fail**. Notice what was demonstrated: a scanner turns "which package versions are inside" into "which advisories apply"; the **policy** (what to do) is a separate decision, and it is the part Xray adds as a configurable server feature.

**3. What Xray gives that a pipeline scanner does not.** (a) It scans **what is stored**, so it also sees artifacts nobody built through the pipeline. (b) It **re-checks** stored artifacts when new advisories arrive (the continuous-monitoring page). (c) It can **block the download** at the repository, so a clean pipeline is not the only gate. (d) It scans **builds** (the build info of [section 5](17%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 2 is the list of what to scan), and the JFrog CLI has `jf bs <build name> <build number>` for that (JFrog blog "Manage your Docker builds with JFrog CLI", https://jfrog.com/blog/manage-your-docker-builds-with-jfrog-cli-in-5-easy-steps/, which lists the five steps: configure, build, publish build info, scan, promote). The usual order is: **push, publish build info, scan the build, promote only if the scan passes**.

**4. What a blocked download looks like (sample from the JFrog documentation, not run here).** The page "Find why an artifact download is blocked" (https://docs.jfrog.com/security/docs/how-to-find-why-an-artifact-download-is-blocked) says the client (Maven, npm, pip, Docker) reports a blocked or forbidden download **without naming the policy**, and gives this check:

```
jf xr status libs-release-local/com/acme/foo-1.2.jar
```

```
Download Status:  BLOCKED
Reason:           one or more matched policies are configured to block downloads
```

**What each part does:** `jf xr status <repository>/<path>` asks Xray for the download status of one artifact (for a Docker image, the page says to use the same reference as for `docker pull`). `Download Status` is `BLOCKED` when a matched, non-ignored policy blocks downloads, `ALLOWED` when none does, `UNKNOWN` when scanning is unfinished or failed. After the status the command prints a violations table with the finding, the policy, the rule and the watch, so the person on call can find who made the rule. The path in the sample is the page's placeholder.

**5. Where to be careful.** A policy that blocks on every "high" finding stops releases the day a new advisory appears for a package nobody can upgrade quickly; the real answer is a **grace period** and an **ignore rule** with an expiry (both exist in the Xray documentation: the policy page mentions a grace period before blocking, and the watches page mentions ignore rules), decided by people. Also remember what a scanner cannot see: your own code's bugs, a secret baked into an image, a wrong permission. [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report) and [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) cover those from the Docker side.

### Connecting back

Simple version: an inspector who opens boxes and compares the contents with a recall list. Real-life example: the red sticker and the rule "red boxes may not leave". Technical part: the watch is the shelves the inspector visits, the policy is the recall list and the action, the violation is the sticker, and **block download** is the door that stays shut; `pip-audit` was the same comparison without the shelves, the rule and the door. Next: [section 8](#8-high-availability-replication-and-where-the-files-really-live).

---

## 8. High availability, replication and where the files really live

### Simple version

Artifactory is built from **three parts**: the program (the web server and the logic), a **database** (the table of names, checksums, properties, users) and a **filestore** (the bytes). One program on one machine is simple, and if the machine dies, everybody waits. **High availability** runs **two or more copies** of the program that share the same database and the same filestore, so one can fail and the others carry on. **Replication** is a different thing: it copies repositories to **another site**, so a team on another continent downloads from a nearby server.

### Real-life example

A bank branch. One teller (the program) can serve a customer only with the ledger (the database) and the vault (the filestore) in reach. High availability is four tellers in the same branch sharing the same ledger and vault: when one goes to lunch, the queue still moves. Replication is a second branch in another city with its own copy of the vault contents, so customers there do not telephone the first city for every banknote.

### Real-world use case

A company with Jenkins agents in two cities. The build agents in the second city pull base images and Python packages all day. Pulling 500 MB from a distant server for every build slows the pipeline and costs money, so the company runs a second Artifactory there and **replicates** the release repository to it; the agents pull locally. In the main city, Artifactory runs on three nodes behind a load balancer so a patch can be installed on one node at a time with no downtime.

### Technical deep dive

**1. Where the files really live.** Two places, and both must be backed up. The **filestore** holds the bytes, named by checksum (the folders `99/`, `07/` of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)). The **database** holds everything else: the path to checksum mapping, properties, build info, users, permission targets. The JFrog reference architecture page on storage (https://jfrog.com/reference-architecture/self-managed/deployment/considerations/storage/) says Artifactory manages binaries in a filestore and their metadata in a relational database, and that for the final storage it can use object storage (AWS S3, Google Cloud Storage, Azure Blob) as well as a file system. The filestore layout is set in a file named `binarystore.xml` (the page "Filestore Configuration", https://docs.jfrog.com/installation/docs/filestore-configuration-landing). Losing the database while keeping the filestore leaves a pile of unnamed files; losing the filestore while keeping the database leaves names with no bytes.

**2. High availability: what is shared.** From the JFrog HA pages (https://docs.jfrog.com/installation/docs/high-availability and https://docs.jfrog.com/installation/docs/ha-architecture): an HA cluster has **two or more nodes** on the same local network (three recommended for true HA), each running all the services; a **load balancer** in front sends clients to any node; the nodes share an **external database** (the page says the built-in Derby database cannot be used for HA) and a shared filestore or object storage; and it needs an Enterprise X or Enterprise+ license (self-hosted). A node joins by having the same database settings and the same master key. A page on sharding (https://docs.jfrog.com/installation/docs/configure-sharding-for-ha-cluster) describes templates such as `cluster-file-system`, where each node keeps its own local filestore and the cluster spreads copies between them.

![High availability and replication](../diagrams/doc17_ha_replication.png)

**How to read this diagram:** the top half is **high availability in one site**: a load balancer (blue, left) sends clients to three Artifactory nodes (green), and the nodes connect with grey arrows to one **database** (purple) and one **filestore or object store** (grey). Node 2 is red and marked down: the other two continue. The italic note says all nodes share one database and one filestore. The bottom half, "another site", is **replication across sites**: site A (green, left) and site B (grey, right) each have their own nodes, database and filestore, and an orange arrow labelled "push or pull replication, or a federated repository" joins them. Replication copies **repositories**, while high availability shares **everything** inside one site.

**3. A real run that shows what the shared database is for.** The stand-in repository of [section 4](17%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic) point 5 can be started twice on one shared folder, to play two "nodes". Node A takes an upload; node B is asked for the same file:

```
$ echo 'release notes v1' > /tmp/d17-work/notes.txt; curl -s -w '%{http_code}\n' -u deployer:made-up-pw-3 -X PUT --data-binary @/tmp/d17-work/notes.txt http://127.0.0.1:21704/generic-local/notes/release.txt
stored sha1=f14a377b05e967f97bd6ec1213e6d87e84dcec4e
201
$ curl -s -w '%{http_code}\n' http://127.0.0.1:21704/generic-local/notes/release.txt
release notes v1
200
$ curl -s -w '%{http_code}\n' http://127.0.0.1:21705/generic-local/notes/release.txt
not found
404
$ cd /tmp/d17-work/ha && find . -type f | sort && cat index.json; echo
./filestore/f1/f14a377b05e967f97bd6ec1213e6d87e84dcec4e
./index.json
{"/generic-local/notes/release.txt": "f14a377b05e967f97bd6ec1213e6d87e84dcec4e"}
$ curl -s -w '%{http_code}\n' http://127.0.0.1:21705/generic-local/notes/release.txt
release notes v1
200
```

**How to read this output:** (1) The upload to node A (port 21704) is stored: `201`. (2) A download from node A works: `200`. (3) A download from node B (port 21705), **which shares the same folder**, answers `404 not found`. (4) The shared folder has the blob and the `index.json`: the bytes are there, and the index file on disk already lists the path. Node B answered 404 because the stand-in keeps its path table **in memory**, loaded at start, so node B never saw A's new row. (5) After node B is restarted (it reloads `index.json`), the same download answers `200`. This is a fault of the **stand-in**, and that is the teaching point: **sharing a disk is not enough for two nodes; the path table has to be shared and kept current, and that is the job of the shared database in Artifactory**. A real cluster also needs care that two nodes do not write the same file at once; the JFrog HA documentation covers locking and the cluster's own coordination, and I did not run any of it.

**4. Replication and federation.** Replication copies the content of a repository to another instance. The JFrog page (https://docs.jfrog.com/artifactory/docs/repository-replication) describes **push replication** (a local repository sends its content to another Artifactory, scheduled or event-based) and **pull replication** (a remote repository fetches from a local repository of another instance), both checksum-aware: only files the target does not already have are transferred, which works because of the checksum storage of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail). **Federated repositories** (https://docs.jfrog.com/artifactory/docs/federated-repositories) are the newer multi-site model: a federated repository is a set of members on different instances that mirror each other, with the mirror mode (bidirectional, receiver or transmitter) set per member. The practical choice: replicate or federate the **release** repository to the sites that run the software; keep the **testing** repository where the builds happen.

| need | the tool | notes |
|---|---|---|
| survive a node failure in one site | high availability (nodes, shared database, shared filestore) | enterprise license; at least two nodes, three recommended |
| be close to users on another continent | push or pull replication, or federated repositories | copies repositories, checksum-aware |
| recover from losing a whole site | disaster recovery: a second site with replicated content and a restorable database | the JFrog installation docs have a page named Disaster Recovery, not read in detail |
| smaller risk on one machine | backups of the database and the filestore | both, taken together |

**5. Where Kubernetes and Docker fit.** The JFrog installation documentation has an Artifactory HA Helm chart, so Artifactory itself can run on Kubernetes (page "Artifactory High Availability" in the installation docs); the series does not do this: Artifactory is the **outside** service that the cluster of [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) pulls from. What the cluster needs from it is the pull secret `artifactory-pull` and a network path; if Artifactory is down, **running Pods keep running** (their images are already on the node), but new Pods and rescheduled Pods cannot pull ([doc 12 section 5](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) shows `ImagePullBackOff`). That is the practical reason HA matters to the people running the cluster.

### Connecting back

Simple version: a program, a database and a filestore; HA means several programs sharing the other two; replication copies to another site. Real-life example: four tellers in one branch against a second branch. Technical part: the two stand-in nodes on one folder made the point that a shared **table** is the missing piece, and the checksum storage of [section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) is what makes replication cheap (only unknown checksums travel). Next: [part 4](17%20artifactory%20fundamentals_4.md) compares Artifactory with its neighbours and collects the interview questions.
