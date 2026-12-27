# TEACHING REIMPLEMENTATION of the documented Quality of Service rule (not kubernetes code):
#   Guaranteed: every container has cpu and memory limits, and requests equal to the limits (a missing request defaults to the limit)
#   BestEffort: no container has any request or limit
#   Burstable:  everything else
import yaml, sys

def qos(containers):
    any_set = all_guaranteed = False
    guaranteed = True
    for c in containers:
        r = (c.get("resources") or {}).get("requests", {}) or {}
        l = (c.get("resources") or {}).get("limits", {}) or {}
        if r or l:
            any_set = True
        for res in ("cpu", "memory"):
            lim = l.get(res)
            req = r.get(res, lim)
            if lim is None or req != lim:
                guaranteed = False
    if not any_set:
        return "BestEffort"
    return "Guaranteed" if guaranteed else "Burstable"

def containers_of(doc):
    spec = doc["spec"]["template"]["spec"] if doc["kind"] == "Deployment" else doc["spec"]
    return spec["containers"]

doc = yaml.safe_load(open("accounts-api-deployment.yaml"))
print("accounts-api-deployment.yaml:", qos(containers_of(doc)))
variants = {
    "no resources at all": [{"name": "a"}],
    "limits only (requests default to the limits)": [{"name": "a", "resources": {"limits": {"cpu": "500m", "memory": "256Mi"}}}],
    "requests equal limits": [{"name": "a", "resources": {"requests": {"cpu": "500m", "memory": "256Mi"}, "limits": {"cpu": "500m", "memory": "256Mi"}}}],
    "requests only": [{"name": "a", "resources": {"requests": {"cpu": "100m", "memory": "128Mi"}}}],
    "memory limit only, no cpu settings": [{"name": "a", "resources": {"limits": {"memory": "256Mi"}}}],
}
for k, v in variants.items():
    print(f"{k:50} -> {qos(v)}")
