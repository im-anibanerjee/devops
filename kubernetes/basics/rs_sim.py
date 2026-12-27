# TEACHING SIMULATION of what a ReplicaSet controller does on every pass. not a cluster, not kubernetes output.
# the documented idea: count the Pods whose labels match the selector (and that nobody else owns), compare with spec.replicas, create or delete the difference.
# the label matching is the same reimplementation as in doc 08 (matchLabels only here).
def matches(selector, labels):
    return all(labels.get(k) == v for k, v in selector.items())

def reconcile(title, replicas, selector, pods):
    owned = [p for p in pods if matches(selector, p["labels"]) and p["owner"] in (None, "rs")]
    diff = replicas - len(owned)
    action = f"create {diff} Pod(s)" if diff > 0 else f"delete {-diff} Pod(s)" if diff < 0 else "do nothing"
    print(title)
    print(f"  wanted {replicas}, selector {selector}")
    for p in pods:
        mark = "counted" if p in owned else "ignored"
        print(f"    {p['name']:<16} labels={p['labels']}  owner={p['owner']}  -> {mark}")
    print(f"  matching and not owned by someone else: {len(owned)}  ->  {action}\n")

print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
sel = {"app.kubernetes.io/name": "accounts-api"}
api = {"app.kubernetes.io/name": "accounts-api"}
reconcile("A. one of three Pods was deleted", 3, sel,
          [dict(name="accounts-api-a", labels=api, owner="rs"), dict(name="accounts-api-b", labels=api, owner="rs")])
reconcile("B. all three are there", 3, sel,
          [dict(name=f"accounts-api-{c}", labels=api, owner="rs") for c in "abc"])
reconcile("C. somebody starts a bare Pod with the same label (nobody owns it): the ReplicaSet counts it", 3, sel,
          [dict(name=f"accounts-api-{c}", labels=api, owner="rs") for c in "abc"] + [dict(name="debug-pod", labels=api, owner=None)])
reconcile("D. a Pod with a similar but different label value is not counted", 3, sel,
          [dict(name="accounts-api-a", labels=api, owner="rs"), dict(name="accounts-api-b", labels=api, owner="rs"),
           dict(name="account-api-c", labels={"app.kubernetes.io/name": "account-api"}, owner=None)])
