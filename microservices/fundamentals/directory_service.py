# a customer directory service, for the "no joins across services" demo of doc 06
import os

import uvicorn
from fastapi import FastAPI

PORT = int(os.environ.get("PORT", "20630"))
CUSTOMERS = {i: {"id": i, "name": n} for i, n in enumerate(["Asha", "Ben", "Chitra", "Dev", "Esha", "Farid", "Gita", "Hari", "Ila", "Jay"], 1)}
calls = {"count": 0}
app = FastAPI()


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.get("/customers/{customer_id}")
def one(customer_id: int):
    calls["count"] += 1
    return CUSTOMERS[customer_id]


@app.get("/customers")
def many(ids: str):
    calls["count"] += 1
    return [CUSTOMERS[int(i)] for i in ids.split(",")]


@app.get("/stats")
def stats():
    return calls


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=PORT, log_level="warning")
