# gateway: the one front door. it checks the api key, makes the correlation id and routes by the first word of the path
import os

from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse
from starlette.concurrency import run_in_threadpool

from common.logs import log
from common.middleware import CorrelationMiddleware
from common.resilient import ResilientClient, UpstreamError

API_KEY = os.environ.get("API_KEY", "key-made-up-test-value")
app = FastAPI(title="gateway")
app.add_middleware(CorrelationMiddleware)

ROUTES = {
    "accounts": ResilientClient("accounts", os.environ.get("ACCOUNTS_URL", "http://127.0.0.1:20701")),
    "transfers": ResilientClient("transfers", os.environ.get("TRANSFERS_URL", "http://127.0.0.1:20702")),
    "notifications": ResilientClient("notifications", os.environ.get("NOTIFICATIONS_URL", "http://127.0.0.1:20703")),
}
# what each kind of failure becomes at the edge
STATUS_FOR = {"timeout": 504, "unreachable": 502, "server_error": 502, "circuit_open": 503}


@app.get("/healthz")
def healthz():
    return {"status": "ok", "service": "gateway", "routes": sorted(ROUTES)}


@app.api_route("/{service}/{path:path}", methods=["GET", "POST", "PUT", "DELETE"])
@app.api_route("/{service}", methods=["GET", "POST"])
async def proxy(service: str, request: Request, path: str = ""):
    return await forward(service, request, path)


def forward_sync(service: str, method: str, full_path: str, body: bytes, idem: str | None):
    client = ROUTES[service]
    headers = {"Content-Type": "application/json"}
    if idem:
        headers["Idempotency-Key"] = idem
    # a read is always safe to repeat, a write only when the caller sent an idempotency key
    return client.request(method, full_path, content=body or None, headers=headers, safe_to_retry=(method == "GET" or bool(idem)))


async def forward(service: str, request: Request, path: str):
    if request.headers.get("x-api-key") != API_KEY:
        log("rejected", reason="bad or missing api key")
        return JSONResponse(status_code=401, content={"error": "invalid_api_key"})
    if service not in ROUTES:
        return JSONResponse(status_code=404, content={"error": "unknown_service", "service": service})
    full_path = "/" + service + ("/" + path if path else "")
    if request.url.query:
        full_path += "?" + request.url.query
    body = await request.body()
    try:
        resp = await run_in_threadpool(forward_sync, service, request.method, full_path, body, request.headers.get("idempotency-key"))
    except UpstreamError as exc:
        log("upstream_failed", target=service, kind=exc.kind)
        return JSONResponse(status_code=STATUS_FOR[exc.kind], content={"error": exc.kind, "service": service})
    return Response(content=resp.content, status_code=resp.status_code, media_type=resp.headers.get("content-type"))
