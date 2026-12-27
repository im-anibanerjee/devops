# plumbing shared by all four services: the correlation id and one log line format
# copied into every image at build time, it holds no business rules
import contextvars
import os
import sys
import time
import uuid

SERVICE = os.environ.get("SERVICE_NAME", "unknown")
correlation_id = contextvars.ContextVar("correlation_id", default="-")


def new_correlation_id() -> str:
    return uuid.uuid4().hex[:12]


def log(event: str, **fields) -> None:
    # one line per event: time, service, correlation id, then key=value pairs
    stamp = time.strftime("%H:%M:%S", time.gmtime()) + f".{int(time.time() * 1000) % 1000:03d}"
    extra = " ".join(f"{k}={v}" for k, v in fields.items())
    print(f"{stamp} service={SERVICE} cid={correlation_id.get()} event={event} {extra}".rstrip(), file=sys.stdout, flush=True)
