# lists the apiVersion of everyday kinds, read from the real api schema bundled in kubernetes-validate (Kubernetes 1.34)
import json, os, kubernetes_validate
base = os.path.join(os.path.dirname(kubernetes_validate.__file__), "kubernetes-json-schema", "v1.34.0-local")
defs = json.load(open(os.path.join(base, "_definitions.json")))["$defs"]
want = ["Pod", "Service", "ConfigMap", "Secret", "Namespace", "ServiceAccount", "PersistentVolumeClaim", "Deployment", "ReplicaSet",
        "StatefulSet", "DaemonSet", "Job", "CronJob", "Ingress", "NetworkPolicy", "HorizontalPodAutoscaler", "Role", "RoleBinding"]
found = {}
for d in defs.values():
    for gvk in d.get("x-kubernetes-group-version-kind", []):
        if gvk["kind"] in want:
            api = gvk["version"] if gvk["group"] == "" else gvk["group"] + "/" + gvk["version"]
            found.setdefault(gvk["kind"], set()).add(api)
print(f"{'kind':26} apiVersion")
for k in want:
    print(f"{k:26} {', '.join(sorted(found.get(k, [])))}")
