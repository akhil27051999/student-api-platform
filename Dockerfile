# syntax=docker/dockerfile:1
ARG PYTHON_VERSION=3.14

# ---- build: create a venv with runtime deps only ----
FROM python:${PYTHON_VERSION}-alpine AS build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
    && pip uninstall -y pip

# ---- runtime: venv + app code, nothing else ----
FROM python:${PYTHON_VERSION}-alpine AS runtime
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    PROMETHEUS_MULTIPROC_DIR=/tmp/prometheus-multiproc
RUN addgroup -S -g 10001 app \
    && adduser -S -D -H -u 10001 -G app -s /sbin/nologin app
WORKDIR /srv
COPY --from=build /opt/venv /opt/venv
COPY app/ app/
COPY migrations/ migrations/
COPY gunicorn.conf.py .
USER 10001:10001
EXPOSE 5000
CMD ["gunicorn", "--config", "gunicorn.conf.py", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "--no-control-socket", "app.wsgi:app"]