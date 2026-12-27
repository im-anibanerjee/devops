# a tiny service used by several demos of doc 06
# NAME is its name, PORT its port, NEXT the url of the next service in a chain (empty at the end of the chain)
# DELAY is seconds of fake work, DB is an optional sqlite file path for a counter
import os
import sys
import time
import uuid
from contextvars import ContextVar

import httpx
import uvicorn
from fastapi import FastAPI, Header, Request
from fastapi.responses import JSONResponse, PlainTextResponse

NAME = os.environ.get("NAME", "svc")
PORT = int(os.environ.get("PORT", "20600"))
NEXT = os.environ.get("NEXT", "")
DELAY = float(os.environ.get("DELAY", "0"))
cid_var: ContextVar[str] = ContextVar("cid", default="-")
app = FastAPI()
requests_total = {"count": 0, "errors": 0, "seconds": 0.0}
buckets = {0.01: 0, 0.05: 0, 0.1: 0, 0.5: 0, 1.0: 0}


def log(event: str, **kw) -> None:
    extra = " ".join(f"{k}={v}" for k, v in kw.items())
    print(f"{time.strftime('%H:%M:%S')} service={NAME} cid={cid_var.get()} event={event} {extra}".rstrip(), flush=True)


@app.middleware("http")
async def plumbing(request: Request, call_next):
    cid_var.set(request.headers.get("x-correlation-id") or uuid.uuid4().hex[:8])
    start = time.perf_counter()
    response = await call_next(request)
    took = time.perf_counter() - start
    if request.url.path not in ("/metrics", "/healthz"):
        requests_total["count"] += 1
        requests_total["errors"] += response.status_code >= 500
        requests_total["seconds"] += took
        for edge in buckets:
            if took <= edge:
                buckets[edge] += 1
        log("request", path=request.url.path, status=response.status_code, ms=f"{took * 1000:.0f}")
    return response


@app.get("/healthz")
def healthz():
    return {"status": "ok", "name": NAME}


@app.get("/work")
def work():
    time.sleep(DELAY)
    if not NEXT:
        return {"name": NAME, "chain": [NAME]}
    try:
        r = httpx.get(NEXT + "/work", headers={"x-correlation-id": cid_var.get()}, timeout=3)
        if r.status_code >= 500:
            log("downstream_failed", next=NEXT, status=r.status_code)
            return JSONResponse(status_code=502, content={"name": NAME, "error": f"{NEXT} answered {r.status_code}"})
        return {"name": NAME, "chain": [NAME] + r.json()["chain"]}
    except httpx.HTTPError as exc:
        log("downstream_failed", next=NEXT, error=type(exc).__name__)
        return JSONResponse(status_code=502, content={"name": NAME, "error": f"{type(exc).__name__} calling {NEXT}"})


@app.get("/metrics", response_class=PlainTextResponse)
def metrics():
    # the text format that prometheus reads, written by hand here (prometheus itself is not installed)
    lines = [f'http_requests_total{{service="{NAME}"}} {requests_total["count"]}',
             f'http_request_errors_total{{service="{NAME}"}} {requests_total["errors"]}']
    for edge, n in buckets.items():
        lines.append(f'http_request_duration_seconds_bucket{{service="{NAME}",le="{edge}"}} {n}')
    lines.append(f'http_request_duration_seconds_sum{{service="{NAME}"}} {requests_total["seconds"]:.3f}')
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=PORT, log_level="warning")
