# TEACHING SIMULATION of one documented rule: a Deployment makes a new ReplicaSet (a rollout) if and only if spec.template changes.
# it loads the real manifest, makes eight edits to a copy, and compares the "template" part of the copy with the original.
# not a cluster, not kubernetes output: the real controller compares templates with a hash, this compares them directly.
import copy, yaml

orig = yaml.safe_load(open("accounts-api-deployment.yaml"))

def edit(title, fn):
    new = copy.deepcopy(orig)
    fn(new)
    rollout = new["spec"]["template"] != orig["spec"]["template"]
    print(f"{title:<62} -> {'NEW ReplicaSet (rollout)' if rollout else 'same ReplicaSet, no rollout'}")

print("TEACHING SIMULATION (python, not a cluster, not kubernetes output)\n")
edit("kubectl scale: spec.replicas 2 -> 5",                          lambda d: d["spec"].__setitem__("replicas", 5))
edit("spec.strategy: maxSurge 1 -> 2",                               lambda d: d["spec"]["strategy"]["rollingUpdate"].__setitem__("maxSurge", 2))
edit("spec.revisionHistoryLimit 5 -> 10",                            lambda d: d["spec"].__setitem__("revisionHistoryLimit", 10))
edit("a label on the Deployment itself (metadata.labels)",          lambda d: d["metadata"]["labels"].__setitem__("team", "payments"))
edit("new image: accounts-api:1.0 -> accounts-api:1.1",              lambda d: d["spec"]["template"]["spec"]["containers"][0].__setitem__("image", "accounts-api:1.1"))
edit("memory limit 256Mi -> 512Mi",                                  lambda d: d["spec"]["template"]["spec"]["containers"][0]["resources"]["limits"].__setitem__("memory", "512Mi"))
edit("readiness probe period 5 -> 10",                               lambda d: d["spec"]["template"]["spec"]["containers"][0]["readinessProbe"].__setitem__("periodSeconds", 10))
edit("a label in the Pod template (spec.template.metadata.labels)", lambda d: d["spec"]["template"]["metadata"]["labels"].__setitem__("team", "payments"))
