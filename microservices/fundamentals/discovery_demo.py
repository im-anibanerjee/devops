# doc 06 section discovery: a service registry, in memory, as an ILLUSTRATION of what Docker's DNS and Kubernetes do for you
# instances register themselves and send heartbeats, a caller asks the registry for the name, a silent instance is dropped
import itertools
import time


class Registry:
    def __init__(self, ttl):
        self.ttl, self.items = ttl, {}

    def register(self, name, address):
        self.items.setdefault(name, {})[address] = time.monotonic()

    heartbeat = register

    def lookup(self, name):
        now = time.monotonic()
        alive = [a for a, seen in self.items.get(name, {}).items() if now - seen <= self.ttl]
        return alive


reg = Registry(ttl=1.0)
for addr in ("10.0.0.11:8000", "10.0.0.12:8000", "10.0.0.13:8000"):
    reg.register("accounts", addr)
print("registered:", reg.lookup("accounts"))
rr = itertools.cycle(reg.lookup("accounts"))
print("six calls to the name 'accounts', round robin:", [next(rr) for _ in range(6)])
time.sleep(0.6)
reg.heartbeat("accounts", "10.0.0.11:8000")
reg.heartbeat("accounts", "10.0.0.12:8000")
time.sleep(0.6)
print("instance 3 stopped sending heartbeats 1.2 s ago, the lookup now gives:", reg.lookup("accounts"))
print("the caller never wrote an address: it asked for a name, and the answer follows the instances that are alive")
