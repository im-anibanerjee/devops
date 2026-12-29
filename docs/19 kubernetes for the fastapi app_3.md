# 19 — Kubernetes for the FastAPI app, part 3 of 6: dev and prod, and who may do what (RBAC)

Parts 1 and 2 ([part 1](19%20kubernetes%20for%20the%20fastapi%20app_1.md), [part 2](19%20kubernetes%20for%20the%20fastapi%20app_2.md)) built the manifest set of the Accounts API, its settings and its autoscaler. This part answers two questions that every team meets as soon as the app runs in a real cluster. First: the same app has to run twice, once for testing and once for real customers, so **what is the same and what must differ** between `accounts-dev` and `accounts-prod` ([section 5](#5-namespaces-for-dev-and-prod))? Second: the pipeline of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md), the developers and the app itself are three different kinds of caller, so **who may do what** ([section 6](#6-rbac-basics-roles-role-bindings-and-service-accounts))? The namespaces were introduced in [doc 10](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file); the RBAC objects are new in the series, and a small program that applies the documented rule to the real file is used to show the answers.

**Common questions about this part, and where each one is answered:**

- Why two namespaces, and what exactly differs between dev and prod? → [section 5](#5-namespaces-for-dev-and-prod)
- How do I apply the same files to dev and to prod? → [section 5](#5-namespaces-for-dev-and-prod)
- Is a namespace a security wall? → [section 5](#5-namespaces-for-dev-and-prod)
- What is a Role, a RoleBinding, a ServiceAccount and a ClusterRole? → [section 6](#6-rbac-basics-roles-role-bindings-and-service-accounts)
- What may the Jenkins deploy step do, and what may it not do? → [section 6](#6-rbac-basics-roles-role-bindings-and-service-accounts)
- Why can the developers see the Pods but not the Secrets? → [section 6](#6-rbac-basics-roles-role-bindings-and-service-accounts)
- Why does the RBAC file name `accounts-dev` inside it? → [section 6](#6-rbac-basics-roles-role-bindings-and-service-accounts)

---

## 5. Namespaces for dev and prod

### Simple version

A **namespace** is a separate room inside the same cluster. Two objects may have the same name in two rooms without clashing, and rules (who may enter, how much they may use) are given per room. The Accounts API gets two rooms: `accounts-dev`, where the pipeline tries every new version first and where a mistake costs nothing, and `accounts-prod`, where real customers are. The **same set of files** is used for both. Only a few numbers change: fewer and smaller Pods in dev, more and bigger ones in prod, a different web address, and real secrets that never live in the files.

### Real-life example

A restaurant with a practice kitchen and the real kitchen. The recipes (the manifests) are the same in both. In the practice kitchen there is one cook, small pots and play-money; in the real kitchen there are three cooks, big pots, a spare cook on call and a locked safe that only the owner fills. A recipe that works in the practice kitchen is the one you cook for customers, which is the whole point of having it.

### Real-world use case

The pipeline of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) deploys every build to `accounts-dev` first, runs a check, and only after a person clicks "approve" deploys the same image to `accounts-prod`. For that to be safe, the two namespaces must differ only in the values that **should** differ, and the difference must be visible in one place. With the plain files this is the `-n` flag; with the Helm chart ([section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)) it is one small values file per environment.

### Technical deep dive — the namespaces, one file for two rooms, and the list of differences

**1. The two namespaces** (`kubernetes/accounts-api/00-namespaces.yaml`), in full:

```
 1  # two namespaces: one per environment
 2  apiVersion: v1
 3  kind: Namespace
 4  metadata:
 5    name: accounts-dev
 6    labels:
 7      environment: dev
 8      app.kubernetes.io/part-of: accounts
 9  ---
10  apiVersion: v1
11  kind: Namespace
12  metadata:
13    name: accounts-prod
14    labels:
15      environment: prod
16      app.kubernetes.io/part-of: accounts
```

**What each line does:**

- Line 1: a comment. Lines 2 and 3: a `Namespace` of the core API group. Lines 4 and 5: the name `accounts-dev`. A namespace has no `namespace:` line of its own: it **is** the room.
- Lines 6 to 8: two labels, `environment: dev` (a label you can use in selectors, for example in a quota or a policy) and `app.kubernetes.io/part-of: accounts`, the series' common label.
- Line 9, `---`: a second object follows in the same file. Lines 10 to 16: the same for `accounts-prod`, with `environment: prod`.

**2. One set of files, two namespaces.** None of the other ten plain files has a `namespace:` line (the cross-check of [section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) proves it), so the namespace is chosen when the files are applied:

```
kubectl apply -f out/devops/kubernetes/accounts-api/00-namespaces.yaml
kubectl apply -n accounts-dev  -f out/devops/kubernetes/accounts-api/
kubectl apply -n accounts-prod -f out/devops/kubernetes/accounts-api/
```

**What each line does:** the first creates both rooms (this file is the only one that creates a namespace; applying it twice changes nothing). The second applies every file of the folder into `accounts-dev`: the `-n` flag fills in the room each object lives in. The third does the same into `accounts-prod`. Two things are **not** the same in prod when this plain way is used: the RBAC file names its namespace inside a subject ([section 6](#6-rbac-basics-roles-role-bindings-and-service-accounts), one `sed` command fixes it), and the values (replicas, sizes, host name) are the ones written in the files. The usual answer to the second point is a **values file per environment**, which is what Helm adds ([section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases)). These commands were **not run here** (there is no cluster); the files they apply were validated ([section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)).

**3. What differs between dev and prod, measured on the chart.** The chart of [section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) was rendered for both namespaces by my own renderer (**not Helm**), and a small program lists the differences. The program (`kubernetes/accounts-api/tools/env_table.py`), in full:

```
 1  # real check, no cluster: renders the chart for dev and prod (my own rendering, not Helm output) and prints what differs between accounts-dev and accounts-prod
 2  import sys, yaml, subprocess
 3  def load(env):
 4      text = subprocess.run([sys.executable, "tools/helm_render.py", "chart/accounts-api", "--namespace", f"accounts-{env}", "-f", f"chart/accounts-api/values-{env}.yaml",
 5                             "--set", "image.tag=44-1dcebe6"], capture_output=True, text=True, check=True).stdout
 6      return {(d["kind"], d["metadata"]["name"]): d for d in yaml.safe_load_all(text) if d}
 7  dev, prod = load("dev"), load("prod")
 8  def cpumem(r): return f"cpu {r['requests'].get('cpu')} / mem {r['requests'].get('memory')} (limits cpu {r['limits'].get('cpu', '-')}, mem {r['limits'].get('memory')})"
 9  rows = []
10  def get(env, kind, name, path, default="(object absent)"):
11      o = env.get((kind, name))
12      if o is None: return default
13      for p in path:
14          o = o.get(p) if isinstance(o, dict) else (o[p] if isinstance(p, int) else None)
15          if o is None: return "(not set)"
16      return o
17  a = ("Deployment", "accounts-api")
18  rows.append(("objects in the release", len(dev), len(prod)))
19  rows.append(("API replicas (spec.replicas)", get(dev, *a, ["spec", "replicas"]), get(prod, *a, ["spec", "replicas"])))
20  h = ("HorizontalPodAutoscaler", "accounts-api")
21  rows.append(("HPA min..max", "(object absent)" if h not in dev else f"{dev[h]['spec']['minReplicas']}..{dev[h]['spec']['maxReplicas']}", "(object absent)" if h not in prod else f"{prod[h]['spec']['minReplicas']}..{prod[h]['spec']['maxReplicas']}"))
22  c = lambda e: e[a]["spec"]["template"]["spec"]["containers"][0]["resources"]
23  rows.append(("API resources", cpumem(c(dev)), cpumem(c(prod))))
24  i = ("Ingress", "accounts-api")
25  rows.append(("Ingress host / TLS secret", f"{dev[i]['spec']['rules'][0]['host']} / {dev[i]['spec']['tls'][0]['secretName']}", f"{prod[i]['spec']['rules'][0]['host']} / {prod[i]['spec']['tls'][0]['secretName']}"))
26  p = ("PodDisruptionBudget", "accounts-api")
27  rows.append(("PodDisruptionBudget", "(object absent)" if p not in dev else dev[p]["spec"], "(object absent)" if p not in prod else f"minAvailable {prod[p]['spec']['minAvailable']}"))
28  rows.append(("Secrets made by the chart", sorted(n for (k, n) in dev if k == "Secret") or "none", sorted(n for (k, n) in prod if k == "Secret") or "none (created outside Helm)"))
29  s = ("StatefulSet", "accounts-db")
30  rows.append(("database disk (claim size)", dev[s]["spec"]["volumeClaimTemplates"][0]["spec"]["resources"]["requests"]["storage"], prod[s]["spec"]["volumeClaimTemplates"][0]["spec"]["resources"]["requests"]["storage"]))
31  rb = ("RoleBinding", "jenkins-deployer-is-deployer")
32  rows.append(("RoleBinding subject namespace", dev[rb]["subjects"][0]["namespace"], prod[rb]["subjects"][0]["namespace"]))
33  print(f"{'what':32} {'accounts-dev':58} accounts-prod")
34  for w, x, y in rows: print(f"{w:32} {str(x):58} {y}")
```

**What each part does:**

- Line 1: the purpose and the label: it renders the chart twice (it calls the renderer of [section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)) and compares objects. Line 2 imports `yaml` and `subprocess`.
- Lines 3 to 7: `load(env)` runs the renderer for one environment with its values file and the image tag `44-1dcebe6`, and returns a dictionary from `(kind, name)` to the object. Line 7 loads dev and prod.
- Lines 8 to 17: small helpers: `cpumem` formats requests and limits; `get` walks a path through an object and says `(object absent)` when the whole object does not exist in that environment and `(not set)` when a field is missing.
- Lines 18 to 32: one row per thing to compare: the number of objects, the Deployment's `replicas`, the HPA range, the API's resources, the Ingress host and TLS Secret, the disruption budget, the Secrets the chart creates, the database disk and the namespace written in the RoleBinding subject. Lines 33 and 34 print the table.

```
$ python3 tools/env_table.py
what                             accounts-dev                                               accounts-prod
objects in the release           16                                                         15
API replicas (spec.replicas)     1                                                          (not set)
HPA min..max                     (object absent)                                            3..10
API resources                    cpu 50m / mem 128Mi (limits cpu 500m, mem 256Mi)           cpu 250m / mem 256Mi (limits cpu 1, mem 512Mi)
Ingress host / TLS secret        accounts-dev.example.test / accounts-dev-tls               accounts.example.test / accounts-tls
PodDisruptionBudget              (object absent)                                            minAvailable 2
Secrets made by the chart        ['accounts-api-secrets', 'accounts-db-credentials', 'artifactory-pull'] none (created outside Helm)
database disk (claim size)       1Gi                                                        10Gi
RoleBinding subject namespace    accounts-dev                                               accounts-prod
```

**How to read this output.** One row per setting, dev on the left and prod on the right. **Objects in the release:** the default values give 17 objects ([section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line)); dev has 16 because it drops the HPA, prod has 15 because it drops the three Secrets and adds a PodDisruptionBudget. **API replicas:** dev says `1`; prod says `(not set)` on purpose, because with an HPA the number is the autoscaler's ([section 4](19%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)); the HPA range in prod is 3 to 10 against the 2 to 6 of the default values. **Resources:** dev asks for half the CPU (`50m`), prod five times as much as dev (`250m`) and twice the memory limit, with a CPU limit of one core. **Ingress:** a different host and a different TLS Secret name per environment, so the two certificates are separate. **PodDisruptionBudget:** only prod has `minAvailable: 2`, a promise to the cluster's operators that a maintenance drain never takes more than one of three Pods at a time (a budget as large as the replica count would block every drain, so it is set one lower than the smallest number of Pods). **Secrets made by the chart:** dev creates the three made-up Secrets for convenience; prod creates **none**, because in production the real values come from a secret manager ([section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). **Database disk:** 1 Gi against 10 Gi. **RoleBinding subject namespace:** the chart fills it from the release's namespace. Nothing here was measured on a cluster: it is a comparison of two sets of files.

**4. What is *not* different, on purpose.** The names of the objects, the labels, the probes, the security settings, the image **repository** and the app's settings other than secrets are the same in both rooms. A bug that shows only in prod because the two were configured differently is the bug that was never tested. The image **tag** is also the same: the pipeline promotes **the exact image that passed in dev** ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)); it does not build a new one for prod.

**5. A namespace is a naming and permission boundary, not a wall.** Pods of `accounts-dev` can still send network traffic to Pods of `accounts-prod` unless a **NetworkPolicy** forbids it ([doc 14 section 9](14%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)); the policies of [doc 14](14%20services%20and%20ingress_1.md) are per namespace and have to be applied in each. They select the controller's namespace by name; the class `nginx` and the namespace `ingress-nginx` in those files are **whatever controller your cluster runs** (the community `ingress-nginx` controller was retired in 2026, so Traefik, HAProxy, a cloud controller or the Gateway API are common; [doc 14 section 7](14%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls) says so). Real clusters often add a **ResourceQuota** (a cap on the total CPU, memory and number of objects a namespace may use, so that a mistake in dev cannot starve prod) and a **LimitRange** (defaults and bounds for containers that name none). They are not in the 17 objects of this doc; [doc 12 section 8](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) explains the limits they build on. Finally, many teams put prod in a **separate cluster** and not only a separate namespace, because the strongest isolation is a cluster the dev credentials simply do not reach; the namespace split shown here is the cheap version of the same idea.

### Connecting back

The simple version said two rooms, one set of recipes, a few numbers that change. The namespace file is the two rooms; the three `kubectl apply` lines are one recipe book carried into both; the table of differences is the list of what is cooked on a different scale (one Pod or three, 1 Gi or 10 Gi) and what is locked away (the Secrets). The practice kitchen only helps because the recipe is the same: the table shows the differences are values, never structure.

---

## 6. RBAC basics: roles, role bindings and service accounts

### Simple version

**RBAC** (role-based access control) is how Kubernetes decides **who may do what**. Three small objects make a rule. A **Role** is a list of things that may be done ("read Pods, change Deployments"). A **subject** is a person, a group or a robot account (a **ServiceAccount**). A **RoleBinding** says "this subject gets that role, in this namespace". There is no "deny" rule: whatever no rule allows is refused. The Accounts API has three kinds of caller: the Jenkins deploy step (may change the Deployment, nothing else), the developers (may look, not change), and the app itself (may do nothing in Kubernetes at all, because it never talks to it).

### Real-life example

Keys in an office building. The cleaner's key opens the offices on the second floor only. The manager's key opens the offices and the archive. A visitor has a badge that opens the lobby. Nobody carries a key that says "everything except the safe": each key lists what it opens, and a door with no key listed stays shut. The RoleBinding is the note in the key register: "this person, this key, this floor".

### Real-world use case

The Jenkins job of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) runs `kubectl set image`, `kubectl rollout status` and `kubectl rollout undo` against `accounts-dev`. If it used a cluster administrator's credentials, a stolen Jenkins token or a typo in a script could delete the database or read every Secret. With the Role of this section the same token can only patch the Deployment and read what it needs to watch the rollout: it cannot read `accounts-api-secrets`, cannot touch `accounts-prod` and cannot delete a Deployment. The damage a mistake can do is the size of the Role.

### Technical deep dive — the file, the rule, a program that applies it, and the limits

![RBAC for the Accounts API: who, may do what, where](../diagrams/doc19_rbac.png)

**How to read this diagram:** inside the dashed box, the namespace `accounts-dev`, two rows of three boxes read left to right as **who, the binding, what**. Top row: the blue ServiceAccount `jenkins-deployer` is tied by the purple RoleBinding `jenkins-deployer-is-deployer` to the green Role `deployer` (patch Deployments; read ReplicaSets, Pods, logs; create and delete Jobs). Second row: the blue Group `accounts-developers` is tied by the RoleBinding `developers-can-view` to the green built-in ClusterRole `view` (read most objects, not Secrets). The grey ServiceAccount `accounts-api` at the bottom has **no binding**: the app may do nothing in the Kubernetes API. On the right, the red box says that `accounts-prod` needs its own binding, because a binding never crosses a namespace, and the amber box lists four answers that the program below prints. The line at the bottom is the principle: no match means no.

**1. The file** (`kubernetes/accounts-api/40-rbac.yaml`), in full:

```
 1  # who may do what inside ONE namespace. a ServiceAccount subject must name its namespace, so the file says accounts-dev
 2  # for prod: sed 's/accounts-dev/accounts-prod/' 40-rbac.yaml | kubectl apply -n accounts-prod -f -   (the Helm chart does this with a template)
 3  apiVersion: v1
 4  kind: ServiceAccount
 5  metadata:
 6    name: accounts-api
 7    labels:
 8      app.kubernetes.io/name: accounts-api
 9      app.kubernetes.io/part-of: accounts
10  automountServiceAccountToken: false
11  ---
12  # the identity of the Jenkins deploy step (doc 24): it gets a token, so no automount switch here
13  apiVersion: v1
14  kind: ServiceAccount
15  metadata:
16    name: jenkins-deployer
17    labels:
18      app.kubernetes.io/name: jenkins-deployer
19      app.kubernetes.io/part-of: accounts
20  ---
21  apiVersion: rbac.authorization.k8s.io/v1
22  kind: Role
23  metadata:
24    name: deployer
25    labels:
26      app.kubernetes.io/part-of: accounts
27  rules:
28    - apiGroups: ["apps"]
29      resources: ["deployments"]
30      verbs: ["get", "list", "watch", "patch"]
31    - apiGroups: ["apps"]
32      resources: ["replicasets"]
33      verbs: ["get", "list", "watch"]
34    - apiGroups: [""]
35      resources: ["pods", "pods/log", "events"]
36      verbs: ["get", "list", "watch"]
37    - apiGroups: ["batch"]
38      resources: ["jobs"]
39      verbs: ["get", "list", "watch", "create", "delete"]
40  ---
41  apiVersion: rbac.authorization.k8s.io/v1
42  kind: RoleBinding
43  metadata:
44    name: jenkins-deployer-is-deployer
45    labels:
46      app.kubernetes.io/part-of: accounts
47  subjects:
48    - kind: ServiceAccount
49      name: jenkins-deployer
50      namespace: accounts-dev
51  roleRef:
52    apiGroup: rbac.authorization.k8s.io
53    kind: Role
54    name: deployer
55  ---
56  # developers read, they do not change: the ClusterRole view that Kubernetes ships with, bound inside this namespace only
57  apiVersion: rbac.authorization.k8s.io/v1
58  kind: RoleBinding
59  metadata:
60    name: developers-can-view
61    labels:
62      app.kubernetes.io/part-of: accounts
63  subjects:
64    - kind: Group
65      name: accounts-developers
66      apiGroup: rbac.authorization.k8s.io
67  roleRef:
68    apiGroup: rbac.authorization.k8s.io
69    kind: ClusterRole
70    name: view
```

**What each part does:**

- Lines 1 and 2: comments. **A ServiceAccount subject in a binding must name its namespace**, so this one file says `accounts-dev` inside; for prod one `sed` command changes the word (line 2 shows it), and the Helm chart does it with the release's namespace ([section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)).
- Lines 3 to 10: the ServiceAccount `accounts-api`, the identity the API Pods run as ([section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), `serviceAccountName`). `automountServiceAccountToken: false` means Kubernetes does **not** put a Kubernetes API token inside the container: the app never calls the Kubernetes API, so a token would only be something for an attacker to steal.
- Lines 12 to 19: the ServiceAccount `jenkins-deployer`, the identity of the deploy step (the token for it is created by the cluster operator and stored in Jenkins as a credential, [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)). Here the token is wanted, so there is no automount switch.
- Lines 21 to 39: the **Role** `deployer`, a list of **rules**. Each rule names an **API group** (`apps`, `batch`, or `""` for the core group), the **resources** and the **verbs**. Lines 28 to 30: Deployments may be read and **patched** (`kubectl set image` and `rollout undo` are patches); there is no `delete`, no `create`, no `update`. Lines 31 to 33: ReplicaSets may be read, which `rollout undo` and `rollout status` need. Lines 34 to 36: Pods, their logs and events may be read, to print what went wrong ([doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs)). Lines 37 to 39: Jobs may be read, created and deleted, because the schema Job of [section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) is replaced before a new version.
- Lines 41 to 54: the **RoleBinding** `jenkins-deployer-is-deployer`: subject kind `ServiceAccount`, name `jenkins-deployer`, namespace `accounts-dev`; `roleRef` points at the Role `deployer` of the same namespace. A `roleRef` cannot be changed after creation: to change which role a binding points at you delete and recreate it.
- Lines 56 to 70: the second binding gives the **Group** `accounts-developers` the built-in **ClusterRole** `view`. A ClusterRole is a role defined for the whole cluster; **bound with a RoleBinding it applies only inside this namespace**, which is the cheap way to reuse a standard role. Who is in the group comes from the cluster's login system, not from Kubernetes objects.

**2. `view` is read-only and does not include Secrets.** The Kubernetes documentation lists `admin`, `edit` and `view` as the roles meant to be granted inside a namespace with a RoleBinding, and its page on the default roles says `view` allows read access to most objects ( https://kubernetes.io/docs/reference/access-authn-authz/rbac/ , read in a search excerpt, the page body was not fetched). The Helm documentation states plainly that `view` does not grant read access to Secrets "due to escalation concerns" ( https://helm.sh/docs/v3/topics/rbac/ ): if reading Secrets were allowed, anyone with `view` could read a token that belongs to a stronger account and become that account. That is why the developers of this file can look at Pods and logs but not at `accounts-api-secrets`.

**3. The rule, applied to the real file by a program.** There is no cluster, so `kubectl auth can-i` cannot be run. The documented rule is simple enough to write in forty lines, and the program reads the **real** `40-rbac.yaml`. It is a **TEACHING SIMULATION, not a cluster, not `kubectl auth can-i`, and not the real authorizer**. In full (`kubernetes/accounts-api/tools/rbac_sim.py`):

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output: not kubectl auth can-i and not the real authorizer.
 2  # it applies the documented RBAC rule to the real file 40-rbac.yaml: a request is allowed when some binding that
 3  # covers the subject, in this namespace, points at a role with a rule that matches the apiGroup, resource and verb.
 4  # there are no deny rules: no match means no.
 5  # usage: python3 rbac_sim.py 40-rbac.yaml NAMESPACE_WHERE_APPLIED
 6  import sys, yaml
 7  path, ns_applied = sys.argv[1], sys.argv[2]
 8  docs = [d for d in yaml.safe_load_all(open(path)) if d]
 9  roles = {(d["kind"], d["metadata"]["name"]): d["rules"] for d in docs if d["kind"] in ("Role", "ClusterRole")}
10  # the ClusterRole view is built into Kubernetes and is not in the file: this is a SIMPLIFIED excerpt written for the teaching, not the real rule list.
11  # what matters here: it reads most namespaced objects and it does NOT contain secrets.
12  roles[("ClusterRole", "view")] = [{"apiGroups": ["", "apps", "batch", "autoscaling", "networking.k8s.io"],
13      "resources": ["pods", "pods/log", "services", "configmaps", "endpoints", "events", "deployments", "replicasets", "statefulsets", "jobs", "horizontalpodautoscalers", "ingresses"],
14      "verbs": ["get", "list", "watch"]}]
15  bindings = [d for d in docs if d["kind"] == "RoleBinding"]
16
17  def who_matches(subject, user, groups, sa):
18      if subject["kind"] == "ServiceAccount": return sa == (subject["namespace"], subject["name"])
19      if subject["kind"] == "Group": return subject["name"] in groups
20      return subject["name"] == user
21
22  def can_i(user, groups, sa, verb, group, resource, ns):
23      for b in bindings:
24          if ns != ns_applied: continue                       # a RoleBinding only works in its own namespace
25          if not any(who_matches(s, user, groups, sa) for s in b["subjects"]): continue
26          for rule in roles[(b["roleRef"]["kind"], b["roleRef"]["name"])]:
27              if verb in rule["verbs"] and group in rule["apiGroups"] and resource in rule["resources"]:
28                  return True, f"RoleBinding {b['metadata']['name']} -> {b['roleRef']['kind']} {b['roleRef']['name']}"
29      return False, "no binding gives it"
30
31  who = {"jenkins-deployer": ("system:serviceaccount:accounts-dev:jenkins-deployer", [], ("accounts-dev", "jenkins-deployer")),
32         "accounts-api (the app)": ("system:serviceaccount:accounts-dev:accounts-api", [], ("accounts-dev", "accounts-api")),
33         "a developer in group accounts-developers": ("ani", ["accounts-developers"], None),
34         "somebody with no binding": ("guest", [], None)}
35  asks = [("patch", "apps", "deployments", ns_applied), ("update", "apps", "deployments", ns_applied), ("delete", "apps", "deployments", ns_applied),
36          ("get", "", "pods", ns_applied), ("get", "", "secrets", ns_applied), ("create", "batch", "jobs", ns_applied),
37          ("patch", "apps", "deployments", "accounts-prod"), ("list", "", "pods", "accounts-prod")]
38  print(f"{path} applied in namespace {ns_applied}")
39  for name, (user, groups, sa) in who.items():
40      print(f"\n{name}   (user {user})")
41      for verb, grp, res, ns in asks:
42          ok, why = can_i(user, groups, sa, verb, grp, res, ns)
43          print(f"  can-i {verb:6} {(grp + '/' if grp else '') + res:20} -n {ns:14} -> {'yes' if ok else 'no ':3}  {why}")
```

**What each part does:**

- Lines 1 to 5: the label and the rule it applies: a request is allowed when a binding that covers the subject, in this namespace, points at a role with a rule matching the API group, resource and verb; no match means no. Line 6: imports. Lines 7 and 8: the file and the namespace it is applied in, then all objects.
- Line 9: collects every Role and ClusterRole **of the file** by `(kind, name)`. Lines 10 to 14: the ClusterRole `view` is built into Kubernetes and is **not** in the file, so the program uses **a short excerpt written for teaching** (the main readable resources, three read verbs, no Secrets). It is not the real rule list of `view`, and the doc does not claim it is; what matters for the lesson (it reads most things and does not contain Secrets) is the documented part of point 2.
- Line 15: the RoleBindings. Lines 17 to 20, `who_matches`: a ServiceAccount subject matches by namespace and name, a Group subject by membership, a User subject by name.
- Lines 22 to 29, `can_i`: for each binding, skip it when the request is for another namespace than the one the file was applied in (line 24: a RoleBinding only works in its own namespace), skip it when no subject matches, then look through the role's rules for the verb, group and resource; on a match return yes and the names of the binding and the role; otherwise "no binding gives it".
- Lines 31 to 37: four callers (the two ServiceAccounts, a developer in the group, somebody with nothing) and eight questions. Lines 38 to 43: print every answer.

```
$ python3 tools/rbac_sim.py 40-rbac.yaml accounts-dev
40-rbac.yaml applied in namespace accounts-dev

jenkins-deployer   (user system:serviceaccount:accounts-dev:jenkins-deployer)
  can-i patch  apps/deployments     -n accounts-dev   -> yes  RoleBinding jenkins-deployer-is-deployer -> Role deployer
  can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i get    pods                 -n accounts-dev   -> yes  RoleBinding jenkins-deployer-is-deployer -> Role deployer
  can-i get    secrets              -n accounts-dev   -> no   no binding gives it
  can-i create batch/jobs           -n accounts-dev   -> yes  RoleBinding jenkins-deployer-is-deployer -> Role deployer
  can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
  can-i list   pods                 -n accounts-prod  -> no   no binding gives it

accounts-api (the app)   (user system:serviceaccount:accounts-dev:accounts-api)
  can-i patch  apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i get    pods                 -n accounts-dev   -> no   no binding gives it
  can-i get    secrets              -n accounts-dev   -> no   no binding gives it
  can-i create batch/jobs           -n accounts-dev   -> no   no binding gives it
  can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
  can-i list   pods                 -n accounts-prod  -> no   no binding gives it

a developer in group accounts-developers   (user ani)
  can-i patch  apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i get    pods                 -n accounts-dev   -> yes  RoleBinding developers-can-view -> ClusterRole view
  can-i get    secrets              -n accounts-dev   -> no   no binding gives it
  can-i create batch/jobs           -n accounts-dev   -> no   no binding gives it
  can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
  can-i list   pods                 -n accounts-prod  -> no   no binding gives it

somebody with no binding   (user guest)
  can-i patch  apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i update apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i delete apps/deployments     -n accounts-dev   -> no   no binding gives it
  can-i get    pods                 -n accounts-dev   -> no   no binding gives it
  can-i get    secrets              -n accounts-dev   -> no   no binding gives it
  can-i create batch/jobs           -n accounts-dev   -> no   no binding gives it
  can-i patch  apps/deployments     -n accounts-prod  -> no   no binding gives it
  can-i list   pods                 -n accounts-prod  -> no   no binding gives it
```

**How to read this output.** Each block is one caller; each line is one question in the form `can-i VERB RESOURCE -n NAMESPACE -> yes or no`, with the binding and role that allowed it. **jenkins-deployer:** may `patch` Deployments in `accounts-dev` (the deploy step), may `get` Pods and `create` Jobs, but may **not** `update` or `delete` a Deployment, may **not** `get` Secrets and may do **nothing** in `accounts-prod`: the binding is in `accounts-dev` only. **The app (`accounts-api`):** `no` to everything, as intended. **A developer in `accounts-developers`:** may `get` Pods (through the `view` excerpt), nothing else of the eight, in particular not `get secrets`. **Somebody with no binding:** `no` to everything, which is what "no match means no" means. The rows to remember are `patch Deployments -> yes` and `get secrets -> no` for Jenkins: it can roll a version out and back, and it cannot read the passwords.

**4. What the cluster prints.** With a cluster, the same questions are asked with `kubectl auth can-i`, and an administrator may ask on behalf of another identity:

```
kubectl auth can-i patch deployments -n accounts-dev --as system:serviceaccount:accounts-dev:jenkins-deployer
kubectl auth can-i get secrets       -n accounts-dev --as system:serviceaccount:accounts-dev:jenkins-deployer
kubectl auth can-i --list            -n accounts-dev --as system:serviceaccount:accounts-dev:jenkins-deployer
```

**What each line does:** each command asks the API server, not the files. `--as` pretends to be another identity for that one command (the person running it needs the right to impersonate). The name `system:serviceaccount:NAMESPACE:NAME` is how Kubernetes spells a ServiceAccount as a user. The answers are `yes` or `no` ([doc 18 section 2](18%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means) shows the documented sample of a `yes` and a `no` in two namespaces); the third command prints every rule that applies. These were **not run here**; the program above gives the answers that the file implies, and a real cluster is the only judge, for example because a cluster may add other bindings (an administrator's) that the file does not know.

**5. What this Role cannot do, and what to widen.** The Role is made for the `kubectl` deploy path of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes). **A Helm deploy needs more.** Helm 3 records each release as a Secret in the release's namespace (the Helm documentation, https://helm.sh/docs/topics/advanced/ , says release information is stored in Secrets in that namespace by default), and `helm upgrade` creates and updates every kind of object in the chart, so a deploy account for Helm needs create, update and delete on all of them **and** access to those release Secrets. It is a reasonable decision to give the Helm path a different, wider Role in dev and none at all in prod (where a person with the right to approve runs it), and the file does not hide that choice: it gives `deployer` only what `set image`, `rollout status`, `rollout undo` and the schema Job need.

Three traps. **A ServiceAccount token is a password.** Anyone who can read the Jenkins credential can act as `jenkins-deployer` until the token is revoked; give it only the Role above and rotate it. **Do not bind `cluster-admin`** to make an error disappear: read the message `forbidden: User "..." cannot patch resource "deployments"` and add the one verb it names. **Check the namespace of the subject.** Whether a cluster accepts a RoleBinding subject without it was not proven here ([section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) shows the schema check does not catch it), so the file always writes it.

### Connecting back

The simple version said a role lists what may be done, a binding gives it to a subject in a namespace, and no match means no. The file has exactly those three kinds of object; the diagram draws the two chains; the program applies the rule to the real file and shows the two answers that matter for the app: Jenkins may patch the Deployment and may not read the Secrets, and the app itself may do nothing. The office keys hold: each key opens what it lists on one floor, and a visitor with no key stays in the lobby.
