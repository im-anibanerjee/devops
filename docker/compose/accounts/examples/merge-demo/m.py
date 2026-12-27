import sys, json
d = json.load(sys.stdin)["services"]["web"]
print("command    :", d["command"])
print("environment:", d["environment"])
print("ports      :", [f"{p['published']}->{p['target']}" for p in d["ports"]])
print("volumes    :", [v["target"] for v in d.get("volumes", [])])
