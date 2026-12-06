# Multi-stage build: dependencies are installed in a builder stage, and the
# final image carries only the app and its runtime packages.
# Tip: pin the base image by digest (python:3.13-slim@sha256:...) and let
# Dependabot bump it, so a rebuilt tag can't change your image silently.

FROM python:3.13-slim AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    NOTES_DB_PATH=/data/notes.db

# Apply OS security patches that landed after the base image was built, and
# remove pip, which isn't needed at runtime and bundles its own libraries
# (urllib3, msgpack, ...) that the image scanner would flag.
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/* \
    && python -m pip uninstall -y pip setuptools wheel

# Run as an unprivileged user, never as root.
RUN groupadd --system app && useradd --system --gid app --no-create-home app \
    && mkdir /data && chown app:app /data

WORKDIR /srv
COPY --from=builder /install /usr/local
COPY app/ ./app/

USER app
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
