# 12 — kubectl and troubleshooting, part 2 of 4: ImagePullBackOff, CrashLoopBackOff and Pending

Part 1 gave the commands ([section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)), the kubeconfig ([section 3](12%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)) and the method ([section 4](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs)): read `get pods`, then events, then `describe`, then logs, and only then change the YAML. This part applies the method to the three failures that stop a Pod **before it is serving**: the image cannot be fetched ([section 5](#5-imagepullbackoff)), the program starts and dies again and again ([section 6](#6-crashloopbackoff)), and the Pod is never placed on a machine ([section 7](#7-pending-no-room-or-no-storage)). Every case follows the same shape: the broken file, what the cluster would print (a labelled sample), the same failure proved for real in plain Docker where that is possible, the reading, and the one-line fix. The Deployment is the Accounts API of [doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api), written the same way as in [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line).

**Common questions about this part, and where each one is answered:**

- What does the Deployment YAML of the six cases look like, line by line? → [section 5](#5-imagepullbackoff)
- Why is `ErrImagePull` followed by `ImagePullBackOff`, and what are the three usual causes? → [section 5](#5-imagepullbackoff)
- What does `docker run` print for a tag that does not exist, and for a registry that needs a login? → [section 5](#5-imagepullbackoff)
- What is `imagePullPolicy`, and why does `:latest` behave differently? → [section 5](#5-imagepullbackoff)
- Why does a Pod crash with exit code 3 and why does a typo in `command` cause it? → [section 6](#6-crashloopbackoff)
- What is the back-off in `CrashLoopBackOff`, in seconds, and when does it reset? → [section 6](#6-crashloopbackoff)
- Why do I need `kubectl logs --previous`, and what do the exit codes mean? → [section 6](#6-crashloopbackoff)
- What does the scheduler compare when it says `Insufficient cpu`, and do limits count? → [section 7](#7-pending-no-room-or-no-storage)
- A Pod is `Pending` and its PersistentVolumeClaim is `Pending` too: what is the check? → [section 7](#7-pending-no-room-or-no-storage)

---

## 5. ImagePullBackOff

### Simple version

Before a container can run, the machine must **fetch its image** from a registry ([doc 01 section 6](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)). If the fetch fails, Kubernetes does not give up: it tries again, waiting longer each time. While waiting, the Pod shows `ImagePullBackOff` ("I could not fetch the image, I am waiting before trying again"). Right after a failed attempt it shows `ErrImagePull`. The three usual reasons are a **tag that does not exist**, a **name that is wrong**, and a **private registry that wants a login** the cluster did not get.

### Real-life example

Ordering a part from a warehouse by its catalogue number. If you write a number that does not exist, the warehouse answers "no such item". If it is a members-only warehouse and you give no membership card, it answers "not allowed". Both times the delivery driver (the kubelet) goes back, waits a while, and tries the same order again, which fails the same way, until you correct the order.

### Real-world use case

The pipeline of [doc 16 section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) builds `accounts-api:42-3f9c1ab`, pushes it to `artifactory.example.com/docker-virtual/`, then tells the cluster to use that tag. If the push step failed silently, or the tag in the deployment file has a typo, or the cluster has no pull credentials for the private repository ([doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)), the new Pods sit in `ImagePullBackOff` while the old Pods keep serving, because the rolling update ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) does not remove an old Pod until a new one is ready. The release is stuck, not down.

### Technical deep dive

**1. The broken manifest.** One line differs from the working file: the tag `1.0.1` was never pushed. The file is the complete Deployment of the Accounts API in its smallest form; the five other cases reuse it, so it is explained once here.

```
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8  spec:
 9    replicas: 2
10    selector:
11      matchLabels:
12        app.kubernetes.io/name: accounts-api
13    template:
14      metadata:
15        labels:
16          app.kubernetes.io/name: accounts-api
17      spec:
18        containers:
19          - name: accounts-api
20            image: artifactory.example.com/docker-virtual/accounts-api:1.0.1  # this tag was never pushed
21            ports:
22              - name: http
23                containerPort: 8000
24            readinessProbe:
25              httpGet:
26                path: /docs
27                port: http
28              periodSeconds: 5
29            resources:
30              requests:
31                cpu: 100m
32                memory: 128Mi
33              limits:
34                memory: 256Mi
```

**What each part does:**

- Lines 1 and 2: `apiVersion: apps/v1` and `kind: Deployment`: the type of object ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)).
- Lines 3 to 7, `metadata`: the name `accounts-api`, the namespace `accounts-dev`, and a label `app.kubernetes.io/name: accounts-api`, the name tag that Services and tools use to find these objects ([doc 10 section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)).
- Line 9, `replicas: 2`: keep two copies running ([doc 09 section 5](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)).
- Lines 10 to 12, `selector.matchLabels`: the Deployment owns the Pods that carry exactly this label. It must match the label in the Pod template (line 16) or the API server rejects the object.
- Lines 13 to 16, `template.metadata.labels`: the label every Pod made from this template gets.
- Lines 18 and 19: one container, named `accounts-api`.
- **Line 20, `image:`**: the line this case is about. The name is `registry/repository:tag`; `artifactory.example.com` is the registry host, `docker-virtual/accounts-api` the repository path and `1.0.1` the tag ([doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)). The comment says the tag does not exist.
- Lines 21 to 23: the container listens on port 8000 and the port is named `http`, so Services and probes can say `http` instead of a number.
- Lines 24 to 28, `readinessProbe`: the kubelet calls `GET /docs` on the named port every 5 seconds; the Pod only receives traffic while that answers 200 to 399 ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)). [section 8](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe) breaks this line.
- Lines 29 to 34, `resources`: the **request** (`cpu: 100m`, `memory: 128Mi`) is what the scheduler reserves; the **limit** (`memory: 256Mi`) is the ceiling the kernel enforces ([doc 09 section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)). [section 7](#7-pending-no-room-or-no-storage) breaks the request and [section 9](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled) breaks the limit.

**2. What the cluster prints.** Two Pods, neither starting. The block below is a **sample**: the column layout and the status words come from the Kubernetes documentation, and the wording of the event lines follows the pages named under it, with this project's names put in (Pod names and ages are illustrative).

```
$ kubectl get pods -n accounts-dev
NAME                            READY   STATUS             RESTARTS   AGE
accounts-api-6d8f7c9b54-4xk2p   0/1     ImagePullBackOff   0          94s
accounts-api-6d8f7c9b54-q7m8z   0/1     ErrImagePull       0          94s

$ kubectl describe pod accounts-api-6d8f7c9b54-4xk2p -n accounts-dev
...
Events:
  Type     Reason     Age                From               Message
  ----     ------     ----               ----               -------
  Normal   Scheduled  95s                default-scheduler  Successfully assigned accounts-dev/accounts-api-6d8f7c9b54-4xk2p to worker-2
  Normal   Pulling    41s (x4 over 94s)  kubelet            Pulling image "artifactory.example.com/docker-virtual/accounts-api:1.0.1"
  Warning  Failed     41s (x4 over 94s)  kubelet            Failed to pull image "...accounts-api:1.0.1": ... failed to resolve reference ...: not found
  Warning  Failed     41s (x4 over 94s)  kubelet            Error: ErrImagePull
  Normal   BackOff    14s (x6 over 94s)  kubelet            Back-off pulling image "artifactory.example.com/docker-virtual/accounts-api:1.0.1"
  Warning  Failed     14s (x6 over 94s)  kubelet            Error: ImagePullBackOff
```

*sample, wording after https://spacelift.io/blog/kubernetes-imagepullbackoff , https://sysdig.com/?p=54936 and https://repost.aws/knowledge-center/eks-pod-status-errors , with the names of this project; not run here. The long message is shortened with "..." where the sources' text is long.*

**How to read this output.** First, `get pods`: `READY 0/1` (no container is ready), `RESTARTS 0` (the container never even started, so nothing restarted: this tells you it is **not** a crash), and the two status words alternate between `ErrImagePull` (a pull attempt has just failed) and `ImagePullBackOff` (waiting before the next attempt). Then the events, read from the top: `Scheduled` is good, a node was found (so this is not a `Pending` problem). `Pulling` is the kubelet starting an attempt. The **`Failed ... Failed to pull image`** line is the cause: it ends with what the registry answered, here `not found`. `(x4 over 94s)` means the same event happened 4 times in 94 seconds. `Back-off pulling image` is the waiting. The two `Error:` lines are the status words. Rule 2 of [section 4](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs): the cause is the `Failed to pull image` line, not the `BackOff` line.

**3. The same failure, for real, in plain Docker.** Kubernetes asks the container runtime on the node to pull; Docker's `docker run` makes the same pull when the image is not on the machine. First the honest result on this machine: the sandbox has no route to any registry, so the first error is about the network, not the tag:

```
$ docker images accounts-api --format '{{.Repository}}:{{.Tag}}'
accounts-api:1.0
accounts-api:test
$ docker run --rm accounts-api:1.0.1 true 2>&1 | head -2
Unable to find image 'accounts-api:1.0.1' locally
docker: Error response from daemon: failed to resolve reference "docker.io/library/accounts-api:1.0.1": failed to do request: Head "https://registry-1.docker.io/v2/library/accounts-api/manifests/1.0.1": Forbidden (agent proxy: no rule or network setting allows this host)
$ docker run --rm accounts-api:1.0 python3 -c 'print("the tag that exists starts fine")'
the tag that exists starts fine
```

**How to read this output.** `docker images accounts-api` lists the tags that exist locally: `1.0` and `test`, **not** `1.0.1`. `docker run accounts-api:1.0.1` says `Unable to find image ... locally` and then tries the registry (`registry-1.docker.io` is where a name without a host goes, [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)); here the answer is `Forbidden (agent proxy: ...)` because this machine may not reach it. That is a real finding about this machine, **not** what a working registry says for a missing tag. The third command shows the tag that exists starting fine, with nothing to pull. To see what a registry really says, a tiny stand-in registry was written (`tools/stub_registry.py`, 40 lines; it stores no images and only answers two errors). Docker accepts a registry on `127.0.0.1` with a self-signed certificate, so the **real Docker client and daemon** talk to it:

```
$ docker run --rm 127.0.0.1:21201/demo/accounts-api:1.0.1 true 2>&1 | head -2
Unable to find image '127.0.0.1:21201/demo/accounts-api:1.0.1' locally
docker: Error response from daemon: failed to resolve reference "127.0.0.1:21201/demo/accounts-api:1.0.1": 127.0.0.1:21201/demo/accounts-api:1.0.1: not found
$ docker run --rm 127.0.0.1:21201/private/accounts-api:1.0 true 2>&1 | head -2
Unable to find image '127.0.0.1:21201/private/accounts-api:1.0' locally
docker: Error response from daemon: failed to resolve reference "127.0.0.1:21201/private/accounts-api:1.0": pull access denied, repository does not exist or may require authorization: authorization failed: no basic auth credentials
$ cat /tmp/d12-cap/reg.log
registry stub: HEAD /v2/demo/accounts-api/manifests/1.0.1
registry stub: HEAD /v2/private/accounts-api/manifests/1.0
```

**How to read this output.** In the first run, the repository `demo/accounts-api` answers every tag with `404 MANIFEST_UNKNOWN` (the stub's log at the bottom shows the request, `HEAD /v2/demo/accounts-api/manifests/1.0.1`: the client asks for the **manifest**, the small file that describes an image, of that tag). Docker turns the 404 into `... :1.0.1: not found`. That is the same ending as the Kubernetes `Failed to pull image` line above: **a missing tag**. In the second run, the repository `private/accounts-api` answers `401 UNAUTHORIZED`; Docker says `pull access denied, repository does not exist or may require authorization ... no basic auth credentials`. That is the second cause: **no credentials**. The words "repository does not exist **or** may require authorization" are deliberate: a registry that hides a private repository from strangers answers the same for "no such repository" and "not allowed", so the message cannot tell you which. What the stub is not: it is not a registry (it cannot serve an image), and a real one words its errors slightly differently.

The stand-in registry in full (path `kubernetes/troubleshooting/tools/stub_registry.py`). It was started as `python3 stub_registry.py 21201 cert.pem key.pem` after making a throw-away certificate with the `openssl` command written in its docstring:

```
 1  """
 2  a tiny stand-in for a container registry, only to show the two error messages docker prints
 3  it is NOT a registry: it stores nothing and can serve no image
 4    repo "demo/accounts-api": every tag answers 404 MANIFEST_UNKNOWN   (the tag does not exist)
 5    repo "private/accounts-api": every request answers 401 UNAUTHORIZED (no credentials)
 6  docker only talks to a registry over https (loopback registries are allowed to use a self-signed certificate)
 7  make the certificate once:  openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 2 -subj /CN=localhost
 8  run:  python3 stub_registry.py 21200 cert.pem key.pem
 9  """
10  import json
11  import ssl
12  import sys
13  from http.server import BaseHTTPRequestHandler, HTTPServer
14
15
16  class Handler(BaseHTTPRequestHandler):
17      def log_message(self, fmt, *args):
18          print("registry stub:", getattr(self, "command", "?"), getattr(self, "path", "?"), flush=True)
19
20      def reply(self, code, body=None, headers=None):
21          data = json.dumps(body).encode() if body is not None else b""
22          self.send_response(code)
23          self.send_header("Docker-Distribution-API-Version", "registry/2.0")
24          self.send_header("Content-Type", "application/json")
25          self.send_header("Content-Length", str(len(data)))
26          for k, v in (headers or {}).items():
27              self.send_header(k, v)
28          self.end_headers()
29          if self.command != "HEAD":
30              self.wfile.write(data)
31
32      def do_GET(self):
33          if self.path in ("/v2/", "/v2"):
34              return self.reply(200, {})
35          if self.path.startswith("/v2/private/"):
36              return self.reply(401, {"errors": [{"code": "UNAUTHORIZED", "message": "authentication required"}]},
37                                {"WWW-Authenticate": 'Basic realm="stub registry"'})
38          return self.reply(404, {"errors": [{"code": "MANIFEST_UNKNOWN", "message": "manifest unknown"}]})
39
40      do_HEAD = do_GET
41
42
43  if __name__ == "__main__":
44      server = HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler)
45      ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
46      ctx.load_cert_chain(sys.argv[2], sys.argv[3])
47      server.socket = ctx.wrap_socket(server.socket, server_side=True)
48      server.serve_forever()
```

**What each line does:**

- Lines 1 to 9: the docstring states the two behaviours, how to make the certificate and how to run it, and says plainly that this is **not** a registry.
- Lines 10 to 13: the modules: `json` for the error bodies, `ssl` because Docker speaks only HTTPS to a registry (a loopback address may use a self-signed certificate), `sys`, and Python's small built-in web server classes.
- Lines 16 to 18, `Handler` and `log_message`: replace the default access log with one line `registry stub: METHOD PATH`; that is what the log in the run above shows.
- Lines 20 to 29, `reply`: build the JSON body, send the status code, the header `Docker-Distribution-API-Version: registry/2.0` (how Docker recognises a registry), the content type and length, any extra header, and the body (not for a `HEAD` request, which must have none).
- Lines 32 to 38, `do_GET`: the path `/v2/` answers 200 (Docker's "are you a registry?" check); a path under `/v2/private/` answers 401 with the error code `UNAUTHORIZED` and a `WWW-Authenticate: Basic` header (which makes Docker look for credentials); everything else answers 404 with `MANIFEST_UNKNOWN`. Line 40 makes `HEAD` requests (the ones in the log) use the same function.
- Lines 43 to 48: start the server on the port given as the first argument, wrap its socket in TLS using the certificate and key files given as the second and third arguments, and serve until stopped.

**4. The causes and the fixes.**

| what the `Failed` event ends with | cause | fix |
|---|---|---|
| `not found`, `manifest unknown` | the **tag** does not exist in that repository (typo, or the pipeline never pushed it) | correct the tag, or push the image ([doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) |
| `repository ... does not exist`, `pull access denied` | the **name** is wrong, or the repository is private and the node has no credentials | correct the name; create a pull secret |
| `unauthorized`, `denied: requested access to the resource is denied` | the login was refused (wrong or expired token) | refresh the secret |
| `no such host`, `i/o timeout`, `connection refused` | the node cannot reach the registry (network, proxy, firewall) | fix the network from the **node**, not from your laptop |
| `toomanyrequests` | the registry's rate limit (public registries limit anonymous pulls) | use your own mirror ([doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)) |

For a private registry the Deployment needs `imagePullSecrets` (the Secret `artifactory-pull` of [doc 13 section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app), type `kubernetes.io/dockerconfigjson`, made with `kubectl create secret docker-registry artifactory-pull --docker-server=artifactory.example.com --docker-username=... --docker-password=...`); [doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) explains why a Secret is encoded, not encrypted.

**5. `imagePullPolicy`.** It decides **whether** the node asks the registry at all. `IfNotPresent`: use the image if the node already has it. `Always`: ask the registry every time a container starts (it compares the digest, [doc 01 section 7](01%20docker%20fundamentals_2.md#7-registries-tags-and-digests-how-images-are-named-and-shared)). `Never`: never pull; the image must already be on the node. If you leave the field out, Kubernetes chooses `Always` for the tag `:latest` or no tag, and `IfNotPresent` for any other tag (this rule is in the documentation page https://kubernetes.io/docs/concepts/containers/images/). Two consequences. On a local learning cluster ([doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)) an image built on your laptop is not in the cluster's own store: with `Never` the Pod fails with `ErrImageNeverPull`, and with `IfNotPresent` the node tries the registry and fails with `ImagePullBackOff`, until you load the image (`kind load docker-image accounts-api:1.0`). And `:latest` is a bad habit for a second reason: the same text can mean different images on different days ([doc 05 section 7](05%20docker%20security%20and%20production_3.md#7-pinning-base-image-versions-and-digests)), so the pipeline uses unique tags such as `42-3f9c1ab`.

**6. The fix, and how it was checked.** The whole repair is one line (the real `diff` of the two files):

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/01-imagepull && diff broken.yaml fixed.yaml
20c20
<           image: artifactory.example.com/docker-virtual/accounts-api:1.0.1  # this tag was never pushed
---
>           image: artifactory.example.com/docker-virtual/accounts-api:1.0
```

**How to read this output.** `20c20` means line 20 was changed. The line marked `<` is the broken file and the line marked `>` is the fixed one: the tag `1.0.1` becomes `1.0`. Both files pass `kubernetes-validate --strict` for Kubernetes 1.34 and 1.37; that check cannot tell the tags apart, so the proof that `1.0` is the right one is the real image list in step 3. After `kubectl apply -f fixed.yaml`, the next retry finds the image, `Pulled` and `Started` appear in the events, and `kubectl rollout status deployment/accounts-api -n accounts-dev` finishes.

### Connecting back

The simple version said the fetch is retried with growing waits, and that the usual reasons are a missing tag, a wrong name, or no login. The events show it (`Failed to pull image ... not found`, then `BackOff`), the stand-in registry produced both messages with the real Docker client, and the fix is one line.

---

## 6. CrashLoopBackOff

### Simple version

The image was fetched and the program started, but it **stopped by itself** right away. Kubernetes restarts it (the Pod's default is to restart a container that exits). It stops again, so Kubernetes restarts it again, waiting a little longer each time (10 seconds, then 20, 40 and so on up to 5 minutes). While it waits, the Pod shows `CrashLoopBackOff`. The word describes the **loop**, not the cause. The cause is in the program's last words and in its exit code.

### Real-life example

A toy with a faulty switch that turns itself off one second after you turn it on. You turn it on, it stops, you wait, you turn it on again. A sensible helper waits longer between tries, so as not to waste effort, but the toy stays broken until you repair the switch. To learn why it stops you do not look at the waiting; you look at the toy's last blink.

### Real-world use case

A new release of the Accounts API starts with a changed start command, a missing environment variable, a wrong database address or a code error at import time. All of these end the same way: the process exits within a second, Kubernetes restarts it, and `RESTARTS` climbs: 1, 2, 5, 12. On Friday evening the useful question is the one `kubectl logs --previous` answers: what did it print before it died, and with which exit code?

### Technical deep dive

**1. The broken manifest.** The only change from [the file of the previous section](#5-imagepullbackoff) is that this case sets the start command explicitly, with a typo (`app.mian` instead of `app.main`):

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/02-crashloop && diff broken.yaml fixed.yaml
21c21
<           command: ["python3", "-m", "uvicorn", "app.mian:app", "--host", "0.0.0.0", "--port", "8000"]  # typo: mian
---
>           command: ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**How to read this output.** The `<` line is the broken one: `uvicorn` (the web server, [doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters)) is told to load the application from a module called `app.mian`, which does not exist. The `>` line is the fix. Note **why the line exists at all**: Kubernetes `command` replaces the image's `ENTRYPOINT` (and discards its `CMD`), while `args` replaces only `CMD` ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters) explained the pair). The Accounts API image has a `CMD` and no `ENTRYPOINT`, so to change the start command you must give the whole command in `command`, as here. Setting only `args: ["--port", "9000"]` would make Kubernetes try to run `--port` as the program.

**2. What the cluster prints.** The first block is a sample of the status line that the Kubernetes documentation itself shows; the second says what to expect in `describe`, derived from the real Docker run in the next point (it is a statement of what you will read, not pasted cluster output).

```
$ kubectl get pods -n accounts-dev
NAMESPACE               NAME               READY   STATUS             RESTARTS   AGE
alessandras-namespace   alessandras-pod    0/1     CrashLoopBackOff   200        2d9h
```

*sample from https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/ , not run here (the page's own example, with its own names).*

**How to read this output.** `READY 0/1`: not ready. `STATUS CrashLoopBackOff`: the container exits and the kubelet is in the waiting period. `RESTARTS 200` over `2d9h`: this one has been failing for more than two days, 200 restarts in a row; the number alone says "this is a loop, not a one-time hiccup". Compare with [section 5](#5-imagepullbackoff): there `RESTARTS` stayed 0, because the container never started. Here it is climbing, which proves the container **did** start and **did** die.

What `kubectl describe pod` shows for this case: under the container, `State: Waiting, Reason: CrashLoopBackOff`; `Last State: Terminated`, with `Reason: Error` and `Exit Code: 3`; `Restart Count` rising; and in the events a `Warning BackOff` line whose message is "Back-off restarting failed container" (the wording that Kubernetes users report, for example in https://discuss.kubernetes.io/t/coredns-is-stuck-in-crashloopbackoff/30514 ). `Last State` is the most useful part: it says how the **previous** life ended. For this case you expect `Exit Code: 3` because that is what the same command returned in Docker, shown next.

**3. The same failure, for real, in plain Docker.** The same image, the same command with the same typo, and then with the typo fixed:

```
$ docker run --name d12-crash accounts-api:1.0 python3 -m uvicorn app.mian:app --host 0.0.0.0 --port 8000; echo exit code: $?
ERROR:    Error loading ASGI app. Could not import module "app.mian".
exit code: 3
$ docker run --name d12-crash-ok -d -p 127.0.0.1:21200:8000 accounts-api:1.0 python3 -m uvicorn app.main:app --host 0.0.0.0 --port 8000 >/dev/null; sleep 10; docker logs d12-crash-ok 2>&1 | grep -E 'startup complete|running on'; docker rm -f d12-crash-ok >/dev/null
INFO:     Application startup complete.
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
```

**How to read this output.** First command: `uvicorn` prints `Error loading ASGI app. Could not import module "app.mian".` and the container ends; the shell's `$?` shows **exit code 3**. (This is `uvicorn`'s own code for "could not load the application"; the program is free to choose. It is not 1.) With Docker, this text is what `docker logs` shows; in Kubernetes it is what `kubectl logs --previous` shows. Second command: with `app.main` the log says `Application startup complete` and `Uvicorn running on http://0.0.0.0:8000`, and the container stays up, which is what the fixed file does.

**4. The waiting, measured.** Docker has its own restart policy, `--restart on-failure`, with its own growing delay. This is not Kubernetes, but the idea is the same, and it can be measured here. A tiny container (the stand-in image `pybase:2`) that prints one line and exits with 1 was started with up to 8 restarts, and the time of each start was read from the engine's own event log:

```
$ docker run -d --name d12-loop --restart on-failure:8 pybase:2 sh -c 'echo fatal: cannot load app.mian; exit 1' >/dev/null; sleep 22; docker inspect -f 'status={{.State.Status}} restarts={{.RestartCount}} lastexit={{.State.ExitCode}}' d12-loop
status=restarting restarts=8 lastexit=1
$ docker events --since 2m --until 0s --filter container=d12-loop --format '{{.TimeNano}} {{.Action}}' | awk '$2=="start"{ if (p) printf "start at +%.1fs  (gap since the previous start %.2fs)\n", ($1-f)/1e9, ($1-p)/1e9; else {f=$1; print "start at +0.0s  (first start)"}; p=$1}'
start at +0.0s  (first start)
start at +0.2s  (gap since the previous start 0.24s)
start at +0.6s  (gap since the previous start 0.33s)
start at +1.1s  (gap since the previous start 0.55s)
start at +2.1s  (gap since the previous start 0.95s)
start at +3.8s  (gap since the previous start 1.73s)
start at +7.1s  (gap since the previous start 3.35s)
start at +13.7s  (gap since the previous start 6.54s)
$ docker logs d12-loop 2>&1 | sort | uniq -c
      8 fatal: cannot load app.mian
```

**How to read this output.** The first command prints the final state: `restarts=8`, `lastexit=1`, and `status=restarting` (it is in the waiting period before the next try). The second command lists the start times: the gaps between starts grow, **0.24, 0.33, 0.55, 0.95, 1.73, 3.35, 6.54 seconds**. From the fourth gap on, each gap is close to twice the one before (0.95, 1.73, 3.35, 6.54: ratios 1.8, 1.9, 2.0), which is an exponential back-off; the first gaps are dominated by the time the container needs to start and stop, so they are not an exact doubling. I did not find a statement of Docker's exact delay rule in the documentation page I checked, so no formula is claimed, only the measurement. (The same command was run twice on the same day; the earlier capture gave larger gaps, 1.44 to 7.30 seconds, because the machine was busier. Only the shape is stable.) The third command shows the log of all eight lives: the line `fatal: cannot load app.mian` eight times, one per life. This is why `--previous` exists: each restart starts a **new** container, so a plain `logs` shows only the newest life, and after a crash that life may not have printed anything yet.

![Waiting longer after every crash: Kubernetes against the Docker measurement](../diagrams/doc12_backoff.png)

**How to read this diagram:** two columns of bars, each bar the waiting time before one restart, from top to bottom. On the left (blue) is Kubernetes as its documentation states it: the kubelet restarts an exited container with an exponential delay of 10, 20, 40 seconds and so on, capped at 300 seconds (5 minutes), and the delay is reset once the container has run 10 minutes without a problem (https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/ ). On the right (green) are the seven gaps measured above, drawn on their own scale: they grow in the same way, with numbers about forty times smaller. The two columns are not on the same scale and must not be compared by length, only by shape: each wait is longer than the one before, until a cap. The consequence for a person is practical: after an hour of crashing, a Pod is retried only every five minutes, so after you fix the YAML you either wait or delete the Pod to restart at once (`kubectl delete pod`, its ReplicaSet makes a fresh one).

**5. Exit codes, the second thing to read.** `describe` shows an `Exit Code` for the last life. The common ones:

| exit code | meaning | typical cause |
|---|---|---|
| 0 | the program finished normally | a command that is not a server (a Job is fine, a Deployment restarts it forever) |
| 1 | a general error | an unhandled exception, a failed start-up check |
| 2 | misuse of a command | wrong arguments |
| 3 | chosen by the program | here: `uvicorn` could not load the application |
| 126, 127 | command found but not executable, command not found | a wrong `command`, a binary missing from the image |
| 137 | 128 + 9: killed by SIGKILL | the kernel's memory kill: `OOMKilled` ([section 9](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled)), or a forced stop |
| 143 | 128 + 15: ended by SIGTERM | a normal stop request ([doc 02 section 5](02%20dockerfiles%20and%20images_2.md#5-cmd-and-entrypoint-and-why-the-exec-form-matters) explains who handles it) |

([doc 01 section 9](01%20docker%20fundamentals_3.md#9-the-life-of-a-container-states-exit-codes-and-what-stop-really-does) explains exit codes in Docker.) **The other source of restarts is the liveness probe:** if it fails often enough the kubelet **kills** the container itself and the events say `Liveness probe failed ... will be restarted`; that is a different loop with a different cause ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)).

**6. The fix.** The `diff` in point 1 is the whole repair. After `kubectl apply -f fixed.yaml` the Deployment makes new Pods from the new template; the old crashing ones are replaced, and `get pods` shows `1/1 Running` with no new restarts.

### Connecting back

The simple version said the program starts, stops, and is restarted with growing waits. The status line shows the loop (`CrashLoopBackOff`, `RESTARTS 200`), the real Docker run shows the cause in the logs and the exit code 3, the measured gaps show the growing wait, and the diagram sets the real Kubernetes numbers next to them. The toy image holds: look at the last blink (the previous log), not at the waiting.

---

## 7. Pending: no room, or no storage

### Simple version

`Pending` means Kubernetes has accepted the Pod but has **not yet found a place** for it, or has found a place but is **waiting for something the Pod needs**. Two causes cover most cases: there is **no room** (no machine has enough free CPU or memory for what the Pod asks for), or there is **no storage** (the Pod needs a disk, and the disk request cannot be satisfied). A `Pending` Pod has not started anything, so it has no logs; the cluster's own events say why.

### Real-life example

A restaurant booking. A party of 64 arrives and the biggest table seats 8: nobody is at fault, but the party waits with no table. In the second case the table exists, but the party asked for a "window seat in the VIP room" and there is no VIP room, so the host cannot seat them either. In both cases the answer is on the host's notes, not in the kitchen.

### Real-world use case

The Accounts API database asks for storage of a named class that exists on the managed cloud cluster but not on the developer's local cluster. Or a team copies a manifest from production, with `cpu: "4"` requests, to a small dev cluster. The Pods stay `Pending` and nothing in the application logs explains it. The scheduler's `FailedScheduling` event does.

### Technical deep dive

**1. What the scheduler compares.** For each Pod the scheduler looks at every node. A node fits when **the sum of the requests already placed on it, plus this Pod's request, is no more than what the node offers** (its "allocatable" CPU and memory: the machine's total minus what the system keeps for itself). Only **requests** count. The **limit** is not looked at when placing a Pod, and neither is the real use at that moment ([doc 09 section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) explains the difference). So a node can be idle and still "full" of requests.

![Pending for lack of room: requests are added up, limits do not count](../diagrams/doc12_scheduler_fit.png)

**How to read this diagram:** each horizontal bar is one node of a made-up cluster with 2 CPU cores (2000 millicores, written `2000m`). The amber part is what the Pods already placed there **request** (900m, 1300m and 400m); the grey remainder is what is free (1100m, 700m and 1600m). On the right, the green box is a Pod asking for `100m`: it fits on every node. The red box is a Pod asking for `64` (64 whole cores, `64000m`): it fits on none, so the scheduler reports `0/3 nodes are available: 3 Insufficient cpu`. The note under the bars is the key sentence: the scheduler adds requests, it does not measure usage.

**2. The broken manifests.** Case A, CPU: the request was written as `"64"`. Case B, storage: the Deployment mounts a claim whose storage class does not exist.

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/03-pending && diff broken-cpu.yaml fixed-cpu.yaml
31c31
<               cpu: "64"  # 64 cores: no node has that much
---
>               cpu: 100m
```

**How to read this output.** `cpu: "64"` is 64 whole cores (the quotes make it a string, which is how Kubernetes quantities are written), against `100m`, one tenth of a core. A frequent real cause is exactly this: someone meant `64m` or `0.064`, or copied a production size.

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting/03-pending && diff broken-pvc.yaml fixed-pvc.yaml
50c50
<   storageClassName: fast-ssd  # no StorageClass with this name exists
---
>   storageClassName: standard
```

**How to read this output.** The only change is the class of the PersistentVolumeClaim named `accounts-audit`: `fast-ssd` (no such class in this cluster) against `standard` (the class a local `kind` cluster offers by default; run `kubectl get storageclass` to see the real names of a cluster, [doc 11 section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives)). The Deployment itself is the same in both files; it mounts the claim at `/data`.

**3. What the cluster prints.** The Kubernetes documentation shows `Pending` for a Pod that asks for more CPU than any node has:

```
$ kubectl get pod cpu-demo-2 --namespace=cpu-example
NAME         READY     STATUS    RESTARTS   AGE
cpu-demo-2   0/1       Pending   0          7m

$ kubectl describe pod cpu-demo-2 --namespace=cpu-example
Events:
  Reason                        Message
  ------                        -------
  FailedScheduling      No nodes are available that match all of the following predicates:: Insufficient cpu (3).
```

*sample from https://kubernetes.io/docs/tasks/configure-pod-container/assign-cpu-resource/ , not run here (an older Kubernetes version's wording and columns).*

**How to read this output.** `STATUS Pending` and `RESTARTS 0` and `AGE 7m`: seven minutes waiting, nothing started. The event's `Reason` is `FailedScheduling`: the **scheduler** (not the kubelet) is complaining. The message says no node matched, and the reason in the parentheses: `Insufficient cpu (3)`, three nodes lacked CPU. Current versions word the same event as a count of nodes followed by reasons, for example `0/1 nodes are available: 1 Insufficient cpu, 1 Insufficient memory.` and `0/1 nodes are available: 1 pod has unbound immediate PersistentVolumeClaims.` (these exact lines appear in user reports such as https://github.com/bitnami/charts/issues/3886 and https://github.com/kurokobo/awx-on-k3s/blob/main/tips/troubleshooting.md ). That last line is the storage case: the scheduler cannot place a Pod whose claim is not bound to a volume yet.

**4. The same arithmetic, run for real.** A cluster is not needed to do the sum. `schedule_fit.py` (a **teaching simulation**: it is not the Kubernetes scheduler, it only repeats the room check and the storage-class check) reads a manifest and compares it with a made-up cluster of three nodes (the same numbers as the diagram):

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/schedule_fit.py 03-pending/broken-cpu.yaml
Pod needs: cpu 64000m, memory 128Mi (from resources.requests)
  worker-1: free cpu 1100m, free memory 4500Mi
  worker-2: free cpu 700m, free memory 2800Mi
  worker-3: free cpu 1600m, free memory 5900Mi
result: Pending. 0/3 nodes are available: 3 Insufficient cpu.
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/schedule_fit.py 03-pending/fixed-cpu.yaml
Pod needs: cpu 100m, memory 128Mi (from resources.requests)
  worker-1: free cpu 1100m, free memory 4500Mi
  worker-2: free cpu 700m, free memory 2800Mi
  worker-3: free cpu 1600m, free memory 5900Mi
result: can be placed on worker-1, worker-2, worker-3
```

**How to read this output.** For the broken file, the Pod needs `64000m` (64 cores) of CPU and `128Mi` of memory, and the three nodes have 1100m, 700m and 1600m free, so every node says "no": the result line is `0/3 nodes are available: 3 Insufficient cpu`, in the same form a cluster uses. For the fixed file the Pod needs `100m` and fits on all three. Memory is checked after CPU, which is why a Pod can fail on either.

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/schedule_fit.py 03-pending/broken-pvc.yaml | tail -2
result: Pending. 0/3 nodes are available: pod has unbound immediate PersistentVolumeClaims.
PVC accounts-audit: storage class 'fast-ssd' not found (existing: standard), Pending
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/schedule_fit.py 03-pending/fixed-pvc.yaml | tail -2
result: can be placed on worker-1, worker-2, worker-3
PVC accounts-audit: storage class 'standard' exists, a volume can be made, Bound
```

**How to read this output.** The simulation first checks claims: `fast-ssd` is not among the classes this made-up cluster offers (`standard` only), so the claim stays `Pending` and the Pod is `Pending` with the "unbound immediate PersistentVolumeClaims" message. With `standard` the claim can be provisioned (`Bound`) and the Pod can be placed. The simulation lists classes from a fixed list in the program; a real cluster answers `kubectl get storageclass`.

The second broken file, with the claim, in full (path `kubernetes/troubleshooting/03-pending/broken-pvc.yaml`; it is the same Deployment as [the first case](#5-imagepullbackoff) plus a volume and a claim):

```
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8  spec:
 9    replicas: 2
10    selector:
11      matchLabels:
12        app.kubernetes.io/name: accounts-api
13    template:
14      metadata:
15        labels:
16          app.kubernetes.io/name: accounts-api
17      spec:
18        containers:
19          - name: accounts-api
20            image: artifactory.example.com/docker-virtual/accounts-api:1.0
21            ports:
22              - name: http
23                containerPort: 8000
24            readinessProbe:
25              httpGet:
26                path: /docs
27                port: http
28              periodSeconds: 5
29            resources:
30              requests:
31                cpu: 100m
32                memory: 128Mi
33              limits:
34                memory: 256Mi
35            volumeMounts:
36              - name: audit
37                mountPath: /data
38        volumes:
39          - name: audit
40            persistentVolumeClaim:
41              claimName: accounts-audit
42  ---
43  apiVersion: v1
44  kind: PersistentVolumeClaim
45  metadata:
46    name: accounts-audit
47    namespace: accounts-dev
48  spec:
49    accessModes: ["ReadWriteOnce"]
50    storageClassName: fast-ssd  # no StorageClass with this name exists
51    resources:
52      requests:
53        storage: 1Gi
```

**What each part does:**

- Lines 1 to 34: the Deployment explained in [section 5](#5-imagepullbackoff), unchanged (same name, same labels, same probe and same resources).
- Lines 35 to 37, `volumeMounts`: the container mounts a volume called `audit` at `/data`.
- Lines 38 to 41, `volumes`: the Pod-level list says that volume called `audit` comes from the PersistentVolumeClaim named `accounts-audit` ([doc 11 section 5](11%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)).
- Line 42, `---`: the file holds a second object.
- Lines 43 to 47: the claim, a `PersistentVolumeClaim` named `accounts-audit` in the same namespace.
- Line 49, `ReadWriteOnce`: one node at a time may mount it for writing. **Line 50, `storageClassName: fast-ssd`**: the line this case is about; it names a class that does not exist (the comment says so). Lines 51 to 53: it asks for 1 GiB.

The fixed file is identical except that line 50 says `standard`. Now the simulation, in full (path `kubernetes/troubleshooting/tools/schedule_fit.py`):

```
 1  """
 2  TEACHING SIMULATION, not a cluster and not the Kubernetes scheduler.
 3  it reads a manifest and does the same arithmetic the scheduler does for resource requests:
 4    a node fits a Pod when (sum of requests already placed there) + (the new request) <= node allocatable
 5  it also checks that a PersistentVolumeClaim names a StorageClass that exists.
 6  usage: python3 schedule_fit.py FILE.yaml
 7  """
 8  import sys
 9  import yaml
10
11  # a made-up cluster of three small nodes: allocatable cpu in millicores, memory in MiB, requests already placed
12  NODES = {
13      "worker-1": {"cpu": 2000, "mem": 7000, "used_cpu": 900, "used_mem": 2500},
14      "worker-2": {"cpu": 2000, "mem": 7000, "used_cpu": 1300, "used_mem": 4200},
15      "worker-3": {"cpu": 2000, "mem": 7000, "used_cpu": 400, "used_mem": 1100},
16  }
17  STORAGE_CLASSES = ["standard"]
18
19
20  def cpu_m(q):
21      """'100m' -> 100, '2' -> 2000"""
22      q = str(q)
23      return int(q[:-1]) if q.endswith("m") else int(float(q) * 1000)
24
25
26  def mem_mib(q):
27      """'128Mi' -> 128, '1Gi' -> 1024"""
28      q = str(q)
29      units = {"Ki": 1 / 1024, "Mi": 1, "Gi": 1024}
30      for u, f in units.items():
31          if q.endswith(u):
32              return int(float(q[:-2]) * f)
33      return int(q) // (1024 * 1024)
34
35
36  def main(path):
37      docs = [d for d in yaml.safe_load_all(open(path)) if d]
38      # claims first: a claim whose class does not exist stays unbound
39      unbound = set()
40      for d in docs:
41          if d["kind"] == "PersistentVolumeClaim":
42              sc = d["spec"].get("storageClassName")
43              if sc not in STORAGE_CLASSES:
44                  unbound.add(d["metadata"]["name"])
45      for d in docs:
46          if d["kind"] == "Deployment":
47              spec = d["spec"]["template"]["spec"]
48              req = spec["containers"][0]["resources"]["requests"]
49              need_c, need_m = cpu_m(req["cpu"]), mem_mib(req["memory"])
50              print(f"Pod needs: cpu {need_c}m, memory {need_m}Mi (from resources.requests)")
51              reasons = {}
52              ok = []
53              for name, n in NODES.items():
54                  free_c, free_m = n["cpu"] - n["used_cpu"], n["mem"] - n["used_mem"]
55                  print(f"  {name}: free cpu {free_c}m, free memory {free_m}Mi")
56                  if need_c > free_c:
57                      reasons["Insufficient cpu"] = reasons.get("Insufficient cpu", 0) + 1
58                  elif need_m > free_m:
59                      reasons["Insufficient memory"] = reasons.get("Insufficient memory", 0) + 1
60                  else:
61                      ok.append(name)
62              claims = {v["persistentVolumeClaim"]["claimName"] for v in spec.get("volumes", []) if "persistentVolumeClaim" in v}
63              if claims & unbound:
64                  print(f"result: Pending. 0/{len(NODES)} nodes are available: pod has unbound immediate PersistentVolumeClaims.")
65              elif ok:
66                  print(f"result: can be placed on {', '.join(ok)}")
67              else:
68                  why = ", ".join(f"{c} {r}" for r, c in reasons.items())
69                  print(f"result: Pending. 0/{len(NODES)} nodes are available: {why}.")
70          elif d["kind"] == "PersistentVolumeClaim":
71              sc = d["spec"].get("storageClassName")
72              if sc in STORAGE_CLASSES:
73                  print(f"PVC {d['metadata']['name']}: storage class '{sc}' exists, a volume can be made, Bound")
74              else:
75                  print(f"PVC {d['metadata']['name']}: storage class '{sc}' not found (existing: {', '.join(STORAGE_CLASSES)}), Pending")
76
77
78  if __name__ == "__main__":
79      main(sys.argv[1])
```

**What each line does:**

- Lines 1 to 7: the docstring repeats the label: a teaching simulation, not the scheduler.
- Lines 11 to 17: the made-up cluster, three nodes with 2000 millicores and 7000 MiB allocatable each, and the requests already placed on each (the same numbers as the diagram); the only storage class is `standard`.
- Lines 20 to 23, `cpu_m`: `"100m"` becomes 100, `"64"` becomes 64000 (whole cores times 1000). Lines 26 to 33, `mem_mib`: `Mi`, `Gi` and `Ki` suffixes become MiB; a bare number is bytes.
- Lines 36 to 44: read every object of the file; for each claim whose class is not in the list, remember its name as unbound.
- Lines 46 to 50: for the Deployment, take the first container's requests and print them.
- Lines 53 to 61: for each node, compute the free CPU and memory (allocatable minus used), and decide: not enough CPU, else not enough memory, else the node fits. The counts per reason are kept for the final sentence.
- Lines 62 to 64: if the Pod mounts a claim that is unbound, the result is the "unbound immediate PersistentVolumeClaims" message, whatever the room. Lines 65 to 69: otherwise print the nodes that fit, or `0/3 nodes are available` with the reasons and their counts.
- Lines 70 to 75: for a claim object, say whether its class exists. Lines 78 and 79: run `main` on the file given on the command line.

**5. A real, different answer from Docker.** Docker has the same idea of "more than the machine has", but it refuses at once, instead of waiting:

```
$ nproc
2
$ docker run --rm --cpus 64 pybase:2 true 2>&1 | head -1
docker: Error response from daemon: range of CPUs is from 0.01 to 2.00, as there are only 2 CPUs available
```

**How to read this output.** The machine has 2 CPU cores (`nproc` prints 2). Asking Docker for `--cpus 64` is refused immediately: `range of CPUs is from 0.01 to 2.00, as there are only 2 CPUs available`. Kubernetes behaves differently on purpose: it accepts the object and keeps it `Pending`, because a bigger node might join (an autoscaler adds nodes when it sees unschedulable Pods). That is why `Pending` is a state to investigate, not an error message at apply time.

**6. The check list.** In this order: (1) `kubectl describe pod`, read the `FailedScheduling` line; (2) if it says `Insufficient cpu` or `Insufficient memory`, compare the Pod's requests with `kubectl describe node` (the "Allocated resources" part) and `kubectl top node`; either lower the request, free room (scale something down), or add a node; (3) if it says `unbound ... PersistentVolumeClaims`, `kubectl get pvc` and `kubectl describe pvc`, then `kubectl get storageclass`, and correct the class or provision a volume ([doc 11 section 4](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives), [doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)); (4) other words in the same line, such as `node(s) had untolerated taint` or `didn't match Pod's node affinity/selector`, mean the Pod's placement rules exclude every node.

**7. The fix.** The two `diff` outputs above are the whole repair: `cpu: 100m` instead of `"64"`, and `storageClassName: standard` instead of `fast-ssd`. Both fixed files pass `kubernetes-validate --strict`; the real proof that the classes exist is `kubectl get storageclass` on the target cluster, which this machine cannot run.

### Connecting back

The simple version said `Pending` means no room or no storage. The diagram shows the room rule (requests added up per node), the simulation reproduces the `0/3 nodes are available` sentence from the files, and the Docker refusal shows the same limit met in another tool. The restaurant holds: a party of 64 and a VIP room that does not exist both leave the party waiting, and both are explained by the host's notes, the events.
