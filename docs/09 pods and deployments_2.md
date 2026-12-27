# 09 — Pods, ReplicaSets and Deployments, part 2 of 6: keeping N copies alive, and Deployments

[Part 1](09%20pods%20and%20deployments_1.md) explained the Pod and its life, and ended on a problem: a bare Pod is **not replaced** when it is deleted or when its node dies. This part solves it in two steps. First the **ReplicaSet**, the controller that keeps a given number of identical Pods alive. Then the **Deployment**, which owns ReplicaSets and adds what a ReplicaSet cannot do: change the Pod template safely (a rolling update, [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) and go back. Both are the reconciliation loop of [doc 08](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop) with a concrete target: "the number of Pods that match my labels".

**Common questions about this part, and where each one is answered:**

- How does a ReplicaSet know how many Pods it has, and what does it do when the number is wrong? → [section 4](#4-replicasets-keeping-n-copies-alive)
- What happens if I start a bare Pod with the same labels as a ReplicaSet? → [section 4](#4-replicasets-keeping-n-copies-alive)
- Why can I not just edit a ReplicaSet to roll out a new version? → [section 4](#4-replicasets-keeping-n-copies-alive)
- What does a Deployment own, and why are there Pod names with random-looking suffixes? → [section 5](#5-deployments-scaling-and-rolling-updates)
- Which edits to a Deployment cause a rollout and which do not (scale, image, labels)? → [section 5](#5-deployments-scaling-and-rolling-updates)
- Which columns does `kubectl get deployments` show, and what do they mean? → [section 5](#5-deployments-scaling-and-rolling-updates)

---

## 4. ReplicaSets: keeping N copies alive

### Simple version

A **ReplicaSet** is a counter with a duty. You tell it: "I want 3 copies of this Pod, the ones that wear the label `app.kubernetes.io/name: accounts-api`." It looks around, counts the Pods wearing that label, and **fixes the difference**: two found, it makes one; four found, it removes one. It does this again and again, so when a Pod dies at night the count is wrong for a moment, and then right again, with nobody awake.

### Real-life example

A librarian told to keep three copies of a popular book on the shelf. Every morning the librarian counts the books with that title. If a reader lost one, the librarian copies a new one from the master copy (the **Pod template**). If a reader donated an extra copy, the librarian takes one away, because the rule says three. Notice that the librarian counts **by the title on the cover** (the label), not by who bought the book.

### Real-world use case

You almost never write a ReplicaSet yourself: a Deployment ([section 5](#5-deployments-scaling-and-rolling-updates)) creates and manages them. But the ReplicaSet is what you see in `kubectl get rs` and what you check when a rollout is stuck ([doc 12](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)): the old ReplicaSet holds the Pods being removed, the new one the Pods being created. Interviewers ask "what is the difference between a ReplicaSet and a Deployment?" and "what does a ReplicaSet use to find its Pods?" The answer to the second one is **labels**, and the label rules of [doc 08](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations) are the whole mechanism.

### Technical deep dive

**1. The three parts of a ReplicaSet.** Every ReplicaSet (`apiVersion: apps/v1`, `kind: ReplicaSet`) has `spec.replicas` (how many), `spec.selector` (which Pods count, by label) and `spec.template` (the blueprint for new Pods). The file `replicaset-demo.yaml` is the smallest useful one; it was validated with `kubernetes-validate --strict` against 1.34 and 1.37 ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api), run `validate.txt`):

```
 1  apiVersion: apps/v1
 2  kind: ReplicaSet
 3  metadata:
 4    name: accounts-api-rs-demo
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api-rs-demo
 8  spec:
 9    replicas: 2
10    selector:
11      matchLabels:
12        app.kubernetes.io/name: accounts-api-rs-demo
13    template:
14      metadata:
15        labels:
16          app.kubernetes.io/name: accounts-api-rs-demo
17      spec:
18        containers:
19          - name: accounts-api
20            image: accounts-api:1.0
21            imagePullPolicy: IfNotPresent
22            ports:
23              - name: http
24                containerPort: 8000
```

**What each part does:**

- Lines 1 to 7: the kind and the name; the namespace is `accounts-dev` ([doc 08](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)). The label on the ReplicaSet itself is only for finding the ReplicaSet.
- Lines 8 to 12: `replicas: 2` is the wanted number; the `selector` says "count Pods with this label". It is `matchLabels`: every pair must be equal.
- Lines 13 to 17: `template` is the blueprint. Its **labels must match the selector**, or the ReplicaSet would create Pods it can never count and would create them forever; the API server rejects such a file ([section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) shows the offline check). The template has no name: the ReplicaSet gives each Pod the ReplicaSet's name plus a random suffix.
- Lines 18 to 24: the one container, the same Accounts API image as in doc 08. There are no probes or limits here on purpose; the real file is in [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api).

**2. The counting rule, as a program (TEACHING SIMULATION).** The documented behaviour is: count the Pods that match the selector and are not owned by another controller, compare with `replicas`, create or delete the difference (https://kubernetes.io/docs/concepts/workloads/controllers/replicaset/). `rs_sim.py` is a small imitation of that one rule, with four situations. It is **not a cluster and not Kubernetes code**; the label matching is the same plain rule as in [doc 08 section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations).

```
 1  # TEACHING SIMULATION of what a ReplicaSet controller does on every pass. not a cluster, not kubernetes output.
 2  # the documented idea: count the Pods whose labels match the selector (and that nobody else owns), compare with spec.replicas, create or delete the difference.
 3  # the label matching is the same reimplementation as in doc 08 (matchLabels only here).
 4  def matches(selector, labels):
 5      return all(labels.get(k) == v for k, v in selector.items())
 6
 7  def reconcile(title, replicas, selector, pods):
 8      owned = [p for p in pods if matches(selector, p["labels"]) and p["owner"] in (None, "rs")]
 9      diff = replicas - len(owned)
10      action = f"create {diff} Pod(s)" if diff > 0 else f"delete {-diff} Pod(s)" if diff < 0 else "do nothing"
11      print(title)
12      print(f"  wanted {replicas}, selector {selector}")
13      for p in pods:
14          mark = "counted" if p in owned else "ignored"
15          print(f"    {p['name']:<16} labels={p['labels']}  owner={p['owner']}  -> {mark}")
16      print(f"  matching and not owned by someone else: {len(owned)}  ->  {action}\n")
17
18  print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
19  sel = {"app.kubernetes.io/name": "accounts-api"}
20  api = {"app.kubernetes.io/name": "accounts-api"}
21  reconcile("A. one of three Pods was deleted", 3, sel,
22            [dict(name="accounts-api-a", labels=api, owner="rs"), dict(name="accounts-api-b", labels=api, owner="rs")])
23  reconcile("B. all three are there", 3, sel,
24            [dict(name=f"accounts-api-{c}", labels=api, owner="rs") for c in "abc"])
25  reconcile("C. somebody starts a bare Pod with the same label (nobody owns it): the ReplicaSet counts it", 3, sel,
26            [dict(name=f"accounts-api-{c}", labels=api, owner="rs") for c in "abc"] + [dict(name="debug-pod", labels=api, owner=None)])
27  reconcile("D. a Pod with a similar but different label value is not counted", 3, sel,
28            [dict(name="accounts-api-a", labels=api, owner="rs"), dict(name="accounts-api-b", labels=api, owner="rs"),
29             dict(name="account-api-c", labels={"app.kubernetes.io/name": "account-api"}, owner=None)])
```

**What each part does:**

- Lines 4 to 5: `matches` is true when every selector pair is present with the same value in the Pod's labels. Missing keys and different values both fail.
- Lines 7 to 10: a Pod is **counted** when it matches **and** has no owner or is owned by this ReplicaSet. The `diff` is wanted minus counted.
- Lines 11 to 16: the report: each Pod with "counted" or "ignored", then the action.
- Lines 18 to 29: the four situations, A to D.

It was run with the official k8s virtualenv's Python:

```
TEACHING SIMULATION (python, not a cluster, not kubernetes output)

A. one of three Pods was deleted
  wanted 3, selector {'app.kubernetes.io/name': 'accounts-api'}
    accounts-api-a   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    accounts-api-b   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
  matching and not owned by someone else: 2  ->  create 1 Pod(s)

B. all three are there
  wanted 3, selector {'app.kubernetes.io/name': 'accounts-api'}
    accounts-api-a   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    accounts-api-b   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    accounts-api-c   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
  matching and not owned by someone else: 3  ->  do nothing

C. somebody starts a bare Pod with the same label (nobody owns it): the ReplicaSet counts it
  wanted 3, selector {'app.kubernetes.io/name': 'accounts-api'}
    accounts-api-a   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    accounts-api-b   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    accounts-api-c   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    debug-pod        labels={'app.kubernetes.io/name': 'accounts-api'}  owner=None  -> counted
  matching and not owned by someone else: 4  ->  delete 1 Pod(s)

D. a Pod with a similar but different label value is not counted
  wanted 3, selector {'app.kubernetes.io/name': 'accounts-api'}
    accounts-api-a   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    accounts-api-b   labels={'app.kubernetes.io/name': 'accounts-api'}  owner=rs  -> counted
    account-api-c    labels={'app.kubernetes.io/name': 'account-api'}  owner=None  -> ignored
  matching and not owned by someone else: 2  ->  create 1 Pod(s)
```

**How to read this output (a simulation, not Kubernetes output):**

- **A:** two of three Pods exist, the controller creates one. This is the self-healing: the Pod that was deleted is simply "missing from the count".
- **B:** three of three, nothing to do. A healthy ReplicaSet does nothing most of the time.
- **C is the surprise worth remembering.** A bare Pod with the same label, started by hand and owned by nobody, is **counted**. The count is 4 and the controller deletes one Pod: which one is decided by rules of the real controller (this program does not say). The documentation of ReplicaSets describes this as the ReplicaSet acquiring Pods that match its selector, and warns against creating such Pods. In practice: never give a hand-made debug Pod the label of a Deployment, or you may lose a real one. The same labels make a Service send traffic to it ([doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)).
- **D:** a Pod whose label value is `account-api` (one letter missing) is **not counted**. A typo does not raise an error; it only makes the object invisible. This is the same silence that makes a Service with a wrong selector select nothing ([doc 12](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label)).

**3. Self-healing, as a labelled documentation sample.** On a cluster you can watch it. The commands are real, the output is a **sample written from the documented behaviour**, not run here (source: the ReplicaSet page above); the names are examples.

```
$ kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api-rs-demo
NAME                         READY   STATUS    RESTARTS   AGE
accounts-api-rs-demo-4vqxn   1/1     Running   0          95s
accounts-api-rs-demo-k8d2h   1/1     Running   0          95s

$ kubectl delete pod accounts-api-rs-demo-4vqxn -n accounts-dev
pod "accounts-api-rs-demo-4vqxn" deleted

$ kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api-rs-demo
NAME                         READY   STATUS    RESTARTS   AGE
accounts-api-rs-demo-k8d2h   1/1     Running   0          118s
accounts-api-rs-demo-m6t9z   0/1     Running   0          4s
```

**How to read this output:** the first listing shows two Pods, named after the ReplicaSet with a random five-character suffix; `-l app.kubernetes.io/name=...` filters by **label**, the same selector idea as in the file. After the deletion, the second listing shows the **survivor with its old age** (`118s`) and a **brand new Pod** with a new suffix and age `4s`, `READY 0/1`: it is running but its readiness probe has not passed yet ([section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)). The replacement is a **new Pod with a new name and a new IP address**, not the old one restarted; this is why other docs never depend on a Pod's name or IP ([doc 10](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)).

**4. Why a ReplicaSet alone is not enough.** If you edit the `template` of a ReplicaSet (a new image, say), the Pods it **already created are not touched**: only Pods created afterwards use the new template. To roll out a new version through a bare ReplicaSet you would have to delete Pods yourself, one at a time, and check each one. Doing that safely (one at a time, only when the new one is ready, with a way back) is the job of the Deployment, next.

### Connecting back

The simple version said a ReplicaSet is a counter with a duty: count by label, fix the difference. The file has the three parts (how many, which, blueprint), and the simulation shows the counting rule in four cases, including the two silent ones (an extra bare Pod is counted, a typo in a label is invisible). The librarian holds: the count is by the title on the cover, and a new copy is made from the master copy, the template, which is why editing the master does not change the copies already on the shelf.

---

## 5. Deployments: scaling and rolling updates

### Simple version

A **Deployment** is the manager of ReplicaSets. You give it the **Pod template** (which image, which settings) and a number of copies. It makes a ReplicaSet for that template. When you change the template, for example a new image, it makes a **new ReplicaSet** for the new version and moves the Pods over **step by step**, keeping the old ReplicaSet (with zero Pods) so that it can go back. You change one file, and the Deployment does the careful work.

### Real-life example

The manager of a restaurant chain who changes the menu card. The manager does not change every kitchen at once: one kitchen gets the new menu while the others keep serving the old one, and only when the new kitchen works well does the next one change. The old menu card is kept in a drawer, so if the new menu is a disaster, going back is one move. The kitchens are the Pods, the card is the template, and the manager is the Deployment.

### Real-world use case

The Deployment is the object most Kubernetes workloads use for web services and APIs, including the Accounts API. A pipeline ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)) changes the image in a Deployment and waits for the rollout. An on-call engineer scales it with one command during a load spike ([doc 13](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) automates this with the Horizontal Pod Autoscaler). "What happens when you update a Deployment?" is the most common Kubernetes interview question after "what is a Pod?".

### Technical deep dive

![Deployment, ReplicaSet and Pods](../diagrams/doc09_deploy_rs_pods.png)

**How to read this diagram:** the purple box at the top is the **Deployment** `accounts-api`; in this picture it already asks for image `1.1` with 2 replicas. It owns two ReplicaSets (the arrows marked `owns`). The grey one on the left is the **old** ReplicaSet (image 1.0): it has `replicas: 0`, so it has **no Pods any more**, but it is **kept** so that a rollback can use it. The amber one on the right is the **new** ReplicaSet (image 1.1) with `replicas: 2`, and it owns the two green Pods. The Pod names (`accounts-api-5f6-a`) and the label `pod-template-hash = 5f6` are examples: the hash is a short code of the Pod template, which keeps the Pods of different ReplicaSets apart. The bottom line is the rule in one sentence: you edit the Deployment, the Deployment makes a ReplicaSet for each Pod template, and the ReplicaSet keeps the Pods alive.

**1. The chain of ownership.** Deployment → ReplicaSet → Pod. Each object records its owner in `metadata.ownerReferences`, and Kubernetes removes the children when the owner is deleted (`kubectl delete deployment accounts-api` removes its ReplicaSets and Pods). This is why the Pod names look like `accounts-api-<hash>-<random>`: the ReplicaSet is named `<deployment name>-<hash of the template>` and each Pod adds a random suffix (the Kubernetes Deployments page, https://kubernetes.io/docs/concepts/workloads/controllers/deployment/, shows names like `nginx-deployment-75675f5897-7ci7o`). The Deployment's own `selector` must match the labels of its Pod template, and `spec.selector` cannot be changed after the Deployment is created in `apps/v1` (documented), so choose the label once and carefully. The Accounts API uses exactly **one** label for the selector, `app.kubernetes.io/name: accounts-api`, so that the Service of [doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) can select the same thing.

**2. What a rollout is triggered by.** The Deployments page says a rollout (a new ReplicaSet) happens **if and only if the Pod template (`.spec.template`) changes**, for example its labels or container image; other changes, such as scaling, do **not** trigger one. The program `template_change_sim.py` loads the real manifest and applies eight edits to a copy, comparing the template part before and after. It is a **TEACHING SIMULATION** of that one rule (the real controller compares a hash; this compares the parts directly), not a cluster:

```
 1  # TEACHING SIMULATION of one documented rule: a Deployment makes a new ReplicaSet (a rollout) if and only if spec.template changes.
 2  # it loads the real manifest, makes eight edits to a copy, and compares the "template" part of the copy with the original.
 3  # not a cluster, not kubernetes output: the real controller compares templates with a hash, this compares them directly.
 4  import copy, yaml
 5
 6  orig = yaml.safe_load(open("accounts-api-deployment.yaml"))
 7
 8  def edit(title, fn):
 9      new = copy.deepcopy(orig)
10      fn(new)
11      rollout = new["spec"]["template"] != orig["spec"]["template"]
12      print(f"{title:<62} -> {'NEW ReplicaSet (rollout)' if rollout else 'same ReplicaSet, no rollout'}")
13
14  print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
15  edit("kubectl scale: spec.replicas 2 -> 5",                          lambda d: d["spec"].__setitem__("replicas", 5))
16  edit("spec.strategy: maxSurge 1 -> 2",                               lambda d: d["spec"]["strategy"]["rollingUpdate"].__setitem__("maxSurge", 2))
17  edit("spec.revisionHistoryLimit 5 -> 10",                            lambda d: d["spec"].__setitem__("revisionHistoryLimit", 10))
18  edit("a label on the Deployment itself (metadata.labels)",          lambda d: d["metadata"]["labels"].__setitem__("team", "payments"))
19  edit("new image: accounts-api:1.0 -> accounts-api:1.1",              lambda d: d["spec"]["template"]["spec"]["containers"][0].__setitem__("image", "accounts-api:1.1"))
20  edit("memory limit 256Mi -> 512Mi",                                  lambda d: d["spec"]["template"]["spec"]["containers"][0]["resources"]["limits"].__setitem__("memory", "512Mi"))
21  edit("readiness probe period 5 -> 10",                               lambda d: d["spec"]["template"]["spec"]["containers"][0]["readinessProbe"].__setitem__("periodSeconds", 10))
22  edit("a label in the Pod template (spec.template.metadata.labels)", lambda d: d["spec"]["template"]["metadata"]["labels"].__setitem__("team", "payments"))
```

**What each part does:**

- Line 6: loads the real Deployment manifest of [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api).
- Lines 8 to 12: `edit` copies the manifest, applies one change and compares only `spec.template`.
- Lines 15 to 22: eight edits: three on the Deployment's own settings (15 to 17), one on its own labels (18), four inside the template (19 to 22).

```
TEACHING SIMULATION (python, not a cluster, not kubernetes output)

kubectl scale: spec.replicas 2 -> 5                            -> same ReplicaSet, no rollout
spec.strategy: maxSurge 1 -> 2                                 -> same ReplicaSet, no rollout
spec.revisionHistoryLimit 5 -> 10                              -> same ReplicaSet, no rollout
a label on the Deployment itself (metadata.labels)             -> same ReplicaSet, no rollout
new image: accounts-api:1.0 -> accounts-api:1.1                -> NEW ReplicaSet (rollout)
memory limit 256Mi -> 512Mi                                    -> NEW ReplicaSet (rollout)
readiness probe period 5 -> 10                                 -> NEW ReplicaSet (rollout)
a label in the Pod template (spec.template.metadata.labels)    -> NEW ReplicaSet (rollout)
```

**How to read this output (a simulation):**

- The first four lines are changes **outside** the template: `replicas`, the strategy, the history limit and the Deployment's own label. None creates a new ReplicaSet. Scaling only changes the number of Pods of the **current** ReplicaSet.
- The last four are inside the template: a new image, a new memory limit, a new probe period and a new Pod label. Each one creates a **new ReplicaSet and a rolling update**. Note the two that surprise beginners: changing only a **probe period** or a **limit** restarts every Pod, because to Kubernetes they are part of the Pod, and a Pod cannot be edited in place for those fields.
- The consequence for the pipeline of [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#9-pushing-to-artifactory-and-deploying-to-kubernetes): `kubectl set image` changes the template, so it rolls out; a manual `kubectl scale` does not, and a later `kubectl apply` of a file with `replicas: 2` sets the count back to 2 (a reason to leave `replicas` out of the file when an autoscaler owns the count, [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)).

**3. Creating and scaling: the commands, with a labelled documentation sample.** These are the commands (they need a cluster, so the outputs are samples). The first is the Kubernetes page's own example (https://kubernetes.io/docs/concepts/workloads/controllers/deployment/), whose `get deployments` output is quoted there in this layout (the numbers are the page's example):

```
$ kubectl apply -f accounts-api-deployment.yaml
deployment.apps/accounts-api created

$ kubectl get deployments -n accounts-dev
NAME           READY   UP-TO-DATE   AVAILABLE   AGE
accounts-api   2/2     2            2           18s

$ kubectl scale deployment/accounts-api --replicas=4 -n accounts-dev
deployment.apps/accounts-api scaled
```

**How to read this output:** this is a **sample, not run here**, from the layout in the page above, with the Accounts API's names. `deployment.apps/accounts-api created` is the answer of step 3 in [doc 08 section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod): the object was **stored**, nothing promises it runs. **READY `2/2`** is "ready Pods over wanted Pods". **UP-TO-DATE** is the number of Pods that already match the **current** template: during a rollout it is lower than READY. **AVAILABLE** is the number of Pods that have been ready long enough to count as available to users (`minReadySeconds`, default 0, so the same as ready). **AGE** is the time since creation. The `scale` command only changes `spec.replicas`; `kubectl apply` with a changed `replicas` in the file does the same.

**4. What a Deployment keeps track of.** Besides `replicas`, `selector` and `template`, `Deployment.spec` has `strategy` (how to replace Pods, [section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)), `revisionHistoryLimit` (how many old ReplicaSets to keep, default 10), `minReadySeconds`, `progressDeadlineSeconds` (how long a rollout may make no progress before it is reported as failed, default 600 seconds) and `paused`. These eight fields are exactly the list the real 1.34 schema printed in [doc 08 section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation). The `status` records the counts (`replicas`, `readyReplicas`, `updatedReplicas`, `availableReplicas`) and **conditions**: `Available` (minimum availability reached) and `Progressing` (a rollout is moving or finished with the new ReplicaSet available), as described on the Deployments page.

**5. Two rules the API server enforces, that a schema cannot show.** (a) The selector must match the template's labels. (b) A rolling update must be able to move: `maxSurge` and `maxUnavailable` cannot both be zero ([section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)). The offline validator `kubernetes-validate` reads only the **shape** of the file, so it passes both mistakes; `check_deployment.py` (a small reimplementation of the two rules) catches them. Both runs are in [section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api).

### Connecting back

The simple version said a Deployment makes a ReplicaSet per Pod template and moves the Pods over step by step, keeping the old one. The diagram draws exactly that: an old ReplicaSet with zero Pods kept in the drawer, a new one with two Pods. The simulation proves the rule that decides when a new one is made: only a change in the template. The restaurant manager holds: changing the number of kitchens (replicas) does not change the menu card, changing the card (the template) starts a careful, one-kitchen-at-a-time change, and the old card is kept in the drawer.
