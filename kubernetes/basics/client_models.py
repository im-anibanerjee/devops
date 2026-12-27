# loads the Deployment yaml into the official python client model V1Deployment and reads fields back as python attributes.
# a real use of the kubernetes python package (real models, real parser), not a cluster: nothing is sent anywhere.
import json, yaml
from kubernetes import client

doc = yaml.safe_load(open("accounts-api-deployment.yaml"))

# deserialize() takes json text, the type name and a content type
dep = client.ApiClient().deserialize(json.dumps(doc), "V1Deployment", "application/json")
print("type of the object:", type(dep).__name__)
print("name / namespace  :", dep.metadata.name, "/", dep.metadata.namespace)
print("replicas          :", dep.spec.replicas)
print("strategy          :", dep.spec.strategy.type, "maxSurge =", dep.spec.strategy.rolling_update.max_surge, "maxUnavailable =", dep.spec.strategy.rolling_update.max_unavailable)
print("selector          :", dep.spec.selector.match_labels)
pod = dep.spec.template.spec
c = pod.containers[0]
print("container         :", c.name, c.image, "port", c.ports[0].container_port, "named", c.ports[0].name)
print("requests / limits :", c.resources.requests, "/", c.resources.limits)
for kind in ("startup_probe", "readiness_probe", "liveness_probe"):
    p = getattr(c, kind)
    print(f"{kind:<16}  : GET {p.http_get.path} port {p.http_get.port} every {p.period_seconds}s, timeout {p.timeout_seconds}s, failureThreshold {p.failure_threshold}")
print("pod securityContext      :", pod.security_context.run_as_user, pod.security_context.run_as_non_root, pod.security_context.seccomp_profile.type)
print("container securityContext:", c.security_context.read_only_root_filesystem, c.security_context.allow_privilege_escalation, c.security_context.capabilities.drop)
back = client.ApiClient().sanitize_for_serialization(dep)
print("round trip back to json keeps the camelCase names:", sorted(back["spec"]["strategy"]["rollingUpdate"]))
print("selector matches the template labels:", all(dep.spec.template.metadata.labels.get(k) == v for k, v in dep.spec.selector.match_labels.items()))
unset = client.V1Probe(http_get=client.V1HTTPGetAction(path="/docs", port="http"), period_seconds=5)
print("a probe built without timeoutSeconds, read back by the client: timeout_seconds =", unset.timeout_seconds, "(the API server fills in its default, 1)")
