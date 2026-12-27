# shows the http request the official python client would send to an api server, without any server.
# call_api is replaced by a function that prints the request and stops, so nothing leaves this machine.
import json
from kubernetes import client

class Captured(Exception):
    pass

def fake_call_api(self, method, url, header_params=None, body=None, post_params=None, _request_timeout=None):
    print(f"  {method} {url}")
    if body is not None:
        print("  body:", json.dumps(body)[:200] + ("..." if len(json.dumps(body)) > 200 else ""))
    raise Captured

client.ApiClient.call_api = fake_call_api
api = client.ApiClient(client.Configuration(host="https://example-api-server:6443"))
core, apps = client.CoreV1Api(api), client.AppsV1Api(api)

def attempt(title, fn):
    print(title)
    try:
        fn()
    except Captured:
        pass
    print()

dep = client.V1Deployment(
    api_version="apps/v1", kind="Deployment",
    metadata=client.V1ObjectMeta(name="accounts-api"),
    spec=client.V1DeploymentSpec(
        replicas=2,
        selector=client.V1LabelSelector(match_labels={"app.kubernetes.io/name": "accounts-api"}),
        template=client.V1PodTemplateSpec(
            metadata=client.V1ObjectMeta(labels={"app.kubernetes.io/name": "accounts-api"}),
            spec=client.V1PodSpec(containers=[client.V1Container(name="accounts-api", image="accounts-api:1.0")]),
        ),
    ),
)
attempt("kubectl apply of a Deployment (create) is a POST to the collection:",
        lambda: apps.create_namespaced_deployment("accounts-dev", dep))
attempt("kubectl get pods -n accounts-dev -l app.kubernetes.io/name=accounts-api is a GET with a query string:",
        lambda: core.list_namespaced_pod("accounts-dev", label_selector="app.kubernetes.io/name=accounts-api"))
attempt("kubectl get pod accounts-api-pod -n accounts-dev is a GET of one named object:",
        lambda: core.read_namespaced_pod("accounts-api-pod", "accounts-dev"))
attempt("kubectl delete pod accounts-api-pod -n accounts-dev is a DELETE:",
        lambda: core.delete_namespaced_pod("accounts-api-pod", "accounts-dev"))
attempt("kubectl get nodes (nodes are not in a namespace):",
        lambda: core.list_node())
attempt("kubectl scale deployment accounts-api --replicas=5 patches the scale subresource (json patch):",
        lambda: apps.patch_namespaced_deployment_scale("accounts-api", "accounts-dev", [{"op": "replace", "path": "/spec/replicas", "value": 5}]))
