# reads the made-up kubeconfig file with the official python client's own loader (the same file format kubectl uses)
from kubernetes import config
contexts, active = config.list_kube_config_contexts(config_file="kubeconfig-sample.yaml")
print("contexts found:")
for c in contexts:
    mark = "*" if c["name"] == active["name"] else " "
    print(f"  {mark} name={c['name']:14} cluster={c['context']['cluster']:14} user={c['context']['user']:15} namespace={c['context'].get('namespace')}")
print("current context:", active["name"])
