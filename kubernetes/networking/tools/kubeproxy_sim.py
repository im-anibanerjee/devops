# TEACHING SIMULATION, not a cluster, not Kubernetes output.
# it imitates how kube-proxy in iptables mode spreads NEW connections over endpoints:
# one rule per endpoint, tried in order, rule i fires with probability 1/(n-i); the last one always fires
import random
random.seed(7)
endpoints = ["10.244.1.11", "10.244.2.7", "10.244.1.12"]
n = len(endpoints)
print("probabilities written into the chain (as iptables --probability values):")
for i, ep in enumerate(endpoints):
    p = 1 / (n - i)
    print(f"  rule {i + 1}: jump to {ep:12} with probability {p:.5f}" + ("   (no probability: last rule always matches)" if i == n - 1 else ""))

def pick():
    for i, ep in enumerate(endpoints):
        if random.random() < 1 / (n - i):
            return ep

count = {ep: 0 for ep in endpoints}
for _ in range(30000):
    count[pick()] += 1
print("\n30000 new connections:")
for ep, c in count.items():
    print(f"  {ep:12} {c:6}  {c / 300:5.1f} %")

# ipvs mode keeps a kernel table and by default hands out connections round robin
print("\nipvs-style round robin for 7 new connections:")
rr = [endpoints[i % n] for i in range(7)]
print(" ", rr)
print("\nan open connection keeps its endpoint (the kernel remembers it); only NEW connections are spread.")
