# doc 06 section bound: two services that share one database, and what one team's change does to the other
# then the same change when each service owns its data and the other one asks over http
import http.server
import json
import os
import sqlite3
import tempfile
import threading

import httpx

PORT = 20602
tmp = tempfile.mkdtemp(prefix="d06-bound-")

print("=== A. shared database: the billing service reads the accounts table directly ===")
shared = f"{tmp}/shared.db"
db = sqlite3.connect(shared)
db.execute("create table accounts (id integer primary key, holder text, balance real)")
db.execute("insert into accounts values (1, 'Asha', 100.0), (2, 'Ben', 50.0)")
db.commit()


def billing_report():
    # this is the billing team's code: it knows the table and the column names of the accounts team
    return sqlite3.connect(shared).execute("select holder, balance from accounts order by id").fetchall()


print("billing report before the change:", billing_report())
print("the accounts team renames balance to balance_cents (a good change for them: money should not be a float)")
db.execute("alter table accounts rename column balance to balance_cents")
db.execute("update accounts set balance_cents = cast(balance_cents * 100 as integer)")
db.commit()
try:
    print(billing_report())
except sqlite3.OperationalError as exc:
    print("billing report after the change: FAILED with", type(exc).__name__, "-", exc)

print()
print("=== B. database per service: billing asks the accounts service over http ===")
own = f"{tmp}/accounts_own.db"
db = sqlite3.connect(own, check_same_thread=False)
db.execute("create table accounts (id integer primary key, holder text, balance real)")
db.execute("insert into accounts values (1, 'Asha', 100.0), (2, 'Ben', 50.0)")
db.commit()
COLUMN = {"name": "balance"}


class AccountsApi(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        # the public contract is: a list of {holder, balance}. how it is stored is the accounts team's business
        rows = db.execute(f"select holder, {COLUMN['name']} from accounts order by id").fetchall()
        scale = 100 if COLUMN["name"] == "balance_cents" else 1
        body = json.dumps([{"holder": h, "balance": b / scale} for h, b in rows]).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), AccountsApi)
threading.Thread(target=server.serve_forever, daemon=True).start()


def billing_report_http():
    return [(a["holder"], a["balance"]) for a in httpx.get(f"http://127.0.0.1:{PORT}/").json()]


print("billing report before the change:", billing_report_http())
print("the accounts team makes the same rename inside its own database, and updates its own api code")
db.execute("alter table accounts rename column balance to balance_cents")
db.execute("update accounts set balance_cents = cast(balance_cents * 100 as integer)")
db.commit()
COLUMN["name"] = "balance_cents"
print("billing report after the change :", billing_report_http())
print("billing was not touched, not redeployed, and not even told")
server.shutdown()
