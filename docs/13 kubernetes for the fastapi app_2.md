# 13 — Kubernetes for the FastAPI app, part 2 of 6: configuration and secrets, and scaling

Part 1 ([part 1](13%20kubernetes%20for%20the%20fastapi%20app_1.md)) listed the seventeen objects of the Accounts API and read the Deployment line by line. This part takes two of the groups apart. First the **settings** ([section 3](#3-configuration-and-secrets-for-the-app)): which values go in a ConfigMap, which in a Secret, how they reach the app's real `Settings` class (proved with the real class), and how real teams keep the secret values out of Git. Then the **autoscaler** ([section 4](#4-scaling-replicas-and-the-horizontal-pod-autoscaler)): the arithmetic that decides how many Pods to run, worked out in Python from the real files, and what the autoscaler cannot do. The objects themselves were introduced in [doc 11](11%20config%20secrets%20and%20storage_1.md) (ConfigMaps and Secrets) and [doc 09](09%20pods%20and%20deployments_1.md) (requests, limits and rollouts); this part ties them to the app.

**Common questions about this part, and where each one is answered:**

- Which settings of the Accounts API go in the ConfigMap and which in the Secret? → [section 3](#3-configuration-and-secrets-for-the-app)
- How does a key in a ConfigMap become a typed field of the app's settings? → [section 3](#3-configuration-and-secrets-for-the-app)
- Are the values in the Secret file real? How do real teams do it? → [section 3](#3-configuration-and-secrets-for-the-app)
- If I change a ConfigMap, does the running app notice? → [section 3](#3-configuration-and-secrets-for-the-app)
- How does the Horizontal Pod Autoscaler compute the number of Pods? → [section 4](#4-scaling-replicas-and-the-horizontal-pod-autoscaler)
- Why does the HPA need a CPU request, and why is the Deployment's `replicas` a problem? → [section 4](#4-scaling-replicas-and-the-horizontal-pod-autoscaler)
- Why is the database not scaled by the HPA? → [section 4](#4-scaling-replicas-and-the-horizontal-pod-autoscaler)

---

## 3. Configuration and secrets for the app

### Simple version

The app reads its settings from **environment variables**: small named values placed in the container before the program starts. Kubernetes has two boxes for them. A **ConfigMap** holds ordinary values (the hashing algorithm name, how many minutes a login token lasts). A **Secret** holds values that must not leak (the signing key, the API key, the database URL with its password). Both boxes are given to the container with one line, `envFrom`, so the app finds `SECRET_KEY` in its environment as if somebody had typed it. The values in this doc's files are **made up**.

### Real-life example

A new employee's welcome pack: a leaflet with the opening hours and the wi-fi name (anyone may see it: ConfigMap), and a sealed envelope with the door code (only the employee may open it: Secret). The employee does not care which one a fact came from; at work, both are just "things I know". An envelope is not a safe, though: anyone who handles it can open it, so who may handle it matters ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)).

### Real-world use case

The same image has to run in dev and in prod with different settings: a short token lifetime in dev for testing, a different signing key in prod, a different database. The image is built once ([doc 16 section 6](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#6-building-the-docker-image-and-tagging-it)); the differences are only in the ConfigMap and the Secret of each namespace ([section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)). The image never contains a password, so the registry never holds one either.

### Technical deep dive — two files, one real settings class, and the limits of a Secret

**1. The ConfigMap file** (`kubernetes/accounts-api/01-config.yaml`):

```
 1  # settings that are not secret: safe to keep in git
 2  apiVersion: v1
 3  kind: ConfigMap
 4  metadata:
 5    name: accounts-api-config
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8      app.kubernetes.io/part-of: accounts
 9  data:
10    ALGORITHM: "HS256"
11    ACCESS_TOKEN_EXPIRE_MINUTES: "30"
12    WEBHOOK_TOLERANCE_SECONDS: "300"
13    WEBHOOK_MAX_ATTEMPTS: "5"
14    WEBHOOK_RETRY_BASE_SECONDS: "2"
15  ---
16  apiVersion: v1
17  kind: ConfigMap
18  metadata:
19    name: accounts-db-config
20    labels:
21      app.kubernetes.io/name: accounts-db
22      app.kubernetes.io/part-of: accounts
23  data:
24    POSTGRES_USER: "accounts"
25    POSTGRES_DB: "accounts"
```

**What each line does:**

- Line 1 is a comment saying the file is safe to keep in Git. Lines 2 and 3: a `ConfigMap` (`v1`, the core API group).
- Lines 4 to 8: the name `accounts-api-config` (the name `envFrom` in the Deployment uses, line 48 of its file) and the series' labels.
- Lines 9 to 14: `data`, a map of **text** keys to **text** values. The values are in quotes even when they look like numbers (`"30"`): a ConfigMap holds strings only, and a bare `30` is rejected by the schema ([doc 11 section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)). The app turns the text into the right type, as the next point proves. These five keys are the non-secret fields of the app's settings.
- Lines 15 to 25: a second ConfigMap, `accounts-db-config`, for the database container (`POSTGRES_USER` and `POSTGRES_DB`, both `accounts`, the names of [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)). It is a separate object because a different workload reads it.

**2. The Secret file** (`kubernetes/accounts-api/02-secrets.example.yaml`):

```
 1  # EXAMPLE ONLY: every value is made up. never commit real values.
 2  # real clusters create these with: kubectl create secret generic ... --from-literal=...
 3  # or with a secret manager (sealed secrets, external secrets, vault)
 4  apiVersion: v1
 5  kind: Secret
 6  metadata:
 7    name: accounts-api-secrets
 8    labels:
 9      app.kubernetes.io/name: accounts-api
10      app.kubernetes.io/part-of: accounts
11  type: Opaque
12  stringData:
13    SECRET_KEY: "made-up-secret-key-change-me"
14    VALID_API_KEY: "made-up-api-key"
15    WEBHOOK_SECRET: "made-up-webhook-secret"
16    DATABASE_URL: "postgresql+asyncpg://accounts:testpw-not-real@accounts-db:5432/accounts"
17  ---
18  apiVersion: v1
19  kind: Secret
20  metadata:
21    name: accounts-db-credentials
22    labels:
23      app.kubernetes.io/name: accounts-db
24      app.kubernetes.io/part-of: accounts
25  type: Opaque
26  stringData:
27    POSTGRES_PASSWORD: "testpw-not-real"
28  ---
29  # lets the cluster pull from the private registry; the user and token below are made up
30  apiVersion: v1
31  kind: Secret
32  metadata:
33    name: artifactory-pull
34    labels:
35      app.kubernetes.io/part-of: accounts
36  type: kubernetes.io/dockerconfigjson
37  stringData:
38    .dockerconfigjson: '{"auths":{"artifactory.example.com":{"username":"ci-user","password":"made-up-token"}}}'
```

**What each line does:**

- Lines 1 to 3: comments. **Every value is made up and the file says so**; real clusters create Secrets with `kubectl create secret generic NAME --from-literal=KEY=VALUE` or with a secret manager, so the real value is never in a file that goes to Git.
- Lines 4 to 12: a `Secret` named `accounts-api-secrets`, type `Opaque` (no special meaning), with `stringData`. `stringData` accepts plain text and the API server stores it **base64-encoded** under `data`; if you wrote `data` yourself you would have to encode the values.
- Lines 13 to 16: the four values the app reads: `SECRET_KEY` (signs login tokens), `VALID_API_KEY`, `WEBHOOK_SECRET` (signs webhooks) and `DATABASE_URL`. The URL has the form of [doc 10](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal): the driver `postgresql+asyncpg`, user `accounts`, the made-up password `testpw-not-real`, the host `accounts-db` (the headless Service, found by name inside the same namespace), port 5432 and the database `accounts`.
- Lines 18 to 27: `accounts-db-credentials`, which holds `POSTGRES_PASSWORD` for the database container. **The same password appears twice**, once here and once inside `DATABASE_URL`. That duplication is a real weak point (change one and forget the other and the API cannot log in); that is why the cross-check of [section 2](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) has a line "DATABASE_URL password equals the db Secret".
- Lines 29 to 38: `artifactory-pull`, of type `kubernetes.io/dockerconfigjson`: the registry login that the node uses to pull the image ([doc 18 section 2](18%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)). The user and the token are made up.

**3. From a key in a file to a field of the real class.** `envFrom` copies every key into the environment. `tools/envfrom.py` does the same thing for the files (it only emulates `envFrom`; it is not Kubernetes). First the helper, then its output with the values hidden.

The helper in full (`kubernetes/accounts-api/tools/envfrom.py`):

```
 1  # prints KEY=value lines for the keys of ConfigMaps and Secrets, like envFrom does for a container
 2  # usage: python3 envfrom.py FILE Kind/name [FILE Kind/name ...]
 3  # a Secret file written with stringData holds the plain text already; data would hold base64 (decoded here)
 4  import sys, yaml, base64
 5
 6  def load(path, kind, name):
 7      for d in yaml.safe_load_all(open(path)):
 8          if d and d["kind"] == kind and d["metadata"]["name"] == name:
 9              if kind == "ConfigMap":
10                  return dict(d.get("data", {}))
11              out = dict(d.get("stringData", {}))
12              out.update({k: base64.b64decode(v).decode() for k, v in d.get("data", {}).items()})
13              return out
14      sys.exit(f"{kind}/{name} not found in {path}")
15
16  args = sys.argv[1:]
17  for path, ref in zip(args[0::2], args[1::2]):
18      kind, name = ref.split("/")
19      for k, v in load(path, kind, name).items():
20          print(f"{k}={v}")
```

**What each line does:**

- Lines 1 to 3: purpose, usage (pairs of a file name and `Kind/name`) and the `stringData` versus `data` note. Line 4: the imports (`base64` is needed because a Secret's `data` values are base64).
- Lines 6 to 14, `load`: open the file, go through its objects and stop at the one with the right kind and name. A ConfigMap returns its `data` map. A Secret returns its `stringData` (plain text) plus its `data` entries decoded from base64. If the object is not in the file the program stops with a message.
- Lines 16 to 20: take the arguments two at a time (file, then `Kind/name`) and print `KEY=value` for every key, in the order given on the command line: the same order as `envFrom` in the Deployment.

The output with the values replaced by `...` (the real values are made up, but the habit of not printing secrets is worth keeping):

```
$ python3 tools/envfrom.py 01-config.yaml ConfigMap/accounts-api-config 02-secrets.example.yaml Secret/accounts-api-secrets | sed 's/=.*/=.../'
ALGORITHM=...
ACCESS_TOKEN_EXPIRE_MINUTES=...
WEBHOOK_TOLERANCE_SECONDS=...
WEBHOOK_MAX_ATTEMPTS=...
WEBHOOK_RETRY_BASE_SECONDS=...
SECRET_KEY=...
VALID_API_KEY=...
WEBHOOK_SECRET=...
DATABASE_URL=...
```

**How to read this output.** Nine keys: five from the ConfigMap, four from the Secret, in that order (the order of `envFrom` in the Deployment). A key that appears in both would take its value from the **last** source listed. Now the real check: `crosscheck_all.py` puts exactly these nine values into the environment and builds the app's own `Settings` class (the pydantic class in `shared/accounts-ctx/app/config.py`), reading nothing else:

```
$ /usr/local/bin/python3 tools/crosscheck_all.py . ../../../../shared/accounts-ctx | sed -n '/the REAL Settings/,$p'
the REAL Settings class of the app, filled only from the ConfigMap and the Secret
  ALGORITHM                    -> str    'HS256'
  ACCESS_TOKEN_EXPIRE_MINUTES  -> int    30
  WEBHOOK_TOLERANCE_SECONDS    -> int    300
  WEBHOOK_MAX_ATTEMPTS         -> int    5
  WEBHOOK_RETRY_BASE_SECONDS   -> float  2.0
  SECRET_KEY                   -> str    <hidden>
  VALID_API_KEY                -> str    <hidden>
  WEBHOOK_SECRET               -> str    <hidden>
  DATABASE_URL                 -> str    <hidden>
  ok   every key is a real field of Settings
  ok   the three secrets differ from the defaults of the class

29 of 29 checks ok
```

**How to read this output.** Each line is a key, the Python type the app got, and the value (secrets show `<hidden>`). `ACCESS_TOKEN_EXPIRE_MINUTES` arrives as `int 30`, although the YAML had the text `"30"`; `WEBHOOK_RETRY_BASE_SECONDS` arrives as `float 2.0` from the text `"2"`: the app's settings class converts. The environment names are upper case and the fields lower case; the class matches them without regard to case. `every key is a real field of Settings` means no key is misspelled: a misspelled key would simply be ignored by the app (`extra="ignore"`) and the default would be used silently, which is the dangerous kind of bug. The last check says the three secrets differ from the demo defaults written into the class (`demo-secret-key-do-not-use-in-production` and similar), so the app does not run with a published key by accident.

**4. The same values in a real container.** The API container of the runs of [section 7](13%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) was started with an env file made by `envfrom.py` from these two files (so the real image really read these values) and the DB container with the values of the database ConfigMap and Secret. `docker inspect` would show these values in clear text, as [doc 05](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do) warned; a Kubernetes Secret has the same property for anyone who may `get` it.

**5. What a Secret is, and is not.** A Secret is **not encrypted by default**: its values are base64, which anyone can reverse without a key ([doc 11 section 3](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) proves it). Protection comes from three things: **RBAC** (only some identities may `get` Secrets; the `deployer` role of [section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) cannot, and neither can the developers' `view` role), optional **encryption at rest** of the cluster's database (configured by whoever runs the cluster, not tested here), and **keeping real values out of Git**. Real teams usually keep the value in an external secret manager (Vault or a cloud service) and let a controller create the Secret in the cluster, or commit only an **encrypted** form (sealed secrets). The chart of [section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file) has `secrets.create: false` in the prod values for exactly this: in prod the chart does not create the Secrets, something else does.

**6. Changing a value.** Environment variables are copied into the container **when it starts**. Editing the ConfigMap changes the object, **not** the running Pods ([doc 11 section 2](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) proves the difference with Docker). To make the app use a new value you restart it: `kubectl rollout restart deployment/accounts-api -n accounts-dev` ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)), which is a normal rolling update. The Helm chart automates this by putting a **checksum of the ConfigMap** in a Pod annotation, so a changed ConfigMap changes the Pod template and Kubernetes rolls the Pods ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)).

### Connecting back

The simple version said two boxes, one line to open both. The ConfigMap is the leaflet, the Secret the sealed envelope, `envFrom` is the pack the employee receives. The real `Settings` class is the employee: it read the nine values, turned `"30"` into the number 30 and found every key it expected. The sealed envelope is only as safe as the hands it passes through, so the next steps are RBAC ([section 6](13%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)) and a secret manager in production.

---

## 4. Scaling: replicas and the Horizontal Pod Autoscaler

### Simple version

**Scaling** means running more copies of the app when it is busy and fewer when it is quiet. The Deployment runs a fixed number of copies (two). The **Horizontal Pod Autoscaler** (HPA) is a small controller that looks at how busy the copies are every 15 seconds and changes that number between a minimum and a maximum. "Horizontal" means more copies, not a bigger copy. The rule is a multiplication: if the Pods are twice as busy as wanted, ask for twice as many.

### Real-life example

A shop with a counter for each cashier. The manager watches the queues. If the cashiers are 140 percent busy where 70 percent is the goal, the shop needs twice the cashiers. When the rush ends the manager does **not** send cashiers home at once: another rush may come in five minutes, and hiring takes longer than waiting. Opening counters fast and closing them slowly is exactly how the autoscaler is set up here.

### Real-world use case

The Accounts API gets a burst of requests at the start of the month when invoices are paid. With two fixed Pods the average CPU use jumps and requests become slow. With an HPA, within about a minute the Deployment has four, then six Pods, the average use falls back to the target, and after the burst the Pods are removed gradually. In dev nobody needs that, so the dev values switch the HPA off ([section 5](13%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod)).

### Technical deep dive — the file, the formula with real arithmetic, and the limits

**1. The HPA file** (`kubernetes/accounts-api/23-api-hpa.yaml`):

```
 1  # keeps between 2 and 6 Pods of accounts-api so that the average cpu use is about 70% of the cpu request
 2  # needs a metrics source in the cluster (metrics-server); the Deployment must set cpu requests (it does: 100m)
 3  apiVersion: autoscaling/v2
 4  kind: HorizontalPodAutoscaler
 5  metadata:
 6    name: accounts-api
 7    labels:
 8      app.kubernetes.io/name: accounts-api
 9      app.kubernetes.io/part-of: accounts
10  spec:
11    scaleTargetRef:
12      apiVersion: apps/v1
13      kind: Deployment
14      name: accounts-api
15    minReplicas: 2
16    maxReplicas: 6
17    metrics:
18      - type: Resource
19        resource:
20          name: cpu
21          target:
22            type: Utilization
23            averageUtilization: 70
24    behavior:
25      scaleUp:
26        policies:
27          - type: Pods
28            value: 2
29            periodSeconds: 60
30      scaleDown:
31        stabilizationWindowSeconds: 300
```

**What each line does:**

- Lines 1 and 2: comments. The autoscaler needs two things from the cluster: a **metrics source** (the metrics-server add-on, which supplies CPU and memory use of Pods; the same one that `kubectl top` needs, [doc 12 section 2](12%20kubectl%20and%20troubleshooting_1.md#2-the-kubectl-commands-that-matter-and-what-each-answer-means)) and a **CPU request** on the container (the Deployment has `cpu: 100m`).
- Lines 3 and 4: `autoscaling/v2`, the current API version of the autoscaler.
- Lines 11 to 14: `scaleTargetRef`: which object to scale, by kind and name: the Deployment `accounts-api`.
- Lines 15 and 16: never fewer than 2 Pods and never more than 6. The minimum equals the Deployment's `replicas: 2`.
- Lines 17 to 23: the metric: the **average CPU use of all Pods, measured as a percentage of each Pod's CPU request**, should be 70. At a 100m request that is 70m of CPU per Pod.
- Lines 24 to 31 (`behavior`): how fast to move. `scaleUp` may add at most **2 Pods per 60 seconds**; `scaleDown` waits for a **stabilization window** of 300 seconds (5 minutes) before it removes any Pod. I set both explicitly so that the file tells you the policy; what a cluster does when `behavior` is missing is described in the Kubernetes documentation and not relied on here.

**2. The formula.** The documentation of the controller ([sources are listed in the captured section](13%20kubernetes%20for%20the%20fastapi%20app_6.md#10-how-the-output-in-this-doc-was-actually-captured)) gives it as `desiredReplicas = ceil[ currentReplicas × currentMetricValue / desiredMetricValue ]`, with a **tolerance** of 0.1 (no change while the ratio is within 10 percent of 1.0) and a check every **15 seconds** (the default of the controller manager). Utilization is a percentage of the **request**. If a container has no CPU request the percentage is undefined and the autoscaler does nothing for that metric. `tools/hpa_calc.py` applies this to the numbers of the **real files** (it reads the request `100m` from the Deployment and 70, 2 and 6 from the HPA). It is a **TEACHING SIMULATION, not a cluster, not Kubernetes output**:

```
$ python3 tools/hpa_calc.py . | sed -n '1,13p'
request 100m, limit 500m, target 70% of the request = 70m per Pod, replicas 2..6
scaleUp policy: at most 2 Pods per 60 s; scaleDown stabilization window: 300 s

part 1: the formula, one decision at a time (average CPU use per Pod in millicores)
replicas  avg use   util  ratio  desired  how
       2      70m    70%   1.00        2  inside the 10% tolerance: no change
       2      76m    76%   1.09        2  inside the 10% tolerance: no change
       2     100m   100%   1.43        3  ceil(2 x 1.429) = 3
       2     140m   140%   2.00        4  ceil(2 x 2.000) = 4
       2     280m   280%   4.00        6  ceil(2 x 4.000) = 8, clamped to 6
       4      35m    35%   0.50        2  ceil(4 x 0.500) = 2
       6     200m   200%   2.86        6  ceil(6 x 2.857) = 18, clamped to 6
       3      20m    20%   0.29        2  ceil(3 x 0.286) = 1, clamped to 2
```

**How to read this output.** The first two lines are read from the files: a request of 100m and a target of 70 percent means **70m per Pod**; 2 to 6 Pods; the two `behavior` numbers. The table has one decision per row. Row 1: 2 Pods using 70m each is 70 percent, ratio 1.00, inside the tolerance, nothing changes. Row 2: 76m is 76 percent, ratio 1.09, still inside the 10 percent band, nothing changes (so small wobbles do not cause scaling). Row 3: 100m each is 100 percent, ratio 1.43, `ceil(2 × 1.429)` = `ceil(2.857)` = 3 Pods. Row 4: 140m each is 140 percent, ratio 2.00, exactly double, 4 Pods. Row 5: 280m each is ratio 4.00, `2 × 4` = 8, but the maximum is 6, so **clamped to 6**. Row 6 goes the other way: 4 Pods at 35m is ratio 0.50, `ceil(4 × 0.5)` = 2. Row 7: 6 Pods at 200m is ratio 2.86, 18 wanted, clamped to 6. Row 8: 3 Pods at 20m is ratio 0.29, `ceil(0.857)` = 1, clamped **up** to the minimum 2. The `ceil` always rounds up, so the autoscaler asks for slightly more than the exact answer.

The program in full (`kubernetes/accounts-api/tools/hpa_calc.py`), so that you can see that it is arithmetic and nothing else:

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # it applies the documented HPA formula to the numbers of the real files 20-api-deployment.yaml and 23-api-hpa.yaml:
 3  #   desired = ceil( current replicas * current metric / target metric )
 4  # usage: python3 hpa_calc.py MANIFEST_DIR
 5  import sys, math, yaml
 6  D = sys.argv[1]
 7  dep = yaml.safe_load(open(f"{D}/20-api-deployment.yaml"))
 8  hpa = yaml.safe_load(open(f"{D}/23-api-hpa.yaml"))
 9  res = dep["spec"]["template"]["spec"]["containers"][0]["resources"]
10  milli = lambda s: int(s[:-1]) if s.endswith("m") else int(float(s) * 1000)
11  request, limit = milli(res["requests"]["cpu"]), milli(res["limits"]["cpu"])
12  target = hpa["spec"]["metrics"][0]["resource"]["target"]["averageUtilization"]
13  lo, hi = hpa["spec"]["minReplicas"], hpa["spec"]["maxReplicas"]
14  up = hpa["spec"]["behavior"]["scaleUp"]["policies"][0]
15  window = hpa["spec"]["behavior"]["scaleDown"]["stabilizationWindowSeconds"]
16  TOL = 0.10        # default tolerance of the controller: no change while the ratio is within 10% of 1.0
17  SYNC = 15         # default sync period in seconds
18  print(f"request {request}m, limit {limit}m, target {target}% of the request = {request * target / 100:.0f}m per Pod, replicas {lo}..{hi}")
19  print(f"scaleUp policy: at most {up['value']} Pods per {up['periodSeconds']} s; scaleDown stabilization window: {window} s")
20
21  def desired(current, avg_milli):
22      util = avg_milli / request * 100
23      ratio = util / target
24      if abs(ratio - 1.0) <= TOL:
25          return util, ratio, current, "inside the 10% tolerance: no change"
26      raw = math.ceil(current * ratio)
27      return util, ratio, max(lo, min(hi, raw)), f"ceil({current} x {ratio:.3f}) = {raw}" + ("" if lo <= raw <= hi else f", clamped to {max(lo, min(hi, raw))}")
28
29  print("\npart 1: the formula, one decision at a time (average CPU use per Pod in millicores)")
30  print(f"{'replicas':>8} {'avg use':>8} {'util':>6} {'ratio':>6} {'desired':>8}  how")
31  for cur, avg in [(2, 70), (2, 76), (2, 100), (2, 140), (2, 280), (4, 35), (6, 200), (3, 20)]:
32      u, r, d, how = desired(cur, avg)
33      print(f"{cur:>8} {avg:>7}m {u:>5.0f}% {r:>6.2f} {d:>8}  {how}")
34
35  print("\npart 2: a made-up load over 8 minutes, one decision every 15 s (total CPU demand of all Pods together, in millicores)")
36  demand = lambda t: 140 if t < 60 else 560 if t < 180 else 140 if t < 480 else 140
37  replicas, history, last_up = 2, [], -10**9
38  print(f"{'t(s)':>5} {'demand':>7} {'replicas':>8} {'avg use':>8} {'util':>5} {'recommended':>11}  note")
39  for t in range(0, 481, SYNC):
40      avg = min(demand(t) / replicas, limit)       # a Pod cannot use more than its limit
41      u, r, rec, how = desired(replicas, avg)
42      history.append((t, rec)); note = ""
43      if rec > replicas:                           # scale up: at most `value` Pods per period
44          allowed = replicas + up["value"] if t - last_up >= up["periodSeconds"] else replicas
45          if allowed != replicas: last_up = t
46          note = f"scale up, policy allows {allowed}" if allowed != replicas else "wants more, policy says wait"
47          new = min(rec, allowed)
48      elif rec < replicas:                         # scale down: take the highest recommendation of the last `window` seconds
49          stable = max(x for (tt, x) in history if tt > t - window)
50          new = min(replicas, stable)
51          note = "scale down" if new < replicas else f"wants {rec}, window still holds {stable}"
52      else:
53          new = replicas
54      if t % 30 == 0 or note.startswith("scale"):
55          print(f"{t:>5} {demand(t):>6}m {replicas:>8} {avg:>7.0f}m {u:>4.0f}% {rec:>11}  {note}")
56      replicas = new
57  print("(Pod start-up time, unready Pods and missing metrics are ignored here: the real controller treats them with extra rules)")
```

**What each part does:**

- Lines 1 to 4: the label (a teaching simulation), the formula and the usage. Line 5: imports. Lines 6 to 8: read the Deployment and the HPA of the folder.
- Lines 9 to 15: take the CPU request and limit of the first container (`milli` turns `"100m"` into 100 and `"1"` into 1000), the target percentage, the minimum and maximum, the scale-up policy and the scale-down window out of the real files, so the numbers cannot drift from them.
- Lines 16 and 17: the two constants of the real controller that the documentation gives: the tolerance (10 percent) and the check period (15 seconds). Lines 18 and 19: print what was read.
- Lines 21 to 27, `desired`: utilization is the average use divided by the request, the ratio is utilization divided by the target; inside the tolerance the answer is "no change"; otherwise `ceil(current x ratio)`, then clamped between the minimum and the maximum; the text explains which rule applied.
- Lines 29 to 33: part 1, the eight hand-chosen cases of the first table.
- Lines 35 to 57: part 2. `demand` is the made-up load (140m, then 560m from second 60 to 180, then 140m again). Each 15 seconds: the average use per Pod (a Pod cannot use more than its limit), the recommendation, and then the rules of speed. A rise is limited to the policy (2 Pods per 60 seconds, lines 43 to 47). A fall takes the highest recommendation of the last 300 seconds (lines 48 to 51). A line is printed every 30 seconds and whenever something scaled (lines 54 and 55).

**3. The rules about speed, in time.** A second program step runs the same arithmetic every 15 seconds for 8 minutes of a made-up load (a total CPU demand of 140m, then 560m from minute 1 to minute 3, then 140m again), with the scale-up policy and the scale-down window of the HPA file:

```
$ python3 tools/hpa_calc.py . | sed -n '15,50p'
part 2: a made-up load over 8 minutes, one decision every 15 s (total CPU demand of all Pods together, in millicores)
 t(s)  demand replicas  avg use  util recommended  note
    0    140m        2      70m   70%           2  
   30    140m        2      70m   70%           2  
   60    560m        2     280m  280%           6  scale up, policy allows 4
   90    560m        4     140m  140%           6  wants more, policy says wait
  120    560m        4     140m  140%           6  scale up, policy allows 6
  150    560m        6      93m   93%           6  
  180    140m        6      23m   23%           2  wants 2, window still holds 6
  210    140m        6      23m   23%           2  wants 2, window still holds 6
  240    140m        6      23m   23%           2  wants 2, window still holds 6
  270    140m        6      23m   23%           2  wants 2, window still holds 6
  300    140m        6      23m   23%           2  wants 2, window still holds 6
  330    140m        6      23m   23%           2  wants 2, window still holds 6
  360    140m        6      23m   23%           2  wants 2, window still holds 6
  390    140m        6      23m   23%           2  wants 2, window still holds 6
  420    140m        6      23m   23%           2  wants 2, window still holds 6
  450    140m        6      23m   23%           2  wants 2, window still holds 6
  465    140m        6      23m   23%           2  scale down
  480    140m        2      70m   70%           2  
(Pod start-up time, unready Pods and missing metrics are ignored here: the real controller treats them with extra rules)
```

![The HPA over 8 minutes: up fast, down slowly (teaching simulation)](../diagrams/doc13_hpa_timeline.png)

**How to read this output and the diagram.** `demand` is the total CPU the load needs, shared by the Pods (more Pods means less per Pod); `avg use` is per Pod, `util` is that against the 100m request, `recommended` is the formula's answer, and `note` says what the rules did. At 0 and 30 seconds, 2 Pods at 70m: 70 percent, the target, no change. At 60 seconds the demand jumps to 560m: 280m per Pod is 280 percent and the formula asks for 6, but the **scale-up policy** allows only 2 more Pods per minute, so the Pods go from 2 to 4 (`scale up, policy allows 4`). At 90 seconds the policy says wait; at 120 seconds it allows 2 more: 6 Pods. At 150 seconds each Pod uses 93m (93 percent) and the formula would still say 6. **Scale-down** is different: at 180 seconds the load falls and the formula says 2 Pods from then on, but the **stabilization window** takes the highest recommendation of the last 300 seconds, which is still 6 (from before the drop), so the Pods stay at 6 until the last high recommendation (at 165 seconds) is more than 300 seconds old, and the scale-down happens at 465 seconds (`scale down`), straight to 2. The diagram draws this: the amber dashed line is the load, the purple line the Pods; the purple line trails the load going up in two steps and stays high long after the load has gone. This program ignores Pod start-up time, Pods that are not Ready and missing metrics; the real controller has extra rules for those, so the real curve is slower.

**4. What the cluster prints.** The Kubernetes documentation's walkthrough of the autoscaler shows the command and its answer while a test load runs:

```
$ kubectl get hpa php-apache --watch
NAME         REFERENCE                     TARGET       MINPODS   MAXPODS   REPLICAS   AGE
php-apache   Deployment/php-apache/scale   305% / 50%   1         10        1          3m
php-apache   Deployment/php-apache/scale   305% / 50%   1         10        7          3m
php-apache   Deployment/php-apache/scale   0% / 50%     1         10        1          11m
```

*sample from https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale-walkthrough/ , not run here (three outputs of the page joined into one block; the page's own example, with its own names, a target of 50 percent and its own load).*

**How to read this output.** `TARGET 305% / 50%` is `current / target`: the average use is 305 percent of the request where 50 percent is wanted. The formula gives `ceil(1 × 305/50)` = `ceil(6.1)` = 7 and the next line shows `REPLICAS 7`: the page's own numbers agree with the formula. The last line is the same HPA after the load stopped: use 0 percent and the Pods back at 1 (the minimum there). The `--watch` flag keeps the command running and prints a line when something changes. For the Accounts API the command is `kubectl get hpa accounts-api -n accounts-dev`.

**5. Things the HPA cannot do, and traps.**

- **It cannot scale a database.** The HPA targets the Deployment only. The StatefulSet `accounts-db` has one Pod because **a StatefulSet does not replicate a database** ([doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)): three PostgreSQL Pods would be three unrelated databases.
- **It needs the metrics add-on.** Without metrics-server the HPA shows `<unknown>` as its current value and does nothing; `kubectl get hpa` and `describe hpa` show it ([doc 12 section 4](12%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs)).
- **It measures against the request, and the limit interferes.** The request is 100m and the limit 500m ([doc 09 section 8](09%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled)). A Pod may use up to 500m, which is 500 percent of the request, so the HPA can see very high percentages; a Pod above its limit is **throttled** (slowed), and a throttled Pod keeps showing the limit, not the real demand. A request that is too small makes the percentages jump; one that is too large hides load.
- **`replicas` in the Deployment fights the HPA.** The Deployment file says `replicas: 2`. Every `kubectl apply` of that file would set the count back to 2, undoing the HPA's work. For that reason the Helm chart **leaves `replicas` out** when the autoscaler is on ([section 9](13%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)); the real check there shows that this is the **only** difference between the chart and the plain files. In the plain files the usual fix is to remove `replicas` once an HPA owns the Deployment.
- **Start-up time counts.** The Accounts API answered its first request 1.3 to 1.7 seconds after start in the runs of [doc 09](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), so a new Pod is cheap; the delay before it helps is mostly the metrics interval and the scheduling and image pull, not the app.
- **Scaling the nodes is another job.** If the cluster has no room for the new Pods they stay `Pending` ([doc 12 section 7](12%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)); a cluster autoscaler adds nodes, which is the cluster operator's tool and not covered here.

### Connecting back

The simple version said the HPA watches how busy the Pods are and multiplies. The file states the goal (70 percent of 100m), the range (2 to 6) and the speed (2 Pods a minute up, 5 minutes of patience down); the arithmetic table is the multiplication done with real numbers, including the clamps at the ends; the time table shows the shop manager opening counters fast and closing them slowly. The sample from the documentation shows a real cluster's version of the same sum, 305 percent against 50 percent giving 7 Pods.
