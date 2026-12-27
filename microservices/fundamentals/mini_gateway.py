# the smallest useful gateway: check the key once, then route by the first word of the path
import os

import httpx
import uvicorn
from fastapi import FastAPI, Request, Response

PORT = int(os.environ.get("PORT", "20620"))
ROUTES = {"users": os.environ["USERS_URL"], "orders": os.environ["ORDERS_URL"]}
app = FastAPI()


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.get("/{service}/{rest:path}")
def route(service: str, rest: str, request: Request):
    if request.headers.get("x-api-key") != "key-made-up-test-value":
        return Response('{"error":"invalid_api_key"}', 401, media_type="application/json")
    if service not in ROUTES:
        return Response('{"error":"no such service"}', 404, media_type="application/json")
    try:
        upstream = httpx.get(f"{ROUTES[service]}/{rest}", timeout=2)
    except httpx.HTTPError:
        return Response('{"error":"service unavailable"}', 502, media_type="application/json")
    return Response(upstream.content, upstream.status_code, media_type="application/json")


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=PORT, log_level="warning")
