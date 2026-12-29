# 27 — Artifactory with Docker, pip and Jenkins, part 3 of 4: the JFrog command line, and the Jenkinsfile stages that push, publish build info and promote

Parts 1 and 2 used the plain clients (`docker`, `pip`, `twine`). Real teams often use one more tool, the **JFrog CLI** (`jf`), because it adds things the plain clients cannot: it records **build info** and it can **promote** a build. [section 5](#5-the-jfrog-cli) explains `jf` from the JFrog documentation (the tool could not be obtained here, so all of it is labelled samples). [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) shows the two Artifactory stages of the Jenkinsfile in full, runs the same two stages for real against the registry stand-in with the Jenkins stand-in of [doc 22 section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc), builds a build-info record from real files, and explains promotion and where it goes in the pipeline of doc 24. This answers the request of [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) (login, tag, push of `artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6`, and the build-info publish).

**Common questions about this part, and where each one is answered:**

- What is `jf`, and why not just `docker push`? → [section 5](#5-the-jfrog-cli)
- How do I log `jf` in without a prompt, and how do I test the connection? → [section 5](#5-the-jfrog-cli)
- Which files and commands make the Jenkins stages? → [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)
- What is in a build-info record, and how is it tied to the files? → [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)
- What does promotion do, and where does it go in the pipeline? → [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)
- Which secrets can leak into build info, and how are they kept out? → [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)
- How does Kubernetes take the promoted image? → [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion)

---

## 5. The JFrog CLI

### Simple version

`jf` is one small program that talks to Artifactory for you. You tell it once where the server is and who you are (`jf config add`), then you give it short commands such as "push this image and remember which build it came from". It wraps the web calls of the Artifactory API so a pipeline needs only a few lines.

### Real-life example

A courier company's app. You could phone the depot for every step (the raw REST API), or use the app that remembers your address, signs the form and attaches the tracking number. The app is `jf`; the tracking number is the build name and number.

### Real-world use case

In a Jenkinsfile, `jf docker push --build-name=... --build-number=...` replaces `docker push`, and the build later shows up in Artifactory with the list of images, packages and the git commit that were part of it. When a production problem appears, the team looks up the running tag and finds the build, the commit and the exact files.

### Technical deep dive

**1. It could not be installed here.** The JFrog CLI normally comes from the JFrog download host, which is blocked on this machine. The npm package of the same name is a thin wrapper: I fetched it with `npm pack` (npm itself works here), unpacked it into an empty folder, and read it without running it.

```
$ npm view jfrog-cli-v2-jf version scripts.preinstall 2>&1
version = '2.139.0'
scripts.preinstall = 'node init.js'
$ cd /tmp/d18-npm && tar tzf jfrog-cli-v2-jf-2.139.0.tgz && ls -l x/package/bin/jf | awk '{print $5, $9}'
package/bin/jf
package/assets/jfrog.jpg
package/init.js
package/package.json
package/README.md
0 x/package/bin/jf
$ grep -n 'releases.jfrog.io' /tmp/d18-npm/x/package/init.js
82:        "https://releases.jfrog.io/artifactory/jfrog-cli/v2-jf/" +
```

**How to read this output:** (1) `npm view` shows the package `jfrog-cli-v2-jf`, version `2.139.0`, with a script that runs `node init.js` **before** install. (2) The package has five files; `package/bin/jf`, the place of the program, has **0 bytes**: it is an empty placeholder. (3) `init.js` contains the address `https://releases.jfrog.io/artifactory/jfrog-cli/v2-jf/...` at line 82: the real binary is downloaded from there at install time, and that host is not reachable here. So the npm package cannot give a working `jf`. I did not try any other source. Everything below is therefore **documentation sample**, not a run.

**2. Telling `jf` about the server.** From the JFrog pages "Install JFrog CLI and Verify Your Setup" (https://docs.jfrog.com/integrations/docs/jfrog-cli-quick-start) and "CLI Configuration" (https://docs.jfrog.com/integrations/docs/configuring-the-cli), **sample, not run here**:

```
jf config add my-server --url=https://acme.jfrog.io --access-token=eyJ... --interactive=false
Server configuration successfully added.
jf rt ping --server-id=my-server
OK
```

**What each part does:** `jf config add <server-id>` stores a server entry under a name you choose (`my-server`); `--url` is the base address of the JFrog platform; `--access-token` is the secret (a token is better than a password); `--interactive=false` stops `jf` from asking questions, which is required in a pipeline where nobody can answer. The second command, `jf rt ping`, asks Artifactory if it is alive; `--server-id` picks which stored server; `OK` is the whole answer (the ping page says plain `OK` is printed when no output format is chosen). The two JFrog pages **disagree** about the first output: the quick-start page shows the line `Server configuration successfully added.` and the CLI Configuration page says that on success `jf config add` prints nothing. I cannot say which is right for a given version, so a pipeline should not parse that line; test with `jf rt ping` instead. If the server id already exists, the quick-start page says to add `--overwrite`, which is why the Jenkinsfile below has it: every run starts from a clean agent or must be able to run twice.

Related commands from the same pages: `jf config show` (prints `Server ID`, `JFrog Platform URL`, `Artifactory URL`), `jf config use <id>` (sets the default server; prints `[Info] Using server ID '<id>' (<url>)`), `jf config rm <id> --quiet` (removes it, used at the end of the Jenkinsfile), and the environment variable `JFROG_CLI_SERVER_ID` that picks a server for one session. With a user and password instead of a token the same page shows `--user=... --password=...`; the series uses that form because the Jenkins credential `registry-creds` is a user name and a secret ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)).

**3. `jf docker`.** The JFrog CLI Docker page (https://docs.jfrog.com/artifactory/docs/jf-docker) documents the commands. **Sample from docs.jfrog.com, not run here** (the page shows no example output for these commands):

```
jf docker push acme.jfrog.io/docker-local/my-app:1.0.0 --build-name=my-app --build-number=1
jf docker pull <registry-url>/<image>:<tag> --build-name=my-app --build-number=1
jf docker login my-docker-registry.jfrog.io --username <USERNAME> --password <ACCESS_TOKEN>
```

**What each part does:** `jf docker push` does what `docker push` does and, in addition, records the layers and the manifest in the build named by `--build-name` and `--build-number`. The page lists these options: `--server-id` (which stored server), `--skip-login` (do not log Docker in first; by default `jf` does it for you using the stored credentials, so no separate `docker login` line is needed), `--threads` (default 3), `--detailed-summary` (print the affected files), `--validate-sha` (check the checksums during the push), plus `--project` and `--module` for projects and for the name of the module in build info. `jf docker pull` takes the same build options, so that the images pulled during a build (the base image) can be recorded as **dependencies** of the build; that is my reading of the options, the page shows no example. `jf docker login` can take the credentials from the stored server, or `--username` and `--password`; the page advises not to put secrets on the command line and shows `echo "$TOKEN" | docker login ... --password-stdin` as the safer form. The older `jf rt docker-push` and `docker-pull` are deprecated in favour of `jf docker`.

**4. Build info, publish, promote, discard.** From the JFrog "Build Integration" page (https://docs.jfrog.com/artifactory/docs/build-integration), **sample, not run here**:

```
jf rt bp my-build-name 18
[Info] Publishing build info for <my-build-name>/<18>...
[Info] Build info successfully published to Artifactory.
```

**What each part does:** `jf rt bp` is the short name of `jf rt build-publish <name> <number>`. The two lines are the expected output of the page; the angle brackets are in the page's text and are not part of a real name. Options from the same page: `--collect-env` adds the environment variables of the build, `--env-exclude "*password*;*secret*;*key*;*token*;*auth*"` removes the names that match (when `--env-exclude` is not given, the default is `*password*;*psw*;*secret*;*key*;*token*;*auth*`, a list that the Jenkinsfile of [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) repeats on purpose), `--collect-git-info --dot-git-path .` adds the commit, the branch and the remote URL, and `--dry-run` prints the build-info JSON **without** publishing, a good check before the first real run.

| command | what it does | used in |
|---|---|---|
| `jf rt build-publish` (`bp`) | sends the build-info record to Artifactory | [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 1 |
| `jf rt build-promote` (`bpr`) | changes the status of a build and moves or copies its files to a repository; options `--status`, `--comment`, `--source-repo`, `--copy`, `--include-dependencies`, `--props`, `--dry-run`, `--fail-fast` | [section 6](#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) point 5 |
| `jf rt build-discard` (`bdi`) | removes old builds: `--max-builds`, `--max-days`, `--exclude-builds`, `--delete-artifacts` | retention, [doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) |
| `jf rt build-add-git`, `jf rt build-collect-env` | the older separate steps; the page marks them legacy or deprecated in favour of the two options of `bp` | not used |

The promote page gives no example output, so none is shown here; and the retention commands are the ones doc 26 explained as "delete the references first, free the bytes at the next garbage collection" ([doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention)).

### Connecting back

The simple version said "one program that remembers the server and the build". Point 2 is the memory of the server (`config add`, `ping`), point 3 is the push that also writes down what it pushed, and point 4 is the record and what can be done with it afterwards. The courier app maps to these: address once, then short commands, with the tracking number as the build name and number. The point to remember for an interview: **`jf` is a convenience layer on the REST API; without it the pipeline still works with `docker push`, but it loses the build info**.

---

## 6. Artifactory in the Jenkinsfile: build info and promotion

### Simple version

Two extra stages in the Jenkinsfile do the Artifactory work. After the image is tested, **Push to Artifactory** pushes it and writes down which build made it (the build info). After a person approves, **Promote in Artifactory** marks the same build as released and makes the same image visible in the release repository. Nothing is built again: the thing that was tested is the thing that ships.

### Real-life example

A factory with a quality line. A product is put on the "testing" shelf with a slip that says which production run it came from. When the inspector signs off, the product is **not** remade: the slip is stamped "released" and the product is listed on the "shipping" shelf too. A customer who gets it can trace the slip back to the run and the inspector.

### Real-world use case

The release manager is asked on Monday: "which commit is running in production?" With build info and promotion they open the build `accounts-api-pipeline` number 44 in Artifactory, see commit `1dcebe6`, the image digest, the packages that went in and the status `released`. If an incident needs a rollback ([doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)) they redeploy a **known good tag** that still exists in the release repository.

### Technical deep dive

**1. The two stages, in full.** This is `Jenkinsfile.artifactory`: only the two Artifactory stages, in a file of their own so it can be read alone. In the real pipeline they are added to the Jenkinsfile of doc 24 ([doc 24 section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)). It was **not run**: there is no Jenkins and no `jf` here; it was checked with the lint of the stand-in runner ([doc 22 section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)), which found one mistake while I wrote it (two blocks on one line) and now reports `ok`.

```
 1  // the Artifactory part of the pipeline of doc 24, as two extra stages (not run here: no Jenkins, no Artifactory)
 2  // credentials id registry-creds is the one doc 24 uses: a username with a password or an access token
 3  pipeline {
 4      agent any
 5      environment {
 6          APP       = 'accounts-api'
 7          REGISTRY  = 'artifactory.example.com'
 8          IMAGE     = "${REGISTRY}/docker-virtual/${APP}"
 9          IMAGE_TAG = "${BUILD_NUMBER}-1dcebe6"
10      }
11      stages {
12          stage('Push to Artifactory') {
13              steps {
14                  withCredentials([usernamePassword(credentialsId: 'registry-creds',
15                                                    usernameVariable: 'ART_USER',
16                                                    passwordVariable: 'ART_PASS')]) {
17                      sh '''
18                          jf config add artifactory --url="https://$REGISTRY" \
19                             --user="$ART_USER" --password="$ART_PASS" --interactive=false --overwrite
20                          jf rt ping
21                          jf docker push "$IMAGE:$IMAGE_TAG" \
22                             --build-name="$JOB_NAME" --build-number="$BUILD_NUMBER"
23                          jf rt build-publish "$JOB_NAME" "$BUILD_NUMBER" \
24                             --collect-env --collect-git-info --env-exclude='*password*;*psw*;*secret*;*key*;*token*;*auth*'
25                      '''
26                  }
27              }
28          }
29          stage('Promote in Artifactory') {
30              steps {
31                  withCredentials([usernamePassword(credentialsId: 'registry-creds',
32                                                    usernameVariable: 'ART_USER',
33                                                    passwordVariable: 'ART_PASS')]) {
34                      sh '''
35                          jf config add artifactory --url="https://$REGISTRY" \
36                             --user="$ART_USER" --password="$ART_PASS" --interactive=false --overwrite
37                          jf rt build-promote "$JOB_NAME" "$BUILD_NUMBER" docker-release-local \
38                             --status=released --comment="tests and dev deploy passed" --copy=true
39                      '''
40                  }
41              }
42          }
43      }
44      post {
45          always {
46              sh 'jf config rm artifactory --quiet || true'
47          }
48      }
49  }
```

**What each line does:**

| lines | what they do |
|---|---|
| 1-2 | comments: the file is the Artifactory part only; `registry-creds` is the Jenkins credential of [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) (a user name with a password or token) |
| 3-4 | the declarative `pipeline` block; `agent any` runs on any agent that has Docker and `jf` installed |
| 5-10 | `environment`: `APP` the application, `REGISTRY` the Artifactory host, `IMAGE` the full image path without the tag (`artifactory.example.com/docker-virtual/accounts-api`), `IMAGE_TAG` the tag `<build number>-<commit>`. The commit is fixed to `1dcebe6` here to keep the example short; in doc 24 it comes from `git rev-parse` ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) |
| 11 | `stages` opens the list |
| 12-13 | the first stage, `Push to Artifactory`, and its `steps` |
| 14-16 | `withCredentials` with `usernamePassword` binds the secret `registry-creds` to two shell variables, `ART_USER` and `ART_PASS`, only inside this block; Jenkins masks them in the log ([doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)) |
| 17 | `sh '''` opens a shell block in **single** quotes, so Groovy does not replace the `$` words: the **shell** reads `$ART_PASS`, which keeps the secret out of the Groovy text |
| 18-19 | `jf config add artifactory`: stores a server entry named `artifactory` with the URL, user and password; `--interactive=false` (no questions) and `--overwrite` (no failure if it exists) |
| 20 | `jf rt ping` fails the stage early, with `OK` missing, if the server or the login is wrong |
| 21-22 | `jf docker push "$IMAGE:$IMAGE_TAG"` pushes the image built in the earlier stage and records it in the build named by `$JOB_NAME` (here `accounts-api-pipeline`) and `$BUILD_NUMBER` (here `44`); the tag becomes `44-1dcebe6` |
| 23-24 | `jf rt build-publish` sends the build info; `--collect-env` and `--collect-git-info` add environment and git details; `--env-exclude` removes any variable whose name matches the six patterns, the same list as the default of the page |
| 25-28 | close the shell block, the credential block, the steps and the stage |
| 29-33 | the second stage, `Promote in Artifactory`, binds the same credential again (a stage may run on another agent) |
| 34-36 | the server entry again, for the same reason |
| 37-38 | `jf rt build-promote <name> <number> docker-release-local`: changes the build status to `released`, with a comment, and `--copy=true` **copies** (the source stays in `docker-local`; `false` would move) the build's files to `docker-release-local` |
| 39-43 | close the block, the stage and `stages` |
| 44-48 | `post { always { ... } }`: whatever happened, remove the stored server entry so the login does not stay on the agent; `|| true` makes the clean-up not fail the build |

A mistake the file avoids: **building before testing**. The stage uses the image that the earlier stage built and the smoke test checked ([doc 24 section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it)); nothing here builds again. A second thing: if `--env-exclude` had been written with only four patterns (as my first draft had), the defaults `*psw*` and `*auth*` would have been lost, because the option **replaces** the default list; the file now lists all six.

**2. Where the stages go.** The two stages are not next to each other in the real pipeline. From the stage names of doc 24 ([doc 24 section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)) with the Artifactory stages marked:

![Where Artifactory sits in the pipeline](../diagrams/doc27_pipeline_artifactory.png)

**How to read this diagram:** the top row is the pipeline from left to right: `Build image`, `Smoke test`, **`Push to Artifactory`** (green), `Deploy to dev`, `Approve prod` (amber, a person), **`Promote in Artifactory`** (green) and `Deploy to prod`. The first green stage points down to `docker-local`: the push and the build info of build 44, tag `44-1dcebe6`. The second green stage points to `docker-release-local`: the same image with the status released, the same sha256, no new bytes; the arrow between the two boxes is the promotion. The purple row at the bottom says the cluster pulls with the Secret `artifactory-pull` ([section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) point 7) at both deploy stages. The point is the order: promote **after** the approval and **before** `Deploy to prod`, which is the place doc 24 asked for ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).

| stage | what it does | Artifactory effect |
|---|---|---|
| Build image, Smoke test | build and test the image in the agent | none |
| Push to Artifactory | push `44-1dcebe6` | image in `docker-local`, build info for build 44 |
| Deploy to dev | roll out the tag to `accounts-dev` | the cluster pulls with `artifactory-pull` |
| Approve prod | a person says yes | none |
| Promote in Artifactory | `build-promote` to `docker-release-local` | status `released`, image visible in the release repository |
| Deploy to prod | roll out the same tag to `accounts-prod` | pulls from the release repository |

For production, the pull secret of `accounts-prod` can belong to a user that can read **only** `docker-release-local` (the `accounts-release` permission target of [doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)): then a tag that was never promoted cannot start in production, even by mistake.

**3. The same two stages, run for real against the stand-in.** There is no Jenkins and no `jf`, but the pipeline logic can still be run: the stand-in runner of doc 22 ([doc 22 section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)) reads a Jenkinsfile and runs each `sh` for real. `Jenkinsfile.standin` has the two stages with only what the registry stand-in can do: plain `docker login`, `tag`, `push`, and a second push as the "copy". Three small files: the Jenkinsfile, the made-up credential file of the runner and the helper that asks the registry which tags exist.

```
 1  // the same two stages, with the only parts that can run here: a registry stand-in on port 21800 and plain docker
 2  // jf commands are replaced by what the stand-in can do: docker login, tag, push, and a second push as the "copy"
 3  pipeline {
 4      agent any
 5      environment {
 6          REGISTRY  = '127.0.0.1:21800'
 7          IMAGE_TAG = "${BUILD_NUMBER}-1dcebe6"
 8          DOCKER_CONFIG = '/tmp/d18-work/jenkins-dockercfg'
 9      }
10      stages {
11          stage('Push to Artifactory') {
12              steps {
13                  withCredentials([usernamePassword(credentialsId: 'registry-creds',
14                                                    usernameVariable: 'ART_USER',
15                                                    passwordVariable: 'ART_PASS')]) {
16                      sh '''
17                          echo "$ART_PASS" | docker login "$REGISTRY" -u "$ART_USER" --password-stdin
18                          docker tag accounts-api:1.0 "$REGISTRY/docker-local/accounts-api:$IMAGE_TAG"
19                          docker push "$REGISTRY/docker-local/accounts-api:$IMAGE_TAG"
20                      '''
21                  }
22              }
23          }
24          stage('Promote in Artifactory') {
25              steps {
26                  sh '''
27                      docker tag accounts-api:1.0 "$REGISTRY/docker-release-local/accounts-api:$IMAGE_TAG"
28                      docker push "$REGISTRY/docker-release-local/accounts-api:$IMAGE_TAG"
29                  '''
30              }
31          }
32      }
33      post {
34          always {
35              sh 'docker rmi "$REGISTRY/docker-local/accounts-api:$IMAGE_TAG" "$REGISTRY/docker-release-local/accounts-api:$IMAGE_TAG" || true'
36          }
37      }
38  }
```

**What each line does:** lines 1-2 say what is replaced (the `jf` commands) and why; line 6 `REGISTRY` is the stand-in at `127.0.0.1:21800`; line 7 the tag `<build number>-1dcebe6`; line 8 a private Docker config folder so no real login is touched; lines 11-23 the stage `Push to Artifactory`: lines 13-15 bind `registry-creds`, line 17 `echo "$ART_PASS" | docker login ... --password-stdin`, line 18 tags the local image `accounts-api:1.0` for `docker-local`, line 19 pushes it; lines 24-31 the stage `Promote in Artifactory`: lines 27-28 tag and push the **same image** to `docker-release-local`; lines 33-37 `post always` removes both local tags (`|| true` so a missing tag does not fail it). **What is different from the real file:** the real promotion is one API call that adds the image to the second repository **inside the server**; here the image is pushed a second time, and the stand-in's answer `Layer already exists` shows that no bytes moved. And because the stand-in keeps one folder per path, the two repository names are plain path names, as noted in [section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) point 5.

```
1  registry-creds=up|deployer|made-up-pw-5
```

**What each part does:** one line, `<credential id>=up|<user>|<secret>`: `registry-creds` is the id the Jenkinsfile uses, `up` means a user-password credential, then the user `deployer` and the made-up password. The stand-in runner reads it to fill `withCredentials`.

```
1  T=$(curl -s -u deployer:made-up-pw-5 'http://127.0.0.1:21800/v2/token' | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')
2  for r in docker-local docker-release-local; do
3    echo "$r tags: $(curl -s -H "Authorization: Bearer $T" http://127.0.0.1:21800/v2/$r/accounts-api/tags/list)"
4    echo "$r digest: $(curl -s -D - -o /dev/null -H "Authorization: Bearer $T" -H 'Accept: application/vnd.oci.image.index.v1+json' http://127.0.0.1:21800/v2/$r/accounts-api/manifests/1-1dcebe6 | tr -d '\r' | grep -i docker-content-digest | cut -c1-60)"
5  done
```

**What each line does:** line 1 fetches a token for `deployer` (the same token request as in [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real)); lines 2-5 loop over the two repositories: line 3 asks for the tag list of `accounts-api` in it, line 4 asks for the manifest of tag `1-1dcebe6` and prints only the digest header (`cut -c1-60` keeps the first 60 characters).

```
$ sh out/devops/jenkins/minirunner/run.sh --job accounts-api-pipeline --workspace /tmp/d18-work/ws --creds creds.txt Jenkinsfile.standin
[minirunner] STAND-IN, not Jenkins. job=accounts-api-pipeline build=#1 workspace=/tmp/d18-work/ws
Started by minirunner
[Pipeline] Start of Pipeline
[Pipeline] node
Running on stand-in-agent in /tmp/d18-work/ws
[Pipeline] {
[Pipeline] stage
[Pipeline] { (Push to Artifactory)
[Pipeline] withCredentials
[Pipeline] sh
+ echo ****
+ docker login 127.0.0.1:21800 -u deployer --password-stdin

WARNING! Your credentials are stored unencrypted in '/tmp/d18-work/jenkins-dockercfg/config.json'.
Configure a credential helper to remove this warning. See
https://docs.docker.com/go/credential-store/

Login Succeeded
+ docker tag accounts-api:1.0 127.0.0.1:21800/docker-local/accounts-api:1-1dcebe6
+ docker push 127.0.0.1:21800/docker-local/accounts-api:1-1dcebe6
The push refers to repository [127.0.0.1:21800/docker-local/accounts-api]
44136fa355b3: Waiting
23f39afe7446: Waiting
7b54d3d9343c: Waiting
2c974a4c12ff: Waiting
44136fa355b3: Pushed
009609bde2a1: Pushed
7b54d3d9343c: Pushed
2c974a4c12ff: Pushed
144774027a40: Pushed
23f39afe7446: Pushed
1-1dcebe6: digest: sha256:3c820864134f... size: 856
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Promote in Artifactory)
[Pipeline] sh
+ docker tag accounts-api:1.0 127.0.0.1:21800/docker-release-local/accounts-api:1-1dcebe6
+ docker push 127.0.0.1:21800/docker-release-local/accounts-api:1-1dcebe6
The push refers to repository [127.0.0.1:21800/docker-release-local/accounts-api]
2c974a4c12ff: Already exists
44136fa355b3: Already exists
23f39afe7446: Layer already exists
144774027a40: Layer already exists
009609bde2a1: Layer already exists
7b54d3d9343c: Layer already exists
1-1dcebe6: digest: sha256:3c820864134f... size: 856
[Pipeline] }
[Pipeline] // stage
[Pipeline] stage
[Pipeline] { (Declarative: Post Actions)
[Pipeline] sh
+ docker rmi 127.0.0.1:21800/docker-local/accounts-api:1-1dcebe6 127.0.0.1:21800/docker-release-local/accounts-api:1-1dcebe6
Untagged: 127.0.0.1:21800/docker-local/accounts-api:1-1dcebe6
Untagged: 127.0.0.1:21800/docker-release-local/accounts-api:1-1dcebe6
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: SUCCESS
$ bash tagcheck.sh
docker-local tags: {"name": "docker-local/accounts-api", "tags": ["1-1dcebe6"]}
docker-local digest: Docker-Content-Digest: sha256:3c820864134f263f81e34d06790b20
docker-release-local tags: {"name": "docker-release-local/accounts-api", "tags": ["1-1dcebe6"]}
docker-release-local digest: Docker-Content-Digest: sha256:3c820864134f263f81e34d06790b20
$ cd /tmp/d18-work/registry && find blobs -type f | wc -l
7
```

**How to read this output:** (1) The first line is the command that runs the stand-in runner with the job name `accounts-api-pipeline` and the credential file. The next line starts with `[minirunner]`: a note of the stand-in, not a line real Jenkins prints ([doc 22 section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)). The lines that start with `[Pipeline]` have the layout of a real Jenkins log. (2) Stage `Push to Artifactory`: `+ echo ****` shows the secret **masked** (the runner masks bound secrets like Jenkins), then `docker login` (with the warning and `Login Succeeded`), `docker tag` to `127.0.0.1:21800/docker-local/accounts-api:1-1dcebe6` (build number 1 of this runner, not 44) and `docker push`: every layer `Pushed`, the digest `sha256:3c82...` and size 856. (3) Stage `Promote in Artifactory`: the tag and push to `docker-release-local` print `Already exists` or `Layer already exists` for every layer and the **same digest** `sha256:3c82...`: the image is in two repositories and the bytes were stored once (the stand-in shares one blob store between all paths, see the caveat below). (4) The declarative post step removes the two local tags (`Untagged:` lines) and the run ends with `Finished: SUCCESS`. (5) The helper prints the tags of both repositories (`1-1dcebe6` in each) and the first characters of the manifest digest of each: the same value `sha256:3c820864134f263f81e34d06790b20`, which is the proof of the sentence "the image that was tested is the image that was promoted". (6) The last line counts the files in the registry's data folder: 7, the same number as after a single push in [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), so the second repository cost **no** extra layer file.

```
--- registry log: the whole pipeline run (second repository path)
- (not an http request: probably a tls hello) -> 400
GET /v2/token -> 200
GET /v2/ -> 401
GET /v2/ -> 200
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-local/accounts-api/blobs/sha256:3af1cfa15b38... -> 401
HEAD /v2/docker-local/accounts-api/blobs/sha256:23f39afe7446... -> 401
HEAD /v2/docker-local/accounts-api/blobs/sha256:7b54d3d9343c... -> 401
POST /v2/token -> 200
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-local/accounts-api/blobs/sha256:2c974a4c12ff... -> 401
HEAD /v2/docker-local/accounts-api/blobs/sha256:44136fa355b3... -> 401
HEAD /v2/docker-local/accounts-api/blobs/sha256:2c974a4c12ff... -> 404
POST /v2/token -> 200
HEAD /v2/docker-local/accounts-api/blobs/sha256:23f39afe7446... -> 404
HEAD /v2/docker-local/accounts-api/blobs/sha256:44136fa355b3... -> 404
HEAD /v2/docker-local/accounts-api/blobs/sha256:7b54d3d9343c... -> 404
HEAD /v2/docker-local/accounts-api/blobs/sha256:3af1cfa15b38... -> 404
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
HEAD /v2/docker-local/accounts-api/blobs/sha256:144774027a40... -> 404
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
HEAD /v2/docker-local/accounts-api/blobs/sha256:009609bde2a1... -> 404
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
POST /v2/docker-local/accounts-api/blobs/uploads/ -> 202
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
PUT /v2/docker-local/accounts-api/blobs/uploads/<id> -> 201
HEAD /v2/docker-local/accounts-api/manifests/sha256:54fc3944bd89... -> 404
PUT /v2/docker-local/accounts-api/manifests/sha256:54fc3944bd89... -> 201
HEAD /v2/docker-local/accounts-api/manifests/sha256:e3616cd6e648... -> 404
PUT /v2/docker-local/accounts-api/manifests/sha256:e3616cd6e648... -> 201
HEAD /v2/docker-local/accounts-api/manifests/1-1dcebe6 -> 404
PUT /v2/docker-local/accounts-api/manifests/1-1dcebe6 -> 201
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
- (not an http request: probably a tls hello) -> 400
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:44136fa355b3... -> 401
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:3af1cfa15b38... -> 401
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:2c974a4c12ff... -> 401
POST /v2/token -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:23f39afe7446... -> 401
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:7b54d3d9343c... -> 401
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:44136fa355b3... -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:2c974a4c12ff... -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:144774027a40... -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:3af1cfa15b38... -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:7b54d3d9343c... -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:009609bde2a1... -> 200
HEAD /v2/docker-release-local/accounts-api/blobs/sha256:23f39afe7446... -> 200
HEAD /v2/docker-release-local/accounts-api/manifests/sha256:e3616cd6e648... -> 404
HEAD /v2/docker-release-local/accounts-api/manifests/sha256:54fc3944bd89... -> 404
PUT /v2/docker-release-local/accounts-api/manifests/sha256:54fc3944bd89... -> 201
PUT /v2/docker-release-local/accounts-api/manifests/sha256:e3616cd6e648... -> 201
HEAD /v2/docker-release-local/accounts-api/manifests/1-1dcebe6 -> 404
PUT /v2/docker-release-local/accounts-api/manifests/1-1dcebe6 -> 201
GET /v2/token -> 200
GET /v2/docker-local/accounts-api/tags/list -> 200
GET /v2/docker-local/accounts-api/manifests/1-1dcebe6 -> 200
GET /v2/docker-release-local/accounts-api/tags/list -> 200
GET /v2/docker-release-local/accounts-api/manifests/1-1dcebe6 -> 200
```

**How to read this output:** this is the registry's log for the whole run. The first lines (`GET /v2/token`, `GET /v2/`) are the login (`GET` with basic authentication this time, the other way Docker may ask, which the stand-in accepts). Then the push to `docker-local`: `HEAD .../docker-local/accounts-api/blobs/... -> 401`, a `POST /v2/token`, `HEAD ... -> 404` (send them), `POST .../blobs/uploads/ -> 202` and `PUT ... -> 201` for each new blob, and the manifests last. The second half is the push to `docker-release-local`: after another token, every `HEAD .../blobs/... -> 200` (the layers are already known), then the two manifests and the tag are new for this repository (`HEAD ... -> 404`, then `PUT ... -> 201`), and the last lines are the helper's token and tag lookups. **A caveat about the stand-in:** it keeps one blob store for every repository path, so the blobs answer `200` for a repository they were never pushed to. A plain registry would have the client mount the blob from the other repository or upload it again; Artifactory's checksum-based storage gives the same saving ([doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)), but I did not test how it answers. The log is the same shape as the one in [section 3](27%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real).

**4. Build info: what Artifactory keeps about a build.** From the JFrog page "About Build Info" (https://docs.jfrog.com/integrations/docs/about-build-info): build info is a record that identifies one CI run by build **name** and **number** and lists the modules, artifacts and dependencies of the run; it can hold the CI and build tool versions, the start time and duration, VCS details (the commit), linked issues, and environment variables (collected only if asked). Artifacts record **what was stored**; build info records **which job produced it**. It is stored, by default, in a repository called `artifactory-build-info`, and a tool such as the JFrog CLI gathers the data and publishes it through the build API. Because of this a team can inspect, **promote** and apply **retention** by build identity, which browsing a folder cannot do.

![Build info ties one run to its files](../diagrams/doc27_build_info.png)

**How to read this diagram:** the purple box in the middle is the build info record of `accounts-api-pipeline` number 44. On its left (blue) is the Jenkins run it describes, with the git revision `1dcebe6`. Two arrows go down to its **modules**: a docker module (green) with five files, each with sha1, sha256 and md5, and a pypi module (amber) with the wheel and its three checksums. On its right (grey) is the repository: the files named in the record must exist there **with the same checksums**; the arrow says "matched by". The note says the record in this doc was built by a script from real layers and a real wheel.

The script that builds such a record from real data, and its output, follow. **They are not what `jf rt build-publish` prints**: they follow the documented shape so the shape can be read. The script takes the data folder of the registry and the wheel as arguments.

```
 1  """builds a build-info document by hand, from real files: the layers a push stored and the wheel that twine published.
 2  this is NOT what jf rt build-publish prints: it follows the documented build-info shape so you can read one."""
 3  import hashlib, json, os, sys
 4
 5  REGISTRY, WHEEL = sys.argv[1], sys.argv[2]          # registry data folder, wheel file
 6  NAME, NUMBER = "accounts-api-pipeline", "44"          # job name and build number (made-up)
 7
 8
 9  def sums(data):
10      return {"sha1": hashlib.sha1(data).hexdigest(), "sha256": hashlib.sha256(data).hexdigest(),
11              "md5": hashlib.md5(data).hexdigest()}
12
13
14  def blob(digest):
15      h = digest.split(":")[1]
16      return open(os.path.join(REGISTRY, "blobs", h[:2], h), "rb").read()
17
18
19  def manifest(ref):
20      return json.load(open(os.path.join(REGISTRY, "manifests", "docker-virtual", "accounts-api", ref)))
21
22
23  index = manifest("44-1dcebe6")                            # the tag points at an index
24  image = manifest(index["manifests"][0]["digest"])         # first entry = the amd64 image
25  docker_artifacts = []
26  for d in [image["config"]["digest"]] + [layer["digest"] for layer in image["layers"]]:
27      docker_artifacts.append({"type": "json" if d == image["config"]["digest"] else "gz",
28                               "name": "sha256__" + d.split(":")[1], **sums(blob(d))})
29  wheel = open(WHEEL, "rb").read()
30  doc = {
31      "version": "1.0.1",
32      "name": NAME,
33      "number": NUMBER,
34      "started": "2026-12-27T12:20:00.000+0000",
35      "url": "https://jenkins.example.com/job/accounts-api-pipeline/44/",
36      "vcs": [{"revision": "1dcebe6a0c5b4f0e9d1a7c2b3e4f5a6b7c8d9e0f",
37               "url": "https://github.com/example/accounts-api.git", "branch": "main"}],
38      "modules": [
39          {"id": "accounts-api:44-1dcebe6", "type": "docker", "artifacts": docker_artifacts, "dependencies": []},
40          {"id": "accounts-utils:1.1.0", "type": "pypi",
41           "artifacts": [{"type": "whl", "name": os.path.basename(WHEEL), **sums(wheel)}]},
42      ],
43      "properties": {"buildInfo.env.BUILD_NUMBER": NUMBER, "buildInfo.env.JOB_NAME": NAME},
44  }
45  print(json.dumps(doc, indent=2))
```

**What each line does:**

| lines | what they do |
|---|---|
| 1-3 | the description, with the warning that this is not the output of `jf`, and the imports |
| 5 | the two arguments: the registry's data folder and the wheel file |
| 6 | the build name `accounts-api-pipeline` and number `44` (made-up, the example of doc 24) |
| 9-11 | `sums` computes the three checksums of some bytes: sha1, sha256 and md5, the three that Artifactory stores ([doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)) |
| 14-16 | `blob` reads a layer from the registry's folder by its digest (`blobs/<two characters>/<digest>`, as in `mini_registry.py` line 18) |
| 19-20 | `manifest` reads a manifest by tag or digest |
| 23-24 | the tag `44-1dcebe6` points at an index; take the first manifest it lists (the `amd64` image) |
| 25-28 | for the config and each layer, add an artifact with the type (`json` for the config, `gz` for layers), the **name** in the Artifactory layout `sha256__<digest>` ([doc 26 section 4](26%20artifactory%20fundamentals_2.md#4-package-types-docker-pypi-maven-and-generic)) and the three checksums of the real bytes |
| 29 | read the wheel that twine published |
| 30-37 | the top of the record: format version `1.0.1`, name, number, start time, the Jenkins URL, and `vcs` with the commit and repository (made-up) |
| 38-42 | the two modules: `accounts-api:44-1dcebe6` of type `docker` with its artifacts, and `accounts-utils:1.1.0` of type `pypi` with the wheel |
| 43 | a `properties` object with the two environment variables that would be collected (`buildInfo.env.` is the prefix JFrog uses) |
| 44-45 | the end of the dictionary and the print as indented JSON |

```
$ cd /home/claude/work/series/docs/18/files && python3 make_build_info.py /tmp/d18-work/registry /tmp/d18-work/pkgs-art/accounts_utils-1.1.0-py3-none-any.whl > build-info.json && wc -l build-info.json && python3 -c "import json; d=json.load(open('build-info.json')); [print(m['id'], m['type'], len(m['artifacts']), 'artifact(s)') for m in d['modules']]"
75 build-info.json
accounts-api:44-1dcebe6 docker 5 artifact(s)
accounts-utils:1.1.0 pypi 1 artifact(s)
$ cd /tmp/d18-work/registry/blobs && sha1sum 7b/7b54d3d9343ceee85c70f3cbad05129ad8a801fa9fb1cbc911d7a94146378272 | cut -c1-40; grep -A3 '7b54d3d9343c' /home/claude/work/series/docs/18/files/build-info.json | grep sha1 | tr -d ' ,'
27d914567229fd63ded17ba2445af17505f78b04
"sha1":"27d914567229fd63ded17ba2445af17505f78b04"
$ cd /tmp/d18-work/pkgs-art && sha1sum accounts_utils-1.1.0-py3-none-any.whl | cut -c1-40; md5sum accounts_utils-1.1.0-py3-none-any.whl | cut -c1-32; sha256sum accounts_utils-1.1.0-py3-none-any.whl | cut -c1-64
5c64d013037590cb8e3dff4c1b60b18de6e0e0c5
05883fa7526fd9533c783dc2fd8bfcf8
406362dd7723103dd638dec8a5bc5e17188bb8ae6669b0aa9483cba76e29711e
```

**How to read this output:** (1) The script ran against the registry's data folder after the tag `44-1dcebe6` was pushed to `docker-virtual/accounts-api` and the wheel published; the record has 75 lines. The two modules are listed: the docker one with five artifacts (the config and four layers) and the pypi one with one. (2) The second command picks the layer `7b54d3d9343c` and prints its sha1 with `sha1sum` from the stored bytes: `27d914567229...`; the next line is the value in the JSON: the same. (3) The third command prints the three checksums of the wheel from the file: `5c64d013...` (sha1), `05883fa7...` (md5) and `406362dd...` (sha256), the values in the JSON. So **the record is only as trustworthy as the files it names**, and Artifactory insists on it: the JFrog "Build Upload" page (https://docs.jfrog.com/integrations/reference/uploadBuild) says that every artifact listed in a build must already exist with a matching sha1 and md5; that is why the pipeline publishes build info **after** the push, not before ([doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 2).

```
 1  {
 2    "version": "1.0.1",
 3    "name": "accounts-api-pipeline",
 4    "number": "44",
 5    "started": "2026-12-27T12:20:00.000+0000",
 6    "url": "https://jenkins.example.com/job/accounts-api-pipeline/44/",
 7    "vcs": [
 8      {
 9        "revision": "1dcebe6a0c5b4f0e9d1a7c2b3e4f5a6b7c8d9e0f",
10        "url": "https://github.com/example/accounts-api.git",
11        "branch": "main"
12      }
13    ],
14    "modules": [
15      {
16        "id": "accounts-api:44-1dcebe6",
17        "type": "docker",
18        "artifacts": [
19          {
20            "type": "json",
21            "name": "sha256__3af1cfa15b387559e8122a07acc56a8f0d3655528bedddd80ad554a776e68e2c",
22            "sha1": "570f267d8cda1e82f1576e1f881565f6e20e8cea",
23            "sha256": "3af1cfa15b387559e8122a07acc56a8f0d3655528bedddd80ad554a776e68e2c",
24            "md5": "e0abfe8af5c54f79426fc08cf8295916"
25          },
26          {
27            "type": "gz",
28            "name": "sha256__23f39afe744608c37a7b562f175b5251b410da21459f43abc43020d31281dec0",
29            "sha1": "7e73753269537bc1114ac9ebe3afad0c924b108a",
30            "sha256": "23f39afe744608c37a7b562f175b5251b410da21459f43abc43020d31281dec0",
31            "md5": "f63e36682f02ffda61681c54f58f0de2"
32          },
33          {
34            "type": "gz",
35            "name": "sha256__7b54d3d9343ceee85c70f3cbad05129ad8a801fa9fb1cbc911d7a94146378272",
36            "sha1": "27d914567229fd63ded17ba2445af17505f78b04",
37            "sha256": "7b54d3d9343ceee85c70f3cbad05129ad8a801fa9fb1cbc911d7a94146378272",
38            "md5": "9b6c1836d4a4e24b3bf6683a7615b3a2"
39          },
40          {
41            "type": "gz",
42            "name": "sha256__144774027a400c1b9f4f949e031531c9746c3121de350e1fadb7f76791fa5876",
43            "sha1": "1c9ace29392155b1c7f1eacf966d360878893093",
44            "sha256": "144774027a400c1b9f4f949e031531c9746c3121de350e1fadb7f76791fa5876",
45            "md5": "2aa5a100b0165459f5584526a682ab01"
46          },
47          {
48            "type": "gz",
49            "name": "sha256__009609bde2a1013a0cafee0c9de345e51b3cb431aedc673dd3230b147ebec822",
50            "sha1": "a53eceee3826d80e21bf6a4c466b4c39e5a58acf",
51            "sha256": "009609bde2a1013a0cafee0c9de345e51b3cb431aedc673dd3230b147ebec822",
52            "md5": "6c020cdc4a187c13d5a4da3171c73bd9"
53          }
54        ],
55        "dependencies": []
56      },
57      {
58        "id": "accounts-utils:1.1.0",
59        "type": "pypi",
60        "artifacts": [
61          {
62            "type": "whl",
63            "name": "accounts_utils-1.1.0-py3-none-any.whl",
64            "sha1": "5c64d013037590cb8e3dff4c1b60b18de6e0e0c5",
65            "sha256": "406362dd7723103dd638dec8a5bc5e17188bb8ae6669b0aa9483cba76e29711e",
66            "md5": "05883fa7526fd9533c783dc2fd8bfcf8"
67          }
68        ]
69      }
70    ],
71    "properties": {
72      "buildInfo.env.BUILD_NUMBER": "44",
73      "buildInfo.env.JOB_NAME": "accounts-api-pipeline"
74    }
75  }
```

**What each part does:** line 2 `version` is the format version of the record; lines 3-4 are the build name and number; line 5 the start time; line 6 the Jenkins URL of the run; lines 7-13 `vcs`: the commit `1dcebe6a0c...` (the full id is made-up; the series' short id is `1dcebe6`), the repository and the branch; line 14 starts `modules`; lines 15-56 are the docker module: id `accounts-api:44-1dcebe6`, type `docker`, the five files from line 19 to line 53 (each block has `type`, `name` as `sha256__<digest>`, `sha1`, `sha256` and `md5`), and `dependencies` at line 55 (empty here: a real `jf docker pull` of the base image during the build would list it); lines 57-69 the pypi module with the wheel; lines 71-74 `properties` with the two collected variables. In the real product the same record is stored in `artifactory-build-info` and shown on the Builds page; the file here proves the shape, not the screen.

**5. Promotion, and what it is not.** Doc 26 explained promotion in depth ([doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 3). In this pipeline it is the stage at lines 29-42 of the Jenkinsfile. What the JFrog build promotion page (https://docs.jfrog.com/artifactory/reference/promoteBuild) says: it changes the status of a build and can move or copy its artifacts (and optionally the dependencies) to a target repository, and set properties on them; all artifacts of all scopes are included by default and dependencies are not; the target may be a virtual repository (from version 5.7); the caller must be a privileged user, and from version 6.6 also have Deploy permission on the build; any evidence attached to the build is deleted by the promotion. For a single Docker image there is a direct call, from the JFrog "Promote Docker Image" page (https://docs.jfrog.com/integrations/reference/promotedockerimage), **sample based on the fields of that page, not run here** (the page shows the fields and no full example body):

```
POST https://artifactory.example.com/artifactory/api/docker/docker-local/v2/promote
{
  "targetRepo": "docker-release-local",
  "dockerRepository": "accounts-api",
  "tag": "44-1dcebe6",
  "copy": true
}
```

**What each part does:** the path names the **source** repository (`docker-local`); `targetRepo` is where the image goes; `dockerRepository` is the image name; `tag` the tag (if it is omitted the whole image name is promoted); `copy: true` keeps the source (the default `false` moves). The page lists the answers `200` (promoted), `400`, `401`, `403` (not enough permission) and `404` (image not found), and says the call needs Artifactory Pro or the container registry edition.

What promotion is **not**: it is not a rebuild and not a copy of 50 MB. It is a database operation that adds the same files to a second repository ([doc 26 section 2](26%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail)), which the stand-in's second push showed in miniature. And it is not a gate by itself: the gate is the person at `Approve prod` and the permission target that lets only a promotion user write to `docker-release-local` ([doc 26 section 6](26%20artifactory%20fundamentals_3.md#6-users-groups-permissions-and-access-tokens)).

**6. Retention and the promoted image.** Every pipeline run adds a tag. A build-discard rule (`jf rt build-discard`, or a retention policy) removes old builds; a cleanup policy removes packages not used for a while ([doc 26 section 5](26%20artifactory%20fundamentals_2.md#5-build-info-properties-promotion-and-retention) point 4). Two rules keep production safe: apply them to `docker-local`, not to `docker-release-local`, and keep at least as many builds as the oldest tag still running in a cluster, because a rollback by tag ([doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)) needs that tag to exist.

**7. Where doc 19's Deployment fits.** The Deployment of doc 19 names the image `artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6` and the Secret `artifactory-pull` ([section 2](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) point 7, [doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)). The Jenkinsfile of doc 24 sets the tag with `kubectl set image` in `deploy.sh`; doc 27 adds nothing to that, except that the tag now exists in two repositories and the build behind it is findable.

### Connecting back

The simple version had two stages and "nothing is built again". Point 1 is the two stages; point 3 ran them for real in a stand-in and showed the same digest in two repositories and the cost of the second repository (no layer file); point 4 made the **slip** of the factory story: a record with a name, a number, a commit and the checksums of every file; point 5 is the stamp "released", explained from the documentation and shown in two forms (the build promote and the Docker promote). The release manager's Monday question ("which commit is in production?") is answered by the record, and the rollback question ("what do we redeploy?") by the tags that retention left alone. [section 7](27%20artifactory%20with%20docker%20pip%20and%20jenkins_4.md#7-how-the-output-in-this-doc-was-actually-captured) says in one table what ran for real and what is a sample.
