# accounts service: owns balances, and nothing else
# its database is its own sqlite file, no other service opens it
import os
import sqlite3
from contextlib import contextmanager

from fastapi import FastAPI, HTTPException
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from common.logs import log
from common.middleware import CorrelationMiddleware

DB_PATH = os.environ.get("DB_PATH", "accounts.db")
app = FastAPI(title="accounts")
app.add_middleware(CorrelationMiddleware)


@contextmanager
def db():
    # one connection per use: commit when the block ends well, roll back when it raises, always close
    conn = sqlite3.connect(DB_PATH, timeout=10)
    conn.row_factory = sqlite3.Row
    try:
        with conn:
            yield conn
    finally:
        conn.close()


def init() -> None:
    with db() as c:
        c.executescript(
            """
            create table if not exists accounts (
                id integer primary key autoincrement,
                holder text not null,
                balance_cents integer not null check (balance_cents >= 0),
                frozen integer not null default 0
            );
            -- one row per money movement, unique per transfer and kind: this is the idempotency record
            create table if not exists movements (
                id integer primary key autoincrement,
                transfer_id text not null,
                kind text not null,
                account_id integer not null,
                amount_cents integer not null,
                unique (transfer_id, kind)
            );
            """
        )


init()


class NewAccount(BaseModel):
    holder: str = Field(min_length=2, max_length=50)
    balance_cents: int = Field(ge=0)


class Movement(BaseModel):
    amount_cents: int = Field(gt=0)
    transfer_id: str


def row(r) -> dict:
    return {"id": r["id"], "holder": r["holder"], "balance_cents": r["balance_cents"], "frozen": bool(r["frozen"])}


@app.get("/healthz")
def healthz():
    return {"status": "ok", "service": "accounts"}


@app.post("/accounts", status_code=201)
def create_account(body: NewAccount):
    with db() as c:
        cur = c.execute("insert into accounts (holder, balance_cents) values (?, ?)", (body.holder, body.balance_cents))
        return row(c.execute("select * from accounts where id = ?", (cur.lastrowid,)).fetchone())


@app.get("/accounts")
def list_accounts():
    with db() as c:
        return [row(r) for r in c.execute("select * from accounts order by id")]


@app.get("/accounts/{account_id}")
def get_account(account_id: int):
    with db() as c:
        r = c.execute("select * from accounts where id = ?", (account_id,)).fetchone()
    if r is None:
        raise HTTPException(404, f"account {account_id} not found")
    return row(r)


@app.post("/accounts/{account_id}/freeze")
def freeze(account_id: int):
    with db() as c:
        c.execute("update accounts set frozen = 1 where id = ?", (account_id,))
        r = c.execute("select * from accounts where id = ?", (account_id,)).fetchone()
    if r is None:
        raise HTTPException(404, f"account {account_id} not found")
    return row(r)


def move(account_id: int, body: Movement, kind: str, sign: int):
    '''
    kind is debit, credit or refund
    the same (transfer_id, kind) twice changes nothing and answers the same: a retry is safe
    '''
    with db() as c:
        c.execute("begin immediate")
        r = c.execute("select * from accounts where id = ?", (account_id,)).fetchone()
        if r is None:
            raise HTTPException(404, f"account {account_id} not found")
        seen = c.execute("select 1 from movements where transfer_id = ? and kind = ?", (body.transfer_id, kind)).fetchone()
        if seen:
            log("replayed", kind=kind, transfer_id=body.transfer_id)
            return {**row(r), "replayed": True}
        if kind == "credit" and r["frozen"]:
            return JSONResponse(status_code=409, content={"error": "account_frozen", "account_id": account_id})
        new_balance = r["balance_cents"] + sign * body.amount_cents
        if new_balance < 0:
            return JSONResponse(status_code=422, content={
                "error": "insufficient_funds", "account_id": account_id,
                "requested": body.amount_cents, "available": r["balance_cents"]})
        c.execute("update accounts set balance_cents = ? where id = ?", (new_balance, account_id))
        c.execute("insert into movements (transfer_id, kind, account_id, amount_cents) values (?, ?, ?, ?)",
                  (body.transfer_id, kind, account_id, body.amount_cents))
        log("moved", kind=kind, account=account_id, amount_cents=body.amount_cents, transfer_id=body.transfer_id)
        return {**row(c.execute("select * from accounts where id = ?", (account_id,)).fetchone()), "replayed": False}


@app.post("/accounts/{account_id}/debit")
def debit(account_id: int, body: Movement):
    return move(account_id, body, "debit", -1)


@app.post("/accounts/{account_id}/credit")
def credit(account_id: int, body: Movement):
    return move(account_id, body, "credit", +1)


@app.post("/accounts/{account_id}/refund")
def refund(account_id: int, body: Movement):
    # the compensation of a debit: money goes back, even to a frozen account
    return move(account_id, body, "refund", +1)
