# TEACHING SIMULATION of a reconciliation loop. not a cluster, not kubernetes output.
# it models one idea: compare desired state with actual state, then act to close the gap.
import itertools

desired = {"replicas": 3}          # what the user declared (kept in etcd in a real cluster)
actual = []                        # the pods that exist right now
counter = itertools.count(1)

def new_pod():
    return f"accounts-api-{next(counter):02d}"

def reconcile():
    # one pass of the controller: look, compare, act
    diff = desired["replicas"] - len(actual)
    if diff > 0:
        for _ in range(diff):
            p = new_pod(); actual.append(p)
            print(f"    controller: have {len(actual)-1}, want {desired['replicas']} -> create {p}")
    elif diff < 0:
        for _ in range(-diff):
            p = actual.pop()
            print(f"    controller: have {len(actual)+1}, want {desired['replicas']} -> delete {p}")
    else:
        print(f"    controller: have {len(actual)}, want {desired['replicas']} -> nothing to do")

events = [
    ("the user applies replicas: 3", lambda: None),
    ("a pod crashes (node problem)", lambda: actual.remove("accounts-api-02")),
    ("the user changes replicas to 5", lambda: desired.update(replicas=5)),
    ("two pods are deleted by mistake", lambda: [actual.pop(0), actual.pop(0)]),
    ("the user changes replicas to 2", lambda: desired.update(replicas=2)),
]
print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)")
for i, (what, act) in enumerate(events, 1):
    print(f"tick {i}: {what}")
    act()
    print(f"    state before the loop runs: {sorted(actual)}")
    reconcile()
    print(f"    state after:  {sorted(actual)}")
