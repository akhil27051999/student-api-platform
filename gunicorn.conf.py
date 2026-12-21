# Gunicorn server hooks for the API image (--config in the Dockerfile; bind,
# workers and logging stay on the command line there).
# Prometheus multiprocess mode: workers write metrics to PROMETHEUS_MULTIPROC_DIR
# and /metrics sums every worker's files (app/__init__.py, init_metrics).
import os
import shutil


def on_starting(server):
    # Files left by an earlier run (container restarted in place) would be
    # summed into the new counters: start empty.
    path = os.environ.get("PROMETHEUS_MULTIPROC_DIR")
    if path:
        shutil.rmtree(path, ignore_errors=True)
        os.makedirs(path, exist_ok=True)


def child_exit(server, worker):
    # A dead worker's gauges must stop counting; its counters are kept.
    if os.environ.get("PROMETHEUS_MULTIPROC_DIR"):
        from prometheus_flask_exporter.multiprocess import (
            GunicornInternalPrometheusMetrics,
        )
        GunicornInternalPrometheusMetrics.mark_process_dead_on_child_exit(worker.pid)
