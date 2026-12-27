# 12 — kubectl and troubleshooting, part 1 of 4: the folder after doc 12, the commands that matter, kubeconfig, and a method

This is doc 12 of the devops series, the last doc of the Kubernetes group before the app itself. Docs [08](08%20kubernetes%20fundamentals_1.md) and [09](09%20pods%20and%20deployments_1.md) explained what Kubernetes is and what Pods, ReplicaSets and Deployments are; [doc 10](10%20services%20and%20ingress_1.md) explained Services and Ingress, and [doc 11](11%20config%20secrets%20and%20storage_1.md) explained configuration, secrets and storage. All of those showed how things look **when they work**. This doc is about the day they do not: a Pod that never starts, a Pod that starts and dies, a Service that answers nobody. It has two jobs. First it teaches the tool you use to look at a cluster, `kubectl`, with every important command and what each column of its answer means. Second it takes six classic failures, one by one, writes the **broken manifest and its fix**, and shows how to find the cause with a fixed method: events, then describe, then logs.

**What is real, what is a stand-in, and what is a sample.** No Kubernetes cluster exists on the machine used to write this series, and `kubectl`, `kind` and `helm` could not be installed (the tooling note of [doc 08](08%20kubernetes%20fundamentals_1.md) lists what could: the Python `kubernetes` package and `kubernetes-validate`). So this doc has three kinds of evidence, always labelled. **Real:** every manifest was checked offline with `kubernetes-validate` against Kubernetes 1.34 and 1.37 in strict mode; the same Accounts API image (`accounts-api:1.0`) was made to fail in plain Docker in the same ways (it cannot be pulled, it exits, it is killed at a memory limit, its health check fails) and those outputs are pasted as they came. **Teaching simulations:** small Python programs that redo the arithmetic or the matching a cluster does (the scheduler's room check, label selectors); each says so at its first line. **Documentation samples:** what the cluster itself prints (`kubectl get`, `describe`, events), copied in spirit from the official pages, each labelled `sample from <source>, not run here` with the link. Nothing that needs a cluster was invented.

This is part 1 of 4. It covers the folder ([section 1](#1-what-doc-12-adds-and-where-it-lives-the-folder-after-doc-12)), the commands ([section 2](#2-the-kubectl-commands-that-matter-and-what-each-answer-means)), kubeconfig and contexts ([section 3](#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)) and the troubleshooting method ([section 4](#4-a-method-events-then-describe-then-logs)). Part 2 covers `ImagePullBackOff`, `CrashLoopBackOff` and `Pending`. Part 3 covers a failing readiness probe, `OOMKilled` and a Service with no endpoints. Part 4 covers how the output was captured and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 12 add, and what does the devops folder look like now? → [section 1](#1-what-doc-12-adds-and-where-it-lives-the-folder-after-doc-12)
- What does each `kubectl` command do, and what do the columns READY, STATUS, RESTARTS and the others mean? → [section 2](#2-the-kubectl-commands-that-matter-and-what-each-answer-means)
- How do I print one field of an object, read the documentation of a field, or check what I am allowed to do? → [section 2](#2-the-kubectl-commands-that-matter-and-what-each-answer-means)
- How does `kubectl` know which cluster to talk to, and how do I avoid running a command against production by mistake? → [section 3](#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)
- Where do I start when a Pod is broken? Which command first, which second? → [section 4](#4-a-method-events-then-describe-then-logs)
- A Pod says `ImagePullBackOff`: what are the causes and the fixes? → [section 5](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff)
- A Pod says `CrashLoopBackOff`: why does it wait longer each time, and why do I need `--previous`? → [section 6](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)
- A Pod stays `Pending`: no room, or no storage? → [section 7](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)
- A Pod is `Running` but `0/1` READY: what is a failing readiness probe doing? → [section 8](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe)
- What does exit code 137 and `OOMKilled` mean? → [section 9](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled)
- A Service answers nobody: how do I see that it has no endpoints, and why? → [section 10](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label)

---

## 1. What doc 12 adds, and where it lives: the folder after doc 12

### Simple version

Doc 12 adds **four doc files**, **seven diagrams**, **one practice file** with eight solved questions, and a new folder of files, `kubernetes/troubleshooting/`. That folder holds, for each of six failures, a **broken** manifest and a **fixed** one that differ by a single line, plus three small helper programs and an example kubeconfig. The doc itself is the manual for reading what a cluster says about a broken Pod.

### Real-life example

A car workshop manual has a chapter "the car does not start". For each symptom it lists the cause and the repair, and it tells you to check the cheap things first (fuel, battery) before taking the engine apart. This doc is that chapter for Kubernetes, and each "symptom" comes with the actual faulty part and the repaired part side by side.

### Real-world use case

In a real team, a deployment fails at 17:55 on a Friday. The person on call does not guess. They run three commands in a fixed order, read the one line that names the cause, change one line of YAML, and apply it. Keeping the broken and the fixed files in a folder is also how teams write a "runbook" (a step-by-step note for a known failure), and it is how the Jenkins pipeline of [doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#10-failure-handling-notifications-and-rollback) decides what to print when a deployment goes wrong.

### Technical deep dive

**1. The folder after doc 12.** New files are marked NEW. The folders of docs 08 to 11 and 13 are written at the same time by other parts of the series, so they are shown as owned by those docs.

```
devops/
  docs/
    12 kubectl and troubleshooting_1..4.md         NEW  this doc, four parts
  diagrams/
    doc12_method.png                               NEW
    doc12_pod_road.png                             NEW
    doc12_backoff.png                              NEW
    doc12_scheduler_fit.png                        NEW
    doc12_no_endpoints.png                         NEW
    doc12_kubeconfig.png                           NEW
    doc12_oom.png                                  NEW
  practice/
    12 kubectl and troubleshooting.sh              NEW  eight solved questions
  kubernetes/
    basics/                                        (docs 08 and 09)
    networking/                                    (doc 10)
    config/                                        (doc 11)
    accounts-api/                                  (doc 13: the full manifests and the Helm chart)
    troubleshooting/                               NEW
      01-imagepull/     broken.yaml  fixed.yaml
      02-crashloop/     broken.yaml  fixed.yaml
      03-pending/       broken-cpu.yaml  fixed-cpu.yaml  broken-pvc.yaml  fixed-pvc.yaml
      04-readiness/     broken.yaml  fixed.yaml
      05-oom/           broken.yaml  fixed.yaml
      06-noendpoints/   broken.yaml  fixed.yaml
      kubeconfig.example.yaml                      made-up servers and tokens
      tools/
        stub_registry.py     a tiny stand-in registry that answers two error messages
        schedule_fit.py      the scheduler's room arithmetic (teaching simulation)
        selector_match.py    how a Service picks Pods (teaching simulation)
        jsonpath_mini.py     walks a YAML file the way -o jsonpath walks an object
        explain_mini.py      prints field documentation, like kubectl explain
        kubeconfig_check.py  reads a kubeconfig with the official Python client
```

**2. The two shapes of every case.** Each `broken.yaml` and `fixed.yaml` is the same Deployment of the Accounts API (name `accounts-api`, namespace `accounts-dev`, the names of [doc 13 section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)), and only one line differs. They are generated from one template, so the difference really is one line. The `diff` of every pair is printed in the sections below.

**3. Both files pass validation.** This is the first lesson of the doc, and it is proved here for five of the six broken files (the Service case has two objects):

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && for f in 01-imagepull/broken 02-crashloop/broken 04-readiness/broken 05-oom/broken 06-noendpoints/broken; do /home/claude/work/series/shared/k8s-venv/bin/kubernetes-validate --strict -k 1.34 $f.yaml 2>&1 | sed 's/ against version 1.34//'; done
INFO 01-imagepull/broken.yaml passed for resource deployment/accounts-api
INFO 02-crashloop/broken.yaml passed for resource deployment/accounts-api
INFO 04-readiness/broken.yaml passed for resource deployment/accounts-api
INFO 05-oom/broken.yaml passed for resource deployment/accounts-api
INFO 06-noendpoints/broken.yaml passed for resource deployment/accounts-api
INFO 06-noendpoints/broken.yaml passed for resource service/accounts-api
```

**How to read this output.** Each line is `kubernetes-validate` (strict mode, Kubernetes 1.34) saying that the file is a well-formed object of its kind. Every one of the **broken** files passed. That is correct and it is the point: a validator checks **shape** (is `image` a string, is `replicas` a number, is there a `selector`), not **meaning** (does that tag exist in the registry, does the app have a `/health` route, does the node have 64 cores). The six failures in this doc are all failures of meaning. They are found only by a running cluster, which is why the rest of the doc is about reading what the cluster reports.

### Connecting back

The simple version said the folder holds broken and fixed files. The tree shows them, and the validator run shows the surprise that makes the folder worth having: all the broken files are perfectly valid YAML for Kubernetes.

---

## 2. The kubectl commands that matter, and what each answer means

### Simple version

`kubectl` (say "kube-control" or "kube-cuttle") is the remote control of Kubernetes. Every command is a question or an order sent to the cluster's front desk, the API server ([doc 08 section 3](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)). The **question** commands (`get`, `describe`, `logs`) change nothing. The **order** commands (`apply`, `delete`, `scale`, `rollout undo`) change the cluster. Learn the question commands first and use them often.

### Real-life example

A hospital ward. The nurse's clipboard at the foot of each bed is `kubectl get`: one line per patient, name, status, how long here. The full chart is `kubectl describe`: history, allergies, what the doctor wrote today. The patient's own words are `kubectl logs`. Walking into the room to ask something is `kubectl exec`. None of these change the patient. Giving a new medicine is `kubectl apply`.

### Real-world use case

A developer's day with the Accounts API: `kubectl get pods -n accounts-dev` to see if the new version is running, `kubectl logs deployment/accounts-api -n accounts-dev` to read an error, `kubectl port-forward` to open the API docs page from a laptop, `kubectl rollout undo` when the new version is bad. The Jenkins pipeline of [doc 16 section 5](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) uses the same commands, run by a robot.

### Technical deep dive

**1. What a command really is.** `kubectl` reads your kubeconfig ([section 3](#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)) to learn the server address and your credentials, then sends an HTTPS request to the API server and prints the answer as a table. `get` is a read, `apply` is a create or update. Nothing is run on your laptop except the printing. Adding `-v=6` makes `kubectl` print each request it sends, which is the quickest way to see that it is only a client.

**2. The reading commands, and the columns they print.** `-n NAME` picks a namespace ([doc 08 section 6](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)), `-A` means all namespaces, `-l key=value` filters by label, `-w` keeps watching for changes.

| command | what it answers | the columns or parts worth knowing |
|---|---|---|
| `kubectl get pods` | one line per Pod | NAME; READY (containers ready out of containers in the Pod, `1/2` means one of two); STATUS (`Running`, `Pending`, `CrashLoopBackOff`, `ImagePullBackOff`, `Completed`, `Terminating`); RESTARTS (how many times a container was restarted, with "(5m ago)" in newer versions); AGE |
| `kubectl get pods -o wide` | the same plus where | IP (the Pod's address, [doc 10 section 2](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable)); NODE (which machine); NOMINATED NODE and READINESS GATES (rarely used) |
| `kubectl get deploy` | one line per Deployment | READY (`2/3`: ready out of wanted); UP-TO-DATE (running the newest template); AVAILABLE (ready for at least `minReadySeconds`) |
| `kubectl get svc,endpoints` | Services and who they send to | TYPE, CLUSTER-IP, PORT(S); for endpoints the list of `ip:port` ([doc 10 section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)) |
| `kubectl get events` | what the cluster did and complained about | TYPE (Normal or Warning), REASON, OBJECT, MESSAGE |
| `kubectl get pod X -o yaml` | the whole object, including `status` | `spec` is what you asked for, `status` is what is true now |
| `kubectl get pod X -o jsonpath='{...}'` | one field, for scripts | the path follows the YAML tree |
| `kubectl describe pod X` | the readable summary and the events | see point 4 |
| `kubectl logs X` | what the program printed to stdout and stderr | see point 5 |

Here is `-o wide` as the Kubernetes documentation prints it:

```
$ kubectl get pod test-pod -o wide
NAME       READY   STATUS    RESTARTS   AGE   IP         NODE
test-pod   1/1     Running   0          15s   10.0.0.4   node-2
```

*sample from https://kubernetes.io/docs/concepts/scheduling-eviction/pod-scheduling-readiness/ , not run here (the page's own example Pod).*

**How to read this output.** `READY 1/1` is containers ready over containers total, so the Pod is fully ready. `STATUS Running` means the main process has started. `RESTARTS 0` means no container has had to be restarted: after a crash this number would rise. `AGE 15s` is the time since the Pod was created. The two extra columns of `-o wide` say which address the Pod got (`10.0.0.4`, a Pod address that lives only inside the cluster) and which machine runs it (`node-2`). Real clusters print two more columns after NODE, `NOMINATED NODE` and `READINESS GATES`, almost always `<none>`.

**3. Printing one field, and the documentation of a field.** `-o yaml` prints the whole tree; `-o jsonpath` walks the same tree. The helper `jsonpath_mini.py` (a ten-line teaching helper, not `kubectl`) shows the idea on a manifest file, and `explain_mini.py` shows what `kubectl explain` prints, using the very same field documentation that ships with the validator:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/jsonpath_mini.py 05-oom/broken.yaml '{.spec.template.spec.containers[0].resources.limits.memory}'
64Mi
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/jsonpath_mini.py 05-oom/fixed.yaml '{.spec.template.spec.containers[0].image}'
artifactory.example.com/docker-virtual/accounts-api:1.0
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/explain_mini.py deployment-apps-v1 spec.strategy.rollingUpdate
FIELD:    spec.strategy.rollingUpdate
DESCRIPTION:
    Rolling update config params. Present only if DeploymentStrategyType =
    RollingUpdate.
FIELDS:
  maxSurge   <object>
  maxUnavailable   <object>
```

**How to read this output.** The first two commands walk the path `.spec.template.spec.containers[0].resources.limits.memory` (the first container's memory limit) and `.spec.template.spec.containers[0].image` down the YAML tree: dots go into a map, `[0]` takes the first item of a list. With a real cluster you write `kubectl get deploy accounts-api -n accounts-dev -o jsonpath='{.spec.template.spec.containers[0].image}'` and the live object is walked instead of a file. The third command prints the documentation text of the field `spec.strategy.rollingUpdate` and its two sub-fields, `maxSurge` and `maxUnavailable` (the tool prints `object` for them because they can hold a number or a percentage). In a cluster you type `kubectl explain deployment.spec.strategy.rollingUpdate`, which reads the same description from the API server, and `kubectl explain pod.spec.containers --recursive` prints the whole tree. This is how you find a field name without leaving the terminal.

The two helpers are small enough to show in full. They live in `kubernetes/troubleshooting/tools/`. First `jsonpath_mini.py` (path `kubernetes/troubleshooting/tools/jsonpath_mini.py`):

```
 1  """
 2  TEACHING HELPER, not kubectl. evaluates a small subset of kubectl jsonpath ({.a.b[0].c}) on a YAML file,
 3  to show how -o jsonpath walks the same tree that -o yaml prints.
 4  usage: python3 jsonpath_mini.py FILE.yaml '{.spec.template.spec.containers[0].image}' [Kind]   (Kind defaults to Deployment)
 5  """
 6  import re
 7  import sys
 8  import yaml
 9
10
11  def walk(obj, path):
12      for part in re.findall(r"\.([\w/.-]+?)(?=\.|\[|$)|\[(\d+)\]", path):
13          key, idx = part
14          obj = obj[int(idx)] if idx != "" else obj[key]
15      return obj
16
17
18  if __name__ == "__main__":
19      kind = sys.argv[3] if len(sys.argv) > 3 else "Deployment"
20      doc = next(d for d in yaml.safe_load_all(open(sys.argv[1])) if d and d["kind"] == kind)
21      expr = sys.argv[2].strip("{}")
22      print(walk(doc, expr))
```

**What each line does:**

- Lines 1 to 5: the docstring says what the file is (a teaching helper, **not** `kubectl`) and how to run it.
- Lines 6 to 8: `re` for pattern matching, `sys` for the command-line arguments, `yaml` (PyYAML) to read the manifest.
- Lines 11 to 15, `walk`: the regular expression finds every `.name` and every `[number]` piece of the path. For a name it takes that key out of the current object (`obj[key]`); for a number it takes that item of a list (`obj[int(idx)]`). After the loop `obj` is whatever sits at the end of the path.
- Line 19: the kind to look for is the third argument, or `Deployment` if there is none. Line 20 reads every document of the file and keeps the first one of that kind. Line 21 strips the curly braces from the expression and line 22 prints the result.

Second `explain_mini.py` (path `kubernetes/troubleshooting/tools/explain_mini.py`), which reads the field documentation that the validator package ships:

```
 1  """
 2  TEACHING HELPER, not kubectl. kubectl explain prints field documentation taken from the API server's OpenAPI schema.
 3  the kubernetes-validate package ships the same field documentation as JSON files (Kubernetes 1.34); this walks them.
 4  usage: python3 explain_mini.py deployment-apps-v1 spec.strategy.rollingUpdate
 5  """
 6  import json
 7  import os
 8  import sys
 9  import textwrap
10
11  import kubernetes_validate
12
13  BASE = os.path.join(os.path.dirname(kubernetes_validate.__file__), "kubernetes-json-schema", "v1.34.0-local")
14
15
16  def load_ref(ref):
17      # "/api/_definitions.json#/$defs/io.k8s.api.apps.v1.DeploymentStrategy" -> deploymentstrategy-apps-v1.json
18      parts = ref.split("#/$defs/")[1].split(".")
19      kind, version, group = parts[-1].lower(), parts[-2], parts[-3]
20      name = f"{kind}-{version}.json" if group == "core" else f"{kind}-{group}-{version}.json"
21      return json.load(open(os.path.join(BASE, name)))
22
23
24  def main(start, path):
25      node = json.load(open(os.path.join(BASE, start + ".json")))
26      desc = node.get("description", "")
27      for p in path.split("."):
28          child = node["properties"][p]
29          desc = child.get("description", desc)
30          node = child
31          if "$ref" in child:
32              node = load_ref(child["$ref"])
33      print(f"FIELD:    {path}")
34      print("DESCRIPTION:")
35      print(textwrap.indent(textwrap.fill(desc, 76), "    "))
36      if "properties" in node:
37          print("FIELDS:")
38          for k, v in node["properties"].items():
39              t = v.get("type", "object")
40              t = t[0] if isinstance(t, list) else t
41              print(f"  {k}   <{t}>")
42
43
44  if __name__ == "__main__":
45      main(sys.argv[1], sys.argv[2])
```

**What each line does:**

- Lines 1 to 5: docstring; it says the real `kubectl explain` reads the same text from the API server.
- Lines 6 to 11: standard modules, then `kubernetes_validate`, only to find where its schema files are installed. Line 13 builds `BASE`, the folder of the Kubernetes 1.34 schema files.
- Lines 16 to 21, `load_ref`: a field whose type is another object points to it with a reference such as `...io.k8s.api.apps.v1.DeploymentStrategy`. The function turns that name into a file name (`deploymentstrategy-apps-v1.json`) and loads it.
- Lines 24 to 32, `main`: start from the object file (`deployment-apps-v1.json`), then for each dotted word of the path go into `properties`, remember that field's `description`, and follow a reference if there is one.
- Lines 33 to 35: print the field path and its description, wrapped to 76 characters. Lines 36 to 41: if the field is an object, list its sub-fields with their types.
- Lines 44 and 45: run `main` with the two command-line arguments.

**4. `kubectl describe`: the object plus its events.** `describe` prints the object in a readable form and then, at the bottom, the **events** that mention it. The top part has the node, the labels, the IP, and for each container its `State` (Waiting, Running or Terminated, with a `Reason`), its `Last State` (how it died the previous time), `Ready`, `Restart Count`, the `Requests` and `Limits`, and the `Conditions` (PodScheduled, Initialized, ContainersReady, Ready). The events table is where most answers are:

```
$ kubectl describe pod nginx-deployment-67d4bdd6f5-w6kd7
Events:
  Type    Reason     Age   From               Message
  ----    ------     ----  ----               -------
  Normal  Scheduled  34s   default-scheduler  Successfully assigned default/nginx-deployment-67d4bdd6f5-w6kd7 to kube-worker-1
  Normal  Pulling    31s   kubelet            Pulling image "nginx"
  Normal  Pulled     30s   kubelet            Successfully pulled image "nginx" in 1.146417389s
  Normal  Created    30s   kubelet            Created container nginx
  Normal  Started    30s   kubelet            Started container nginx
```

*sample from https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/ , not run here (only the events table of the page's example is shown).*

**How to read this output.** The columns are `Type` (`Normal` is information, `Warning` is a problem), `Reason` (a short machine word), `Age` (how long ago), `From` (which component wrote it) and `Message` (the sentence). Read the five lines as a story in time order: the **scheduler** (`default-scheduler`) picked the node `kube-worker-1`; then the **kubelet**, the agent on that node ([doc 08 section 3](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)), pulled the image, created the container and started it. This is the healthy sequence. Every failure in this doc breaks the story at one of these five steps: no `Scheduled` line means no room ([section 7](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)), `Pulling` followed by `Failed` means the image ([section 5](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff)), `Started` followed by `BackOff` means a crash ([section 6](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff)).

**5. `kubectl logs`: the program's own words.** `kubectl logs POD` prints what the main process of the container wrote to standard output and standard error, the same stream `docker logs` shows ([doc 01 section 7](01%20docker%20fundamentals_3.md#8-the-everyday-commands-one-at-a-time)). The flags: `-f` follows (like `tail -f`), `--tail=50` the last 50 lines, `--since=10m` the last ten minutes, `-c NAME` picks a container in a Pod with several, `-l app.kubernetes.io/name=accounts-api` reads every Pod with that label, and `deployment/accounts-api` picks one Pod of the Deployment for you. The important one is **`--previous`** (`-p`): after a crash the container has been replaced by a new one, so plain `logs` shows the new, empty life; `--previous` shows the last words of the one that died. [section 6](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff) needs it.

**6. Getting inside, and getting a door.**

| command | what it does | when |
|---|---|---|
| `kubectl exec -it POD -- sh` | starts a shell **inside** the container (`-i` keeps input open, `-t` gives a terminal; everything after `--` is the command to run there) | look at files and environment variables; needs a shell in the image |
| `kubectl exec POD -- env` | runs one command and prints its output | check which settings the container really received |
| `kubectl port-forward svc/accounts-api 8080:80 -n accounts-dev` | opens `localhost:8080` on your laptop and carries it to port 80 of the Service | call the API without an Ingress ([doc 10 section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) |
| `kubectl debug -it POD --image=busybox --target=CONTAINER` | adds a temporary "ephemeral" container with tools into a running Pod | the image has no shell (a slim or distroless image) |
| `kubectl cp POD:/path ./path` | copies a file out | grab a log file |

`port-forward` as the documentation shows it (the page's example forwards a database):

```
$ kubectl port-forward deployment/mongo 28015:27017
Forwarding from 127.0.0.1:28015 -> 27017
Forwarding from [::1]:28015 -> 27017
```

*sample from https://kubernetes.io/docs/tasks/access-application-cluster/port-forward-access-application-cluster/ , not run here.*

**How to read this output.** The syntax is `LOCALPORT:REMOTEPORT`. The two lines say that connections made to port 28015 on your own machine (both the IPv4 address `127.0.0.1` and the IPv6 address `[::1]`) are carried to port 27017 of one Pod behind the Deployment. The command keeps running in the foreground; stop it with Ctrl+C. For the Accounts API you would write `8080:8000` for a Pod or `8080:80` for the Service ([doc 10 section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) explains why the Service port is 80 and the container port is 8000), then open `http://localhost:8080/docs`. Two facts matter: the traffic goes through the API server (so it needs permission to `create` on `pods/portforward`, [doc 13 section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)), and when you point it at a Service or Deployment it chooses **one** Pod once and sticks to it, so it is for debugging, not load balancing.

And `kubectl debug`, again from the documentation, for an image that has no tools:

```
$ kubectl debug -it ephemeral-demo --image=busybox:1.28 --target=ephemeral-demo
Defaulting debug container name to debugger-8xzrl.
If you don't see a command prompt, try pressing enter.
/ #
```

*sample from https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/ , not run here.*

**How to read this output.** `kubectl` created a new container named `debugger-8xzrl` **inside the same Pod**, with the `busybox` tools, and attached your terminal to it. `--target` makes it share the process space of the named container so you can see its processes. The prompt `/ #` is the busybox shell. The Pod's own containers are not restarted. This is the answer when someone says "I cannot `exec`, the image has no shell": the Accounts API image `[accounts-api:1.0](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line)` has one, but a hardened image ([doc 05 section 9](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file)) may not.

**7. The changing commands.** `kubectl apply -f FILE` makes the cluster match the file (create or update, [doc 08 section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop)). Always ask first: `kubectl diff -f FILE` prints what **would** change, and `kubectl apply -f FILE --dry-run=server` sends the object to the API server to be validated without saving it. (The offline `kubernetes-validate` used in this doc is the cheap version of the same check: shape only.) The others:

| command | effect |
|---|---|
| `kubectl rollout status deployment/accounts-api` | waits and reports until the new version has replaced the old ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) |
| `kubectl rollout history deployment/accounts-api` | lists the revisions |
| `kubectl rollout undo deployment/accounts-api` | goes back to the previous revision |
| `kubectl rollout restart deployment/accounts-api` | replaces every Pod again with the same template (picks up a changed ConfigMap) |
| `kubectl scale deployment/accounts-api --replicas=4` | changes the number of copies |
| `kubectl set image deployment/accounts-api accounts-api=IMAGE:TAG` | changes the image; this is what the pipeline runs ([doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) |
| `kubectl delete pod X` | removes a Pod; its ReplicaSet makes a new one ([doc 09 section 4](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)) |
| `kubectl label`, `kubectl annotate`, `kubectl edit`, `kubectl patch` | quick changes to a live object, which the next `apply` may overwrite |

Rollout as the documentation prints it:

```
$ kubectl rollout status deployment/nginx-deployment
Waiting for deployment "nginx-deployment" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "nginx-deployment" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "nginx-deployment" rollout to finish: 1 old replicas are pending termination...
deployment "nginx-deployment" successfully rolled out
```

*sample from https://kubernetes.io/docs/tasks/run-application/update-deployment-rolling/ , not run here.*

**How to read this output.** A rolling update ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) starts new Pods and stops old ones in steps. Each line is one moment: "1 out of 2 new replicas have been updated" (one new Pod is ready, one to go), then "1 old replicas are pending termination" (all new ones are ready, the last old one is shutting down), then the last line, which is also the exit code 0 of the command. If the rollout never finishes (a Pod that never becomes ready), the command waits until `progressDeadlineSeconds` (600 seconds by default) and then ends with an error and a non-zero exit code. That non-zero code is what makes a pipeline stage fail ([doc 16 section 10](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#10-failure-handling-notifications-and-rollback)).

**8. `top`, `auth can-i`.** `kubectl top pod` and `kubectl top node` show **current** CPU and memory use; they need the metrics-server add-on in the cluster ([doc 13 section 4](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) needs it too). Memory is shown in bytes or `Mi`, CPU in `m` (millicores, a thousandth of a core). The documentation shows a Pod using about 150 MiB:

```
$ kubectl top pod memory-demo --namespace=mem-example
NAME          CPU(cores)    MEMORY(bytes)
memory-demo   <something>   162856960
```

*sample from https://kubernetes.io/docs/tasks/configure-pod-container/assign-memory-resource/ , not run here (the page itself writes `<something>` for the CPU column).*

**How to read this output.** `162856960` bytes is 162856960 / 1024 / 1024, about 155 MiB (the page says "about 150 MiB"). Compare it with the Pod's limit: a value near the limit predicts `OOMKilled` ([section 9](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled)). `kubectl auth can-i VERB RESOURCE` asks the API server whether **you** may do something, and answers `yes` or `no`:

```
$ kubectl auth can-i create deployments --namespace dev
yes
$ kubectl auth can-i create deployments --namespace prod
no
```

*sample from https://kubernetes.io/docs/reference/access-authn-authz/authorization/ , not run here.*

**How to read this output.** The same person gets `yes` in the namespace `dev` and `no` in `prod`: permissions are given per namespace ([doc 13 section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) builds exactly this). `--as USER` asks on behalf of another identity (`kubectl auth can-i list pods --as system:serviceaccount:accounts-dev:jenkins-deployer`), and `kubectl auth can-i --list` prints everything you may do in the current namespace. A `forbidden` error from any command ("cannot list resource pods ... in namespace ...") is the same `no`, spoken in full.

### Connecting back

The simple version said the question commands change nothing and the order commands do. The tables split them that way: `get`, `describe`, `logs`, `top`, `explain`, `auth can-i` read; `apply`, `rollout undo`, `scale`, `set image`, `delete` write. The hospital image maps one to one: `get` is the clipboard line, `describe` is the full chart with its event log at the bottom, `logs` is the patient's own words, and `exec` and `debug` are walking into the room.

---

## 3. kubeconfig and contexts: which cluster am I talking to?

### Simple version

`kubectl` needs to know three things before every command: **which cluster** to talk to, **who you are**, and which **namespace** to look in by default. These are kept in a small file on your laptop, the **kubeconfig**. A **context** is a named bundle of the three ("dev" means this cluster, this user, this namespace). One context is the **current** one, and every command uses it unless you say otherwise.

### Real-life example

A phone with two SIM cards. Each card is a cluster-and-user pair; the phone has a "default line for calls". If you forget which line is selected, the call goes out on the wrong one. With kubectl the wrong line can be the production cluster.

### Real-world use case

A developer has a local `kind` cluster for learning ([doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)), a shared dev cluster and a production cluster. A frequent and costly mistake is typing `kubectl delete ...` meant for dev while the current context is prod. Teams protect themselves with a shell prompt that shows the current context, with separate read-only users for production, and by always writing `--context` or `-n` on dangerous commands.

### Technical deep dive

![kubeconfig: three lists and the context that joins one of each](../diagrams/doc12_kubeconfig.png)

**How to read this diagram:** the top row is the three lists inside a kubeconfig file (blue, input): **clusters** (a name and the address of an API server), **users** (a name and a credential: a certificate, a token or a command that fetches one) and the **namespaces** that exist. The bottom row is two **contexts**, each choosing one cluster, one user and one namespace from the lists: `dev` (green) and `prod` (red; the colour is a reminder that this is the dangerous one). The green arrow on the left is `current-context: dev`: it is a single line in the file that names the context every command will use. Changing which box the arrow points at (`kubectl config use-context prod`) is the whole of "switching cluster".

**1. The file.** It lives at `~/.kube/config` unless the environment variable `KUBECONFIG` (a colon-separated list on Linux and macOS, semicolon on Windows) says otherwise, in which case the files are merged. The example in this repo has made-up servers and tokens:

```
 1  # EXAMPLE ONLY: made-up servers and a made-up token, nothing here is real
 2  apiVersion: v1
 3  kind: Config
 4  current-context: dev
 5  clusters:
 6    - name: dev-cluster
 7      cluster:
 8        server: https://dev.k8s.example.com:6443
 9    - name: prod-cluster
10      cluster:
11        server: https://prod.k8s.example.com:6443
12  users:
13    - name: ani-dev
14      user:
15        token: made-up-token-dev
16    - name: ani-prod
17      user:
18        token: made-up-token-prod
19  contexts:
20    - name: dev
21      context:
22        cluster: dev-cluster
23        user: ani-dev
24        namespace: accounts-dev
25    - name: prod
26      context:
27        cluster: prod-cluster
28        user: ani-prod
29        namespace: accounts-prod
```

**What each part does:**

- Line 1 is a comment saying every value is made up. A real kubeconfig holds credentials and must never be committed ([doc 05 section 5](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)).
- Lines 2 and 3, `apiVersion: v1` and `kind: Config`: the file is itself a small object, but one that `kubectl` reads locally and never sends to the cluster.
- Line 4, `current-context: dev`: the context used when you give no `--context`.
- Lines 5 to 11, `clusters`: a name (only a label inside this file) and `server`, the HTTPS address of the API server. A real entry also holds the authority certificate used to trust that server.
- Lines 12 to 18, `users`: a name and the credential. Here `token`; real ones use `client-certificate-data`, or an `exec` section that runs a command (cloud providers use this) to fetch a short-lived token.
- Lines 19 to 29, `contexts`: each joins a `cluster` and a `user` by name and may set a default `namespace`. Without it, commands without `-n` use the namespace `default`.

**2. Reading it with real code.** The official Python client parses kubeconfig by the same rules as `kubectl`. This helper lists the contexts (the star marks the current one) and says which server a command would call:

```
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/kubeconfig_check.py kubeconfig.example.yaml
* dev    cluster=dev-cluster   user=ani-dev   namespace=accounts-dev
  prod   cluster=prod-cluster  user=ani-prod  namespace=accounts-prod
a command run with context 'dev' would call https://dev.k8s.example.com:6443
$ cd /home/claude/work/series/out/devops/kubernetes/troubleshooting && python3 tools/kubeconfig_check.py kubeconfig.example.yaml prod
* dev    cluster=dev-cluster   user=ani-dev   namespace=accounts-dev
  prod   cluster=prod-cluster  user=ani-prod  namespace=accounts-prod
a command run with context 'prod' would call https://prod.k8s.example.com:6443
```

**How to read this output.** In the first run, the table has one line per context: `*` marks `dev` as the current context, and each line shows the cluster, user and default namespace joined by it. The last line says that a command run with the context `dev` would call `https://dev.k8s.example.com:6443`. In the second run, the context `prod` was chosen on the command line (like `kubectl --context prod ...`): the table is the same, because the file did not change and `dev` is still the current one, but the last line now names the production server. That is the whole risk and the whole protection in two lines: the **file** decides the default, the **flag** overrides it for one command.

The helper in full (path `kubernetes/troubleshooting/tools/kubeconfig_check.py`):

```
 1  """
 2  reads a kubeconfig with the official kubernetes python client (the same parsing rules kubectl follows)
 3  and prints the contexts, which one is current, and what a command would talk to
 4  usage: python3 kubeconfig_check.py kubeconfig.example.yaml [context-name]
 5  """
 6  import sys
 7  from kubernetes import config
 8  from kubernetes.client import Configuration
 9
10  path = sys.argv[1]
11  contexts, active = config.list_kube_config_contexts(config_file=path)
12  for c in contexts:
13      mark = "*" if c["name"] == active["name"] else " "
14      ctx = c["context"]
15      print(f"{mark} {c['name']:<6} cluster={ctx['cluster']:<13} user={ctx['user']:<9} namespace={ctx.get('namespace', 'default')}")
16  want = sys.argv[2] if len(sys.argv) > 2 else active["name"]
17  c = Configuration()
18  config.load_kube_config(config_file=path, context=want, client_configuration=c)
19  print(f"a command run with context '{want}' would call {c.host}")
```

**What each line does:**

- Lines 1 to 5: docstring with the usage. Lines 6 to 8: `sys`, and from the official `kubernetes` package the `config` module (it reads kubeconfig files) and the `Configuration` class (the settings a client would use).
- Line 10: the kubeconfig path is the first argument. Line 11: `list_kube_config_contexts` returns two things, the list of all contexts and the current one (`active`).
- Lines 12 to 15: one printed line per context, with `*` when its name equals the current one, then the cluster, the user and the namespace (`default` when the context sets none).
- Line 16: the context to test is the second argument, or the current one. Lines 17 and 18: load the file with that context into a fresh `Configuration` instead of the global one. Line 19: print the server address that a command run with that context would call. Nothing is sent to that address; the file only names it.

**3. The commands.**

| command | what it does |
|---|---|
| `kubectl config get-contexts` | lists contexts, a `*` on the current one (the same table as above) |
| `kubectl config current-context` | prints the name of the current one |
| `kubectl config use-context prod` | changes `current-context` in the file |
| `kubectl config set-context --current --namespace=accounts-dev` | changes the default namespace of the current context, so you can stop typing `-n` |
| `kubectl config view --minify` | prints only the current context's pieces (secrets are shown as `REDACTED` unless `--raw`) |
| `kubectl --context prod get pods` | one command against another context, the file unchanged |
| `kubectl get pods --kubeconfig ./other-config` | use another file for one command |

**4. Safer habits.** Show the context in the prompt; use `--context` and `-n` explicitly in scripts (the pipeline of [doc 16 section 9](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) does); keep production credentials read-only for humans ([doc 13 section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)); check `kubectl config current-context` before any `delete`, `apply` or `rollout undo`.

### Connecting back

The simple version said a context is a named bundle of cluster, user and namespace, and one is current. The file shows the three lists and the `current-context` line, the diagram shows the choosing, and the helper run shows that a flag changes the target of one command without touching the file.

---

## 4. A method: events, then describe, then logs

### Simple version

When something is broken, do not start by changing things. First **read what the cluster already knows**. There is a fixed order that finds the cause in nearly every case: look at the list of Pods (the `STATUS` word tells you the kind of problem), then at the **events** (what the cluster did and complained about), then at `describe` (the details of the one broken object), then at the **logs** (what the program said). Only then change the YAML.

### Real-life example

A doctor does not operate on the first complaint. The doctor reads the chart (the status), asks what happened today (the events), examines the patient (describe), and listens to what the patient says (logs). Only after that comes treatment, and afterwards the doctor checks that it worked.

### Real-world use case

Two engineers see the same red `CrashLoopBackOff`. One restarts things for an hour. The other runs `kubectl logs --previous`, reads "Could not import module app.mian", fixes a typo and finishes in five minutes. The method is not clever; it is simply that the answer is almost always already printed, one command away.

### Technical deep dive

![A Pod's road to Running, and where each failure in this doc stops it](../diagrams/doc12_pod_road.png)

**How to read this diagram:** the top row is the road every Pod travels: it is **created** (the API server stored it), **scheduled** (the scheduler picks a node), gets its **volumes and image** (the kubelet mounts volumes and pulls the image), its **container starts**, and it becomes **Ready** (the readiness probe passes, so Services send it traffic). The four red boxes below are the four places the road can stop, and each red arrow starts at the step that failed. A Pod that stops at the second step is `Pending`; at the third, `ImagePullBackOff` (or `Pending` with `ContainerCreating` when a volume is the problem); at the fourth, `CrashLoopBackOff` or `OOMKilled`; and one that gets to the fourth but never to the fifth is `Running` with `0/1` READY. Knowing which step failed is already half the answer, and `STATUS` tells you.

![The method: read what Kubernetes already knows before you guess](../diagrams/doc12_method.png)

**How to read this diagram:** five boxes in a row and one below. Box 1 (blue, the input) is `kubectl get pods`, whose `STATUS` and `READY` columns tell you which red box of the previous diagram you are in. Boxes 2, 3 and 4 (amber, processes that only read) are `get events`, `describe` and `logs`: each narrows the question. Box 5 (purple, a definition) is the only step that changes anything: edit the YAML and `kubectl apply`. Box 6 (green) is verification: `kubectl rollout status` and a new `get pods` where READY is full and RESTARTS stops growing. The grey note says what to do if steps 2 to 4 do not name the cause: `exec`, `port-forward` or `debug`, from [section 2](#2-the-kubectl-commands-that-matter-and-what-each-answer-means).

**1. The order, in commands.** Use the namespace of the doc ([doc 08 section 6](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)):

```
kubectl get pods -n accounts-dev                        # 1. which Pod, which STATUS, how many RESTARTS
kubectl get events -n accounts-dev --sort-by=.lastTimestamp   # 2. what happened, oldest first
kubectl describe pod POD -n accounts-dev                # 3. State, Last State, Reason, events of this Pod
kubectl logs POD -n accounts-dev --previous             # 4. the last words of the dead container
```

**2. What each step is good for.**

| symptom in `get pods` | the question | the step that answers it | section |
|---|---|---|---|
| `Pending` | was it scheduled at all? | `describe`: the events at the bottom, from `default-scheduler` | [here](#4-a-method-events-then-describe-then-logs) and [section 7](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) |
| `ContainerCreating` for long | is a volume or the image the delay? | `describe` events: `FailedMount`, `Pulling` | [section 7](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage), [section 5](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) |
| `ErrImagePull`, `ImagePullBackOff` | what did the registry answer? | `describe` events: the `Failed` line ends with the registry's reason | [section 5](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) |
| `CrashLoopBackOff`, rising RESTARTS | why does the program exit? | `describe` (`Last State: Terminated`, `Exit Code`), then `logs --previous` | [section 6](12%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff), [section 9](12%20kubectl%20and%20troubleshooting_3.md#9-oomkilled) |
| `Running`, READY `0/1` | which probe fails? | `describe` events: `Unhealthy`; then `get endpoints` | [section 8](12%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe) |
| `Running`, READY `1/1`, but the Service gives nothing | is the Pod in the Service's endpoints? | `get endpoints`, compare labels | [section 10](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label) |

**3. Three rules that save time.**

1. **Events are the cluster's own words; logs are the program's words.** A Pod that never started has no logs, only events. A Pod that started has both. Start with events.
2. **A status word is a summary of a state, not a cause.** `CrashLoopBackOff` means "it keeps crashing and I am waiting before the next try"; the cause is in `Last State` and the logs. `ImagePullBackOff` means "pulling failed and I am waiting"; the cause is in the `Failed` event just before it.
3. **Look at a live Pod, not only the Deployment.** The Deployment says what you wanted; the Pod says what happened. Many problems are visible only in `describe pod`. Use `kubectl get pods -l app.kubernetes.io/name=accounts-api` to find the Pod names.

**4. The repair loop.** Change the YAML, then `kubectl diff -f FILE`, `kubectl apply -f FILE`, `kubectl rollout status deployment/accounts-api -n accounts-dev`, `kubectl get pods`. If the new version is worse, `kubectl rollout undo deployment/accounts-api -n accounts-dev` goes back ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)). Each case in parts 2 and 3 ends with its `diff`, which is the whole repair.

### Connecting back

The simple version said: read before changing. The diagrams show it as two maps: the road a Pod travels (where it stopped tells you the kind of problem) and the order of the commands (cheap reads first, one change last). The tables turn each symptom into the one command that answers it, and the three rules say why the order matters.
