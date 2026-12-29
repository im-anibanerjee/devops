# 29 — The whole pipeline recapped, with interview questions across all five tools, part 4 of 6: the Kubernetes questions and the Jenkins questions

Part 3 ([part 3](29%20the%20whole%20pipeline%20recap_3.md)) held the Docker and microservices questions. This part holds the Kubernetes questions ([section 7](#7-interview-questions-kubernetes)) and the Jenkins questions ([section 8](#8-interview-questions-jenkins)). These two tools were never installed on the machine that wrote the series, so every question carries a fifth line, **proof level**, that says plainly what backs the answer: a real run of something close, an offline check of the real files, a stand-in, or a labelled sample from documentation. Use that line when an interviewer asks "did you run this?".

**Common questions about this part, and where each one is answered:**

- Why Kubernetes when Docker exists, and what is the reconciliation loop? → [section 7](#7-interview-questions-kubernetes)
- Pod, ReplicaSet, Deployment, rolling update, probes, requests and limits: what is each? → [section 7](#7-interview-questions-kubernetes)
- Service, Ingress, DNS, network policy: how does traffic reach a Pod? → [section 7](#7-interview-questions-kubernetes)
- ConfigMap, Secret, volume, StatefulSet, Job: where do settings and data live? → [section 7](#7-interview-questions-kubernetes)
- A Pod is Pending, crashing or not ready: what do I do? → [section 7](#7-interview-questions-kubernetes)
- What are CI and CD, and what are the controller, agent and executor? → [section 8](#8-interview-questions-jenkins)
- How do webhooks, credentials, `post`, `when` and `input` work in a Jenkinsfile? → [section 8](#8-interview-questions-jenkins)
- Walk me through the pipeline of the Accounts API. → [section 8](#8-interview-questions-jenkins)

---

## 7. Interview questions: Kubernetes

### Simple version

Fifteen questions about Kubernetes: what it is for, how a request for "three copies of this" becomes three running Pods, how traffic finds them, where their settings and data live, and what to do when one does not work. The answers come from [docs 10](10%20kubernetes%20fundamentals_1.md) to [19](19%20kubernetes%20for%20the%20fastapi%20app_1.md). No cluster was available when they were written, so each answer says what kind of evidence stands behind it.

### Real-life example

A ship's captain and a crew. The captain says "keep three lifeboats ready, filled with fresh water". The crew (the controllers) walk around, count the boats, and fix whatever differs from the order, again and again. You never tell the crew how to fix anything; you only say what the ship must look like. The questions below test whether you know the captain's orders (the objects), the crew's habits (the loops) and what to check when a boat is missing.

### Real-world use case

"Kubernetes" is on the resume, so the interview will go from the idea (declarative state) to the objects (Pod, Deployment, Service) to a failure (a Pod stuck in `Pending`). Questions K1 to K3 are the idea, K4 to K8 are the workload, K9 to K11 are traffic, K12 and K13 are configuration and storage, K14 is troubleshooting, and K15 is "how did you run your own app on it".

### Technical deep dive

**1. What backs these answers.** **No Kubernetes cluster existed** on the machine that wrote [docs 10](10%20kubernetes%20fundamentals_1.md) to [19](19%20kubernetes%20for%20the%20fastapi%20app_1.md): `kubectl`, `kind`, `minikube` and Helm could not be obtained ([doc 10 section 12](10%20kubernetes%20fundamentals_5.md#12-how-the-output-in-this-doc-was-actually-captured)). What was done instead: every manifest was validated offline with `kubernetes-validate --strict` against Kubernetes 1.34 and 1.37 (50 objects per version in [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md)); small programs read the real files (a Service selector against the Pod labels, the HPA arithmetic, the RBAC rules); Docker imitated a Pod, probes, resource limits and the schema Job; and every `kubectl` or `helm` output is a labelled sample from the official documentation with its link. The proof-level lines below name which of these applies. Offline validation proves the shape of a file, not that the cluster accepts or runs it ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).

**2. The questions.**

**K1. What is Kubernetes, and why do we need it when we have Docker?**

- In plain words: Docker starts boxes when you tell it to, on one computer. Kubernetes keeps the right number of boxes running across many computers, replaces a lost one by itself and updates them gradually.
- With the terms: Kubernetes is a container orchestrator that runs containers on many machines (nodes) and keeps them in the **declared state**: the number of copies, healthy, updated by rolling, reachable by a stable address. Docker alone does not replace a lost copy or a lost machine.
- Taught in: [doc 10 section 2](10%20kubernetes%20fundamentals_1.md#2-why-kubernetes-what-docker-alone-cannot-do).
- If they push: "Can you run Kubernetes on your laptop?" kind, minikube and Docker Desktop ([doc 10 section 10](10%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)).
- Proof level: reading and Docker runs that show a crashed container staying down; no cluster.

**K2. What does "declarative" mean, and what is a reconciliation loop?**

- In plain words: you describe the end result; Kubernetes keeps comparing the real situation with your description and fixes the difference, over and over.
- With the terms: you store a desired state (`spec`); **controllers** compare it with the actual state (`status`) and act to close the gap. It is **level-triggered**: it reacts to the current state, not to a single event, so it recovers even after missing events. A wrong label selector selects nothing without any error.
- Taught in: [doc 10 section 3](10%20kubernetes%20fundamentals_1.md#3-the-declarative-model-and-the-reconciliation-loop), [doc 10 section 7](10%20kubernetes%20fundamentals_3.md#7-labels-selectors-and-annotations).
- If they push: "`spec` against `status`?" `spec` is what you want, `status` is what is true, written by Kubernetes ([doc 10 section 6](10%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)).
- Proof level: a teaching simulation of the loop, labelled as such; not Kubernetes code.

**K3. Name the control plane and node components, and say what happens on `kubectl apply`.**

- In plain words: there is one front desk that takes orders and a notebook that stores them; planners choose where work goes; on each computer a worker starts the boxes.
- With the terms: **API server** (the only door: authenticates, authorizes, validates, stores), **etcd** (the store of all objects), **scheduler** (picks a node for each new Pod), **controller manager** (runs the loops); on each node the **kubelet** (starts containers through the runtime, runs probes, reports status), **kube-proxy** (Service rules) and a container runtime. `apply` sends the object to the API server; it is stored in etcd; the Deployment controller makes a ReplicaSet; the ReplicaSet controller makes Pods; the scheduler assigns nodes; the kubelet starts the containers. Controllers never call each other; they watch the API server.
- Taught in: [doc 10 section 4](10%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster), [doc 10 section 5](10%20kubernetes%20fundamentals_2.md#5-what-happens-between-kubectl-apply-and-a-running-pod).
- If they push: "Which component stores the state?" etcd, only the API server talks to it.
- Proof level: a simulation of the walk and the list of HTTP requests `kubectl` would send; no real API server.

**K4. What is a Pod, and when do you put two containers in one?**

- In plain words: a Pod is one small apartment that one or more containers share: one address, one set of ports, shared storage. Containers that must live and die together share an apartment; others get their own.
- With the terms: the smallest deployable unit; its containers share one IP address, `localhost` and volumes, and are scheduled and deleted together. Use two containers for a sidecar (log shipper, proxy) or an init helper. An API and its database are separate Pods. An **init container** runs to completion before the app starts; a **sidecar** runs beside it (a native sidecar since 1.33 is an init container with `restartPolicy: Always`). The kubelet restarts with a growing back-off up to five minutes, which is the `CrashLoopBackOff` you see.
- Taught in: [doc 12 section 2](12%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage), [doc 12 section 3](12%20pods%20and%20deployments_1.md#3-pod-lifecycle-phases-init-containers-sidecars-and-restart-policy).
- If they push: "Pod phases?" `Pending`, `Running`, `Succeeded`, `Failed`, `Unknown`.
- Proof level: two Docker containers sharing `localhost` imitated a Pod; init and sidecar manifests were validated offline, not run.

**K5. What is the difference between a ReplicaSet and a Deployment, and which edits start a rollout?**

- In plain words: a ReplicaSet keeps the right number of copies. A Deployment is the manager above it that handles new versions by making a new ReplicaSet and moving the copies over.
- With the terms: a ReplicaSet keeps the number of Pods that match its label selector equal to `replicas`; a bare Pod with the same label is counted. A Deployment creates a ReplicaSet per Pod template and keeps old ones at zero for rollback. Only a change to `spec.template` (image, env, resources, probes, Pod labels) starts a rollout; `replicas` or the strategy do not.
- Taught in: [doc 12 section 4](12%20pods%20and%20deployments_2.md#4-replicasets-keeping-n-copies-alive), [doc 12 section 5](12%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates).
- If they push: "The selector?" The Deployment's `matchLabels` must match the template's labels and cannot change after creation.
- Proof level: the Python programs read the real manifest; a schema validator does not catch a selector that does not match the template ([doc 12 section 9](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)).

**K6. Explain `maxSurge` and `maxUnavailable`, and how to roll back.**

- In plain words: during an update you can borrow some extra copies and you may let some be missing. Setting "one extra, none missing" means new copies come up one at a time before an old one goes.
- With the terms: with 2 replicas, `maxSurge 1` and `maxUnavailable 0`: at most 3 Pods, at least 2 ready at every moment: create one new, wait for ready, remove one old, repeat. Percentages round surge up and unavailable down (25 percent of 10 gives 3 and 2); both cannot be 0. Rollback: `kubectl rollout undo deployment/NAME` scales the old ReplicaSet up again; `rollout history` lists revisions up to `revisionHistoryLimit`. `Recreate` stops all old Pods first, for versions that must never run together.
- Taught in: [doc 12 section 6](12%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history).
- If they push: "How does Helm go back?" `helm rollback` to an earlier revision ([doc 19 section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases)).
- Proof level: worked arithmetic and a rolling-update simulation; the `kubectl rollout` output is a sample from the Kubernetes documentation.

**K7. What are liveness, readiness and startup probes?**

- In plain words: readiness asks "can you take visitors now?", liveness asks "are you stuck for good?", startup asks "have you finished waking up?".
- With the terms: **startup** holds the other two back until the app has started (the Accounts API: 2 s times 30 failures is a 60 s budget); **readiness** failing removes the Pod from the Service endpoints with no restart; **liveness** failing restarts the container. A new Pod `Running` but `0/1` ready usually has a failing readiness probe: the real app answers 404 on `/health`, so the probes use `/docs`. Docker only marks an unhealthy container and does not restart it.
- Taught in: [doc 12 section 7](12%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup), [doc 18 section 8](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe), [doc 05 section 8](05%20docker%20security%20and%20production_3.md#8-what-production-expects-logs-to-stdout-health-checks-restart-policies).
- If they push: "Why a startup probe?" Without it a short liveness period kills a slow-starting app in a loop.
- Proof level: probes were imitated with a small server and Docker health checks, and a timeline program; the real kubelet was not run.

**K8. What do requests and limits do, and what is `OOMKilled`?**

- In plain words: the request is the seat you reserve; the limit is the ceiling. Go over the memory ceiling and the box is killed; go over the processor ceiling and it only slows down.
- With the terms: the scheduler books **requests** on a node (and they weigh CPU under contention); **limits** are enforced by the kernel. Memory over the limit gives `OOMKilled`, exit 137 (128 plus 9); CPU is throttled. QoS classes: `Guaranteed` (requests equal limits), `Burstable`, `BestEffort`; the Accounts API Deployment is Burstable (requests 100m and 128Mi, limits 500m and 256Mi). Idle use is about 62 MiB; under 48m or 64m the real container was killed at start, under 96m it ran.
- Taught in: [doc 12 section 8](12%20pods%20and%20deployments_5.md#8-resource-requests-and-limits-and-oomkilled), [doc 18 section 9](18%20kubectl%20and%20troubleshooting_3.md#9-oomkilled), [doc 05 section 4](05%20docker%20security%20and%20production_2.md#4-resource-limits-memory-cpu-and-process-count).
- If they push: "Which decides where a Pod is placed?" The requests, not the limits ([doc 18 section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)).
- Proof level: real Docker runs with memory limits; a QoS program on the real file; the Kubernetes events are samples.

**K9. What is a Service, and what do you check when it has no endpoints?**

- In plain words: a Pod's address changes whenever it is replaced, so a Service is a fixed address and name that always points to whichever healthy Pods exist.
- With the terms: a stable virtual IP and DNS name in front of Pods chosen by a label selector, kept as EndpointSlices; a Pod whose readiness fails is removed. ClusterIP is inside the cluster only; NodePort adds a port (30000 to 32767) on every node; LoadBalancer adds a cloud load balancer. `port` is where the Service listens, `targetPort` the Pod's port (8000 for the Accounts API, Service port 80). No endpoints: check that the selector matches the Pod labels exactly, the namespace, readiness, and `targetPort`.
- Taught in: [doc 14 section 2](14%20services%20and%20ingress_1.md#2-why-pod-addresses-are-not-stable), [doc 14 section 3](14%20services%20and%20ingress_1.md#3-services-clusterip-nodeport-and-loadbalancer), [doc 14 section 4](14%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints), [doc 18 section 10](18%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label).
- If they push: "What does kube-proxy do?" It programs iptables, IPVS or nftables so a connection to the virtual address is rewritten to a ready Pod ([doc 14 section 5](14%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)).
- Proof level: a program read the real Service and Deployment files and found they agree; kube-proxy rules are a simulation; the empty-endpoints output is a sample.

**K10. What is the full DNS name of a Service, and how is an Ingress different from a LoadBalancer?**

- In plain words: every Service gets a name like a street address. An Ingress is a receptionist who reads the web address and sends the visitor to the right Service.
- With the terms: `service.namespace.svc.cluster.local`; the short name works inside the same namespace because of the Pod's search list. A LoadBalancer is one layer-4 load balancer per Service; an **Ingress** is HTTP routing by host and path to many Services behind one entry, and needs an ingress controller to be installed. TLS normally ends at the controller; the certificate and key are a `kubernetes.io/tls` Secret named in the Ingress. The community `ingress-nginx` controller was retired in March 2026 ([doc 14](14%20services%20and%20ingress_1.md) says so), so the class is whatever controller the cluster runs.
- Taught in: [doc 14 section 6](14%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal), [doc 14 section 7](14%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls), [doc 14 section 8](14%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends).
- If they push: "Headless Service?" `clusterIP: None`: DNS returns the Pod addresses; a StatefulSet database needs it (K13).
- Proof level: name building and a router stand-in run for real; a real self-signed certificate was made and read back for a test host name; no controller ran.

**K11. How do you stop the web tier from talking to the database directly? Does a namespace isolate the network?**

- In plain words: a namespace is a folder for names, not a wall. To build a wall you write a rule that says who may knock on the database door.
- With the terms: a **NetworkPolicy**: default-deny for the namespace plus an allow policy on the database that accepts only the API Pods on port 5432. It works only if the network plugin (CNI) enforces policies. The namespace scopes names, permissions and quotas but not traffic by default.
- Taught in: [doc 14 section 9](14%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which), [doc 10 section 8](10%20kubernetes%20fundamentals_4.md#8-namespaces-contexts-and-the-kubeconfig-file).
- If they push: "How do you avoid running a command on production by mistake?" Check `kubectl config current-context`; contexts and `-n` choose the target ([doc 18 section 3](18%20kubectl%20and%20troubleshooting_1.md#3-kubeconfig-and-contexts-which-cluster-am-i-talking-to)).
- Proof level: the real policy files were evaluated by a simulation and validated offline; a network plugin was not run.

**K12. What is the difference between a ConfigMap and a Secret, and is a Secret encrypted?**

- In plain words: a ConfigMap is a note with ordinary settings. A Secret is a note with passwords, but by default it is only written in a different alphabet, not locked.
- With the terms: both can be environment variables (`envFrom`) or files. Environment values are copied at start, so a change needs a rollout; mounted files refresh after a delay (not a `subPath` mount). A Secret's values are base64, which anyone can reverse; protection comes from RBAC, encryption at rest and keeping real values out of Git (the example file holds placeholders). In the series the ConfigMap is `accounts-api-config` and the Secrets are `accounts-api-secrets` and `accounts-db-credentials`.
- Taught in: [doc 16 section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files), [doc 16 section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted), [doc 19 section 3](19%20kubernetes%20for%20the%20fastapi%20app_2.md#3-configuration-and-secrets-for-the-app).
- If they push: "Why is a Helm chart's Pod annotated with a checksum?" So a ConfigMap change changes the Pod template and the Deployment rolls ([doc 19 section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file)).
- Proof level: Docker runs showed env against mounted files; the base64 decoding is real; the keys were checked against the app's real settings class.

**K13. Why is a database a StatefulSet and not a Deployment? Explain PV, PVC and StorageClass.**

- In plain words: database copies are not interchangeable: each needs its own name and its own disk. A claim is a request for a disk; the class says how to make one.
- With the terms: a **StatefulSet** gives stable names (`accounts-db-0`), a stable DNS name through a headless Service and its own claim from `volumeClaimTemplates` (`data-accounts-db-0`); it does **not** replicate data. A **PV** is storage, a **PVC** a request for size and access mode, and a **StorageClass** names a provisioner that creates the PV on demand. By default the claims are kept when you scale down. `PGDATA` was set to a subfolder because a mount holding `lost+found` makes `initdb` fail (real run).
- Taught in: [doc 16 section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment), [doc 16 section 5](16%20config%20secrets%20and%20storage_2.md#5-persistentvolumes-claims-and-storage-classes), [doc 16 section 4](16%20config%20secrets%20and%20storage_2.md#4-volumes-emptydir-hostpath-and-what-each-one-survives).
- If they push: "PVC stuck Pending?" No volume of the class fits, no provisioner or default class, or `WaitForFirstConsumer` ([doc 18 section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)).
- Proof level: the StatefulSet file was validated and its naming simulated; the `initdb` failure was a real Docker run; the storage listing is a sample.

**K14. A Pod does not work. What do you do first?**

- In plain words: read what the cluster already wrote down about it, in order, before guessing.
- With the terms: `kubectl get pods` (state), `kubectl describe pod` (the events at the bottom), `kubectl logs` with `--previous` for a crashed container. `ImagePullBackOff`: wrong name or tag, or a private registry without a pull secret. `CrashLoopBackOff`: the delay doubles (10, 20, 40 s up to 300 s); read the previous log. `Pending`: no node with enough unreserved requests, or an unbound PVC. `0/1` ready: the readiness probe. `OOMKilled`: exit 137. A Service with no endpoints: compare selector and labels.
- Taught in: [doc 18 section 4](18%20kubectl%20and%20troubleshooting_1.md#4-a-method-events-then-describe-then-logs), [doc 18 section 5](18%20kubectl%20and%20troubleshooting_2.md#5-imagepullbackoff), [doc 18 section 6](18%20kubectl%20and%20troubleshooting_2.md#6-crashloopbackoff), [doc 18 section 7](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage), [doc 18 section 8](18%20kubectl%20and%20troubleshooting_3.md#8-a-failing-readiness-probe), [doc 18 section 9](18%20kubectl%20and%20troubleshooting_3.md#9-oomkilled), [doc 18 section 10](18%20kubectl%20and%20troubleshooting_3.md#10-a-service-with-no-endpoints-the-wrong-label).
- If they push: "Can you check a manifest before it reaches the cluster?" `kubectl apply --dry-run=server`, `kubectl diff` and offline `kubernetes-validate --strict`, which proves shape only: every broken file of [doc 18](18%20kubectl%20and%20troubleshooting_1.md) passes it.
- Proof level: six broken manifests, each validated offline; Docker reproduced the missing-tag, crash, memory and probe symptoms; the `describe` tables are samples.

**K15. How did you run your own app on Kubernetes, in order?**

- In plain words: first the rooms (namespaces), then the settings and secrets, then the database, then a one-time job that makes the tables, then the app and its front door, and a way to grow and a way to go back.
- With the terms: Namespace, ConfigMap and Secrets, the database Service and StatefulSet, the **Job** `accounts-db-init` (runs `python3 init_db.py --wait 60` once, with retries), the Deployment `accounts-api`, Service, Ingress and HPA. Dev and prod use the same files with `-n accounts-dev` or `-n accounts-prod` (or Helm values). The HPA: `desired = ceil(current x current value / target value)`, on CPU use over the CPU request, with a band, a min and max (2 to 6) and a 300 s window on the way down. A pipeline ServiceAccount `jenkins-deployer` has a Role that may patch Deployments and manage Jobs in one namespace. The Job exists because many replicas starting together would race on schema work; the Accounts API has no migrations of its own.
- Taught in: [doc 19 section 2](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line), [doc 19 section 7](19%20kubernetes%20for%20the%20fastapi%20app_4.md#7-creating-the-database-tables-with-a-job-before-the-new-version), [doc 19 section 4](19%20kubernetes%20for%20the%20fastapi%20app_2.md#4-scaling-replicas-and-the-horizontal-pod-autoscaler), [doc 19 section 5](19%20kubernetes%20for%20the%20fastapi%20app_3.md#5-namespaces-for-dev-and-prod), [doc 19 section 6](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts), [doc 19 section 8](19%20kubernetes%20for%20the%20fastapi%20app_4.md#8-helm-in-plain-terms-charts-values-and-releases), [doc 19 section 9](19%20kubernetes%20for%20the%20fastapi%20app_5.md#9-the-helm-chart-for-the-accounts-api-file-by-file).
- If they push: "How do you roll out a new image?" `kubectl set image deployment/accounts-api accounts-api=<image>:<tag>` then `rollout status`, undo with `rollout undo` (or `helm upgrade --install ... --set image.tag=...` and `helm rollback`) ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).
- Proof level: all files validated offline against 1.34 and 1.37; the Job's container part was run with Docker (500 before, 201 after); a RBAC and an HPA simulation; no `kubectl` or `helm` command was run, and the Helm chart was rendered by a hand-made renderer labelled "not Helm output".

**3. How to use the questions.** K14 is the one to practise out loud, because "what do you do when a Pod is Pending?" is asked in nearly every Kubernetes interview. Say the order (events, describe, logs), then the two big causes of `Pending`, then the fix. If you are asked "have you used it in production?", the true answer from this series is "I built and validated the manifests and chart for a small app and ran the container parts; I have not operated a cluster": see the speaking guide in [section 12](29%20the%20whole%20pipeline%20recap_6.md#12-the-practice-file-and-how-to-use-this-doc-for-interview-preparation).

### Connecting back

The simple version said the section covers what Kubernetes is for, how a declared state becomes Pods, how traffic finds them, where settings and data live, and what to do on a failure. K1 to K3 are the idea, K4 to K8 the workload, K9 to K11 traffic and walls, K12 and K13 settings and storage, K14 a failure and K15 the whole app. The ship example maps to K2: the captain's order is the `spec`, the crew's rounds are the reconciliation loop, and the proof-level line is the log of which drills were real.

---

## 8. Interview questions: Jenkins

### Simple version

Fourteen questions about Jenkins and CI/CD: what continuous integration is, how Jenkins is built, how a build starts, how a pipeline file is written, how secrets are kept out of the log, and how the pipeline of the Accounts API runs from a push to a deploy. Jenkins could not be installed on the machine that wrote the series, so every answer states what backed it: the Jenkins documentation, or a small stand-in runner that follows the documented behaviour.

### Real-life example

A factory conveyor belt with checkpoints. A part is placed on the belt (the push), moves past inspection stations (the stages), is boxed and labelled (the image), and is shipped only if a supervisor signs (the approval). The foreman (Jenkins) does not make anything; he runs the belt and writes down what happened at each station. The questions are about the belt, the stations, the signature and the log book.

### Real-world use case

CI/CD is on the resume, and "Jenkins" is the tool most interviews use to ask about it. Expect "explain your pipeline", "how do you keep secrets safe", "what do you do when a build fails" and "how does the build start". A candidate who can explain the pipeline of the Accounts API stage by stage, with the reason for the order, has answered half the interview.

### Technical deep dive

**1. What backs these answers.** **No real Jenkins ran.** Three routes to obtain it (Maven Central, the Jenkins repository, Docker Hub) returned 403 from the network settings and were not worked around ([doc 21 section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up), [doc 21 section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured)). What did run: a **stand-in runner** (`minirunner`) that reads a Jenkinsfile and runs its `sh` lines, shown in full in [doc 22 section 11](22%20the%20jenkinsfile_5.md#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc); a fake Jenkins that answers 201 to the trigger URL; the real webhook receiver; real git, pip, `ruff`, pytest, PostgreSQL and Docker for the stage contents; and a real Groovy compiler for the syntax check. Jenkins behaviour (the queue, plugins, `input`, `withCredentials`, the order of `post`) is from the Jenkins documentation, with links, and from the runner that implements the documented rules ([doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)).

**2. The questions.**

**J1. What is the difference between continuous integration, continuous delivery and continuous deployment?**

- In plain words: integration means every change is built and tested automatically. Delivery means it is also packed and ready to release, but a person presses the button. Deployment means no person: every change that passes goes live.
- With the terms: CI builds and tests every change; **continuous delivery** also packages and releases to a test or staging place and a person approves production; **continuous deployment** removes the approval. When a test fails the stage fails, the later stages are skipped, no artifact is produced and the build is marked failed. The Accounts API pipeline is continuous delivery: it stops at `Approve prod`.
- Taught in: [doc 21 section 2](21%20cicd%20and%20jenkins%20architecture_1.md#2-continuous-integration-delivery-and-deployment-where-the-human-is), [doc 24 section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod).
- If they push: "Why does the person sit before production?" Production is the hard-to-undo step ([doc 24 section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod)).
- Proof level: a small shell model ran with exit codes; the definitions are from documentation.

**J2. What are the Jenkins controller, agent, executor and label, and why set the built-in node to zero executors?**

- In plain words: the controller is the manager's office; agents are the workers' rooms where the work happens; an executor is one workbench; a label is a sign on the door ("linux", "docker").
- With the terms: the **controller** is the Jenkins service: web page, queue, scheduler, configuration and `JENKINS_HOME`. An **agent** connects to it and runs builds. An **executor** is a slot that runs one build at a time; a **label** chooses where a job runs. With 0 executors on the built-in node, builds cannot slow the controller or read `JENKINS_HOME` (credentials, jobs, users). Back up `JENKINS_HOME` and the key that encrypts the credentials.
- Taught in: [doc 21 section 3](21%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels), [doc 21 section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller), [doc 21 section 7](21%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up).
- If they push: "A build sits in the queue and never starts?" No online node has the label, or all matching executors are busy; the log says "Still waiting to schedule task" ([doc 22 section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)).
- Proof level: a queue model run for real; the architecture is from Jenkins documentation.

**J3. Freestyle job, pipeline job and multibranch pipeline: what is the difference?**

- In plain words: in a freestyle job you click the steps together in a web page; in a pipeline the steps are a script kept in git, so they are reviewed and versioned; a multibranch pipeline makes one job per branch automatically.
- With the terms: a pipeline's steps are the **Jenkinsfile** in the repository (`accounts-api-pipeline` is a pipeline job); a multibranch job scans a repository and builds each branch and pull request that has a Jenkinsfile, and `BRANCH_NAME` tells the file where it runs. Almost every feature comes from **plugins**; a step of a missing plugin fails with "No such DSL method".
- Taught in: [doc 21 section 4](21%20cicd%20and%20jenkins%20architecture_2.md#4-jobs-against-pipelines-plugins-credentials-and-the-workspace), [doc 22 section 2](22%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines), [doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines).
- If they push: "A shared library?" A repository of steps in `vars/` loaded with `@Library('name@version') _`; pin a version so a change cannot break every pipeline at once ([doc 22 section 10](22%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)).
- Proof level: documentation and the stand-in runner; no plugin was installed.

**J4. Declarative or scripted pipeline, and what are the parts of the skeleton?**

- In plain words: declarative is a form with fixed boxes that Jenkins checks before it starts; scripted is free-form code. Use the form unless you cannot.
- With the terms: `pipeline { agent ...; stages { stage('x') { steps { ... } } } post { ... } }`. A stage has exactly one of `steps`, `stages`, `parallel` or `matrix`. `agent any` takes any agent; `agent { label 'linux' }` restricts to agents with the label and waits in the queue if none is free. Also `environment` (variables), `parameters` (values asked of the person, read as `params.NAME`) and `options` (`timeout`, `retry`, `timestamps`).
- Taught in: [doc 22 section 2](22%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines), [doc 22 section 3](22%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), [doc 22 section 6](22%20the%20jenkinsfile_2.md#6-environment-parameters-and-options).
- If they push: "stash against archiveArtifacts?" `stash` keeps files for later stages of the same build; `archiveArtifacts` keeps them with the build record ([doc 22 section 4](22%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)).
- Proof level: every Jenkinsfile of [doc 22](22%20the%20jenkinsfile_1.md) was run by the stand-in runner, and the Jenkinsfile of the Accounts API pipeline was compile-checked with a real Groovy compiler ([doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)); the real Jenkins parser was not run.

**J5. How can a build start, and why is a webhook better than polling?**

- In plain words: a person can press a button, a clock can ring, Jenkins can keep asking "any news?" (polling), or the code host can ring Jenkins the moment something happens (a webhook). Ringing is faster and cheaper than asking.
- With the terms: manual, cron (`H/15 * * * *` means every 15 minutes at a hashed offset so jobs do not all start together), SCM polling, an upstream job, a webhook, or the REST call `POST /job/accounts-api-pipeline/buildWithParameters` with a user and an **API token** (answer 201 with a `Location` header pointing at the queue item; a token needs no CSRF crumb). In the measurement a hook ran in about 27 ms; polling every 4 seconds waited 1.6 to 3.5 s and could merge several pushes into one build. Poll only when the code host cannot reach Jenkins.
- Taught in: [doc 21 section 5](21%20cicd%20and%20jenkins%20architecture_2.md#5-how-a-build-starts-manual-polling-schedule-and-upstream), [doc 21 section 6](21%20cicd%20and%20jenkins%20architecture_2.md#6-why-a-webhook-beats-polling-measured).
- If they push: "Is basic authentication safe?" Only over HTTPS; it is base64 encoding ([doc 21 section 8](21%20cicd%20and%20jenkins%20architecture_3.md#8-security-basics-users-permissions-and-keeping-builds-off-the-controller)).
- Proof level: a hook and a polling loop were measured on a stand-in; the trigger call went to a stub that returns 201; the status codes 401 and 404 of the stub are its own, only 201 and `Location` are from the documentation.

**J6. How do you secure a webhook endpoint?**

- In plain words: GitHub stamps each message with a signature made from a shared secret. The receiver recomputes the stamp and throws the message away if it does not match.
- With the terms: verify `X-Hub-Signature-256`, the HMAC-SHA256 of the **raw body** with the shared secret, compared in constant time (`hmac.compare_digest`); use HTTPS; reject with 401 before doing any work. Remember `X-GitHub-Delivery` ids and answer 200 `duplicate` for a repeat; only a push to `refs/heads/main` triggers. If Jenkins is unreachable the receiver answers 502 and forgets the id so a redelivery can retry.
- Taught in: [doc 24 section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check).
- If they push: "What if two pushes arrive 10 seconds apart?" Two builds, and the second tag carries the second build number ([doc 24 section 8](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check)).
- Proof level: real. Nine signed, tampered, wrong and missing requests, eight pytest tests, and GitHub's published test values; a delivery from GitHub itself is a sample.

**J7. How do you use a password in a pipeline, and does Jenkins hide it in the log?**

- In plain words: keep it in Jenkins' safe, ask for it by name for one block of steps, and never paste it into a command that the log prints.
- With the terms: store a **credential** and use it by id with `withCredentials` or `credentials()`; use a **single-quoted** `sh` so the shell, not Groovy, expands the variable (a double-quoted string puts the secret in the command line, and a value containing `;` can run extra commands). Jenkins masks the exact text; a reversed, partly printed or base64-encoded secret is not masked. The ids in the series: `registry-creds`, `kubeconfig-file`, `kubeconfig-prod-file`, `api-token`, `git-https`.
- Taught in: [doc 22 section 8](22%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes).
- If they push: "How do you log in to a registry without leaking the password?" `withCredentials`, single-quoted `sh` with `docker login --password-stdin`, then `docker logout` ([doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes)).
- Proof level: the masking rule is documented and the runner imitates it; the credentials store itself was not run, and the values in the doc are made up.

**J8. What are the `post` conditions, in which order do they run, and what mistake does the order allow?**

- In plain words: `post` is the tidy-up and message step after the stages. The order matters: if you clear the table before you read what was on it, the evidence is gone.
- With the terms: `always`, `changed`, `fixed`, `regression`, `aborted`, `failure`, `success`, `unstable`, `unsuccessful` and `cleanup`, which runs **last**. The pipeline used `always` to remove the test containers; that ran before the `failure` step could read the database log. The fix is `cleanup`. Put reports and notifications in `post`, and put each block on its own line.
- Taught in: [doc 22 section 5](22%20the%20jenkinsfile_2.md#5-post-always-success-and-failure), [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback).
- If they push: "How did you find it?" A stand-in that follows the documented order found it; the one written first had hidden it by running the blocks in another order ([doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured)).
- Proof level: the order is from the documentation; the bug and the fix were run on the stand-in, and a real Jenkins may differ in details.

**J9. How do you run a stage only on one branch, ask for approval, and run things in parallel?**

- In plain words: you add a condition to the stage, a question box that waits for a person, or a split that runs two things at once.
- With the terms: `when { branch 'main' }` (or `expression`, `anyOf`, `allOf`, `not`; `beforeAgent true` evaluates before an agent is taken); the `input` directive with `message`, `submitter` and `submitterParameter`, wrapped in a `timeout` (after one hour the build is aborted and production is untouched); `parallel` runs stages side by side, and `failFast true` stops the others when one fails.
- Taught in: [doc 22 section 7](22%20the%20jenkinsfile_3.md#7-when-parallel-and-input), [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes).
- If they push: "How do you stop a feature branch from deploying?" A `when { expression { env.GIT_BRANCH == 'origin/main' } }` on the push and deploy stages; the stand-in printed `skipped due to when conditional` ([doc 24 section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line)).
- Proof level: `when`, `parallel` and `input` ran on the stand-in, which answers `input` from a flag and ignores `failFast`; the real `input` page was not run.

**J10. Walk me through the pipeline of the Accounts API.**

- In plain words: when someone pushes, Jenkins checks the code, tests it with a real database, builds the box, tries the box, stores it, installs it in the test space, waits for a person, then installs it in the real space.
- With the terms: a signed webhook starts `accounts-api-pipeline`; stages `Checkout`, `Install`, `Lint`, `Test`, `Build image`, `Smoke test`, `Push to Artifactory`, `Deploy to dev`, `Approve prod`, `Deploy to prod`, with `Promote in Artifactory` between the approval and the prod deploy when Artifactory is used. Cheap checks first, hard-to-undo steps last; the image built after the tests is the one that is tried, pushed and promoted. Builds 41 to 43 each failed for a real reason and each led to one commit ([doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).
- Taught in: [doc 24 section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod), [doc 24 section 12](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#12-the-full-jenkinsfile-line-by-line), [doc 27 section 6](27%20artifactory%20with%20docker%20pip%20and%20jenkins_3.md#6-artifactory-in-the-jenkinsfile-build-info-and-promotion).
- If they push: "Does it scan the image?" No, and the doc says so: a scan stage after `Build image` is the addition ([doc 24 section 2](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#2-the-plan-from-a-push-to-a-deployed-pod), [doc 05 section 6](05%20docker%20security%20and%20production_3.md#6-image-scanning-and-reading-a-vulnerability-report), [doc 26 section 7](26%20artifactory%20fundamentals_3.md#7-where-xray-fits)).
- Proof level: every stage ran for real with its tool under the stand-in runner (not the real Jenkins); the push and deploy stages are stand-ins or samples ([section 3](29%20the%20whole%20pipeline%20recap_2.md#3-a-trace-of-one-change-through-every-stage)).

**J11. How do you name an image, and why not `latest`? How do you test with a database, and what is a smoke test?**

- In plain words: name it with the build number and the commit so you can always find where it came from; test with a throwaway real database; and after building, start the actual box and knock on it once.
- With the terms: `<BUILD_NUMBER>-<sha7>`, for example `44-1dcebe6`: unique per build, traceable to a commit, never overwritten, so a rollback is possible; labels `org.opencontainers.image.revision` and `...version` and `ci.build-number` carry the same facts. Tests use a **service container** (a PostgreSQL container with a build-specific name, `pg_isready` wait, URL by environment variable, removed in `post`): 24 tests. The **smoke test** starts the image that will be shipped and calls it; it caught a database problem that "healthy" on `/docs` did not.
- Taught in: [doc 24 section 4](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#4-checkout-the-image-tag-and-install), [doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container), [doc 24 section 6](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#6-building-the-docker-image-and-tagging-it), [doc 24 section 7](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_3.md#7-the-smoke-test-start-the-image-wait-for-healthy-call-it).
- If they push: "`No module named 'app'` only in CI?" The repository root was not on the import path; `pythonpath = .` in `pytest.ini` fixes it ([doc 24 section 5](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_2.md#5-lint-and-the-tests-against-a-postgresql-service-container)).
- Proof level: real, with stand-in base images `pybase:2` and `pgbase:1`.

**J12. How does Jenkins deploy to Kubernetes, with which rights, and what happens if the rollout fails?**

- In plain words: Jenkins holds a key that opens only one door, and uses it to say "run this new box"; if the new copies never become healthy it says "go back".
- With the terms: `kubectl set image deployment/accounts-api accounts-api=<image>` then `rollout status --timeout=180s`; the kubeconfig is a file credential for the ServiceAccount `jenkins-deployer` whose Role may patch Deployments, read Pods, logs and events, and manage Jobs in **one** namespace; one credential per environment. On failure the script runs `rollout undo`, waits for the old version, and the stage still fails so people are told. Helm needs a wider role because its release record is a Secret.
- Taught in: [doc 24 section 9](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#9-pushing-to-artifactory-and-deploying-to-kubernetes), [doc 24 section 10](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback), [doc 19 section 6](19%20kubernetes%20for%20the%20fastapi%20app_3.md#6-rbac-basics-roles-role-bindings-and-service-accounts).
- If they push: "Where does the approval for production go?" The `input` directive with a submitter group and a timeout.
- Proof level: `ci/deploy.sh` ran for real against a stub `kubectl` that labels every line "not Kubernetes"; the Role was checked by a simulation; the real `kubectl` output is a sample.

**J13. A build failed. How do you find the cause, and what do exit code 127 and "No such DSL method" mean?**

- In plain words: go to the end of the log, find the first line that says error, then read upward to the command that was running.
- With the terms: read the final line, find the first `ERROR`, read upward to the `+` command and its output. 127 means command not found (the tool is not installed on the agent: check the label or the image); "No such DSL method" means the step belongs to a plugin that is not installed, or the name is wrong; "Still waiting to schedule task" means no online agent with the label.
- Taught in: [doc 22 section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures).
- If they push: "Does `retry` help?" It can hide a real failure ([doc 22 section 9](22%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)).
- Proof level: failures were reproduced on the stand-in runner (an unknown step, a missing tool, a wrong credential id); the exact wording of real Jenkins messages may differ.

**J14. Did you run a real Jenkins for these answers? What would you say in the interview?**

- In plain words: be exact. Say what you built and what you only read.
- With the terms: "I wrote and linted the Jenkinsfile, ran its stages with their real tools on a stand-in runner, and read the Jenkins behaviour from its documentation; the first run on a real Jenkins is the first real test of `withCredentials`, `input`, `when` and `junit`." That is a strong answer because it names the limit.
- Taught in: [doc 21 section 9](21%20cicd%20and%20jenkins%20architecture_3.md#9-how-the-output-in-this-doc-was-actually-captured), [doc 22 section 12](22%20the%20jenkinsfile_5.md#12-how-the-output-in-this-doc-was-actually-captured), [doc 24 section 13](24%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured).
- If they push: "So what would you check first on a real Jenkins?" The plugins list, the agents and labels, the credential ids, and the webhook delivery log.
- Proof level: this answer is itself the proof level.

**3. How to use the questions.** J10 is the anchor: if you can say the ten stages in order and give the reason for the order, the other questions are details of one stage. J7 and J8 are the two where candidates lose marks (a secret in a double-quoted string, `always` against `cleanup`).

### Connecting back

The simple version promised fourteen questions from the idea of CI/CD to the pipeline of the Accounts API. J1 to J3 are the vocabulary and the architecture, J4 the file, J5 and J6 how a build starts and how that start is trusted, J7 to J9 the three features that interviewers probe (secrets, `post`, `when` and `input`), J10 to J12 the pipeline and its deploy, J13 failures and J14 honesty about the evidence. The conveyor-belt example fits: the foreman writes the log book (J13), the supervisor's signature is the `input` step (J9) and the key to one door is the Role of J12.

---
