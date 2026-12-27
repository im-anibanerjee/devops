# notifications service: keeps a list of messages for people, receives signed events from other services
import json
import os
import sqlite3
from contextlib import contextmanager

from fastapi import FastAPI, HTTPException, Request

from common.logs import log
from common.middleware import CorrelationMiddleware
from common.signing import InvalidSignature, verify

DB_PATH = os.environ.get("DB_PATH", "notifications.db")
WEBHOOK_SECRET = os.environ.get("WEBHOOK_SECRET", "whsec-made-up-test-value")
app = FastAPI(title="notifications")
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


with db() as _c:
    _c.execute(
        """create table if not exists notifications (
        id integer primary key autoincrement,
        event_id text not null unique,
        transfer_id text,
        message text not null)"""
    )


@app.get("/healthz")
def healthz():
    return {"status": "ok", "service": "notifications"}


@app.post("/events")
async def receive_event(request: Request):
    '''
    the same checks as the webhook receiver of the fastapi series: signature first, then the event id for idempotency
    '''
    body = await request.body()
    try:
        verify(WEBHOOK_SECRET, request.headers.get("x-webhook-timestamp"), body, request.headers.get("x-webhook-signature"))
    except InvalidSignature as exc:
        log("rejected", reason=exc)
        raise HTTPException(401, str(exc))
    event = json.loads(body)
    with db() as c:
        try:
            c.execute("insert into notifications (event_id, transfer_id, message) values (?, ?, ?)",
                      (event["id"], event.get("transfer_id"), event["message"]))
        except sqlite3.IntegrityError:
            log("duplicate_event", event_id=event["id"])
            return {"status": "duplicate_ignored"}
    log("stored", event_id=event["id"], transfer_id=event.get("transfer_id"))
    return {"status": "stored"}


@app.get("/notifications")
def list_notifications():
    with db() as c:
        return [dict(r) for r in c.execute("select * from notifications order by id")]
