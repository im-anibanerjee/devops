# 10 — Services, DNS, Ingress and network policy, part 1 of 4: why Pod addresses cannot be used, and Services

This is doc 10 of the devops series. [Doc 08](08%20kubernetes%20fundamentals_1.md) explained what Kubernetes is and how it keeps desired state true, and [doc 09](09%20pods%20and%20deployments_1.md) built Pods, ReplicaSets and Deployments, including the readiness probe ([doc 09 section 7](09%20pods%20and%20deployments_4.md#7-probes-liveness-readiness-and-startup)) that decides whether a Pod may receive traffic. This doc answers the next question: **how does one program find another when the Pods behind it keep being replaced?** The answer is a chain of small objects: a Service (a stable address), cluster DNS (a stable name), an Ingress (one front door from outside) and a NetworkPolicy (who may talk to whom). The Docker versions of the same ideas are in [doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name) (names on a network) and [doc 03 section 3](03%20docker%20networking%20and%20volumes_1.md#3-publishing-ports-what--p-really-does) (publishing ports); this doc keeps pointing back to them.

**What is real and what is stand-in.** This machine has **no Kubernetes cluster** and none can be installed here ([doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop) and its tooling note explain why), so nothing in this doc was applied to a cluster. Three kinds of evidence are used, and each one is labelled where it appears. (1) **Real:** every manifest was checked offline with `kubernetes-validate` against the real Kubernetes API schemas (versions 1.34 and 1.37, strict mode); the matching rules, DNS name building and certificate work are real Python; and the real **Docker** behaviours that mirror each idea were run on the shared Docker engine (a name that stays while containers change, a proxy that routes by host and path, a network that hides a database). (2) **Teaching simulations:** small Python programs that apply the documented rules to made-up Pods; each one says "TEACHING SIMULATION, not a cluster, not Kubernetes output" in its first line. (3) **Documentation samples:** outputs of `kubectl` commands copied in spirit from kubernetes.io, labelled "sample from ..., not run here", with the source link, and explained line by line. Nothing is invented: if a command needs a cluster and no documentation page shows its output, the doc says so.

This is part 1 of 4. It covers what doc 10 adds ([section 1](#1-what-doc-10-adds-and-where-it-lives-the-folder-after-doc-10)), why a Pod address cannot be relied on ([section 2](#2-why-pod-addresses-are-not-stable)) and the Service types ([section 3](#3-services-clusterip-nodeport-and-loadbalancer)). Part 2 covers how a Service finds its Pods, kube-proxy and cluster DNS. Part 3 covers Ingress and TLS. Part 4 covers network policies, how the output was captured, and the questions.

**Common questions about this doc, and where each one is answered:**

- What does doc 10 add, and what does the folder look like now? → [section 1](#1-what-doc-10-adds-and-where-it-lives-the-folder-after-doc-10)
- Why can I not just call a Pod by its IP address? → [section 2](#2-why-pod-addresses-are-not-stable)
- What is a Service, and what are ClusterIP, NodePort, LoadBalancer, ExternalName and headless? → [section 3](#3-services-clusterip-nodeport-and-loadbalancer)
- What are `port`, `targetPort` and `nodePort`? → [section 3](#3-services-clusterip-nodeport-and-loadbalancer)
- How does a Service know which Pods belong to it, and what does readiness have to do with it? → [section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints)
- What does kube-proxy do, and what is the difference between iptables and IPVS mode? → [section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)
- What name do I use to call another service, and what is the search list and `ndots:5`? → [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)
- What is an Ingress, what does an ingress controller do, and how is it different from a LoadBalancer Service? → [section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)
- Where does TLS end, and how do I put a certificate on an Ingress? → [section 8](10%20services%20and%20ingress_3.md#8-tls-at-the-ingress-a-real-certificate-and-where-encryption-ends)
- How do I stop every Pod talking to every other Pod? → [section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)
- Which parts of this doc ran for real, and which are samples or simulations? → [section 11](10%20services%20and%20ingress_4.md#11-how-the-output-in-this-doc-was-actually-captured)
- What are the interview questions and the practice questions? → [section 12](10%20services%20and%20ingress_4.md#12-interview-questions-and-practice-questions)

---

## 1. What doc 10 adds, and where it lives: the folder after doc 10

### Simple version

Doc 10 adds **four doc files** (this doc is split in four parts), **six diagrams**, **one practice file** with eight solved questions, and a new folder of manifests, `kubernetes/networking/`, with the Services, the Ingress and the network policies for the Accounts API. Every manifest passed offline validation; none was applied to a cluster, because there is none here.

### Real-life example

A town gets its street signs. Doc 09 built the houses (Pods) and the building company that replaces them (Deployments). Doc 10 adds the street address that never changes even when the house behind it is rebuilt (Service), the phone-book entry (DNS), the main gate of the town (Ingress) and the rules about which streets may visit which (network policy).

### Real-world use case

In a real repository the Service, Ingress and policies sit beside the Deployment so that one `kubectl apply -f` creates the whole thing. The devops repo keeps its own copy under `kubernetes/networking/`; [doc 13](13%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) assembles the full set for the FastAPI app with the Deployment of [doc 09](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) and the config of [doc 11](11%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files).

### Technical deep dive — proven for real

**1. The folder after doc 10.** NEW marks what this doc adds. Other docs of the series add their own folders at the same time; they are shown as one line each so that the picture stays short.

```
devops/
  docs/
    devops roadmap.md                          (unchanged)
    01 .. 09                                   (written by their own docs)
    10 services and ingress_1..4.md            NEW  this doc, four parts
  diagrams/
    doc10_pod_ips.png                          NEW
    doc10_service_types.png                    NEW
    doc10_selector_endpoints.png               NEW
    doc10_dns_lookup.png                       NEW
    doc10_ingress_flow.png                     NEW
    doc10_netpol.png                           NEW
  practice/
    10 services and ingress.sh                 NEW  eight solved questions
  kubernetes/
    networking/                                NEW  (this doc)
      00-namespace.yaml                        NEW  namespace accounts-dev
      accounts-api-service.yaml                NEW  Service accounts-api (ClusterIP, 80 -> 8000)
      accounts-db-headless-service.yaml        NEW  Service accounts-db (headless, 5432)
      accounts-api-ingress.yaml                NEW  Ingress, host accounts.example.test, TLS
      networkpolicies.yaml                     NEW  default deny + two allow policies
      variants/                                NEW  teaching variants, not needed by doc 13
        accounts-api-nodeport.yaml  accounts-api-loadbalancer.yaml  external-name.yaml
        ingress-multi-route.yaml  gateway-api-httproute.yaml  networkpolicy-default-deny-all.yaml
      tools/                                   NEW  the Python tools the doc and the practice file run
        selector_demo.py  crosscheck_09.py  dns_names.py  kubeproxy_sim.py  netpol_eval.py  mini_ingress.py
    config/                                    (added by doc 11)
    accounts-api/                              (added by doc 13)
```

**2. Which file answers which question.** The five files in the top of `networking/` are the ones doc 13 uses; the `variants/` folder holds the other Service types and routing forms that the sections below explain, so that each idea has a file you can validate and read.

**3. The names these files agree on** (shared with the other docs through the board): namespace `accounts-dev` (and `accounts-prod`), Service `accounts-api` in front of the Pods labelled `app.kubernetes.io/name: accounts-api` (the label of [doc 09](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)), headless Service `accounts-db` for the database StatefulSet of [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment), and the host `accounts.example.test` (the `.test` ending is reserved for examples, so it can never be a real site).

**4. What was checked.** All of the YAML files pass `kubernetes-validate --strict` for Kubernetes 1.34 and 1.37, except one case that is a real finding: the Gateway API `HTTPRoute` has no schema in the core Kubernetes set, because it is a custom resource that a cluster only knows after Gateway API is installed ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls) explains). Every result is pasted in [section 11](10%20services%20and%20ingress_4.md#11-how-the-output-in-this-doc-was-actually-captured).

### Connecting back

The simple version said doc 10 adds docs, diagrams, a practice file and a folder of manifests that were checked but not applied. The tree shows each one, and the names list says which objects line up with the Deployment of doc 09 and the StatefulSet of doc 11.

---

## 2. Why Pod addresses are not stable

### Simple version

Every Pod gets **its own IP address**, and the address lives exactly as long as the Pod. When a Pod dies and a replacement starts (an update, a crash, a node failure, a scale-down and scale-up), the replacement is a **new Pod with a new address**. So a program that saved the old address is now calling a place where nobody lives. This is why you never call a Pod by its IP: you call something with a stable address in front of the Pods, and that is a Service.

### Real-life example

A restaurant with rotating waiters. If you memorise "waiter number 4 is Ravi" and Ravi goes home, your plan fails. If you say "the waiter for table 4" the restaurant sends whoever is on duty. The Pod IP is Ravi; the Service is "the waiter for table 4".

### Real-world use case

The Accounts API runs three copies. During a rolling update ([doc 09 section 6](09%20pods%20and%20deployments_3.md#6-rollouts-and-rollbacks-maxsurge-maxunavailable-and-history)) Kubernetes starts new Pods and stops old ones, so within a minute the three addresses are three different addresses. The web front end, the worker and the Ingress must keep working through that, so none of them may hold a Pod address. They hold the Service name `accounts-api`.

### Technical deep dive — proven for real

![Pod addresses change, a Service address does not](../diagrams/doc10_pod_ips.png)

**How to read this diagram:** the left half shows a client that saved the address `10.244.1.11` of a Pod. The Pod is deleted (red, dashed) and a replacement (amber) starts, but with a different address, `10.244.2.7`; the arrow to the old address gets no answer. The right half shows the same client holding a name, `accounts-api`, that points at a Service with a fixed virtual address (green). Behind the Service the three Pods come and go, and the amber one is a replacement, but the client never notices because it talks to the Service.

**1. What the documentation says.** Each Pod gets its own cluster-private IP address, and Pods can reach one another without address translation. The address belongs to the Pod object, so a replacement Pod, which is a different object, gets a different one. The Pod network that hands out these addresses is built by a plugin called the CNI ([section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which) comes back to it), which is also why the addresses look like `10.244.x.x` in the examples.

**2. The same thing, run for real in Docker.** A container on a Docker network also gets an address that lasts as long as the container ([doc 03 section 2](03%20docker%20networking%20and%20volumes_1.md#2-how-a-container-gets-a-network-the-bridge-host-and-none-networks)). The helper image `d10-server:1` is a 10-line Python web server (the stand-in base image is `pybase:2`, as in doc 02). Here a container is started, removed and started again, and its address is read with `docker inspect`:

```
$ docker run -d --name d10-web --network d10-net d10-server:1
$ docker inspect -f "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" d10-web
172.19.0.3
$ docker rm -f d10-web      (a "Pod" dies)
$ docker run -d --name d10-web --network d10-net d10-server:1      (a replacement "Pod" starts)
$ docker inspect ... d10-web
172.19.0.3
$ docker rm -f d10-web
```

**How to read this output:** line 2 asks Docker for the address of the container `d10-web`; the answer is `172.19.0.3`. The container is then removed (the "Pod" dies) and a new container with the same name is started. The second `docker inspect` prints **the same address again**. That surprised me, and it is kept because it is the truth: Docker handed the freed address out again, because nothing else had asked for one in between. In a busy cluster other Pods are starting all the time, so reuse cannot be counted on, and even when it happens by luck it is not a promise. The next run adds one more container in between:

```
$ docker run -d --name d10-web --network d10-net d10-server:1
$ docker inspect -f "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}" d10-web
172.19.0.3
$ docker rm -f d10-web      (the "Pod" dies)
$ docker run -d --name d10-other --network d10-net d10-server:1      (another workload takes the free address)
172.19.0.3
$ docker run -d --name d10-web --network d10-net d10-server:1      (the replacement "Pod" starts)
$ docker inspect ... d10-web
172.19.0.4
```

**How to read this output:** the first container `d10-web` has `172.19.0.3`. After it is removed, a different workload, `d10-other`, is started and takes the free address `172.19.0.3`. Now the replacement `d10-web` starts and is given `172.19.0.4`. Same name, new address. A program that had saved `172.19.0.3` would now be talking to the wrong container. (Both runs use the same Docker network, `d10-net`, so the first address is the same in both.)

**3. In Kubernetes the effect is stronger.** Docker reused an address by luck. A cluster has many nodes and many address pools, a replacement Pod may start on another node entirely (the scheduler of [doc 08 section 4](08%20kubernetes%20fundamentals_2.md#4-the-control-plane-and-the-nodes-the-parts-of-a-cluster) chooses), and during a rolling update old and new Pods exist at the same time. So the rule is simple: **a Pod address is information about this moment, not a name.**

**4. What the fix has to provide.** It must be (1) a stable address and name, (2) able to spread the calls over every healthy Pod, and (3) updated automatically when Pods come and go. [section 3](#3-services-clusterip-nodeport-and-loadbalancer) shows the object that does all three, and [section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) shows how the list of Pods behind it is kept current.

### Connecting back

The simple version said a Pod address dies with the Pod, and a replacement is a new Pod with a new address. The Docker run shows exactly that: a container with the same name got `172.19.0.4` after the other workload took `172.19.0.3`. The diagram shows the cure that the next section builds: the client holds a name that points at a Service.

---

## 3. Services: ClusterIP, NodePort and LoadBalancer

### Simple version

A **Service** is a stable address and name in front of a changing group of Pods. You give it a **selector** (a label such as `app.kubernetes.io/name: accounts-api`), and it sends every connection to one of the Pods that carry that label. There are five common shapes. **ClusterIP** (the default) is reachable only from inside the cluster. **NodePort** also opens one port on every machine of the cluster. **LoadBalancer** also asks the cloud for a public load balancer. **ExternalName** is only a DNS alias to a name outside the cluster. A **headless** Service has no virtual address at all and lets DNS hand out the Pod addresses directly.

### Real-life example

A company's front desk. The phone number of the front desk (the Service) never changes, whoever works at the desk today. A ClusterIP is an **internal extension** that only staff can dial. A NodePort is a **side door on every floor** that outsiders can knock on (a fixed door number, 30080). A LoadBalancer is a **street entrance with its own address**, built by the building owner. ExternalName is a **forwarding note** ("for payments, call the bank's number"). A headless Service is the **staff directory** that lists every person's own extension instead of one front desk.

### Real-world use case

The Accounts API Deployment has a ClusterIP Service, `accounts-api`, so the other services of the cluster can call `http://accounts-api` ([section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). The Ingress ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) sends outside traffic to that same Service. The database has a headless Service, `accounts-db`, because a StatefulSet needs each Pod to have its own stable DNS name ([doc 11 section 6](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)). A NodePort is what you use on a local learning cluster to reach something without an Ingress, and a LoadBalancer is what a cloud provider turns into a real load balancer with a public address.

### Technical deep dive — proven for real

![Service types](../diagrams/doc10_service_types.png)

**How to read this diagram:** the three big boxes are the three Service types that carry traffic, drawn as layers that each include the one to the right. **ClusterIP** (green, the base) is a Service with a virtual address and a port that forwards to the Pods behind it. **NodePort** (purple) adds a port, `30080` here, that every node of the cluster listens on and forwards to the ClusterIP. **LoadBalancer** (blue) adds a cloud load balancer with its own public address that forwards to the node ports. The red box at the top right, **ExternalName**, is not a layer at all: it only makes a DNS alias. The note at the bottom adds that ExternalName and headless Services are the two kinds that do not hand out a virtual IP.

**1. The Service that the Accounts API uses** (`kubernetes/networking/accounts-api-service.yaml`):

```
 1  apiVersion: v1
 2  kind: Service
 3  metadata:
 4    name: accounts-api
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-api
 8      app.kubernetes.io/part-of: accounts
 9  spec:
10    type: ClusterIP
11    selector:
12      app.kubernetes.io/name: accounts-api
13    ports:
14      - name: http
15        protocol: TCP
16        port: 80
17        targetPort: 8000
```

**What each line does:**

- Lines 1 and 2: `apiVersion: v1`, `kind: Service`. A Service is part of the core API group (the `v1` group), unlike a Deployment which lives in `apps/v1` ([doc 08 section 6](08%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)).
- Lines 3 to 8, `metadata`: the name `accounts-api` (this is the name other programs will call), the namespace `accounts-dev`, and two labels. The labels are on the Service itself and are only used for finding it; they are **not** what picks the Pods.
- Line 10, `type: ClusterIP`: reachable from inside the cluster only. It is the default, written out for clarity.
- Lines 11 and 12, `selector`: **this is what picks the Pods.** Every Pod in the same namespace whose labels include `app.kubernetes.io/name: accounts-api` belongs to the Service. It must match the label on the Pod template of the Deployment ([doc 09 section 9](09%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api)). A Service selector only supports this plain "all pairs must match" form.
- Lines 13 to 17, `ports`: `name: http` names the port (needed when a Service has more than one port, and used by the Ingress later); `protocol: TCP` is the default; `port: 80` is the port **the Service listens on**; `targetPort: 8000` is the port **inside the Pod** that receives the traffic. So a call to `accounts-api:80` arrives at port 8000 of a Pod, where the FastAPI app of [doc 02](02%20dockerfiles%20and%20images_4.md#10-the-dockerfile-for-the-fastapi-app-line-by-line) listens. A `targetPort` may also be the **name** of a container port (the Deployment of doc 09 names its port `http`), which lets the Pod change its number without touching the Service.

**2. The three port numbers, side by side.**

| field | where | meaning | in our files |
|---|---|---|---|
| `port` | Service | the port the Service's virtual address answers on | 80 |
| `targetPort` | Service | the port on the Pod that receives the traffic | 8000 |
| `containerPort` | Pod template | documents the port the container listens on (information only, like `EXPOSE` in [doc 02 section 4](02%20dockerfiles%20and%20images_2.md#4-settings-and-checks-env-arg-label-expose-user-and-healthcheck)) | 8000, named `http` |
| `nodePort` | Service (NodePort and LoadBalancer) | the port opened on **every node**, from the range 30000 to 32767 by default | 30080 in the variant |

**3. What `kubectl` shows for a Service (documentation sample).** No cluster is available here, so this is a labelled sample. It uses the Service `my-nginx` of the Kubernetes tutorial, not our Service:

```
# sample from the Kubernetes documentation, "Connecting Applications with Services", not run here
# https://kubernetes.io/docs/tutorials/services/connect-applications-service/
$ kubectl get svc my-nginx
NAME       TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
my-nginx   ClusterIP   10.0.162.149   <none>        80/TCP    21s

$ kubectl describe svc my-nginx
Name:                my-nginx
Namespace:           default
Labels:              run=my-nginx
Annotations:         <none>
Selector:            run=my-nginx
Type:                ClusterIP
IP Family Policy:    SingleStack
IP Families:         IPv4
IP:                  10.0.162.149
IPs:                 10.0.162.149
Port:                <unset> 80/TCP
TargetPort:          80/TCP
Endpoints:           10.244.2.5:80,10.244.3.4:80
Session Affinity:    None
Events:              <none>
```

**How to read this output:** this is **sample from the Kubernetes documentation, not run here** (the source is in the first two lines of the block). In the table, `TYPE ClusterIP` says the shape; `CLUSTER-IP 10.0.162.149` is the Service's **virtual address** (it belongs to no machine; [section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod) explains what answers it); `EXTERNAL-IP <none>` means nothing outside can reach it directly; `PORT(S) 80/TCP` is the `port`. In the `describe` output, `Selector: run=my-nginx` is the label that picks the Pods; `Port: <unset> 80/TCP` is the Service port (`<unset>` because the port has no name) and `TargetPort: 80/TCP` is the Pod port; `Endpoints: 10.244.2.5:80,10.244.3.4:80` is the **current list of Pod addresses** behind the Service (two Pods here, and [section 4](10%20services%20and%20ingress_2.md#4-how-a-service-finds-its-pods-selectors-and-endpoints) is about exactly this list); `Session Affinity: None` means consecutive calls from one client may go to different Pods; `IP Families: IPv4` says the address kind.

**4. The real Docker version of "a name in front of changing members".** Docker has a close relative of a Service: a **network alias**. Several containers on one network can carry the same alias, and Docker's built-in DNS ([doc 03 section 4](03%20docker%20networking%20and%20volumes_2.md#4-user-defined-networks-and-finding-containers-by-name)) answers with all of them. Two server containers are started with the alias `accounts-api` (a stand-in name, the same as the Service), a client asks the name eight times, then one server is removed and a replacement joins:

```
$ docker run -d --name d10-api-a --network d10-net --network-alias accounts-api -e WHO=api-a d10-server:1
$ docker run -d --name d10-api-b --network d10-net --network-alias accounts-api -e WHO=api-b d10-server:1
$ docker run --rm --network d10-net d10-client:1 accounts-api
dns answer for accounts-api: ['172.19.0.3', '172.19.0.4']
8 calls were answered by:
  5 x hello from api-a at /ping
  3 x hello from api-b at /ping

$ docker rm -f d10-api-a     (one member dies, the name stays)
$ docker run -d --name d10-api-c --network d10-net --network-alias accounts-api -e WHO=api-c d10-server:1   (a replacement joins)
$ docker run --rm --network d10-net d10-client:1 accounts-api
dns answer for accounts-api: ['172.19.0.3', '172.19.0.4']
8 calls were answered by:
  3 x hello from api-b at /ping
  5 x hello from api-c at /ping

$ docker inspect -f "{{.Name}} {{(index .NetworkSettings.Networks \"d10-net\").IPAddress}} {{(index .NetworkSettings.Networks \"d10-net\").Aliases}}" for each
/d10-api-b 172.19.0.4 [accounts-api]
/d10-api-c 172.19.0.3 [accounts-api]
```

**How to read this output:** the first client run prints `dns answer for accounts-api: ['172.19.0.3', '172.19.0.4']`: the name resolves to **both** containers, and the 8 calls were answered 5 times by `api-a` and 3 times by `api-b`, so the calls are spread over the members (not evenly, because the choice is not strictly alternating). Then `d10-api-a` is removed ("the Pod dies") and `d10-api-c` joins ("the replacement"). The second client run uses **the same name, with no change** and is answered by `api-b` and `api-c`. The last two lines show each container's own address and its alias: `api-c` took the address that `api-a` had left (`172.19.0.3` again, the reuse seen in [section 2](#2-why-pod-addresses-are-not-stable)). **What this does and does not prove:** it shows the *idea* of a Service (stable name, changing members, calls spread over them). It is **not** how a Kubernetes ClusterIP works: Docker's DNS hands out the member addresses and the client connects to one of them, whereas a ClusterIP is one virtual address and the spreading happens in the kernel ([section 5](10%20services%20and%20ingress_2.md#5-kube-proxy-how-a-virtual-address-turns-into-a-pod)). What the Docker output shows is the **headless** behaviour: a name that resolves to the members directly.

**5. The other Service shapes, as files.** Each is a few lines; the differences are in `type` and in what is missing.

`variants/accounts-api-nodeport.yaml`:

```
 1  apiVersion: v1
 2  kind: Service
 3  metadata:
 4    name: accounts-api-nodeport
 5    namespace: accounts-dev
 6  spec:
 7    type: NodePort
 8    selector:
 9      app.kubernetes.io/name: accounts-api
10    ports:
11      - name: http
12        port: 80
13        targetPort: 8000
14        nodePort: 30080
```

**What each part does:** it is the same Service with `type: NodePort` and one extra field, `nodePort: 30080`. Every node of the cluster now listens on 30080 and forwards to the Service, which forwards to a Pod's port 8000. If you leave `nodePort` out, Kubernetes picks a free one in the range 30000 to 32767. This is the form to use on a laptop cluster; in production a NodePort is usually only a stepping stone for something else (a load balancer or an Ingress controller).

`variants/accounts-api-loadbalancer.yaml`:

```
 1  apiVersion: v1
 2  kind: Service
 3  metadata:
 4    name: accounts-api-lb
 5    namespace: accounts-dev
 6  spec:
 7    type: LoadBalancer
 8    selector:
 9      app.kubernetes.io/name: accounts-api
10    ports:
11      - name: http
12        port: 80
13        targetPort: 8000
```

**What each part does:** `type: LoadBalancer` is a NodePort plus a request to the platform: "create a load balancer outside the cluster and point it at the nodes". On a cloud provider the `EXTERNAL-IP` column of `kubectl get svc` turns from pending to a real public address once the provider has made one. On a machine with no such integration (a plain laptop cluster) it stays pending forever, because nothing is there to answer the request. Each LoadBalancer Service costs one cloud load balancer, which is the reason an Ingress ([section 7](10%20services%20and%20ingress_3.md#7-ingress-and-ingress-controllers-host-and-path-routing-tls)) exists: one load balancer in front of many services.

`variants/external-name.yaml`:

```
1  apiVersion: v1
2  kind: Service
3  metadata:
4    name: payments-provider
5    namespace: accounts-dev
6  spec:
7    type: ExternalName
8    externalName: api.payments.example.com
```

**What each part does:** `type: ExternalName` has no selector and no ports. It makes the cluster DNS answer a lookup of `payments-provider` with a **CNAME** (an alias record, [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)) pointing to `api.payments.example.com`. It does not proxy anything: the Pod still connects to the outside name itself. It lets code call a stable in-cluster name for an outside service (so only one place changes when the provider changes).

`accounts-db-headless-service.yaml` (used by the database StatefulSet of [doc 11](11%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)):

```
 1  apiVersion: v1
 2  kind: Service
 3  metadata:
 4    name: accounts-db
 5    namespace: accounts-dev
 6    labels:
 7      app.kubernetes.io/name: accounts-db
 8      app.kubernetes.io/part-of: accounts
 9  spec:
10    clusterIP: None
11    selector:
12      app.kubernetes.io/name: accounts-db
13    ports:
14      - name: postgres
15        protocol: TCP
16        port: 5432
17        targetPort: 5432
```

**What each part does:** `clusterIP: None` (line 11) is what makes the Service **headless**: no virtual address is allocated and nothing is forwarded. Instead the cluster DNS answers a lookup of `accounts-db` with the addresses of the ready Pods, and gives every Pod its own name (`accounts-db-0.accounts-db...`, [section 6](10%20services%20and%20ingress_2.md#6-cluster-dns-servicenamespacesvcclusterlocal)). That is what a database needs: a client must be able to say exactly which Pod it wants (the primary, not a random replica).

**6. Do the files pass the real schema?** Every file in the folder was checked with `kubernetes-validate --strict` (offline; the tool is described in [doc 08 section 10](08%20kubernetes%20fundamentals_5.md#10-a-local-cluster-for-learning-kind-minikube-and-docker-desktop)). The run for the networking folder, for Kubernetes 1.34 and then 1.37, is pasted in [section 11](10%20services%20and%20ingress_4.md#11-how-the-output-in-this-doc-was-actually-captured). Strict mode matters: without it an unknown field passes silently. Here is what happens when the selector is misspelled (a real run on a deliberately broken copy):

```
$ sed s/selector:/selecter:/ accounts-api-service.yaml > svc-typo.yaml
$ kubernetes-validate --strict -k 1.34 svc-typo.yaml
ERROR svc-typo.yaml did not validate for resource service/accounts-api against version 1.34: spec: Additional properties are not allowed ('selecter' was unexpected)

$ grep -v pathType accounts-api-ingress.yaml > ing-nopathtype.yaml
$ kubernetes-validate --strict -k 1.34 ing-nopathtype.yaml
ERROR ing-nopathtype.yaml did not validate for resource ingress/accounts-api against version 1.34: spec.rules.0.http.paths.0: 'pathType' is a required property

$ a default-deny policy with the podSelector line removed (np-nopodsel.yaml, shown above in the doc)
$ kubernetes-validate --strict -k 1.34 np-nopodsel.yaml
INFO np-nopodsel.yaml passed for resource networkpolicy/default-deny-ingress against version 1.34
```

**How to read this output:** three broken copies. (1) `selector:` renamed `selecter:` is rejected with `Additional properties are not allowed ('selecter' was unexpected)`: the checker knows the real list of fields. (2) An Ingress without `pathType` is rejected: `'pathType' is a required property`. (3) A default-deny policy with the `podSelector: {}` line removed **passes**: the schema does not require the field. **Valid does not mean "does what you meant".** I did not find out here what an API server does with such a policy, so the rule is to always write `podSelector: {}` explicitly ([section 9](10%20services%20and%20ingress_4.md#9-network-policies-which-pods-may-talk-to-which)). Checking the shape of a file is useful and cheap, but it is not a test of behaviour; only a cluster is.

### Connecting back

The simple version said a Service is a stable address and name in front of changing Pods, in five shapes. The manifest shows the pieces (selector picks, `port` listens, `targetPort` forwards); the documentation sample shows what `kubectl` prints for it; the Docker run shows the idea working (the same name answered by different members before and after one was replaced) and says plainly where it differs from a real ClusterIP; and the variant files show how NodePort, LoadBalancer, ExternalName and headless differ from the base in a line or two.
