# transfers service: owns the transfer records and runs the saga that moves money between two accounts
# it never opens the accounts database: it can only ask the accounts service over http
import json
import os
import sqlite3
import time
import uuid
from contextlib import contextmanager

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field, model_validator

from common.logs import correlation_id, log
from common.middleware import CorrelationMiddleware
from common.resilient import ResilientClient, UpstreamError
from common.signing import sign

DB_PATH = os.environ.get("DB_PATH", "transfers.db")
WEBHOOK_SECRET = os.environ.get("WEBHOOK_SECRET", "whsec-made-up-test-value")
CRASH_AFTER_DEBIT = os.environ.get("CRASH_AFTER_DEBIT", "") == "1"
app = FastAPI(title="transfers")
app.add_middleware(CorrelationMiddleware)
accounts = ResilientClient("accounts", os.environ.get("ACCOUNTS_URL", "http://127.0.0.1:20701"))
notifications = ResilientClient("notifications", os.environ.get("NOTIFICATIONS_URL", "http://127.0.0.1:20703"))


@contextmanager
def db():
    conn = sqlite3.connect(DB_PATH, timeout=10)
    conn.row_factory = sqlite3.Row
    try:
        with conn:
            yield conn
    finally:
        conn.close()


with db() as _c:
    _c.execute(
        """create table if not exists transfers (
        id text primary key,
        idem_key text unique,
        from_id integer not null,
        to_id integer not null,
        amount_cents integer not null,
        state text not null,
        reason text,
        correlation_id text,
        updated_at real not null)"""
    )


class TransferIn(BaseModel):
    from_account_id: int
    to_account_id: int
    amount_cents: int = Field(gt=0)

    @model_validator(mode="after")
    def different(self):
        if self.from_account_id == self.to_account_id:
            raise ValueError("from_account_id and to_account_id must be different")
        return self


def set_state(transfer_id: str, state: str, reason: str | None = None) -> None:
    # every step is written down before the next one starts, so a restart can see where it stopped
    with db() as c:
        c.execute("update transfers set state = ?, reason = ?, updated_at = ? where id = ?", (state, reason, time.time(), transfer_id))
    log("transfer_state", transfer_id=transfer_id, state=state, reason=reason or "-")


def notify(transfer_id: str, state: str, text: str) -> None:
    '''
    best effort: if notifications is down the transfer is still finished
    the event id is fixed per transfer and state, so a repeat is ignored by the receiver
    '''
    event = {"id": f"{transfer_id}:{state}", "transfer_id": transfer_id, "message": text}
    body = json.dumps(event, separators=(",", ":")).encode()
    ts = str(int(time.time()))
    headers = {"Content-Type": "application/json", "X-Webhook-Timestamp": ts,
               "X-Webhook-Signature": sign(WEBHOOK_SECRET, ts, body)}
    try:
        notifications.request("POST", "/events", content=body, headers=headers, safe_to_retry=True)
    except UpstreamError as exc:
        log("notify_failed", transfer_id=transfer_id, error=exc)


def get_row(transfer_id: str):
    with db() as c:
        return c.execute("select * from transfers where id = ?", (transfer_id,)).fetchone()


def out(r) -> dict:
    return {k: r[k] for k in ("id", "from_id", "to_id", "amount_cents", "state", "reason", "correlation_id")}


def call(account_id: int, transfer_id: str, amount: int, step: str):
    '''
    one saga step: an idempotent call to accounts, safe to repeat
    '''
    return accounts.request("POST", f"/accounts/{account_id}/{step}",
                            json={"amount_cents": amount, "transfer_id": transfer_id}, safe_to_retry=True)


def run_saga(r) -> None:
    '''
    step 1 debit the source, step 2 credit the target
    if step 2 fails, compensate: give the debit back with a refund
    '''
    tid, src, dst, amount = r["id"], r["from_id"], r["to_id"], r["amount_cents"]
    try:
        resp = call(src, tid, amount, "debit")
    except UpstreamError as exc:
        # nothing was changed that we know of: the saga fails here
        set_state(tid, "FAILED", f"debit not done: {exc.kind}")
        return
    if resp.status_code != 200:
        set_state(tid, "FAILED", f"debit refused: {resp.json().get('error', resp.status_code)}")
        return
    set_state(tid, "DEBITED")
    if CRASH_AFTER_DEBIT:
        log("crash", where="after debit, before credit")
        os._exit(1)
    try:
        resp = call(dst, tid, amount, "credit")
        failed = None if resp.status_code == 200 else str(resp.json().get("error", resp.status_code))
    except UpstreamError as exc:
        failed = exc.kind
    if failed is None:
        set_state(tid, "COMPLETED")
        notify(tid, "COMPLETED", f"transfer {tid} of {amount} cents completed")
        return
    # compensation
    set_state(tid, "COMPENSATING", f"credit failed: {failed}")
    try:
        call(src, tid, amount, "refund")
        set_state(tid, "COMPENSATED", f"credit failed: {failed}")
        notify(tid, "COMPENSATED", f"transfer {tid} failed and the money was returned")
    except UpstreamError as exc:
        # the compensation itself failed: leave it COMPENSATING for the recovery job, never hide it
        log("compensation_failed", transfer_id=tid, error=exc)


@app.get("/healthz")
def healthz():
    return {"status": "ok", "service": "transfers"}


@app.post("/transfers", status_code=201)
def create_transfer(body: TransferIn, idempotency_key: str | None = Header(default=None)):
    if idempotency_key:
        with db() as c:
            seen = c.execute("select * from transfers where idem_key = ?", (idempotency_key,)).fetchone()
        if seen:
            log("idempotent_replay", idem_key=idempotency_key, transfer_id=seen["id"])
            return out(seen)
    tid = uuid.uuid4().hex[:10]
    with db() as c:
        c.execute("insert into transfers values (?, ?, ?, ?, ?, 'PENDING', null, ?, ?)",
                  (tid, idempotency_key, body.from_account_id, body.to_account_id, body.amount_cents,
                   correlation_id.get(), time.time()))
    log("transfer_state", transfer_id=tid, state="PENDING", reason="-")
    run_saga(get_row(tid))
    return out(get_row(tid))


@app.get("/transfers/{transfer_id}")
def read_transfer(transfer_id: str):
    r = get_row(transfer_id)
    if r is None:
        raise HTTPException(404, f"transfer {transfer_id} not found")
    return out(r)


@app.get("/transfers")
def list_transfers():
    with db() as c:
        return [out(r) for r in c.execute("select * from transfers order by updated_at")]


@app.post("/transfers/recover")
def recover():
    '''
    finds transfers stuck half way (DEBITED or COMPENSATING) and finishes them
    safe to run any number of times, because every step it repeats is idempotent
    '''
    done = []
    with db() as c:
        stuck = c.execute("select * from transfers where state in ('DEBITED', 'COMPENSATING')").fetchall()
    for r in stuck:
        tid = r["id"]
        if r["state"] == "DEBITED":
            try:
                resp = call(r["to_id"], tid, r["amount_cents"], "credit")
            except UpstreamError:
                continue
            if resp.status_code == 200:
                set_state(tid, "COMPLETED", "recovered")
                done.append({"id": tid, "now": "COMPLETED"})
                continue
        try:
            call(r["from_id"], tid, r["amount_cents"], "refund")
            set_state(tid, "COMPENSATED", "recovered")
            done.append({"id": tid, "now": "COMPENSATED"})
        except UpstreamError:
            continue
    return {"recovered": done}
