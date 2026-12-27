# the name building is plain string work (real). the "zone" of known names is a made-up stand-in for CoreDNS.
# the search-list walk copies the documented resolver rule (ndots), it is a TEACHING SIMULATION of a resolver, not a real resolver.
CLUSTER = "cluster.local"

def service_fqdn(service, namespace):
    return f"{service}.{namespace}.svc.{CLUSTER}"

def pod_fqdn(pod, service, namespace):
    # only for pods behind a headless service that is the pod's governing service
    return f"{pod}.{service}.{namespace}.svc.{CLUSTER}"

print("names built from parts:")
print(" ", service_fqdn("accounts-api", "accounts-dev"))
print(" ", service_fqdn("accounts-db", "accounts-prod"))
print(" ", pod_fqdn("accounts-db-0", "accounts-db", "accounts-dev"))

# what the cluster would answer (made-up addresses)
ZONE = {
    service_fqdn("accounts-api", "accounts-dev"): ["10.96.14.20"],           # ClusterIP service: one virtual IP
    service_fqdn("accounts-api", "accounts-prod"): ["10.96.77.3"],
    service_fqdn("accounts-db", "accounts-dev"): ["10.244.2.9"],             # headless: the pod IPs
    pod_fqdn("accounts-db-0", "accounts-db", "accounts-dev"): ["10.244.2.9"],
    "api.payments.example.com": ["203.0.113.80"],
}

def resolve(name, namespace, ndots=5):
    search = [f"{namespace}.svc.{CLUSTER}", f"svc.{CLUSTER}", CLUSTER]
    if name.endswith("."):
        candidates = [name.rstrip(".")]
    elif name.count(".") >= ndots:
        candidates = [name] + [f"{name}.{s}" for s in search]
    else:
        candidates = [f"{name}.{s}" for s in search] + [name]
    print(f"\nlookup of {name!r} from a pod in namespace {namespace!r} (ndots:{ndots})")
    for i, c in enumerate(candidates, 1):
        ans = ZONE.get(c)
        print(f"  try {i}: {c:60} -> {ans if ans else 'NXDOMAIN'}")
        if ans:
            return ans

resolve("accounts-api", "accounts-dev")
resolve("accounts-api.accounts-prod", "accounts-dev")
resolve("accounts-db-0.accounts-db", "accounts-dev")
resolve("api.payments.example.com", "accounts-dev")
resolve("accounts-api", "accounts-prod")
