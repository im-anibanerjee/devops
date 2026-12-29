# 19 — Kubernetes for the FastAPI app, part 5 of 6: the Helm chart, file by file

Part 4 ([part 4](19%20kubernetes%20for%20the%20fastapi%20app_4.md)) explained what Helm is and showed the hand-made renderer that stands in for it. This part reads the **chart itself**: every file of `kubernetes/accounts-api/chart/accounts-api/`, in full, with the template syntax explained where it first appears, then the program that proves the chart with its default values gives the same objects as the plain files of parts 1 to 3, and one rendered object for prod. The commands of [section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases) (`helm upgrade --install ... --set image.tag=...`) are the ones the pipeline of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) uses on this chart. **Nothing in this part ran in Helm**: the rendered text comes from my own renderer ([section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), point 5), and every place says so.

**Common questions about this part, and where each one is answered:**

- What is in the chart, and what does each file do? → [section 9](#9-the-helm-chart-for-the-accounts-api-file-by-file)
- What do `{{ .Values.x }}`, `include`, `nindent`, `toYaml` and `if` mean in a template? → [section 9](#9-the-helm-chart-for-the-accounts-api-file-by-file)
- What does the dev values file change, and what does the prod one change? → [section 9](#9-the-helm-chart-for-the-accounts-api-file-by-file)
- How do I know the chart gives the same objects as the plain files? → [section 9](#9-the-helm-chart-for-the-accounts-api-file-by-file)
- Why does the prod Deployment have no `replicas` line? → [section 9](#9-the-helm-chart-for-the-accounts-api-file-by-file)
- Why does the Pod template carry a checksum of the ConfigMap? → [section 9](#9-the-helm-chart-for-the-accounts-api-file-by-file)

---

## 9. The Helm chart for the Accounts API, file by file

### Simple version

The chart is the plain files of parts 1 to 3 with the **numbers and names replaced by holes**, plus one file of answers. Open `deployment.yaml` of the chart and you see almost the same text as `20-api-deployment.yaml`, but where the plain file says `replicas: 2` the template says "put the replica count here, unless the autoscaler owns it". A few holes are switches (`if enabled`): no Ingress in a cluster without one, no database if the database lives elsewhere. The chart is not smarter than the plain files; it is the same files made **adjustable**.

### Real-life example

A form letter. The plain files are one finished letter, "Dear Mr. Smith, your appointment is on Monday". The chart is the form: "Dear ____, your appointment is on ____", with a list of the people and days to fill in. To check that the form is right you fill it with Mr. Smith and Monday and compare the result with the finished letter: they must be the same, word for word. Then you can write a hundred letters from the form.

### Real-world use case

The pipeline of [doc 24](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes) calls `helm upgrade --install` once per environment. A change of the memory limit for prod is a two-line edit in `values-prod.yaml`, not a search through eleven files; a new setting of the app is one line in `config:` of `values.yaml`; a new environment is a new small values file. Reviewers of a change see a values diff, which is short and says what changed on purpose.

### Technical deep dive — every file of the chart, then the proof that it equals the plain files

**1. The layout.**

```
chart/accounts-api/
  Chart.yaml            name, chart version, app version
  values.yaml           the defaults (they reproduce the plain files)
  values-dev.yaml       what is different in accounts-dev
  values-prod.yaml      what is different in accounts-prod
  templates/
    _helpers.tpl        shared snippets (labels, image, security settings); not an object
    configmap.yaml  secret.yaml  serviceaccount.yaml  rbac.yaml
    deployment.yaml  service.yaml  ingress.yaml  hpa.yaml  pdb.yaml
    db-service.yaml  db-statefulset.yaml  job-init-db.yaml
```

**What each part does:** `Chart.yaml` and the values files are the **inputs**; `templates/` has one file per kind of object (the Secret file makes three Secrets, the ConfigMap file two, the RBAC file four objects). A file that starts with an underscore (`_helpers.tpl`) holds **named snippets** that other templates call and produces no object of its own.

**2. `Chart.yaml`** (`kubernetes/accounts-api/chart/accounts-api/Chart.yaml`):

```
1  apiVersion: v2
2  name: accounts-api
3  description: the Accounts API (FastAPI) with its PostgreSQL database, scaling and access rules
4  type: application
5  version: 0.1.0
6  appVersion: "1.1"
```

**What each line does:**

- Line 1, `apiVersion: v2`: the chart format of Helm 3 and later. Line 2, `name`: the chart name; the templates use `.Chart.Name` as the name of the Deployment, Service and others, so the chart is **named like the app** and the names agree with doc 12 and doc 14.
- Line 3: a description. Line 4, `type: application`: a chart that installs objects (the other type, `library`, only holds shared templates).
- Line 5, `version: 0.1.0`: the version **of the chart** (change it when templates change). Line 6, `appVersion: "1.1"`: the version **of the app** it deploys, informational; in quotes so YAML reads text, not a number.

**3. `values.yaml`**, the defaults (`kubernetes/accounts-api/chart/accounts-api/values.yaml`):

```
 1  # default values: they render the same objects as the plain files 00 to 40 in the folder above (see tools/compare_chart.py)
 2  # every environment overrides only what differs: values-dev.yaml, values-prod.yaml, or --set on the command line
 3
 4  image:
 5    repository: artifactory.example.com/docker-virtual/accounts-api
 6    tag: "1.1"                       # the pipeline sets this: --set image.tag=44-1dcebe6
 7    pullPolicy: IfNotPresent
 8  imagePullSecret: artifactory-pull
 9
10  replicaCount: 2                    # ignored while autoscaling.enabled is true
11
12  resources:
13    requests:
14      cpu: 100m
15      memory: 128Mi
16    limits:
17      cpu: 500m
18      memory: 256Mi
19
20  # settings that are not secret: they become the ConfigMap accounts-api-config
21  config:
22    ALGORITHM: "HS256"
23    ACCESS_TOKEN_EXPIRE_MINUTES: "30"
24    WEBHOOK_TOLERANCE_SECONDS: "300"
25    WEBHOOK_MAX_ATTEMPTS: "5"
26    WEBHOOK_RETRY_BASE_SECONDS: "2"
27
28  # secrets: every value below is made up. create: false means the Secrets already exist (made by a secret manager or by hand)
29  secrets:
30    create: true
31    apiSecretsName: accounts-api-secrets
32    dbSecretsName: accounts-db-credentials
33    secretKey: made-up-secret-key-change-me
34    validApiKey: made-up-api-key
35    webhookSecret: made-up-webhook-secret
36    dbPassword: testpw-not-real
37    registryAuth: '{"auths":{"artifactory.example.com":{"username":"ci-user","password":"made-up-token"}}}'
38
39  service:
40    port: 80
41
42  ingress:
43    enabled: true
44    className: nginx                 # whatever controller the cluster runs
45    host: accounts.example.test
46    tlsSecret: accounts-tls
47
48  autoscaling:
49    enabled: true
50    minReplicas: 2
51    maxReplicas: 6
52    targetCPUUtilizationPercentage: 70
53    scaleDownWindowSeconds: 300
54
55  pdb:
56    enabled: false                   # PodDisruptionBudget: only worth it with 3 or more replicas
57    minAvailable: 2
58
59  initJob:
60    enabled: true
61    waitSeconds: 60
62
63  db:
64    enabled: true                    # false when the database is outside the cluster
65    image: postgres:16
66    storage: 1Gi
67    storageClassName: ""             # empty: the default class of the cluster
68    user: accounts
69    name: accounts
70    resources:
71      requests:
72        cpu: 100m
73        memory: 256Mi
74      limits:
75        memory: 512Mi
76
77  rbac:
78    create: true
79    developersGroup: accounts-developers
```

**What each part does:**

- Lines 1 and 2: the contract: **the defaults render the same objects as the plain files**; an environment overrides only what differs.
- Lines 4 to 8: the image. `repository` and `tag` are joined as `repository:tag` by a helper; **the tag is what the pipeline overrides** with `--set image.tag=44-1dcebe6` (line 6's comment); `pullPolicy`; and the name of the pull Secret.
- Line 10: `replicaCount: 2`, **ignored while `autoscaling.enabled` is true** (the Deployment template leaves `replicas` out then). Lines 12 to 18: the resources of [doc 12](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled), one block that `toYaml` copies into the Deployment as it is.
- Lines 20 to 26: `config`: the five non-secret settings; the ConfigMap template loops over whatever keys are here, so a new setting is one new line. Lines 28 to 37: `secrets`: **`create: true` makes the chart create the three Secrets from the made-up values below**; `false` means they already exist (made by a secret manager) and the chart only refers to them by name. All values are made up, and line 28 says so.
- Lines 39 and 40: the Service port. Lines 42 to 46: the Ingress: on or off, the class (a comment repeats that it is whatever controller the cluster runs), the host and the TLS Secret name.
- Lines 48 to 53: the autoscaler (range 2 to 6, target 70 percent, the 300-second scale-down window of [section 4](19%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler)). Lines 55 to 57: the PodDisruptionBudget, **off by default** because it only makes sense with three or more replicas. Lines 59 to 61: the schema Job, on, waiting up to 60 seconds.
- Lines 63 to 75: the database: `enabled: true` (false when PostgreSQL runs outside the cluster), the image `postgres:16`, a 1 Gi disk, an empty `storageClassName` (meaning the cluster's default class), the user and database name `accounts`, and its resources. Lines 77 to 79: RBAC on, and the name of the developers' group.

**4. The two environment files.** `values-dev.yaml` (`kubernetes/accounts-api/chart/accounts-api/values-dev.yaml`):

```
 1  # accounts-dev: small and cheap, the pipeline deploys here first
 2  replicaCount: 1
 3  autoscaling:
 4    enabled: false
 5  ingress:
 6    host: accounts-dev.example.test
 7    tlsSecret: accounts-dev-tls
 8  resources:
 9    requests:
10      cpu: 50m
11      memory: 128Mi
12    limits:
13      cpu: 500m
14      memory: 256Mi
```

**What each line does:** line 1: a comment. Line 2: one replica. Lines 3 and 4: **no autoscaler** (`enabled: false`); this is why dev renders 16 objects, not 17. Lines 5 to 7: the dev host name and its own TLS Secret. Lines 8 to 14: half the CPU request (50m) and the same memory as the default. Only the keys written here replace the defaults; every other key keeps the value of `values.yaml`.

`values-prod.yaml` (`kubernetes/accounts-api/chart/accounts-api/values-prod.yaml`):

```
 1  # accounts-prod: three or more Pods, autoscaling, a disruption budget, a bigger disk, secrets created outside Helm
 2  replicaCount: 3
 3  autoscaling:
 4    enabled: true
 5    minReplicas: 3
 6    maxReplicas: 10
 7  pdb:
 8    enabled: true
 9    minAvailable: 2
10  secrets:
11    create: false                    # the Secrets are made by the secret manager, never by this chart
12  resources:
13    requests:
14      cpu: 250m
15      memory: 256Mi
16    limits:
17      cpu: "1"
18      memory: 512Mi
19  db:
20    storage: 10Gi
21    resources:
22      requests:
23        cpu: 500m
24        memory: 1Gi
25      limits:
26        memory: 2Gi
```

**What each line does:** line 1: a comment. Line 2: three replicas (**ignored** because the autoscaler is on; it documents the intent). Lines 3 to 6: autoscaling on, between **3 and 10** Pods. Lines 7 to 9: the disruption budget on, at least 2 Pods available during a voluntary disruption such as a node drain. Lines 10 and 11: **`secrets.create: false`**: in production the chart creates no Secret; the three it refers to by name must already exist, made by the secret manager ([section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). Lines 12 to 18: a bigger request (250m, 256 Mi) and limits (CPU `"1"`, in quotes so that YAML reads the text `1`, and 512 Mi). Lines 19 to 26: a 10 Gi disk and bigger resources for the database.

**5. The Go template language in five minutes.** Everything between `{{` and `}}` in a template is an **action**; everything outside is copied as it is. The pieces used by this chart:

| piece | meaning | example in this chart |
|---|---|---|
| `{{ .Values.x.y }}` | a value from the merged values (defaults, `-f`, `--set`) | `{{ .Values.service.port }}` |
| `{{ .Chart.Name }}`, `{{ .Release.Name }}`, `{{ .Release.Namespace }}` | facts about the chart and the release | the Deployment name; the RoleBinding subject namespace |
| `{{- ... }}` | the dash removes the blank space (including the newline) before the action | keeps the YAML free of empty lines |
| `{{- if COND }} ... {{- end }}` | include the lines only if the condition is true | the Ingress, HPA, PDB, Secrets, database |
| `{{- range $k, $v := .Values.config }}` | repeat for every key and value of a map | the keys of the ConfigMap |
| `{{- with .Values.x }}` | run the block only if the value is not empty, and inside it `.` means that value | the optional `storageClassName` |
| `{{ define "name" }}` and `{{ include "name" . }}` | a named snippet, and a call of it; the dot passes the context along | the shared labels |
| `{{ ... \| quote }}` | the pipe passes a value to a function; `quote` wraps it in double quotes | every ConfigMap value |
| `{{ toYaml X \| nindent N }}` | turn a map into YAML text, start a new line and indent it N spaces | the resources block |
| `{{/* ... */}}` | a comment | the helper file |

These are the rules of Go's `text/template` package plus functions Helm adds; the doc rendered them with the same package ([section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), point 5).

**6. `_helpers.tpl`** (`kubernetes/accounts-api/chart/accounts-api/templates/_helpers.tpl`):

```
 1  {{/* labels every object gets (the selector labels are NOT here: a selector can never change) */}}
 2  {{- define "accounts-api.commonLabels" -}}
 3  app.kubernetes.io/part-of: accounts
 4  app.kubernetes.io/instance: {{ .Release.Name }}
 5  app.kubernetes.io/managed-by: {{ .Release.Service }}
 6  helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
 7  {{- end }}
 8
 9  {{/* the whole image reference */}}
10  {{- define "accounts-api.image" -}}
11  {{ .Values.image.repository }}:{{ .Values.image.tag }}
12  {{- end }}
13
14  {{/* the pod security settings of doc 12, used by the API and the Job */}}
15  {{- define "accounts-api.podSecurity" -}}
16  runAsNonRoot: true
17  runAsUser: 10001
18  runAsGroup: 10001
19  seccompProfile:
20    type: RuntimeDefault
21  {{- end }}
```

**What each line does:**

- Line 1: a comment saying why the **selector** labels are not in this helper: a selector can never change after creation, so those labels are written out in each file.
- Lines 2 to 7: the snippet `accounts-api.commonLabels`: the series' `part-of` label plus three that Helm charts conventionally add: `app.kubernetes.io/instance` (the release name), `app.kubernetes.io/managed-by` (`Helm`) and `helm.sh/chart` (the chart name and version, joined by `printf`). The dashes `{{-` and `-}}` keep the output to exactly four lines.
- Lines 9 to 12: `accounts-api.image` joins `repository` and `tag` with a colon: one place to change if the image reference ever changes shape.
- Lines 14 to 21: `accounts-api.podSecurity`: the Pod security settings of [doc 05](05%20docker%20security%20and%20production_4.md#9-the-hardened-accounts-api-image-and-compose-file) (non-root, user and group 10001, the default seccomp profile), written once and used by **both** the API and the Job, so they cannot drift apart.

**7. `deployment.yaml`**, the largest (`kubernetes/accounts-api/chart/accounts-api/templates/deployment.yaml`):

```
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: {{ .Chart.Name }}
 5    labels:
 6      app.kubernetes.io/name: {{ .Chart.Name }}
 7      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 8  spec:
 9    {{- if not .Values.autoscaling.enabled }}
10    replicas: {{ .Values.replicaCount }}
11    {{- end }}
12    revisionHistoryLimit: 5
13    strategy:
14      type: RollingUpdate
15      rollingUpdate:
16        maxSurge: 1
17        maxUnavailable: 0
18    selector:
19      matchLabels:
20        app.kubernetes.io/name: {{ .Chart.Name }}
21    template:
22      metadata:
23        labels:
24          app.kubernetes.io/name: {{ .Chart.Name }}
25          app.kubernetes.io/version: {{ .Values.image.tag | quote }}
26          {{- include "accounts-api.commonLabels" . | nindent 8 }}
27        annotations:
28          checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
29      spec:
30        serviceAccountName: {{ .Chart.Name }}
31        automountServiceAccountToken: false
32        imagePullSecrets:
33          - name: {{ .Values.imagePullSecret }}
34        terminationGracePeriodSeconds: 30
35        securityContext:
36          {{- include "accounts-api.podSecurity" . | nindent 8 }}
37        containers:
38          - name: {{ .Chart.Name }}
39            image: {{ include "accounts-api.image" . }}
40            imagePullPolicy: {{ .Values.image.pullPolicy }}
41            ports:
42              - name: http
43                containerPort: 8000
44            envFrom:
45              - configMapRef:
46                  name: {{ .Chart.Name }}-config
47              - secretRef:
48                  name: {{ .Values.secrets.apiSecretsName }}
49            resources:
50              {{- toYaml .Values.resources | nindent 12 }}
51            startupProbe:
52              httpGet:
53                path: /docs
54                port: http
55              periodSeconds: 2
56              timeoutSeconds: 2
57              failureThreshold: 30
58            readinessProbe:
59              httpGet:
60                path: /docs
61                port: http
62              periodSeconds: 5
63              timeoutSeconds: 2
64              failureThreshold: 3
65            livenessProbe:
66              httpGet:
67                path: /docs
68                port: http
69              periodSeconds: 10
70              timeoutSeconds: 2
71              failureThreshold: 3
72            securityContext:
73              allowPrivilegeEscalation: false
74              readOnlyRootFilesystem: true
75              capabilities:
76                drop: ["ALL"]
77            volumeMounts:
78              - name: tmp
79                mountPath: /tmp
80        volumes:
81          - name: tmp
82            emptyDir:
83              sizeLimit: 16Mi
```

**What each line does:**

- Lines 1 to 7: the same header as the plain file, with the name taken from `.Chart.Name` and the two common labels; line 7 calls the helper and indents its four lines by four spaces (`nindent 4`).
- Lines 9 to 11: **the `replicas` line exists only if the autoscaler is off.** With `autoscaling.enabled: true` the line is absent, so a later `helm upgrade` does not set the count back to the chart's number and fight the HPA ([section 4](19%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) point 5). This is the only difference from the plain files in the proof below.
- Lines 12 to 20: revision history, the rolling-update settings and the selector, unchanged from the plain file.
- Lines 21 to 26: the Pod template's labels: the selector label, the **version label from the image tag** (`quote` keeps `44-1dcebe6` text), and the common labels.
- Lines 27 and 28: **the checksum annotation**. `include (print $.Template.BasePath "/configmap.yaml") .` renders the ConfigMap template as text, and `sha256sum` hashes it. If a value of `config:` changes, the hash changes, the Pod template changes and Kubernetes starts a rolling update, so the Pods pick up the new environment ([section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) point 6; the run below shows it).
- Lines 29 to 36: the ServiceAccount (no token), the pull secret, the stop time and the security settings from the helper (`nindent 8`).
- Lines 37 to 50: the container; its name is `.Chart.Name`, **which is `accounts-api`, the name the pipeline's `kubectl set image deployment/accounts-api accounts-api=...` needs**. The image comes from the helper, the port is named `http`, `envFrom` refers to `accounts-api-config` (built from the chart name) and to the Secret named in `secrets.apiSecretsName`, and the resources are `toYaml .Values.resources` indented by twelve spaces.
- Lines 51 to 83: the three probes, the container security settings and the `/tmp` volume, copied from the plain file without any hole: **nothing in them is environment-specific**.

**8. `configmap.yaml`, `secret.yaml` and `serviceaccount.yaml`.** The first (`templates/configmap.yaml`):

```
 1  apiVersion: v1
 2  kind: ConfigMap
 3  metadata:
 4    name: {{ .Chart.Name }}-config
 5    labels:
 6      app.kubernetes.io/name: {{ .Chart.Name }}
 7      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 8  data:
 9    {{- range $key, $value := .Values.config }}
10    {{ $key }}: {{ $value | quote }}
11    {{- end }}
12  ---
13  {{- if .Values.db.enabled }}
14  apiVersion: v1
15  kind: ConfigMap
16  metadata:
17    name: accounts-db-config
18    labels:
19      app.kubernetes.io/name: accounts-db
20      {{- include "accounts-api.commonLabels" . | nindent 4 }}
21  data:
22    POSTGRES_USER: {{ .Values.db.user | quote }}
23    POSTGRES_DB: {{ .Values.db.name | quote }}
24  {{- end }}
```

**What each line does:** lines 1 to 7: the app's ConfigMap, named `accounts-api-config`. Lines 8 to 11: **`range`** walks every key of `.Values.config`, and each line is `KEY: "value"` with `quote`; a new setting needs no template change. Line 12: the document separator. Lines 13 to 24: the **database's** ConfigMap, only if `db.enabled`, with the user and the database name from the values.

The second (`templates/secret.yaml`):

```
 1  {{- if .Values.secrets.create }}
 2  apiVersion: v1
 3  kind: Secret
 4  metadata:
 5    name: {{ .Values.secrets.apiSecretsName }}
 6    labels:
 7      app.kubernetes.io/name: {{ .Chart.Name }}
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  type: Opaque
10  stringData:
11    SECRET_KEY: {{ .Values.secrets.secretKey | quote }}
12    VALID_API_KEY: {{ .Values.secrets.validApiKey | quote }}
13    WEBHOOK_SECRET: {{ .Values.secrets.webhookSecret | quote }}
14    DATABASE_URL: {{ printf "postgresql+asyncpg://%s:%s@accounts-db:5432/%s" .Values.db.user .Values.secrets.dbPassword .Values.db.name | quote }}
15  ---
16  apiVersion: v1
17  kind: Secret
18  metadata:
19    name: {{ .Values.secrets.dbSecretsName }}
20    labels:
21      app.kubernetes.io/name: accounts-db
22      {{- include "accounts-api.commonLabels" . | nindent 4 }}
23  type: Opaque
24  stringData:
25    POSTGRES_PASSWORD: {{ .Values.secrets.dbPassword | quote }}
26  ---
27  apiVersion: v1
28  kind: Secret
29  metadata:
30    name: {{ .Values.imagePullSecret }}
31    labels:
32      {{- include "accounts-api.commonLabels" . | nindent 4 }}
33  type: kubernetes.io/dockerconfigjson
34  stringData:
35    .dockerconfigjson: {{ .Values.secrets.registryAuth | squote }}
36  {{- end }}
```

**What each line does:** line 1 and the last line (36): **the whole file is switched off when `secrets.create` is false**, which is the prod case. Lines 2 to 14: the API's Secret; **line 14 builds `DATABASE_URL`** with `printf` from the user, the password and the database name, so the password is written **once** in the values and cannot differ between the URL and the database's own Secret (the weak point noted in [section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app)). Lines 16 to 25: the database's Secret with the same password. Lines 27 to 35: the registry pull Secret; `squote` wraps the JSON in single quotes so its double quotes survive.

The third (`templates/serviceaccount.yaml`):

```
1  apiVersion: v1
2  kind: ServiceAccount
3  metadata:
4    name: {{ .Chart.Name }}
5    labels:
6      app.kubernetes.io/name: {{ .Chart.Name }}
7      {{- include "accounts-api.commonLabels" . | nindent 4 }}
8  automountServiceAccountToken: false
```

**What each line does:** the ServiceAccount of the app, named like the chart, with the labels and the line `automountServiceAccountToken: false` (no Kubernetes API token inside the Pods, [section 6](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts)).

**9. `service.yaml`, `ingress.yaml`, `hpa.yaml`, `pdb.yaml`.** `templates/service.yaml`:

```
 1  apiVersion: v1
 2  kind: Service
 3  metadata:
 4    name: {{ .Chart.Name }}
 5    labels:
 6      app.kubernetes.io/name: {{ .Chart.Name }}
 7      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 8  spec:
 9    type: ClusterIP
10    selector:
11      app.kubernetes.io/name: {{ .Chart.Name }}
12    ports:
13      - name: http
14        protocol: TCP
15        port: {{ .Values.service.port }}
16        targetPort: 8000
```

**What each line does:** a `ClusterIP` Service named `accounts-api` whose selector is the one selector label; the **Service port comes from the values** (line 15, default 80) and the `targetPort` is the fixed container port 8000 (line 16), which the cross-check of [section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) ties to the Deployment.

`templates/ingress.yaml`:

```
 1  {{- if .Values.ingress.enabled }}
 2  apiVersion: networking.k8s.io/v1
 3  kind: Ingress
 4  metadata:
 5    name: {{ .Chart.Name }}
 6    labels:
 7      app.kubernetes.io/name: {{ .Chart.Name }}
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  spec:
10    ingressClassName: {{ .Values.ingress.className }}
11    {{- if .Values.ingress.tlsSecret }}
12    tls:
13      - hosts:
14          - {{ .Values.ingress.host }}
15        secretName: {{ .Values.ingress.tlsSecret }}
16    {{- end }}
17    rules:
18      - host: {{ .Values.ingress.host }}
19        http:
20          paths:
21            - path: /
22              pathType: Prefix
23              backend:
24                service:
25                  name: {{ .Chart.Name }}
26                  port:
27                    name: http
28  {{- end }}
```

**What each line does:** lines 1 and 28 make the Ingress optional (`ingress.enabled`). Line 10: the class from the values; the class `nginx` is **whatever controller the cluster runs** ([doc 14 section 7](14%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)). Lines 11 to 16: the `tls` block appears only if a TLS Secret name is set; an Ingress without TLS is also valid. Lines 17 to 27: one rule, host from the values, path `/` as a `Prefix`, backend the Service `accounts-api` by the port **name** `http` (so a port number change in the Service does not break it).

`templates/hpa.yaml`:

```
 1  {{- if .Values.autoscaling.enabled }}
 2  apiVersion: autoscaling/v2
 3  kind: HorizontalPodAutoscaler
 4  metadata:
 5    name: {{ .Chart.Name }}
 6    labels:
 7      app.kubernetes.io/name: {{ .Chart.Name }}
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  spec:
10    scaleTargetRef:
11      apiVersion: apps/v1
12      kind: Deployment
13      name: {{ .Chart.Name }}
14    minReplicas: {{ .Values.autoscaling.minReplicas }}
15    maxReplicas: {{ .Values.autoscaling.maxReplicas }}
16    metrics:
17      - type: Resource
18        resource:
19          name: cpu
20          target:
21            type: Utilization
22            averageUtilization: {{ .Values.autoscaling.targetCPUUtilizationPercentage }}
23    behavior:
24      scaleUp:
25        policies:
26          - type: Pods
27            value: 2
28            periodSeconds: 60
29      scaleDown:
30        stabilizationWindowSeconds: {{ .Values.autoscaling.scaleDownWindowSeconds }}
31  {{- end }}
```

**What each line does:** the HPA of [section 4](19%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler) as a template: switched on by `autoscaling.enabled` (lines 1 and 31); the target is the Deployment, the range comes from `minReplicas` and `maxReplicas` (lines 14 and 15), the CPU target from `targetCPUUtilizationPercentage` (line 22), and the scale-down window from `scaleDownWindowSeconds` (line 30). The scale-up policy (2 Pods per 60 seconds, lines 24 to 28) is fixed text.

`templates/pdb.yaml`:

```
 1  {{- if .Values.pdb.enabled }}
 2  apiVersion: policy/v1
 3  kind: PodDisruptionBudget
 4  metadata:
 5    name: {{ .Chart.Name }}
 6    labels:
 7      app.kubernetes.io/name: {{ .Chart.Name }}
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  spec:
10    minAvailable: {{ .Values.pdb.minAvailable }}
11    selector:
12      matchLabels:
13        app.kubernetes.io/name: {{ .Chart.Name }}
14  {{- end }}
```

**What each line does:** a `PodDisruptionBudget` (API group `policy/v1`), only when `pdb.enabled` (prod). `minAvailable` is the number of Pods that must stay available during a **voluntary** disruption such as a node drain or an upgrade of the cluster; the selector is the API's label. It does not protect against crashes or node failures.

**10. `db-service.yaml`, `db-statefulset.yaml`, `job-init-db.yaml`, `rbac.yaml`.** `templates/db-service.yaml`:

```
 1  {{- if .Values.db.enabled }}
 2  apiVersion: v1
 3  kind: Service
 4  metadata:
 5    name: accounts-db
 6    labels:
 7      app.kubernetes.io/name: accounts-db
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  spec:
10    clusterIP: None
11    selector:
12      app.kubernetes.io/name: accounts-db
13    ports:
14      - name: postgres
15        protocol: TCP
16        port: 5432
17        targetPort: 5432
18  {{- end }}
```

**What each line does:** the headless Service of the database ([doc 14 section 6](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)), only when `db.enabled`: no virtual IP (`clusterIP: None`), port 5432. All fixed text: nothing about the database service changes between environments.

`templates/db-statefulset.yaml`:

```
 1  {{- if .Values.db.enabled }}
 2  apiVersion: apps/v1
 3  kind: StatefulSet
 4  metadata:
 5    name: accounts-db
 6    labels:
 7      app.kubernetes.io/name: accounts-db
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  spec:
10    serviceName: accounts-db
11    replicas: 1
12    podManagementPolicy: OrderedReady
13    selector:
14      matchLabels:
15        app.kubernetes.io/name: accounts-db
16    template:
17      metadata:
18        labels:
19          app.kubernetes.io/name: accounts-db
20          {{- include "accounts-api.commonLabels" . | nindent 8 }}
21      spec:
22        terminationGracePeriodSeconds: 60
23        containers:
24          - name: postgres
25            image: {{ .Values.db.image }}
26            ports:
27              - name: postgres
28                containerPort: 5432
29            envFrom:
30              - configMapRef:
31                  name: accounts-db-config
32            env:
33              - name: POSTGRES_PASSWORD
34                valueFrom:
35                  secretKeyRef:
36                    name: {{ .Values.secrets.dbSecretsName }}
37                    key: POSTGRES_PASSWORD
38              - name: PGDATA
39                value: /var/lib/postgresql/data/pgdata
40            readinessProbe:
41              exec:
42                command: ["pg_isready", "-h", "127.0.0.1", "-U", {{ .Values.db.user | quote }}, "-d", {{ .Values.db.name | quote }}]
43              initialDelaySeconds: 5
44              periodSeconds: 5
45            resources:
46              {{- toYaml .Values.db.resources | nindent 12 }}
47            volumeMounts:
48              - name: data
49                mountPath: /var/lib/postgresql/data
50    volumeClaimTemplates:
51      - metadata:
52          name: data
53        spec:
54          accessModes: ["ReadWriteOnce"]
55          {{- with .Values.db.storageClassName }}
56          storageClassName: {{ . }}
57          {{- end }}
58          resources:
59            requests:
60              storage: {{ .Values.db.storage }}
61  {{- end }}
```

**What each line does:** the StatefulSet of [doc 16](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) as a template, only when `db.enabled`. Values appear where an environment differs: the image (line 25), the name of the Secret that holds the password (line 36), the user and database in the `pg_isready` probe (line 42), the resources with `toYaml` (line 46) and the disk size (line 60). **Lines 55 to 57: `with .Values.db.storageClassName`** writes the `storageClassName` line only if the value is not empty, so the default is the cluster's default class. The `PGDATA` sub-folder and the `127.0.0.1` probe are the findings of docs 04 and 16, kept.

`templates/job-init-db.yaml`:

```
 1  {{- if .Values.initJob.enabled }}
 2  # a Helm hook: runs AFTER the install or upgrade, once the ConfigMap, Secret and Deployment exist.
 3  # a pre-install hook would run before the Secret exists and could not read DATABASE_URL
 4  apiVersion: batch/v1
 5  kind: Job
 6  metadata:
 7    name: accounts-db-init
 8    labels:
 9      app.kubernetes.io/name: accounts-db-init
10      {{- include "accounts-api.commonLabels" . | nindent 4 }}
11    annotations:
12      helm.sh/hook: post-install,post-upgrade
13      helm.sh/hook-weight: "0"
14      helm.sh/hook-delete-policy: before-hook-creation,hook-succeeded
15  spec:
16    backoffLimit: 4
17    activeDeadlineSeconds: 300
18    ttlSecondsAfterFinished: 600
19    template:
20      metadata:
21        labels:
22          app.kubernetes.io/name: accounts-db-init
23          {{- include "accounts-api.commonLabels" . | nindent 8 }}
24      spec:
25        restartPolicy: OnFailure
26        serviceAccountName: {{ .Chart.Name }}
27        automountServiceAccountToken: false
28        imagePullSecrets:
29          - name: {{ .Values.imagePullSecret }}
30        securityContext:
31          {{- include "accounts-api.podSecurity" . | nindent 8 }}
32        containers:
33          - name: init-db
34            image: {{ include "accounts-api.image" . }}
35            command: ["python3", "init_db.py", "--wait", {{ .Values.initJob.waitSeconds | quote }}]
36            env:
37              - name: DATABASE_URL
38                valueFrom:
39                  secretKeyRef:
40                    name: {{ .Values.secrets.apiSecretsName }}
41                    key: DATABASE_URL
42            resources:
43              requests:
44                cpu: 50m
45                memory: 96Mi
46              limits:
47                memory: 192Mi
48            securityContext:
49              allowPrivilegeEscalation: false
50              readOnlyRootFilesystem: true
51              capabilities:
52                drop: ["ALL"]
53  {{- end }}
```

**What each line does:**

- Lines 1 and 53: the Job exists only if `initJob.enabled`. Lines 2 and 3: a comment about the hook type.
- Lines 11 to 14: the three **hook annotations**: run after install and after upgrade (`post-install,post-upgrade`), weight 0, and delete the previous Job before creating a new one and delete this one when it succeeds (`before-hook-creation,hook-succeeded`). They solve the "a Job cannot be edited" problem of [section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version) ([section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), point 3). When the file is applied with plain `kubectl`, the annotations do nothing.
- Lines 15 to 52: the Job of the plain file, with the image from the same helper as the Deployment (**one tag for both**), the pull secret and ServiceAccount, the security settings from the helper, and the wait time from `initJob.waitSeconds` (line 35: `quote` makes it the text `"60"`, which is what a command-line argument must be).

`templates/rbac.yaml`:

```
 1  {{- if .Values.rbac.create }}
 2  apiVersion: v1
 3  kind: ServiceAccount
 4  metadata:
 5    name: jenkins-deployer
 6    labels:
 7      app.kubernetes.io/name: jenkins-deployer
 8      {{- include "accounts-api.commonLabels" . | nindent 4 }}
 9  ---
10  apiVersion: rbac.authorization.k8s.io/v1
11  kind: Role
12  metadata:
13    name: deployer
14    labels:
15      {{- include "accounts-api.commonLabels" . | nindent 4 }}
16  rules:
17    - apiGroups: ["apps"]
18      resources: ["deployments"]
19      verbs: ["get", "list", "watch", "patch"]
20    - apiGroups: ["apps"]
21      resources: ["replicasets"]
22      verbs: ["get", "list", "watch"]
23    - apiGroups: [""]
24      resources: ["pods", "pods/log", "events"]
25      verbs: ["get", "list", "watch"]
26    - apiGroups: ["batch"]
27      resources: ["jobs"]
28      verbs: ["get", "list", "watch", "create", "delete"]
29  ---
30  apiVersion: rbac.authorization.k8s.io/v1
31  kind: RoleBinding
32  metadata:
33    name: jenkins-deployer-is-deployer
34    labels:
35      {{- include "accounts-api.commonLabels" . | nindent 4 }}
36  subjects:
37    - kind: ServiceAccount
38      name: jenkins-deployer
39      namespace: {{ .Release.Namespace }}
40  roleRef:
41    apiGroup: rbac.authorization.k8s.io
42    kind: Role
43    name: deployer
44  ---
45  apiVersion: rbac.authorization.k8s.io/v1
46  kind: RoleBinding
47  metadata:
48    name: developers-can-view
49    labels:
50      {{- include "accounts-api.commonLabels" . | nindent 4 }}
51  subjects:
52    - kind: Group
53      name: {{ .Values.rbac.developersGroup }}
54      apiGroup: rbac.authorization.k8s.io
55  roleRef:
56    apiGroup: rbac.authorization.k8s.io
57    kind: ClusterRole
58    name: view
59  {{- end }}
```

**What each line does:** the four RBAC objects of [section 6](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts) in one file, switched by `rbac.create`. **Line 39 is the one hole that matters: the RoleBinding's subject namespace is `.Release.Namespace`**, so the same chart gives `accounts-dev` in dev and `accounts-prod` in prod, which the plain file could not do without `sed`. Line 53 takes the group name from the values.

**11. The proof: the chart with its defaults equals the plain files.** `tools/compare_chart.py` renders the chart (with my renderer) for `accounts-dev` with the default values, loads the plain files, and compares every object field by field. In full (`kubernetes/accounts-api/tools/compare_chart.py`):

```
 1  # real check, no cluster: does the chart, rendered with its DEFAULT values for the namespace accounts-dev (by my own renderer,
 2  # not by Helm), give the same objects as the plain files of the folder? differences are printed one by one.
 3  # the labels Helm-style charts add (instance, managed-by, helm.sh/chart) are removed before comparing, and said so.
 4  # usage: python3 compare_chart.py MANIFEST_DIR
 5  import sys, glob, subprocess, yaml, copy, os, json
 6  D = os.path.abspath(sys.argv[1])
 7  here = os.path.dirname(os.path.abspath(__file__))
 8  rendered = subprocess.run([sys.executable, f"{here}/helm_render.py", f"{D}/chart/accounts-api", "--namespace", "accounts-dev"], capture_output=True, text=True, check=True).stdout
 9  chart_docs = {(d["kind"], d["metadata"]["name"]): d for d in yaml.safe_load_all(rendered) if d}
10  plain = {}
11  for f in sorted(glob.glob(f"{D}/*.yaml")):
12      for d in yaml.safe_load_all(open(f)):
13          if d and d["kind"] != "Namespace": plain[(d["kind"], d["metadata"]["name"])] = (os.path.basename(f), d)
14  ADDED = {"app.kubernetes.io/instance", "app.kubernetes.io/managed-by", "helm.sh/chart"}
15  def strip(x):
16      if isinstance(x, dict):
17          return {k: strip(v) for k, v in x.items() if not (k == "labels" and isinstance(v, dict) and False)} | ({"labels": {k: v for k, v in x["labels"].items() if k not in ADDED}} if isinstance(x.get("labels"), dict) else {})
18      if isinstance(x, list): return [strip(i) for i in x]
19      return x
20  def diff(a, b, path=""):
21      out = []
22      if isinstance(a, dict) and isinstance(b, dict):
23          for k in sorted(set(a) | set(b)):
24              if k not in a: out.append(f"{path}/{k}: only in the chart output: {json.dumps(b[k])[:90]}")
25              elif k not in b: out.append(f"{path}/{k}: only in the plain file: {json.dumps(a[k])[:90]}")
26              else: out += diff(a[k], b[k], f"{path}/{k}")
27      elif isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
28          for i, (x, y) in enumerate(zip(a, b)): out += diff(x, y, f"{path}[{i}]")
29      elif a != b: out.append(f"{path}: plain {json.dumps(a)[:70]} against chart {json.dumps(b)[:70]}")
30      return out
31  print(f"plain files: {len(plain)} objects; chart default render: {len(chart_docs)} objects")
32  for key in sorted(set(plain) | set(chart_docs)):
33      if key not in chart_docs: print(f"{key[0]}/{key[1]}: only in the plain files"); continue
34      if key not in plain: print(f"{key[0]}/{key[1]}: only in the chart"); continue
35      fname, p = plain[key]; c = chart_docs[key]
36      p, c = copy.deepcopy(strip(p)), copy.deepcopy(strip(c))
37      if key[0] == "Job":                                    # the chart adds hook annotations to the Job
38          c["metadata"].pop("annotations", None)
39      c.get("spec", {}).get("template", {}).get("metadata", {}).pop("annotations", None)   # checksum/config on the Pod template
40      d = diff(p, c)
41      print(f"{key[0]}/{key[1]:28} {'same' if not d else str(len(d)) + ' difference(s)'}")
42      for line in d: print("     ", line)
```

**What each part does:**

- Lines 1 to 4: the purpose and what is **removed before comparing**: the three labels that a Helm chart adds. Lines 6 to 9: render the chart for `accounts-dev` and index its objects by `(kind, name)`.
- Lines 10 to 13: load the plain files (skipping the Namespace objects, which are not part of the chart). Line 14 and lines 15 to 19: `strip` removes the three Helm labels from any `labels` map, so they do not count as differences.
- Lines 20 to 30, `diff`: compare two values recursively. For maps, every key is compared and a key present on one side only is reported; for lists of the same length, item by item; otherwise the two values are reported if they differ.
- Lines 31 to 34: print the numbers of objects and report an object that exists on one side only. Lines 35 to 39: compare each pair; **two things are removed on purpose**: the hook annotations of the Job (line 37 and 38) and the checksum annotation of the Pod template (line 39), because the plain files cannot have them.
- Lines 40 to 42: print `same`, or the number of differences and each one.

```
$ python3 tools/compare_chart.py .
plain files: 17 objects; chart default render: 17 objects
ConfigMap/accounts-api-config          same
ConfigMap/accounts-db-config           same
Deployment/accounts-api                 1 difference(s)
      /spec/replicas: only in the plain file: 2
HorizontalPodAutoscaler/accounts-api                 same
Ingress/accounts-api                 same
Job/accounts-db-init             same
Role/deployer                     same
RoleBinding/developers-can-view          same
RoleBinding/jenkins-deployer-is-deployer same
Secret/accounts-api-secrets         same
Secret/accounts-db-credentials      same
Secret/artifactory-pull             same
Service/accounts-api                 same
Service/accounts-db                  same
ServiceAccount/accounts-api                 same
ServiceAccount/jenkins-deployer             same
StatefulSet/accounts-db                  same
```

**How to read this output.** The first line says there are 17 objects on each side. Then one line per object: **sixteen are `same`**, which means that after removing the three Helm labels (and the hook and checksum annotations) the chart's ConfigMaps, Secrets, Services, Ingress, HPA, Job, StatefulSet, ServiceAccounts, Role and RoleBindings are **field for field** the plain objects. **One object differs:** `Deployment/accounts-api` has `1 difference(s)`: `/spec/replicas: only in the plain file: 2`. That is the designed difference of the template (lines 9 to 11 of `deployment.yaml`): with the autoscaler on, the chart does not write `replicas`. The check says exactly what it checked: the **renderer's** text against the files, not Helm's. Real Helm may print slightly different whitespace, but the comparison is on parsed objects, so whitespace cannot hide a difference.

**12. What prod looks like.** The first 52 lines of the Deployment rendered by my renderer for prod (values file `values-prod.yaml`, image tag `44-1dcebe6`):

```
$ python3 tools/helm_render.py chart/accounts-api --namespace accounts-prod -f chart/accounts-api/values-prod.yaml --set image.tag=44-1dcebe6 | awk '/Source: accounts-api\/templates\/deployment.yaml/{f=1} f{print; n++} n>=52{exit}'
# Source: accounts-api/templates/deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: accounts-api
  labels:
    app.kubernetes.io/name: accounts-api
    app.kubernetes.io/part-of: accounts
    app.kubernetes.io/instance: accounts-api
    app.kubernetes.io/managed-by: Helm
    helm.sh/chart: accounts-api-0.1.0
spec:
  revisionHistoryLimit: 5
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  selector:
    matchLabels:
      app.kubernetes.io/name: accounts-api
  template:
    metadata:
      labels:
        app.kubernetes.io/name: accounts-api
        app.kubernetes.io/version: "44-1dcebe6"
        app.kubernetes.io/part-of: accounts
        app.kubernetes.io/instance: accounts-api
        app.kubernetes.io/managed-by: Helm
        helm.sh/chart: accounts-api-0.1.0
      annotations:
        checksum/config: f889744143094f2b77a8aff018acd3f9c9216a4ac0329370f1947ed95af775b6
    spec:
      serviceAccountName: accounts-api
      automountServiceAccountToken: false
      imagePullSecrets:
        - name: artifactory-pull
      terminationGracePeriodSeconds: 30
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        runAsGroup: 10001
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: accounts-api
          image: artifactory.example.com/docker-virtual/accounts-api:44-1dcebe6
          imagePullPolicy: IfNotPresent
          ports:
            - name: http
              containerPort: 8000
          envFrom:
```

**How to read this output.** **Not Helm output; my own rendering.** The first line is the `# Source` marker. Under `spec:` the line `replicas` is **absent** (the next line after `spec:` is `revisionHistoryLimit`): prod leaves the count to the autoscaler. The labels show the three Helm-style additions (`instance`, `managed-by: Helm`, `helm.sh/chart: accounts-api-0.1.0`). The Pod label `app.kubernetes.io/version` is `"44-1dcebe6"`, the same value as the image tag, and the image line ends `:44-1dcebe6`: **one `--set` filled both**. The `checksum/config` annotation is the hash of the ConfigMap as rendered. The output stops at `envFrom:`; the 52 lines are a window, not the whole object.

**13. Linting, packaging and what is not shown.** With real Helm you would run `helm lint chart/accounts-api` (checks the chart's structure and renders it), `helm template` (the command whose job my renderer imitates), `helm package chart/accounts-api` (makes `accounts-api-0.1.0.tgz`) and push that file to a chart repository ([doc 27](27%20artifactory%20with%20docker%20pip%20and%20jenkins_1.md#2-docker-login-tag-push-and-pull-against-artifactory)). None of these was run here. The chart has **no tests** (`helm test` hooks), **no `values.schema.json`** (a JSON Schema that rejects wrong values early, which is a good next step), and **no subcharts** (the database is part of the same chart; a real team might use a maintained PostgreSQL chart or a managed database instead, which is what `db.enabled: false` is for).

### Connecting back

The simple version said the chart is the plain files with holes and one file of answers. The values files are the answers; the helper file holds the snippets that several templates share (the labels, the image, the security settings); the templates are the plain files with `if`, `range` and `include` where an environment may differ. The form-letter check is the comparison program: filled with the defaults, the form reproduces the finished letter, except for the one sentence that was designed to disappear when the autoscaler is on.
