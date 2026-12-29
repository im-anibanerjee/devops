# 16 — ConfigMaps, Secrets, volumes and StatefulSets, part 3 of 5: StatefulSets

[Part 2](16%20config%20secrets%20and%20storage_2.md) showed how storage outlives a Pod: a claim, a volume, a class. This part uses it: [section 6](#6-statefulsets-why-a-database-is-not-a-deployment) explains the object that gives each Pod of a **database** a stable name and its own claim, and why the Deployment of [doc 12](12%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates), which is perfect for the API, is the wrong tool for the database. [Part 4](16%20config%20secrets%20and%20storage_4.md) covers the other kind of workload, the one that is **meant to finish** (Jobs and CronJobs). This section follows the same method as before: the manifest is validated offline, the idea is shown with the Docker mirror run for real, a teaching simulation applies the documented rules to the real file, and anything that needs a cluster is a labelled sample or is said not to have run.

**Common questions about this part, and where each one is answered:**

- What is a StatefulSet, and what does it guarantee that a Deployment does not? → [section 6](#6-statefulsets-why-a-database-is-not-a-deployment)
- Why is a database not a Deployment? → [section 6](#6-statefulsets-why-a-database-is-not-a-deployment)
- What is a headless Service for, and what are `accounts-db-0` and `volumeClaimTemplates`? → [section 6](#6-statefulsets-why-a-database-is-not-a-deployment)
- In which order do the Pods start and stop, and what happens to their disks? → [section 6](#6-statefulsets-why-a-database-is-not-a-deployment)
- Does a StatefulSet make my database replicated? → [section 6](#6-statefulsets-why-a-database-is-not-a-deployment)

---

## 6. StatefulSets: why a database is not a Deployment

### Simple version

A **StatefulSet** is like a Deployment for programs that **remember things**. A Deployment treats its Pods as **interchangeable**: they have random names, any of them can be killed and replaced by a new stranger. A StatefulSet gives each Pod a **permanent identity**: a fixed name with a number (`accounts-db-0`, `accounts-db-1`), a fixed network name, and **its own disk** that follows the name. If `accounts-db-0` dies, the replacement is again `accounts-db-0`, with the same address and the same disk, so the data is still there. The Pods also start **one at a time, in order**. A database needs exactly this, because its data is **the** thing that must not be lost or mixed up.

### Real-life example

A hotel gives each guest a **numbered room with its own key** (room 0, room 1). If a guest leaves and another arrives for room 1, the new guest gets **room 1**, still full of the previous belongings of that booking, and the post for "room 1" still arrives there. A Deployment is more like a **taxi rank**: any taxi will do, the one that arrives is not the one that left, and nobody expects the new taxi to contain the old passenger's luggage.

### Real-world use case

The Accounts API keeps users and accounts in PostgreSQL. In the cluster the database runs as the StatefulSet `accounts-db` with **one** Pod, `accounts-db-0`, and one claim, `data-accounts-db-0` (1 GiB, `ReadWriteOnce`). When the node is drained or the Pod is replaced, the new `accounts-db-0` mounts the **same** claim and the database starts from its existing files. The API reaches it through the headless Service `accounts-db` ([doc 14](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer)) with the URL `postgresql+asyncpg://accounts:...@accounts-db:5432/accounts`, as [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app) wires it. Many production teams use a **managed database** instead (a cloud service); a StatefulSet in the cluster is the right choice for development, for tests, and for teams that run their own.

### Technical deep dive — a validated manifest, three real checks, a simulation and a documented sample

![StatefulSet: stable names and one disk per Pod](../diagrams/doc16_statefulset.png)

**How to read this diagram:** at the top, the purple box is the **headless Service** `accounts-db` (`clusterIP: None`, [doc 14](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)); three purple arrows go down to three green Pods, `accounts-db-0` (1st), `accounts-db-1` (2nd) and `accounts-db-2` (3rd), each with its own DNS name of the form `accounts-db-N.accounts-db.accounts-dev.svc`. Under each Pod, a blue arrow leads to **its own** claim, `data-accounts-db-0`, `-1`, `-2`, each 1Gi and `ReadWriteOnce`. The two notes at the bottom are the rules: Pods start one at a time, each after the one before is Ready, and stop in reverse order; and a deleted Pod comes back with the **same name, the same DNS name and the same claim**. (The Accounts API uses one Pod; three are drawn to show the numbering.)

**1. Deployment against StatefulSet.**

| question | Deployment ([doc 12](12%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates)) | StatefulSet |
|---|---|---|
| Pod names | random suffix (`accounts-api-7d9c-x2k4q`), new one per replacement | fixed ordinal (`accounts-db-0`), the same after replacement |
| network name | only through a Service, Pods have no DNS name of their own | each Pod has a DNS name through the headless Service |
| storage | all replicas share the same volumes in the template, or none | **one claim per Pod** from `volumeClaimTemplates`, kept when the Pod goes |
| start and stop | all at once (paced by `maxSurge`) | one at a time in order, stopped in reverse (the default `OrderedReady`) |
| fits | stateless programs (the API) | programs that keep data on disk and care who is who |

A Deployment whose Pods all mounted the same `ReadWriteOnce` claim would fight for one disk; one with no claim would lose the data at every replacement. That is the answer to "why is a database not a Deployment".

**2. The manifest** (`kubernetes/config/accounts-db-statefulset.yaml`):

```
 1  apiVersion: apps/v1
 2  kind: StatefulSet
 3  metadata:
 4    name: accounts-db
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-db
 8      app.kubernetes.io/part-of: accounts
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
20          app.kubernetes.io/part-of: accounts
21      spec:
22        terminationGracePeriodSeconds: 60
23        containers:
24          - name: postgres
25            image: postgres:16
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
36                    name: accounts-db-credentials
37                    key: POSTGRES_PASSWORD
38              - name: PGDATA
39                value: /var/lib/postgresql/data/pgdata
40            readinessProbe:
41              exec:
42                command: ["pg_isready", "-h", "127.0.0.1", "-U", "accounts", "-d", "accounts"]
43              initialDelaySeconds: 5
44              periodSeconds: 5
45            resources:
46              requests:
47                cpu: 100m
48                memory: 256Mi
49              limits:
50                memory: 512Mi
51            volumeMounts:
52              - name: data
53                mountPath: /var/lib/postgresql/data
54    volumeClaimTemplates:
55      - metadata:
56          name: data
57        spec:
58          accessModes: ["ReadWriteOnce"]
59          resources:
60            requests:
61              storage: 1Gi
```

**What each line does:**

- Lines 1 to 8: a StatefulSet (`apps/v1`) named `accounts-db` in `accounts-dev`, with the same two labels as the rest of the app.
- Line 10, `serviceName: accounts-db`: the **governing Service**, the headless Service that must already exist (doc 14's `accounts-db-headless-service.yaml`). The StatefulSet does not create it; the name is how Pod DNS names are formed: `POD.SERVICE.NAMESPACE.svc.cluster.local`.
- Line 11, `replicas: 1`: one database Pod. **A StatefulSet does not replicate a database**: with `replicas: 3` PostgreSQL would start three separate, empty databases, each on its own disk, with nothing copying data between them. Real replication is the database's own feature (or an operator add-on) and is outside this doc.
- Line 12, `podManagementPolicy: OrderedReady`: the default; the alternative `Parallel` starts all Pods at once.
- Lines 13 to 15, `selector`: the labels that identify the Pods of this set; it must match the template labels (lines 18 to 20) and the selector of the headless Service. Missing, the validator rejects the file (the run in part 1, [section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files), showed `'selector' is a required property`).
- Line 22: `terminationGracePeriodSeconds: 60`: a database is given more time than the default 30 seconds to shut down cleanly after the stop signal ([doc 12](12%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy)); the stand-in image stops on `SIGINT` (a fact of the `pgbase:1` image).
- Lines 24 and 25: the container `postgres`, image `postgres:16` (the real image; `pgbase:1` stood in for it in the runs).
- Lines 26 to 28: port 5432, named `postgres`.
- Lines 29 to 31, `envFrom` a ConfigMap: `POSTGRES_USER` and `POSTGRES_DB` from `accounts-db-config` ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)).
- Lines 32 to 37, `env` from a Secret: `POSTGRES_PASSWORD` comes from the key of the Secret `accounts-db-credentials` ([section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)); the value is never in the manifest.
- Lines 38 and 39, `PGDATA`: put the database files in a **sub-folder** of the mount. The next point shows why this line matters.
- Lines 40 to 44, `readinessProbe`: the Pod is Ready only when `pg_isready` says the server accepts connections. `-h 127.0.0.1` makes the check go through the **network port**, not the Unix socket: during the first start, the database's temporary server answers on the socket about 0.2 s **before** the network port works (a finding of [doc 04](04%20docker%20compose_3.md#5-depends_on-health-checks-and-the-first-start-problem)), so a socket check would report Ready too early. Probes are explained in [doc 12](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup).
- Lines 45 to 50: requests 100m CPU and 256Mi memory, and a **memory limit only** (512Mi): no CPU limit, as [doc 12](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled) discusses for latency-sensitive programs.
- Lines 51 to 53: mount the volume named `data` at `/var/lib/postgresql/data`, the data directory of the image.
- Lines 54 to 61, `volumeClaimTemplates`: a **template for claims**, not a claim. For every Pod the controller creates a claim named `TEMPLATE-STATEFULSET-ORDINAL`, here `data-accounts-db-0`, from the template: 1Gi, `ReadWriteOnce`, no class named (so the cluster default applies, [section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes)). The volume name `data` (line 56) is the one the mount on line 52 refers to.

The file passes `kubernetes-validate --strict` for Kubernetes 1.34 and 1.37 ([section 9](16%20config%20secrets%20and%20storage_5.md#9-how-the-output-in-this-doc-was-actually-captured)).

**3. Do the files agree with each other? A real check.** This program reads the real files of this doc and of doc 14, and fills the **real settings class of the Accounts API** from the ConfigMap and the Secret placeholders, so a wrong key name would show up. It covers the ConfigMap and Secret of [part 1](16%20config%20secrets%20and%20storage_1.md) as well as the StatefulSet. It needs no cluster:

```
 1  # real check: the names in the ConfigMap and Secret files reach the REAL settings class of the Accounts API, typed correctly.
 2  # also checks the StatefulSet against the headless Service of doc 14. no cluster involved.
 3  # usage: python3 crosscheck_app.py CONFIG_DIR NETWORKING_DIR APP_DIR
 4  import sys, os, yaml
 5  cfg, net, appdir = [os.path.abspath(a) for a in sys.argv[1:4]]
 6  load = lambda p: [d for d in yaml.safe_load_all(open(p)) if d]
 7  cm = load(f"{cfg}/accounts-api-configmap.yaml")[0]
 8  sec = load(f"{cfg}/accounts-secrets.example.yaml")[0]
 9  print("ConfigMap", cm["metadata"]["name"], "keys:", sorted(cm["data"]))
10  print("Secret   ", sec["metadata"]["name"], "keys:", sorted(sec["stringData"]))
11  env = {**cm["data"], **sec["stringData"]}              # what envFrom would put in the environment
12  os.environ.update(env)
13  os.chdir(appdir); sys.path.insert(0, appdir)
14  from app.config import Settings                         # the real class of the app (pydantic reads env names without case)
15  s = Settings(_env_file=None)
16  print("\nthe real Settings class, filled only from those two files:")
17  for k in sorted(cm["data"]) + sorted(sec["stringData"]):
18      v = getattr(s, k.lower())
19      shown = "<hidden>" if k in sec["stringData"] else repr(v)
20      print(f"  {k:28} -> {type(v).__name__:6} {shown}")
21  print("  every key is a real field of Settings:", all(k.lower() in Settings.model_fields for k in env))
22  ss = load(f"{cfg}/accounts-db-statefulset.yaml")[0]
23  svc = load(f"{net}/accounts-db-headless-service.yaml")[0]
24  tl = ss["spec"]["template"]["metadata"]["labels"]
25  port = ss["spec"]["template"]["spec"]["containers"][0]["ports"][0]["containerPort"]
26  claim = ss["spec"]["volumeClaimTemplates"][0]["metadata"]["name"]
27  print("\nStatefulSet", ss["metadata"]["name"], "against the headless Service", svc["metadata"]["name"])
28  print("  serviceName equals the Service name :", ss["spec"]["serviceName"] == svc["metadata"]["name"])
29  print("  Service is headless (clusterIP None):", svc["spec"]["clusterIP"] == "None")
30  print("  Service selector matches Pod labels :", all(tl.get(k) == v for k, v in svc["spec"]["selector"].items()))
31  print("  Service targetPort = container port :", svc["spec"]["ports"][0]["targetPort"] == port, f"({port})")
32  print("  claim name of Pod 0                 :", f"{claim}-{ss['metadata']['name']}-0")
33  url = sec["stringData"]["DATABASE_URL"]
34  print("  host in DATABASE_URL is the Service :", f"@{svc['metadata']['name']}:{port}/" in url)
35  cmdb = load(f"{cfg}/accounts-db-configmap.yaml")[0]["data"]
36  print("  DATABASE_URL user/db = ConfigMap    :", f"//{cmdb['POSTGRES_USER']}:" in url and url.endswith("/" + cmdb["POSTGRES_DB"]))
```

**What each part does:**

- Lines 5 to 8: read the ConfigMap `accounts-api-config` and the Secret `accounts-api-secrets` files.
- Lines 11 and 12: merge their keys into one dictionary and put it in the process environment: what `envFrom` does for a container.
- Lines 13 to 15: import the real `Settings` class from `shared/accounts-ctx/app/config.py` and build it from the environment only (`_env_file=None`).
- Lines 17 to 21: for each key, print the Python type that the app got; the secret values are printed as `<hidden>`; the last line checks that every key is a real field of the class.
- Lines 22 to 36: the StatefulSet against the headless Service of doc 14: name, headless, selector, port, the claim name of Pod 0, and the host, user and database inside `DATABASE_URL`.

```
ConfigMap accounts-api-config keys: ['ACCESS_TOKEN_EXPIRE_MINUTES', 'ALGORITHM', 'WEBHOOK_MAX_ATTEMPTS', 'WEBHOOK_RETRY_BASE_SECONDS', 'WEBHOOK_TOLERANCE_SECONDS']
Secret    accounts-api-secrets keys: ['DATABASE_URL', 'SECRET_KEY', 'VALID_API_KEY', 'WEBHOOK_SECRET']

the real Settings class, filled only from those two files:
  ACCESS_TOKEN_EXPIRE_MINUTES  -> int    30
  ALGORITHM                    -> str    'HS256'
  WEBHOOK_MAX_ATTEMPTS         -> int    5
  WEBHOOK_RETRY_BASE_SECONDS   -> float  2.0
  WEBHOOK_TOLERANCE_SECONDS    -> int    300
  DATABASE_URL                 -> str    <hidden>
  SECRET_KEY                   -> str    <hidden>
  VALID_API_KEY                -> str    <hidden>
  WEBHOOK_SECRET               -> str    <hidden>
  every key is a real field of Settings: True

StatefulSet accounts-db against the headless Service accounts-db
  serviceName equals the Service name : True
  Service is headless (clusterIP None): True
  Service selector matches Pod labels : True
  Service targetPort = container port : True (5432)
  claim name of Pod 0                 : data-accounts-db-0
  host in DATABASE_URL is the Service : True
  DATABASE_URL user/db = ConfigMap    : True
```

**How to read this output:** the first two lines list the keys of the two files. The real `Settings` class received them all: `ACCESS_TOKEN_EXPIRE_MINUTES` arrived as the **text** `"30"` and became the integer `30`; `WEBHOOK_RETRY_BASE_SECONDS` became the float `2.0`; the app converts the text of an environment variable to the type it declares. That is why the ConfigMap values must be **quoted strings** ([section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files)). The last line of the first block, `True`, says that no key is misspelled: each one is a field of the class. In the second block, the StatefulSet's `serviceName` equals the Service name, the Service is headless, its selector matches the Pod labels, its `targetPort` equals the container port 5432, and Pod 0's claim will be named `data-accounts-db-0`. The `DATABASE_URL` placeholder has the right host (`@accounts-db:5432/`), user and database, matching the database ConfigMap. This proves the **files** agree; it does not prove a cluster accepts them.

**4. Why `PGDATA` is a sub-folder: a real surprise from the database image.** A real disk mounted at a path often contains a `lost+found` folder (a file-system repair folder). The database's setup program refuses to use a data directory that is not empty. The stand-in image `pgbase:1` was run twice on a fresh volume that contained `lost+found`: once with the data directory **at the mount point**, once with `PGDATA` pointing at a **sub-folder**. The script (`pgdata_demo.sh`) is in the files folder; its output:

```
$ bash pgdata_demo.sh   (pgbase:1, stand-in for postgres:16)
--- data directory in the mountpoint
status=exited exit=1
initdb: error: directory "/var/lib/postgresql/data" exists but is not empty
initdb: detail: It contains a lost+found directory, perhaps due to it being a mount point.
initdb: hint: Using a mount point directly as the data directory is not recommended.
--- data directory in the subfolder
status=running exit=0
initdb: hint: You can change this by editing pg_hba.conf or using the option -A, or --auth-local and --auth-host, the next time you run initdb.
2026-12-27 15:46:04.639 UTC [22] LOG:  database system is ready to accept connections
2026-12-27 15:46:04.881 UTC [1] LOG:  database system is ready to accept connections
USER                PID                 COMMAND
claude              2594                /usr/lib/postgresql/16/bin/postgres -D /var/lib/postgresql/data/pgdata
claude              2635                postgres: checkpointer
999
drwxrwxrwx root root /tmp/d11-vol
drwx------ claude systemd-journal /tmp/d11-vol/pgdata
```

**How to read this output:** in the first run the container **exited with code 1**, and the message says it plainly: the directory `/var/lib/postgresql/data` exists but is not empty, it contains a `lost+found` folder, "perhaps due to it being a mount point", and using a mount point directly is not recommended. In the second run (`PGDATA=/var/lib/postgresql/data/pgdata`) the database initialised and **"database system is ready to accept connections"** appears (the log shows it twice: once for the temporary server of the first start and once for the real one). `docker top` shows the server process running as an unprivileged user: the table lists the **host's** name for user number 999 (here `claude`; inside the container the name is `postgres`, and `id -u postgres` printed `999`). The entrypoint of the stand-in starts as root and then drops to that user, and the sub-folder `pgdata` is owned by it (`drwx------`) while the mount point stays owned by root: so the data directory has the strict owner-only mode that PostgreSQL insists on. This is the reason line 38 of the manifest exists; the same advice is documented for the official image, which this doc did not run (Docker Hub is not reachable from this machine).

**5. Stable names and ordered start: a simulation.** The controller's rules, applied to the real file, as a **TEACHING SIMULATION, not a cluster, not Kubernetes output** (the 20 seconds a Pod takes to become Ready is an invented number):

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # the names are built from the REAL StatefulSet manifest; the timeline is a made-up model of the documented rules:
 3  # pods are named NAME-0, NAME-1 ...; created in order, each only after the one before is Running and Ready;
 4  # deleted in reverse order; each pod gets its own claim from volumeClaimTemplates and keeps it when the pod goes away.
 5  # the 20 seconds a pod takes to become Ready is an invented number.
 6  # usage: python3 statefulset_sim.py accounts-db-statefulset.yaml
 7  import yaml, sys
 8  ss = yaml.safe_load(open(sys.argv[1]))
 9  name = ss["metadata"]["name"]; svc = ss["spec"]["serviceName"]; ns = ss["metadata"]["namespace"]
10  tpl = ss["spec"]["volumeClaimTemplates"][0]["metadata"]["name"]
11  print(f"statefulset {name}, governing service {svc}, claim template {tpl}, policy {ss['spec']['podManagementPolicy']}")
12  pods, pvcs, t = [], [], 0
13  def pod_dns(i): return f"{name}-{i}.{svc}.{ns}.svc.cluster.local"
14
15  def scale_up(n):
16      global t
17      for i in range(len(pods), n):
18          if f"{tpl}-{name}-{i}" not in pvcs:
19              pvcs.append(f"{tpl}-{name}-{i}"); print(f"t={t:3}s  claim {tpl}-{name}-{i} created (new)")
20          else:
21              print(f"t={t:3}s  claim {tpl}-{name}-{i} already exists, reused (old data is still on it)")
22          print(f"t={t:3}s  pod {name}-{i} starting (needs its claim" + (f" and {name}-{i-1} Ready)" if i else ")"))
23          t += 20; pods.append(f"{name}-{i}")
24          print(f"t={t:3}s  pod {name}-{i} Ready   dns name {pod_dns(i)}")
25
26  def scale_down(n):
27      global t
28      while len(pods) > n:
29          p = pods.pop(); t += 5
30          print(f"t={t:3}s  pod {p} deleted (highest number first); its claim is NOT deleted")
31
32  scale_up(3); print()
33  print(f"pods: {pods}   claims: {pvcs}\n")
34  print("pod accounts-db-1 is deleted by hand (a node died); the controller makes a new one with the SAME name:")
35  pods.remove(f"{name}-1"); t += 2; print(f"t={t:3}s  pod {name}-1 gone")
36  t += 20; pods.insert(1, f"{name}-1"); print(f"t={t:3}s  pod {name}-1 Ready again, same name, same claim {tpl}-{name}-1, same dns name")
37  print()
38  scale_down(1); print(f"pods: {pods}   claims left: {pvcs}\n")
39  print("scale back up to 2:"); scale_up(2)
```

**What each part does:**

- Lines 7 to 11: read the real StatefulSet; take the name, the governing Service, the namespace and the claim-template name, and print the header.
- Line 13, `pod_dns`: builds the Pod's DNS name from the real names.
- Lines 15 to 24, `scale_up`: for each missing ordinal, make the claim **only if it does not exist** (line 18 against line 20: "created (new)" or "already exists, reused"), start the Pod, and wait the invented 20 seconds before the next one (line 23): ordered start.
- Lines 26 to 30, `scale_down`: remove the **highest** number first, and never touch the claims.
- Lines 32 to 39: scale to 3, replace Pod 1 by hand, scale down to 1, scale back up to 2.

```
statefulset accounts-db, governing service accounts-db, claim template data, policy OrderedReady
t=  0s  claim data-accounts-db-0 created (new)
t=  0s  pod accounts-db-0 starting (needs its claim)
t= 20s  pod accounts-db-0 Ready   dns name accounts-db-0.accounts-db.accounts-dev.svc.cluster.local
t= 20s  claim data-accounts-db-1 created (new)
t= 20s  pod accounts-db-1 starting (needs its claim and accounts-db-0 Ready)
t= 40s  pod accounts-db-1 Ready   dns name accounts-db-1.accounts-db.accounts-dev.svc.cluster.local
t= 40s  claim data-accounts-db-2 created (new)
t= 40s  pod accounts-db-2 starting (needs its claim and accounts-db-1 Ready)
t= 60s  pod accounts-db-2 Ready   dns name accounts-db-2.accounts-db.accounts-dev.svc.cluster.local

pods: ['accounts-db-0', 'accounts-db-1', 'accounts-db-2']   claims: ['data-accounts-db-0', 'data-accounts-db-1', 'data-accounts-db-2']

pod accounts-db-1 is deleted by hand (a node died); the controller makes a new one with the SAME name:
t= 62s  pod accounts-db-1 gone
t= 82s  pod accounts-db-1 Ready again, same name, same claim data-accounts-db-1, same dns name

t= 87s  pod accounts-db-2 deleted (highest number first); its claim is NOT deleted
t= 92s  pod accounts-db-1 deleted (highest number first); its claim is NOT deleted
pods: ['accounts-db-0']   claims left: ['data-accounts-db-0', 'data-accounts-db-1', 'data-accounts-db-2']

scale back up to 2:
t= 92s  claim data-accounts-db-1 already exists, reused (old data is still on it)
t= 92s  pod accounts-db-1 starting (needs its claim and accounts-db-0 Ready)
t=112s  pod accounts-db-1 Ready   dns name accounts-db-1.accounts-db.accounts-dev.svc.cluster.local
```

**How to read this output:** at `t=0s` the claim `data-accounts-db-0` is created and Pod 0 starts; at `t=20s` it is Ready with its DNS name, and **only then** is Pod 1 started, and so on: three Pods in 60 seconds. When Pod 1 is deleted ("a node died"), the replacement has the **same name, the same claim and the same DNS name**. Scaling down deletes Pod 2 first and Pod 1 next, and the line **"its claim is NOT deleted"** is the safety rule: the three claims are still there with `pods: ['accounts-db-0']`. Scaling back up to 2 finds `data-accounts-db-1` already existing and **reuses it, old data included**. (The documentation describes a field, `persistentVolumeClaimRetentionPolicy`, that can change this to delete claims when the set is scaled down or deleted; the default keeps them, and it is not in this file.)

**6. The data survives a replacement: Docker, run for real.** The same promise with the database image and a named volume: a PostgreSQL container named `d11-db-0` with the host name `d11-db-0` and the volume `d11-data-0` is given a table and one row; the container is **stopped and removed**; a replacement is started with the **same name, the same host name and the same volume**; then, in a second experiment, the replacement is given a **different** volume (what a Deployment replica without a stable claim would get):

```
$ docker run -d --name d11-db-0 --hostname d11-db-0 -e POSTGRES_PASSWORD=testpw-not-real -e POSTGRES_USER=accounts -e POSTGRES_DB=accounts -v d11-data-0:/var/lib/postgresql/data pgbase:1     (already running from the test)
$ docker exec d11-db-0 hostname
d11-db-0
$ psql: create table and insert one row
CREATE TABLE
INSERT 0 1
1|written before the pod was replaced
$ docker stop d11-db-0 && docker rm d11-db-0       (the Pod is deleted)
$ docker run -d --name d11-db-0 --hostname d11-db-0 ... -v d11-data-0:/var/lib/postgresql/data pgbase:1       (the replacement gets the same name, hostname AND volume)
$ docker exec d11-db-0 hostname
d11-db-0
$ psql: select id, body from notes
1|written before the pod was replaced

--- the same, but the replacement gets a NEW volume (what a Deployment with no stable claim would give)
$ docker run -d --name d11-db-0 ... -v d11-data-other:/var/lib/postgresql/data pgbase:1
$ psql: select id, body from notes
ERROR:  relation "notes" does not exist
LINE 1: select id, body from notes
                             ^
```

**How to read this output:** after the first replacement the host name is again `d11-db-0` and the query returns `1|written before the pod was replaced`: **same identity, same disk, same data**. In the second experiment the replacement has a new, empty volume and the query fails with `relation "notes" does not exist`: the database started, but it is a **different, empty database**. The only thing that changed between the two experiments is which volume the new container was given, which is exactly what a StatefulSet fixes by tying the claim to the Pod's name. (The first line of the file says the first container was "already running from the test": the volume and table were prepared by an earlier step of the same capture; the output after it is what was printed.)

**7. What kubectl shows for a StatefulSet** (a documented sample). The Kubernetes tutorial "StatefulSet Basics" creates a StatefulSet of two Pods behind a headless Service. **Sample from the Kubernetes documentation, not run here.** The page body did not load with the fetch tool (only its navigation); the lines below come from **search-result excerpts of that page**, so only these short pieces are shown:

```
# sample from the Kubernetes documentation, "StatefulSet Basics", not run here (the page body did not load in WebFetch, only navigation;
# the lines below come from WebSearch excerpts of the page, so only these short pieces are shown)
# https://kubernetes.io/docs/tutorials/stateful-application/basic-stateful-set/
$ kubectl get pods -l app=nginx
NAME      READY     STATUS    RESTARTS   AGE
web-0     1/1       Running   0          1m
web-1     1/1       Running   0          1m

$ kubectl exec -it <a pod with nslookup> -- nslookup web-0.nginx      (and web-1.nginx)
Server:    10.0.0.10
Address 1: 10.0.0.10 kube-dns.kube-system.svc.cluster.local

Name:      web-0.nginx
Address 1: 10.244.1.6

$ kubectl delete pod -l app=nginx
pod "web-0" deleted
pod "web-1" deleted
```

**How to read this sample:** `web-0` and `web-1` are the ordinal names, both `1/1 Running`; the tutorial creates them in order and the controller waits for Ready before the second. The `nslookup` shows the per-Pod DNS name `web-0.nginx`: the Pod name, a dot, the headless Service name, answered by the cluster's DNS service `kube-dns` at `10.0.0.10`, with the **Pod's own address** (`10.244.1.6`), not a virtual one: that is the difference between a headless and an ordinary Service ([doc 14](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). The last lines delete both Pods; the tutorial then shows that the controller recreates them with the same names, which the simulation above imitated.

**8. What a StatefulSet does not do.** It does not **replicate** data between its Pods; it does not **back up** the disks; it does not delete the claims when you delete it (the default); and it makes **rolling updates** more careful than a Deployment's (Pods are updated in reverse order, one by one, by default). For a production database teams add a **database operator** or use a managed service. The API side of this story, ordering and retries when the database is not yet ready, is in [section 7](16%20config%20secrets%20and%20storage_4.md#7-jobs-and-cronjobs) and in [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version).

### Connecting back

The simple version said a StatefulSet gives each Pod a permanent name, a permanent network name and its own disk, and starts Pods in order, because a program that remembers things needs to be the same program after a replacement. The manifest set those up with `serviceName`, `volumeClaimTemplates` and the ordered default; the real check showed that the names agree with the headless Service of doc 14 and with the ConfigMap and Secret; the simulation showed the order, the reuse of a claim and the rule that claims survive scaling down; and the Docker run showed the promise itself: same name, same disk, same data, and an empty database when the disk is different. The hotel room is `accounts-db-0` with its claim; the taxi rank is the Deployment.
