# doc 06 section gateway: one front door in front of two services
import httpx

from procs import start, stop

USERS, ORDERS, GW = 20621, 20622, 20620
users = start("mini_service.py", USERS, {"NAME": "users"})
orders = start("mini_service.py", ORDERS, {"NAME": "orders"})
gw = start("mini_gateway.py", GW, {"USERS_URL": f"http://127.0.0.1:{USERS}", "ORDERS_URL": f"http://127.0.0.1:{ORDERS}"})
try:
    def ask(label, path, headers=None):
        r = httpx.get(f"http://127.0.0.1:{GW}{path}", headers=headers or {})
        print(f"{label:46s} -> {r.status_code} {r.text.strip()[:70]}")

    key = {"x-api-key": "key-made-up-test-value"}
    ask("GET /users/work  without a key", "/users/work")
    ask("GET /users/work  with the key", "/users/work", key)
    ask("GET /orders/work with the key", "/orders/work", key)
    ask("GET /billing/work with the key (no such service)", "/billing/work", key)
    stop(orders)
    ask("GET /orders/work, orders service stopped", "/orders/work", key)
    ask("GET /users/work, users service still fine", "/users/work", key)
    print("callers only know port", GW, "- the two services could move, grow or be replaced behind it")
finally:
    stop(users, gw)
