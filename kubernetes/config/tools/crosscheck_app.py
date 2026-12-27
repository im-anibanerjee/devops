# real check: the names in the ConfigMap and Secret files reach the REAL settings class of the Accounts API, typed correctly.
# also checks the StatefulSet against the headless Service of doc 10. no cluster involved.
# usage: python3 crosscheck_app.py CONFIG_DIR NETWORKING_DIR APP_DIR
import sys, os, yaml
cfg, net, appdir = [os.path.abspath(a) for a in sys.argv[1:4]]
load = lambda p: [d for d in yaml.safe_load_all(open(p)) if d]
cm = load(f"{cfg}/accounts-api-configmap.yaml")[0]
sec = load(f"{cfg}/accounts-secrets.example.yaml")[0]
print("ConfigMap", cm["metadata"]["name"], "keys:", sorted(cm["data"]))
print("Secret   ", sec["metadata"]["name"], "keys:", sorted(sec["stringData"]))
env = {**cm["data"], **sec["stringData"]}              # what envFrom would put in the environment
os.environ.update(env)
os.chdir(appdir); sys.path.insert(0, appdir)
from app.config import Settings                         # the real class of the app (pydantic reads env names without case)
s = Settings(_env_file=None)
print("\nthe real Settings class, filled only from those two files:")
for k in sorted(cm["data"]) + sorted(sec["stringData"]):
    v = getattr(s, k.lower())
    shown = "<hidden>" if k in sec["stringData"] else repr(v)
    print(f"  {k:28} -> {type(v).__name__:6} {shown}")
print("  every key is a real field of Settings:", all(k.lower() in Settings.model_fields for k in env))
ss = load(f"{cfg}/accounts-db-statefulset.yaml")[0]
svc = load(f"{net}/accounts-db-headless-service.yaml")[0]
tl = ss["spec"]["template"]["metadata"]["labels"]
port = ss["spec"]["template"]["spec"]["containers"][0]["ports"][0]["containerPort"]
claim = ss["spec"]["volumeClaimTemplates"][0]["metadata"]["name"]
print("\nStatefulSet", ss["metadata"]["name"], "against the headless Service", svc["metadata"]["name"])
print("  serviceName equals the Service name :", ss["spec"]["serviceName"] == svc["metadata"]["name"])
print("  Service is headless (clusterIP None):", svc["spec"]["clusterIP"] == "None")
print("  Service selector matches Pod labels :", all(tl.get(k) == v for k, v in svc["spec"]["selector"].items()))
print("  Service targetPort = container port :", svc["spec"]["ports"][0]["targetPort"] == port, f"({port})")
print("  claim name of Pod 0                 :", f"{claim}-{ss['metadata']['name']}-0")
url = sec["stringData"]["DATABASE_URL"]
print("  host in DATABASE_URL is the Service :", f"@{svc['metadata']['name']}:{port}/" in url)
cmdb = load(f"{cfg}/accounts-db-configmap.yaml")[0]["data"]
print("  DATABASE_URL user/db = ConfigMap    :", f"//{cmdb['POSTGRES_USER']}:" in url and url.endswith("/" + cmdb["POSTGRES_DB"]))
