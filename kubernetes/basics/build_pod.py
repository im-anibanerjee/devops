# builds a Pod with the objects of the official kubernetes python client, then shows the json the api server would receive.
# nothing is sent anywhere: this only builds and prints.
import json
from kubernetes import client

pod = client.V1Pod(
    api_version="v1",
    kind="Pod",
    metadata=client.V1ObjectMeta(
        name="accounts-api-pod",
        namespace="accounts-dev",
        labels={"app.kubernetes.io/name": "accounts-api"},
    ),
    spec=client.V1PodSpec(
        containers=[
            client.V1Container(
                name="accounts-api",
                image="accounts-api:1.0",
                ports=[client.V1ContainerPort(name="http", container_port=8000)],
            )
        ]
    ),
)
wire = client.ApiClient().sanitize_for_serialization(pod)
print(json.dumps(wire, indent=2))
print()
print("python attribute  ->  json field name (V1Container, first 8)")
for py, js in list(client.V1Container.attribute_map.items())[:8]:
    print(f"  {py:20} {js}")
print()
print("top level fields of a Pod object:", list(client.V1Pod.attribute_map.values()))
print("fields of V1PodStatus:", list(client.V1PodStatus.attribute_map.values()))
