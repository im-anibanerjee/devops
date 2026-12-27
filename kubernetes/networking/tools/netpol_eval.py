# TEACHING SIMULATION, not a cluster, not Kubernetes output.
# it applies the documented NetworkPolicy rules (ingress only) to made-up pods, reading the REAL policy file.
# usage: python3 netpol_eval.py networkpolicies.yaml
import yaml, sys

def sel_match(sel, labels):
    return all(labels.get(k) == v for k, v in (sel or {}).get("matchLabels", {}).items())   # {} matches everything

NS = {  # namespaces and their labels (kubernetes adds kubernetes.io/metadata.name itself)
    "accounts-dev": {"kubernetes.io/metadata.name": "accounts-dev"},
    "accounts-prod": {"kubernetes.io/metadata.name": "accounts-prod"},
    "ingress-nginx": {"kubernetes.io/metadata.name": "ingress-nginx"},
}
L = "app.kubernetes.io/name"
PODS = {
    "ingress-nginx-controller": ("ingress-nginx", {L: "ingress-nginx"}),
    "accounts-api-1": ("accounts-dev", {L: "accounts-api"}),
    "accounts-db-0": ("accounts-dev", {L: "accounts-db"}),
    "toy-batch-xyz": ("accounts-dev", {L: "toy-batch"}),
    "prod-accounts-api-1": ("accounts-prod", {L: "accounts-api"}),
}

def allowed(policies, src, dst, port):
    s_ns, s_lab = PODS[src]; d_ns, d_lab = PODS[dst]
    # policies that select the destination pod, in the destination's namespace, and cover ingress
    sel = [p for p in policies if p["metadata"]["namespace"] == d_ns
           and "Ingress" in p["spec"].get("policyTypes", ["Ingress"])
           and sel_match(p["spec"]["podSelector"], d_lab)]
    if not sel:
        return True, "no policy selects the destination: everything is allowed"
    for p in sel:
        for rule in p["spec"].get("ingress", []):
            port_ok = (not rule.get("ports")) or any(x["port"] == port for x in rule["ports"])
            peer_ok = not rule.get("from")
            for peer in rule.get("from", []):
                ns_sel, pod_sel = peer.get("namespaceSelector"), peer.get("podSelector")
                ns_ok = sel_match(ns_sel, NS[s_ns]) if ns_sel is not None else (s_ns == d_ns)  # no namespaceSelector: same namespace only
                pod_ok = sel_match(pod_sel, s_lab) if pod_sel is not None else True
                if ns_ok and pod_ok: peer_ok = True
            if peer_ok and port_ok:
                return True, f"allowed by {p['metadata']['name']}"
    return False, "selected by " + ", ".join(p["metadata"]["name"] for p in sel) + " but no rule allows it"

policies = [d for d in yaml.safe_load_all(open(sys.argv[1])) if d]
tests = [("ingress-nginx-controller", "accounts-api-1", 8000), ("ingress-nginx-controller", "accounts-api-1", 22),
         ("accounts-api-1", "accounts-db-0", 5432), ("ingress-nginx-controller", "accounts-db-0", 5432),
         ("toy-batch-xyz", "accounts-api-1", 8000), ("toy-batch-xyz", "accounts-db-0", 5432),
         ("prod-accounts-api-1", "accounts-db-0", 5432), ("accounts-api-1", "toy-batch-xyz", 80)]
def run(title, pols):
    print(f"--- {title}")
    for s, d, port in tests:
        ok, why = allowed(pols, s, d, port)
        print(f"  {s:26} -> {d:15}:{port:<5} {'ALLOW' if ok else 'DENY ':5}  {why}")
run("all three policies applied", policies)
run("only the two allow policies (no default deny)", [p for p in policies if p["metadata"]["name"] != "default-deny-ingress"])
