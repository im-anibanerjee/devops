# TEACHING SIMULATION, not a cluster, not Kubernetes output.
# the names are built from the REAL StatefulSet manifest; the timeline is a made-up model of the documented rules:
# pods are named NAME-0, NAME-1 ...; created in order, each only after the one before is Running and Ready;
# deleted in reverse order; each pod gets its own claim from volumeClaimTemplates and keeps it when the pod goes away.
# the 20 seconds a pod takes to become Ready is an invented number.
# usage: python3 statefulset_sim.py accounts-db-statefulset.yaml
import yaml, sys
ss = yaml.safe_load(open(sys.argv[1]))
name = ss["metadata"]["name"]; svc = ss["spec"]["serviceName"]; ns = ss["metadata"]["namespace"]
tpl = ss["spec"]["volumeClaimTemplates"][0]["metadata"]["name"]
print(f"statefulset {name}, governing service {svc}, claim template {tpl}, policy {ss['spec']['podManagementPolicy']}")
pods, pvcs, t = [], [], 0
def pod_dns(i): return f"{name}-{i}.{svc}.{ns}.svc.cluster.local"

def scale_up(n):
    global t
    for i in range(len(pods), n):
        if f"{tpl}-{name}-{i}" not in pvcs:
            pvcs.append(f"{tpl}-{name}-{i}"); print(f"t={t:3}s  claim {tpl}-{name}-{i} created (new)")
        else:
            print(f"t={t:3}s  claim {tpl}-{name}-{i} already exists, reused (old data is still on it)")
        print(f"t={t:3}s  pod {name}-{i} starting (needs its claim" + (f" and {name}-{i-1} Ready)" if i else ")"))
        t += 20; pods.append(f"{name}-{i}")
        print(f"t={t:3}s  pod {name}-{i} Ready   dns name {pod_dns(i)}")

def scale_down(n):
    global t
    while len(pods) > n:
        p = pods.pop(); t += 5
        print(f"t={t:3}s  pod {p} deleted (highest number first); its claim is NOT deleted")

scale_up(3); print()
print(f"pods: {pods}   claims: {pvcs}\n")
print("pod accounts-db-1 is deleted by hand (a node died); the controller makes a new one with the SAME name:")
pods.remove(f"{name}-1"); t += 2; print(f"t={t:3}s  pod {name}-1 gone")
t += 20; pods.insert(1, f"{name}-1"); print(f"t={t:3}s  pod {name}-1 Ready again, same name, same claim {tpl}-{name}-1, same dns name")
print()
scale_down(1); print(f"pods: {pods}   claims left: {pvcs}\n")
print("scale back up to 2:"); scale_up(2)
