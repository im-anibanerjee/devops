# 08 — Kubernetes fundamentals and architecture, part 3 of 5: objects, YAML, labels and selectors

[Part 2](08%20kubernetes%20fundamentals_2.md) showed which programs make up a cluster and how a request becomes running Pods. This part is about the **things** you hand to the cluster. Every one of them is an **object**, written in YAML with the same five-part skeleton. It also covers the way objects find each other, **labels with selectors**. ([Part 4](08%20kubernetes%20fundamentals_4.md) covers namespaces and the kubeconfig file that says which cluster your commands go to.)

Everything here is proven with real tools that need no cluster: the first Pod manifest, built both as YAML and with the Python client's own classes; `kubernetes-validate` run on good and broken files; and a label-matching reimplementation (labelled as such on its first line).

This is part 3 of 5. It covers [section 6](#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status) and [section 7](#7-labels-selectors-and-annotations). The same skeleton is used by every manifest in docs 09 to 13: Deployments ([doc 09](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)), Services ([doc 10](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)), ConfigMaps and Secrets ([doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)). Labels and selectors are the glue of [doc 10 section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints).

**Common questions about this part, and where each one is answered:**

- What do `apiVersion`, `kind`, `metadata`, `spec` and `status` each mean, and who writes which? → [section 6](#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)
- What does the first Pod manifest look like, line by line? → [section 6](#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)
- Why must `version: "1.0"` be quoted in a label? What other YAML traps matter? → [section 6](#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)
- What is a label, a selector and an annotation? What are matchLabels and matchExpressions? → [section 7](#7-labels-selectors-and-annotations)
- Which labels does the series use for the Accounts API? → [section 7](#7-labels-selectors-and-annotations)

---

## 6. Objects and YAML: apiVersion, kind, metadata, spec and status

### Simple version

Everything you ask Kubernetes for is an **object**: a Pod, a Deployment, a Service, a ConfigMap. You write each one in a YAML file, and every one of them starts with the same five parts. **`apiVersion`** and **`kind`** say what type of object it is. **`metadata`** says who it is (its name, its namespace, its labels). **`spec`** says what **you** want. **`status`** says what is true **right now**; you never write that part, Kubernetes fills it in.

### Real-life example

A form at a government office. The top has a form number and version (`apiVersion` and `kind`), then your name and file number (`metadata`), then the box "what I am asking for" (`spec`), and at the bottom a stamped area "for office use only" (`status`) that the clerks fill in as they process it. You write the first three parts; the office writes the last.

### Real-world use case

Because every object has the same skeleton, one set of tools works for all of them: the same `kubectl apply`, `get`, `describe`, `delete`, the same validation, the same Git workflow ("review a YAML change"), the same permission rules. When you meet a kind you have never seen (a `CronJob`, a `HorizontalPodAutoscaler`), you already know how to read it: find `spec`, find `metadata`.

### Technical deep dive

![The five-part skeleton of every object](../diagrams/doc08_object_skeleton.png)

**How to read this diagram:** seven boxes down the left are the lines of a small Deployment, grouped by colour. The two grey boxes (`apiVersion: apps/v1`, `kind: Deployment`) say which type of object this is. The two blue boxes (`metadata:`, `name: accounts-api`) say who it is. The two purple boxes (`spec:`, `replicas: 2`) are the **desired state**, written by you. The green box (`status:`) is the **actual state**, written by Kubernetes, not by you. The text on the right of each group says the same in words, and the line at the bottom says that you write the first four parts, the cluster writes `status`, and `kubectl get -o yaml` shows all five.

**1. The first manifest, line by line.** This is a bare Pod for the Accounts API image of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line). (In practice a Pod is almost never created alone: [doc 09](09%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) explains why. It is the simplest object, so it is the best first example.)

```
 1  apiVersion: v1
 2  kind: Pod
 3  metadata:
 4    name: accounts-api-pod
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8      app.kubernetes.io/part-of: accounts
 9    annotations:
10      example.com/owner: "team-accounts"
11  spec:
12    containers:
13      - name: accounts-api
14        image: accounts-api:1.0
15        imagePullPolicy: IfNotPresent
16        ports:
17          - name: http
18            containerPort: 8000
```

**What each line does:**

- Line 1, `apiVersion: v1`: the API group and version. `v1` means the **core** group (no group name), version `v1`. A Deployment would say `apps/v1`.
- Line 2, `kind: Pod`: the type of object.
- Lines 3 to 10, `metadata`: line 4 the **name** (unique among Pods of the namespace), line 5 the **namespace** (`accounts-dev`, [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file)), lines 6 to 8 two **labels** (free tags used by selectors, [section 7](#7-labels-selectors-and-annotations)), lines 9 and 10 an **annotation** (a note for tools and people, not used for selection).
- Lines 11 to 18, `spec`: the desired state. It lists the containers of the Pod (line 12 onwards): each has a `name` (line 13), an `image` (line 14), an `imagePullPolicy` (line 15: `IfNotPresent` means use the local image if there is one, which is what a local cluster needs for an image built with `docker build`), and `ports` (lines 16 to 18: the container listens on 8000 and the port is given the name `http`, so other objects can say `http` instead of a number). The port entry is documentation for people and tools; it does not open anything.
- There is no `status`: you never write it.

**2. The same object built with the real Kubernetes classes.** The official Python client contains one class for every kind of object and every sub-part (`V1Pod`, `V1ObjectMeta`, `V1PodSpec`, `V1Container`, ...). They are generated from the same API definition the API server uses, so building an object with them proves that the field names exist. The script builds the Pod above and prints the JSON the API server would receive. Nothing is sent anywhere.

```
 1  # builds a Pod with the objects of the official kubernetes python client, then shows the json the api server would receive.
 2  # nothing is sent anywhere: this only builds and prints.
 3  import json
 4  from kubernetes import client
 5
 6  pod = client.V1Pod(
 7      api_version="v1",
 8      kind="Pod",
 9      metadata=client.V1ObjectMeta(
10          name="accounts-api-pod",
11          namespace="accounts-dev",
12          labels={"app.kubernetes.io/name": "accounts-api"},
13      ),
14      spec=client.V1PodSpec(
15          containers=[
16              client.V1Container(
17                  name="accounts-api",
18                  image="accounts-api:1.0",
19                  ports=[client.V1ContainerPort(name="http", container_port=8000)],
20              )
21          ]
22      ),
23  )
24  wire = client.ApiClient().sanitize_for_serialization(pod)
25  print(json.dumps(wire, indent=2))
26  print()
27  print("python attribute  ->  json field name (V1Container, first 8)")
28  for py, js in list(client.V1Container.attribute_map.items())[:8]:
29      print(f"  {py:20} {js}")
30  print()
31  print("top level fields of a Pod object:", list(client.V1Pod.attribute_map.values()))
32  print("fields of V1PodStatus:", list(client.V1PodStatus.attribute_map.values()))
```

**What each part does:**

- Lines 6 to 23: the Pod, built from the client's classes. The Python names use `snake_case` (`container_port`).
- Line 24: `sanitize_for_serialization` turns the object into plain data, with the **real field names** (`containerPort`).
- Lines 27 to 29: prints the translation table for the first eight fields of a container.
- Lines 31 and 32: prints which top-level fields a Pod object has, and which fields its `status` has.

```
{
  "apiVersion": "v1",
  "kind": "Pod",
  "metadata": {
    "labels": {
      "app.kubernetes.io/name": "accounts-api"
    },
    "name": "accounts-api-pod",
    "namespace": "accounts-dev"
  },
  "spec": {
    "containers": [
      {
        "image": "accounts-api:1.0",
        "name": "accounts-api",
        "ports": [
          {
            "containerPort": 8000,
            "name": "http"
          }
        ]
      }
    ]
  }
}

python attribute  ->  json field name (V1Container, first 8)
  args                 args
  command              command
  env                  env
  env_from             envFrom
  image                image
  image_pull_policy    imagePullPolicy
  lifecycle            lifecycle
  liveness_probe       livenessProbe

top level fields of a Pod object: ['apiVersion', 'kind', 'metadata', 'spec', 'status']
fields of V1PodStatus: ['allocatedResources', 'conditions', 'containerStatuses', 'ephemeralContainerStatuses', 'extendedResourceClaimStatus', 'hostIP', 'hostIPs', 'initContainerStatuses', 'message', 'nodeAllocatableResourceClaimStatuses', 'nominatedNodeName', 'observedGeneration', 'phase', 'podIP', 'podIPs', 'qosClass', 'reason', 'resize', 'resourceClaimStatuses', 'resources', 'startTime', 'volumeHealth']
```

**How to read this output:**

- The JSON is the file of line 1 to 18, as the API server receives it. The YAML and the JSON are two spellings of the same object: `kubectl` converts your YAML to JSON before sending it ([section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod)).
- The table shows the naming rule: Python `image_pull_policy` is the field `imagePullPolicy` (lower camel case) in YAML and JSON. The YAML you write uses the JSON names.
- `top level fields of a Pod object: ['apiVersion', 'kind', 'metadata', 'spec', 'status']` is the skeleton, read from the real object definition and not from this doc: exactly five fields, in the order of the diagram.
- `fields of V1PodStatus` lists what Kubernetes writes into `status`: among others `phase` (Pending, Running ...), `conditions` (Ready, ContainersReady ...), `containerStatuses`, `hostIP`, `podIP` and `qosClass` ([doc 09](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)). Note that `podIP` is in `status`: the address of a Pod is something the cluster assigns, not something you choose ([doc 10](10%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable)).

**3. `apiVersion` and `kind`: which values go together.** `kind` names the type, `apiVersion` names the group and version that defines it. The pairs for the kinds used in the series, read from the real Kubernetes 1.34 schema:

```
kind                       apiVersion
Pod                        v1
Service                    v1
ConfigMap                  v1
Secret                     v1
Namespace                  v1
ServiceAccount             v1
PersistentVolumeClaim      v1
Deployment                 apps/v1
ReplicaSet                 apps/v1
StatefulSet                apps/v1
DaemonSet                  apps/v1
Job                        batch/v1
CronJob                    batch/v1
Ingress                    networking.k8s.io/v1
NetworkPolicy              networking.k8s.io/v1
HorizontalPodAutoscaler    autoscaling/v1, autoscaling/v2
Role                       rbac.authorization.k8s.io/v1
RoleBinding                rbac.authorization.k8s.io/v1
```

**How to read this output:** the left column is the `kind` and the right column the `apiVersion` that goes with it. Core objects (Pod, Service, ConfigMap, Secret, Namespace) have just `v1`. Workloads use `apps/v1`, batch work `batch/v1`, Ingress and NetworkPolicy `networking.k8s.io/v1`, and role-based access `rbac.authorization.k8s.io/v1`. `HorizontalPodAutoscaler` has two versions at once (`autoscaling/v1` and `autoscaling/v2`): the newer one has more features and is the one to write for new files ([doc 13](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)). An old `apiVersion` such as `apps/v1beta1` was removed from Kubernetes long ago; writing it in a new file is a mistake that [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation) catches.

**4. `metadata`: the fields that exist.** Read from the real class:

```
V1ObjectMeta fields: ['annotations', 'creationTimestamp', 'deletionGracePeriodSeconds', 'deletionTimestamp', 'finalizers', 'generateName', 'generation', 'labels', 'managedFields', 'name', 'namespace', 'ownerReferences', 'resourceVersion', 'selfLink', 'uid']
```

**How to read this output:** the ones you write are `name`, `namespace`, `labels`, `annotations` and sometimes `generateName` (a prefix, so that the server adds a random suffix, which is how the Pods of a Deployment get names such as `accounts-api-7d9-aaa`). The others are written by the cluster: `uid` (a unique id that never repeats), `creationTimestamp`, `resourceVersion` (changes at every update; controllers use it to detect conflicts), `generation` (counts changes to the `spec`), `ownerReferences` (says which object owns this one: a Pod made by a ReplicaSet points to it, which is how deleting a Deployment also deletes its Pods, [doc 09](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)), `finalizers` (a to-do list that must be empty before an object may be deleted), and `managedFields` (which tool set which field).

**5. `spec` against `status`, and the loop.** `spec` is the desired state and `status` the actual state, the two inputs of the reconciliation loop of [section 3](08%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop). Many things you read from `kubectl get` come from `status`: the `READY 1/1` and `STATUS Running` columns of `kubectl get pods`. Writing a `status` in your own file does nothing useful: the API server keeps it separate from `spec` and the controllers overwrite it.

**6. YAML is picky in three ways that matter here.** YAML is a text format where indentation (spaces, never tabs) shows structure, a dash starts a list item, and a value without quotes is **guessed**: a number becomes a number, `yes` becomes a boolean. Labels and annotations need **strings**, so a guess can break a manifest. The reader used by `kubernetes-validate` (PyYAML) was asked what it makes of a few lines:

```
1  # three yaml surprises that matter for Kubernetes manifests, shown with the same yaml reader (PyYAML) the validator uses
2  import yaml
3  for text in ["version: 1.0", 'version: "1.0"', "enabled: yes", 'enabled: "yes"', "port: 8000", 'port: "8000"', "zip: 08"]:
4      value = yaml.safe_load(text)["version" if "version" in text else list(yaml.safe_load(text))[0]]
5      print(f"{text:18} -> {value!r:10} {type(value).__name__}")
```

**What each part does:** line 3 imports the YAML reader. The loop reads seven one-line documents, one at a time, and prints the text, the value it became and its Python type.

```
version: 1.0       -> 1.0        float
version: "1.0"     -> '1.0'      str
enabled: yes       -> True       bool
enabled: "yes"     -> 'yes'      str
port: 8000         -> 8000       int
port: "8000"       -> '8000'     str
zip: 08            -> '08'       str
```

**How to read this output:**

- `version: 1.0` became the **float** `1.0`; `version: "1.0"` became the **string** `'1.0'`. In a label, the first is an error ([section 7](#7-labels-selectors-and-annotations)); and a float loses information (`1.10` would become `1.1`). **Quote version numbers.**
- `enabled: yes` became `True` (a boolean): in YAML 1.1, `yes`, `no`, `on` and `off` are booleans. A value that must be the text `yes` needs quotes.
- `port: 8000` is an integer (correct for `containerPort`), while `port: "8000"` is a string (wrong there). A field that needs a number must not be quoted.
- `zip: 08` stayed the string `'08'`. A leading zero makes YAML 1.1 try to read it as octal, and `08` is not a valid octal number, so the reader gives up and keeps the text. A number such as `010` would be read as octal 8. Quote anything that looks like a number but is a code.

The effect on a real manifest, checked with the schema validator (the tool is introduced in [section 9](08%20kubernetes%20fundamentals_4.md#9-reading-the-api-api-resources-explain-and-schema-validation)):

```
$ kubernetes-validate --strict -k 1.34 bad-unquoted-label.yaml
ERROR bad-unquoted-label.yaml did not validate for resource pod/demo against version 1.34: metadata.labels.app.kubernetes.io/version: 1.0 is not of type 'string', 'null'
exit code 1
```

**How to read this output:** `ERROR ... metadata.labels.app.kubernetes.io/version: 1.0 is not of type 'string'`. The file of `bad-unquoted-label.yaml` has `app.kubernetes.io/version: 1.0` without quotes; the reader made it a float; the schema says label values are strings; the validator names the exact path of the mistake. `exit code 1` means a script or a pipeline would stop here. The one-character fix is `"1.0"`.

**7. The families of kinds.** A map to the rest of the series:

| family | kinds | covered in |
|---|---|---|
| run containers | Pod, ReplicaSet, Deployment, StatefulSet, DaemonSet, Job, CronJob | [doc 09](09%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage), [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment), [doc 11](11%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs) |
| connect them | Service, Ingress, NetworkPolicy | [doc 10](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer) |
| configure them | ConfigMap, Secret | [doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) |
| store data | PersistentVolume, PersistentVolumeClaim, StorageClass | [doc 11](11%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives) |
| organize and secure | Namespace, ServiceAccount, Role, RoleBinding | [section 8](08%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file), [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) |
| scale | HorizontalPodAutoscaler | [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) |

### Connecting back

The simple version said every object has the same five parts and that you never write `status`. The real Python classes prove it: a `V1Pod` has exactly `apiVersion`, `kind`, `metadata`, `spec` and `status`, and its status has the fields the cluster fills in. The government form is the same: the first three boxes are yours and the stamped box is the office's. The YAML traps show where a hand-written form goes wrong: an unquoted `1.0` is a number, and the validator names the line.

---

## 7. Labels, selectors and annotations

### Simple version

A **label** is a small tag you stick on an object: a name and a value, such as `app.kubernetes.io/name: accounts-api`. Labels do not do anything by themselves. Their power comes from **selectors**: a Service, a Deployment or a ReplicaSet says "I mean every Pod that has these labels", and Kubernetes finds them. Nothing is linked by name or by address; it is all by tags. An **annotation** is a similar note, but it is for tools and people to read, not for finding objects.

### Real-life example

Coloured stickers on moving boxes. You put "kitchen" and "fragile" stickers on boxes as you pack. The movers are told "carry everything marked kitchen to the first floor": they do not need a list of box numbers, they just look at the stickers. If you spell the sticker "kitchn", the movers do not find that box, and nobody warns you. An annotation is the note taped inside the lid ("packed by Maria, 12 May"): useful to read, never used to choose which boxes to carry.

### Real-world use case

A Service of type ClusterIP sends traffic to "the Pods with label `app.kubernetes.io/name=accounts-api`". When a Deployment rolls out a new version, the new Pods carry the same label, so the Service finds them without any change. And when someone mistypes that label, the Service silently finds **no** Pods: the commonest "my app is deployed and nothing answers" cause in Kubernetes ([doc 12](12%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label), [doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)).

### Technical deep dive

![Labels on Pods and selectors that find them](../diagrams/doc08_labels_selectors.png)

**How to read this diagram:** at the top, one object that groups Pods (purple): it could be a Service, a Deployment or a ReplicaSet, and it carries the **selector** `name=accounts-api`. Below, four Pods with their labels. Pods a and b (green) have `name=accounts-api`, so the green arrows mean "selected". Pod c is `accounts-db` (a different app) and pod d has `account-api` (a typo, one letter short); the red arrows mean "not selected". The note says a one-character difference selects nothing, and the line at the bottom says nothing is linked by name.

**1. Label rules.** A label is a key and a value, both strings. A key has an optional prefix and a name (`app.kubernetes.io/name`: prefix `app.kubernetes.io`, name `name`). Names and values are limited to letters, digits, `-`, `_` and `.`, start and end with a letter or digit, and are at most 63 characters (the prefix is a DNS name of up to 253). Values must be **strings**, which is why `1.0` needed quotes in [section 6](#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status). These limits are the documented rules; the API server enforces them, and `kubernetes-validate` does not (it checks types, not character rules).

**2. The recommended labels, and the ones this series uses.** Kubernetes documents a shared set of labels with the prefix `app.kubernetes.io/`, so that tools agree. The series uses three on the Accounts API.

| label | meaning | value in the series |
|---|---|---|
| `app.kubernetes.io/name` | the name of the application | `accounts-api` (the database uses `accounts-db`) |
| `app.kubernetes.io/part-of` | the larger system it belongs to | `accounts` |
| `app.kubernetes.io/version` | the version of the app | `"1.0"` (quoted) |

Others in the recommended set that you will meet are `instance`, `component` and `managed-by` (for example `Helm`, [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases)). The one that matters most is `name`: it is the label the Deployment ([doc 09](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)) and the Service ([doc 10](10%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)) use to find the Accounts API Pods.

**3. Selectors: two styles.** **Equality-based** selectors say `key=value` or `key!=value`; **set-based** selectors say `key in (a, b)`, `key notin (a, b)`, `key` (exists) or `!key` (does not exist). On the command line they are written with `-l`: `kubectl get pods -l app.kubernetes.io/name=accounts-api,tier!=cache`. In YAML, newer objects (Deployment, ReplicaSet, Job) use a `selector` with two parts: **`matchLabels`** (a map of pairs; all must match) and **`matchExpressions`** (a list of `{key, operator, values}`; all must hold). Services use the older, plainer form: a simple map of labels under `spec.selector`.

**4. The rules, run as a small program.** The file below reimplements the matching rules from the documented behaviour (it is **not** Kubernetes code, and says so on its first line), and applies eight selectors to four made-up Pods.

```
 1  # TEACHING REIMPLEMENTATION of label selector matching (not kubernetes source code).
 2  # the rules follow the documented behaviour: matchLabels = all pairs equal, matchExpressions = In, NotIn, Exists, DoesNotExist, all must hold.
 3  pods = {
 4      "accounts-api-7d9-aaa": {"app.kubernetes.io/name": "accounts-api", "app.kubernetes.io/version": "1.0", "tier": "backend"},
 5      "accounts-api-7d9-bbb": {"app.kubernetes.io/name": "accounts-api", "app.kubernetes.io/version": "1.1", "tier": "backend"},
 6      "accounts-db-0":        {"app.kubernetes.io/name": "accounts-db", "tier": "database"},
 7      "debug-shell":          {"run": "debug"},
 8  }
 9
10  def match_labels(selector, labels):
11      return all(labels.get(k) == v for k, v in selector.items())
12
13  def match_expression(expr, labels):
14      key, op, values = expr["key"], expr["operator"], expr.get("values", [])
15      if op == "In": return labels.get(key) in values
16      if op == "NotIn": return key not in labels or labels[key] not in values
17      if op == "Exists": return key in labels
18      if op == "DoesNotExist": return key not in labels
19      raise ValueError(op)
20
21  def select(selector, pods):
22      out = []
23      for name, labels in pods.items():
24          ok = match_labels(selector.get("matchLabels", {}), labels)
25          ok = ok and all(match_expression(e, labels) for e in selector.get("matchExpressions", []))
26          if ok: out.append(name)
27      return out
28
29  tests = [
30      ("matchLabels name=accounts-api", {"matchLabels": {"app.kubernetes.io/name": "accounts-api"}}),
31      ("matchLabels name=accounts-api AND version=1.1", {"matchLabels": {"app.kubernetes.io/name": "accounts-api", "app.kubernetes.io/version": "1.1"}}),
32      ("matchLabels with a typo: name=account-api", {"matchLabels": {"app.kubernetes.io/name": "account-api"}}),
33      ("expression tier In (backend, database)", {"matchExpressions": [{"key": "tier", "operator": "In", "values": ["backend", "database"]}]}),
34      ("expression tier NotIn (database)", {"matchExpressions": [{"key": "tier", "operator": "NotIn", "values": ["database"]}]}),
35      ("expression tier Exists", {"matchExpressions": [{"key": "tier", "operator": "Exists"}]}),
36      ("expression tier DoesNotExist", {"matchExpressions": [{"key": "tier", "operator": "DoesNotExist"}]}),
37      ("empty selector {}", {}),
38  ]
39  print("TEACHING REIMPLEMENTATION (python), pods in the made-up namespace:")
40  for n, l in pods.items(): print(f"  {n:22} {l}")
41  print()
42  for title, sel in tests:
43      print(f"{title}\n    -> {select(sel, pods)}")
```

**What each part does:**

- Lines 3 to 8: four Pods and their labels (two versions of the API, the database, and a debugging shell that has only a `run` label).
- Lines 10 and 11: `match_labels` is true when **every** pair of the selector equals the Pod's label.
- Lines 13 to 19: `match_expression` implements the four operators `In`, `NotIn`, `Exists`, `DoesNotExist`.
- Lines 21 to 27: `select` keeps a Pod only if `matchLabels` and **all** `matchExpressions` hold.
- Lines 29 to 38: eight test selectors, including the typo case and an empty selector.
- Lines 39 to 43: prints the Pods and the result for each selector.

```
TEACHING REIMPLEMENTATION (python), pods in the made-up namespace:
  accounts-api-7d9-aaa   {'app.kubernetes.io/name': 'accounts-api', 'app.kubernetes.io/version': '1.0', 'tier': 'backend'}
  accounts-api-7d9-bbb   {'app.kubernetes.io/name': 'accounts-api', 'app.kubernetes.io/version': '1.1', 'tier': 'backend'}
  accounts-db-0          {'app.kubernetes.io/name': 'accounts-db', 'tier': 'database'}
  debug-shell            {'run': 'debug'}

matchLabels name=accounts-api
    -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb']
matchLabels name=accounts-api AND version=1.1
    -> ['accounts-api-7d9-bbb']
matchLabels with a typo: name=account-api
    -> []
expression tier In (backend, database)
    -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'accounts-db-0']
expression tier NotIn (database)
    -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'debug-shell']
expression tier Exists
    -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'accounts-db-0']
expression tier DoesNotExist
    -> ['debug-shell']
empty selector {}
    -> ['accounts-api-7d9-aaa', 'accounts-api-7d9-bbb', 'accounts-db-0', 'debug-shell']
```

**How to read this output:**

- `matchLabels name=accounts-api` selects both API Pods but not the database or the debug shell.
- Adding `version=1.1` as a second pair **narrows** it to one Pod: pairs are combined with AND. (A canary release works like this: one extra label picks out the new Pods.)
- `name=account-api` (the typo) selects **nothing**: `-> []`. No error, no warning. This is exactly the failure behind a Service with no endpoints.
- `tier In (backend, database)` selects three Pods; `NotIn (database)` selects the two API Pods **and the debug shell**: `NotIn` also matches Pods that have no `tier` label at all. That surprises people.
- `Exists` and `DoesNotExist` test only whether the key is present, whatever its value.
- The **empty** selector `{}` selects every Pod in the namespace. For a general selector that is the documented rule; objects that must own specific Pods, such as a Deployment, require a non-empty one.

**5. Where selectors are used.** A **ReplicaSet** and a **Deployment** use one to know which Pods are theirs ([doc 09](09%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive)); the Deployment's selector must match its Pod template's labels (the API server rejects a Deployment whose selector does not match the template, and the Deployment's selector cannot be changed after creation). A **Service** uses one to find the Pods it sends traffic to ([doc 10](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)). A **NetworkPolicy** uses one to say which Pods a rule applies to and from ([doc 10](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)). A Pod's `nodeSelector` uses one against **node** labels to choose where it may run. Doc 09 also adds one label of its own to Pods: `pod-template-hash`, which a Deployment's ReplicaSet adds so that two ReplicaSets of the same Deployment never claim each other's Pods.

**6. Annotations.** An annotation is also a key and a value, but the value may be large and may contain any text, and **nothing selects by annotation**. They carry information for tools and for people: the `kubectl.kubernetes.io/last-applied-configuration` note `kubectl apply` keeps ([section 5](08%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod)), settings for an Ingress controller ([doc 10](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)), a link to the owner or the ticket (`example.com/owner: "team-accounts"` in the Pod above). The rule of thumb: if you may want to find objects by it, make it a **label**; if it is just a note, an **annotation**.

**7. Commands for you to run, on a real cluster.** The commands below are for Ani's own cluster ([section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)); their output cannot be produced here, so none is shown.

```
kubectl get pods -n accounts-dev --show-labels
kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api
kubectl label pod accounts-api-pod -n accounts-dev tier=backend
kubectl annotate pod accounts-api-pod -n accounts-dev example.com/owner=team-accounts --overwrite
```

**What each line does:** line 1 lists the Pods and adds a LABELS column, so you can see the tags. Line 2 lists only the Pods the selector finds: the same question a Service asks. Line 3 adds a label to a live Pod (labels may be changed at any time; this is how you can pull a Pod out of a Service for debugging, by changing its `name` label). Line 4 sets an annotation, with `--overwrite` to replace an existing value.

### Connecting back

The simple version said labels are tags, selectors find objects by tags, and annotations are notes. The program shows the finding: pairs combine with AND, the typo selects nothing without any error, and `NotIn` also matches objects with no such label. The moving-box example fits: "kitchn" is not found and nobody says so. The next sections use this mechanism everywhere: Deployments own Pods by selector, Services find Pods by selector, and the series' `app.kubernetes.io/name: accounts-api` label is the one string they all must agree on.
