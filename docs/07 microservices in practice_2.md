# 07 — Microservices in practice, part 2 of 5: the services, file by file

[Part 1](07%20microservices%20in%20practice_1.md) decided the cut: a gateway and three services, each owning its data. This part reads the **code** of the three services, line by line, in the order a request meets them: the signing helper that notifications and transfers share, then **accounts**, **notifications** and **transfers**. The gateway and the shared plumbing for failures and ids have their own sections ([section 4](07%20microservices%20in%20practice_3.md#4-the-gateway-routing-authentication-at-the-edge-and-the-correlation-id), [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker), [section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line)), and the transfer saga is read in detail in [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one); this part shows the **whole** `transfers/main.py` file once and explains its structure, so the later sections can point at lines.

What ran for real: every status code and answer quoted below was produced by the real services started as processes (the run `services_checks.txt`), through the gateway on port 20700 and, for two checks, straight on a service port. Nothing here is a stand-in except SQLite taking the place of PostgreSQL ([section 2](07%20microservices%20in%20practice_1.md#2-deciding-the-split-accounts-transfers-and-notifications-behind-a-gateway)).

**Common questions about this part, and where each one is answered:**

- How does a service keep its own database, and what do the `db()` and `init()` functions do? → [section 3](#3-the-three-services-file-by-file)
- How does the accounts service make a repeated debit harmless? → [section 3](#3-the-three-services-file-by-file)
- Why does a frozen account refuse money but accept a refund? → [section 3](#3-the-three-services-file-by-file)
- How does the notifications service check that an event is genuine and new? → [section 3](#3-the-three-services-file-by-file)
- What are the states and the endpoints of the transfers service? → [section 3](#3-the-three-services-file-by-file)
- What does each request return when the input is wrong or the money is missing? → [section 3](#3-the-three-services-file-by-file)

---

## 3. The three services, file by file

### Simple version

Each service is **one small file** of Python with the same four parts: it **opens its own database**, **creates its table** if the table is missing, **declares what a request must look like**, and **answers requests** with a few small functions. What makes them services and not just modules is what they do **not** do: the accounts service never asks anybody for anything, the notifications service only receives, and the transfers service never opens another service's database; it only **asks over the network**. Two rules are in the accounts and notifications code on purpose: **doing the same thing twice changes nothing** (a repeated debit, a repeated event), because on a network a message can arrive twice.

### Real-life example

Three clerks, each with their own ledger book kept in their own drawer. The vault clerk writes "paid 25 to Ben, slip 845" and, if someone brings slip 845 again, says "already done, here is the same receipt" instead of paying twice. The mail room clerk stamps each letter with a slip number and refuses a letter with a forged signature or a slip number already used. The transfer clerk never opens the vault clerk's drawer: they ask at the window and write down only what they were told.

### Real-world use case

"Make the repeat harmless" is the design rule behind every payment API (Stripe's idempotency keys, bank transfer references): clients retry on timeouts, and the server must not charge twice. The same rule protects webhook receivers, which providers call again when they get no answer. The code below is a small, complete version of both, and the runs prove it.

### Technical deep dive

**1. The signing helper, `common/signing.py`.** Notifications checks it, transfers uses it. It is the same pair of functions as `webhook_signing.py` of the FastAPI series.

```
 1  # the same two functions as webhook_signing.py of the fastapi series
 2  # a service signs what it sends, the receiver checks it with the secret both share
 3  import hashlib
 4  import hmac
 5  import time
 6
 7
 8  class InvalidSignature(Exception):
 9      pass
10
11
12  def sign(secret: str, timestamp: str, body: bytes) -> str:
13      message = timestamp.encode() + b"." + body
14      return "sha256=" + hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()
15
16
17  def verify(secret: str, timestamp, body: bytes, signature, tolerance_seconds: int = 300) -> None:
18      if not timestamp or not signature:
19          raise InvalidSignature("missing signature headers")
20      try:
21          sent_at = int(timestamp)
22      except ValueError:
23          raise InvalidSignature("timestamp is not a number")
24      if abs(time.time() - sent_at) > tolerance_seconds:
25          raise InvalidSignature("timestamp is outside the allowed window")
26      if not hmac.compare_digest(sign(secret, timestamp, body), signature):
27          raise InvalidSignature("signature does not match")
```

**What each part does:**

- Lines 3 to 5 import three standard-library modules: `hashlib` (SHA-256), `hmac` (a keyed hash) and `time`.
- Lines 8 and 9: `InvalidSignature`, an exception with no body; raising it means "refuse this message".
- Lines 12 to 14, `sign`: the **message** is the timestamp, a dot and the exact bytes of the body (line 13). The **signature** is `sha256=` plus the HMAC of that message with a secret that only the sender and the receiver know (line 14). HMAC is a hash that cannot be recomputed without the secret, so a matching signature proves the sender knew the secret and the body was not changed on the way.
- Lines 17 to 27, `verify`: refuse if either header is missing (lines 18 and 19); refuse if the timestamp is not a number (lines 20 to 23); refuse if the timestamp is more than `tolerance_seconds` (300 by default) away from now (lines 24 and 25), which stops an attacker replaying an old, valid message later; and refuse if the recomputed signature does not match (lines 26 and 27). `hmac.compare_digest` compares in constant time, so the time taken does not leak how many characters matched.

The secret is `WEBHOOK_SECRET` from the environment, a **made-up** value (`whsec-made-up-test-value`) in this doc. Doc 05 ([secrets in containers](05%20docker%20security%20and%20production_2.md#5-secrets-what-not-to-do-and-what-to-do)) and doc 11 ([Kubernetes Secrets](11%20config%20secrets%20and%20storage_1.md#3-secrets-encoded-is-not-encrypted)) are about keeping a real one out of images.

**2. The accounts service, `accounts/main.py`.** It owns balances and nothing else.

```
  1  # accounts service: owns balances, and nothing else
  2  # its database is its own sqlite file, no other service opens it
  3  import os
  4  import sqlite3
  5  from contextlib import contextmanager
  6
  7  from fastapi import FastAPI, HTTPException
  8  from fastapi.responses import JSONResponse
  9  from pydantic import BaseModel, Field
 10
 11  from common.logs import log
 12  from common.middleware import CorrelationMiddleware
 13
 14  DB_PATH = os.environ.get("DB_PATH", "accounts.db")
 15  app = FastAPI(title="accounts")
 16  app.add_middleware(CorrelationMiddleware)
 17
 18
 19  @contextmanager
 20  def db():
 21      # one connection per use: commit when the block ends well, roll back when it raises, always close
 22      conn = sqlite3.connect(DB_PATH, timeout=10)
 23      conn.row_factory = sqlite3.Row
 24      try:
 25          with conn:
 26              yield conn
 27      finally:
 28          conn.close()
 29
 30
 31  def init() -> None:
 32      with db() as c:
 33          c.executescript(
 34              """
 35              create table if not exists accounts (
 36                  id integer primary key autoincrement,
 37                  holder text not null,
 38                  balance_cents integer not null check (balance_cents >= 0),
 39                  frozen integer not null default 0
 40              );
 41              -- one row per money movement, unique per transfer and kind: this is the idempotency record
 42              create table if not exists movements (
 43                  id integer primary key autoincrement,
 44                  transfer_id text not null,
 45                  kind text not null,
 46                  account_id integer not null,
 47                  amount_cents integer not null,
 48                  unique (transfer_id, kind)
 49              );
 50              """
 51          )
 52
 53
 54  init()
 55
 56
 57  class NewAccount(BaseModel):
 58      holder: str = Field(min_length=2, max_length=50)
 59      balance_cents: int = Field(ge=0)
 60
 61
 62  class Movement(BaseModel):
 63      amount_cents: int = Field(gt=0)
 64      transfer_id: str
 65
 66
 67  def row(r) -> dict:
 68      return {"id": r["id"], "holder": r["holder"], "balance_cents": r["balance_cents"], "frozen": bool(r["frozen"])}
 69
 70
 71  @app.get("/healthz")
 72  def healthz():
 73      return {"status": "ok", "service": "accounts"}
 74
 75
 76  @app.post("/accounts", status_code=201)
 77  def create_account(body: NewAccount):
 78      with db() as c:
 79          cur = c.execute("insert into accounts (holder, balance_cents) values (?, ?)", (body.holder, body.balance_cents))
 80          return row(c.execute("select * from accounts where id = ?", (cur.lastrowid,)).fetchone())
 81
 82
 83  @app.get("/accounts")
 84  def list_accounts():
 85      with db() as c:
 86          return [row(r) for r in c.execute("select * from accounts order by id")]
 87
 88
 89  @app.get("/accounts/{account_id}")
 90  def get_account(account_id: int):
 91      with db() as c:
 92          r = c.execute("select * from accounts where id = ?", (account_id,)).fetchone()
 93      if r is None:
 94          raise HTTPException(404, f"account {account_id} not found")
 95      return row(r)
 96
 97
 98  @app.post("/accounts/{account_id}/freeze")
 99  def freeze(account_id: int):
100      with db() as c:
101          c.execute("update accounts set frozen = 1 where id = ?", (account_id,))
102          r = c.execute("select * from accounts where id = ?", (account_id,)).fetchone()
103      if r is None:
104          raise HTTPException(404, f"account {account_id} not found")
105      return row(r)
106
107
108  def move(account_id: int, body: Movement, kind: str, sign: int):
109      '''
110      kind is debit, credit or refund
111      the same (transfer_id, kind) twice changes nothing and answers the same: a retry is safe
112      '''
113      with db() as c:
114          c.execute("begin immediate")
115          r = c.execute("select * from accounts where id = ?", (account_id,)).fetchone()
116          if r is None:
117              raise HTTPException(404, f"account {account_id} not found")
118          seen = c.execute("select 1 from movements where transfer_id = ? and kind = ?", (body.transfer_id, kind)).fetchone()
119          if seen:
120              log("replayed", kind=kind, transfer_id=body.transfer_id)
121              return {**row(r), "replayed": True}
122          if kind == "credit" and r["frozen"]:
123              return JSONResponse(status_code=409, content={"error": "account_frozen", "account_id": account_id})
124          new_balance = r["balance_cents"] + sign * body.amount_cents
125          if new_balance < 0:
126              return JSONResponse(status_code=422, content={
127                  "error": "insufficient_funds", "account_id": account_id,
128                  "requested": body.amount_cents, "available": r["balance_cents"]})
129          c.execute("update accounts set balance_cents = ? where id = ?", (new_balance, account_id))
130          c.execute("insert into movements (transfer_id, kind, account_id, amount_cents) values (?, ?, ?, ?)",
131                    (body.transfer_id, kind, account_id, body.amount_cents))
132          log("moved", kind=kind, account=account_id, amount_cents=body.amount_cents, transfer_id=body.transfer_id)
133          return {**row(c.execute("select * from accounts where id = ?", (account_id,)).fetchone()), "replayed": False}
134
135
136  @app.post("/accounts/{account_id}/debit")
137  def debit(account_id: int, body: Movement):
138      return move(account_id, body, "debit", -1)
139
140
141  @app.post("/accounts/{account_id}/credit")
142  def credit(account_id: int, body: Movement):
143      return move(account_id, body, "credit", +1)
144
145
146  @app.post("/accounts/{account_id}/refund")
147  def refund(account_id: int, body: Movement):
148      # the compensation of a debit: money goes back, even to a frozen account
149      return move(account_id, body, "refund", +1)
```

**What each part does:**

- Lines 3 to 12: imports. `sqlite3` is in the standard library: the service has no database driver to install. `Field` gives limits to the request models. Line 12 brings the correlation middleware of [section 6](07%20microservices%20in%20practice_4.md#6-one-correlation-id-through-every-call-and-every-log-line).
- Line 14: `DB_PATH` comes from the environment, with a default file name, so the same code runs anywhere (factor III of [doc 06](06%20microservices%20fundamentals_4.md#10-the-twelve-factor-app-and-the-honest-list-of-what-gets-harder)). Lines 15 and 16: the FastAPI app, and the middleware that runs around every request.
- Lines 19 to 28, `db()`: a **context manager**, a function whose `yield` splits it into "before the block" and "after the block". It opens one connection per use (line 22, waiting up to 10 seconds if another writer holds the file), asks for rows that can be read by column name (line 23), and wraps the block in `with conn:` (line 25), which **commits** if the block ends normally and **rolls back** if it raises. `finally` always closes the connection (lines 27 and 28).
- Lines 31 to 51, `init()`: `create table if not exists`, so it is safe to run on every start. **Line 38 is a rule inside the database**: `check (balance_cents >= 0)`, so even a bug in the Python cannot store a negative balance. Line 39: `frozen` is 0 or 1. Lines 42 to 49: the `movements` table, one row per money movement, and **line 48, `unique (transfer_id, kind)`**: the database itself refuses a second debit for the same transfer. This table is the **idempotency record**. Line 54 runs `init()` when the file is first loaded.
- Lines 57 to 64: the two request models. A new account needs a holder of 2 to 50 characters and `balance_cents >= 0` (lines 58 and 59); a movement needs `amount_cents > 0` and a `transfer_id` (lines 63 and 64). FastAPI answers `422` before any of the function bodies run if the input does not fit.
- Lines 67 and 68, `row`: turns a database row into the JSON shape, with `frozen` as true or false.
- Lines 71 to 73: `/healthz`, a cheap "I am alive" answer that Docker and Compose use ([section 8](07%20microservices%20in%20practice_5.md#8-packaging-the-services-as-containers-and-running-them-with-compose)); the middleware does not log it (line 26 of `common/middleware.py`).
- Lines 76 to 95: create, list and read accounts. Line 94 turns a missing row into a `404`.
- Lines 98 to 105: `freeze` sets `frozen = 1`. It stands for "a compliance check blocked this account".
- Lines 108 to 133, `move`, the heart of the file. Line 114: **`begin immediate`** takes the write lock **before** reading, so two requests for the same transfer are handled one after the other, not at the same time. Lines 115 to 117: find the account or `404`. Lines 118 to 121: **look up `(transfer_id, kind)`; if it exists, change nothing and answer `replayed: true`**. Lines 122 and 123: a **credit** to a frozen account is refused with `409 account_frozen`. Lines 124 to 128: if the new balance would be below zero, `422 insufficient_funds` with the requested and available amounts. Lines 129 to 131: update the balance **and** insert the movement row, in the same transaction. Line 132: one log line. Line 133: answer with the account and `replayed: false`.
- Lines 136 to 149: three one-line routes, `debit` (sign -1), `credit` (+1) and `refund` (+1). **The refund is a credit that ignores the frozen flag** (line 148's comment): the compensation of a debit must be able to put the money back even into an account that was frozen in the meantime.

Now the same service under test, through the gateway: wrong input, a missing account, too little money, and the same movement sent twice straight to the accounts service (possible in process mode only; in Compose the service has no published port).

```
$ curl -s -w " (status ...)" -X POST .../accounts -d {"holder":"A","balance_cents":5}      (holder too short)
{"detail":[{"type":"string_too_short","loc":["body","holder"],"msg":"String should have at least 2 characters","input":"A","ctx":{"min_length":2}}]} (status 422)
$ curl -s -w ... -X POST .../accounts -d {"holder":"Asha","balance_cents":-5}      (negative balance)
{"detail":[{"type":"greater_than_equal","loc":["body","balance_cents"],"msg":"Input should be greater than or equal to 0","input":-5,"ctx":{"ge":0}}]} (status 422)
$ curl -s -w ... .../accounts/99      (two accounts exist now: 1 and 2)
{"detail":"account 99 not found"} (status 404)
$ curl -s -w ... -X POST .../transfers -d {from 1, to 2, 999999 cents}      (more than Asha has)
{"id":"f59f5942b0","from_id":1,"to_id":2,"amount_cents":999999,"state":"FAILED","reason":"debit refused: insufficient_funds","correlation_id":"a34f2d3a5556"} (status 201)
$ curl -s -w ... -X POST .../transfers -d {from 1, to 1, 100 cents}      (same account)
{"detail":[{"type":"value_error","loc":["body"],"msg":"Value error, from_account_id and to_account_id must be different","input":{"from_account_id":1,"to_account_id":1,"amount_cents":100},"ctx":{"error":{}}}]} (status 422)
$ curl -s -w ... .../accounts      (nothing moved)
[{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false},{"id":2,"holder":"Ben","balance_cents":500,"frozen":false}] (status 200)
--- the accounts service called directly on its own port (process mode only, in compose it has no published port) ---
$ curl -s -X POST http://127.0.0.1:20701/accounts/1/debit -d {"amount_cents":300,"transfer_id":"t-demo"}   (twice)
{"id":1,"holder":"Asha","balance_cents":9700,"frozen":false,"replayed":false}
{"id":1,"holder":"Asha","balance_cents":9700,"frozen":false,"replayed":true}
--- the notifications service with a wrong signature ---
$ curl -s -w ... -X POST http://127.0.0.1:20703/events -H "X-Webhook-Timestamp: 1" -H "X-Webhook-Signature: sha256=00" -d {...}
{"detail":"timestamp is outside the allowed window"} (status 401)
```

**How to read this output:**

- First two commands: a holder of one character and a balance of -5 are refused with `422`, and the answer names the field (`["body","holder"]`, `["body","balance_cents"]`) and the rule (`at least 2 characters`, `greater than or equal to 0`). That is FastAPI and pydantic, the same behaviour as in the FastAPI series, working unchanged **behind** a gateway: the gateway forwards the status and the body untouched.
- `/accounts/99` answers `404` with `account 99 not found` (line 94).
- The transfer of 999999 cents answers **`201` with `state: FAILED` and `reason: debit refused: insufficient_funds`**. A surprise worth keeping: the HTTP status is `201 Created` because a transfer **record** was created; the business result is in the `state` field. A client must read the state, not only the status code. (A stricter design would answer `422` here; this one keeps the record of the refused attempt, which is useful for support.)
- The transfer from account 1 to account 1 answers `422` with `from_account_id and to_account_id must be different`: the same validator as the monolith's `TransferRequest`, now in the transfers service. The list afterwards shows both balances unchanged, 10000 and 500.
- The two `curl` calls straight to port 20701: the first answers `balance_cents: 9700, replayed: false`, the **second** answers the same `9700` with **`replayed: true`**: 300 cents were taken once, not twice. The accounts service did exactly what lines 118 to 121 say.
- The last command, a hand-made event with a wrong signature header sent to the notifications service, answers `401 timestamp is outside the allowed window`: the check of the timestamp (line 24 of `signing.py`) comes before the check of the signature. The next file shows where.

**3. The notifications service, `notifications/main.py`.** It receives events and keeps messages. It is the smallest service and shows the receiver side of a webhook.

```
 1  # notifications service: keeps a list of messages for people, receives signed events from other services
 2  import json
 3  import os
 4  import sqlite3
 5  from contextlib import contextmanager
 6
 7  from fastapi import FastAPI, HTTPException, Request
 8
 9  from common.logs import log
10  from common.middleware import CorrelationMiddleware
11  from common.signing import InvalidSignature, verify
12
13  DB_PATH = os.environ.get("DB_PATH", "notifications.db")
14  WEBHOOK_SECRET = os.environ.get("WEBHOOK_SECRET", "whsec-made-up-test-value")
15  app = FastAPI(title="notifications")
16  app.add_middleware(CorrelationMiddleware)
17
18
19  @contextmanager
20  def db():
21      # one connection per use: commit when the block ends well, roll back when it raises, always close
22      conn = sqlite3.connect(DB_PATH, timeout=10)
23      conn.row_factory = sqlite3.Row
24      try:
25          with conn:
26              yield conn
27      finally:
28          conn.close()
29
30
31  with db() as _c:
32      _c.execute(
33          """create table if not exists notifications (
34          id integer primary key autoincrement,
35          event_id text not null unique,
36          transfer_id text,
37          message text not null)"""
38      )
39
40
41  @app.get("/healthz")
42  def healthz():
43      return {"status": "ok", "service": "notifications"}
44
45
46  @app.post("/events")
47  async def receive_event(request: Request):
48      '''
49      the same checks as the webhook receiver of the fastapi series: signature first, then the event id for idempotency
50      '''
51      body = await request.body()
52      try:
53          verify(WEBHOOK_SECRET, request.headers.get("x-webhook-timestamp"), body, request.headers.get("x-webhook-signature"))
54      except InvalidSignature as exc:
55          log("rejected", reason=exc)
56          raise HTTPException(401, str(exc))
57      event = json.loads(body)
58      with db() as c:
59          try:
60              c.execute("insert into notifications (event_id, transfer_id, message) values (?, ?, ?)",
61                        (event["id"], event.get("transfer_id"), event["message"]))
62          except sqlite3.IntegrityError:
63              log("duplicate_event", event_id=event["id"])
64              return {"status": "duplicate_ignored"}
65      log("stored", event_id=event["id"], transfer_id=event.get("transfer_id"))
66      return {"status": "stored"}
67
68
69  @app.get("/notifications")
70  def list_notifications():
71      with db() as c:
72          return [dict(r) for r in c.execute("select * from notifications order by id")]
```

**What each part does:**

- Lines 2 to 11: imports; `verify` and `InvalidSignature` come from the signing helper above. Lines 13 to 16: settings from the environment, the app and the middleware, as in accounts. Lines 19 to 28: the same `db()` as in accounts. A copy, not a shared module, **on purpose**: the services share the plumbing in `common/` but not each other's code, so each can be changed and deployed alone (the cost is the repeated ten lines; [doc 06](06%20microservices%20fundamentals_1.md#3-drawing-boundaries-one-service-one-job-one-database) discusses this trade).
- Lines 31 to 38: the table. **Line 35: `event_id text not null unique`**: the database refuses the same event twice.
- Lines 41 to 43: `/healthz`.
- Lines 46 to 66, `receive_event`: `async def` because it reads the raw body (line 51), which has to be the **exact bytes** that were signed. Lines 52 to 56: verify the signature, timestamp and body; on failure log `rejected` and answer `401`. Line 57: only now parse the JSON. Lines 58 to 64: insert the message; if the database says the event id exists already (`IntegrityError`, line 62), log `duplicate_event` and answer `duplicate_ignored`, a **success**, because for the sender "already stored" is the result it wanted. Lines 65 and 66: log `stored`, answer `stored`.
- Lines 69 to 71: list the messages.

This is the **idempotent receiver** pattern of [doc 06](06%20microservices%20fundamentals_3.md#7-resilience-timeouts-retries-circuit-breaker-idempotency-and-bulkheads): signature first (is it genuine and fresh?), then the event id (is it new?). The id is made by the sender as `<transfer id>:<state>`, so one transfer can produce one `COMPLETED` message and never two.

**4. The transfers service, `transfers/main.py`.** The longest file: it owns the transfer records and runs the saga. It is shown whole here; [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) reads lines 97 to 141 and 181 to 207 slowly and runs them.

```
  1  # transfers service: owns the transfer records and runs the saga that moves money between two accounts
  2  # it never opens the accounts database: it can only ask the accounts service over http
  3  import json
  4  import os
  5  import sqlite3
  6  import time
  7  import uuid
  8  from contextlib import contextmanager
  9
 10  from fastapi import FastAPI, Header, HTTPException
 11  from pydantic import BaseModel, Field, model_validator
 12
 13  from common.logs import correlation_id, log
 14  from common.middleware import CorrelationMiddleware
 15  from common.resilient import ResilientClient, UpstreamError
 16  from common.signing import sign
 17
 18  DB_PATH = os.environ.get("DB_PATH", "transfers.db")
 19  WEBHOOK_SECRET = os.environ.get("WEBHOOK_SECRET", "whsec-made-up-test-value")
 20  CRASH_AFTER_DEBIT = os.environ.get("CRASH_AFTER_DEBIT", "") == "1"
 21  app = FastAPI(title="transfers")
 22  app.add_middleware(CorrelationMiddleware)
 23  accounts = ResilientClient("accounts", os.environ.get("ACCOUNTS_URL", "http://127.0.0.1:20701"))
 24  notifications = ResilientClient("notifications", os.environ.get("NOTIFICATIONS_URL", "http://127.0.0.1:20703"))
 25
 26
 27  @contextmanager
 28  def db():
 29      conn = sqlite3.connect(DB_PATH, timeout=10)
 30      conn.row_factory = sqlite3.Row
 31      try:
 32          with conn:
 33              yield conn
 34      finally:
 35          conn.close()
 36
 37
 38  with db() as _c:
 39      _c.execute(
 40          """create table if not exists transfers (
 41          id text primary key,
 42          idem_key text unique,
 43          from_id integer not null,
 44          to_id integer not null,
 45          amount_cents integer not null,
 46          state text not null,
 47          reason text,
 48          correlation_id text,
 49          updated_at real not null)"""
 50      )
 51
 52
 53  class TransferIn(BaseModel):
 54      from_account_id: int
 55      to_account_id: int
 56      amount_cents: int = Field(gt=0)
 57
 58      @model_validator(mode="after")
 59      def different(self):
 60          if self.from_account_id == self.to_account_id:
 61              raise ValueError("from_account_id and to_account_id must be different")
 62          return self
 63
 64
 65  def set_state(transfer_id: str, state: str, reason: str | None = None) -> None:
 66      # every step is written down before the next one starts, so a restart can see where it stopped
 67      with db() as c:
 68          c.execute("update transfers set state = ?, reason = ?, updated_at = ? where id = ?", (state, reason, time.time(), transfer_id))
 69      log("transfer_state", transfer_id=transfer_id, state=state, reason=reason or "-")
 70
 71
 72  def notify(transfer_id: str, state: str, text: str) -> None:
 73      '''
 74      best effort: if notifications is down the transfer is still finished
 75      the event id is fixed per transfer and state, so a repeat is ignored by the receiver
 76      '''
 77      event = {"id": f"{transfer_id}:{state}", "transfer_id": transfer_id, "message": text}
 78      body = json.dumps(event, separators=(",", ":")).encode()
 79      ts = str(int(time.time()))
 80      headers = {"Content-Type": "application/json", "X-Webhook-Timestamp": ts,
 81                 "X-Webhook-Signature": sign(WEBHOOK_SECRET, ts, body)}
 82      try:
 83          notifications.request("POST", "/events", content=body, headers=headers, safe_to_retry=True)
 84      except UpstreamError as exc:
 85          log("notify_failed", transfer_id=transfer_id, error=exc)
 86
 87
 88  def get_row(transfer_id: str):
 89      with db() as c:
 90          return c.execute("select * from transfers where id = ?", (transfer_id,)).fetchone()
 91
 92
 93  def out(r) -> dict:
 94      return {k: r[k] for k in ("id", "from_id", "to_id", "amount_cents", "state", "reason", "correlation_id")}
 95
 96
 97  def call(account_id: int, transfer_id: str, amount: int, step: str):
 98      '''
 99      one saga step: an idempotent call to accounts, safe to repeat
100      '''
101      return accounts.request("POST", f"/accounts/{account_id}/{step}",
102                              json={"amount_cents": amount, "transfer_id": transfer_id}, safe_to_retry=True)
103
104
105  def run_saga(r) -> None:
106      '''
107      step 1 debit the source, step 2 credit the target
108      if step 2 fails, compensate: give the debit back with a refund
109      '''
110      tid, src, dst, amount = r["id"], r["from_id"], r["to_id"], r["amount_cents"]
111      try:
112          resp = call(src, tid, amount, "debit")
113      except UpstreamError as exc:
114          # nothing was changed that we know of: the saga fails here
115          set_state(tid, "FAILED", f"debit not done: {exc.kind}")
116          return
117      if resp.status_code != 200:
118          set_state(tid, "FAILED", f"debit refused: {resp.json().get('error', resp.status_code)}")
119          return
120      set_state(tid, "DEBITED")
121      if CRASH_AFTER_DEBIT:
122          log("crash", where="after debit, before credit")
123          os._exit(1)
124      try:
125          resp = call(dst, tid, amount, "credit")
126          failed = None if resp.status_code == 200 else str(resp.json().get("error", resp.status_code))
127      except UpstreamError as exc:
128          failed = exc.kind
129      if failed is None:
130          set_state(tid, "COMPLETED")
131          notify(tid, "COMPLETED", f"transfer {tid} of {amount} cents completed")
132          return
133      # compensation
134      set_state(tid, "COMPENSATING", f"credit failed: {failed}")
135      try:
136          call(src, tid, amount, "refund")
137          set_state(tid, "COMPENSATED", f"credit failed: {failed}")
138          notify(tid, "COMPENSATED", f"transfer {tid} failed and the money was returned")
139      except UpstreamError as exc:
140          # the compensation itself failed: leave it COMPENSATING for the recovery job, never hide it
141          log("compensation_failed", transfer_id=tid, error=exc)
142
143
144  @app.get("/healthz")
145  def healthz():
146      return {"status": "ok", "service": "transfers"}
147
148
149  @app.post("/transfers", status_code=201)
150  def create_transfer(body: TransferIn, idempotency_key: str | None = Header(default=None)):
151      if idempotency_key:
152          with db() as c:
153              seen = c.execute("select * from transfers where idem_key = ?", (idempotency_key,)).fetchone()
154          if seen:
155              log("idempotent_replay", idem_key=idempotency_key, transfer_id=seen["id"])
156              return out(seen)
157      tid = uuid.uuid4().hex[:10]
158      with db() as c:
159          c.execute("insert into transfers values (?, ?, ?, ?, ?, 'PENDING', null, ?, ?)",
160                    (tid, idempotency_key, body.from_account_id, body.to_account_id, body.amount_cents,
161                     correlation_id.get(), time.time()))
162      log("transfer_state", transfer_id=tid, state="PENDING", reason="-")
163      run_saga(get_row(tid))
164      return out(get_row(tid))
165
166
167  @app.get("/transfers/{transfer_id}")
168  def read_transfer(transfer_id: str):
169      r = get_row(transfer_id)
170      if r is None:
171          raise HTTPException(404, f"transfer {transfer_id} not found")
172      return out(r)
173
174
175  @app.get("/transfers")
176  def list_transfers():
177      with db() as c:
178          return [out(r) for r in c.execute("select * from transfers order by updated_at")]
179
180
181  @app.post("/transfers/recover")
182  def recover():
183      '''
184      finds transfers stuck half way (DEBITED or COMPENSATING) and finishes them
185      safe to run any number of times, because every step it repeats is idempotent
186      '''
187      done = []
188      with db() as c:
189          stuck = c.execute("select * from transfers where state in ('DEBITED', 'COMPENSATING')").fetchall()
190      for r in stuck:
191          tid = r["id"]
192          if r["state"] == "DEBITED":
193              try:
194                  resp = call(r["to_id"], tid, r["amount_cents"], "credit")
195              except UpstreamError:
196                  continue
197              if resp.status_code == 200:
198                  set_state(tid, "COMPLETED", "recovered")
199                  done.append({"id": tid, "now": "COMPLETED"})
200                  continue
201          try:
202              call(r["from_id"], tid, r["amount_cents"], "refund")
203              set_state(tid, "COMPENSATED", "recovered")
204              done.append({"id": tid, "now": "COMPENSATED"})
205          except UpstreamError:
206              continue
207      return {"recovered": done}
```

**What each part does:**

- Lines 3 to 16: imports. Line 15 brings in the **resilient client** of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker) (`ResilientClient`, `UpstreamError`) and line 16 the signing helper. `uuid` makes transfer ids.
- Lines 18 to 20: settings. `CRASH_AFTER_DEBIT` (line 20) is a **test switch**: when it is `1` the service kills itself between the two steps of a transfer, so [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one) can show a real crash. It is off unless the environment turns it on.
- Lines 23 and 24: two clients, **one per neighbour**, each with its own timeout and its own circuit breaker (they are separate objects), configured by `ACCOUNTS_URL` and `NOTIFICATIONS_URL`. This is the only way the transfers service touches the other two services.
- Lines 27 to 35: `db()`, again. Lines 38 to 50: the table `transfers`: `id` (line 41), **`idem_key text unique`** (line 42: the caller's idempotency key, unique), the two account ids and the amount, **`state`** (line 46) and `reason`, the correlation id of the request that made it (line 48) and the time of the last change.
- Lines 53 to 62: the request model, with the same validator as the monolith: the two accounts must differ.
- Lines 65 to 69, `set_state`: **every state change is written to the database, then logged** (line 66 comment). The saga depends on this: after a crash the record says where the transfer stopped.
- Lines 72 to 85, `notify`: builds the event with a **fixed id** `<transfer id>:<state>` (line 77), serialises it with no spaces (line 78) so that the bytes are the same everywhere, signs those exact bytes with a timestamp (lines 79 to 81), and sends it with `safe_to_retry=True` (line 83: a repeat is harmless because the receiver ignores a known id). If notifications is down, the failure is **logged and swallowed** (lines 84 and 85): a missing e-mail must not fail a transfer that has already moved money.
- Lines 88 to 94: `get_row` and `out` (which columns the API shows).
- Lines 97 to 102, `call`: one saga step, a `POST` to `/accounts/<id>/<step>` with the amount and the transfer id, marked safe to retry because the accounts service remembers `(transfer_id, kind)`.
- Lines 105 to 141, `run_saga`: **debit, then credit, then complete; if the credit fails, refund.** Read in [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one).
- Lines 149 to 164, `create_transfer`: lines 151 to 156 are the **idempotency check**: if the request has an `Idempotency-Key` header (FastAPI turns the argument `idempotency_key` into that header name) and a transfer with that key exists, answer **the stored transfer** and do nothing else. Lines 157 to 162: make an id, insert the row in state `PENDING`, log it. Lines 163 and 164: run the saga and return the final record. The function is a plain `def`, so FastAPI runs it in a **worker thread** and the blocking HTTP calls inside it do not freeze the server.
- Lines 167 to 178: read one transfer, list all.
- Lines 181 to 207, `recover`: finds transfers stuck in `DEBITED` or `COMPENSATING` and finishes them. Read in [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one).

One gap that was found by reading, **not run**: the check at lines 152 to 156 and the insert at lines 158 to 161 are two separate steps. If two requests with the **same new key** arrive at the same instant, both can pass the check; the `unique` on line 42 then makes the second insert fail, so **no second transfer is made** (the data stays correct) but the second caller gets an error instead of the first transfer. A production version would catch that error and return the stored row. The sequential repeat, which is what a retry after a timeout looks like, is proved in [section 7](07%20microservices%20in%20practice_4.md#7-a-transfer-across-two-services-and-the-saga-that-undoes-a-half-finished-one).

**5. A map of who may call whom.** Reading the three files gives these rules, all checked by the code and by the runs:

| caller | may call | with | never |
|---|---|---|---|
| gateway | accounts, transfers, notifications | the caller's request, plus the correlation id | opens any database |
| transfers | accounts (debit, credit, refund), notifications (events) | idempotent calls and signed events | opens `accounts.db` |
| accounts | nobody | | calls any other service |
| notifications | nobody | | calls any other service |

A service that calls nobody is the easiest kind to reason about and to run: it has no outgoing failure to handle. Only the gateway and transfers need the resilience tools of [section 5](07%20microservices%20in%20practice_3.md#5-a-real-failure-what-the-caller-sees-with-and-without-timeout-retry-and-circuit-breaker).

### Connecting back

The simple version said each service opens its own database, creates its table, declares what a request looks like and answers, and that the repeat must be harmless. The file explanations are that, line by line: `db()` and `init()` (own database and table), the pydantic models (what a request looks like), `move` and `receive_event` (the harmless repeat, by a unique key in the database itself). The three clerks of the example are the three files: the vault clerk's "already done, same receipt" is `replayed: true`, the mail room's refusal of a forged letter is the `401`, and the transfer clerk who never opens the drawer is `ResilientClient`, the only door from `transfers/main.py` to the other services.
