# the real Dockerfile for a machine with internet (NOT run in the session that wrote doc 04: see Dockerfile.offline)
# build context = this folder. the app and the tests come in as named contexts from compose.yaml:
#   app   = the folder with app/ and requirements.txt (shared/accounts-ctx here)
#   tests = the folder with the pytest files (shared/accounts-tests here)

FROM python:3.13-slim AS builder
WORKDIR /build
COPY --from=app requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# runtime: what production runs. no pytest in here
FROM python:3.13-slim AS runtime
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1
WORKDIR /code
COPY --from=builder /install /usr/local
COPY --from=app app ./app
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

# test: runtime plus pytest plus the tests. built only when asked: --target test
FROM runtime AS test
COPY test-requirements.txt .
RUN pip install --no-cache-dir -r test-requirements.txt
COPY --from=tests . ./tests
CMD ["python3", "-m", "pytest", "tests", "-v", "-p", "no:cacheprovider"]
