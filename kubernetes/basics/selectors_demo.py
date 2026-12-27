# TEACHING REIMPLEMENTATION of label selector matching (not kubernetes source code).
# the rules follow the documented behaviour: matchLabels = all pairs equal, matchExpressions = In, NotIn, Exists, DoesNotExist, all must hold.
pods = {
    "accounts-api-7d9-aaa": {"app.kubernetes.io/name": "accounts-api", "app.kubernetes.io/version": "1.0", "tier": "backend"},
    "accounts-api-7d9-bbb": {"app.kubernetes.io/name": "accounts-api", "app.kubernetes.io/version": "1.1", "tier": "backend"},
    "accounts-db-0":        {"app.kubernetes.io/name": "accounts-db", "tier": "database"},
    "debug-shell":          {"run": "debug"},
}

def match_labels(selector, labels):
    return all(labels.get(k) == v for k, v in selector.items())

def match_expression(expr, labels):
    key, op, values = expr["key"], expr["operator"], expr.get("values", [])
    if op == "In": return labels.get(key) in values
    if op == "NotIn": return key not in labels or labels[key] not in values
    if op == "Exists": return key in labels
    if op == "DoesNotExist": return key not in labels
    raise ValueError(op)

def select(selector, pods):
    out = []
    for name, labels in pods.items():
        ok = match_labels(selector.get("matchLabels", {}), labels)
        ok = ok and all(match_expression(e, labels) for e in selector.get("matchExpressions", []))
        if ok: out.append(name)
    return out

tests = [
    ("matchLabels name=accounts-api", {"matchLabels": {"app.kubernetes.io/name": "accounts-api"}}),
    ("matchLabels name=accounts-api AND version=1.1", {"matchLabels": {"app.kubernetes.io/name": "accounts-api", "app.kubernetes.io/version": "1.1"}}),
    ("matchLabels with a typo: name=account-api", {"matchLabels": {"app.kubernetes.io/name": "account-api"}}),
    ("expression tier In (backend, database)", {"matchExpressions": [{"key": "tier", "operator": "In", "values": ["backend", "database"]}]}),
    ("expression tier NotIn (database)", {"matchExpressions": [{"key": "tier", "operator": "NotIn", "values": ["database"]}]}),
    ("expression tier Exists", {"matchExpressions": [{"key": "tier", "operator": "Exists"}]}),
    ("expression tier DoesNotExist", {"matchExpressions": [{"key": "tier", "operator": "DoesNotExist"}]}),
    ("empty selector {}", {}),
]
print("TEACHING REIMPLEMENTATION (python), pods in the made-up namespace:")
for n, l in pods.items(): print(f"  {n:22} {l}")
print()
for title, sel in tests:
    print(f"{title}\n    -> {select(sel, pods)}")
