# one Dockerfile for all four services: docker build --build-arg SERVICE=accounts -t d07-accounts:1 .
# for a machine with internet (not run here, see Dockerfile.offline for the one that was run)
FROM python:3.13-slim
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1
WORKDIR /code
# requirements first, the same layer is reused by all four builds
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
# the build argument starts here, so the install layer above is shared
ARG SERVICE
COPY common ./common
COPY ${SERVICE} ./service
ENV SERVICE_NAME=${SERVICE} \
    PYTHONPATH=/code \
    DB_PATH=/data/${SERVICE}.db
RUN mkdir -p /data
EXPOSE 8000
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"]
# exec form so uvicorn is process 1 and receives SIGTERM
CMD ["python3", "-m", "uvicorn", "--app-dir", "service", "main:app", "--host", "0.0.0.0", "--port", "8000"]
