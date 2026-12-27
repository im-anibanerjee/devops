# TEACHING SIMULATION, not a cluster, not Kubernetes output.
# the matching rules below are the documented label-selector rules; the pods are made-up dicts.
import yaml, sys

def matches(selector, labels):
    # matchLabels: every key must be present with the same value
    for k, v in (selector.get("matchLabels") or {}).items():
        if labels.get(k) != v:
            return False
    # matchExpressions: In, NotIn, Exists, DoesNotExist
    for e in selector.get("matchExpressions") or []:
        key, op, vals = e["key"], e["operator"], e.get("values", [])
        if op == "In" and labels.get(key) not in vals: return False
        if op == "NotIn" and key in labels and labels[key] in vals: return False
        if op == "Exists" and key not in labels: return False
        if op == "DoesNotExist" and key in labels: return False
    return True

def endpoints(service, pods):
    # a service uses a plain dict selector: all pairs must match
    sel = {"matchLabels": service["spec"]["selector"]}
    ready, not_ready = [], []
    for p in pods:
        if p["namespace"] != service["metadata"]["namespace"]:
            continue
        if matches(sel, p["labels"]):
            (ready if p["ready"] else not_ready).append(p)
    return ready, not_ready

def show(title, service, pods):
    ready, not_ready = endpoints(service, pods)
    print(f"--- {title}")
    print("  endpoints (receive traffic):", [f'{p["ip"]}:{service["spec"]["ports"][0]["targetPort"]}' for p in ready] or "<none>")
    print("  matched but not ready      :", [p["name"] for p in not_ready] or "-")

service = yaml.safe_load(open(sys.argv[1]))
print("service selector read from the real manifest:", service["spec"]["selector"])
L = "app.kubernetes.io/name"
pods = [
    {"name": "accounts-api-7d9-aaa", "namespace": "accounts-dev", "ip": "10.244.1.11", "ready": True,  "labels": {L: "accounts-api", "pod-template-hash": "7d9"}},
    {"name": "accounts-api-7d9-bbb", "namespace": "accounts-dev", "ip": "10.244.2.7",  "ready": True,  "labels": {L: "accounts-api", "pod-template-hash": "7d9"}},
    {"name": "accounts-api-7d9-ccc", "namespace": "accounts-dev", "ip": "10.244.1.12", "ready": False, "labels": {L: "accounts-api", "pod-template-hash": "7d9"}},
    {"name": "accounts-db-0",        "namespace": "accounts-dev", "ip": "10.244.2.9",  "ready": True,  "labels": {L: "accounts-db"}},
    {"name": "accounts-api-other-ns", "namespace": "accounts-prod", "ip": "10.244.1.40", "ready": True, "labels": {L: "accounts-api"}},
]
show("1. three api pods, one not ready, a database pod, a pod in another namespace", service, pods)
pods[2]["ready"] = True
show("2. the third pod passes its readiness probe", service, pods)
for p in pods[:3]:
    p["labels"] = {"app": "accounts-api"}          # the template was edited with an old label name
show("3. the pods carry app=accounts-api instead of the name label (a typo-style mismatch)", service, pods)

print("\n--- matchExpressions (used by Deployments, NetworkPolicies, node affinity)")
sel = {"matchExpressions": [{"key": "tier", "operator": "In", "values": ["web", "api"]},
                            {"key": "debug", "operator": "DoesNotExist"}]}
for labels in ({"tier": "api"}, {"tier": "db"}, {"tier": "web", "debug": "true"}, {"tier": "web"}):
    print(f"  {str(labels):38} -> {matches(sel, labels)}")
