# TEACHING SIMULATION, not a cluster, not Kubernetes output.
# it applies the documented binding rules (same storage class, big enough, access modes covered, smallest fit wins)
# to the REAL PersistentVolume and PersistentVolumeClaim in the manifest file, plus made-up extra volumes.
# usage: python3 pvc_binding_sim.py volumes/pv-and-pvc.yaml
import yaml, sys, re

UNITS = {"Ki": 2**10, "Mi": 2**20, "Gi": 2**30}
def size(s): m = re.match(r"(\d+)(Ki|Mi|Gi)", s); return int(m.group(1)) * UNITS[m.group(2)]

docs = [d for d in yaml.safe_load_all(open(sys.argv[1])) if d]
pv0 = next(d for d in docs if d["kind"] == "PersistentVolume")
pvc = next(d for d in docs if d["kind"] == "PersistentVolumeClaim")

def mk(name, gi, modes, cls, reclaim="Retain"):
    return {"name": name, "bytes": gi, "modes": modes, "cls": cls, "reclaim": reclaim, "claim": None}
pvs = [mk(pv0["metadata"]["name"], size(pv0["spec"]["capacity"]["storage"]), pv0["spec"]["accessModes"], pv0["spec"]["storageClassName"], pv0["spec"]["persistentVolumeReclaimPolicy"]),
       mk("pv-tiny", 100 * 2**20, ["ReadWriteOnce"], "manual"),
       mk("pv-big-fast", 5 * 2**30, ["ReadWriteOnce"], "fast"),
       mk("pv-5gi-manual", 5 * 2**30, ["ReadWriteOnce"], "manual")]

def bind(claim):
    need = size(claim["spec"]["resources"]["requests"]["storage"]); modes = claim["spec"]["accessModes"]; cls = claim["spec"]["storageClassName"]
    ok = [p for p in pvs if p["claim"] is None and p["cls"] == cls and p["bytes"] >= need and set(modes) <= set(p["modes"])]
    print(f"claim {claim['metadata']['name']}: needs {need // 2**20} Mi, {modes}, class {cls!r}")
    for p in pvs:
        why = "taken" if p["claim"] else ("class differs" if p["cls"] != cls else ("too small" if p["bytes"] < need else ("modes differ" if not set(modes) <= set(p["modes"]) else "candidate")))
        print(f"   {p['name']:16} {p['bytes'] // 2**20:6} Mi  {p['cls']:7} -> {why}")
    if not ok:
        print("   result: Pending (no volume fits, and class has no provisioner)"); return None
    best = min(ok, key=lambda p: p["bytes"]); best["claim"] = claim["metadata"]["name"]
    print(f"   result: Bound to {best['name']} (smallest candidate)"); return best

b = bind(pvc)
print("\nclaim deleted ->", f"volume {b['name']} reclaim policy is {b['reclaim']}:",
      "the volume is kept with its data, status Released, nobody can claim it until an admin cleans it" if b["reclaim"] == "Retain" else "the volume and its data are deleted")
b["claim"] = "released"
print()
big = {"metadata": {"name": "too-big"}, "spec": {"accessModes": ["ReadWriteMany"], "storageClassName": "manual", "resources": {"requests": {"storage": "20Gi"}}}}
bind(big)
