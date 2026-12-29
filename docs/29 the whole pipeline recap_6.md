# 29 — The whole pipeline recapped, with interview questions across all five tools, part 6 of 6: what was run for this doc, and how to practise

Parts 3 to 5 held the question bank ([part 3](29%20the%20whole%20pipeline%20recap_3.md), [part 4](29%20the%20whole%20pipeline%20recap_4.md), [part 5](29%20the%20whole%20pipeline%20recap_5.md)). This last part says exactly what was run for this doc and what was only taken over from [docs 01](01%20docker%20fundamentals_1.md) to [27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) ([section 11](#11-how-the-output-in-this-doc-was-actually-captured)), and then closes the series with the cross-tool interview questions, a speaking guide for the difference between "I ran it" and "I read it", the practice file and a way to use the doc in the days before an interview ([section 12](#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation)).

**Common questions about this part, and where each one is answered:**

- Which commands were run for this doc, and what did they print? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- Which parts of the answers rest on real runs, and which on stand-ins or documentation? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What is not proven anywhere in the series? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- Which interview questions cross all five tools? → [section 12](#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation)
- What do I say when I have not run the real Jenkins, Artifactory or cluster? → [section 12](#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation)
- What are the eight practice questions, and how do I use the doc in the last week? → [section 12](#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation)

---

## 11. How the output in this doc was actually captured

### Simple version

This doc mostly **points** at other docs, so most of what it says was run in those docs, not here. For this doc only a few things were run: counting commands over the doc's own text, a check of the index numbers, a check that the links and the style rules hold, and the eight practice questions. Every one of those commands is printed below exactly as it was run, with what it printed. Everything else is labelled by the kind of evidence it had in its own doc: **real**, **stand-in**, **sample** or **not run**.

### Real-life example

A summary chapter at the end of a lab course. The chapter does not repeat the experiments; it says "experiment 3 was done with the real equipment, experiment 7 with a model, experiment 9 is quoted from the supplier's manual". The only new work in the chapter is the table of contents and the checks that the page numbers are right, and those are what the lab report would show as the chapter's own measurements.

### Real-world use case

A reviewer asks "which claims in the recap can I trust, and which must I re-check on a real system?" The answer is the per-tool table below: Docker and the Python parts were run; Jenkins, Artifactory, Kubernetes and Helm behaviour was not, and each of their docs says which of its statements are samples. A candidate who has read this section can answer the interview question "did you run it?" with the right level of detail.

### Technical deep dive

**1. What ran for this doc.** All commands were run in the workspace that built the docs, from the folder that holds the built docs (`devops/docs` on your machine, `out/devops/docs` in the workspace) unless a line says otherwise. The tools and versions are in the last output.

| what | command in this section | what it shows |
|---|---|---|
| questions per tool and lines per question | the first output | 73 questions, and every question has its plain, technical, link and follow-up lines |
| links into other docs | the second output | the number of links from this doc into each of [docs 01](01%20docker%20fundamentals_1.md) to [27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) |
| the numbers of the index | the third output | parts, sections and diagrams of each doc, the source of the table in [section 1](29%20the%20whole%20pipeline%20recap_1.md#1-what-doc-29-adds-and-where-it-lives-the-folder-after-doc-29) |
| style rules | the fourth output | no banned word, no `####`, no emoji |
| the practice file | the fifth output | the file passes `bash -n`, has 8 questions and runs to the end |
| the build and the link check | the sixth output | the link checker over [docs 03](03%20docker%20networking%20and%20volumes_1.md) to 29 and the file-coverage check |
| tools | the last output | versions of the tools used |

**2. Questions per tool.**

```
$ for p in Q M K J A; do printf "%s questions: " $p; cat "29 the whole pipeline recap_"*.md | grep -c "^\*\*$p[0-9]*\. "; done
Q questions: 15
M questions: 14
K questions: 15
J questions: 14
A questions: 15
$ for f in "In plain words" "With the terms" "Taught in" "If they push" "Proof level"; do printf "%s lines: " "$f"; cat "29 the whole pipeline recap_"*.md | grep -c "^- $f:"; done
In plain words lines: 73
With the terms lines: 73
Taught in lines: 73
If they push lines: 73
Proof level lines: 44
```

**How to read this output:** the first command loops over five letters, one per tool (`Q` Docker, `M` microservices, `K` Kubernetes, `J` Jenkins, `A` Artifactory), and counts the lines of the doc that start with a bold question number of that letter: 15, 14, 15, 14 and 15, which is 73 in all and within the 12 to 15 per tool that this doc promised. The second command counts the lines that begin with each of the five labels. 73 questions have 73 plain-words lines, 73 technical lines, 73 "taught in" links and 73 follow-up lines, so no question is missing a part. The 44 "proof level" lines are the questions of the three tools that were not installed (Kubernetes 15, Jenkins 14, Artifactory 15): 44 and not 73 on purpose, because the Docker and microservices answers were run for real and say so in the section's first point.

**3. Links into the other docs.**

```
$ for n in 01 02 03 04 05 07 08 10 12 14 16 18 19 21 22 24 26 27; do printf "links into doc %s: " $n; cat "29 the whole pipeline recap_"*.md | grep -o "(${n}%20[^)]*)" | wc -l; done
links into doc 01: 29
links into doc 02: 23
links into doc 03: 20
links into doc 04: 12
links into doc 05: 41
links into doc 07: 32
links into doc 08: 49
links into doc 10: 17
links into doc 12: 35
links into doc 14: 24
links into doc 16: 21
links into doc 18: 26
links into doc 19: 42
links into doc 21: 31
links into doc 22: 37
links into doc 24: 101
links into doc 26: 45
links into doc 27: 71
$ cat "29 the whole pipeline recap_"*.md | grep -o "](\(0[1-9]\|1[0-9]\|2[0-7]\)%20[^)]*)" | sort -u | wc -l
175
```

**How to read this output:** the loop counts how many times this doc links into each earlier doc (a link into [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) looks like `(24%20jenkins...`). [Doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) has the most because the pipeline is the thread of the recap; [docs 01](01%20docker%20fundamentals_1.md) to [22](22%20the%20jenkinsfile_1.md) and 26 to 27 are each linked at least ten times. The last line counts the **distinct** links into [docs 01](01%20docker%20fundamentals_1.md) to [27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md): 175 different places in the series are pointed at, which is the "every answer links to the exact section" promise in numbers. The link checker in the sixth output confirms that every one of these links points to a file and a heading that exist.

**4. The numbers of the index.**

```
$ for n in 01 02 03 04 05 07 08 10 12 14 16 18 19 21 22 24 26 27; do echo "$n parts=$(ls "$n "*_*.md | wc -l) sections=$(cat "$n "*_*.md | grep -c "^## ") diagrams=$(ls ../diagrams | grep -c "^doc$n")"; done
01 parts=3 sections=11 diagrams=5
02 parts=4 sections=12 diagrams=5
03 parts=5 sections=13 diagrams=7
04 parts=6 sections=14 diagrams=7
05 parts=4 sections=12 diagrams=7
07 parts=4 sections=13 diagrams=8
08 parts=5 sections=11 diagrams=6
10 parts=5 sections=13 diagrams=9
12 parts=6 sections=12 diagrams=10
14 parts=4 sections=12 diagrams=6
16 parts=5 sections=10 diagrams=6
18 parts=4 sections=12 diagrams=7
19 parts=6 sections=11 diagrams=6
21 parts=3 sections=10 diagrams=6
22 parts=5 sections=13 diagrams=7
24 parts=7 sections=14 diagrams=8
26 parts=4 sections=11 diagrams=9
27 parts=4 sections=8 diagrams=5
$ ls ../diagrams | grep -c "^doc29"; ls ../diagrams | grep -c "^doc\(0[1-9]\|1[0-9]\|2[0-7]\)"
4
124
```

**How to read this output:** each line gives one doc's parts (the files it is split into), sections (the `##` headings of the built files, including the `folder`, `captured` and `qa` sections) and diagrams. These are the numbers in the "parts" column of the table in [section 1](29%20the%20whole%20pipeline%20recap_1.md#1-what-doc-29-adds-and-where-it-lives-the-folder-after-doc-29). The last two lines: this doc has 4 diagrams, and [docs 01](01%20docker%20fundamentals_1.md) to [27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md) have 124 between them. The line counts of the docs are not repeated in the doc because they change when a doc is rebuilt.

**5. Style rules.**

```
$ cat "29 the whole pipeline recap_"*.md | grep -c -i -E "gen[u]inely|hon[e]stly|straight[f]orward"
0
$ cat "29 the whole pipeline recap_"*.md | grep -c "^####"
0
$ cat "29 the whole pipeline recap_"*.md | LC_ALL=C.UTF-8 grep -c -P "[\x{1F300}-\x{1FAFF}\x{2600}-\x{27BF}]"
0
```

**How to read this output:** each command counts the lines of this doc that break a rule, so `0` is the answer wanted. The first looks for the three banned words; each word is written with one letter in square brackets (`gen[u]inely`), which matches the same word but not the pattern's own text, so the command does not count itself when its output is pasted into this doc. The second for the deeper heading level that the format forbids, the third for emoji characters (it needs a UTF-8 locale, set in front of `grep`). A first build of this doc did contain one banned word; the checker found it, it was replaced, and this is the count after the fix.

**6. The practice file.**

```
$ bash -n "29 the whole pipeline recap.sh" && echo "syntax ok"
syntax ok
$ grep -c "^#[0-9]\. " "29 the whole pipeline recap.sh"; grep -c "^try_it_out" "29 the whole pipeline recap.sh"
8
28
$ bash "29 the whole pipeline recap.sh" > /dev/null 2>&1; echo "exit code of the whole file: $?"
exit code of the whole file: 0
```

**How to read this output:** `bash -n` reads the file and checks the syntax without running anything: `syntax ok`. The next command counts the question headings (8) and the `try_it_out` blocks (28, an average of three and a half per question). The last command **runs the whole file** with its output thrown away and prints the exit code: 0 means every command ran to the end. The file needs only `bash`, `git`, `openssl`, `python3` and `sha256sum`; it starts no Docker container, no Jenkins and no cluster, so no stand-in image was used for it.

**7. The build and the checks.**

```
$ python3 lib/checkall.py 03 04 05 07 08 10 12 14 16 18 19 21 22 24 26 27 29
files 83  links 4714  bad 0  pending(target doc not built yet) 0  warnings 0
$ python3 lib/cov.py
files 236 not fully in docs 0
```

**How to read this output:** these two commands were run from the root of the workspace and use two helper scripts that belong to the workspace (`lib/checkall.py` and `lib/cov.py`); they are build tools and are not part of the delivered folder. The first command checks [docs 03](03%20docker%20networking%20and%20volumes_1.md) to 29: that no placeholder is left, that every link points to an existing file and heading, that no banned word or `####` is present, and that every section of every manifest has its heading. `bad 0` and `pending 0` are the two numbers wanted: no broken link, and no link to a doc that is not written yet. The second command checks that every file that the docs ask the reader to create is printed in full inside the docs; this doc uses no such file, so it adds nothing to the list, and `0` means the whole series passes.

**8. The tools used for this doc.**

```
$ python3 --version; git --version; openssl version; bash --version | head -1; grep --version | head -1
Python 3.13.18
git version 2.43.0
OpenSSL 3.0.13 30 Jan 2024 (Library: OpenSSL 3.0.13 30 Jan 2024)
GNU bash, version 5.2.21(1)-release (x86_64-pc-linux-gnu)
grep (GNU grep) 3.11
```

**How to read this output:** the interpreter, version-control, TLS and shell tools behind the practice file and the counting commands. The practice file does not depend on these exact versions.

**9. What was only cross-referenced, and what kind of evidence it had.** This is the table that makes the rest of the doc honest. Each row points to the captured section of the docs that did the work.

| tool | what ran for real there | what stood in | what is a labelled sample or not run | captured section |
|---|---|---|---|---|
| Docker | every `docker` command of [docs 01](01%20docker%20fundamentals_1.md) to [05](05%20docker%20security%20and%20production_1.md) on Docker 29.10.2: builds, networks, volumes, Compose, hardening flags, health checks, limits | the base images `pybase:2` (for `python:3.13-slim`) and `pgbase:1` (for `postgres:16`) | the real-base Dockerfiles are written and explained, not built; Trivy output is a sample | [doc 01 section 10](01%20docker%20fundamentals_3.md#10-how-the-output-in-this-doc-was-actually-captured), [doc 02 section 11](02%20dockerfiles%20and%20images_4.md#11-how-the-output-in-this-doc-was-actually-captured), [doc 03 section 12](03%20docker%20networking%20and%20volumes_5.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 04 section 13](04%20docker%20compose_6.md#13-how-the-output-in-this-doc-was-actually-captured), [doc 05 section 11](05%20docker%20security%20and%20production_4.md#11-how-the-output-in-this-doc-was-actually-captured) |
| Microservices | the Python services, the gateway, the failure, correlation and saga runs of [docs 07](07%20microservices%20fundamentals_1.md) and [08](08%20microservices%20in%20practice_1.md), as processes and with Compose | SQLite databases in place of PostgreSQL per service | no broker, no API gateway product, no Prometheus or tracing system, no Kubernetes | [doc 07 section 12](07%20microservices%20fundamentals_4.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 08 section 10](08%20microservices%20in%20practice_5.md#10-how-the-output-in-this-doc-was-actually-captured) |
| Kubernetes | offline validation of every manifest against 1.34 and 1.37 (`--strict`), Python client models, small programs reading the real files, Docker imitations of a Pod, probes, limits and the schema Job | teaching simulations (reconciliation loop, rolling update, HPA, kube-proxy, RBAC, network policy, a hand-made chart renderer) | every `kubectl` and `helm` output is a sample with its source; no cluster, no kubectl, no Helm | [doc 10 section 12](10%20kubernetes%20fundamentals_5.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 12 section 11](12%20pods%20and%20deployments_6.md#11-how-the-output-in-this-doc-was-actually-captured), [doc 14 section 11](14%20services%20and%20ingress_4.md#11-how-the-output-in-this-doc-was-actually-captured), [doc 16 section 9](16%20config%20secrets%20and%20storage_5.md#9-how-the-output-in-this-doc-was-actually-captured), [doc 18 section 11](18%20kubectl%20and%20troubleshooting_4.md#11-how-the-output-in-this-doc-was-actually-captured), [doc 19 section 10](19%20kubernetes%20for%20the%20fastapi%20app_6.md#10-how-the-output-in-this-doc-was-actually-captured) |
| Jenkins | git, pip, `ruff`, pytest against PostgreSQL, `docker build` and the smoke test, the webhook signature check, the Groovy compile check | the [doc 22](22%20the%20jenkinsfile_1.md) mini runner for Jenkins, a fake Jenkins for the trigger, a stub `kubectl`, a bare git repository for GitHub | a real Jenkins (`withCredentials`, `input`, `when`, `junit`, plugins, queue), a GitHub delivery, Slack and mail | [doc 21 section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured), [doc 22 section 12](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured) |
| Artifactory | the Docker client (login, tag, push, pull), pip and twine, checksum, storage, retention and permission experiments, a devpi mirror, a dependency-confusion demo | a registry server (`mini_registry.py`), a pypiserver with a password file, a script-built build-info record, a second push as the promotion | Artifactory itself, Xray, the JFrog CLI, the REST calls, Docker Hub through a remote repository | [doc 26 section 10](26%20artifactory%20fundamentals_4.md#10-how-the-output-in-this-doc-was-actually-captured), [doc 27 section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured) |

**How to read this table:** read a row from left to right as "this much ran for real, this much was a replacement, this much is documentation or was not run". The Kubernetes row is the one with the longest right half, and the Jenkins and Artifactory rows follow. An answer in the question sections that uses a number (3.06 s, 99.0.0 against 1.0.0, 253 MB) is a number printed in the doc named on its "taught in" line, and was not measured again for this doc.

**10. What is not proven anywhere in the series.** Collected from the "open doubts" of the docs, so that the list is in one place.

- The behaviour of a **real Jenkins** for `withCredentials`, `input`, `when`, `junit`, the order of `post`, and the wording of messages ([doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)).
- How **Artifactory** answers a push by a user without rights, whether a Docker 29 push creates extra manifests in its tree, and the `jf docker push` output ([doc 27 section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured)).
- The **scheduling, probing and rolling** done by a real cluster; offline validation proves shape only ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api), [doc 19 section 10](19%20kubernetes%20for%20the%20fastapi%20app_6.md#10-how-the-output-in-this-doc-was-actually-captured)).
- **Helm**: whether the current release uses `--atomic` or `--rollback-on-failure`, and whether the hand-made renderer equals real Helm output ([doc 19 section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)).
- **Timing**: two measurements of one stage disagreed (`Test` took 40.2 s in build 44 and 22.7 s in build 46 on a shared machine); the numbers in the docs are single runs, not benchmarks ([doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)).
- **Two wordings** of one Docker push line (`Layer already exists` and `Already exists`) were seen and not explained ([doc 27 section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured)).

### Connecting back

The simple version said that this doc mostly points at other docs and that only counting and checking commands were run for it. The first six outputs are exactly those commands, and each states a number that the doc quotes elsewhere (73 questions, 175 linked places, the parts of the index). The table of point 9 is the lab-course chapter: experiment by experiment, which equipment was real. And the list of point 10 is the honest end of the series: the things a real system must confirm.

---

## 12. The practice file and how to use this doc for interview preparation

### Simple version

This is the exam. Twelve questions that cross the five tools (the kind an interviewer asks after the tool-by-tool questions), a guide to what to say about what you ran and what you only read, the eight practice questions of the practice file, and a plan for using the doc in the last week.

### Real-life example

The last week before a driving test. You do not learn new rules; you drive the test route, you practise the manoeuvres that are always asked, and you rehearse what you will say if the examiner asks "have you driven on a motorway?" and you have only driven on a closed track: you say so, and you say what the track taught you.

### Real-world use case

Cross-tool questions are how interviewers find out whether you understand a pipeline or only the separate tools: "how do you know production runs what you tested?" touches Jenkins, Artifactory, Docker and Kubernetes in one answer. The twelve questions below are those, each with a short answer and the sections that prove the parts.

### Technical deep dive

**1. Twelve questions that cross the tools.**

| # | question | short answer | where |
|---|---|---|---|
| 1 | Walk me through your pipeline from a push to production. | A signed webhook starts `accounts-api-pipeline`; `Checkout` (tag `44-1dcebe6`), `Install`, `Lint`, `Test` against PostgreSQL, `Build image`, `Smoke test`, push to Artifactory, deploy to dev, a person approves, promote, deploy to prod. Cheap checks first, hard-to-undo steps last. | [section 2](29%20the%20whole%20pipeline%20recap_1.md#2-one-change-from-code-to-production-the-whole-path-in-one-diagram), [section 3](29%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage), [doc 24 section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod) |
| 2 | How do you know which commit a running Pod was built from? | The image tag holds the build number and the first seven letters of the commit; the image labels hold the full commit id; build info in Artifactory ties them to build 44. | [section 3](29%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage), [doc 24 section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 3 | How do you make sure production runs what you tested? | Build once; push a unique tag; promote the same image after approval instead of rebuilding; the digest is the identity. | [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 27 section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| 4 | How are secrets handled from the repository to the Pod? | Not in git or the image; Jenkins credentials by id with single-quoted `sh`; read-only tokens and a pull secret per namespace for the cluster; Kubernetes Secrets are base64, so RBAC and an external store protect them; build info excludes secret-looking variables. | [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them), [doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do), [doc 16 section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |
| 5 | What happens when a deploy fails? | `rollout status` times out, the script runs `rollout undo`, the stage still fails, `post` tells people and the evidence (container logs) is kept until `cleanup`. | [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback), [doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history), [doc 22 section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure) |
| 6 | The pods are `Running` and healthy but every request returns 500. Where do you look? | The probe may only open `/docs`, which does not use the database: check the logs, whether the Job `accounts-db-init` ran, the database Service and the Secret; the smoke test of the pipeline exists to catch this before deploy. | [doc 04 section 5](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem), [doc 19 section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version), [doc 24 section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it), [doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) |
| 7 | How would you add vulnerability scanning? | A stage after `Build image` that scans the image and fails on fixable high findings, plus Xray on the stored artifacts; the series did not add it and says so. | [doc 24 section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod), [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report), [doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits) |
| 8 | How do dev and prod differ, and how does the pipeline treat them? | Same files and image, different namespace, values and credentials (`kubeconfig-file` and `kubeconfig-prod-file`); production sits behind an approval and a promotion. | [doc 19 section 5](19%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |
| 9 | How does the cluster get the image from a private registry? | A `dockerconfigjson` pull secret named in `imagePullSecrets`, one per namespace, from a read-only user; without it `ImagePullBackOff`. | [doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app), [doc 18 section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) |
| 10 | Monolith or microservices for the Accounts API, and what changes in the pipeline? | A monolith is right for a program this size; the split of [doc 08](08%20microservices%20in%20practice_1.md) is for learning the costs. With four services the pipeline would build, test, tag and push four images and the Deployments would multiply; the series did not run that. | [doc 07 section 2](07%20microservices%20fundamentals_1.md#2-monolith-against-microservices-and-when-a-monolith-is-right), [doc 08 section 2](08%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway), [doc 08 section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose) |
| 11 | How do you debug a slow request that crosses services and a Pod restart? | Correlation id in the logs for the path; `kubectl describe` events and the previous log for the restart; probes and limits for why. | [doc 08 section 6](08%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line), [doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs), [doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) |
| 12 | What would you do differently, and what did you not test? | Add scanning and a real approval; run the pipeline on a real Jenkins and a real cluster; the series validated manifests offline and ran stand-ins, and its open doubts are the list. | [section 11](#11-how-the-output-in-this-doc-was-actually-captured), [doc 21 section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured), [doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured) |

**How to read this table:** each answer is two or three sentences you could say aloud; the last column links to the sections that prove the parts, so a weak answer can be repaired at the source. Questions 1 to 3 are the story of the pipeline, 4 to 6 are about safety and failure, 7 to 9 about extending and operating it, and 10 to 12 about judgement.

**2. What to say about what you ran.** Interviewers can tell "I ran this" from "I read this". The speaking pattern has four steps: **the problem** (what goes wrong without it), **the mechanism** (one or two sentences), **an example from your own project** (the `accounts-api` pipeline), and **the limit** (what you did not do). The table says what you can claim for each tool, using only what the docs show.

| tool | what you can say you did | what you should say you read |
|---|---|---|
| Docker | "I built the image with a multi-stage Dockerfile, ran it with Compose and with hardening flags, measured the cache and the memory limit." | the real-base Dockerfile (not built); scanner reports (a sample) |
| Microservices | "I cut an API into a gateway and three services in Python and ran the failures: timeout, retry, breaker, idempotency key, saga, correlation id." | the broker, tracing and metrics tools |
| Kubernetes | "I wrote and validated the manifests, the chart and the RBAC for the app against 1.34 and 1.37, and ran the container parts with Docker." | what a real cluster prints and does; `kubectl` and Helm output |
| Jenkins | "I wrote the Jenkinsfile and ran every stage's tool for real under a stand-in runner, and built the webhook receiver with a real signature check." | the real Jenkins behaviour of `input`, credentials, plugins |
| Artifactory | "I ran the Docker and pip protocols against stand-in servers and studied the repository model, build info and promotion." | Artifactory's own screens, REST calls and the `jf` CLI |

**How to read this table:** the left column is a sentence that the docs prove, so it is safe to say. The right column is what to describe as reading. In an interview, say the left column first, then the limit: "I have not administered a production instance" is a strong, true sentence, and it invites the interviewer to say what they use. When you do not know an answer, name the first three things you would check instead of guessing.

**3. The practice file.** The file `29 the whole pipeline recap.sh` in the practice folder has eight solved questions. Each is a few commands, a block of short lowercase notes and the real output. It needs only `bash`, `git`, `openssl`, `python3` and `sha256sum` (on a Mac, `shasum -a 256`), and it starts no Docker container.

| # | question | idea it trains | section |
|---|---|---|---|
| 1 | Make the tag of a build from a real git commit and show that one commit built twice gives two tags. | the image tag `44-1dcebe6` | [doc 24 section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) |
| 2 | Check the signature of a webhook, then change the body and the secret. | HMAC-SHA256 and constant-time compare | [doc 24 section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) |
| 3 | Walk backwards from the image line of a deployment to the commit. | tracing a running image | [section 3](29%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage) |
| 4 | Check that the container, deployment and namespace names agree between a Jenkinsfile line and the Kubernetes files, then break one. | names must not drift between the tools | [doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) |
| 5 | Produce the exit codes 0, 1, 127 and 137 and say what each means. | exit codes in Jenkins, Docker and Kubernetes | [doc 22 section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures), [doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) |
| 6 | Charge through a call that loses its answer, with and without an idempotency key. | timeout, retry and key | [doc 07 section 7](07%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads), [doc 08 section 7](08%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) |
| 7 | Keep a deploy history and undo the last deploy when the rollout fails (a simulation). | `set image`, `rollout status`, `rollout undo` | [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback), [doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) |
| 8 | Show that a tag is a movable label and a digest is the fingerprint, and that a copy keeps it while a rebuild changes it. | tag, digest, promotion | [doc 27 section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) |

**How to read this table:** questions 1, 2 and 3 are the identity chain of the trace (commit, build, tag), 4 and 7 are the Jenkins-to-Kubernetes meeting point, 5 and 6 are failure behaviour, and 8 is the Artifactory idea. Question 7 is a teaching simulation, not `kubectl`, and the notes in the file say so.

**4. How to use this doc in the last week.**

| day | read | do |
|---|---|---|
| 1 | [section 2](29%20the%20whole%20pipeline%20recap_1.md#2-one-change-from-code-to-production-the-whole-path-in-one-diagram) and [section 3](29%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage) | tell the story of one commit aloud, without notes, in two minutes |
| 2 | [section 5](29%20the%20whole%20pipeline%20recap_3.md#5-interview-questions-docker) and [section 6](29%20the%20whole%20pipeline%20recap_3.md#6-interview-questions-microservices) | cover the technical lines and answer each question from the plain line |
| 3 | [section 7](29%20the%20whole%20pipeline%20recap_4.md#7-interview-questions-kubernetes) | say the troubleshooting order (events, describe, logs) and the two causes of `Pending` |
| 4 | [section 8](29%20the%20whole%20pipeline%20recap_4.md#8-interview-questions-jenkins) and [section 9](29%20the%20whole%20pipeline%20recap_5.md#9-interview-questions-artifactory) | say the ten stages and the promotion story (tag, digest, same bytes) |
| 5 | [section 10](29%20the%20whole%20pipeline%20recap_5.md#10-the-common-wrong-answers-and-how-to-fix-them) | read the left column of each table and say the fix before you look |
| 6 | the practice file | run questions 1 to 8 and read the notes |
| 7 | the twelve questions of point 1 | answer them aloud, then check the links for the ones you missed |

**5. Questions to think about (not solved).**

- Two pushes arrive ten seconds apart and both builds succeed. Which tags exist, which image runs in dev if the builds finish in the other order, and how would you know? ([doc 24 section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check), [section 3](29%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage).)
- The promoted image has a vulnerability found a week later. What are your options, which of them leaves a record, and where does Xray fit? ([doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion), [doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits).)
- A Pod is `Pending` after a new version, and the previous Pods are still running. Which of the three rollout numbers (`maxSurge`, `maxUnavailable`, requests) could explain it, and what do you read first? ([doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history), [doc 18 section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage).)
- The pipeline's pull secret was made from the CI account. Which tools are involved in finding and fixing that without downtime? ([doc 27 section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory), [doc 19 section 6](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts), [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them).)
- You would cut the Accounts API into the four services of [doc 08](08%20microservices%20in%20practice_1.md). List every file and every Jenkins stage that changes. ([doc 08 section 8](08%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose), [doc 24 section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line).)

### Connecting back

The simple version promised twelve cross-tool questions, a guide for "ran" against "read", the practice file and a plan. The table gives the questions with the sections that prove them; the speaking guide turns the evidence table of [section 11](#11-how-the-output-in-this-doc-was-actually-captured) into sentences that are true; the practice file repeats the small ideas (tag, signature, trace, names, exit codes, idempotency, undo, digest) with real output; and the week plan is the driving-test week: nothing new, the route and the manoeuvres, and the honest answer about the motorway. This is the last doc of the devops series. It began at [doc 01 section 2](01%20docker%20fundamentals_1.md#2-the-problem-containers-solve-it-works-on-my-machine) with a program that worked on one machine and ends here with a change that is traced from a commit to a Pod and a list of what a real system must still confirm.

---
