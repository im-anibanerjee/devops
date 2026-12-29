# 16 — ConfigMaps, Secrets, volumes and StatefulSets, part 2 of 4: volumes and persistent storage

[Part 1](16%20config%20secrets%20and%20storage_1.md) answered where the **settings** live. This part answers **where the data lives**, and what happens to it when a Pod is deleted, moved or replaced. There are two sections: [section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives) covers the volume kinds that live and die with a Pod (`emptyDir`) or are tied to one machine (`hostPath`), and [section 5](#5-persistentvolumes-claims-and-storage-classes) covers storage that outlives every Pod: the PersistentVolume, the claim that asks for it, the StorageClass that makes it on demand, the access modes and the reclaim policy. The Docker versions of the same ideas are in [doc 03 section 7](03%20docker%20networking%20and%20volumes_3.md#7-volumes-bind-mounts-and-tmpfs-three-places-for-data) (named volumes and bind mounts) and [doc 03 section 8](03%20docker%20networking%20and%20volumes_4.md#8-the-data-loss-demonstration-and-the-fix) (what is lost when a container goes); each section here runs the Docker mirror for real and then shows the Kubernetes file that says the same thing. The database that uses these ideas is the StatefulSet of [part 3](16%20config%20secrets%20and%20storage_3.md).

**Common questions about this part, and where each one is answered:**

- What is a volume in Kubernetes, and why does a Pod need one? → [section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives)
- What is `emptyDir`, and when is its data lost? → [section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives)
- Why is `hostPath` dangerous, and when is it acceptable? → [section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives)
- What other kinds of volume are there (ConfigMap, Secret, projected, cloud disks)? → [section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives)
- What is the difference between a PersistentVolume and a PersistentVolumeClaim? → [section 5](#5-persistentvolumes-claims-and-storage-classes)
- What is a StorageClass, and what is dynamic provisioning? → [section 5](#5-persistentvolumes-claims-and-storage-classes)
- What do `ReadWriteOnce`, `ReadWriteMany` and the reclaim policies mean? → [section 5](#5-persistentvolumes-claims-and-storage-classes)
- Why is my claim stuck in `Pending`? → [section 5](#5-persistentvolumes-claims-and-storage-classes) and [doc 18](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage)

---

## 4. Volumes: emptyDir, hostPath and what each one survives

### Simple version

A container's own file system is **thrown away** when the container is replaced: that is the rule of images and layers ([doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)). A **volume** is a folder that is **attached** to the Pod from outside, so it can be shared between the containers of a Pod and, depending on its kind, can survive them. The two simplest kinds are **`emptyDir`**, an empty folder created when the Pod starts and deleted when the Pod goes (scratch space), and **`hostPath`**, a folder of the machine the Pod happens to be on (it stays, but it is tied to that one machine, and it opens a door into the machine). A third family, the **persistent** volumes of [section 5](#5-persistentvolumes-claims-and-storage-classes), is for data that must survive.

### Real-life example

A restaurant kitchen has a **tray** on the counter where the cook leaves a plate for the waiter: it is shared by the two people working that shift, and it is cleared at the end of the shift (`emptyDir`). The **pantry of the building** is a room that stays when the staff change, but it belongs to that one building, and anyone with a key to it can walk into the building's other rooms too (`hostPath`). A **rented storage unit** in another place, with its own contract, is what a database wants (a persistent volume).

### Real-world use case

The Accounts API image is built to run with a **read-only root file system** ([doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)), so the Deployment of [doc 12](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) gives it one writable place: an `emptyDir` called `tmp` mounted at `/tmp`. A sidecar container that ships the log files of the main container reads them from an `emptyDir` that both containers mount. A cache that can be rebuilt (thumbnails, a download folder) is also `emptyDir` material. A **database** is not: its folder must outlive the Pod, so it uses a claim ([section 5](#5-persistentvolumes-claims-and-storage-classes)).

### Technical deep dive — proven with Docker, and a validated manifest

![Three kinds of volume and how long their data lives](../diagrams/doc16_volume_kinds.png)

**How to read this diagram:** three columns, one per volume kind, each with a box above (what it is) and a box below (how long the data lives). The amber column, **`emptyDir`**, is scratch space shared by the containers of one Pod and **dies with the Pod**. The red column, **`hostPath`**, is a folder of the node itself: the data stays, but only on that node, and red is the colour of the risk it brings. The green column, **PVC to PV**, is a claim on storage that lives apart from any Pod and **survives Pod and node replacement**. The two grey notes at the bottom give the Docker equivalents: a Docker named volume behaves like the third column, and a Docker `tmpfs` is like an `emptyDir` kept in memory.

**1. Why a volume exists.** A container writes into its own thin layer on top of the image ([doc 01 section 6](01%20docker%20fundamentals_2.md#6-images-and-layers-what-an-image-is-made-of)); when the container is removed the layer goes. Kubernetes adds a second problem: the containers of one Pod have **separate** file systems, so two of them cannot share a file unless a volume is mounted into both. In the Pod spec a volume has two parts, written in two different places: `spec.volumes` **declares** it (a name and a kind), and `volumeMounts` inside each container says **where** in that container it appears. This split is the first thing to look for when a mount "does not work": the names must match.

**2. `emptyDir`: a manifest with two containers** (`kubernetes/config/volumes/emptydir-two-containers.yaml`; the image `python:3.13-slim` is the real one, the Docker stand-in below uses `pybase:2`):

```
 1  apiVersion: v1
 2  kind: Pod
 3  metadata:
 4    name: shared-scratch
 5    namespace: accounts-dev
 6  spec:
 7    containers:
 8      - name: writer
 9        image: python:3.13-slim
10        command: ["python", "-c", "import time; open('/scratch/hello.txt','w').write('written by writer'); time.sleep(3600)"]
11        volumeMounts:
12          - name: scratch
13            mountPath: /scratch
14      - name: reader
15        image: python:3.13-slim
16        command: ["python", "-c", "import time; time.sleep(5); print(open('/scratch/hello.txt').read()); time.sleep(3600)"]
17        volumeMounts:
18          - name: scratch
19            mountPath: /scratch
20            readOnly: true
21    volumes:
22      - name: scratch
23        emptyDir:
24          sizeLimit: 64Mi
```

**What each line does:**

- Lines 1 and 2: a Pod, a core object ([doc 10 section 6](10%20kubernetes%20fundamentals_3.md#6-objects-and-yaml-apiversion-kind-metadata-spec-and-status)); lines 3 to 5 name it and put it in `accounts-dev`.
- Lines 8 to 13, the container `writer`: its command writes the file `/scratch/hello.txt` and then sleeps for an hour so the Pod stays up. Lines 11 to 13 mount the volume named `scratch` at `/scratch`.
- Lines 14 to 20, the container `reader`: it waits 5 seconds, prints the file, and sleeps. Line 20, `readOnly: true`, makes **its** view of the folder read-only; the same volume can be writable for one container and read-only for another.
- Lines 21 to 24, `volumes`: one volume called `scratch` (line 22, the name the mounts refer to). Line 23, `emptyDir:`, is the kind: an empty folder made when the Pod is scheduled onto a node, shared by both containers. Line 24, `sizeLimit: 64Mi`, caps its size; the documentation says a Pod that writes more than the limit is evicted.
- Not shown, but available: `medium: Memory` makes the folder a RAM-backed `tmpfs` (fast, counted against the container's memory limit, gone on reboot).

The file passes `kubernetes-validate --strict` for 1.34 and 1.37 (the full list is in [section 9](16%20config%20secrets%20and%20storage_5.md#9-how-the-output-in-this-doc-was-actually-captured)). Whether the reader really sees the writer's file needs a running Pod, so it was **not run as a Pod**; the same behaviour was run with Docker.

**3. The same ideas with Docker, run for real.** Four small runs on the shared engine (the volume names start with `d11-`):

```
--- 1. two containers sharing one folder (the shape of an emptyDir in a Pod with two containers)
$ docker volume create d11-scratch
d11-scratch
$ docker run --rm -v d11-scratch:/scratch pybase:2 python3 -c "open(\"/scratch/hello.txt\",\"w\").write(\"written by writer\")"
$ docker run --rm -v d11-scratch:/scratch:ro pybase:2 python3 -c "print(open(\"/scratch/hello.txt\").read())"
written by writer
$ docker run --rm -v d11-scratch:/scratch:ro pybase:2 python3 -c "open(\"/scratch/x\",\"w\")"      (read-only mount, like readOnly: true)
OSError: [Errno 30] Read-only file system: '/scratch/x'

--- 2. the volume outlives both containers (a Docker named volume is closer to a PersistentVolume than to an emptyDir)
$ docker ps -a --filter name=^d11-
NAMES
$ docker volume ls --filter name=^d11-
DRIVER    VOLUME NAME
local     d11-scratch
$ docker run --rm -v d11-scratch:/scratch pybase:2 python3 -c "print(open(\"/scratch/hello.txt\").read())"
written by writer

--- 3. the memory-backed variant (emptyDir with medium: Memory)
$ docker run --rm --tmpfs /scratch:size=8m pybase:2 python3 -c "..." (write 1 MB, show the mount type)
['tmpfs']
size of the file: 1000000

--- 4. a bind mount, the shape of hostPath (a folder of the machine itself)
$ docker run --rm -v /tmp/d11-a/hostdir:/data pybase:2 python3 -c "print(open(\"/data/note.txt\").read())"
lives on the host

$ docker volume rm d11-scratch
d11-scratch
```

**How to read this output:** run 1 is the `emptyDir` shape: a Docker volume is created, one container writes `hello.txt` into it, a **second** container mounts the same volume with `:ro` and reads `written by writer`; a write attempt through the read-only mount fails with `Read-only file system` (errno 30), which is what `readOnly: true` on line 20 gives. Run 2 shows the difference from a true `emptyDir`: after both containers are gone (`docker ps -a` lists none), the **volume is still there** and a new container reads the same text, so a Docker named volume is closer to a persistent volume than to an `emptyDir` (an `emptyDir` is deleted with the Pod). Run 3 is the `medium: Memory` shape: `--tmpfs` gives a mount of type `tmpfs`, and a 1,000,000-byte file fits in its 8 MiB. Run 4 is the `hostPath` shape: a folder of the host mounted straight into the container, with the host's file readable inside (`lives on the host`).

**4. `hostPath`: a folder of the node.** A `hostPath` volume mounts a path of the node's own file system into the Pod. Three reasons to avoid it for applications: (1) the data is on **one node**, so if the Pod is rescheduled to another node it finds an empty or different folder; (2) it is a **door into the node**: a Pod that mounts `/` or `/var/run/docker.sock` (compare [doc 05 section 3](05%20docker%20security%20and%20production_1.md#3-read-only-file-systems-capabilities-and-no-new-privileges)) can read or change things far outside its own container; (3) the Pod then depends on the node's layout, so the same manifest behaves differently on two clusters. It is acceptable for **node-level agents** (a log collector that reads the node's log folder) and for **single-node learning clusters**, which is why the PersistentVolume example of [section 5](#5-persistentvolumes-claims-and-storage-classes) uses one. The documentation lists a `type` field (`Directory`, `DirectoryOrCreate`, `File` and others) that checks or creates the path before mounting.

**5. The other kinds, in one table.** From the documentation's list of volume types, the ones you will meet most:

| kind | what it is | how long the data lives | used in this series |
|---|---|---|---|
| `emptyDir` | empty folder (disk or memory) per Pod | until the Pod is deleted | `tmp` in [doc 12](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) |
| `hostPath` | a path of the node | as long as the node keeps it | the teaching PV in [section 5](#5-persistentvolumes-claims-and-storage-classes) |
| `configMap` | the keys of a ConfigMap as files | follows the ConfigMap, refreshed | [section 2](16%20config%20secrets%20and%20storage_1.md#2-configmaps-environment-variables-against-mounted-files) |
| `secret` | the keys of a Secret as files (memory-backed folder) | follows the Secret | [section 3](16%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted) |
| `projected` | several sources (ConfigMap, Secret, service account token) merged into one folder | as its sources | not used here |
| `downwardAPI` | the Pod's own labels, name, limits as files | the Pod | not used here |
| `persistentVolumeClaim` | a claim on storage that outlives Pods | until the claim and volume are deleted | [section 5](#5-persistentvolumes-claims-and-storage-classes), [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) |
| cloud and network disks (`csi` and the older built-in drivers) | an EBS, Azure or Google disk, an NFS share | the disk | reached through a PVC, never directly in the app's manifest |

The last row is a point of practice: application manifests almost never name a cloud disk; they name a **claim**, and the cluster maps the claim to whatever disk its storage driver provides. That keeps the manifest the same on a laptop and in the cloud.

**6. What the Accounts API uses today.** Only `emptyDir`: the `tmp` volume of [doc 12](12%20pods%20and%20deployments_5.md#9-the-deployment-manifest-for-the-accounts-api) (16 MiB, mounted at `/tmp`), because the image runs with `readOnlyRootFilesystem: true`. Doc 12 proved with Docker flags that the unchanged image answers with that mount; here the Pod in the file above shows the sharing between two containers, which doc 12's sidecar example ([doc 12 section 2](12%20pods%20and%20deployments_1.md#2-the-pod-one-or-more-containers-sharing-a-network-and-storage)) also uses. The database is the only part of the app that needs more: [section 5](#5-persistentvolumes-claims-and-storage-classes) and [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment).

### Connecting back

The simple version said a volume is a folder attached from outside, that `emptyDir` dies with the Pod, that `hostPath` stays but is tied to a machine and opens a door, and that persistent storage is a third family. The Docker runs showed the shapes (a shared folder, a read-only view, a memory-backed folder, a host folder, and a named volume that outlives its containers); the manifest showed the two-part wiring (`volumes` declares, `volumeMounts` places); and the table put every kind in its place. The kitchen tray, the building's pantry and the rented storage unit are the three columns of the diagram.

---

## 5. PersistentVolumes, claims and storage classes

### Simple version

Disk space is something an **administrator or the cloud** provides, and something an **application** asks for. Kubernetes keeps those two jobs apart with two objects. A **PersistentVolume (PV)** is a piece of real storage that exists in the cluster. A **PersistentVolumeClaim (PVC)** is the application's request: "I need 1 GiB that one node can write to". The cluster **binds** a claim to a volume that fits, and the Pod mounts the **claim**, never the disk. A **StorageClass** goes one step further: it tells the cluster **how to make a volume on demand**, so nobody has to create the PV by hand (**dynamic provisioning**). Two settings decide what happens next to the data: the **access mode** (who may use the volume at the same time) and the **reclaim policy** (what happens to the disk when the claim is deleted).

### Real-life example

A company has an **office-space department** (the cluster's storage) and teams that need desks. A team does not walk around the building looking for an empty room; it files a **request form** (the claim): "one room, 20 square metres, one team at a time". The department finds a room that fits and assigns it (binding). If the department has a standing agreement with a landlord (the StorageClass), it can **rent a new room when a form arrives** (dynamic provisioning). When the team leaves, the contract says either "empty the room and give it back" (reclaim policy `Delete`) or "lock it and keep the contents until the manager decides" (`Retain`).

### Real-world use case

The database of the Accounts API stores its data in `/var/lib/postgresql/data`. In the cluster this folder is a **PVC** that the StatefulSet of [section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment) creates for each database Pod (`data-accounts-db-0`). On a developer's kind or minikube cluster the default StorageClass makes a disk on the laptop; in the cloud the same manifest makes a cloud disk. The reclaim policy is the safety switch: a production class usually keeps the disk (`Retain`) so that deleting a claim by mistake does not delete the customers' accounts.

### Technical deep dive — a validated manifest, a binding simulation, and a documented sample

![Pod, claim, class, provisioner, volume](../diagrams/doc16_pv_pvc_sc.png)

**How to read this diagram:** read left to right along the middle row. The amber **Pod** says `volumes: claimName: data` and **uses** the blue **PVC** (the request: 1Gi, `ReadWriteOnce`, class `fast`). When no ready-made volume exists (**"no PV yet"**) the request goes to the amber **provisioner**, the program behind the StorageClass; the purple **StorageClass `fast`** above it holds the recipe (the provisioner name and the `reclaimPolicy`). The provisioner **makes** the green **PV**, a 1Gi disk, and the claim and the volume are **bound one to one**. The two boxes at the bottom are the two reclaim policies: `Delete`, red, where the disk goes with the claim, and `Retain`, green, where the disk and its data stay for an administrator.

**1. The three objects in one file** (`kubernetes/config/volumes/pv-and-pvc.yaml`; the Pod is the third document):

```
 1  apiVersion: v1
 2  kind: PersistentVolume
 3  metadata:
 4    name: pv-demo-1gi
 5    labels:
 6      purpose: teaching
 7  spec:
 8    capacity:
 9      storage: 1Gi
10    accessModes:
11      - ReadWriteOnce
12    persistentVolumeReclaimPolicy: Retain
13    storageClassName: manual
14    hostPath:
15      path: /tmp/pv-demo
16  ---
17  apiVersion: v1
18  kind: PersistentVolumeClaim
19  metadata:
20    name: pvc-demo
21    namespace: accounts-dev
22  spec:
23    accessModes:
24      - ReadWriteOnce
25    storageClassName: manual
26    resources:
27      requests:
28        storage: 500Mi
29  ---
30  apiVersion: v1
31  kind: Pod
32  metadata:
33    name: pvc-user
34    namespace: accounts-dev
35  spec:
36    containers:
37      - name: app
38        image: python:3.13-slim
39        command: ["python", "-c", "import time; open('/data/note.txt','a').write('hello\\n'); time.sleep(3600)"]
40        volumeMounts:
41          - name: data
42            mountPath: /data
43    volumes:
44      - name: data
45        persistentVolumeClaim:
46          claimName: pvc-demo
```

**What each line does:**

- Lines 1 to 15, the **PersistentVolume** `pv-demo-1gi`. A PV has **no namespace**: it belongs to the cluster, which is why there is no `namespace:` line. Lines 5 and 6 are a label, `purpose: teaching`. Lines 8 and 9: `capacity.storage: 1Gi` is its size. Lines 10 and 11: `accessModes: [ReadWriteOnce]` is how it may be mounted (explained below). Line 12 (`persistentVolumeReclaimPolicy: Retain`): keep the disk and its data when the claim goes. Line 13, `storageClassName: manual`, is a **label for matching**: the claim must ask for the same class name. Lines 14 and 15 are the **kind of disk**: `hostPath` with the path `/tmp/pv-demo`, a folder of the node, which is only suitable for a single-node learning cluster ([section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives)).
- Lines 17 to 28, the **PersistentVolumeClaim** `pvc-demo`. It lives **in a namespace** (line 21), because it is the application's object. It asks for `500Mi` (lines 26 to 28), one access mode, and the class `manual`.
- Lines 30 to 46, the **Pod** `pvc-user`. Lines 43 to 46 declare the volume as `persistentVolumeClaim` with `claimName: pvc-demo` (the Pod names the **claim**), and lines 40 to 42 mount it at `/data`. The container appends a line to `/data/note.txt`.

Every document passes `kubernetes-validate --strict` for Kubernetes 1.34 and 1.37 ([section 9](16%20config%20secrets%20and%20storage_5.md#9-how-the-output-in-this-doc-was-actually-captured)).

**2. How a claim finds a volume.** The documented rules are short: the volume's class must equal the claim's class, the volume must be **at least as big**, it must offer **every access mode** the claim asks for, and when several volumes qualify the **smallest fit** is chosen. A volume can serve only **one claim** at a time. A small program applies these rules to the **real** PV and PVC of the file above plus three made-up extra volumes. It is a **TEACHING SIMULATION, not a cluster, not Kubernetes output** (its first line says so):

```
 1  # TEACHING SIMULATION, not a cluster, not Kubernetes output.
 2  # it applies the documented binding rules (same storage class, big enough, access modes covered, smallest fit wins)
 3  # to the REAL PersistentVolume and PersistentVolumeClaim in the manifest file, plus made-up extra volumes.
 4  # usage: python3 pvc_binding_sim.py volumes/pv-and-pvc.yaml
 5  import yaml, sys, re
 6
 7  UNITS = {"Ki": 2**10, "Mi": 2**20, "Gi": 2**30}
 8  def size(s): m = re.match(r"(\d+)(Ki|Mi|Gi)", s); return int(m.group(1)) * UNITS[m.group(2)]
 9
10  docs = [d for d in yaml.safe_load_all(open(sys.argv[1])) if d]
11  pv0 = next(d for d in docs if d["kind"] == "PersistentVolume")
12  pvc = next(d for d in docs if d["kind"] == "PersistentVolumeClaim")
13
14  def mk(name, gi, modes, cls, reclaim="Retain"):
15      return {"name": name, "bytes": gi, "modes": modes, "cls": cls, "reclaim": reclaim, "claim": None}
16  pvs = [mk(pv0["metadata"]["name"], size(pv0["spec"]["capacity"]["storage"]), pv0["spec"]["accessModes"], pv0["spec"]["storageClassName"], pv0["spec"]["persistentVolumeReclaimPolicy"]),
17         mk("pv-tiny", 100 * 2**20, ["ReadWriteOnce"], "manual"),
18         mk("pv-big-fast", 5 * 2**30, ["ReadWriteOnce"], "fast"),
19         mk("pv-5gi-manual", 5 * 2**30, ["ReadWriteOnce"], "manual")]
20
21  def bind(claim):
22      need = size(claim["spec"]["resources"]["requests"]["storage"]); modes = claim["spec"]["accessModes"]; cls = claim["spec"]["storageClassName"]
23      ok = [p for p in pvs if p["claim"] is None and p["cls"] == cls and p["bytes"] >= need and set(modes) <= set(p["modes"])]
24      print(f"claim {claim['metadata']['name']}: needs {need // 2**20} Mi, {modes}, class {cls!r}")
25      for p in pvs:
26          why = "taken" if p["claim"] else ("class differs" if p["cls"] != cls else ("too small" if p["bytes"] < need else ("modes differ" if not set(modes) <= set(p["modes"]) else "candidate")))
27          print(f"   {p['name']:16} {p['bytes'] // 2**20:6} Mi  {p['cls']:7} -> {why}")
28      if not ok:
29          print("   result: Pending (no volume fits, and class has no provisioner)"); return None
30      best = min(ok, key=lambda p: p["bytes"]); best["claim"] = claim["metadata"]["name"]
31      print(f"   result: Bound to {best['name']} (smallest candidate)"); return best
32
33  b = bind(pvc)
34  print("\nclaim deleted ->", f"volume {b['name']} reclaim policy is {b['reclaim']}:",
35        "the volume is kept with its data, status Released, nobody can claim it until an admin cleans it" if b["reclaim"] == "Retain" else "the volume and its data are deleted")
36  b["claim"] = "released"
37  print()
38  big = {"metadata": {"name": "too-big"}, "spec": {"accessModes": ["ReadWriteMany"], "storageClassName": "manual", "resources": {"requests": {"storage": "20Gi"}}}}
39  bind(big)
```

**What each part does:**

- Lines 7 and 8: a unit table and `size`, which turns `500Mi` or `1Gi` into a number of bytes.
- Lines 10 to 12: read the real file and pick out its PV and its PVC.
- Lines 14 to 19: `mk` builds a volume record; the first is the **real** PV of the file; the other three are made up (`pv-tiny` 100 Mi, `pv-big-fast` 5 Gi but class `fast`, `pv-5gi-manual` 5 Gi class `manual`).
- Lines 21 to 31, `bind`: line 23 is the rule (free, same class, big enough, modes covered); lines 25 to 27 print a reason for each volume (`taken`, `class differs`, `too small`, `modes differ`, `candidate`); line 30 picks the **smallest** candidate; line 29 is the no-match case, a claim that stays **Pending**.
- Lines 33 to 36: bind the real claim, then delete it, and say what the reclaim policy does to the volume.
- Lines 38 and 39: a second claim that nothing can satisfy (20 Gi, `ReadWriteMany`).

```
claim pvc-demo: needs 500 Mi, ['ReadWriteOnce'], class 'manual'
   pv-demo-1gi        1024 Mi  manual  -> candidate
   pv-tiny             100 Mi  manual  -> too small
   pv-big-fast        5120 Mi  fast    -> class differs
   pv-5gi-manual      5120 Mi  manual  -> candidate
   result: Bound to pv-demo-1gi (smallest candidate)

claim deleted -> volume pv-demo-1gi reclaim policy is Retain: the volume is kept with its data, status Released, nobody can claim it until an admin cleans it

claim too-big: needs 20480 Mi, ['ReadWriteMany'], class 'manual'
   pv-demo-1gi        1024 Mi  manual  -> taken
   pv-tiny             100 Mi  manual  -> too small
   pv-big-fast        5120 Mi  fast    -> class differs
   pv-5gi-manual      5120 Mi  manual  -> too small
   result: Pending (no volume fits, and class has no provisioner)
```

**How to read this output:** the claim `pvc-demo` needs 500 Mi with `ReadWriteOnce` in class `manual`. Of the four volumes, `pv-tiny` is **too small**, `pv-big-fast` has a **different class**, and two are **candidates**: the real 1 Gi volume and the made-up 5 Gi one. The result is the **smallest candidate**, `pv-demo-1gi`: a claim does not waste a large volume on a small need. Then the claim is deleted: the policy of that volume is `Retain`, so the volume is **kept with its data** and its status becomes `Released`; nobody else can claim it until an administrator cleans it. The last claim asks for 20 Gi with `ReadWriteMany`: the first volume is now `taken`, the others are too small, and the result is **Pending**, because no volume fits **and the class has no provisioner** that could make one. The words in the output are the documented statuses; the numbers and the volumes are invented.

**3. What kubectl shows, and what the columns mean** (a documented sample). The Kubernetes task "Configure a Pod to Use a PersistentVolume for Storage" creates a `hostPath` volume with the same shape as the one above, then a claim, and shows three listings. **Sample from the Kubernetes documentation, not run here** (the source is in the first two lines):

```
# sample from the Kubernetes documentation, "Configure a Pod to Use a PersistentVolume for Storage", not run here
# https://kubernetes.io/docs/tasks/configure-pod-container/configure-persistent-volume-storage/
$ kubectl get pv task-pv-volume          (right after the volume is created)
NAME             CAPACITY   ACCESSMODES   RECLAIMPOLICY   STATUS      CLAIM     STORAGECLASS   REASON    AGE
task-pv-volume   10Gi       RWO           Retain          Available             manual                   4s

$ kubectl get pvc task-pv-claim          (after the claim is created)
NAME            STATUS    VOLUME           CAPACITY   ACCESSMODES   STORAGECLASS   AGE
task-pv-claim   Bound     task-pv-volume   10Gi       RWO           manual         30s

$ kubectl get pv task-pv-volume          (the same volume, now bound)
NAME             CAPACITY   ACCESSMODES   RECLAIMPOLICY   STATUS    CLAIM                   STORAGECLASS   REASON    AGE
task-pv-volume   10Gi       RWO           Retain          Bound     default/task-pv-claim   manual                   2m
```

**How to read this sample:** the first listing is the volume right after creation: `CAPACITY 10Gi`, access mode `RWO` (the short form of `ReadWriteOnce`), reclaim policy `Retain`, `STATUS Available` (free, waiting for a claim), `CLAIM` empty, class `manual`. The second is the claim: `STATUS Bound` and `VOLUME task-pv-volume` say the binding happened, and the claim took the **whole** 10Gi volume. The third is the same volume afterwards: `STATUS Bound` and `CLAIM default/task-pv-claim`, written as namespace slash name, because the volume has no namespace of its own and so names the namespace of its claim. The column header is spelled `ACCESSMODES` and `RECLAIMPOLICY` in this page's version; newer `kubectl` prints `ACCESS MODES` and `RECLAIM POLICY` with a space, a difference of the tool's version, not of the meaning. Where this series says "sample", this is the case: the lines were not produced on this machine.

**4. Access modes.** The mode says **how many nodes (and Pods) may mount the volume at once**. In the documentation's list:

| mode | short | meaning | typical backing |
|---|---|---|---|
| `ReadWriteOnce` | RWO | read and write, by **one node** at a time (several Pods on that node may share it) | a block disk (cloud disk, local disk) |
| `ReadOnlyMany` | ROX | read-only, by many nodes | a shared read-only source |
| `ReadWriteMany` | RWX | read and write, by many nodes at once | a network file system (NFS, a managed file share) |
| `ReadWriteOncePod` | RWOP | read and write by **one Pod** only (stable since Kubernetes 1.29) | a CSI driver that supports it |

A trap worth knowing: `ReadWriteOnce` is **per node**, not per Pod, and a plain cloud disk usually cannot be `ReadWriteMany`. That is one reason a database runs as **one Pod per disk** ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)), and why a Deployment with several replicas that all claim one `ReadWriteOnce` volume often ends with Pods stuck waiting. This table is from the documentation and general knowledge; it was not run (it needs a real storage driver).

**5. Reclaim policy.** What happens to the **volume** when its **claim** is deleted:

| policy | effect | when to choose it |
|---|---|---|
| `Retain` | the volume and its data stay; status `Released`; an administrator must clean it and make it available again | production data you cannot afford to lose by mistake |
| `Delete` | the volume object **and the real disk behind it** are deleted | disposable environments; the usual default of dynamically made volumes |
| `Recycle` | an old policy that wiped the volume; **deprecated** | not used |

The simulation printed the `Retain` outcome for the real file. A dynamically provisioned volume takes its policy from its StorageClass, which is the next point.

**6. StorageClass and dynamic provisioning** (`kubernetes/config/volumes/storageclass-example.yaml`):

```
 1  apiVersion: storage.k8s.io/v1
 2  kind: StorageClass
 3  metadata:
 4    name: fast-example
 5  provisioner: example.com/provisioner
 6  parameters:
 7    type: ssd
 8  reclaimPolicy: Delete
 9  allowVolumeExpansion: true
10  volumeBindingMode: WaitForFirstConsumer
```

**What each line does:**

- Lines 1 and 2: a `StorageClass`, from the API group `storage.k8s.io/v1`; like a PV it has no namespace.
- Line 4: the name a claim uses in its `storageClassName`.
- Line 5, `provisioner`: the program that makes the disks. The name here, `example.com/provisioner`, is **made up**; a real class names a storage driver of the cluster (a cloud driver, or the local-path provisioner of a laptop cluster).
- Lines 6 and 7, `parameters`: settings passed to that driver (the disk type `ssd` is an example); their meaning belongs to the driver, not to Kubernetes.
- Line 8, `reclaimPolicy: Delete`: the policy given to every volume this class makes.
- Line 9, `allowVolumeExpansion: true`: a claim may later ask for a bigger size and the driver grows the disk.
- Line 10, `volumeBindingMode: WaitForFirstConsumer`: do **not** make the disk when the claim is created; wait until a Pod that uses it is **scheduled**, so the disk is created in the same zone as the node. The default, `Immediate`, creates it at once.

The file passes the strict check for both versions. The flow with a class is the one in the diagram: the claim names the class, no PV fits, the provisioner makes one, and it is bound. A cluster usually has one class marked as the **default** (an annotation on the class), used by claims that do not name a class; which one it is depends on the cluster, and `kubectl get storageclass` shows it (not run here: no cluster).

**7. The Docker mirror.** In Docker there is no claim: you create a volume by hand, `docker volume create d11-scratch`, and mount it by name. That is **static provisioning** with one object. The run in [section 4](#4-volumes-emptydir-hostpath-and-what-each-one-survives) showed the property that matters: the named volume survived the containers. What Kubernetes adds is the **separation of roles** (the application asks, the platform provides), the **binding rules** (size, class, modes) and the **on-demand creation** by a class. A Docker volume has a *driver*, which is the same idea as a provisioner.

**8. When a claim stays `Pending`.** The three usual reasons are the ones the simulation printed: no volume of that class is big enough, the access modes do not match, or the class has no provisioner (or `WaitForFirstConsumer` is waiting because no Pod uses the claim yet). The next questions are `kubectl describe pvc` and its events; [doc 18](18%20kubectl%20and%20troubleshooting_2.md#7-pending-no-room-or-no-storage) walks through Pending Pods and claims with that method.

**9. Where the Accounts API meets this.** The `volumeClaimTemplates` of the database StatefulSet ([section 6](16%20config%20secrets%20and%20storage_3.md#6-statefulsets-why-a-database-is-not-a-deployment)) writes a claim for each database Pod, and [doc 19](19%20kubernetes%20for%20the%20fastapi%20app_1.md#2-the-manifests-for-the-accounts-api-and-postgresql-line-by-line) lists the resulting claim `data-accounts-db-0` among the objects of the full app. The API Pods themselves use no claim: they keep their state in the database, which is what lets the Deployment of [doc 12](12%20pods%20and%20deployments_2.md#5-deployments-scaling-and-rolling-updates) replace them freely.

### Connecting back

The simple version said that storage is provided on one side and requested on the other, joined by binding, with a class that can make volumes on demand, and that two settings, the access mode and the reclaim policy, decide how the data may be used and what happens to it. The manifest showed the three objects (a volume without a namespace, a claim with one, a Pod that names the claim); the simulation applied the binding rules and printed the outcomes (a fit, the smallest candidate, `Released`, `Pending`); the documented sample showed the real listings and the meaning of `Bound`; and the two tables set out the modes and the policies. The request form, the room assignment and the manager's rule are the claim, the binding and the reclaim policy.
