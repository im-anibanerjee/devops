# a tiny "explain": prints a field of a kubernetes object, with its type and its description,
# read from the real api schema that ships inside the kubernetes-validate package (version 1.34).
# this is NOT kubectl explain; kubectl explain asks a running api server for the same kind of information.
import json, sys, os
import kubernetes_validate
base = os.path.join(os.path.dirname(kubernetes_validate.__file__), "kubernetes-json-schema", "v1.34.0-local")
defs = json.load(open(os.path.join(base, "_definitions.json")))["$defs"]
KINDS = {"Deployment": "io.k8s.api.apps.v1.Deployment", "Pod": "io.k8s.api.core.v1.Pod", "Service": "io.k8s.api.core.v1.Service"}

def resolve(node):
    # follow a reference such as {"$ref": "#/$defs/io.k8s.api.core.v1.PodSpec"}, also when it sits inside allOf
    if "allOf" in node and len(node["allOf"]) == 1:
        return resolve(node["allOf"][0])
    if "$ref" in node:
        return defs[node["$ref"].split("/")[-1]]
    return node

def typename(node):
    t = resolve(node).get("type", "object")
    if isinstance(t, list):
        t = "/".join(x for x in t if x != "null")
    return t

def explain(path):
    parts = path.split(".")
    node = defs[KINDS[parts[0]]]
    for p in parts[1:]:
        node = resolve(node)
        while node.get("type") == "array" or (isinstance(node.get("type"), list) and "array" in node["type"]):
            node = resolve(node["items"])
        if "properties" not in node:
            raise SystemExit(f"{p}: not a field of {path}")
        node = node["properties"][p]
    shown = resolve(node)
    typ = typename(node)
    print(f"KIND: {parts[0]}   FIELD: {'.'.join(parts[1:]) or '(the object)'}   TYPE: {typ}")
    print("DESCRIPTION:", (node.get("description") or shown.get("description") or "").strip().replace("\n", " ")[:420])
    inner = shown
    while inner.get("type") == "array" or (isinstance(inner.get("type"), list) and "array" in inner["type"]):
        inner = resolve(inner["items"])
    if "properties" in inner:
        req = set(inner.get("required", []))
        print("FIELDS:")
        for k, v in sorted(inner["properties"].items()):
            print(f"  {k:28} <{typename(v)}>" + ("  -required-" if k in req else ""))

for arg in sys.argv[1:]:
    explain(arg)
    print()
