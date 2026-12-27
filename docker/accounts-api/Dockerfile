# the version for a machine with internet, base image from docker hub
FROM python:3.13-slim AS builder
WORKDIR /build
# requirements first so this layer is cached until requirements change
COPY requirements.txt .
# install into a separate folder that the final image copies
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# final image starts clean, nothing from the builder except /install
FROM python:3.13-slim
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1
WORKDIR /code
COPY --from=builder /install /usr/local
# app code last, it changes most often
COPY app ./app
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/docs', timeout=2)"]
# exec form so uvicorn is process 1 and receives SIGTERM
CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
