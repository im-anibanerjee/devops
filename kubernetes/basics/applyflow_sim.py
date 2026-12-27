# TEACHING SIMULATION of the path from "kubectl apply" to running Pods. not a cluster, not kubernetes output.
# it keeps the one rule that matters: components never talk to each other, they only read and write the api server (the store).
store = {"deployments": {}, "replicasets": {}, "pods": {}}   # stands for etcd, reached only through api_write
nodes = {"node-a": {"cpu_free_m": 1500}, "node-b": {"cpu_free_m": 400}, "node-c": {"cpu_free_m": 1800}}
step = 0

def say(who, what):
    global step
    step += 1
    print(f"{step:2}. {who:<20} {what}")

def api_write(kind, name, obj):
    store[kind][name] = obj          # the only way anything is stored

say("kubectl", "reads the yaml file, sends it to the api server (POST .../deployments)")
say("api server", "checks who you are, whether you may, and that the object is valid")
api_write("deployments", "accounts-api", {"replicas": 2, "image": "accounts-api:1.0", "cpu_request_m": 100})
say("api server", "stored the Deployment in etcd, answers 'created' (nothing runs yet)")

d = store["deployments"]["accounts-api"]
say("deployment ctrl", "sees a Deployment with no ReplicaSet, creates ReplicaSet accounts-api-7d9")
api_write("replicasets", "accounts-api-7d9", {"replicas": d["replicas"], "image": d["image"], "cpu_request_m": d["cpu_request_m"]})

rs = store["replicasets"]["accounts-api-7d9"]
for i in range(rs["replicas"]):
    name = f"accounts-api-7d9-{'ab'[i]}"
    api_write("pods", name, {"node": None, "phase": "Pending", "cpu_request_m": rs["cpu_request_m"], "image": rs["image"]})
    say("replicaset ctrl", f"has {i} of {rs['replicas']} Pods, creates Pod {name} (node field empty)")

for name, pod in store["pods"].items():
    if pod["node"] is None:
        fits = {n: v for n, v in nodes.items() if v["cpu_free_m"] >= pod["cpu_request_m"]}
        # score = free cpu, minus 400 for each Pod of the same app already on that node (a crude version of "spread them out")
        score = {n: fits[n]["cpu_free_m"] - 400 * sum(1 for p in store["pods"].values() if p["node"] == n) for n in fits}
        best = max(score, key=score.get)
        say("scheduler", f"Pod {name}: fits {sorted(fits)}, scores {score}, picks {best}; writes node={best}")
        pod["node"] = best
        nodes[best]["cpu_free_m"] -= pod["cpu_request_m"]

for name, pod in store["pods"].items():
    say(f"kubelet on {pod['node']}", f"sees Pod {name} assigned to it, asks the runtime to pull {pod['image']} and start it")
    pod["phase"] = "Running"
    say(f"kubelet on {pod['node']}", f"reports status of {name}: phase {pod['phase']} (written back through the api server)")

print()
print("final state in the store:")
for name, pod in store["pods"].items():
    print(f"  pod {name:20} node={pod['node']}  phase={pod['phase']}")
print("free cpu (millicores) left on nodes:", {n: v["cpu_free_m"] for n, v in nodes.items()})
