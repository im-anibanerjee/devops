# 08 — Kubernetes fundamentals and architecture, part 5 of 5: a cluster of your own, how this doc was captured, and the questions

[Part 4](08%20kubernetes%20fundamentals_4.md) covered where objects live and how to check a manifest with no cluster. The honest limit of all four parts so far is that **no cluster was available to run on**. This part is the cure for Ani's own machine: how to get a small Kubernetes cluster on a Windows laptop (kind, minikube, or the one inside Docker Desktop), what each one is, what to run first, and what the first outputs look like. Then the section that lists exactly what was run for real in this doc, what was a simulation, what was a documentation sample and what was not run, and the interview and practice questions.

Every command in [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) is **for you to run**. Their outputs are labelled documentation samples (the machine that wrote this doc has no `kubectl` and no cluster), each with its source.

This is part 5 of 5. It covers [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop), [section 12](#12-how-the-output-in-this-doc-was-actually-captured) and [section 13](#13-interview-questions-and-practice-questions). Doc 09 starts from here: its first command is `kubectl apply` of the Accounts API Deployment on the cluster you create below ([doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).

**Common questions about this part, and where each one is answered:**

- What are kind, minikube and Docker Desktop's Kubernetes, and which should I use? → [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)
- How do I install them on Windows, and what do I run first? → [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)
- How do I get my own image `accounts-api:1.0` into a local cluster? → [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)
- Which parts of doc 08 were real, which were simulations, which were samples, and what could not be obtained here? → [section 12](#12-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions on Kubernetes fundamentals? → [section 13](#13-interview-questions-and-practice-questions)
- What does the practice file contain? → [section 13](#13-interview-questions-and-practice-questions)
- Where is every helper file of this doc shown in full, line by line? → [section 11](#11-every-helper-file-of-this-doc-in-full)

---

## 10. A local cluster for learning: kind, minikube and Docker Desktop

### Simple version

You do not need a data centre to learn Kubernetes. Three tools make a small real cluster on your own laptop. **kind** ("Kubernetes in Docker") runs each cluster node as a Docker container. **minikube** makes a one-node cluster in a container or a small virtual machine and comes with handy add-ons. **Docker Desktop** has a tick box, *Enable Kubernetes*, that starts one for you. They are real Kubernetes, with the same API server, scheduler and kubelet of [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster); they are only small.

### Real-life example

A flight simulator and a model railway. Neither is the real aircraft or the real network, but the controls work the same way, so what you practise carries over. A local cluster has one machine (or a few containers pretending to be machines), no real traffic, and no cost: you can break it and rebuild it in a minute.

### Real-world use case

Developers use a local cluster to try a manifest before sending it to the shared one, and pipelines use a throw-away kind cluster to test deployments (it starts and stops quickly because it is just containers). For Ani's interview preparation it is the way to turn the doc's samples into his own outputs: run the commands, and replace the labelled samples with what appears on his screen.

### Technical deep dive

![Three ways to get a cluster on a laptop](../diagrams/doc08_local_clusters.png)

**How to read this diagram:** three columns, one per tool. **kind** (green, "Kubernetes IN Docker"): each node is a Docker container, you choose the number of nodes, you can have several clusters side by side, it needs Docker running, and `kind load docker-image` puts an image you built into its nodes. **minikube** (blue, "a local cluster tool"): one node in a Docker container or a virtual machine (Hyper-V and others), add-ons such as ingress and a dashboard built in, simple start, stop and delete commands, and it needs a "driver" such as Docker. **Docker Desktop** (amber, "a checkbox in Settings"): Settings, Kubernetes, Enable; its *kubeadm* mode gives one node and its *kind* mode several; the context is named `docker-desktop`; nothing else to install; the least control over the setup.

**1. What is the same and what differs.** All three give you a real API server, scheduler, controller manager, etcd, kubelet and containerd, all in one place (even the control plane's own programs run as Pods in the `kube-system` namespace, as the sample of step 5 shows). They differ in how the "machines" are made and how much you can configure.

| | kind | minikube | Docker Desktop |
|---|---|---|---|
| what a node is | a Docker container | a Docker container or a VM | one node; kind mode: several |
| install | one binary (`kind`) | one binary (`minikube`) | part of Docker Desktop |
| many nodes | yes, by a config file | yes (`minikube node add`) | only in its kind mode |
| several clusters at once | yes | yes (profiles) | one |
| load a local image | `kind load docker-image NAME` | `minikube image load NAME` | shares its image store in kubeadm mode (check the docs of your version) |
| extras | none built in | add-ons (ingress, metrics-server, dashboard) | none |
| good for | tests, pipelines, multi-node tries | trying add-ons, a guided start | fastest start if you already have Docker Desktop |

The first four rows follow the tools' own documentation ([kind](https://kind.sigs.k8s.io/docs/user/quick-start/), [minikube](https://minikube.sigs.k8s.io/docs/start/), [Docker Desktop](https://docs.docker.com/desktop/use-desktop/kubernetes/)); none of it was run here. The series uses **kind** in its examples because it behaves like a pipeline's throw-away cluster, and because the commands are the same on Windows, macOS and Linux.

**2. Installing on Windows (commands for you to run).** First you need the command-line client, `kubectl`, and a container engine (Docker Desktop with WSL 2, already used for docs 01 to 05). Open **PowerShell**.

```
winget search kubectl
winget install -e --id Kubernetes.kubectl
kubectl version --client
choco install kind
kind version
```

**What each line does:** line 1 searches for the `kubectl` package so you can confirm the exact package name on your machine (package names change; this one is the common one). Line 2 installs it. Line 3 prints the client version, which proves the install worked. Line 4 installs `kind` through Chocolatey, the install method shown on the kind page; if you do not use Chocolatey, that page also shows a PowerShell download of `kind-windows-amd64`, moved to a folder on your PATH and named `kind.exe`. Line 5 prints its version. For minikube the documented options are `winget install Kubernetes.minikube` or `choco install minikube` ([source](https://minikube.sigs.k8s.io/docs/start/)), then `minikube start`. For Docker Desktop's cluster there is nothing to install: **Settings, Kubernetes, Enable Kubernetes, choose a provisioning method (kubeadm for one node, kind for several), Apply** ([source](https://docs.docker.com/desktop/use-desktop/kubernetes/)), and its context name is `docker-desktop`.

A rule to know: `kubectl` should be within one minor version of the cluster's Kubernetes version (for example client 1.33 to 1.35 against a 1.34 server). This is the documented version-skew policy.

**3. The first ten minutes (commands for you to run).** Create a cluster, look at it, apply this doc's first manifest and look at the Pod:

```
kind create cluster --name learn
kubectl cluster-info --context kind-learn
kubectl get nodes
kubectl get pods -A
kubectl apply -f namespace-accounts-dev.yaml
kind load docker-image accounts-api:1.0 --name learn
kubectl apply -f pod-accounts-api.yaml
kubectl get pod accounts-api-pod -n accounts-dev -o wide
kubectl port-forward pod/accounts-api-pod 8080:8000 -n accounts-dev
```

**What each line does:**

- Line 1 creates a cluster named `learn` (one control-plane node, as a Docker container).
- Line 2 prints where the API server and CoreDNS are, for the context `kind-learn`.
- Line 3 lists nodes; line 4 lists every Pod of every namespace (`-A`), including the cluster's own.
- Line 5 creates the namespace of [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file).
- Line 6 copies the image `accounts-api:1.0` (the one you built in doc 02, which exists only in your Docker) **into the node**. A kind node is its own little machine with its own image store, so it cannot see your Docker's images until you load them. If you skip this, the Pod ends in `ErrImagePull` or `ImagePullBackOff`, because the cluster tries to download `accounts-api:1.0` from Docker Hub, where it does not exist ([doc 12](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff)).
- Line 7 applies the Pod of [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status); line 8 shows it with its node and IP address (`-o wide`).
- Line 9 forwards your local port 8080 to port 8000 of the Pod, so the browser can open `http://127.0.0.1:8080/docs` and see the Accounts API's documentation page. Leave it running while you look, then press Ctrl+C.

**4. What you should see: documentation samples.** The first sample is the output of line 1. It is **not run here**; it is written from the format the kind documentation describes. The real output has a check mark and a small picture at the end of each line, left out of the sample (they are not plain text).

```
sample from the kind quick start (https://kind.sigs.k8s.io/docs/user/quick-start/), not run here; the real output has check marks and small pictures at the end of each line, left out here
$ kind create cluster --name learn
Creating cluster "learn" ...
 [ok] Ensuring node image (kindest/node:v1.34.0)
 [ok] Preparing nodes
 [ok] Writing configuration
 [ok] Starting control-plane
 [ok] Installing CNI
 [ok] Installing StorageClass
Set kubectl context to "kind-learn"
You can now use your cluster with:

kubectl cluster-info --context kind-learn

$ kind get clusters
learn
```

**How to read this output:** `Creating cluster "learn"` names it. Each line that follows is one stage: **Ensuring node image** downloads or finds the Docker image that contains Kubernetes (the first run is the slow one: that is a large download); **Preparing nodes** starts the node container; **Writing configuration** and **Starting control-plane** run the setup of the API server, etcd, scheduler and controller manager inside the node; **Installing CNI** adds the Pod network; **Installing StorageClass** adds default storage ([doc 11](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives)). The last lines say kind **set your kubectl context** to `kind-learn` (it edited the kubeconfig of [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)) and print the command to use it. `kind get clusters` lists the clusters it made.

**5. The cluster's own Pods: a documentation sample.** `kubectl get nodes` and `kubectl get pods -A` right after creation.

```
sample from the kind quick start (https://kind.sigs.k8s.io/docs/user/quick-start/) and the Docker Desktop page (https://docs.docker.com/desktop/use-desktop/kubernetes/), not run here; the node name follows kind's naming (cluster name + "-control-plane"), Docker Desktop's single node is called docker-desktop
$ kubectl get nodes
NAME                  STATUS   ROLES           AGE   VERSION
learn-control-plane   Ready    control-plane   62s   v1.34.0

$ kubectl get pods -A
NAMESPACE            NAME                                          READY   STATUS    RESTARTS   AGE
kube-system          coredns-7d764666f9-4x2kc                      1/1     Running   0          55s
kube-system          coredns-7d764666f9-wq7ls                      1/1     Running   0          55s
kube-system          etcd-learn-control-plane                      1/1     Running   0          63s
kube-system          kindnet-9xjrp                                 1/1     Running   0          55s
kube-system          kube-apiserver-learn-control-plane            1/1     Running   0          63s
kube-system          kube-controller-manager-learn-control-plane   1/1     Running   0          63s
kube-system          kube-proxy-5hs6t                              1/1     Running   0          55s
kube-system          kube-scheduler-learn-control-plane            1/1     Running   0          63s
local-path-storage   local-path-provisioner-67b8995b4b-ktn2l       1/1     Running   0          55s
```

**How to read this output:**

- **`kubectl get nodes`**: one node, `learn-control-plane`, `STATUS Ready` (its kubelet reports healthy), `ROLES control-plane` (it also runs your Pods, because there is no other node), and `VERSION` is the Kubernetes version of the node image. Docker Desktop's page says its single node is called `docker-desktop`.
- **`kubectl get pods -A`** is the architecture of [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) on one screen. In `kube-system`: `etcd-...`, `kube-apiserver-...`, `kube-controller-manager-...` and `kube-scheduler-...` are the **control plane**, running as Pods of the node itself (that is how `kubeadm`-built clusters work); `kube-proxy-...` is the node's network-rules program; `kindnet-...` is the network plugin (the CNI) that gives Pods addresses; the two `coredns-...` Pods are the cluster DNS ([doc 10](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). `local-path-provisioner` in its own namespace is the default storage. `READY 1/1` means the one container of the Pod is ready; `RESTARTS 0` means it has not been restarted.

**6. Your first Pod: a documentation sample.**

```
sample from the Kubernetes task page on port-forwarding (https://kubernetes.io/docs/tasks/access-application-cluster/port-forward-access-application-cluster/), not run here; the one-line answers and columns are the standard ones, the names, times and the IP address are examples
$ kubectl apply -f pod-accounts-api.yaml
pod/accounts-api-pod created

$ kubectl get pod accounts-api-pod -n accounts-dev -o wide
NAME               READY   STATUS    RESTARTS   AGE   IP           NODE                  NOMINATED NODE   READINESS GATES
accounts-api-pod   1/1     Running   0          14s   10.244.0.5   learn-control-plane   <none>           <none>

$ kubectl port-forward pod/accounts-api-pod 8080:8000 -n accounts-dev
Forwarding from 127.0.0.1:8080 -> 8000
Forwarding from [::1]:8080 -> 8000
```

**How to read this output:** `pod/accounts-api-pod created` is the answer of step 3 of [section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod): the object is **stored**, nothing is promised about running yet. The table from `-o wide` shows the Pod after it started: `READY 1/1`, `STATUS Running`, an **IP** inside the cluster's Pod network (`10.244.0.5`, an example), and the **NODE** the scheduler chose (the only one). The two `Forwarding from` lines are `port-forward` running: connections to `127.0.0.1:8080` on your machine now reach port 8000 of the Pod.

**7. Cleaning up.** `kubectl delete -f pod-accounts-api.yaml` removes the Pod; `kind delete cluster --name learn` removes the whole cluster (its Docker container and its entry in the kubeconfig). With minikube: `minikube delete`. With Docker Desktop: untick Enable Kubernetes.

**8. Common first problems, and which part of this doc explains them.**

| what you see | likely cause | look at |
|---|---|---|
| `kubectl` cannot connect (`connection refused`) | Docker Desktop not running, or the cluster is not created, or the wrong context | [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file) (current context) |
| Pod `ErrImagePull` / `ImagePullBackOff` | the image is not inside the node | step 6 of the list above, [doc 12](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff) |
| Pod `Pending` | no node has room, or a missing volume | [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) (the scheduler), [doc 12](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) |
| `error validating data: unknown field` | a typo in the manifest | [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) |
| everything works, but you changed a Pod and it came back | it belongs to a ReplicaSet or Deployment | [section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop), [doc 09](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive) |

### Connecting back

The simple version said three tools give you a real small cluster on a laptop. The comparison shows how each makes its machines, the install lines show how to get them on Windows (with their sources), and the first-ten-minutes list takes you from nothing to the Accounts API Pod answering on `127.0.0.1:8080`. The samples are the proof you will compare with: the `kube-system` Pods in step 5 are the control plane of [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) made visible, and `Running` with an IP and a node is the end of the nine steps of [section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod). The flight simulator works the same way: small, safe, and the controls are real.

---

## 11. Every helper file of this doc, in full

### Simple version

Five small files of `kubernetes/basics/` were used as test material and were only shown in pieces: one Python file that lists which `apiVersion` each everyday kind uses (`api_versions.py`), and four deliberately broken manifests (`bad-missing-selector.yaml`, `bad-unknown-field.yaml`, `bad-apiversion.yaml`, `bad-unquoted-label.yaml`) used to show what the schema checker catches. This section shows each one complete and explains every line. None of them is meant to be sent to a cluster; the four broken ones are broken **on purpose**. The other files of the folder are shown in full in the sections that use them.

### Real-life example

A driving teacher keeps a set of forms with one planted mistake each (a missing signature, a made-up box, an old form number, a date written as a number) to see whether the examiner catches them. The four broken manifests are those forms. The Python file is the teacher's table of which form number each kind of paperwork uses today.

### Real-world use case

Pipelines that check Kubernetes files before applying them keep a few known-bad files as tests of the checker itself: if the checker stops complaining about them, the checker is broken. And a table of `apiVersion` values saves real time, because writing the wrong one is a frequent first error.

### Technical deep dive

All five files are in `kubernetes/basics/` ([section 1](08%20kubernetes%20fundamentals_1.md#1-what-doc-08-adds-and-where-it-lives-the-folder-after-doc-08)); lines are counted from 1 at the top of each file. The checker used on the four YAML files is the schema validator introduced in [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) (`kubernetes-validate`, run against Kubernetes 1.34 and 1.37; no cluster was used).

**1. `kubernetes/basics/api_versions.py` prints the `apiVersion` of everyday kinds, read from the real schema.** Used in [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status). It needs the Python package `kubernetes-validate`, which carries a copy of the Kubernetes API schema.

```
# lists the apiVersion of everyday kinds, read from the real api schema bundled in kubernetes-validate (Kubernetes 1.34)
import json, os, kubernetes_validate
base = os.path.join(os.path.dirname(kubernetes_validate.__file__), "kubernetes-json-schema", "v1.34.0-local")
defs = json.load(open(os.path.join(base, "_definitions.json")))["$defs"]
want = ["Pod", "Service", "ConfigMap", "Secret", "Namespace", "ServiceAccount", "PersistentVolumeClaim", "Deployment", "ReplicaSet",
        "StatefulSet", "DaemonSet", "Job", "CronJob", "Ingress", "NetworkPolicy", "HorizontalPodAutoscaler", "Role", "RoleBinding"]
found = {}
for d in defs.values():
    for gvk in d.get("x-kubernetes-group-version-kind", []):
        if gvk["kind"] in want:
            api = gvk["version"] if gvk["group"] == "" else gvk["group"] + "/" + gvk["version"]
            found.setdefault(gvk["kind"], set()).add(api)
print(f"{'kind':26} apiVersion")
for k in want:
    print(f"{k:26} {', '.join(sorted(found.get(k, [])))}")
```

**What each line does:**

- Line 1 is a comment: the table is read from the real API schema bundled in `kubernetes-validate`, for Kubernetes 1.34.
- Line 2 imports `json`, `os` and the validator package itself (only to find where it is installed).
- Line 3 builds the path of the folder with the 1.34 schema files, next to the installed package.
- Line 4 loads the file `_definitions.json` and takes its `$defs`: one entry for every type the API knows.
- Lines 5 and 6 list the eighteen kinds to look up: Pod, Service, ConfigMap, Secret, Namespace, ServiceAccount, PersistentVolumeClaim, Deployment, ReplicaSet, StatefulSet, DaemonSet, Job, CronJob, Ingress, NetworkPolicy, HorizontalPodAutoscaler, Role and RoleBinding.
- Line 7 makes an empty table of what is found.
- Lines 8 and 9 go through every definition and every group-version-kind it declares (the schema key `x-kubernetes-group-version-kind`).
- Line 10 keeps only the kinds in the wanted list.
- Line 11 builds the `apiVersion` text: the core group has an empty group name, so only the version is used (`v1`); every other group is written `group/version` (`apps/v1`).
- Line 12 adds it to the table; a set is used, because a kind can appear in more than one version.
- Lines 13 to 15 print a header and then one line per wanted kind with its sorted `apiVersion` values. The captured output is in [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status).

**2. `kubernetes/basics/bad-missing-selector.yaml` is a Deployment without `spec.selector`.** The schema marks `selector` as required in a Deployment, so the validator answers `'selector' is a required property` and exits with 1 ([section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)). The reason a selector matters is [section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations).

```
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo
spec:
  replicas: 2
  template:
    metadata:
      labels:
        app: demo
    spec:
      containers:
        - name: web
          image: demo:1
```

**What each line does:**

- Line 1 names the API group and version, `apps/v1`; line 2 the kind, `Deployment`.
- Lines 3 and 4 give it the name `demo`.
- Line 5 starts the desired state, `spec`; line 6 asks for two copies of the Pod.
- Line 7 starts the Pod template. **There is no `selector:` before it: that is the planted mistake.**
- Lines 8 to 10 give the Pods the label `app: demo`.
- Lines 11 to 14 describe the one container, `web`, from the image `demo:1`.

**3. `kubernetes/basics/bad-unknown-field.yaml` has a made-up field inside a container.** This file is correct except for line 18, `replica: 3`, which no container has. Without `--strict` the validator ignores unknown fields and says `passed`; with `--strict` it says `Additional properties are not allowed ('replica' was unexpected)` ([section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)).

```
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo
spec:
  replicas: 2
  selector:
    matchLabels:
      app: demo
  template:
    metadata:
      labels:
        app: demo
    spec:
      containers:
        - name: web
          image: demo:1
          replica: 3
```

**What each line does:**

- Lines 1 to 6 are the same as above: a `Deployment` of `apps/v1` named `demo` with two replicas.
- Lines 7 to 9 are the selector: it picks Pods with the label `app: demo`.
- Lines 10 to 13 are the Pod template and its label, which matches the selector.
- Lines 14 to 17 describe the container `web` with the image `demo:1`.
- Line 18, `replica: 3`, is the **planted mistake**: it looks like the number of copies, but it sits inside the container, where no such field exists. The right place is `replicas` in line 6.

**4. `kubernetes/basics/bad-apiversion.yaml` uses an `apiVersion` that no longer exists.** Everything is correct except line 1. The validator has no schema for `apps/v1beta1`, so it only warns (`Couldn't find schema`) and exits with 0: a pipeline that checks only the exit code would pass this file ([section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)).

```
apiVersion: apps/v1beta1
kind: Deployment
metadata:
  name: demo
spec:
  replicas: 2
  selector:
    matchLabels:
      app: demo
  template:
    metadata:
      labels:
        app: demo
    spec:
      containers:
        - name: web
          image: demo:1
```

**What each line does:**

- Line 1 is the **planted mistake**: `apps/v1beta1` is an old name of the API version; the right line is `apiVersion: apps/v1`.
- Line 2 is the kind, `Deployment`; lines 3 and 4 the name `demo`.
- Lines 5 and 6 start the desired state with two replicas.
- Lines 7 to 9 are the selector for the label `app: demo`.
- Lines 10 to 13 are the Pod template and its label.
- Lines 14 to 17 describe the container `web` from the image `demo:1`.

**5. `kubernetes/basics/bad-unquoted-label.yaml` has a label value that YAML reads as a number.** The label `app.kubernetes.io/version: 1.0` is written without quotes, so the YAML reader turns it into the number 1.0, but label values must be text; the validator answers `1.0 is not of type 'string'` ([section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)).

```
apiVersion: v1
kind: Pod
metadata:
  name: demo
  labels:
    app.kubernetes.io/name: accounts-api
    app.kubernetes.io/version: 1.0
spec:
  containers:
    - name: web
      image: demo:1
```

**What each line does:**

- Line 1 names `v1`, the core group; line 2 the kind, `Pod`.
- Lines 3 to 7 are the metadata: the name `demo` and two labels.
- Line 6 is a correct label: the value `accounts-api` is text.
- Line 7 is the **planted mistake**: `1.0` without quotes is a float. The right line is `app.kubernetes.io/version: "1.0"`.
- Lines 8 to 11 are the desired state: one container `web` from the image `demo:1`.

### Connecting back

The simple version compared the five files to a table of form numbers and four forms with one planted mistake each. Each broken file has one mistake and one named complaint (or, for the old `apiVersion`, a warning only), and the table file prints the right form numbers. All five are on the page in full, so the checks of [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) can be repeated from the doc alone.

---

## 12. How the output in this doc was actually captured

### Simple version

This doc was written on a machine that has Docker and Python but **no Kubernetes cluster and no `kubectl`**, and cannot get either. So some things in it were run for real, some are small simulations of an idea, some are documentation samples, and some were not run at all. This section lists each, so that nothing is trusted more than it deserves.

### Real-life example

A travel guide whose author could visit the airport and the train station but not the mountain: it says "I saw the airport", "I heard the mountain described by a local guide (sample)", and "I drew this map from the tourist office's leaflet (simulation)".

### Real-world use case

When you follow a tutorial and your result differs, the first question is what exactly the author ran. For an interview the same habit helps: you can say "I ran the real thing for these parts, and I know the others from the documentation".

### Technical deep dive

**1. The attempt to get Kubernetes tools (made first, using only the package managers).** The shared result is also on the series' coordination board (`board/provides_08.md`). It is a real run:

```
$ pip list | grep -i -E "^(kubernetes|kubernetes-validate|pyyaml) "
kubernetes                37.0.3
kubernetes-validate       1.37.0
PyYAML                    6.0.5
$ kubernetes-validate --version
1.37.0
$ kubectl version --client
kubectl: not found
$ pip download kubectl
ERROR: Could not find a version that satisfies the requirement kubectl (from versions: none)
ERROR: No matching distribution found for kubectl
$ npm view kubectl version description
version = '0.0.0'
description = ''
```

**How to read this output:** `pip list` shows the three packages that do exist and were installed: **kubernetes 37.0.3** (the official Python client, which carries a model class for every API object), **kubernetes-validate 1.37.0** (the offline validator, with bundled API schemas for Kubernetes 1.25 to 1.37) and **PyYAML 6.0.5**. `kubectl: not found`: there is no `kubectl` on this machine. `pip download kubectl` fails with "No matching distribution", and `npm view kubectl` shows an **empty package** (version 0.0.0, no description), so the name on the package managers is not the tool. The same search found nothing real for `kind`, `k3s`, `helm` or `kubeconform` (the pip and npm packages with those names are unrelated programs), and an npm package named `minikube` is a third-party wrapper that would download about 900 MB of images from hosts this machine cannot reach, so it was not tried. Nothing else was probed.

**2. What ran for real.**

| what | where | tool |
|---|---|---|
| Docker alone: restart on failure, a killed container, three copies, a name conflict | [section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do) | Docker engine 29.10.2 with the stand-in base image `pybase:2` |
| a Pod built with the official client's classes, and the JSON of it | [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status) | Python `kubernetes` 37.0.3 |
| the HTTP requests `kubectl` would send (method, URL, body), for six commands | [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) | the same client, with its send function replaced by a printing one |
| the apiVersion of 18 kinds, the fields of `metadata`, a Pod's `status` | [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status) | read from the client's classes and the bundled 1.34 schema |
| the YAML reading surprises (`1.0`, `yes`, `08`) | [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status) | PyYAML |
| validation of 2 good manifests and 4 broken ones, against 1.34 and 1.37 | [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status), [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) | `kubernetes-validate 1.37.0`, `--strict` |
| the fields of `Deployment.spec` and others (a small explain) | [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) | the real bundled schema |
| reading a kubeconfig file | [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file) | the client's own loader on a made-up file |

**3. Teaching simulations (not clusters, not Kubernetes output; each prints its label first).**

| what | where | file |
|---|---|---|
| the reconciliation loop on a list of Pods | [section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop) | `reconcile_sim.py` |
| the path from `kubectl apply` to a running Pod | [section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod) | `applyflow_sim.py` |
| label selector matching (a reimplementation of the documented rules) | [section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations) | `selectors_demo.py` |

What they leave out is said where each is shown: real controllers watch instead of ticking, the real scheduler has many more rules, and nothing in them is Kubernetes code.

**4. Labelled documentation samples (written from the official documentation, not run here).** Each is marked at its top with its source:

| sample | where | source |
|---|---|---|
| the Events table of a Pod (first five lines) | [section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod) | the Kubernetes task page "Configure Liveness, Readiness and Startup Probes" (https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/) |
| `kubectl config get-contexts` and related | [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file) | the layout in the kubectl reference (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_config/kubectl_config_get-contexts/) |
| `kubectl api-resources` | [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) | the kubectl reference (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_api-resources/) |
| `kubectl explain` | [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) | the kubectl reference (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_explain/); the reference page text could not be read fully here, so the layout is from general documented behaviour, and the page says it differs between versions |
| `kind create cluster`, `get nodes`, `get pods -A`, `apply`, `port-forward` | [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) | the kind quick start (https://kind.sigs.k8s.io/docs/user/quick-start/), Docker Desktop (https://docs.docker.com/desktop/use-desktop/kubernetes/), and the standard layouts of `kubectl get` |

The install commands in [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) come from the kind page (`choco install kind`, the PowerShell download), the minikube page (`winget install Kubernetes.minikube`, `choco install minikube`, `minikube start`) and Docker Desktop's page (Settings, Kubernetes). The `winget install -e --id Kubernetes.kubectl` line is the common package id and was not checked against a package source here; that is why the line before it is `winget search kubectl`.

**5. What was not run at all.** Any `kubectl` command against any cluster. Scheduling, probes, rolling updates and OOM kills (docs 09 and 12 show what could be proven for them without a cluster). The behaviour of etcd, the failure table in [section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) (it is the documented design, stated as such), the claim that dockershim was removed in Kubernetes 1.24, the version-skew rule in [section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop), the label character rules in [section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations), and the installation of kind, minikube and Docker Desktop on Windows. Those are general knowledge from the Kubernetes documentation; none of it was demonstrated here.

**6. Two real surprises, kept on purpose.** (1) `docker kill` on a container with `--restart always` left it exited ([section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do)). (2) `kubernetes-validate` reports a removed `apiVersion` only as a `WARN` with exit code 0, so an exit-code-only check would pass it ([section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)).

**7. What the Kubernetes version was.** Manifests were validated against Kubernetes **1.34** and **1.37** (the bundled schemas); every sample cluster output carries made-up names and times and a v1.34 version string for consistency with the validated version. None of it came from a real cluster.

### Connecting back

The simple version said some things ran for real, some are simulations, some are samples and some were not run. The tables list each with its section and its source, including the real search that showed no cluster could be had. The travel guide holds: the airport was visited, the mountain was described by someone else, and the map is labelled as a drawing.

---

## 13. Interview questions and practice questions

### Simple version

Twelve questions an interviewer could ask about Kubernetes fundamentals, with short answers in plain words, each pointing to the section that proves the answer. Then the eight practice questions in the practice file.

### Real-life example

Like a driving test: first the questions about the rules (interview questions), then the actual driving (the practice file, on your own machine).

### Real-world use case

"Explain Kubernetes to me, and what happens when I run `kubectl apply`?" opens many devops and backend interviews. Your notes say Kubernetes was real experience on an earlier project: attach these answers to the things you actually did there, and the answer stops being a definition and becomes a story.

### Technical deep dive

**Interview questions, with short answers:**

1. **What is Kubernetes and why do we need it when we have Docker?** A system that runs containers across many machines and keeps them in the state you declare: the number of copies, healthy, updated gradually, reachable by a stable address. Docker alone runs containers when told, on one machine, and does not replace a lost copy or a lost machine. ([section 2](08%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do))
2. **What does "declarative" mean, and what is a reconciliation loop?** You describe the desired state; controllers compare it with the actual state and act to close the gap, over and over. It is level-triggered: it reacts to the current state, not to an event, so it recovers even after missing events. ([section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop))
3. **Name the control plane components and what each does.** API server (the only door; authenticates, authorizes, validates, stores), etcd (the store of all objects), scheduler (chooses a node for each new Pod), controller manager (runs the loops), and the cloud controller manager (cloud-specific loops). ([section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster))
4. **And the node components?** kubelet (starts containers through the runtime, runs probes, reports status), kube-proxy (Service network rules), a container runtime (containerd). ([section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster))
5. **What happens when you run `kubectl apply -f deployment.yaml`?** `kubectl` sends the object to the API server; it is validated and stored in etcd; the Deployment controller creates a ReplicaSet; the ReplicaSet controller creates Pods; the scheduler assigns each Pod a node; the kubelet there starts the containers through the runtime and reports status. The controllers never call each other: they watch the API server. ([section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod))
6. **What are `apiVersion`, `kind`, `metadata`, `spec` and `status`?** The type of object, its identity, the state you want, and the state that is true (written by Kubernetes). `spec` against `status` is desired against actual. ([section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status))
7. **What is a label, a selector and an annotation?** A label is a key and value tag used to find objects; a selector (`matchLabels`, `matchExpressions`) finds objects by labels; an annotation is a note for tools and people, not used for selection. A wrong label selects nothing without any error. ([section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations))
8. **What is a namespace? Does it isolate the network?** A name scope inside a cluster for names, permissions and quotas. It does not isolate the network by default; a NetworkPolicy does that. ([section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file))
9. **What is a kubeconfig and a context? How do you avoid running a command on production by mistake?** A file with clusters, users and contexts (cluster plus user plus namespace); the current context decides where commands go. Check `kubectl config current-context` before changing anything, and keep separate contexts and namespaces. ([section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file))
10. **How can you check a manifest before you have a cluster?** Validate it against the Kubernetes API schema (`kubernetes-validate --strict`), then rehearse on a real API server with `kubectl apply --dry-run=server`. The offline check cannot see cross-object mistakes. ([section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation))
11. **kind, minikube, Docker Desktop: what are they?** Ways to run a small real cluster locally: kind runs nodes as Docker containers, minikube a node in a container or VM with add-ons, Docker Desktop a tick box. ([section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop))
12. **Why did my Pod say `ImagePullBackOff` on a local cluster with an image I built myself?** The image exists in your Docker, not inside the cluster's node. Load it (`kind load docker-image`) or push it to a registry the cluster can reach. ([section 10](#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop), [doc 12](12%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff))

**The practice file.** `practice/08 kubernetes fundamentals.sh` has eight solved questions. Each is a few shell commands followed by `try_it_out` blocks: real output where a command can run without a cluster (Docker, the Python client, the validator), and a clearly labelled sample (`output (sample from <source>, not run here)`) where only a cluster could print it. It needs `pip install kubernetes kubernetes-validate pyyaml` in a virtual environment, and Docker for question 1. On your own machine, use `python:3.13-slim` wherever it says `pybase:2`.

1. Show what Docker alone does when a container crashes, is killed, or is one of three copies.
2. Run the reconciliation-loop simulation and the apply-to-running-Pod simulation, and read them.
3. Build a Pod with the Python client and print the JSON the API server would receive.
4. Print the HTTP requests `kubectl` would send for six common commands.
5. Run the label selector program and find the selector that selects nothing.
6. Validate a good and three broken manifests offline, and read what each result means.
7. Read a kubeconfig file with the real loader, and see the `kubectl config` commands (sample).
8. Create a kind cluster, apply the Pod, port-forward to it and ask what a field means (labelled samples, plus one real offline step; run it on your machine and compare).

### Connecting back

The simple version said the questions are the rules and the practice file is the driving. Each of the twelve answers points to the section with the proof or the labelled sample, and the practice file lets you repeat every real run on your own machine and replace every sample with your own output.
