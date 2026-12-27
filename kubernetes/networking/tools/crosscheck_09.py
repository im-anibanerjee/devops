# real check: do the Service and policies of doc 10 select the Pods of doc 09's Deployment?
import yaml, sys
net, dep_file = sys.argv[1], sys.argv[2]
dep = yaml.safe_load(open(dep_file))
tmpl = dep["spec"]["template"]["metadata"]["labels"]
sel = dep["spec"]["selector"]["matchLabels"]
ports = {p["name"]: p["containerPort"] for p in dep["spec"]["template"]["spec"]["containers"][0]["ports"]}
print("deployment", dep["metadata"]["name"], "namespace", dep["metadata"]["namespace"])
print("pod template labels:", tmpl)
print("container ports    :", ports)
def matches(selector, labels):
    return all(labels.get(k) == v for k, v in selector.items())
svc = yaml.safe_load(open(net + "/accounts-api-service.yaml"))
ok = matches(svc["spec"]["selector"], tmpl)
print("service accounts-api selects the pods :", ok, "| same namespace:", svc["metadata"]["namespace"] == dep["metadata"]["namespace"])
print("service targetPort", svc["spec"]["ports"][0]["targetPort"], "is the container port:", svc["spec"]["ports"][0]["targetPort"] in ports.values())
print("deployment selector matches its own pod labels:", matches(sel, tmpl))
for d in yaml.safe_load_all(open(net + "/networkpolicies.yaml")):
    ps = d["spec"]["podSelector"].get("matchLabels", {})
    print("policy %-34s selects the api pods: %s" % (d["metadata"]["name"], matches(ps, tmpl)))
ing = yaml.safe_load(open(net + "/accounts-api-ingress.yaml"))
b = ing["spec"]["rules"][0]["http"]["paths"][0]["backend"]["service"]
print("ingress backend: service %s port %s -> exists: %s" % (b["name"], b["port"], b["name"] == svc["metadata"]["name"] and (b["port"].get("number") == svc["spec"]["ports"][0]["port"] or b["port"].get("name") == svc["spec"]["ports"][0]["name"])))
