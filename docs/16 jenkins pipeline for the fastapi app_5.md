# 16 — A Jenkins pipeline for the FastAPI app, part 5 of 7: the push, the deploy, and when things fail

Part 4 ([part 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md)) covered the start of the pipeline. This part covers the two ends of the checked build: what happens **after** the checks, the push of the image to Artifactory and the deploy to Kubernetes ([section 9](#9-pushing-to-artifactory-and-deploying-to-kubernetes)), and what happens when a stage **fails**: who is told, how the evidence is kept, how a bad deploy is undone ([section 10](#10-failure-handling-notifications-and-rollback)). No registry and no cluster exist here, so the push and the deploy are a mix of a real shell script run against a stand-in `kubectl` and labelled documentation samples with their source links. The failure section has a real finding: a mistake in the first version of the Jenkinsfile, found by a stand-in that follows the documented order of `post` blocks, and its fix.

**Common questions about this part, and where each one is answered:**

- How does the pipeline log in to Artifactory without writing the password anywhere? → [section 9](#9-pushing-to-artifactory-and-deploying-to-kubernetes)
- What does `kubectl set image` do, and how does `rollout status` decide success? → [section 9](#9-pushing-to-artifactory-and-deploying-to-kubernetes)
- Which credentials does the pipeline use, and what may each one do? → [section 9](#9-pushing-to-artifactory-and-deploying-to-kubernetes)
- What would the Helm version of the deploy look like? → [section 9](#9-pushing-to-artifactory-and-deploying-to-kubernetes)
- What happens to the later stages when one stage fails? → [section 10](#10-failure-handling-notifications-and-rollback)
- Why did the failure notification once find no PostgreSQL container to read the log from? → [section 10](#10-failure-handling-notifications-and-rollback)
- How do Slack and e-mail notifications work, and how does a bad deploy go back to the old version? → [section 10](#10-failure-handling-notifications-and-rollback)

---

## 9. Pushing to Artifactory and deploying to Kubernetes

### Simple version

After the checks, two things change the outside world. **Push**: the image is sent to the company's image store (Artifactory) under its tag. **Deploy**: Kubernetes is told "run this tag instead of the old one", waits until the new Pods are ready, and **goes back** to the old version if they never become ready. Production has one more gate: a person has to press a button first. All the passwords for these steps come from Jenkins' secret store and are never written in the Jenkinsfile.

### Real-life example

The finished parcel is handed to the warehouse (push), and a delivery slip is sent to the shop: "from now on put this parcel on the shelf instead of the old one". The shop checks that the new parcel really is on the shelf and, if the new one turns out to be broken, puts the old one back. For the main shop, the manager must sign the slip first.

### Real-world use case

Each merge to `main` reaches the dev cluster in minutes with no one typing a command, and production gets the **same image** after one click of a release manager. Nobody types the registry password, and the cluster permissions of the pipeline are limited to what it needs: updating one Deployment.

### Technical deep dive: the parts that could not run here are labelled

**1. What ran here and what did not.** There is no Artifactory, no registry and no cluster. The table says what each line of the two stages is.

| stage | command | here |
|---|---|---|
| `Push to Artifactory` | `docker login`, `docker push`, `docker logout` | **not run**: the runner replaces the lines by an echo; labelled sample below |
| `Deploy to dev` | `ci/deploy.sh accounts-dev` (`kubectl set image`, `rollout status`, `rollout undo`) | the **script** ran for real; `kubectl` was the stand-in `tools/stub-bin/kubectl` (not Kubernetes) |
| `Approve prod` | `input` | not run (a sample, see [doc 15 section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)) |
| `Deploy to prod` | the same script with `accounts-prod` | same as `Deploy to dev` |
| Helm alternative | `helm upgrade --install ... --set image.tag=` | not run: Helm is not installed here; sample |

**2. The credentials this pipeline uses.** The ids are the ones fixed in [doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) and [doc 14 section 4](14%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace). The ids are not secret, the values are.

| id | kind | bound to | used in | what it can do |
|---|---|---|---|---|
| `registry-creds` | user name and password (or user and access token) | `REG_USER`, `REG_PASS` | `Push to Artifactory` | push to the Docker repository of Artifactory |
| `kubeconfig-file` | secret file | `KUBECONFIG` (a temporary path) | `Deploy to dev` | act as `jenkins-deployer` in `accounts-dev` |
| `kubeconfig-prod-file` | secret file | `KUBECONFIG` | `Deploy to prod` | act as `jenkins-deployer` in `accounts-prod` |
| `git-https` | user name and token | the job's source setting | the checkout | read the repository |
| `api-token` | secret text | not used inside this Jenkinsfile | the receiver's call to Jenkins | start builds; kept outside Jenkins in the receiver's environment ([section 8](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)) |

**3. The push stage (labelled sample for the commands).** The stage in the Jenkinsfile:

```
withCredentials([usernamePassword(credentialsId: 'registry-creds',
                                  usernameVariable: 'REG_USER', passwordVariable: 'REG_PASS')]) {
    sh '''
        echo "$REG_PASS" | docker login "$REGISTRY" -u "$REG_USER" --password-stdin
        docker push "$IMAGE:$IMAGE_TAG"
        docker logout "$REGISTRY"
    '''
}
```

**What each line does:** line 1 asks Jenkins for the credential `registry-creds` and puts its two parts in the environment variables `REG_USER` and `REG_PASS`, **only inside the braces**; Jenkins masks the values in the log. Line 3 is the **single-quoted** shell block (`'''`): Groovy does not touch `$REG_PASS`, the shell expands it, so the secret never appears in a Groovy string ([doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) shows the warning Jenkins prints when a double-quoted string is used). `docker login ... --password-stdin` reads the password from the pipe, not from the command line, where `ps` could show it. Line 4 sends the image; its name has the registry host in front, so Docker knows where. Line 5 removes the stored login from the agent. The `when` line of the stage restricts it to `origin/main`, so a feature branch is built and tested but never pushed.

This is what the runner printed for build 44, where those lines are **replaced by an echo** (no registry here):

```
[Pipeline] { (Push to Artifactory)
+ echo [stand-in runner] not run here (no registry): echo  | docker login artifactory.example.com -u  --password-stdin
[stand-in runner] not run here (no registry): echo  | docker login artifactory.example.com -u  --password-stdin
+ echo [stand-in runner] not run here (no registry): docker push artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
[stand-in runner] not run here (no registry): docker push artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
+ echo [stand-in runner] not run here (no registry): docker logout artifactory.example.com
[stand-in runner] not run here (no registry): docker logout artifactory.example.com
[Pipeline] } (Push to Artifactory) ok in 0.0s
```

**How to read this output:** each `+ echo [stand-in runner] not run here ...` is the `sh -x` trace of the replacement and the next line is its output; the original command is spelled out after the label. The password variable is empty in this line because the runner has no credentials. Nothing was sent anywhere.

The documented output of a push, as a **sample from https://docs.docker.com/reference/cli/docker/image/push/, not run here** (the page's own example, with its own registry and image names):

```
The push refers to repository [registry-host:5000/myname/myimage]
195be5f8be1d: Pushed
latest: digest: sha256:edafc0a0fb057813850d1ba44014914ca02d671ae247107ca70c94db686e7de6 size: 4527
```

**How to read this output:** the first line names the repository the layers go to. Each layer line shows the first 12 characters of the layer's hash and its state (`Pushed` for a new one; `Layer already exists` when the registry has it, as it does for the base layers on every push after the first). The last line gives the **tag**, the **digest** (the SHA-256 of the image manifest: the immutable name of exactly this image) and the size of the manifest. For our image the tag would be `44-1dcebe6` and the registry path `artifactory.example.com/docker-virtual/accounts-api`. The real behaviour of the Docker client against a registry (what it sends, the token step) is shown with a stand-in registry in [doc 18 section 3](18%20artifactory%20with%20docker%20pip%20and%20jenkins_2.md#3-what-the-docker-client-really-sends-a-stand-in-registry-run-for-real), and the commands for Artifactory (login, tag, push, the repository names) are in [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory); the JFrog CLI form, with build information, in [doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion).

**4. Where the Artifactory promotion goes.** [doc 18 section 6](18%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion) adds a stage that marks the build as promoted from a test repository to a release repository. It belongs **after** `Approve prod` and **before** `Deploy to prod`: "this build is good enough for production", then deploy. This pipeline does not include it (one registry path is enough to teach the flow), and the place is the only thing doc 16 adds to doc 18's text.

**5. The deploy script.** The stage calls one script with the namespace as argument:

```
 1  #!/usr/bin/env bash
 2  # deploys $IMAGE:$IMAGE_TAG to the namespace in $1, and undoes the rollout when it does not become ready
 3  set -euo pipefail
 4  ns="$1"
 5  ref="${IMAGE}:${IMAGE_TAG}"
 6  kubectl -n "$ns" set image deployment/accounts-api accounts-api="$ref"
 7  if kubectl -n "$ns" rollout status deployment/accounts-api --timeout="${ROLLOUT_TIMEOUT:-180s}"; then
 8    echo "deployed $ref to $ns"
 9  else
10    echo "rollout of $ref failed in $ns, going back to the previous revision" >&2
11    kubectl -n "$ns" rollout undo deployment/accounts-api
12    kubectl -n "$ns" rollout status deployment/accounts-api --timeout="${ROLLOUT_TIMEOUT:-180s}"
13    exit 1
14  fi
```

**What each line does:** line 1 is the shebang and line 2 the purpose. Line 3 stops the script at the first error, unset variable or failed pipe. Line 4 takes the namespace (`accounts-dev` or `accounts-prod`) from the first argument. Line 5 builds the full image reference from the two variables the Jenkinsfile exports. Line 6 is the update: `kubectl -n <ns> set image deployment/accounts-api accounts-api=<image>` changes the image of the **container** named `accounts-api` inside the **Deployment** named `accounts-api` ([doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) keeps both names; the first is the kind and name, the second the container). Kubernetes then starts a rolling update ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)). Line 7 waits for it: `rollout status` returns success only when the new Pods are ready and the old ones are gone, and fails after the timeout (180 seconds unless `ROLLOUT_TIMEOUT` says otherwise). Line 8 prints success. Lines 9 to 13 are the failure path: a message on the error output, `rollout undo` (back to the previous revision), another `rollout status` to wait for the old version to be back, and exit code 1, so the stage **still fails** and the notification goes out ([section 10](#10-failure-handling-notifications-and-rollback)). The script has no `kubectl apply` on purpose: the cluster already has the Deployment ([doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)), and the pipeline only moves the image.

The documented shapes of the two outputs a real cluster prints, as a **sample from https://kubernetes.io/docs/concepts/workloads/controllers/deployment/, not run here** (the page's own example Deployment `nginx-deployment`, with its own image):

```
$ kubectl set image deployment/nginx-deployment nginx=nginx:1.16.1
deployment.apps/nginx-deployment image updated

$ kubectl rollout status deployment/nginx-deployment
Waiting for rollout to finish: 2 out of 3 new replicas have been updated...
deployment "nginx-deployment" successfully rolled out
```

**How to read this output:** the first command changes the Pod template of the Deployment (`nginx=nginx:1.16.1` means "container `nginx` gets this image"); the answer says the object was updated, **not** that the Pods are running. The second command watches the rollout and repeats a progress line while it is going on (2 out of 3 new replicas updated), then prints the success line when it is complete. A rollout that never completes prints no success line and `kubectl` exits with a non-zero code when the timeout is reached, which is what the script tests with `if`. The rolling update itself, the readiness probe that decides "ready", and `maxSurge` and `maxUnavailable` are in [doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) and [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup).

**6. The deploy script, run for real with a stand-in `kubectl`.** The stand-in `tools/stub-bin/kubectl` (in [section 11](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_6.md#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)) accepts exactly the three commands the script uses and keeps a list of revisions in a file. It is **not Kubernetes** and says so in every line it prints. Build 44 (a good rollout):

```
[Pipeline] { (Deploy to dev)
+ ci/deploy.sh accounts-dev
[stand-in kubectl, not Kubernetes] -n accounts-dev set image deployment/accounts-api accounts-api=artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
deployment.apps/accounts-api image updated
[stand-in kubectl] the deployment in accounts-dev now runs artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
[stand-in kubectl, not Kubernetes] -n accounts-dev rollout status deployment/accounts-api --timeout=180s
Waiting for rollout to finish: 1 out of 3 new replicas have been updated...
deployment "accounts-api" successfully rolled out
[stand-in kubectl] the deployment in accounts-dev now runs artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
deployed artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6 to accounts-dev
[Pipeline] } (Deploy to dev) ok in 0.1s
```

**How to read this output:** `ci/deploy.sh accounts-dev` is the command. The lines starting `[stand-in kubectl, not Kubernetes]` are what the stand-in prints to the error output for every call it gets (the arguments the script passed). `deployment.apps/accounts-api image updated`, `Waiting for rollout to finish: 1 out of 3 new replicas have been updated...` and `deployment "accounts-api" successfully rolled out` copy the **shape** of the documentation sample above, with the names of this series; they were written by the stand-in, not by a cluster. `[stand-in kubectl] the deployment in accounts-dev now runs ...:44-1dcebe6` is the stand-in's own bookkeeping, and the last line is the script's success message. What this run proves is the **shell logic** of `deploy.sh`: it passed the right namespace, deployment, container and image to `kubectl`, and took the success path.

**7. What the pipeline's service account may do (reference, not run here).** The kubeconfig stored as `kubeconfig-file` belongs to the ServiceAccount `jenkins-deployer`, with a Role `deployer` that allows reading and **patching** Deployments, reading Pods, logs and events, and managing Jobs in one namespace ([doc 13 section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) shows the file and its simulation). `set image` and `rollout undo` are patches, so they are allowed; deleting a namespace or reading a Secret is not. One kubeconfig per environment means a leaked dev credential cannot touch `accounts-prod`, which is why there are two ids. The file credential is written by Jenkins to a temporary file whose path is in `KUBECONFIG`, and `kubectl` reads that variable by itself, so no `--kubeconfig` flag appears in any command.

**8. The approval and the production deploy.** `Approve prod` uses the declarative `input` directive: `message 'Deploy this build to accounts-prod?'`, a `submitter` group, `submitterParameter 'APPROVER'` so the name of the person is recorded, a one hour `timeout` (nobody answers: the build is aborted, production untouched) and `beforeInput true` so the `when` is checked **before** the pause (a feature branch never waits for a human). The stage is explained line by line in [section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line), and [doc 15 section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input) shows `input` answered and aborted in the runner of doc 15 (a stand-in). Here it was not run: the runner of this doc ignores `input`. `Deploy to prod` is then the same script with the other credential and the other namespace.

**9. The Helm alternative (labelled sample, not run here).** Doc 13 also ships a Helm chart ([doc 13 section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)). A team that deploys with Helm replaces the line `ci/deploy.sh accounts-dev` by one command; it is shown here for comparison, not run (Helm is not installed on this machine):

```
helm upgrade --install accounts-api chart/accounts-api -n accounts-dev --create-namespace \
    -f chart/accounts-api/values-dev.yaml --set image.tag="$IMAGE_TAG" --atomic --wait
```

**What each line does:** `helm upgrade --install accounts-api chart/accounts-api` upgrades the **release** named `accounts-api` from the chart folder, or installs it when it does not exist yet (`--install`), so the same command works the first time and every later time. `-n accounts-dev --create-namespace` names the namespace and creates it if missing. `-f values-dev.yaml` takes the settings of the dev environment. `--set image.tag="$IMAGE_TAG"` overrides one value, the image tag, with the tag of this build (the double quotes are fine here because the variable is not a secret). `--wait` waits until the resources are ready; `--atomic` rolls the release back by itself when the upgrade fails (the current reference page of `helm upgrade` documents the newer name `--rollback-on-failure` and does not list `--atomic`; [doc 13 section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases) says the same and shows both; source: https://helm.sh/docs/helm/helm_upgrade/). The manual undo is `helm rollback accounts-api -n accounts-dev`. The reason this doc's Jenkinsfile uses `kubectl set image` and not Helm is that it needs a smaller set of permissions: Helm keeps its release records as Secrets, so its role must be wider ([doc 13 section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)).

**10. The tag in three places.** The same string `44-1dcebe6` names the image at build time ([section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it)), appears in the registry as the tag of the pushed image, and is the value `set image` or `--set image.tag=` gives the cluster. Because it is the only name that is used, the cluster, the registry and the build log can always be matched to each other, and a rollback is "use the previous tag".

### Connecting back

The simple version said the push sends the image to the store, the deploy tells Kubernetes to use the new tag and waits, goes back if it fails, and the secrets stay out of the file. The credentials table says which secret does which job; the single-quoted shell block is the reason the password never reaches the log; `deploy.sh` is the whole deploy in nine lines, with the rollback on its failure branch; and the run with the stand-in shows that the script's logic does what the paragraph says, while the labelled samples show what a real registry and a real cluster print. The parcel example fits: the manager's signature is the `input` stage, and the warehouse is the one place where the image gets its final name.

---

## 10. Failure handling, notifications and rollback

### Simple version

Things go wrong, so the pipeline decides **in advance** what to do. A failing stage stops the line: nothing after it runs. Then a closing section runs: it tells the team (Slack and e-mail), prints the last lines of the database log (the most useful clue for a failed test) and cleans up the temporary containers. If the new version is already deployed and does not become healthy, the pipeline puts the old version back by itself. In every case, the old version is still there, because every build has its own tag.

### Real-life example

A restaurant kitchen with a fire drill. When the oven fails, the cook stops the order, a bell rings in the office (notification), the cook writes down what the oven was doing (the log), the kitchen is tidied (cleanup), and the dish that was already on the table keeps being served until a replacement is ready. The order of those steps matters: if the kitchen is tidied **before** the cook writes down what the oven was doing, the evidence is gone.

### Real-world use case

A deploy to the dev cluster fails at 02:00 because the new image crashes at start-up. Nobody is awake. The pipeline waits for the rollout, sees it never completes, runs `kubectl rollout undo` and leaves the old Pods serving. In the morning the team finds a red build, a Slack message with the build link, and a dev environment that never stopped working.

### Technical deep dive: ran for real, notifications are labelled samples

**1. What "a stage failed" means.** In a declarative pipeline a stage fails when a step in it fails: an `sh` step fails when the shell block exits with a non-zero code, and Jenkins runs the block with `-e`, so the **first failing line stops the block**. The runs of this doc show the same chain each time: a tool prints an error, `ERROR: script returned exit code N`, the stage is marked failed, and every later stage prints `skipped due to earlier failure(s)` ([section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) shows the six cases as a table and as a diagram). The pipeline then runs its `post` section.

![Where a build can stop](../diagrams/doc16_failure_paths.png)

**How to read this diagram:** each row is one place a build can stop. The first column is the stage, the second what failed (the exit code of the tool: `ruff` 1; `pytest` 4 when it could not even start, as in build 43; `init_db.py` 1 or `curl` 22 in the smoke test), the third what the pipeline does. Red rows stop before anything leaves the agent; amber rows have already pushed an image (the registry keeps it; nothing is deployed), or have started a deploy (so the script undoes it). The grey row, `Approve prod`, is a different kind: nobody answers within an hour, the stage is aborted and production is untouched. The footer is the rule for all rows: the failure steps run, then `cleanup`.

**2. The `post` section of the Jenkinsfile.** These are lines 150 to 169 of the file ([section 12](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line) shows all of it):

```
post {
    success {
        slackSend channel: '#accounts-ci', color: 'good',
                  message: "OK ${env.JOB_NAME} ${env.IMAGE_TAG} (${env.BUILD_URL})"
    }
    failure {
        sh 'docker logs --tail 30 "$PG_NAME" || true'
        mail to: 'accounts-team@example.com',
             subject: "FAILED ${env.JOB_NAME} #${env.BUILD_NUMBER}",
             body: "See ${env.BUILD_URL}console"
        slackSend channel: '#accounts-ci', color: 'danger',
                  message: "FAILED ${env.JOB_NAME} ${env.IMAGE_TAG} (${env.BUILD_URL})"
    }
    cleanup {
        sh '''
            docker rm -f "$PG_NAME" "$SMOKE_NAME" || true
            docker image rm "$IMAGE:$IMAGE_TAG" || true
        '''
    }
}
```

**What each part does:** `post` is the "afterwards" box of the whole pipeline ([doc 15 section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)). The `success` block runs only when everything passed: one Slack message with a green colour, the job name, the image tag and the build link. The `failure` block runs only when the build failed, and has three steps. First, it prints the **last 30 lines of the PostgreSQL container's log** (`|| true` so a missing container does not turn a failed build into a second failure). Second, it sends an e-mail (`mail` step: `to`, `subject`, `body`). Third, a red Slack message with the tag and the link. The `cleanup` block removes the database container and the smoke container and the local image; it is the last block on purpose: `cleanup` runs **after every other post condition**, so everything above can still read the containers. The `|| true` means "it is fine if it is already gone". Each block is on its own lines: two blocks on one line are read by Groovy as one expression and fail ([doc 15 section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)).

**3. A real mistake that the first version contained, and how it was found.** The first version of the file had the clean-up in `post { always { ... } }`, written **before** `failure`. The documented order of the post conditions is `always` first and `cleanup` last ([doc 15 section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure) has the table and a run that prints the order). So when a test failed, `always` removed the database container, and **then** `failure` tried to read its log. The stand-in runner of this doc (`run_stage.py`) ran `failure` before `always` by its own simplification, so builds 41 to 45 never showed the problem. The doc 14 mini runner follows the documented order, and a run of it on the commit with the import-path mistake (the `lint-clean` tag, the same cause as build 43) showed it:

```
[Pipeline] { (Test)
[Pipeline] sh
[... start of the PostgreSQL container and the wait, as in build 43 ...]
+ .venv/bin/pytest --junitxml=reports/junit.xml
ImportError while loading conftest '/tmp/d16-mr-ws3/tests/conftest.py'.
tests/conftest.py:15: in <module>
    from app.dependencies import engine
E   ModuleNotFoundError: No module named 'app'
ERROR: script returned exit code 4
[... the six later stages, each "skipped due to earlier failure(s)", cut ...]
[Pipeline] { (Declarative: Post Actions)
[Pipeline] sh
+ docker rm -f d16-pg-minirunner-accounts-api-pipeline-4 d16-smoke-minirunner-accounts-api-pipeline-4
d16-pg-minirunner-accounts-api-pipeline-4
+ docker image rm artifactory.example.com/docker-virtual/accounts-api:4-9ea027e
Error response from daemon: No such image: artifactory.example.com/docker-virtual/accounts-api:4-9ea027e
+ true
[Pipeline] sh
+ docker logs --tail 30 d16-pg-minirunner-accounts-api-pipeline-4
Error response from daemon: No such container: d16-pg-minirunner-accounts-api-pipeline-4
+ true
[Pipeline] echo
[stand-in] mail to accounts-team@example.com, subject: FAILED accounts-api-pipeline #4
[Pipeline] echo
[stand-in] slackSend to #accounts-ci (danger): FAILED accounts-api-pipeline 4-9ea027e (null)
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:** the first lines are the end of the `Test` stage: pytest cannot import `app`, exit code 4 (pytest uses 4 for "the command was used wrongly or could not start"), and the six later stages are skipped. Then the `Declarative: Post Actions` stage (Jenkins' name for the `post` section) runs its blocks in this order: **first** `docker rm -f d16-pg-minirunner-...-4`, which removed the database container (the line below it is the name docker printed); **then** `docker image rm` (no such image: the image was never built; the `|| true` after it absorbs the error); **then** `docker logs --tail 30 d16-pg-...`, which answers `Error response from daemon: No such container`. The notification steps ran afterwards, with the stand-in outputs `[stand-in] mail to ...` and `[stand-in] slackSend ...`. The log the team needs most was thrown away one step before it was read. The fix is the one-word change `always` to `cleanup`, and moving the block to the end of the file (commit `e8adbd6`). The same run after the fix:

```
[Pipeline] { (Test)
[Pipeline] sh
[... start of the PostgreSQL container and the wait, as in build 43 ...]
+ .venv/bin/pytest --junitxml=reports/junit.xml
ImportError while loading conftest '/tmp/d16-mr-ws4/tests/conftest.py'.
tests/conftest.py:15: in <module>
    from app.dependencies import engine
E   ModuleNotFoundError: No module named 'app'
ERROR: script returned exit code 4
[... the six later stages, each "skipped due to earlier failure(s)", cut ...]
[Pipeline] { (Declarative: Post Actions)
[Pipeline] sh
+ docker logs --tail 30 d16-pg-minirunner-accounts-api-pipeline-5
initdb: hint: You can change this by editing pg_hba.conf or using the option -A, or --auth-local and --auth-host, the next time you run initdb.
syncing data to disk ... ok
[... 26 more lines of the PostgreSQL log cut ...]
2026-12-27 17:53:24.521 UTC [40] LOG:  database system was shut down at 2026-12-27 17:53:24 UTC
2026-12-27 17:53:24.524 UTC [1] LOG:  database system is ready to accept connections
[Pipeline] echo
[stand-in] mail to accounts-team@example.com, subject: FAILED accounts-api-pipeline #5
[Pipeline] echo
[stand-in] slackSend to #accounts-ci (danger): FAILED accounts-api-pipeline 5-9ea027e (null)
[Pipeline] sh
+ docker rm -f d16-pg-minirunner-accounts-api-pipeline-5 d16-smoke-minirunner-accounts-api-pipeline-5
d16-pg-minirunner-accounts-api-pipeline-5
+ docker image rm artifactory.example.com/docker-virtual/accounts-api:5-9ea027e
Error response from daemon: No such image: artifactory.example.com/docker-virtual/accounts-api:5-9ea027e
+ true
[Pipeline] }
[Pipeline] // stage
[Pipeline] }
[Pipeline] // node
[Pipeline] End of Pipeline
Finished: FAILURE
```

**How to read this output:** the `post` stage now runs, in order: `docker logs --tail 30 ...` prints the start-up log of the container (the first and the last lines are shown, the middle cut), then the stand-in mail and Slack lines, and **only then** `docker rm -f ...` and `docker image rm ...` (the `Error response from daemon: No such image` line is expected: the failed build never made an image, and `|| true` absorbs it). The same text, `docker logs` before `docker rm`, is what `run_stage.py` now does too (it runs `always`, then `failure` or `success`, then `cleanup`).

The mini runner is a stand-in for Jenkins and it implements the order that the Jenkins documentation gives; that the **real** Jenkins prints the same order was not seen here. That is the reason this section says "documented order" and not "observed in Jenkins".

**4. What the runner printed when everything went well (stand-in, labelled).** The runner of doc 14 can run the whole Jenkinsfile as Groovy. On a branch that is not `main` the push and deploy stages are skipped by their `when` condition. The lines that matter, from a real run (the long outputs of the stages cut; `[stand-in]` lines are the stand-in steps, and the `(null)` is the build link that this runner does not set):

```
exported from outside: GIT_COMMIT=e8adbd6bc2fa2df9fadf4759eb62054effac0e7a GIT_BRANCH=origin/dev IMAGE_TAG=6-e8adbd6
[minirunner] STAND-IN, not Jenkins. job=accounts-api-pipeline build=#6 workspace=/tmp/d16-mr-ws
Started by minirunner
Running on stand-in-agent (label docker && python) in /tmp/d16-mr-ws
[Pipeline] { (Checkout)
[Pipeline] { (Install)
[Pipeline] { (Lint)
All checks passed!
[Pipeline] { (Test)
======================== 24 passed, 1 warning in 16.38s ========================
[Pipeline] { (Build image)
built sha256:4ba503c4a0d1ed0e4b0520c14b4f38b528bc19c557c06497d9984d6fb79aeec0 215155636 bytes
[Pipeline] { (Smoke test)
smoke test passed for artifactory.example.com/docker-virtual/accounts-api:6-e8adbd6
[Pipeline] { (Push to Artifactory)
Stage "Push to Artifactory" skipped due to when conditional
[Pipeline] { (Deploy to dev)
Stage "Deploy to dev" skipped due to when conditional
[Pipeline] { (Approve prod)
Stage "Approve prod" skipped due to when conditional
[Pipeline] { (Deploy to prod)
Stage "Deploy to prod" skipped due to when conditional
[Pipeline] { (Declarative: Post Actions)
[stand-in] slackSend to #accounts-ci (good): OK accounts-api-pipeline 6-e8adbd6 (null)
+ docker rm -f d16-pg-minirunner-accounts-api-pipeline-6 d16-smoke-minirunner-accounts-api-pipeline-6
+ docker image rm artifactory.example.com/docker-virtual/accounts-api:6-e8adbd6
Finished: SUCCESS
```

**How to read this output:** the first line says what was exported from outside (the stand-in runner cannot pass the values of `env.X` assignments between stages, so the tag was computed beforehand; the Jenkinsfile assigns the same value again, see [section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)). Each `{ (Stage)` line opens a stage, and the lines in between are the results that show it worked: `All checks passed!`, `24 passed`, `built sha256:...`, `smoke test passed for ...:6-e8adbd6`. The four stages that change the world print `skipped due to when conditional`, because the branch is `origin/dev`, not `origin/main`: this is the line that proves a feature branch is tested and built but **never pushed or deployed**. The `post` stage runs the success Slack stand-in first and the clean-up last, in the documented order.

**5. Notifications (labelled samples, not run here).** Two kinds of messages go out on failure. **Slack:** the `slackSend` step comes from the Slack plugin, and its page (https://plugins.jenkins.io/slack/) says it needs a Slack app with a bot token, stored in Jenkins as a **secret text credential** and selected in the Slack settings of the system configuration, a default channel, and the bot invited into the channel. The page gives this shape of use, with a colour and a message, and optionally a channel:

```
slackSend color: "good", message: "Message from Jenkins Pipeline"
slackSend(channel: "#general", attachments: attachments)
```

**What each line does (sample from https://plugins.jenkins.io/slack/, not run here):** line 1 posts a message with the green side bar (`good`) to the default channel; the second example of the page uses a hex colour, `'#ff0000'`, inside an attachment. Line 2 posts to a named channel and sends structured attachments (a list of maps with `text`, `fallback` and `color`). In this Jenkinsfile the call has `channel`, `color` and `message`, with the job name, the tag and the build link in a **double-quoted** string: that is fine here because none of those values is a secret (the rule of [doc 15 section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) is about credentials only).

**E-mail:** the `mail` step (https://www.jenkins.io/doc/pipeline/steps/workflow-basic-steps/) has the parameters `subject` and `body` (required), and `to`, `cc`, `bcc`, `from`, `replyTo`, `charset` and `mimeType` (optional). An administrator normally has to configure the outgoing mail server of the Jenkins controller; the reference page lists only the parameters, so that is described here from general practice, not verified. In this doc the steps were run as the `[stand-in]` lines above (`tools/minirunner-lib/vars/mail.groovy` and `slackSend.groovy`, shown in [section 11](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_6.md#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)), which print the message instead of sending it. No message was sent to anyone. The e-mail address and the channel name are made up.

**6. Rollback, level 1: the deploy script undoes its own failed rollout.** [section 9](#9-pushing-to-artifactory-and-deploying-to-kubernetes) showed `ci/deploy.sh`: when `rollout status` does not succeed, the script runs `kubectl rollout undo` and waits for the old version. Build 45 was a deliberate failure of the stand-in rollout of the new tag, with the stand-in `kubectl` (not Kubernetes; the failing rollout was made by an environment variable of the stand-in), run for real through the script:

```
[Pipeline] { (Deploy to dev)
+ ci/deploy.sh accounts-dev
[stand-in kubectl, not Kubernetes] -n accounts-dev set image deployment/accounts-api accounts-api=artifactory.example.com/docker-virtual/accounts-api:45-1dcebe6
deployment.apps/accounts-api image updated
[stand-in kubectl] the deployment in accounts-dev now runs artifactory.example.com/docker-virtual/accounts-api:45-1dcebe6
[stand-in kubectl, not Kubernetes] -n accounts-dev rollout status deployment/accounts-api --timeout=180s
Waiting for rollout to finish: 1 out of 3 new replicas have been updated...
error: timed out waiting for the condition
rollout of artifactory.example.com/docker-virtual/accounts-api:45-1dcebe6 failed in accounts-dev, going back to the previous revision
[stand-in kubectl, not Kubernetes] -n accounts-dev rollout undo deployment/accounts-api
deployment.apps/accounts-api rolled back
[stand-in kubectl] the deployment in accounts-dev now runs artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
[stand-in kubectl, not Kubernetes] -n accounts-dev rollout status deployment/accounts-api --timeout=180s
Waiting for rollout to finish: 1 out of 3 new replicas have been updated...
deployment "accounts-api" successfully rolled out
[stand-in kubectl] the deployment in accounts-dev now runs artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
[Pipeline] } (Deploy to dev) FAILED in 0.3s
```

**How to read this output:** the first three lines are the same as a good deploy: `set image` to the tag `45-1dcebe6`, then `rollout status`. This time `rollout status` printed `error: timed out waiting for the condition` and exited non-zero. The script printed its message (`rollout of ...:45-1dcebe6 failed in accounts-dev, going back to the previous revision`) to the error output and ran `rollout undo`; the stand-in answered `deployment.apps/accounts-api rolled back` and its own line shows the deployment is back on `44-1dcebe6`; the second `rollout status` succeeded. The last line, `Deploy to dev FAILED in 0.3s`, matters: **the stage still fails** after a successful undo, because the new version did not go out, and the team must hear about it. (The words of the undo line and of the timeout error are the stand-in's; the real `kubectl` wording was not checked here. [doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) shows a documentation sample of `rollout undo` and `rollout history`.)

![Rollback works because every build has its own tag](../diagrams/doc16_rollback.png)

**How to read this diagram:** left, the state before the deploy: the Deployment runs `44-1dcebe6` and is ready (green). The arrow `set image` leads to the red box: the Deployment now wants `45-1dcebe6`, which never becomes ready. The amber arrow `kubectl rollout undo` leads to the green box at the bottom: `44-1dcebe6` again. Two notes explain why it works: the old ReplicaSet of the Deployment is still there, so undo only changes which one is wanted ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)); and, in red, the reason the tag scheme of [section 4](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install) exists: with a tag like `latest` the old image would already have been overwritten.

**7. Rollback, level 2 and 3: by hand, and by deploying an older tag.** Three situations are not covered by the automatic undo, and each has a documented answer:

| situation | what to do | where |
|---|---|---|
| the rollout "succeeded" but the new version has a bug that shows later | `kubectl -n accounts-dev rollout undo deployment/accounts-api` (previous revision) or `--to-revision=N` | [doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history), [doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) |
| the release was installed with Helm | `helm rollback accounts-api -n accounts-dev` (the release history is kept by Helm) | [doc 13 section 8](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases) |
| the cluster has changed more than the image, or the revision history is gone | deploy a **known good tag again**: run `kubectl set image ... accounts-api=artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6`, which works because that tag still exists in the registry | [doc 17 section 2](17%20artifactory%20fundamentals_1.md#2-why-not-a-file-share-versions-immutability-checksums-and-the-audit-trail) (immutable tags), [doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory) |

**What each row means:** the first row is the everyday case; the second is the Helm version of it; the third is the reason for **never overwriting a tag**: a known good image can always be redeployed by its name. A pipeline could offer a build parameter `IMAGE_TAG` that skips the build stages and only deploys; this Jenkinsfile does not, to keep the example small. **What rollback cannot do:** undo a database change. The Accounts API has no migrations of its own ([doc 13 section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version)), so the image changes in this doc are always safe to go back from; a real application with migrations needs its migrations to be written so that the old version still works with the new schema.

**8. Time limits and the other ways a build ends.** The `options` block (lines 5 to 10 of the Jenkinsfile) sets `timeout(time: 30, unit: 'MINUTES')` for the whole build, so a hung test cannot hold an agent for ever; `disableConcurrentBuilds()` queues a second build of the same job instead of running two at once (two builds sharing one set of workspace files and one cluster would be a mess); `buildDiscarder(logRotator(numToKeepStr: '30'))` keeps the last 30 builds. The approval stage has its own one-hour timeout. A build can also be **aborted** by a person; `post` then runs `aborted` and `cleanup`, so the containers are still removed. Retrying a flaky step with `retry` can hide real failures ([doc 15 section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)), so this pipeline has no `retry`: a test that fails once is a test to look at.

**9. Reading a failed build, in order.** The same order as [doc 15 section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures): (1) the build page says which stage is red; (2) the console log of that stage shows the first `ERROR` line, and the line above it is the command (`+ ...` from `sh -x`); (3) the lines **above** the error are usually the cause (the traceback of the first failed import, the first failing test, the PostgreSQL log); (4) the Slack message links to the console log, so nobody has to search for the build.

### Connecting back

The simple version said a failure stops the line, the closing section tells people, saves the evidence and cleans up, and a bad deploy goes back by itself. The diagram shows where each kind of failure stops; the two `post` runs show the evidence being thrown away in the wrong order and kept in the right one; build 45 shows the undo and the stage that still fails; and the tag scheme is why the old version is always there. The fire-drill example fits exactly: the cook who tidies before writing down what the oven was doing loses the evidence.
