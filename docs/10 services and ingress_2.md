# 10 — Services, DNS, Ingress and network policy, part 2 of 4: endpoints, kube-proxy and cluster DNS

Part 1 ([part 1](10%20services%20and%20ingress_1.md)) showed why a Pod address cannot be used and what a Service is. This part opens the box: **how a Service knows which Pods are behind it** ([section 4](#4-how-a-service-finds-its-pods-selectors-and-endpoints)), **what turns the Service's virtual address into a real Pod address** ([section 5](#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)), and **how a program finds the Service by name** ([section 6](#6-cluster-dns-servicenamespacesvcclusterlocal)). Nothing here needed a cluster to be explained, but nothing here ran on one either: the matching and name rules are small Python programs that apply the documented rules (each labelled as a teaching simulation), the Docker runs show the same ideas in a real engine, and the `kubectl` outputs are labelled samples with their source.

**Common questions about this part, and where each one is answered:**

- How does a Service decide which Pods to send traffic to? → [section 4](#4-how-a-service-finds-its-pods-selectors-and-endpoints)
- What are Endpoints and EndpointSlices, and what does `<none>` in the endpoints column mean? → [section 4](#4-how-a-service-finds-its-pods-selectors-and-endpoints)
- Why does a Pod that fails its readiness probe stop getting traffic without being restarted? → [section 4](#4-how-a-service-finds-its-pods-selectors-and-endpoints)
- What does kube-proxy do, and is the Service address a real address on a real machine? → [section 5](#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)
- How is iptables mode different from IPVS mode, and does a Service spread requests or connections? → [section 5](#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)
- What is the full DNS name of a Service, and why does the short name work from the same namespace but not from another? → [section 6](#6-cluster-dns-servicenamespacesvcclusterlocal)
- What is `ndots:5` and why can an outside name take several lookups? → [section 6](#6-cluster-dns-servicenamespacesvcclusterlocal)
- What does a headless Service return, and what are Pod DNS names for? → [section 6](#6-cluster-dns-servicenamespacesvcclusterlocal)

---

## 4. How a Service finds its Pods: selectors and endpoints

### Simple version

A Service holds a **label selector**, not a list of Pods. A control-plane component watches the Pods, picks the ones whose labels match the selector **and** that report themselves **ready**, and writes their addresses into a list. That list is stored in objects called **EndpointSlices** (the older single-object form is called Endpoints). Traffic only goes to the addresses on that list. A Pod that stops being ready leaves the list at once, but keeps running; when it is ready again it comes back. A Service whose list is empty accepts connections but has nobody to send them to.

### Real-life example

A nightclub door with a guest list. The list is written from two rules: "must be wearing the club's wristband" (the label match) and "must be inside and awake" (ready). Someone who loses the wristband, or falls asleep, is crossed off the list for tonight, but nobody throws them out of the building. If nobody has a wristband, the door is open and the room is empty.

### Real-world use case

A rolling update ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) starts a new Pod. Until its readiness probe passes ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)), the Pod is not on the list, so the Service does not send it a single request while it is still loading. The same mechanism protects a Pod in trouble: if the Accounts API loses its database connection and its readiness probe fails, it leaves the list and stops getting requests, and the other Pods carry the load. The most common mistake of beginners is the other end: a Service whose selector does not match the Pod labels, which has **no endpoints**, so every call to it fails; [doc 12 section 10](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label) reproduces and fixes it.

### Technical deep dive — shown with a teaching simulation, and a documentation sample

![Selector, labels and endpoints](../diagrams/doc10_selector_endpoints.png)

**How to read this diagram:** on the left, the Service (purple) with its selector, `app.kubernetes.io/name: accounts-api`. In the middle, four Pods. The first three carry that label, so the arrows from the Service are purple ("label matches"); the fourth, the database Pod `accounts-db-0`, has a different label value, so its arrow is grey ("does not match"). The Pods `aaa` and `bbb` are green (ready) and flow into the **EndpointSlice** on the right, which holds exactly their two addresses. The Pod `ccc` matches but is amber (not ready), so it is "not listed". At the bottom right, **kube-proxy rules** ([section 5](#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)) use that list: new connections go to the two ready addresses. The note says what a failing probe does: the address leaves the list, the Pod keeps running.

**1. The rules of matching.** A Service selector is a map of label pairs, and a Pod matches if it has **every** pair (extra labels do not matter). The selector is only evaluated inside the Service's own namespace ([doc 08 section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations): labels and selectors are the glue of the whole system). Other objects (Deployments, network policies) can use the richer `matchExpressions` form with `In`, `NotIn`, `Exists` and `DoesNotExist`. Here is a small program that applies those rules, **a teaching simulation, not a cluster, not Kubernetes output**. It reads the **real** Service manifest of part 1 for the selector and uses made-up Pods:

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # the matching rules below are the documented label-selector rules; the pods are made-up dicts.
 3  import yaml, sys
 4
 5  def matches(selector, labels):
 6      # matchLabels: every key must be present with the same value
 7      for k, v in (selector.get("matchLabels") or {}).items():
 8          if labels.get(k) != v:
 9              return False
10      # matchExpressions: In, NotIn, Exists, DoesNotExist
11      for e in selector.get("matchExpressions") or []:
12          key, op, vals = e["key"], e["operator"], e.get("values", [])
13          if op == "In" and labels.get(key) not in vals: return False
14          if op == "NotIn" and key in labels and labels[key] in vals: return False
15          if op == "Exists" and key not in labels: return False
16          if op == "DoesNotExist" and key in labels: return False
17      return True
18
19  def endpoints(service, pods):
20      # a service uses a plain dict selector: all pairs must match
21      sel = {"matchLabels": service["spec"]["selector"]}
22      ready, not_ready = [], []
23      for p in pods:
24          if p["namespace"] != service["metadata"]["namespace"]:
25              continue
26          if matches(sel, p["labels"]):
27              (ready if p["ready"] else not_ready).append(p)
28      return ready, not_ready
29
30  def show(title, service, pods):
31      ready, not_ready = endpoints(service, pods)
32      print(f"--- {title}")
33      print("  endpoints (receive traffic):", [f'{p["ip"]}:{service["spec"]["ports"][0]["targetPort"]}' for p in ready] or "<none>")
34      print("  matched but not ready      :", [p["name"] for p in not_ready] or "-")
35
36  service = yaml.safe_load(open(sys.argv[1]))
37  print("service selector read from the real manifest:", service["spec"]["selector"])
38  L = "app.kubernetes.io/name"
39  pods = [
40      {"name": "accounts-api-7d9-aaa", "namespace": "accounts-dev", "ip": "10.244.1.11", "ready": True,  "labels": {L: "accounts-api", "pod-template-hash": "7d9"}},
41      {"name": "accounts-api-7d9-bbb", "namespace": "accounts-dev", "ip": "10.244.2.7",  "ready": True,  "labels": {L: "accounts-api", "pod-template-hash": "7d9"}},
42      {"name": "accounts-api-7d9-ccc", "namespace": "accounts-dev", "ip": "10.244.1.12", "ready": False, "labels": {L: "accounts-api", "pod-template-hash": "7d9"}},
43      {"name": "accounts-db-0",        "namespace": "accounts-dev", "ip": "10.244.2.9",  "ready": True,  "labels": {L: "accounts-db"}},
44      {"name": "accounts-api-other-ns", "namespace": "accounts-prod", "ip": "10.244.1.40", "ready": True, "labels": {L: "accounts-api"}},
45  ]
46  show("1. three api pods, one not ready, a database pod, a pod in another namespace", service, pods)
47  pods[2]["ready"] = True
48  show("2. the third pod passes its readiness probe", service, pods)
49  for p in pods[:3]:
50      p["labels"] = {"app": "accounts-api"}          # the template was edited with an old label name
51  show("3. the pods carry app=accounts-api instead of the name label (a typo-style mismatch)", service, pods)
52
53  print("\n--- matchExpressions (used by Deployments, NetworkPolicies, node affinity)")
54  sel = {"matchExpressions": [{"key": "tier", "operator": "In", "values": ["web", "api"]},
55                              {"key": "debug", "operator": "DoesNotExist"}]}
56  for labels in ({"tier": "api"}, {"tier": "db"}, {"tier": "web", "debug": "true"}, {"tier": "web"}):
57      print(f"  {str(labels):38} -> {matches(sel, labels)}")
```

**What each part does:**

- Lines 5 to 17, `matches`: the two kinds of selector. Lines 7 to 9 are `matchLabels` (every key must be present with the same value). Lines 11 to 16 are `matchExpressions`: the four operators each reject a Pod in one situation.
- Lines 19 to 28, `endpoints`: line 21 turns the Service's plain selector into the `matchLabels` form; line 24 skips Pods of other namespaces; lines 26 and 27 keep a Pod only if its labels match, and sort it into "ready" (gets traffic) or "not ready" (matched but excluded).
- Lines 30 to 34, `show`: prints the list as `address:targetPort`, using `targetPort` from the Service's `ports`, because that is the address a connection is really sent to; an empty list prints `<none>`.
- Lines 36 and 37: the selector is read from the manifest file given on the command line, so the demo cannot drift from the real file.
- Lines 39 to 45: five made-up Pods: three API Pods (the third not ready), the database Pod, and an API Pod in another namespace.
- Lines 46 to 51: three situations, described in the next paragraph.
- Lines 53 to 57: the `matchExpressions` selector applied to four label sets.

```
service selector read from the real manifest: {'app.kubernetes.io/name': 'accounts-api'}
--- 1. three api pods, one not ready, a database pod, a pod in another namespace
  endpoints (receive traffic): ['10.244.1.11:8000', '10.244.2.7:8000']
  matched but not ready      : ['accounts-api-7d9-ccc']
--- 2. the third pod passes its readiness probe
  endpoints (receive traffic): ['10.244.1.11:8000', '10.244.2.7:8000', '10.244.1.12:8000']
  matched but not ready      : -
--- 3. the pods carry app=accounts-api instead of the name label (a typo-style mismatch)
  endpoints (receive traffic): <none>
  matched but not ready      : -

--- matchExpressions (used by Deployments, NetworkPolicies, node affinity)
  {'tier': 'api'}                        -> True
  {'tier': 'db'}                         -> False
  {'tier': 'web', 'debug': 'true'}       -> False
  {'tier': 'web'}                        -> True
```

**How to read this output:** the first line shows the selector read from the real file: one pair. Situation 1: the endpoints are `10.244.1.11:8000` and `10.244.2.7:8000`: the third API Pod matches but is not ready, so it is listed under "matched but not ready", and the database Pod and the Pod of the other namespace never matched. Situation 2: the third Pod passes its probe and the list grows to three. Situation 3: the three API Pods now carry the label `app: accounts-api` instead of `app.kubernetes.io/name`, as if someone had edited the Deployment's template and forgotten the Service: **the list is empty, `<none>`**, and every call to the Service would fail even though three healthy Pods are running. The last block shows the `matchExpressions` selector: `tier` must be `web` or `api`, and `debug` must not exist; only the first and last label sets pass. **What this proves and what it does not:** it shows the *rules* and their consequences; the real work is done by controllers in the control plane ([doc 08 section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop)) that you cannot see here.

**1b. A real check against the Deployment of doc 09.** The simulation above uses made-up Pods. The next script reads the **real** Deployment file of [doc 09](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) and the real doc 10 manifests, and applies the same matching rule to them. Nothing talks to a cluster; this is a real Python check of two files against each other.

```
 1  # real check: do the Service and policies of doc 10 select the Pods of doc 09's Deployment?
 2  import yaml, sys
 3  net, dep_file = sys.argv[1], sys.argv[2]
 4  dep = yaml.safe_load(open(dep_file))
 5  tmpl = dep["spec"]["template"]["metadata"]["labels"]
 6  sel = dep["spec"]["selector"]["matchLabels"]
 7  ports = {p["name"]: p["containerPort"] for p in dep["spec"]["template"]["spec"]["containers"][0]["ports"]}
 8  print("deployment", dep["metadata"]["name"], "namespace", dep["metadata"]["namespace"])
 9  print("pod template labels:", tmpl)
10  print("container ports    :", ports)
11  def matches(selector, labels):
12      return all(labels.get(k) == v for k, v in selector.items())
13  svc = yaml.safe_load(open(net + "/accounts-api-service.yaml"))
14  ok = matches(svc["spec"]["selector"], tmpl)
15  print("service accounts-api selects the pods :", ok, "| same namespace:", svc["metadata"]["namespace"] == dep["metadata"]["namespace"])
16  print("service targetPort", svc["spec"]["ports"][0]["targetPort"], "is the container port:", svc["spec"]["ports"][0]["targetPort"] in ports.values())
17  print("deployment selector matches its own pod labels:", matches(sel, tmpl))
18  for d in yaml.safe_load_all(open(net + "/networkpolicies.yaml")):
19      ps = d["spec"]["podSelector"].get("matchLabels", {})
20      print("policy %-34s selects the api pods: %s" % (d["metadata"]["name"], matches(ps, tmpl)))
21  ing = yaml.safe_load(open(net + "/accounts-api-ingress.yaml"))
22  b = ing["spec"]["rules"][0]["http"]["paths"][0]["backend"]["service"]
23  print("ingress backend: service %s port %s -> exists: %s" % (b["name"], b["port"], b["name"] == svc["metadata"]["name"] and (b["port"].get("number") == svc["spec"]["ports"][0]["port"] or b["port"].get("name") == svc["spec"]["ports"][0]["name"])))
```

**What each part does:** it loads the Deployment and takes the labels of its Pod template (the labels the Pods will carry); `matches` is the "every pair must be present" rule; the Service selector, each NetworkPolicy `podSelector` and the Ingress backend are then tested against those labels and names, and `targetPort` is compared to the container port.

```
deployment accounts-api namespace accounts-dev
pod template labels: {'app.kubernetes.io/name': 'accounts-api', 'app.kubernetes.io/part-of': 'accounts', 'app.kubernetes.io/version': '1.0'}
container ports    : {'http': 8000}
service accounts-api selects the pods : True | same namespace: True
service targetPort 8000 is the container port: True
deployment selector matches its own pod labels: True
policy default-deny-ingress               selects the api pods: True
policy allow-ingress-controller-to-api    selects the api pods: True
policy allow-api-to-db                    selects the api pods: False
ingress backend: service accounts-api port {'name': 'http'} -> exists: True
```

**How to read this output:** the Pod template carries three labels and the container port is named `http` with number 8000. The Service `accounts-api` selects those Pods, lives in the same namespace and sends to a port the container really has. The two policies that protect the API (`default-deny-ingress` with its empty selector, and `allow-ingress-controller-to-api`) select the API Pods; `allow-api-to-db` correctly says `False` because it is written for the database Pods (label `accounts-db`), not for the API. The Ingress points at the Service `accounts-api` by the port name `http`, which exists. This proves the files agree with each other; it does not prove that a cluster accepts them (see [section 11](10%20services%20and%20ingress_4.md#11-how-the-output-in-this-doc-was-actually-captured)).

**2. Endpoints and EndpointSlices.** The list is stored in the API as an **EndpointSlice** object (the API group `discovery.k8s.io`); the older **Endpoints** object holds the same thing as one object per Service, which becomes very large for a Service with thousands of Pods, because every change rewrites and re-sends the whole object. EndpointSlices split the list into several smaller objects, so a change touches one slice. Recent Kubernetes versions mark the old Endpoints API as deprecated in favour of EndpointSlices, but `kubectl describe svc` still prints an `Endpoints:` line, as seen in part 1. Here is the sample for the slice of the tutorial Service, **sample from the Kubernetes documentation, not run here**:

```
# sample from the Kubernetes documentation, "Connecting Applications with Services", not run here
# https://kubernetes.io/docs/tutorials/services/connect-applications-service/
$ kubectl get endpointslices -l kubernetes.io/service-name=my-nginx
NAME             ADDRESSTYPE   PORTS   ENDPOINTS               AGE
my-nginx-7vzhx   IPv4          80      10.244.2.5,10.244.3.4   21s
```

**How to read this output:** the first line is the command: `-l kubernetes.io/service-name=my-nginx` is a **label selector on the slice objects themselves**: the control plane labels every slice with the name of its Service. The columns: `NAME my-nginx-7vzhx` is the slice's generated name (the Service name plus a random suffix); `ADDRESSTYPE IPv4`; `PORTS 80` is the target port of the Pods; `ENDPOINTS 10.244.2.5,10.244.3.4` is the **list of Pod addresses**, the two seen in the `describe` output of part 1. For our Service the list would be the addresses of the ready Accounts API Pods.

**3. Readiness gates traffic; liveness does not.** The two probes of [doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup) have different effects on this list. A failing **readiness** probe marks the Pod not ready and **removes its address from the slices**; the Pod keeps running and keeps being probed, and it returns to the list on the first pass. A failing **liveness** probe makes the kubelet **restart the container**, which is a different remedy. A slow-starting app that has no readiness probe is put on the list as soon as its container is running, and gets requests it cannot serve yet; that is the reason doc 09 gives the Accounts API a readiness probe on `/docs`. Also useful to know: when a Pod is being deleted, it is removed from the list, but removal and the stop signal happen at about the same time, so a few requests may still arrive while the app is shutting down; the graceful shutdown of [doc 09 section 3](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy) (finish what you have, stop accepting new work) is the cure.

**4. Three variations.**

| situation | what happens |
|---|---|
| Service without a `selector` | no slices are created automatically; you write the slices yourself, which is how a Service can point at an address outside the cluster (a database on a virtual machine) |
| headless Service (`clusterIP: None`) | the same list is used, but DNS returns the addresses directly ([section 6](#6-cluster-dns-servicenamespacesvcclusterlocal)); the documentation adds that a Pod must be ready to get a DNS record, unless the Service sets `publishNotReadyAddresses: true` |
| `sessionAffinity: ClientIP` | connections from one client address keep going to the same Pod for a while; the default, `None`, does not do that |

### Connecting back

The simple version said a Service has a selector, a controller builds the list of ready matching Pods, and an empty list means nobody to send to. The simulation shows each step with the real selector from the real file: three matching Pods, one excluded for not being ready, one for another namespace, and the empty list when the labels drifted apart. The documentation sample shows the object that holds the list, and the last two paragraphs tie it to the probes of doc 09 and to the troubleshooting of doc 12.

---

## 5. kube-proxy: how a virtual address turns into a Pod

### Simple version

The Service address (`10.96.14.20` in our examples) is **not a real address of any machine**. Nothing listens on it. On every node runs a small program, **kube-proxy**, that watches the Services and the endpoint lists and writes **rules into the node's kernel**: "a packet for the Service address, port 80, should be rewritten to go to one of these Pod addresses, port 8000". The kernel does the rewriting at full speed; kube-proxy only keeps the rules up to date. There are several ways to write those rules; the common ones are called **iptables mode** and **IPVS mode**.

### Real-life example

A switchboard operator's forwarding table. The number on the company letterhead (the Service address) rings nowhere. Whoever answers the call first looks at a table and transfers it to a real desk. When a desk is closed or opened, someone updates the table, but the letterhead number never changes.

### Real-world use case

Understanding this explains three things you will meet. (1) Why you cannot `ping` a Service address and get a useful answer: nothing owns the address, the rules apply to the connection ports that the Service defines. (2) Why a Service spreads **connections**, not requests: the choice is made when a connection starts, and a long-lived connection (a database connection, an HTTP keep-alive connection) stays on its chosen Pod. (3) Why a large cluster with thousands of Services can slow down in iptables mode, and why some use IPVS, which looks rules up in a hash table instead of walking a list.

### Technical deep dive — shown with Docker for real, and a simulation

**1. The same family of mechanism, real, in Docker.** When you publish a port with `-p`, Docker does a small version of the same thing: it writes a **DNAT** (destination address translation) rule into the kernel's `nat` table, so that a packet for one address and port is rewritten to another. Here a container is started with a published port and the kernel rule is listed. (A short wait loop that polls the port until the Python server answers is not shown, to keep the output short. The `iptables` command only **lists** the rules; it changes nothing.)

```
$ docker run -d --name d10-pub -p 127.0.0.1:21003:8000 -e WHO=pub d10-server:2
$ docker inspect -f "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" d10-pub
172.17.0.2
$ iptables -t nat -S DOCKER | grep 21003      (read-only listing of the kernel nat rules)
-A DOCKER -d 127.0.0.1/32 ! -i docker0 -p tcp -m tcp --dport 21003 -j DNAT --to-destination 172.17.0.2:8000
$ curl -s http://127.0.0.1:21003/hello
hello from pub | path=/hello | host=127.0.0.1:21003 | x-forwarded-proto=None | x-forwarded-for=None
$ docker rm -f d10-pub ; iptables -t nat -S DOCKER | grep -c 21003      (count of rules left)
0
```

**How to read this output:** the container `d10-pub` is started with `-p 127.0.0.1:21003:8000`: host port 21003 maps to the container's port 8000 ([doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does)). `docker inspect` says the container's own address is `172.17.0.2`. The `iptables -t nat -S DOCKER` line is the **kernel rule**: `-d 127.0.0.1/32 ... --dport 21003 -j DNAT --to-destination 172.17.0.2:8000` reads "a TCP packet for 127.0.0.1 port 21003 is rewritten to go to 172.17.0.2 port 8000". The `curl` to port 21003 is answered by the container, which proves the rewrite works. When the container is removed, the rule is removed (the count printed at the end is 0). **How this relates to kube-proxy:** it is the same kind of kernel rule (a NAT table rewrite), written by a different program for a different reason. Docker writes one rule per published port; kube-proxy writes rules per Service, with one **choice** per backend. The Service address in a rule is a virtual one, which no network card owns.

**2. The two common modes in outline.** (The documentation lists three modes on Linux: `iptables`, `ipvs` and `nftables`, and says `iptables` is the default in its current version, with a future change of default to `nftables` planned, so it recommends setting the mode explicitly.)

| | iptables mode | IPVS mode |
|---|---|---|
| how the rules are written | a chain of iptables rules in the `nat` table, one set per Service and one rule per endpoint | the kernel's IPVS load balancer, with a virtual server per Service and a table of real servers |
| how a backend is chosen | **random**: each rule fires with a probability, see below | a scheduling algorithm you can configure (round robin is the usual one) |
| cost as the cluster grows | the rules are walked one after another, so thousands of Services slow it down | hash-table lookups, so it scales better |
| the third option | `nftables` mode does the same job with the newer nftables kernel interface | |

**3. A simulation of the iptables way of choosing.** This is a **teaching simulation, not a cluster, not Kubernetes output**. In iptables mode the rules for one Service are a list; for three endpoints the first rule fires with probability 1/3, the second with 1/2 (of what is left), and the last always. Together that gives each a one-third share. The program computes the probabilities and then makes 30000 new connections:

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # it imitates how kube-proxy in iptables mode spreads NEW connections over endpoints:
 3  # one rule per endpoint, tried in order, rule i fires with probability 1/(n-i); the last one always fires
 4  import random
 5  random.seed(7)
 6  endpoints = ["10.244.1.11", "10.244.2.7", "10.244.1.12"]
 7  n = len(endpoints)
 8  print("probabilities written into the chain (as iptables --probability values):")
 9  for i, ep in enumerate(endpoints):
10      p = 1 / (n - i)
11      print(f"  rule {i + 1}: jump to {ep:12} with probability {p:.5f}" + ("   (no probability: last rule always matches)" if i == n - 1 else ""))
12
13  def pick():
14      for i, ep in enumerate(endpoints):
15          if random.random() < 1 / (n - i):
16              return ep
17
18  count = {ep: 0 for ep in endpoints}
19  for _ in range(30000):
20      count[pick()] += 1
21  print("\n30000 new connections:")
22  for ep, c in count.items():
23      print(f"  {ep:12} {c:6}  {c / 300:5.1f} %")
24
25  # ipvs mode keeps a kernel table and by default hands out connections round robin
26  print("\nipvs-style round robin for 7 new connections:")
27  rr = [endpoints[i % n] for i in range(7)]
28  print(" ", rr)
29  print("\nan open connection keeps its endpoint (the kernel remembers it); only NEW connections are spread.")
```

**What each part does:**

- Lines 5 and 6: three made-up Pod addresses and `n`, how many.
- Lines 7 to 10: for each rule `i` the probability is `1 / (n - i)`: 1/3, then 1/2, then 1/1. The last one prints that it needs no probability, because it is the fallthrough.
- Lines 12 to 15, `pick`: go through the rules in order and take the first one whose random draw falls under its probability.
- Lines 17 to 21: make 30000 picks and count them.
- Lines 24 to 26: the IPVS-style alternative, a plain round robin over the same three addresses.

```
probabilities written into the chain (as iptables --probability values):
  rule 1: jump to 10.244.1.11  with probability 0.33333
  rule 2: jump to 10.244.2.7   with probability 0.50000
  rule 3: jump to 10.244.1.12  with probability 1.00000   (no probability: last rule always matches)

30000 new connections:
  10.244.1.11    9991   33.3 %
  10.244.2.7     9988   33.3 %
  10.244.1.12   10021   33.4 %

ipvs-style round robin for 7 new connections:
  ['10.244.1.11', '10.244.2.7', '10.244.1.12', '10.244.1.11', '10.244.2.7', '10.244.1.12', '10.244.1.11']

an open connection keeps its endpoint (the kernel remembers it); only NEW connections are spread.
```

**How to read this output:** the three printed probabilities are `0.33333`, `0.50000` and `1.00000`. The 30000 connections end up as 9991, 9988 and 10021, which is 33.3 %, 33.3 % and 33.4 % (the seed is fixed so that the run can be repeated: different seeds give slightly different counts, always near a third each). The round-robin line shows the first seven picks cycling through the three addresses in order. The last line is a fact of the real system, not of this program: **the choice is made once, when a connection opens**. A connection that stays open stays on its Pod, which is why one very busy client can load a single Pod unevenly.

**4. What kube-proxy does not do.** It does not look at HTTP (paths, headers, cookies): that is the job of an Ingress controller ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)). It does not know whether the Pod answers correctly, only whether the Pod is on the ready list ([section 4](#4-how-a-service-finds-its-pods-selectors-and-endpoints)). And it does not enforce who may call whom; that is the CNI's job through network policies ([section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)).

### Connecting back

The simple version said the Service address is not a real address and kube-proxy writes kernel rules that rewrite it. The Docker run shows a real rewrite rule next to the container it points to and removes it again when the container goes; the simulation shows the "one rule per endpoint with a growing probability" way of turning one address into an even spread; and the last paragraph separates what kube-proxy does (connections to Pods) from what an Ingress (HTTP) and a network policy (permission) do.

---

## 6. Cluster DNS: service.namespace.svc.cluster.local

### Simple version

Every Service gets a **name in the cluster's own phone book** (the cluster DNS, run by a program called CoreDNS). The full name is `service.namespace.svc.cluster.local`, for example `accounts-api.accounts-dev.svc.cluster.local`. Inside a Pod, the DNS settings add the Pod's own namespace automatically, so from the same namespace you can just say `accounts-api`; from another namespace say `accounts-api.accounts-dev`. A normal Service name answers with the Service's virtual address; a **headless** Service answers with the addresses of the Pods themselves, and each Pod of a StatefulSet also gets its own name such as `accounts-db-0.accounts-db.accounts-dev.svc.cluster.local`.

### Real-life example

A company phone book with local extensions. Inside your office you dial the short extension (`4012`). To call another office you add its code (`london.4012`), and the full international form (`+44 20 ... 4012`) always works anywhere. The phone's settings fill in "your own office" if you dial a short number.

### Real-world use case

The Accounts API needs the database address. It does not get an IP: its settings say `postgresql+asyncpg://accounts:...@accounts-db:5432/accounts` ([doc 11 section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) and [doc 13 section 3](13%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). The name `accounts-db` works because both live in `accounts-dev`. In `accounts-prod` the same text in the same file reaches the production database, because the namespace is added from where the Pod runs. **One configuration file, two environments, no addresses.** That is the whole reason for DNS names.

### Technical deep dive — proven with Python and Docker, with documentation samples

![Cluster DNS lookup](../diagrams/doc10_dns_lookup.png)

**How to read this diagram:** at the top the name is cut into its four parts: `accounts-api` (the Service), `accounts-dev` (the namespace), `svc` (the kind of thing: a Service) and `cluster.local` (the cluster's domain), joined by dots. Below, the blue **Pod** in `accounts-dev` asks for the short name `accounts-api`. Its `/etc/resolv.conf` (listed inside the box) carries a **search list** that begins with `accounts-dev.svc.cluster.local`, so the first full name tried is `accounts-api.accounts-dev.svc.cluster.local`. That question goes to **CoreDNS** (green), which knows every Service and answers `10.96.14.20` (the green box, "answer"). A name CoreDNS does not know, such as `api.payments.example.com`, is forwarded to the upstream DNS (grey), but only after the search list has been tried. The note repeats the rule: a name with fewer than 5 dots tries the search list first, then itself.

**1. What the names look like.**

| what you look up | name | answer |
|---|---|---|
| a ClusterIP Service | `my-svc.my-namespace.svc.cluster.local` | one address: the Service's virtual IP |
| a headless Service | the same name | **several** addresses: one per ready Pod |
| one Pod of a StatefulSet behind a headless Service | `pod-0.my-svc.my-namespace.svc.cluster.local` | that Pod's address |
| an ExternalName Service | the same form as any Service | a CNAME (an alias) to the outside name |

The cluster domain, `cluster.local` here, is a setting of the cluster; the documentation uses `cluster-domain.example` as a placeholder, so a company cluster may use a different one.

**2. Building and searching names in Python.** The first half of this program is plain string work (real). The second half imitates the search-list rule of the resolver (a **teaching simulation of a resolver**; the "zone" is a made-up stand-in for CoreDNS with made-up addresses):

```
 1  # the name building is plain string work (real). the "zone" of known names is a made-up stand-in for CoreDNS.
 2  # the search-list walk copies the documented resolver rule (ndots), it is a TEACHING SIMULATION of a resolver, not a real resolver.
 3  CLUSTER = "cluster.local"
 4
 5  def service_fqdn(service, namespace):
 6      return f"{service}.{namespace}.svc.{CLUSTER}"
 7
 8  def pod_fqdn(pod, service, namespace):
 9      # only for pods behind a headless service that is the pod's governing service
10      return f"{pod}.{service}.{namespace}.svc.{CLUSTER}"
11
12  print("names built from parts:")
13  print(" ", service_fqdn("accounts-api", "accounts-dev"))
14  print(" ", service_fqdn("accounts-db", "accounts-prod"))
15  print(" ", pod_fqdn("accounts-db-0", "accounts-db", "accounts-dev"))
16
17  # what the cluster would answer (made-up addresses)
18  ZONE = {
19      service_fqdn("accounts-api", "accounts-dev"): ["10.96.14.20"],           # ClusterIP service: one virtual IP
20      service_fqdn("accounts-api", "accounts-prod"): ["10.96.77.3"],
21      service_fqdn("accounts-db", "accounts-dev"): ["10.244.2.9"],             # headless: the pod IPs
22      pod_fqdn("accounts-db-0", "accounts-db", "accounts-dev"): ["10.244.2.9"],
23      "api.payments.example.com": ["203.0.113.80"],
24  }
25
26  def resolve(name, namespace, ndots=5):
27      search = [f"{namespace}.svc.{CLUSTER}", f"svc.{CLUSTER}", CLUSTER]
28      if name.endswith("."):
29          candidates = [name.rstrip(".")]
30      elif name.count(".") >= ndots:
31          candidates = [name] + [f"{name}.{s}" for s in search]
32      else:
33          candidates = [f"{name}.{s}" for s in search] + [name]
34      print(f"\nlookup of {name!r} from a pod in namespace {namespace!r} (ndots:{ndots})")
35      for i, c in enumerate(candidates, 1):
36          ans = ZONE.get(c)
37          print(f"  try {i}: {c:60} -> {ans if ans else 'NXDOMAIN'}")
38          if ans:
39              return ans
40
41  resolve("accounts-api", "accounts-dev")
42  resolve("accounts-api.accounts-prod", "accounts-dev")
43  resolve("accounts-db-0.accounts-db", "accounts-dev")
44  resolve("api.payments.example.com", "accounts-dev")
45  resolve("accounts-api", "accounts-prod")
```

**What each part does:**

- Lines 5 to 10: `service_fqdn` and `pod_fqdn` build the two forms from their parts; line 9 notes the Pod form exists only behind a headless Service that is the Pod's governing Service.
- Lines 12 to 15: three names printed from parts.
- Lines 18 to 24: the stand-in zone: a ClusterIP Service has one virtual address (made up), the headless database Service answers with the Pod address, and one outside name has an address from the documentation range `203.0.113.x`.
- Lines 26 to 33, `resolve`: the **rule**. The search list is the Pod's namespace, then `svc`, then the cluster domain (line 27). A name ending with a dot is absolute: used as written (lines 28 and 29). A name with `ndots` (5) or more dots is tried **as written first**, then with each suffix (lines 30 and 31). Any other name tries the suffixes first, then itself (lines 32 and 33).
- Lines 34 to 39: print every candidate in order, with the answer or `NXDOMAIN` (the DNS word for "no such name"), and stop at the first answer.
- Lines 41 to 45: five lookups.

```
names built from parts:
  accounts-api.accounts-dev.svc.cluster.local
  accounts-db.accounts-prod.svc.cluster.local
  accounts-db-0.accounts-db.accounts-dev.svc.cluster.local

lookup of 'accounts-api' from a pod in namespace 'accounts-dev' (ndots:5)
  try 1: accounts-api.accounts-dev.svc.cluster.local                  -> ['10.96.14.20']

lookup of 'accounts-api.accounts-prod' from a pod in namespace 'accounts-dev' (ndots:5)
  try 1: accounts-api.accounts-prod.accounts-dev.svc.cluster.local    -> NXDOMAIN
  try 2: accounts-api.accounts-prod.svc.cluster.local                 -> ['10.96.77.3']

lookup of 'accounts-db-0.accounts-db' from a pod in namespace 'accounts-dev' (ndots:5)
  try 1: accounts-db-0.accounts-db.accounts-dev.svc.cluster.local     -> ['10.244.2.9']

lookup of 'api.payments.example.com' from a pod in namespace 'accounts-dev' (ndots:5)
  try 1: api.payments.example.com.accounts-dev.svc.cluster.local      -> NXDOMAIN
  try 2: api.payments.example.com.svc.cluster.local                   -> NXDOMAIN
  try 3: api.payments.example.com.cluster.local                       -> NXDOMAIN
  try 4: api.payments.example.com                                     -> ['203.0.113.80']

lookup of 'accounts-api' from a pod in namespace 'accounts-prod' (ndots:5)
  try 1: accounts-api.accounts-prod.svc.cluster.local                 -> ['10.96.77.3']
```

**How to read this output:** the first three lines are the names built from parts. Lookup 1, `accounts-api` from `accounts-dev`: one try, because the first candidate (`accounts-api.accounts-dev.svc.cluster.local`) is the Service and it answers. Lookup 2, `accounts-api.accounts-prod` from `accounts-dev`: it has only one dot, so the search list is used: try 1 adds the own namespace and gets `NXDOMAIN` (there is no such name), try 2 adds `svc.cluster.local` and finds the **other namespace's** Service, `10.96.77.3`. That is how a short cross-namespace call works. Lookup 3, `accounts-db-0.accounts-db`, finds the Pod by its StatefulSet name. Lookup 4, the outside name `api.payments.example.com`, has 3 dots (fewer than 5), so it goes through **three failed tries** with the cluster suffixes before the plain name works: four questions for one answer. Lookup 5 shows the same short name `accounts-api` from `accounts-prod` answering with a different address, the production Service: **the same text, a different environment**.

**3. The real setting inside a Pod (documentation sample).** The Pod's resolver file is written by the kubelet. This is a **sample from the Kubernetes documentation page "DNS for Services and Pods", not run here**:

```
# sample from the Kubernetes documentation, "DNS for Services and Pods", not run here
# https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/
nameserver 10.32.0.10
search <namespace>.svc.cluster.local svc.cluster.local cluster.local
options ndots:5
```

**How to read this output:** `nameserver 10.32.0.10` is the address of the cluster DNS **Service** (a virtual address like any other; in the documentation's other tutorial the Service is called `kube-dns` and has address `10.0.0.10`: the numbers differ between clusters). `search <namespace>.svc.cluster.local svc.cluster.local cluster.local` is the search list used in the Python program (the placeholder `<namespace>` becomes the Pod's own namespace). `options ndots:5` is the dot threshold of line 30 of the program. The default `dnsPolicy`, `ClusterFirst`, means: a name that does not match the cluster domain is forwarded to the upstream resolver that the node uses. The name `kube-dns` for the Service survives from an older DNS implementation; the program behind it today is CoreDNS. The documentation shows it like this, **sample from the Kubernetes tutorial "Connecting Applications with Services", not run here**:

```
# sample from the Kubernetes documentation, "Connecting Applications with Services", not run here
# https://kubernetes.io/docs/tutorials/services/connect-applications-service/
$ kubectl get services kube-dns --namespace=kube-system
NAME       TYPE        CLUSTER-IP   EXTERNAL-IP   PORT(S)         AGE
kube-dns   ClusterIP   10.0.0.10    <none>        53/UDP,53/TCP   8m
```

**How to read this output:** `kube-dns` is a ClusterIP Service in the namespace `kube-system`, with `PORT(S) 53/UDP,53/TCP`: port 53 is DNS, over both UDP (the normal case) and TCP (for big answers). So even DNS is "a Service in front of Pods"; the CoreDNS Pods are behind it.

**4. The cost of `ndots:5`.** Lookup 4 above is the price: any name with fewer than 5 dots (most outside names: `api.stripe.com` has two) first tries the cluster suffixes. The usual remedies are to write outside names with a **trailing dot** (`api.payments.example.com.` is absolute and tried once, line 28 of the program), or to lower `ndots` for a Pod with `dnsConfig`. They are an optimisation; the default works.

**5. The Docker version, real.** Docker's own DNS ([doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)) works only on a **user-defined network**, where the container's resolver points to the engine's built-in server `127.0.0.11`. Two runs of `cat /etc/resolv.conf` show the difference, on the default bridge network and on a user-defined one:

```
$ docker run --rm --network d10-net pybase:2 cat /etc/resolv.conf
# Generated by Docker Engine.
# This file can be edited; Docker Engine will not make further changes once it
# has been modified.

nameserver 127.0.0.11
options timeout:2 attempts:3 ndots:0

# Based on host file: '/etc/resolv.conf' (internal resolver)
# ExtServers: [host(203.0.113.53) host(10.255.255.53)]
# Overrides: []
# Option ndots from: internal

$ docker run --rm pybase:2 cat /etc/resolv.conf     (default bridge network, for comparison)
# Generated by Docker Engine.
# This file can be edited; Docker Engine will not make further changes once it
# has been modified.

nameserver 203.0.113.53
nameserver 10.255.255.53
options timeout:2 attempts:3

# Based on host file: '/etc/resolv.conf' (legacy)
# Overrides: []
```

**How to read this output:** first run (network `d10-net`, user-defined): `nameserver 127.0.0.11` is Docker's embedded DNS, which answers names of containers and aliases ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) used it) and forwards others to the host's servers (the `ExtServers` comment lists them, made-up documentation addresses on this machine); `options ... ndots:0` means **no search list is applied**: Docker looks the name up as it is. Second run (default bridge): the host's servers are copied in, and there is **no name lookup between containers** at all. Compared with the sample above, the Kubernetes setup differs in two ways: its DNS server is a **Service address** (not a loopback address inside each container), and it carries a **search list with `ndots:5`** so short names expand to the namespace.

**6. Headless Services and StatefulSet Pod names (documentation sample).** A headless Service returns the Pod addresses, and a Pod with `hostname` and `subdomain` set to the Service's name gets a name of its own. A StatefulSet sets those two fields for you ([doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)). This is the example that the documentation gives, **sample from the Kubernetes page "DNS for Services and Pods", not run here**:

```
# sample from the Kubernetes documentation, "DNS for Services and Pods", not run here (the YAML is what that page shows)
# https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/
apiVersion: v1
kind: Service
metadata:
  name: busybox-subdomain
spec:
  selector:
    name: busybox
  clusterIP: None
  ports:
  - name: foo
    port: 1234
---
apiVersion: v1
kind: Pod
metadata:
  name: busybox1
  labels:
    name: busybox
spec:
  hostname: busybox-1
  subdomain: busybox-subdomain
  containers:
  - image: busybox:1.28
    command:
      - sleep
      - "3600"
    name: busybox
```

**How to read this YAML:** the Service `busybox-subdomain` has `clusterIP: None` (headless) and selects Pods labelled `name: busybox`. The Pod `busybox1` has the label, `hostname: busybox-1` and `subdomain: busybox-subdomain` (the Service's name). The documentation says that with this pairing the DNS server returns a record for `busybox-1.busybox-subdomain.<namespace>.svc.cluster.local`. Our database uses the StatefulSet form of the same idea: `accounts-db-0.accounts-db.accounts-dev.svc.cluster.local`, shown in the Python output above.

### Connecting back

The simple version said a Service has a full name, short names work through a search list, and a headless Service returns the Pods directly. The Python program builds the names from their parts and walks the search list for five lookups, including the cross-namespace call and the four-question outside name; the sample shows the `resolv.conf` that causes it; the Docker run shows the same service-discovery idea in the container world and where it differs; and the headless sample shows where the StatefulSet Pod names of doc 11 come from.
