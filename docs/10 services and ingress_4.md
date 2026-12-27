# 10 — Services, DNS, Ingress and network policy, part 4 of 4: network policies, how it was captured, and the questions

Parts 1 to 3 ([part 1](10%20services%20and%20ingress_1.md), [part 2](10%20services%20and%20ingress_2.md), [part 3](10%20services%20and%20ingress_3.md)) made the Accounts API reachable: a Service in front of the Pods, a DNS name for the Service, an Ingress as the front door. By default, though, **every Pod in a cluster can talk to every other Pod**, including the database, and a Pod in the staging namespace can talk to one in production. This part adds the last piece, the **network policy** ([section 9](#9-network-policies-which-pods-may-talk-to-which)), then lists exactly what was run, what was a sample and what was not ([section 11](#11-how-the-output-in-this-doc-was-actually-captured)), and ends with the interview questions and the practice questions ([section 12](#12-interview-questions-and-practice-questions)).

**Common questions about this part, and where each one is answered:**

- By default, can any Pod talk to any other Pod? → [section 9](#9-network-policies-which-pods-may-talk-to-which)
- What does a NetworkPolicy do, and what does "default deny" mean? → [section 9](#9-network-policies-which-pods-may-talk-to-which)
- What decides whether a policy is actually enforced? → [section 9](#9-network-policies-which-pods-may-talk-to-which)
- What is the difference between a `podSelector` and a `namespaceSelector` in a `from` rule, and what is the trap with putting them in one element or two? → [section 9](#9-network-policies-which-pods-may-talk-to-which)
- Which parts of this doc ran for real, and which are samples or simulations? → [section 11](#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions, and where are the eight practice questions? → [section 12](#12-interview-questions-and-practice-questions)
- Where is every helper file of this doc shown in full, line by line? → [section 10](#10-every-helper-file-of-this-doc-in-full)

---

## 9. Network policies: which Pods may talk to which

### Simple version

Out of the box, a Kubernetes cluster is like a building where **every door is unlocked**: any Pod can open a connection to any other Pod. A **NetworkPolicy** is a lock-and-key rule for a group of Pods. It says **which Pods it applies to** (a label selector) and **who is allowed to connect** to them (other Pods, other namespaces, or address ranges, on named ports). As soon as one policy selects a Pod, that Pod accepts **only** what the policies allow. The usual recipe has two steps: first a policy that selects every Pod and allows nothing (**default deny**), then small policies that open exactly the paths you need. One warning: a NetworkPolicy is **only a request**. It is enforced by the network plugin (the **CNI**), and if the plugin does not support policies, the object is accepted and does nothing.

### Real-life example

An office with keycard doors. At first every door opens for everybody. The security manager locks every door (default deny) and then gives specific cards: the reception card opens the meeting rooms, the finance team card opens the finance office. A visitor who wanders to the finance office finds the door shut, even though they are inside the same building.

### Real-world use case

The Accounts API database holds money records. Nothing should be able to reach it except the Accounts API. With network policies: the database Pods accept connections on port 5432 **only from Pods labelled `app.kubernetes.io/name: accounts-api` in the same namespace**; the API Pods accept connections on port 8000 only from the ingress controller; a batch job or a compromised Pod elsewhere in the cluster cannot connect to the database at all, even if it learns its name from DNS ([section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). That is **defence in depth**: the password protects the database, and the network policy also protects the path to it.

### Technical deep dive — a real Docker equivalent, a simulation of the rules, and a documentation statement

![NetworkPolicy](../diagrams/doc10_netpol.png)

**How to read this diagram:** the dashed box is the namespace `accounts-dev`, and the red heading says the policy `default-deny-ingress` has closed every Pod in it. On the left, outside the namespace, is the **ingress controller** Pod (blue). A green arrow runs from it to `accounts-api`, labelled with the policy that allows it, `allow-ingress-controller-to-api`, on port 8000. A second green arrow runs from `accounts-api` to `accounts-db`, allowed by `allow-api-to-db` on port 5432. Below, a Pod called `toy-batch` (grey, "any other Pod") tries to reach both and gets two red **denied** arrows. At the bottom left, the amber **CNI plugin** box says who enforces all of this: without a plugin that supports policies, the rules have no effect.

**1. The three policies of the Accounts API** (`kubernetes/networking/networkpolicies.yaml`, three documents in one file separated by `---`):

```
 1  apiVersion: networking.k8s.io/v1
 2  kind: NetworkPolicy
 3  metadata:
 4    name: default-deny-ingress
 5    namespace: accounts-dev
 6  spec:
 7    podSelector: {}
 8    policyTypes:
 9      - Ingress
10  ---
11  apiVersion: networking.k8s.io/v1
12  kind: NetworkPolicy
13  metadata:
14    name: allow-ingress-controller-to-api
15    namespace: accounts-dev
16  spec:
17    podSelector:
18      matchLabels:
19        app.kubernetes.io/name: accounts-api
20    policyTypes:
21      - Ingress
22    ingress:
23      - from:
24          - namespaceSelector:
25              matchLabels:
26                kubernetes.io/metadata.name: ingress-nginx
27        ports:
28          - protocol: TCP
29            port: 8000
30  ---
31  apiVersion: networking.k8s.io/v1
32  kind: NetworkPolicy
33  metadata:
34    name: allow-api-to-db
35    namespace: accounts-dev
36  spec:
37    podSelector:
38      matchLabels:
39        app.kubernetes.io/name: accounts-db
40    policyTypes:
41      - Ingress
42    ingress:
43      - from:
44          - podSelector:
45              matchLabels:
46                app.kubernetes.io/name: accounts-api
47        ports:
48          - protocol: TCP
49            port: 5432
```

**What each line does:**

- Lines 1 to 9, `default-deny-ingress`: `podSelector: {}` (line 7) is an **empty selector, which selects every Pod in the namespace**. `policyTypes: [Ingress]` (lines 8 and 9) says the policy governs **incoming** connections. There is no `ingress:` list, so nothing is allowed. Always write `{}` explicitly: part 1 showed that a file without `podSelector` still passes the schema.
- Lines 11 to 29, `allow-ingress-controller-to-api`: it applies to the Pods labelled `app.kubernetes.io/name: accounts-api` (lines 17 to 19). Under `ingress` (line 22), `from` has one source: a `namespaceSelector` (lines 24 to 26) that matches the namespace labelled `kubernetes.io/metadata.name: ingress-nginx` (Kubernetes puts this label on every namespace automatically, so it can be used to name one). `ports` (lines 27 to 29) limits the allowed traffic to TCP 8000. As in [section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls), `ingress-nginx` is the namespace of **your** ingress controller: change it to match.
- Lines 31 to 49, `allow-api-to-db`: it applies to the database Pods (labelled `app.kubernetes.io/name: accounts-db`). The source (lines 43 to 46) is a `podSelector` for Pods labelled `accounts-api`; because there is **no `namespaceSelector` in that element**, it means Pods **in the policy's own namespace**. Port 5432 only.

**2. How policies combine.** Policies are **additive**: if several policies select a Pod, the connections allowed are the **union** of what they allow, and the order does not matter. There is no "deny" rule: denial is the absence of an allow. The documentation defines a Pod as **isolated for ingress** if some NetworkPolicy selects it and lists `Ingress` in its `policyTypes`; a Pod that no policy selects stays **non-isolated** and accepts everything. It also says that traffic to and from **the node a Pod runs on is always allowed**, which is why a probe from the kubelet ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)) keeps working under default deny.

**3. A simulation of the rules, reading the real file.** This is a **teaching simulation, not a cluster, not Kubernetes output**. It applies the rules above to five made-up Pods and the real `networkpolicies.yaml`:

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # it applies the documented NetworkPolicy rules (ingress only) to made-up pods, reading the REAL policy file.
 3  # usage: python3 netpol_eval.py networkpolicies.yaml
 4  import yaml, sys
 5
 6  def sel_match(sel, labels):
 7      return all(labels.get(k) == v for k, v in (sel or {}).get("matchLabels", {}).items())   # {} matches everything
 8
 9  NS = {  # namespaces and their labels (kubernetes adds kubernetes.io/metadata.name itself)
10      "accounts-dev": {"kubernetes.io/metadata.name": "accounts-dev"},
11      "accounts-prod": {"kubernetes.io/metadata.name": "accounts-prod"},
12      "ingress-nginx": {"kubernetes.io/metadata.name": "ingress-nginx"},
13  }
14  L = "app.kubernetes.io/name"
15  PODS = {
16      "ingress-nginx-controller": ("ingress-nginx", {L: "ingress-nginx"}),
17      "accounts-api-1": ("accounts-dev", {L: "accounts-api"}),
18      "accounts-db-0": ("accounts-dev", {L: "accounts-db"}),
19      "toy-batch-xyz": ("accounts-dev", {L: "toy-batch"}),
20      "prod-accounts-api-1": ("accounts-prod", {L: "accounts-api"}),
21  }
22
23  def allowed(policies, src, dst, port):
24      s_ns, s_lab = PODS[src]; d_ns, d_lab = PODS[dst]
25      # policies that select the destination pod, in the destination's namespace, and cover ingress
26      sel = [p for p in policies if p["metadata"]["namespace"] == d_ns
27             and "Ingress" in p["spec"].get("policyTypes", ["Ingress"])
28             and sel_match(p["spec"]["podSelector"], d_lab)]
29      if not sel:
30          return True, "no policy selects the destination: everything is allowed"
31      for p in sel:
32          for rule in p["spec"].get("ingress", []):
33              port_ok = (not rule.get("ports")) or any(x["port"] == port for x in rule["ports"])
34              peer_ok = not rule.get("from")
35              for peer in rule.get("from", []):
36                  ns_sel, pod_sel = peer.get("namespaceSelector"), peer.get("podSelector")
37                  ns_ok = sel_match(ns_sel, NS[s_ns]) if ns_sel is not None else (s_ns == d_ns)  # no namespaceSelector: same namespace only
38                  pod_ok = sel_match(pod_sel, s_lab) if pod_sel is not None else True
39                  if ns_ok and pod_ok: peer_ok = True
40              if peer_ok and port_ok:
41                  return True, f"allowed by {p['metadata']['name']}"
42      return False, "selected by " + ", ".join(p["metadata"]["name"] for p in sel) + " but no rule allows it"
43
44  policies = [d for d in yaml.safe_load_all(open(sys.argv[1])) if d]
45  tests = [("ingress-nginx-controller", "accounts-api-1", 8000), ("ingress-nginx-controller", "accounts-api-1", 22),
46           ("accounts-api-1", "accounts-db-0", 5432), ("ingress-nginx-controller", "accounts-db-0", 5432),
47           ("toy-batch-xyz", "accounts-api-1", 8000), ("toy-batch-xyz", "accounts-db-0", 5432),
48           ("prod-accounts-api-1", "accounts-db-0", 5432), ("accounts-api-1", "toy-batch-xyz", 80)]
49  def run(title, pols):
50      print(f"--- {title}")
51      for s, d, port in tests:
52          ok, why = allowed(pols, s, d, port)
53          print(f"  {s:26} -> {d:15}:{port:<5} {'ALLOW' if ok else 'DENY ':5}  {why}")
54  run("all three policies applied", policies)
55  run("only the two allow policies (no default deny)", [p for p in policies if p["metadata"]["name"] != "default-deny-ingress"])
```

**What each part does:**

- Lines 6 and 7, `sel_match`: a selector matches a Pod if every `matchLabels` pair is present; an **empty** selector has no pairs, so it matches everything (this is the `{}` of the default-deny policy).
- Lines 9 to 21: the made-up world: three namespaces with their automatic `kubernetes.io/metadata.name` label, and five Pods with labels (the controller, the API, the database, a toy batch Pod, and an API Pod of the production namespace).
- Lines 23 to 30, `allowed`: first find the policies that **select the destination Pod** (same namespace, covers `Ingress`, selector matches). If there are none, the Pod is non-isolated and the answer is yes.
- Lines 31 to 42: otherwise look for one rule, in any selecting policy, that allows this source and port. A rule allows the source if one `from` element matches (line 39). In a `from` element, **a `namespaceSelector` is tested against the source's namespace labels; with no `namespaceSelector` the source must be in the destination's own namespace** (line 37); a `podSelector` is tested against the source Pod's labels (line 38), and when both are present both must match. No allowing rule means DENY.
- Lines 44 to 55: eight source-and-destination pairs, run twice: with all three policies, and without the default deny.

```
--- all three policies applied
  ingress-nginx-controller   -> accounts-api-1 :8000  ALLOW  allowed by allow-ingress-controller-to-api
  ingress-nginx-controller   -> accounts-api-1 :22    DENY   selected by default-deny-ingress, allow-ingress-controller-to-api but no rule allows it
  accounts-api-1             -> accounts-db-0  :5432  ALLOW  allowed by allow-api-to-db
  ingress-nginx-controller   -> accounts-db-0  :5432  DENY   selected by default-deny-ingress, allow-api-to-db but no rule allows it
  toy-batch-xyz              -> accounts-api-1 :8000  DENY   selected by default-deny-ingress, allow-ingress-controller-to-api but no rule allows it
  toy-batch-xyz              -> accounts-db-0  :5432  DENY   selected by default-deny-ingress, allow-api-to-db but no rule allows it
  prod-accounts-api-1        -> accounts-db-0  :5432  DENY   selected by default-deny-ingress, allow-api-to-db but no rule allows it
  accounts-api-1             -> toy-batch-xyz  :80    DENY   selected by default-deny-ingress but no rule allows it
--- only the two allow policies (no default deny)
  ingress-nginx-controller   -> accounts-api-1 :8000  ALLOW  allowed by allow-ingress-controller-to-api
  ingress-nginx-controller   -> accounts-api-1 :22    DENY   selected by allow-ingress-controller-to-api but no rule allows it
  accounts-api-1             -> accounts-db-0  :5432  ALLOW  allowed by allow-api-to-db
  ingress-nginx-controller   -> accounts-db-0  :5432  DENY   selected by allow-api-to-db but no rule allows it
  toy-batch-xyz              -> accounts-api-1 :8000  DENY   selected by allow-ingress-controller-to-api but no rule allows it
  toy-batch-xyz              -> accounts-db-0  :5432  DENY   selected by allow-api-to-db but no rule allows it
  prod-accounts-api-1        -> accounts-db-0  :5432  DENY   selected by allow-api-to-db but no rule allows it
  accounts-api-1             -> toy-batch-xyz  :80    ALLOW  no policy selects the destination: everything is allowed
```

**How to read this output:** the first block, all three policies. The controller reaching the API on 8000 is allowed by `allow-ingress-controller-to-api`; on port 22 it is denied (right Pod, wrong port). The API reaching the database on 5432 is allowed by `allow-api-to-db`; the **controller reaching the database** is denied; the toy batch Pod is denied by both; and the **production API Pod reaching the development database is denied**, because a `podSelector` alone means "same namespace". The last line of the block, API to `toy-batch` on port 80, is denied because the default-deny policy selects `toy-batch` and nothing allows it. The second block removes the default deny. Most answers do not change, because the two allow policies already select the API and the database Pods and so isolate them. The **last line flips to ALLOW** ("no policy selects the destination: everything is allowed"): the toy Pod is not selected by anything, so it accepts everything. **That is the point of the default-deny policy:** it is what closes the Pods that no other policy mentions, now and in the future.

**4. The `from` trap, from the documentation.** Two policies that look almost the same mean different things. The documentation shows both forms. In one `from` element, a `namespaceSelector` and a `podSelector` together mean **both** must match (Pods with `role=client` in namespaces labelled `user=alice`). As two separate elements they mean **either** (Pods with `role=client` in the policy's own namespace, **or** any Pod in a namespace labelled `user=alice`). The difference is one dash in the YAML. Sample from the Kubernetes documentation, "Network Policies", not run here (https://kubernetes.io/docs/concepts/services-networking/network-policies/); the page shows the two snippets one after the other, and they are placed side by side here only to show the difference:

```
  # one element: namespace AND pod                  # two elements: pod in own namespace OR the whole namespace
  ingress:                                          ingress:
  - from:                                           - from:
    - namespaceSelector:                              - namespaceSelector:
        matchLabels:                                      matchLabels:
          user: alice                                       user: alice
      podSelector:                                      - podSelector:
        matchLabels:                                        matchLabels:
          role: client                                        role: client
```

**How to read this sample:** the left half is one list item that has two keys (note there is no dash before `podSelector`): the two selectors are ANDed. The right half has a dash before `podSelector`, so it is a second list item: the two are ORed, which is much wider. The second form is a common way to allow far more than intended.

**5. What enforces it: the CNI.** The Pod network is built by a **CNI plugin** (Container Network Interface), chosen when the cluster is made ([doc 08 section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) lists where it sits). The documentation is explicit that a cluster must use a network plugin that supports NetworkPolicy, and that **creating a NetworkPolicy without a controller that implements it has no effect**. Some plugins support it and some do not, so "I applied the policy and nothing was blocked" is the first thing to check ([doc 12](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs)). `kubectl` will not warn you.

**6. Egress, and DNS.** The same rules work for **outgoing** connections with `policyTypes: [Egress]` and an `egress:` list with `to:` sources. A default-deny for both directions is in `variants/networkpolicy-default-deny-all.yaml`:

```
 1  apiVersion: networking.k8s.io/v1
 2  kind: NetworkPolicy
 3  metadata:
 4    name: default-deny-all
 5    namespace: accounts-dev
 6  spec:
 7    podSelector: {}
 8    policyTypes:
 9      - Ingress
10      - Egress
11  ---
12  apiVersion: networking.k8s.io/v1
13  kind: NetworkPolicy
14  metadata:
15    name: allow-dns-egress
16    namespace: accounts-dev
17  spec:
18    podSelector: {}
19    policyTypes:
20      - Egress
21    egress:
22      - to:
23          - namespaceSelector:
24              matchLabels:
25                kubernetes.io/metadata.name: kube-system
26        ports:
27          - protocol: UDP
28            port: 53
29          - protocol: TCP
30            port: 53
```

**What each part does:** the first policy (lines 1 to 10) selects every Pod and lists **both** `Ingress` and `Egress`, with no rules: nothing goes in, nothing goes out. That would also stop every DNS lookup, because a lookup is a connection to the cluster DNS Service ([section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)) on port 53; so the second policy (lines 12 to 30) selects every Pod and allows egress to the namespace `kube-system`, where CoreDNS runs, on port 53 over UDP and TCP. This follows from the rules above; it was not run here. Every allowed path then has to be added on purpose, in the **source's** egress and in the **destination's** ingress: with both directions locked, both sides must agree.

**7. The real Docker version.** Docker has no label-based policies, but its networks can **isolate** containers, which shows the effect. A "web" container and the "API" sit on a `front` network; the "db" is only on a `back` network; the API is on **both**. A small probe program (`probe.py`, which resolves a name and tries to connect, with a 2-second limit) was run from different places:

```
$ docker network create d10-front; docker network create d10-back
$ docker run -d --name d10-web --network d10-front --network-alias web -e WHO=web d10-server:2
$ docker run -d --name d10-api --network d10-front --network-alias accounts-api -e WHO=accounts-api d10-server:2
$ docker network connect d10-back d10-api      (the api joins the back network too)
$ docker run -d --name d10-db --network d10-back --network-alias accounts-db -e WHO=db d10-server:2

--- a probe on the front network (a pod that is not the api):
$ docker run --rm --network d10-front d10-probe:1 accounts-api 8000
accounts-api:8000 (172.21.0.3) -> connected
$ docker run --rm --network d10-front d10-probe:1 accounts-db 8000
accounts-db:8000 -> cannot even find the name (gaierror)
--- a probe on the back network:
$ docker run --rm --network d10-back d10-probe:1 accounts-db 8000
accounts-db:8000 (172.22.0.3) -> connected
--- the api container itself sits on both networks:
$ docker exec d10-api python3 /probe.py accounts-db 8000
accounts-db:8000 (172.22.0.3) -> connected
$ docker exec d10-api python3 /probe.py web 8000
web:8000 (172.21.0.2) -> connected
$ docker exec d10-db python3 /probe.py web 8000      (from the db, can it reach web?)
web:8000 -> cannot even find the name (gaierror)
$ docker network inspect for the members of each network
d10-front: d10-api d10-web 
d10-back: d10-api d10-db 
```

**How to read this output:** after the setup lines, **a probe on the front network** reaches `accounts-api:8000` (`connected`) but cannot even **find the name** `accounts-db` (`gaierror` is Python's name-lookup failure): Docker's DNS only answers names on networks the container belongs to, so the database is invisible from there. A probe on the **back** network reaches the database. The **API container**, which sits on both networks, reaches the database (`172.22.0.3`) and the web container (`172.21.0.2`). The database, on the back network only, cannot find `web`. The last two lines list the members of each network: the API is in both. **What this shows and what it does not:** the *idea* (only the API can reach the database) is the same, and the "invisible even by name" effect is real. The mechanism is not: Docker separates containers into different networks, whereas a Kubernetes cluster is one flat network in which policies are firewall rules per Pod. A Pod that is **not** blocked by a policy can still reach the database by its address, even when it cannot learn the name.

### Connecting back

The simple version said a cluster starts with every door unlocked, that default deny locks all of them, and that small policies open exactly the needed paths, enforced only by the CNI. The three YAML documents are those three steps; the simulation applies them to made-up Pods using the real file and shows the two results that teach the most (the controller cannot reach the database; the default deny is what closes a Pod that nothing mentions); the documentation sample shows the one-dash difference between AND and OR; and the Docker run shows the effect, with the plain note that the mechanism differs.

---

## 10. Every helper file of this doc, in full

### Simple version

Doc 10 adds several YAML files to `kubernetes/networking/`: the Service, the headless Service, the Ingress and the network policies are each shown in full in the section that explains them. One file, the one that creates the namespace the others live in, was only mentioned in the folder tree. This section shows it complete and explains every line, so that the folder can be rebuilt from this doc alone.

### Real-life example

Before you can put letters into mailboxes, the building needs a numbered block with a name on its door. The namespace file is the sign on the door: it says "this block is called `accounts-dev`", and it adds two small stickers (labels) that other files use to find the block.

### Real-world use case

Every Kubernetes repository starts with a file named `00-...` that creates the namespace, so that `kubectl apply -f` on the whole folder (which reads files in name order) creates the namespace first and the objects that need it afterwards. The labels on a namespace are what a network policy uses to say "traffic from that namespace is allowed" ([section 9](#9-network-policies-which-pods-may-talk-to-which)).

### Technical deep dive

**1. `kubernetes/networking/00-namespace.yaml` creates the namespace `accounts-dev`.** It sits in the folder `kubernetes/networking/` of [section 1](10%20services%20and%20ingress_1.md#1-what-doc-10-adds-and-where-it-lives-the-folder-after-doc-10). It is a variant of the namespace file of [doc 08](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file) (`kubernetes/basics/namespace-accounts-dev.yaml`, which carries the labels `part-of` and `environment: dev`): this one carries the label `kubernetes.io/metadata.name` as well, which is the label Kubernetes itself puts on every namespace, written out so that the file is complete and the policies of [section 9](#9-network-policies-which-pods-may-talk-to-which) can be read next to it.

```
apiVersion: v1
kind: Namespace
metadata:
  name: accounts-dev
  labels:
    kubernetes.io/metadata.name: accounts-dev
    app.kubernetes.io/part-of: accounts
```

**What each line does:**

- Line 1, `apiVersion: v1`: a Namespace belongs to the core group, which has no group name, so only the version is written.
- Line 2, `kind: Namespace`: the kind of object, a named space that groups other objects.
- Line 3, `metadata:`: the block of data about the object.
- Line 4, `name: accounts-dev`: the name of the namespace. Every other file of this doc says `namespace: accounts-dev`, which is why this file is named `00-` and applied first.
- Line 5, `labels:`: the sticky notes other objects can select by.
- Line 6, `kubernetes.io/metadata.name: accounts-dev`: the name of the namespace written as a label. A network policy cannot select a namespace by its name, only by a label, and this label (set automatically by Kubernetes on every namespace) is what lets a policy say "from the namespace called ..." ([section 9](#9-network-policies-which-pods-may-talk-to-which)).
- Line 7, `app.kubernetes.io/part-of: accounts`: the recommended label that says which bigger application this belongs to, here the Accounts system.

Where it is used: it is applied first, before the Service of [section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), the headless Service, the Ingress of [section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls) and the policies of [section 9](#9-network-policies-which-pods-may-talk-to-which).

### Connecting back

The simple version called the file the sign on the door with two stickers. The name on line 4 is the sign; the label on line 6 is the sticker the policies read; the label on line 7 says which application the block belongs to. Every other file of this doc points at this namespace by name.

---

## 11. How the output in this doc was actually captured

### Simple version

Everything in doc 10 is one of four kinds: **run for real** (a command or a program that was executed, with its output pasted), **a teaching simulation** (a small Python program applying documented rules to made-up data, labelled every time), **a documentation sample** (copied in spirit from kubernetes.io, labelled, with the source), or **not run at all**. This section lists which is which, because there is no Kubernetes cluster on the machine used to write this doc.

### Real-life example

A travel guide that separates "I walked this street" from "a local told me about this street" and "I have not been there". You can still use all three, as long as you know which is which.

### Real-world use case

When you follow a Kubernetes tutorial and your cluster prints something different from the doc, the first question is whether the author ran that command. A list like this one answers it before you start doubting your own setup.

### Technical deep dive — proven for real

**1. The machine and the tools.** The Docker engine (version 29.10.2, shared with other agents) ran the Docker parts, with the stand-in base image `pybase:2` (a Python 3.13 root file system imported with `docker import`; the real equivalent is `python:3.13-slim`, as in [doc 02 section 3](02%20dockerfiles%20and%20images_1.md#3-starting-the-image-from-workdir-copy-add-and-run)). The helper images were built from it: `d10-server:1` and `d10-server:2` (a small Python web server), `d10-client:1`, `d10-probe:1` and `d10-router:1`. The networks were `d10-net`, `d10-front` and `d10-back`; the host ports used were 21001, 21002 and 21003 (the range of this doc). There is **no Kubernetes cluster**, and none of `kubectl`, `kind`, `minikube` or `helm` is installed; the tooling that is available is described in [doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop): `kubernetes-validate` 1.37.0 (offline schema validation for Kubernetes 1.25 to 1.37), the Python `kubernetes` client models, and PyYAML. Python was 3.13; the certificate was made with the `cryptography` package; `curl` and `iptables` were the ones installed on the machine.

**2. Run for real.**

| what | where | what the output proves |
|---|---|---|
| `kubernetes-validate --strict` on every manifest, Kubernetes 1.34 and 1.37 | below, and [section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) | the files match the real API schemas (shape only) |
| two broken manifests rejected, and a third that passes although it is not safe to rely on | [section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) | what strict validation catches and what it cannot |
| a container's address after removal and restart, with and without another container in between | [section 2](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable) | a replacement can get a new address |
| containers sharing a network alias, queried by a client | [section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) | a stable name over changing members |
| a published port and its kernel NAT rule (`iptables -t nat -S`, listing only) | [section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod) | the same kind of rewrite rule that kube-proxy writes |
| `/etc/resolv.conf` on a default and a user-defined Docker network | [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) | Docker's DNS and its `ndots:0` |
| the stand-in router routing by host and path (`curl` with a `Host` header) | [section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls) | the path-matching rules, exact against prefix, host rules |
| a real self-signed certificate, a TLS Secret shape, an HTTPS handshake with `curl` | [section 8](10%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends) | where TLS ends, and why `curl` refuses a self-signed certificate |
| containers on two networks, probed by name and connection | [section 9](#9-network-policies-which-pods-may-talk-to-which) | isolation by network |
| name building in Python | [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) | the DNS name format |

**3. Teaching simulations (Python, labelled each time, not Kubernetes output).**

| program | what it applies | made-up inputs |
|---|---|---|
| `selector_demo.py` ([section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)) | label selector matching and the ready filter | five Pods, their IPs |
| `crosscheck_09.py` ([section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)) | the real Deployment of doc 09 against the real Service, policies and Ingress of doc 10 | real files, no cluster |
| `kubeproxy_sim.py` ([section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)) | the iptables probability chain and round robin | three addresses, a fixed random seed |
| `dns_names.py` ([section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)), second half | the search-list and `ndots` walk | the "zone" and its addresses |
| `netpol_eval.py` ([section 9](#9-network-policies-which-pods-may-talk-to-which)) | ingress NetworkPolicy evaluation | namespaces, Pods and labels |
| `mini_ingress.py` ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) | an Ingress controller's routing decisions (a stand-in, **not nginx**), run for real in Docker | two backends; the Ingress rules are read from a real, validated file |

The simulations read the **real manifests** wherever there is one (the Service for its selector, the policies for the rules), so they cannot drift from the files.

**4. Documentation samples (labelled "sample from ..., not run here", with the source in the block).**

| sample | source |
|---|---|
| `kubectl get svc` and `kubectl describe svc` of a ClusterIP Service; `kubectl get endpointslices`; the `kube-dns` Service ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints), [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)) | [Connecting Applications with Services](https://kubernetes.io/docs/tutorials/services/connect-applications-service/) |
| a Pod's `resolv.conf` with the search list and `ndots:5`; the headless Service and Pod YAML ([section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)) | [DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/) |
| the AND against OR forms of `from` ([section 9](#9-network-policies-which-pods-may-talk-to-which)) | [Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/) |

Statements taken from the documentation and put in my own words, without a captured output: the Ingress path types and which rule wins ([Ingress](https://kubernetes.io/docs/concepts/services-networking/ingress/)), the kube-proxy modes ([Virtual IPs and Service Proxies](https://kubernetes.io/docs/reference/networking/virtual-ips/)), the isolation definition and the "node traffic is always allowed" rule ([Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)), and the retirement of Ingress NGINX ([blog, November 2025](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/), [statement, January 2026](https://kubernetes.io/blog/2026/01/29/ingress-nginx-statement/)). Where a documentation page returned only part of its text during the lookup, the missing part is not used: for example no `kubectl get ingress` or `kubectl describe ingress` output is shown, because none could be retrieved.

**5. Not run at all.**

- Any `kubectl` command: `get svc`, `get endpoints`, `describe ingress`, `apply`, `port-forward` and the rest ([doc 12](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) explains them, also as samples).
- A real ingress controller (any kind), a Gateway API controller, a cloud load balancer (`EXTERNAL-IP` pending to a real address), a NodePort on a real node, and cert-manager or Let's Encrypt.
- Real kube-proxy rules on a cluster node, IPVS mode, CoreDNS and its answers; the DNS answers in [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal) come from a made-up zone.
- A network policy enforced by a real CNI plugin, and egress policies (the egress file was validated, not applied).
- The Gateway API `HTTPRoute` was **not validated** either: the offline validator has no schema for a custom resource.

**6. Real surprises, kept.**

- Docker **reused the freed address** in the first test of [section 2](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable), so the first run did not show a change; a second container started in between did. Both runs are shown.
- The machine sends outgoing web traffic through a proxy that applies to `curl` even for `127.0.0.1`; the first TLS run failed with a reset connection until `--noproxy '*'` was added to `curl`. The final run is the one shown.
- In one run, the first `curl` to a freshly started container printed nothing because the Python server was still starting; a short polling loop (not shown in the run file) was added before the real request.
- A default-deny policy **without** `podSelector` passes strict schema validation ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)), so a clean validation result is not a promise of behaviour.
- The Ingress NGINX retirement means the most common tutorial controller is no longer maintained ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)).
- Two lines of printed text in the saved run of [section 9](#9-network-policies-which-pods-may-talk-to-which) (the `docker network connect` label and the `docker exec` label of the database probe) named a flag and a command different from the ones really executed; the printed text was corrected to the command that was really run. The outputs were not touched.
- The `valid until` date and the fingerprint of the certificate in [section 8](10%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends) change on every run, because a new key is made each time.

**7. What the validation covered.** `kubernetes-validate --strict` against Kubernetes 1.34 and 1.37 for every file of `networking/` and `variants/` (except the `HTTPRoute`), plus the multi-route Ingress file and a throwaway TLS Secret. The results:

```
$ kubernetes-validate --strict -k 1.34 <every file under networking/>
networking/00-namespace.yaml passed for resource namespace/accounts-dev against version 1.34
networking/accounts-api-ingress.yaml passed for resource ingress/accounts-api against version 1.34
networking/accounts-api-service.yaml passed for resource service/accounts-api against version 1.34
networking/accounts-db-headless-service.yaml passed for resource service/accounts-db against version 1.34
networking/networkpolicies.yaml passed for resource networkpolicy/default-deny-ingress against version 1.34
networking/networkpolicies.yaml passed for resource networkpolicy/allow-ingress-controller-to-api against version 1.34
networking/networkpolicies.yaml passed for resource networkpolicy/allow-api-to-db against version 1.34
networking/variants/accounts-api-loadbalancer.yaml passed for resource service/accounts-api-lb against version 1.34
networking/variants/accounts-api-nodeport.yaml passed for resource service/accounts-api-nodeport against version 1.34
networking/variants/external-name.yaml passed for resource service/payments-provider against version 1.34
networking/variants/gateway-api-httproute.yaml Couldn't find schema for kind HTTPRoute with api version gateway.networking.k8s.io/v1 for kubernetes version 1.34
networking/variants/ingress-multi-route.yaml passed for resource ingress/routing-demo against version 1.34
networking/variants/networkpolicy-default-deny-all.yaml passed for resource networkpolicy/default-deny-all against version 1.34
networking/variants/networkpolicy-default-deny-all.yaml passed for resource networkpolicy/allow-dns-egress against version 1.34

$ kubernetes-validate --strict -k 1.37 <every file under networking/>
networking/00-namespace.yaml passed for resource namespace/accounts-dev against version 1.37
networking/accounts-api-ingress.yaml passed for resource ingress/accounts-api against version 1.37
networking/accounts-api-service.yaml passed for resource service/accounts-api against version 1.37
networking/accounts-db-headless-service.yaml passed for resource service/accounts-db against version 1.37
networking/networkpolicies.yaml passed for resource networkpolicy/default-deny-ingress against version 1.37
networking/networkpolicies.yaml passed for resource networkpolicy/allow-ingress-controller-to-api against version 1.37
networking/networkpolicies.yaml passed for resource networkpolicy/allow-api-to-db against version 1.37
networking/variants/accounts-api-loadbalancer.yaml passed for resource service/accounts-api-lb against version 1.37
networking/variants/accounts-api-nodeport.yaml passed for resource service/accounts-api-nodeport against version 1.37
networking/variants/external-name.yaml passed for resource service/payments-provider against version 1.37
networking/variants/gateway-api-httproute.yaml Couldn't find schema for kind HTTPRoute with api version gateway.networking.k8s.io/v1 for kubernetes version 1.37
networking/variants/ingress-multi-route.yaml passed for resource ingress/routing-demo against version 1.37
networking/variants/networkpolicy-default-deny-all.yaml passed for resource networkpolicy/default-deny-all against version 1.37
networking/variants/networkpolicy-default-deny-all.yaml passed for resource networkpolicy/allow-dns-egress against version 1.37

$ kubernetes-validate --strict -k 1.34 ingress-demo.yaml   (the multi-route Ingress of the stand-in router)
ingress-demo.yaml passed for resource ingress/routing-demo against version 1.34
```

**How to read this output:** each line says `passed for resource <kind>/<name> against version <v>`. The file `accounts-api-service.yaml` is a `service/accounts-api`, the Ingress is `ingress/accounts-api`, the file with three documents gives three lines (`networkpolicy/default-deny-ingress`, `allow-ingress-controller-to-api`, `allow-api-to-db`), and so on. The one `WARN` is `Couldn't find schema for kind HTTPRoute with api version gateway.networking.k8s.io/v1`: not a failure of the file, but **no check was made**. The block is repeated for version 1.37, and the last line validates `ingress-demo.yaml`, the multi-route Ingress.

### Connecting back

The simple version said four kinds of evidence are used. The tables list each program, command and sample under its kind with the section that shows it, say what was not run, and keep the surprises, so that you can tell the street that was walked from the one that was only described.

---

## 12. Interview questions and practice questions

### Simple version

Twelve questions an interviewer could ask about Services, DNS, Ingress and network policy, with short answers in plain words, then the eight practice questions in the practice file, each with real output (or a labelled sample where a cluster is needed).

### Real-life example

A driving test again: first the rules, then the practice. The rules here are the same ones that a cluster applies every time someone calls your service.

### Real-world use case

"How does a request get from a browser to a Pod?" is probably the most-asked Kubernetes question. The answers below are the pieces of that route, in order: DNS, Ingress, Service, endpoints, kube-proxy, Pod, with a network policy checking each hop.

### Technical deep dive — proven for real

**Interview questions, with short answers:**

1. **Why can you not use a Pod's IP address to reach it?** The address belongs to one Pod object and lives as long as it does; a replacement is a new Pod with a new address, and during rolling updates old and new Pods exist together. Use a Service. ([section 2](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable))
2. **What is a Service?** A stable virtual address and DNS name in front of a changing set of Pods chosen by a label selector. It spreads new connections over the ready Pods. ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer))
3. **ClusterIP, NodePort, LoadBalancer: what is the difference?** ClusterIP is reachable only inside the cluster. NodePort adds a port (30000 to 32767) on every node. LoadBalancer adds a cloud load balancer in front of the node ports. Each includes the one before. ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer))
4. **What is a headless Service, and who needs it?** `clusterIP: None`: no virtual address; DNS returns the Pod addresses and gives each Pod of a StatefulSet its own name. Databases and other stateful systems need it. ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal))
5. **What is the difference between `port`, `targetPort` and `nodePort`?** `port` is where the Service listens, `targetPort` is the port on the Pod it forwards to, `nodePort` is the port opened on every node. ([section 3](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer))
6. **How does a Service know which Pods are its Pods, and what happens to a Pod that is not ready?** By label selector, kept as EndpointSlices by the control plane; a Pod whose readiness probe fails is removed from the list (but not restarted). ([section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints))
7. **A Service has no endpoints. What do you check?** That the selector matches the Pod labels exactly (the most common cause), the Pods are in the same namespace, the Pods are Ready, and `targetPort` is right. ([section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints), then [doc 12](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label))
8. **What does kube-proxy do?** It runs on every node and programs the kernel (iptables, IPVS or nftables rules) so connections to a Service's virtual address are rewritten to a ready Pod address. The choice is per connection. ([section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod))
9. **What is the full DNS name of a Service, and when does the short name work?** `service.namespace.svc.cluster.local`. The short name works from the same namespace because the Pod's search list adds the namespace; from another namespace use `service.namespace`. ([section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal))
10. **What is the difference between an Ingress and a LoadBalancer Service?** A LoadBalancer is one layer-4 load balancer per Service. An Ingress is HTTP routing rules by host and path for many Services behind one entry point, followed by an ingress controller that must be installed. ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls))
11. **Where does TLS end, and how do you give an Ingress a certificate?** Normally at the ingress controller (termination); inside the cluster it is plain HTTP. The certificate and key are in a Secret of type `kubernetes.io/tls` named in the Ingress's `tls` block. ([section 8](10%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends))
12. **How do you stop the web tier from talking to the database directly?** A default-deny NetworkPolicy for the namespace plus an allow policy on the database that accepts connections only from the API Pods. It only works if the CNI plugin enforces policies. ([section 9](#9-network-policies-which-pods-may-talk-to-which))

**The practice file.** `practice/10 services and ingress.sh` has eight solved questions. Each is a few shell commands, then a `try_it_out` block with the command and the output that was printed when it was run for real here (or a clearly labelled sample where a cluster would be needed). It starts from the stand-in `pybase:2`; on your own machine replace it with `python:3.13-slim`. `kubernetes-validate` comes from `pip install kubernetes-validate`.

1. Give two containers one network alias, call the name, replace one container, and see the name keep working (the idea of a Service; the replacement here got the freed address, a real surprise, so the list looked unchanged).
2. Run the label-selector program on the real Service file and see the ready and not-ready Pods, and the empty list after a label mismatch.
3. Check that the Service, the policies and the Ingress agree with the Deployment of doc 09 (the real cross-check of [section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)).
4. Validate every manifest of the folder against the real Kubernetes schema, then misspell a field and see strict mode reject it.
5. Build Service and Pod names and walk the search list for a short name and an outside name.
6. Print the kube-proxy rule chain of the simulation and prove a Docker published port with `docker port` and `curl`.
7. Isolate a database on its own Docker network, probe it from two networks, and evaluate the real NetworkPolicy file with the simulation.
8. Route by host and path with the stand-in router and see Prefix against the longer `/apiary` path and a host with no rule.

### Connecting back

The simple version said twelve answers and eight practice questions. Each answer points to the section where the proof is; together they follow one request from DNS to a Pod, with [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) (the database behind the headless Service), [doc 12](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label) (what to do when it fails) and [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) (the full manifests) as the next steps.
