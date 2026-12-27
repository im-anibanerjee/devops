# checks two rules that the api server enforces but a json schema cannot express (a small reimplementation, not kubernetes code):
#   1. the selector must match the labels of the pod template
#   2. maxSurge and maxUnavailable must not both be zero
import sys, yaml

def check(path):
    problems = []
    for doc in yaml.safe_load_all(open(path)):
        if not doc or doc.get("kind") != "Deployment":
            continue
        spec = doc["spec"]
        want = spec["selector"].get("matchLabels", {})
        have = spec["template"]["metadata"].get("labels", {})
        missing = {k: v for k, v in want.items() if have.get(k) != v}
        if missing:
            problems.append(f"selector {want} does not match the template labels {have}")
        ru = spec.get("strategy", {}).get("rollingUpdate")
        if ru and ru.get("maxSurge", 1) in (0, "0%") and ru.get("maxUnavailable", 1) in (0, "0%"):
            problems.append("maxSurge and maxUnavailable are both 0: the rollout could never move")
    return problems

for p in sys.argv[1:]:
    bad = check(p)
    print(f"{p}: " + ("ok" if not bad else "PROBLEM"))
    for b in bad:
        print("    -", b)
