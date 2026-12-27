# 08 — Kubernetes fundamentals and architecture, part 4 of 5: namespaces, kubeconfig, and reading the API

[Part 3](08%20kubernetes%20fundamentals_3.md) covered the objects and the labels that group them. This part covers **where** an object lives and **where your commands go**: namespaces, the kubeconfig file with its contexts, and then the tools that tell you what the API contains and whether a manifest is valid (`api-resources`, `explain`, and the offline schema validator that checked every manifest of this series).

The proofs are real wherever no cluster is needed: the real kubeconfig loader, the real schemas of Kubernetes 1.34 and 1.37 through `kubernetes-validate`, a small `explain` tool that reads the same schema. The outputs of `kubectl` itself (`config get-contexts`, `api-resources`, `explain`) cannot be produced here, so they are labelled documentation samples.

This is part 4 of 5. It covers [section 8](#8-namespaces-contexts-and-the-kubeconfig-file) and [section 9](#9-reading-the-api-api-resources-explain-and-schema-validation). Doc 12 uses both: [doc 12 section 3](12%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to) (which cluster am I on?) builds on the contexts here, and its troubleshooting starts from the habit of reading what the API says.

**Common questions about this part, and where each one is answered:**

- What is a namespace and what does it isolate (and not)? → [section 8](#8-namespaces-contexts-and-the-kubeconfig-file)
- What is a kubeconfig file, a context, and how do I avoid running a command on the wrong cluster? → [section 8](#8-namespaces-contexts-and-the-kubeconfig-file)
- How do I list the kinds of objects a cluster knows, and which are namespaced? → [section 9](#9-reading-the-api-api-resources-explain-and-schema-validation)
- How do I find out which fields an object has and what they mean (`kubectl explain`)? → [section 9](#9-reading-the-api-api-resources-explain-and-schema-validation)
- How can I check a manifest before I have a cluster, and what can the check not see? → [section 9](#9-reading-the-api-api-resources-explain-and-schema-validation)

---

## 8. Namespaces, contexts and the kubeconfig file

### Simple version

A **namespace** is a named room inside a cluster. Objects live in a room, and a name only has to be unique inside its room, so the same Deployment name `accounts-api` can exist in a `dev` room and a `prod` room without clashing. A **kubeconfig** file is the list of clusters you can reach and the credentials for each, and a **context** is one saved choice from that list: "this cluster, as this user, in this room". Every `kubectl` command goes to the **current context**, so knowing which one that is matters a lot.

### Real-life example

An office building with one floor per team. Floor 2 and floor 3 both have a "meeting room 1", and nobody is confused, because the floor is part of the address. Your visitor badge (the credentials) works for some buildings, and the receptionist's list (kubeconfig) says: "visiting the London building, as guest, floor 2" (a context). Sending a parcel to "meeting room 1" without checking which building you are standing in is how it ends up in the wrong place.

### Real-world use case

The series uses two namespaces, `accounts-dev` and `accounts-prod`: the same manifests apply to both ([doc 13](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)), and the pipeline deploys to dev first and prod after approval ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#11-the-full-jenkinsfile-line-by-line)). On a shared company cluster, namespaces are also how teams are given their own space, quota and permissions. And the most expensive mistake of a beginner is running `kubectl delete` while the current context points at production: the habit of checking `kubectl config current-context` first is worth building on day one.

### Technical deep dive

![Namespaces inside one cluster](../diagrams/doc08_namespaces.png)

**How to read this diagram:** the large grey box is one **cluster**. Inside it three **namespaces**: `accounts-dev` (green) and `accounts-prod` (blue) each contain a Deployment `accounts-api`, a Service `accounts-api` and a ConfigMap; they use the same names and do not clash. The third, `kube-system` (amber), holds the cluster's own parts (CoreDNS, kube-proxy). The line below the grey box says that **nodes, namespaces and persistent volumes** are cluster-wide: they belong to no namespace.

**1. What a namespace is for.** Four things: **names** (unique per namespace and kind), **permissions** (RBAC rules can be given for one namespace, [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)), **quotas** (a limit on the total CPU, memory or object count of a namespace) and **grouping** (`kubectl get all -n accounts-dev`). What a namespace does **not** do by default is isolate the **network**: a Pod in `accounts-dev` can reach a Pod in `accounts-prod` unless a NetworkPolicy forbids it ([doc 10](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)). A namespace is a name scope, not a wall.

**2. The namespaces a new cluster has.** `default` (where objects go if you say nothing), `kube-system` (the cluster's own components), `kube-public` (readable by everyone, rarely used) and `kube-node-lease` (heartbeat objects of the nodes). Do not put your own objects in `kube-system`; do not live in `default` for real work.

**3. The Namespace of the Accounts API.**

```
1  apiVersion: v1
2  kind: Namespace
3  metadata:
4    name: accounts-dev
5    labels:
6      app.kubernetes.io/part-of: accounts
7      environment: dev
```

**What each line does:** line 1 and 2: core group, kind `Namespace`. Line 4: the name, which is also what other objects write in their `metadata.namespace`. Lines 5 to 7: labels, which can be used to select namespaces (a NetworkPolicy can say "allow traffic from namespaces labelled ...", [doc 10](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)). A Namespace has no `spec` worth writing. Its manifest was checked with `kubernetes-validate` ([section 9](#9-reading-the-api-api-resources-explain-and-schema-validation)). `accounts-prod` is the same file with `environment: prod`; doc 13 holds both ([doc 13](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)).

**4. Which kinds are namespaced.** Pods, Deployments, Services, ConfigMaps, Secrets, PersistentVolumeClaims, Roles and Ingresses live in a namespace. Nodes, Namespaces, PersistentVolumes, StorageClasses and ClusterRoles do not. The command `kubectl api-resources --namespaced=true` lists them ([section 9](#9-reading-the-api-api-resources-explain-and-schema-validation)). You choose a namespace for a command with `-n NAME` (or `--namespace`), or by writing `metadata.namespace` in the file. If both disagree, `kubectl` refuses.

**5. Names inside the cluster include the namespace.** A Service named `accounts-api` in `accounts-dev` gets the DNS name `accounts-api.accounts-dev.svc.cluster.local`; from a Pod in the same namespace the short name `accounts-api` is enough ([doc 10](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). That is how the app reaches its database as `accounts-db`.

**6. The kubeconfig file.** `kubectl` reads a file, by default `~/.kube/config` (on Windows `C:\Users\<you>\.kube\config`), or the file(s) listed in the `KUBECONFIG` environment variable. It has three lists and a pointer. The file below is a **made-up** example with two clusters, with no real credential in it.

```
 1  apiVersion: v1
 2  kind: Config
 3  current-context: kind-learn
 4  clusters:
 5    - name: kind-learn
 6      cluster:
 7        server: https://127.0.0.1:6443
 8        certificate-authority-data: AAAA-made-up-not-a-real-certificate
 9    - name: company-prod
10      cluster:
11        server: https://k8s.prod.example.com:6443
12        certificate-authority-data: AAAA-made-up-not-a-real-certificate
13  users:
14    - name: kind-learn
15      user:
16        client-certificate-data: AAAA-made-up
17        client-key-data: AAAA-made-up
18    - name: ani-at-company
19      user:
20        token: made-up-token-not-real
21  contexts:
22    - name: kind-learn
23      context:
24        cluster: kind-learn
25        user: kind-learn
26        namespace: accounts-dev
27    - name: company-prod
28      context:
29        cluster: company-prod
30        user: ani-at-company
31        namespace: accounts-prod
```

**What each part does:**

- Lines 1 and 2: the file is itself an object-like document of kind `Config`.
- Line 3, `current-context: kind-learn`: the **pointer**. Every command goes to this context unless told otherwise (`--context NAME`).
- Lines 4 to 12, `clusters`: each has a `name` and where to reach it: the API server address (`server`) and the certificate authority that signed its certificate (`certificate-authority-data`, here a made-up value). `127.0.0.1:6443` is a local cluster; `k8s.prod.example.com:6443` is a made-up company cluster.
- Lines 13 to 20, `users`: how to prove who you are: a client certificate and key for the local one, a token for the company one (all made up). **These are credentials in a real file**.
- Lines 21 to 31, `contexts`: each one **names a cluster, a user and a default namespace**. `kind-learn` means "the cluster `kind-learn`, as the user `kind-learn`, namespace `accounts-dev`". `company-prod` means the company cluster, as `ani-at-company`, namespace `accounts-prod`.

The diagram of this file:

![kubeconfig: clusters, users, contexts and the current context](../diagrams/doc08_kubeconfig.png)

**How to read this diagram:** on the left, the two lists that feed a context: **clusters** (blue: where) and **users** (amber: who). In the middle, **contexts** (purple): two entries, each pairing one cluster, one user and one namespace. On the right, **current-context** (green) points at one entry (`kind-learn`), and the arrow says "kubectl uses this". The note under it says `kubectl config use-context` moves the pointer. The line at the bottom gives the file location and the warning: it holds credentials and must never be committed to Git.

**7. Reading the file with the real loader.** The Python client uses the same file format and the same loader rules as `kubectl`. It was pointed at the sample:

```
1  # reads the made-up kubeconfig file with the official python client's own loader (the same file format kubectl uses)
2  from kubernetes import config
3  contexts, active = config.list_kube_config_contexts(config_file="kubeconfig-sample.yaml")
4  print("contexts found:")
5  for c in contexts:
6      mark = "*" if c["name"] == active["name"] else " "
7      print(f"  {mark} name={c['name']:14} cluster={c['context']['cluster']:14} user={c['context']['user']:15} namespace={c['context'].get('namespace')}")
8  print("current context:", active["name"])
```

**What each part does:** line 3 asks the loader for the list of contexts and the active one from the file. Lines 5 to 7 print each, marking the active one with `*`. Line 8 prints the current context.

```
contexts found:
  * name=kind-learn     cluster=kind-learn     user=kind-learn      namespace=accounts-dev
    name=company-prod   cluster=company-prod   user=ani-at-company  namespace=accounts-prod
current context: kind-learn
```

**How to read this output:** two contexts were found. The line with `*` is the active one: `kind-learn`, with cluster `kind-learn`, user `kind-learn` and namespace `accounts-dev`. The other, `company-prod`, uses a different cluster, a different user and the namespace `accounts-prod`. A command run now with no `--context` goes to the first.

**8. The `kubectl config` commands, as a labelled sample.** The commands that read and move the pointer. The sample below is **not** output from this machine: no `kubectl` exists here. It is written from the documented layout of `kubectl config get-contexts` ([the reference page](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_config/kubectl_config_get-contexts/)), with the rows taken from the sample file above.

```
sample from the kubectl reference (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_config/kubectl_config_get-contexts/), not run here; the column layout is documented, the row content is taken from kubeconfig-sample.yaml
$ kubectl config get-contexts
CURRENT   NAME           CLUSTER        AUTHINFO         NAMESPACE
*         kind-learn     kind-learn     kind-learn       accounts-dev
          company-prod   company-prod   ani-at-company   accounts-prod

$ kubectl config current-context
kind-learn

$ kubectl config use-context company-prod
Switched to context "company-prod".
```

**How to read this output:** the `*` in the `CURRENT` column marks the context in use. `NAME` is the context's name, `CLUSTER` and `AUTHINFO` (the kubeconfig's word for a user) say which entries it combines, and `NAMESPACE` is its default room. `kubectl config current-context` prints only the name. `kubectl config use-context company-prod` moves the pointer and says so. The habit to build: run `kubectl config current-context` before any `delete`, `apply` or `scale`. To change only the default namespace of the current context: `kubectl config set-context --current --namespace=accounts-dev`. Doc 12 returns to this as a troubleshooting question ([doc 12, which cluster am I on?](12%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)).

**9. Keep the file safe.** The kubeconfig of a real cluster contains a key or a token that gives its holder your rights. It is a secret like a password: never commit it, never paste it into chat, and give a pipeline its own limited user instead of yours ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#11-the-full-jenkinsfile-line-by-line), [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)).

### Connecting back

The simple version said a namespace is a room, a kubeconfig is the list of buildings with their keys, and a context is one saved choice. The diagrams and the real loader show the three pieces and the pointer: two clusters, two users, two contexts, one current. The office-building example holds too: a name is only complete with its floor, and the habit is to check which building you are in before sending anything.

---

## 9. Reading the API: api-resources, explain and schema validation

### Simple version

You do not have to remember every field of every object. A cluster can **list the kinds of objects it knows** (`kubectl api-resources`) and **explain any field** of any of them (`kubectl explain`). And even with **no cluster at all**, a validator can check a file against the official description of the API and tell you which line is wrong before you ever apply it.

### Real-life example

A product manual and a form checker. The manual (explain) tells you what each box on the form means and whether it is required. The form checker at the front desk (the validator) reads your filled form and says "box 7 is missing" or "there is no box called 'replica'" before the form is sent to the back office, instead of after a week of waiting.

### Real-world use case

Developers write manifests in an editor, with no cluster beside them. A validation step in the pipeline ([doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)) runs the same check on every pull request, so a typo in `periodSeconds` is caught in a minute, not at deploy time. All the manifests of this series were validated this way, because this machine has no cluster to apply them to.

### Technical deep dive

**1. `kubectl api-resources`: which kinds exist.** Every cluster has an API that lists its own contents. The command prints one row per resource type. The sample below is a **labelled documentation sample, not run here** (no `kubectl` and no cluster exist on this machine): it follows the documented column layout of the command ([reference](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_api-resources/)), and shows only some rows.

```
sample from the kubectl reference (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_api-resources/), not run here; the rows are written from the documented column layout and only some rows are shown
$ kubectl api-resources
NAME                     SHORTNAMES   APIVERSION                     NAMESPACED   KIND
configmaps               cm           v1                             true         ConfigMap
namespaces               ns           v1                             false        Namespace
nodes                    no           v1                             false        Node
persistentvolumeclaims   pvc          v1                             true         PersistentVolumeClaim
persistentvolumes        pv           v1                             false        PersistentVolume
pods                     po           v1                             true         Pod
secrets                                v1                             true         Secret
serviceaccounts          sa           v1                             true         ServiceAccount
services                 svc          v1                             true         Service
daemonsets               ds           apps/v1                        true         DaemonSet
deployments              deploy       apps/v1                        true         Deployment
replicasets              rs           apps/v1                        true         ReplicaSet
statefulsets             sts          apps/v1                        true         StatefulSet
cronjobs                 cj           batch/v1                       true         CronJob
jobs                                  batch/v1                       true         Job
ingresses                ing          networking.k8s.io/v1           true         Ingress
networkpolicies          netpol       networking.k8s.io/v1           true         NetworkPolicy
```

**How to read this output:** `NAME` is the plural name used in URLs and commands (`kubectl get deployments`). `SHORTNAMES` are shortcuts that save typing (`kubectl get deploy`, `po`, `svc`, `cm`, `pvc`, `ns`). `APIVERSION` is exactly the value for the `apiVersion` line of a manifest; compare it with the real values read from the schema in [section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status) (`apps/v1` for Deployment, `networking.k8s.io/v1` for Ingress). `NAMESPACED` says whether the kind lives in a namespace ([section 8](#8-namespaces-contexts-and-the-kubeconfig-file)): Pods and Services do (`true`), Nodes, Namespaces and PersistentVolumes do not (`false`). `KIND` is the value for the `kind` line. `kubectl api-resources --namespaced=true` lists only the namespaced ones, and `kubectl api-resources --api-group=apps` only one group.

**2. `kubectl explain`: what a field means.** `kubectl explain KIND.field.subfield` asks the API server for the documentation of one part of an object. The sample below shows the documented behaviour for one field; it was **not run here**, and the layout differs between `kubectl` versions.

```
sample from the kubectl reference (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_explain/), not run here; written from the documented behaviour, the exact layout differs between kubectl versions
$ kubectl explain deployment.spec.strategy
GROUP:      apps
KIND:       Deployment
VERSION:    v1

FIELD: strategy <DeploymentStrategy>

DESCRIPTION:
    The deployment strategy to use to replace existing pods with new ones.

FIELDS:
  rollingUpdate	<RollingUpdateDeployment>
    Rolling update config params. Present only if DeploymentStrategyType =
    RollingUpdate.

  type	<string>
    Type of deployment. Can be "Recreate" or "RollingUpdate". Default is
    RollingUpdate.
```

**How to read this output:** the top lines say which API group, kind and version the field belongs to. `FIELD: strategy <DeploymentStrategy>` says the field is named `strategy` and its value is an object of type `DeploymentStrategy`. `DESCRIPTION` is the text the Kubernetes authors wrote for it. `FIELDS` lists the sub-fields, each with its type: `rollingUpdate` is an object (the `maxSurge` and `maxUnavailable` settings of [doc 09](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) and `type` is a string with two allowed values. `kubectl explain deployment --recursive` prints the whole tree of fields; `kubectl explain pod.spec.containers` shows what a container may contain.

**3. The same information, offline and real.** The text that `kubectl explain` prints comes from the API's schema. Kubernetes publishes that schema, and the package `kubernetes-validate` carries a copy of it for every Kubernetes version from 1.25 to 1.37. The tool below reads the **real 1.34 schema** and prints a field in the same spirit. It is not `kubectl explain` (the first lines of the file say so), but its facts come from the same source.

```
 1  # a tiny "explain": prints a field of a kubernetes object, with its type and its description,
 2  # read from the real api schema that ships inside the kubernetes-validate package (version 1.34).
 3  # this is NOT kubectl explain; kubectl explain asks a running api server for the same kind of information.
 4  import json, sys, os
 5  import kubernetes_validate
 6  base = os.path.join(os.path.dirname(kubernetes_validate.__file__), "kubernetes-json-schema", "v1.34.0-local")
 7  defs = json.load(open(os.path.join(base, "_definitions.json")))["$defs"]
 8  KINDS = {"Deployment": "io.k8s.api.apps.v1.Deployment", "Pod": "io.k8s.api.core.v1.Pod", "Service": "io.k8s.api.core.v1.Service"}
 9
10  def resolve(node):
11      # follow a reference such as {"$ref": "#/$defs/io.k8s.api.core.v1.PodSpec"}, also when it sits inside allOf
12      if "allOf" in node and len(node["allOf"]) == 1:
13          return resolve(node["allOf"][0])
14      if "$ref" in node:
15          return defs[node["$ref"].split("/")[-1]]
16      return node
17
18  def typename(node):
19      t = resolve(node).get("type", "object")
20      if isinstance(t, list):
21          t = "/".join(x for x in t if x != "null")
22      return t
23
24  def explain(path):
25      parts = path.split(".")
26      node = defs[KINDS[parts[0]]]
27      for p in parts[1:]:
28          node = resolve(node)
29          while node.get("type") == "array" or (isinstance(node.get("type"), list) and "array" in node["type"]):
30              node = resolve(node["items"])
31          if "properties" not in node:
32              raise SystemExit(f"{p}: not a field of {path}")
33          node = node["properties"][p]
34      shown = resolve(node)
35      typ = typename(node)
36      print(f"KIND: {parts[0]}   FIELD: {'.'.join(parts[1:]) or '(the object)'}   TYPE: {typ}")
37      print("DESCRIPTION:", (node.get("description") or shown.get("description") or "").strip().replace("\n", " ")[:420])
38      inner = shown
39      while inner.get("type") == "array" or (isinstance(inner.get("type"), list) and "array" in inner["type"]):
40          inner = resolve(inner["items"])
41      if "properties" in inner:
42          req = set(inner.get("required", []))
43          print("FIELDS:")
44          for k, v in sorted(inner["properties"].items()):
45              print(f"  {k:28} <{typename(v)}>" + ("  -required-" if k in req else ""))
46
47  for arg in sys.argv[1:]:
48      explain(arg)
49      print()
```

**What each part does:**

- Lines 4 to 7: opens the schema file bundled with `kubernetes-validate` (the `_definitions.json` of version 1.34), which holds the definition of every object and sub-object.
- Line 8: three starting points (Deployment, Pod, Service).
- Lines 10 to 22: `resolve` follows a reference such as "see the definition of `PodSpec`", and `typename` turns the schema's type into a readable word.
- Lines 24 to 35: walks down the path you typed one name at a time (`Deployment.spec.strategy`); for a list (such as `containers`) it steps inside the list item.
- Lines 36 to 45: prints the kind, the field, its type, its description, and its sub-fields with their types, marking the ones that are **required**.
- Lines 47 to 49: runs `explain` for every path on the command line.

It was run as `python3 explain_schema.py Deployment.spec Deployment.spec.strategy.rollingUpdate Pod.spec.containers.resources Pod.spec.restartPolicy`:

```
KIND: Deployment   FIELD: spec   TYPE: object
DESCRIPTION: Specification of the desired behavior of the Deployment.
FIELDS:
  minReadySeconds              <integer>
  paused                       <boolean>
  progressDeadlineSeconds      <integer>
  replicas                     <integer>
  revisionHistoryLimit         <integer>
  selector                     <object>  -required-
  strategy                     <object>
  template                     <object>  -required-

KIND: Deployment   FIELD: spec.strategy.rollingUpdate   TYPE: object
DESCRIPTION: Rolling update config params. Present only if DeploymentStrategyType = RollingUpdate.
FIELDS:
  maxSurge                     <object>
  maxUnavailable               <object>

KIND: Pod   FIELD: spec.containers.resources   TYPE: object
DESCRIPTION: Compute Resources required by this container. Cannot be updated. More info: https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/
FIELDS:
  claims                       <array>
  limits                       <object>
  requests                     <object>

KIND: Pod   FIELD: spec.restartPolicy   TYPE: string
DESCRIPTION: Restart policy for all containers within the pod. One of Always, OnFailure, Never. In some contexts, only a subset of those values may be permitted. Default to Always. More info: https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/#restart-policy
```

**How to read this output:**

- **`Deployment.spec`** has eight fields, and two are marked **required**: `selector` and `template`. A Deployment without a `selector` is invalid; that is exactly what the validator reported for `bad-missing-selector.yaml` below. The others are optional: `replicas` (defaults to 1), `strategy`, `revisionHistoryLimit`, `minReadySeconds`, `paused`, `progressDeadlineSeconds`.
- **`Deployment.spec.strategy.rollingUpdate`** has two fields, `maxSurge` and `maxUnavailable`. The type shown is `<object>` because each of them may be a number **or** a percentage string (the schema calls that "int or string"); doc 09 explains them with arithmetic ([doc 09](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)).
- **`Pod.spec.containers.resources`** has `requests` and `limits` (and `claims`, for special devices): the two settings of [doc 09](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled).
- **`Pod.spec.restartPolicy`** is a string whose description lists the three values `Always`, `OnFailure`, `Never` and says the default is `Always` ([doc 09](09%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)).

**4. `kubernetes-validate`: checking a file with no cluster.** Install it with `pip install kubernetes-validate` (it needs Python; version 1.37.0 and the Python package `kubernetes` 37.0.3 were used here). Run it as `kubernetes-validate --strict -k 1.34 file.yaml`. `-k` names the Kubernetes version to check against; `--strict` makes unknown fields an error. The first two runs are the good manifests of this doc; then three broken files, each of them a mistake a beginner really makes.

```
$ kubernetes-validate --strict -k 1.34 pod-accounts-api.yaml
INFO pod-accounts-api.yaml passed for resource pod/accounts-api-pod against version 1.34
exit code 0
$ kubernetes-validate --strict -k 1.34 namespace-accounts-dev.yaml
INFO namespace-accounts-dev.yaml passed for resource namespace/accounts-dev against version 1.34
exit code 0
$ kubernetes-validate --strict -k 1.37 pod-accounts-api.yaml
INFO pod-accounts-api.yaml passed for resource pod/accounts-api-pod against version 1.37
exit code 0

--- three broken files ---
$ kubernetes-validate --strict -k 1.34 bad-missing-selector.yaml
ERROR bad-missing-selector.yaml did not validate for resource deployment/demo against version 1.34: spec: 'selector' is a required property
exit code 1
$ kubernetes-validate --strict -k 1.34 bad-apiversion.yaml
WARN bad-apiversion.yaml Couldn't find schema for kind Deployment with api version apps/v1beta1 for kubernetes version 1.34
exit code 0
$ kubernetes-validate -k 1.34 bad-unknown-field.yaml     (no --strict)
INFO bad-unknown-field.yaml passed for resource deployment/demo against version 1.34
exit code 0
$ kubernetes-validate --strict -k 1.34 bad-unknown-field.yaml
ERROR bad-unknown-field.yaml did not validate for resource deployment/demo against version 1.34: spec.template.spec.containers.0: Additional properties are not allowed ('replica' was unexpected)
exit code 1
```

**How to read this output:**

- **`pod-accounts-api.yaml` and `namespace-accounts-dev.yaml`: `INFO ... passed for resource pod/accounts-api-pod against version 1.34`**, exit code 0. The same Pod also passed against 1.37. "Passed" means: the `apiVersion` and `kind` exist in that Kubernetes version, every field has the right type, no unknown field, and all required fields are present.
- **`bad-missing-selector.yaml`: `ERROR ... spec: 'selector' is a required property`**, exit code 1. A Deployment needs `spec.selector` ([section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)); the message names the exact path.
- **`bad-apiversion.yaml`: `WARN ... Couldn't find schema for kind Deployment with api version apps/v1beta1`, exit code 0.** This is a trap worth remembering. The apiVersion `apps/v1beta1` no longer exists, the validator has no schema for it, and it only **warns**: the exit code is still **0**, which means a pipeline that only checks the exit code would pass a file that a real cluster rejects. In a pipeline, treat any line that starts with `WARN` as a failure too (`grep -q '^WARN'`).
- **`bad-unknown-field.yaml` without `--strict`: `passed`, exit code 0.** The file has a made-up field `replica: 3` inside a container. Without `--strict` the validator ignores unknown fields, so it passes. **With** `--strict`: `ERROR ... containers.0: Additional properties are not allowed ('replica' was unexpected)`, exit code 1. Always use `--strict`. A real cluster rejects (or warns about) unknown fields too, depending on its settings.

**5. What the validator cannot see.** It checks the **shape** of each file against the schema, not the **meaning** across files or against the cluster. It cannot know that a Service selects a label no Pod has ([section 7](08%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations)), that an image does not exist, that a Secret named in a manifest is missing, or that a Pod asks for more memory than any node has. A few rules that the real API server enforces but a schema cannot express are demonstrated in [doc 09](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history) (a Deployment whose selector does not match its template, and `maxSurge` and `maxUnavailable` both 0). Custom resources (for example those added by an operator) are also unknown to it unless you give it their schemas.

**6. Commands for you to run once you have a cluster.** These need a cluster, so no output is shown here.

```
kubectl apply --dry-run=client -f pod-accounts-api.yaml
kubectl apply --dry-run=server -f pod-accounts-api.yaml
kubectl diff -f pod-accounts-api.yaml
```

**What each line does:** line 1 checks the file on your own machine (structure only) and prints what it *would* create. Line 2 sends the file to the real API server, which runs all its checks (authentication, admission, validation) and then **does not store it**; it is the closest thing to a rehearsal, and it catches the rules the offline schema cannot (for example a selector that does not match its template). Line 3 prints the difference between the file and what the cluster has now, the review step before changing a live object.

### Connecting back

The simple version said a cluster can list and explain everything and a validator can check a file with no cluster. The samples show what `kubectl` prints; the real runs show the same facts from the schema (two fields are required in a Deployment's spec; `strategy.rollingUpdate` has two knobs) and the validator doing its job on four files, including the two results that need care: a wrong `apiVersion` only warns, and an unknown field passes unless `--strict` is on. The form checker at the front desk is the validator: very good at "box 7 is missing", unable to know that you filled the right form for the wrong building.
