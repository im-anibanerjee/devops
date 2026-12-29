# 10 — Kubernetes fundamentals and architecture, part 2 of 5: the parts of a cluster, and the path from `kubectl apply` to a running Pod

[Part 1](10%20kubernetes%20fundamentals_1.md) explained why Kubernetes exists and the one idea behind it: you declare a desired state and controllers keep making it true. This part opens the box. Which programs make up a cluster, which of them run the loops, where the desired state is stored, and what happens, in order, when you run `kubectl apply -f` on a file. It uses the same labels as part 1: real runs (the Python client building the exact HTTP requests `kubectl` sends, without any server), a **teaching simulation** of the apply path (labelled on its first line), and one **documentation sample** of Pod events.

This is part 2 of 5. It covers [section 4](#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) and [section 5](#5-what-happens-between-kubectl-apply-and-a-running-pod). Part 3 covers the objects themselves and their YAML. Doc 12 uses the walk below to explain what a rolling update does at each step ([doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)), and doc 18 uses it as a map for finding where a failure happened ([doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs)).

**Common questions about this part, and where each one is answered:**

- What is the control plane, and what is a node? Which parts live where? → [section 4](#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)
- What does the API server do, and why does nothing talk to etcd except it? → [section 4](#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)
- What does the scheduler decide, and with what information? → [section 4](#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)
- What are the controller manager and the cloud controller manager? → [section 4](#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)
- What do the kubelet, kube-proxy and the container runtime do on a node, and where does containerd fit? → [section 4](#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster)
- What happens, step by step, between `kubectl apply` and a running Pod? → [section 5](#5-what-happens-between-kubectl-apply-and-a-running-pod)
- What does `kubectl` really send over the network? → [section 5](#5-what-happens-between-kubectl-apply-and-a-running-pod)
- Which step failed when a Pod is Pending, or ImagePullBackOff, or stuck in ContainerCreating? → [section 5](#5-what-happens-between-kubectl-apply-and-a-running-pod)

---

## 4. The control plane and the nodes: the parts of a cluster

### Simple version

A Kubernetes **cluster** is a group of machines with two jobs split between them. The **control plane** is the brain: it holds the list of what should exist, decides where things go, and runs the loops that keep reality matching the list. The **nodes** (also called worker nodes) are the muscle: they run your containers. Every part of the brain talks only through one front door, the **API server**; everything else is either a helper behind that door or a worker that reports to it.

### Real-life example

A hotel. The **reception desk** (API server) is the only place guests and staff leave or collect requests, and it checks passports and room rights. The **register book** (etcd) is where every booking is written down, and only reception writes in it. The **room allocator** (scheduler) looks at the book and chooses a room for each new booking. The **managers** (controller manager) walk the corridors with the book in hand: "booked three rooms for this group, only two are ready, prepare another". On each floor, a **floor supervisor** (kubelet) takes instructions from reception and makes sure the rooms on that floor are really prepared.

### Real-world use case

When you use a managed service (Amazon EKS, Azure AKS, Google GKE) the provider runs the control plane for you and you pay for and manage only the worker nodes. When you use a local cluster for learning ([section 10](10%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)), one machine runs both parts. Either way the same few programs exist, and knowing which one owns which decision tells you where to look when something is wrong: a Pod that sits in `Pending` is a scheduler question, a Pod that crashes after starting is a kubelet and application question.

### Technical deep dive

![The control plane and the nodes of a cluster](../diagrams/doc10_architecture.png)

**How to read this diagram:** on the left, **you** (blue) with `kubectl`, which talks over HTTPS to the **API server** (purple, "the only door") inside the purple **control plane** box. From the API server arrows go to **etcd** (grey, "the store"), the **scheduler** (amber) and the **controller manager** (amber). The grey **cloud controller manager** next to the API server only exists in a cluster run on a cloud. On the right, two **worker nodes** (green). Each has a **kubelet** and a **kube-proxy** (amber), a container runtime, **containerd** (grey), and its Pods (blue). The two-way arrows between the control plane and each node say the kubelets both watch the API server for work and report back to it. The note at the bottom says nothing talks to etcd except the API server.

**1. The API server (`kube-apiserver`).** The one component that everything else talks to. It exposes the Kubernetes API as an ordinary **REST API over HTTPS**: objects are addressed by URL and changed with HTTP methods. For every request it does, in order, **authentication** (who are you?), **authorization** (may you do this? usually RBAC, [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)), **admission** (policies that may change or reject the object, for example a default added) and **validation** (is the object well formed?). Only then does it store the object in etcd. Controllers, the scheduler and kubelets do not poll it constantly: they open **watches**, long-lived requests that the server answers with a stream of changes, so they react at once.

**2. What `kubectl` really sends, proven with the Python client.** The official Kubernetes Python client (installed here, version 37.0.3) builds the same REST requests. The script below replaces the one function that sends the request with a function that prints it and stops, so **no server is needed and nothing leaves this machine**. It shows the HTTP method, the URL and the body for six everyday `kubectl` commands.

```
 1  # shows the http request the official python client would send to an api server, without any server.
 2  # call_api is replaced by a function that prints the request and stops, so nothing leaves this machine.
 3  import json
 4  from kubernetes import client
 5
 6  class Captured(Exception):
 7      pass
 8
 9  def fake_call_api(self, method, url, header_params=None, body=None, post_params=None, _request_timeout=None):
10      print(f"  {method} {url}")
11      if body is not None:
12          print("  body:", json.dumps(body)[:200] + ("..." if len(json.dumps(body)) > 200 else ""))
13      raise Captured
14
15  client.ApiClient.call_api = fake_call_api
16  api = client.ApiClient(client.Configuration(host="https://example-api-server:6443"))
17  core, apps = client.CoreV1Api(api), client.AppsV1Api(api)
18
19  def attempt(title, fn):
20      print(title)
21      try:
22          fn()
23      except Captured:
24          pass
25      print()
26
27  dep = client.V1Deployment(
28      api_version="apps/v1", kind="Deployment",
29      metadata=client.V1ObjectMeta(name="accounts-api"),
30      spec=client.V1DeploymentSpec(
31          replicas=2,
32          selector=client.V1LabelSelector(match_labels={"app.kubernetes.io/name": "accounts-api"}),
33          template=client.V1PodTemplateSpec(
34              metadata=client.V1ObjectMeta(labels={"app.kubernetes.io/name": "accounts-api"}),
35              spec=client.V1PodSpec(containers=[client.V1Container(name="accounts-api", image="accounts-api:1.0")]),
36          ),
37      ),
38  )
39  attempt("kubectl apply of a Deployment (create) is a POST to the collection:",
40          lambda: apps.create_namespaced_deployment("accounts-dev", dep))
41  attempt("kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api is a GET with a query string:",
42          lambda: core.list_namespaced_pod("accounts-dev", label_selector="app.kubernetes.io/name=accounts-api"))
43  attempt("kubectl get pod accounts-api-pod -n accounts-dev is a GET of one named object:",
44          lambda: core.read_namespaced_pod("accounts-api-pod", "accounts-dev"))
45  attempt("kubectl delete pod accounts-api-pod -n accounts-dev is a DELETE:",
46          lambda: core.delete_namespaced_pod("accounts-api-pod", "accounts-dev"))
47  attempt("kubectl get nodes (nodes are not in a namespace):",
48          lambda: core.list_node())
49  attempt("kubectl scale deployment accounts-api --replicas=5 patches the scale subresource (json patch):",
50          lambda: apps.patch_namespaced_deployment_scale("accounts-api", "accounts-dev", [{"op": "replace", "path": "/spec/replicas", "value": 5}]))
```

**What each part does:**

- Lines 3 and 4: the standard library `json` and the client's `client` module.
- Lines 6 to 13: `fake_call_api` is the replacement. It prints the method and URL (line 10), and the start of the body if there is one (lines 11 and 12), then raises an exception so that nothing is sent.
- Line 15: this swaps the client's real `call_api` for the printing one.
- Lines 16 and 17: an API client pointed at a made-up address, and the two groups of API calls it will use (`core` for Pods and nodes, `apps` for Deployments).
- Lines 27 to 38: a Deployment object built from the client's own classes (`V1Deployment` and its parts).
- Lines 39 to 50: six calls, each wrapped in `attempt`, which prints the equivalent `kubectl` command first.

```
kubectl apply of a Deployment (create) is a POST to the collection:
  POST https://example-api-server:6443/apis/apps/v1/namespaces/accounts-dev/deployments
  body: {"apiVersion": "apps/v1", "kind": "Deployment", "metadata": {"name": "accounts-api"}, "spec": {"replicas": 2, "selector": {"matchLabels": {"app.kubernetes.io/name": "accounts-api"}}, "template": {"met...

kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api is a GET with a query string:
  GET https://example-api-server:6443/api/v1/namespaces/accounts-dev/pods?labelSelector=app.kubernetes.io/name%3Daccounts-api

kubectl get pod accounts-api-pod -n accounts-dev is a GET of one named object:
  GET https://example-api-server:6443/api/v1/namespaces/accounts-dev/pods/accounts-api-pod

kubectl delete pod accounts-api-pod -n accounts-dev is a DELETE:
  DELETE https://example-api-server:6443/api/v1/namespaces/accounts-dev/pods/accounts-api-pod

kubectl get nodes (nodes are not in a namespace):
  GET https://example-api-server:6443/api/v1/nodes

kubectl scale deployment accounts-api --replicas=5 patches the scale subresource (json patch):
  PATCH https://example-api-server:6443/apis/apps/v1/namespaces/accounts-dev/deployments/accounts-api/scale
  body: [{"op": "replace", "path": "/spec/replicas", "value": 5}]
```

**How to read this output:**

- **`POST https://example-api-server:6443/apis/apps/v1/namespaces/accounts-dev/deployments`** is what creating a Deployment is: a POST to the **collection** of Deployments in one namespace. Reading the URL left to right: `/apis/apps/v1` is the **API group and version** (a Deployment is in group `apps`, version `v1`, which is the `apiVersion: apps/v1` of the YAML), `namespaces/accounts-dev` is the namespace ([section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)), and `deployments` is the resource. The body is the object as JSON.
- **`GET .../api/v1/namespaces/accounts-dev/pods?labelSelector=app.kubernetes.io/name%3Daccounts-api`**: listing Pods with `-l` is a GET with a `labelSelector` in the query string (`%3D` is an `=`). The **core** group has no name, so its URL starts `/api/v1` instead of `/apis/GROUP/VERSION`. Label selectors are explained in [section 7](10%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations).
- **`GET .../pods/accounts-api-pod`** and **`DELETE`** on the same URL: reading and deleting one named object. The URL of an object is the URL of its collection plus its name.
- **`GET .../api/v1/nodes`**: nodes have no `namespaces/...` part because they are **cluster-wide** objects, not namespaced ones.
- **`PATCH .../deployments/accounts-api/scale`** with a body that is a list of one operation (`replace /spec/replicas 5`): scaling is a patch of a **subresource** called `scale`. The body style (a JSON Patch) is what the Python client chose for this call.

So a `kubectl` command is nothing magic: it reads a file, picks a URL and a method, and sends JSON over HTTPS to the address in the kubeconfig ([section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)). The proof that the model objects match the real API is in [section 6](10%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status) and [section 9](10%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation).

**3. etcd.** A distributed key-value database that is the **single source of truth**: every object of the cluster, its `spec` and its `status`, is a record in it. It stores a few megabytes of small records, not your data. It is distributed (usually three or five copies) and uses a consensus protocol (Raft) so that a majority must agree on every write, which is why a cluster is built with an odd number of members. Only the API server reads and writes it. Consequence: **if etcd is lost and there is no backup, the cluster forgets everything it was told** (the containers keep running for a while, but nobody knows what they are for). Backups of etcd are the control-plane's most important backup; a managed service does this for you. This is stated from the Kubernetes documentation and was not run here.

**4. The scheduler (`kube-scheduler`).** Watches for Pods whose `spec.nodeName` is empty (they have been created but not placed) and chooses a node for each, in two stages: **filtering** (which nodes can run this Pod at all? enough free CPU and memory by the Pod's *requests*, matching node selectors, no blocking taints) and **scoring** (of the nodes that fit, which is best? for example the least loaded, or one that spreads copies apart). It then writes the chosen node name into the Pod. It does **not** start anything. What "requests" are and how the scheduler adds them up is the subject of [doc 12](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled); a Pod that fits nowhere stays `Pending` ([doc 18](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)).

**5. The controller manager (`kube-controller-manager`) and the cloud controller manager.** One program that runs many controllers, each the loop of [section 3](10%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop): the Deployment controller, the ReplicaSet controller, the Node controller (notices that a node stopped reporting), the Job controller, the EndpointSlice controller (keeps the list of Pod addresses behind a Service, [doc 14](14%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)) and more. The **cloud controller manager** holds the loops that need a cloud provider's API: creating a cloud load balancer for a Service of type `LoadBalancer`, noticing that a virtual machine was deleted. A cluster on your laptop has none.

**6. On every node: kubelet, kube-proxy, container runtime.**

- The **kubelet** is the agent of the node. It watches the API server for Pods assigned to its node, tells the container runtime to start their containers, runs the **probes** that decide whether a container is alive and ready ([doc 12](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)), restarts failed containers according to the Pod's `restartPolicy`, and reports status back to the API server. It is the one component that is not a container itself: it runs as a service on the machine.
- **kube-proxy** programs the node's network rules so that the virtual address of a **Service** reaches one of the Pods behind it ([doc 14](14%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)).
- The **container runtime** pulls images and runs containers. The kubelet speaks to it through a standard interface called the **CRI** (Container Runtime Interface). The common runtimes are **containerd** and CRI-O. This is the same containerd that already sits underneath Docker ([doc 01 section 5](01%20docker%20fundamentals_2.md#5-the-parts-the-docker-command-the-daemon-containerd-and-runc)): Docker Engine is a friendly front end for a containerd that a Kubernetes node can use directly. Kubernetes stopped calling Docker Engine itself in version 1.24 (the piece that did it, "dockershim", was removed), but images built with `docker build` run unchanged, because they follow the same image standard.

**7. Add-ons that are not part of the core but are always there.** A cluster-internal **DNS** server (CoreDNS) gives Services their names ([doc 14](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)), and a **network plugin** (CNI) gives each Pod its IP address and lets Pods on different nodes talk. In a local cluster they are installed for you.

**8. The summary table.**

| component | runs on | talks to | does | if it stops |
|---|---|---|---|---|
| API server | control plane | etcd, everyone | the only door; auth, validation, storage | no changes and no `kubectl`; running Pods keep running |
| etcd | control plane | API server only | stores all objects | the cluster loses its memory; restore from backup |
| scheduler | control plane | API server | chooses a node for each new Pod | new Pods stay `Pending` |
| controller manager | control plane | API server | runs the loops (Deployment, ReplicaSet, Node ...) | nothing repairs itself or scales |
| cloud controller manager | control plane (cloud only) | API server, cloud API | load balancers, node lifecycle | cloud features stop working |
| kubelet | every node | API server, runtime | starts containers, probes, reports | that node's Pods are unmanaged and it turns `NotReady` |
| kube-proxy | every node | API server | Service network rules | Services stop working on that node |
| container runtime | every node | kubelet | pulls images, runs containers | no containers can start there |

The last column is from the Kubernetes design as documented; none of it was run here.

### Connecting back

The simple version said the brain and the muscle talk only through one door. The diagram shows exactly that, the captured requests show the door being used the same way by every command (a method, a URL, a JSON body), and the table says what each part does and what stops when it stops. The hotel maps one to one: reception is the API server, the register book is etcd, the allocator is the scheduler, the managers are the controller manager, and the floor supervisor is the kubelet.

---

## 5. What happens between kubectl apply and a running Pod

### Simple version

When you run `kubectl apply -f deployment.yaml`, nothing starts at that moment. `kubectl` only **hands the paper to the front door**. After that, one small program after another notices the new paper and does its own part: one turns the Deployment into a ReplicaSet, one turns that into Pods, one chooses machines for the Pods, and finally the program on each chosen machine starts the containers. None of them calls the next one; each just keeps looking at the shared book.

### Real-life example

A town office with a shared notice board. You pin a request to the board at the front desk. The permit clerk sees it and pins a work order next to it. The planning clerk sees the work order and pins a list of jobs. The dispatcher sees the unassigned jobs and writes a crew name on each. Each crew sees its own jobs and does them, then writes "done" on the board. Nobody phoned anybody, and if the planning clerk is out for lunch the notice simply waits.

### Real-world use case

This is the mental map used for almost every Kubernetes problem. A Pod that never gets a node: the dispatcher step. A Pod stuck on "ContainerCreating" or "ImagePullBackOff": the crew on the machine (kubelet and runtime). A Deployment that exists with no Pods: the planning step. Doc 18 turns this into a checklist ([events, then describe, then logs](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs)); here the steps themselves are explained.

### Technical deep dive

![From kubectl apply to a running Pod, in nine steps](../diagrams/doc10_apply_flow.png)

**How to read this diagram:** nine boxes read left to right, then continue on the next row. Row 1 (blue, purple, grey): **kubectl** sends the request, the **API server** checks it, **etcd** stores it. Row 2 (amber): the **Deployment controller** creates a ReplicaSet, the **ReplicaSet controller** creates Pod objects, the **scheduler** writes a node name into each Pod. Row 3 (green): the **kubelet** on that node sees its Pod and tells the runtime, **containerd** pulls the image and starts the container, the kubelet reports the status back. The elbow arrows join the rows. The footer repeats the rule: these programs never call each other; each watches the API server and writes its own part back.

**1. The nine steps as a simulation (TEACHING SIMULATION).** The file below models the walk with a dictionary standing for etcd and a function `api_write` as the only way to store anything, so the "never call each other" rule is built in. The three nodes have made-up free CPU amounts.

```
 1  # TEACHING SIMULATION of the path from "kubectl apply" to running Pods. not a cluster, not kubernetes output.
 2  # it keeps the one rule that matters: components never talk to each other, they only read and write the api server (the store).
 3  store = {"deployments": {}, "replicasets": {}, "pods": {}}   # stands for etcd, reached only through api_write
 4  nodes = {"node-a": {"cpu_free_m": 1500}, "node-b": {"cpu_free_m": 400}, "node-c": {"cpu_free_m": 1800}}
 5  step = 0
 6
 7  def say(who, what):
 8      global step
 9      step += 1
10      print(f"{step:2}. {who:<20} {what}")
11
12  def api_write(kind, name, obj):
13      store[kind][name] = obj          # the only way anything is stored
14
15  say("kubectl", "reads the yaml file, sends it to the api server (POST .../deployments)")
16  say("api server", "checks who you are, whether you may, and that the object is valid")
17  api_write("deployments", "accounts-api", {"replicas": 2, "image": "accounts-api:1.0", "cpu_request_m": 100})
18  say("api server", "stored the Deployment in etcd, answers 'created' (nothing runs yet)")
19
20  d = store["deployments"]["accounts-api"]
21  say("deployment ctrl", "sees a Deployment with no ReplicaSet, creates ReplicaSet accounts-api-7d9")
22  api_write("replicasets", "accounts-api-7d9", {"replicas": d["replicas"], "image": d["image"], "cpu_request_m": d["cpu_request_m"]})
23
24  rs = store["replicasets"]["accounts-api-7d9"]
25  for i in range(rs["replicas"]):
26      name = f"accounts-api-7d9-{'ab'[i]}"
27      api_write("pods", name, {"node": None, "phase": "Pending", "cpu_request_m": rs["cpu_request_m"], "image": rs["image"]})
28      say("replicaset ctrl", f"has {i} of {rs['replicas']} Pods, creates Pod {name} (node field empty)")
29
30  for name, pod in store["pods"].items():
31      if pod["node"] is None:
32          fits = {n: v for n, v in nodes.items() if v["cpu_free_m"] >= pod["cpu_request_m"]}
33          # score = free cpu, minus 400 for each Pod of the same app already on that node (a crude version of "spread them out")
34          score = {n: fits[n]["cpu_free_m"] - 400 * sum(1 for p in store["pods"].values() if p["node"] == n) for n in fits}
35          best = max(score, key=score.get)
36          say("scheduler", f"Pod {name}: fits {sorted(fits)}, scores {score}, picks {best}; writes node={best}")
37          pod["node"] = best
38          nodes[best]["cpu_free_m"] -= pod["cpu_request_m"]
39
40  for name, pod in store["pods"].items():
41      say(f"kubelet on {pod['node']}", f"sees Pod {name} assigned to it, asks the runtime to pull {pod['image']} and start it")
42      pod["phase"] = "Running"
43      say(f"kubelet on {pod['node']}", f"reports status of {name}: phase {pod['phase']} (written back through the api server)")
44
45  print()
46  print("final state in the store:")
47  for name, pod in store["pods"].items():
48      print(f"  pod {name:20} node={pod['node']}  phase={pod['phase']}")
49  print("free cpu (millicores) left on nodes:", {n: v["cpu_free_m"] for n, v in nodes.items()})
```

**What each part does:**

- Lines 3 and 4: the store (three kinds of object) and three nodes with their free CPU in millicores (1000 millicores is one CPU; the unit is explained in [doc 12](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)).
- Lines 7 to 10: `say` prints one numbered line per step.
- Lines 12 and 13: `api_write` is the only way to store an object; every component below uses it.
- Lines 15 to 18: steps 1 to 3, the request, the check, the storing of the Deployment.
- Lines 20 to 22: the Deployment controller reads the Deployment and writes a ReplicaSet.
- Lines 24 to 28: the ReplicaSet controller writes two Pod objects with `node: None`.
- Lines 30 to 38: the scheduler filters (nodes with enough free CPU for the Pod's request, line 32), scores (line 34, a crude "least loaded, but spread the copies") and writes the chosen node into each Pod.
- Lines 40 to 43: the kubelet of the chosen node sees its Pod, starts it, and writes the status back.

```
 1. kubectl              reads the yaml file, sends it to the api server (POST .../deployments)
 2. api server           checks who you are, whether you may, and that the object is valid
 3. api server           stored the Deployment in etcd, answers 'created' (nothing runs yet)
 4. deployment ctrl      sees a Deployment with no ReplicaSet, creates ReplicaSet accounts-api-7d9
 5. replicaset ctrl      has 0 of 2 Pods, creates Pod accounts-api-7d9-a (node field empty)
 6. replicaset ctrl      has 1 of 2 Pods, creates Pod accounts-api-7d9-b (node field empty)
 7. scheduler            Pod accounts-api-7d9-a: fits ['node-a', 'node-b', 'node-c'], scores {'node-a': 1500, 'node-b': 400, 'node-c': 1800}, picks node-c; writes node=node-c
 8. scheduler            Pod accounts-api-7d9-b: fits ['node-a', 'node-b', 'node-c'], scores {'node-a': 1500, 'node-b': 400, 'node-c': 1300}, picks node-a; writes node=node-a
 9. kubelet on node-c    sees Pod accounts-api-7d9-a assigned to it, asks the runtime to pull accounts-api:1.0 and start it
10. kubelet on node-c    reports status of accounts-api-7d9-a: phase Running (written back through the api server)
11. kubelet on node-a    sees Pod accounts-api-7d9-b assigned to it, asks the runtime to pull accounts-api:1.0 and start it
12. kubelet on node-a    reports status of accounts-api-7d9-b: phase Running (written back through the api server)

final state in the store:
  pod accounts-api-7d9-a   node=node-c  phase=Running
  pod accounts-api-7d9-b   node=node-a  phase=Running
free cpu (millicores) left on nodes: {'node-a': 1400, 'node-b': 400, 'node-c': 1700}
```

**How to read this output** (it is a simulation, not a cluster):

- Lines 1 to 3 are the front door: the request, the check, and the Deployment stored. The simulation says "nothing runs yet" on purpose: the reply `created` means only "stored".
- Lines 4 to 6: the Deployment controller makes the ReplicaSet, the ReplicaSet controller makes two Pods. Both Pods are created with an **empty node field**: until the scheduler acts, they are `Pending`.
- Lines 7 and 8: the scheduler places the first Pod on `node-c` (the most free CPU, 1800 against 1500 and 400), then the second on `node-a`. For the second one the score of `node-c` dropped from 1800 to 1300 because the first Pod is already there, so `node-a` (1500) wins. That is the idea of spreading copies over nodes; the real scheduler has many more rules.
- Lines 9 to 12: each chosen node's kubelet "sees" its Pod, starts it and reports `Running`.
- The final lines show the state in the store and the free CPU left on each node.

**2. What a real cluster prints for the last steps: a documentation sample.** On a real cluster `kubectl describe pod` shows the events that steps 6 to 9 produce. The sample below is copied in spirit from the Kubernetes documentation (the page about liveness probes); it was **not run here**. Only the first five lines of its table are shown.

```
sample from the Kubernetes documentation (task "Configure Liveness, Readiness and Startup Probes"), not run here
$ kubectl describe pod liveness-exec        (only the first five lines of the Events table)
Events:
  Type    Reason     Age   From               Message
  ----    ------     ----  ----               -------
  Normal  Scheduled  57s   default-scheduler  Successfully assigned default/liveness-exec to node01
  Normal  Pulling    55s   kubelet, node01    Pulling image "registry.k8s.io/busybox:1.27.2"
  Normal  Pulled     53s   kubelet, node01    Successfully pulled image "registry.k8s.io/busybox:1.27.2"
  Normal  Created    53s   kubelet, node01    Created container liveness
  Normal  Started    53s   kubelet, node01    Started container liveness
```

**How to read this output:** the column **From** names the component that wrote each event, which is the whole walk in five lines. `Scheduled` comes from `default-scheduler` (step 6): "Successfully assigned default/liveness-exec to node01" is the scheduler writing the node name. `Pulling` and `Pulled` come from the `kubelet, node01` (step 8, the runtime fetching the image: the 2 seconds between them were the download). `Created` and `Started` are the kubelet starting the container. The `Age` column counts back from now: `57s` ago the Pod was placed, and `53s` ago it started. In `default/liveness-exec`, `default` is the namespace ([section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)).

**3. The steps in detail, and where each can fail.**

| step | who | what happens | a failure here shows as | where it is explained |
|---|---|---|---|---|
| 1 | `kubectl` | reads the YAML and the kubeconfig, sends the request | `error: unable to recognize`, "connection refused", YAML syntax error | [section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file) |
| 2 | API server | authenticates, authorizes, validates | `Forbidden` (no right), `error validating ... unknown field` | [section 9](10%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation), [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) |
| 3 | etcd | the object is stored; the reply is `created` | rare; the API server answers an error | |
| 4 | Deployment controller | makes a ReplicaSet | the Deployment exists but `kubectl get rs` is empty | [doc 12](12%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) |
| 5 | ReplicaSet controller | makes the Pod objects | the ReplicaSet exists but has fewer Pods than wanted (quota, or a bad template) | [doc 12](12%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive) |
| 6 | scheduler | chooses a node | `Pending` with an event `FailedScheduling` (no node has room, or a storage claim is missing) | [doc 18](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) |
| 7 | kubelet | sees the Pod, prepares volumes and network, asks the runtime | `ContainerCreating` for long (a volume or Secret is missing) | [doc 18](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs) |
| 8 | container runtime | pulls the image, starts the container | `ErrImagePull`, then `ImagePullBackOff` (wrong name, private registry); `CrashLoopBackOff` (the program exits) | [doc 18](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff), [doc 18](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff) |
| 9 | kubelet | probes; reports `Running`, then `Ready` | `Running` but `0/1` ready (readiness probe failing) | [doc 12](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), [doc 18](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe) |

**4. Two details that explain many surprises.**

- **`created` does not mean running.** The answer of step 3 only says the object is stored. Everything after it is asynchronous. That is why commands such as `kubectl rollout status` ([doc 12](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) exist: they wait and watch until the result is true.
- **Every step is a separate, restartable loop.** If the controller manager restarts between step 4 and step 5, no work is lost: on its next look it sees "ReplicaSet with too few Pods" and continues. This is the level-triggered property of [section 3](10%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop) again, and it is why a cluster can recover from the failure of almost any single component.

**5. What changes when the file is applied a second time.** The first `apply` creates objects. A second `apply` of a changed file sends the changed object; the API server stores the new `spec`; the Deployment controller sees that its Pod template no longer matches its ReplicaSet and starts a **rolling update** (doc 12). Applying an unchanged file changes nothing at all, because the desired state is already what is stored. `kubectl` remembers what it applied last time in an annotation on the object (`kubectl.kubernetes.io/last-applied-configuration`) so that it can work out what to remove; newer versions can also do the merge on the server (server-side apply). Annotations are explained in [section 7](10%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations).

### Connecting back

The simple version said `kubectl` only hands the paper to the front door and each program then does its own part. The simulation shows it as nine numbered lines in which only `api_write` ever stores anything, the sample events show the same walk in a real cluster's own words (who wrote each event), and the table says which status you will see when a given step fails. The town office is the same story: the notice board is etcd behind the API server, and a crew writing "done" is the kubelet reporting status.
