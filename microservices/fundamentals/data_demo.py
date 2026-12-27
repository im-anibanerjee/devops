# doc 06 section data: three things about data that lives in different services
# 1 no join across services (the application joins), 2 eventual consistency, 3 an event that never arrives
import queue
import sqlite3
import tempfile
import threading
import time

import httpx

from procs import start, stop

tmp = tempfile.mkdtemp(prefix="d06-data-")
PORT = 20630

print("=== 1. there is no JOIN across two services, the calling code puts the pieces together ===")
orders = [(100 + i, (i % 10) + 1, 1000 * (i + 1)) for i in range(10)]
svc = start("directory_service.py", PORT)
try:
    base = f"http://127.0.0.1:{PORT}"
    with httpx.Client() as c:
        t = time.perf_counter()
        result = [(oid, c.get(f"{base}/customers/{cid}").json()["name"], amt) for oid, cid, amt in orders]
        one_by_one = time.perf_counter() - t
        n1 = c.get(f"{base}/stats").json()["count"]
        t = time.perf_counter()
        ids = ",".join(sorted({str(cid) for _, cid, _ in orders}, key=int))
        names = {x["id"]: x["name"] for x in c.get(f"{base}/customers", params={"ids": ids}).json()}
        result2 = [(oid, names[cid], amt) for oid, cid, amt in orders]
        batch = time.perf_counter() - t
        n2 = c.get(f"{base}/stats").json()["count"] - n1
    print("first 3 rows:", result[:3])
    print(f"one call per order  : {n1:2d} calls to the customer service, {one_by_one * 1000:6.1f} ms")
    print(f"one batch call      : {n2:2d} calls to the customer service, {batch * 1000:6.1f} ms, same rows: {result == result2}")
finally:
    stop(svc)

print()
print("=== 2. eventual consistency: the order is saved now, the report catches up a moment later ===")
orders_db = sqlite3.connect(f"{tmp}/orders.db", check_same_thread=False)
report_db = sqlite3.connect(f"{tmp}/report.db", check_same_thread=False)
orders_db.execute("create table orders (id integer primary key, amount integer)")
report_db.execute("create table totals (day text primary key, orders integer, cents integer)")
report_db.execute("insert into totals values ('today', 0, 0)")
events: queue.Queue = queue.Queue()   # in-process stand-in for a message broker
alive = threading.Event()
alive.set()


def reporter():
    while True:
        e = events.get()
        if e is None:
            return
        time.sleep(0.5)   # the report service is busy, or the broker is slow
        if not alive.is_set():
            continue      # a crashed reporter: the event is read and lost
        report_db.execute("update totals set orders = orders + 1, cents = cents + ? where day = 'today'", (e,))
        report_db.commit()


worker = threading.Thread(target=reporter)
worker.start()
t0 = time.perf_counter()


def show(label):
    n = orders_db.execute("select count(*) from orders").fetchone()[0]
    r = report_db.execute("select orders, cents from totals").fetchone()
    print(f"[{time.perf_counter() - t0:4.2f}s] {label:34s} orders service: {n} orders | report service: {r[0]} orders, {r[1]} cents")


orders_db.execute("insert into orders (amount) values (2500)")
orders_db.commit()
events.put(2500)
show("right after the order is saved")
time.sleep(0.8)
show("0.8 s later")

print()
print("=== 3. the same flow when the reporter crashes before it handles the event ===")
alive.clear()
orders_db.execute("insert into orders (amount) values (4000)")
orders_db.commit()
events.put(4000)
time.sleep(1.0)
show("1 s after the second order")
print("the two services now disagree for good: nothing will fix it unless something resends the event")
events.put(None)
worker.join()
