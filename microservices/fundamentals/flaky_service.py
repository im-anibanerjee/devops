# a service that can be told to misbehave, for the resilience demos of doc 06
# POST /config sets its behaviour, GET /work obeys it, GET /stats says how many calls really arrived
import asyncio
import os
import threading

import uvicorn
from fastapi import FastAPI, Header
from fastapi.responses import JSONResponse
from pydantic import BaseModel

PORT = int(os.environ.get("PORT", "20610"))
app = FastAPI()
state = {"delay": 0.0, "fail_next": 0, "down": False, "calls": 0}
charges: dict[str, dict] = {}
charge_log: list[str] = []
lock = threading.Lock()


class Config(BaseModel):
    delay: float = 0.0
    fail_next: int = 0
    down: bool = False


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.post("/config")
def config(c: Config):
    state.update(c.model_dump())
    state["calls"] = 0
    charges.clear()
    charge_log.clear()
    return state


@app.get("/stats")
def stats():
    return {"calls": state["calls"], "charges_made": len(charge_log), "charge_ids": charge_log}


@app.get("/work")
async def work():
    state["calls"] += 1
    if state["delay"]:
        await asyncio.sleep(state["delay"])
    if state["down"]:
        return JSONResponse(status_code=503, content={"error": "down"})
    if state["fail_next"] > 0:
        state["fail_next"] -= 1
        return JSONResponse(status_code=503, content={"error": "temporary failure"})
    return {"ok": True, "call": state["calls"]}


@app.get("/slow")
async def slow():
    await asyncio.sleep(2)
    return {"slow": True}


@app.get("/fast")
async def fast():
    return {"fast": True}


@app.post("/charge")
async def charge(idempotency_key: str | None = Header(default=None)):
    '''
    takes money, then answers after state.delay seconds (a slow answer, or an answer lost on the way)
    with an Idempotency-Key header a repeated key returns the first result and charges nothing more
    '''
    state["calls"] += 1
    if idempotency_key and idempotency_key in charges:
        return {**charges[idempotency_key], "replayed": True}
    charge_id = f"ch_{len(charge_log) + 1}"
    charge_log.append(charge_id)
    result = {"charge_id": charge_id}
    if idempotency_key:
        charges[idempotency_key] = result
    await asyncio.sleep(state["delay"])
    return {**result, "replayed": False}


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=PORT, log_level="warning")
