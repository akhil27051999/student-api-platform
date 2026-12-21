from flask import Flask
from prometheus_client import CollectorRegistry

from app import init_metrics


def test_metrics_label_by_route_not_raw_path(monkeypatch):
    # One label value per route: /students/1, /students/2, ... must count under
    # the route template, or every id becomes a new time series.
    # Own app + registry: create_app() shares the global registry across tests.
    monkeypatch.delenv("PROMETHEUS_MULTIPROC_DIR", raising=False)
    app = Flask(__name__)

    @app.route("/students/<int:student_id>")
    def get_student(student_id):
        return {"id": student_id}

    init_metrics(app, registry=CollectorRegistry())
    client = app.test_client()
    client.get("/students/1")
    client.get("/students/2")
    body = client.get("/metrics").get_data(as_text=True)
    assert 'url_rule="/students/<int:student_id>"} 2.0' in body
    assert "/students/1" not in body
