# three yaml surprises that matter for Kubernetes manifests, shown with the same yaml reader (PyYAML) the validator uses
import yaml
for text in ["version: 1.0", 'version: "1.0"', "enabled: yes", 'enabled: "yes"', "port: 8000", 'port: "8000"', "zip: 08"]:
    value = yaml.safe_load(text)["version" if "version" in text else list(yaml.safe_load(text))[0]]
    print(f"{text:18} -> {value!r:10} {type(value).__name__}")
