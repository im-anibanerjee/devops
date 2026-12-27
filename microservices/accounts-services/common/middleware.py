import time

from starlette.middleware.base import BaseHTTPMiddleware

from common.logs import correlation_id, log, new_correlation_id

HEADER = "X-Correlation-ID"


class CorrelationMiddleware(BaseHTTPMiddleware):
    '''
    same idea as RequestTimingMiddleware of the fastapi series
    it runs around every request, so no route has to remember it
    it reads the id from the header, or makes one when this service is the first stop
    '''

    async def dispatch(self, request, call_next):
        cid = request.headers.get(HEADER) or new_correlation_id()
        token = correlation_id.set(cid)
        start = time.perf_counter()
        status = 500
        try:
            response = await call_next(request)
            status = response.status_code
        finally:
            if request.url.path != "/healthz":
                log("request", method=request.method, path=request.url.path, status=status,
                    ms=f"{(time.perf_counter() - start) * 1000:.1f}")
            correlation_id.reset(token)
        response.headers[HEADER] = cid
        return response
