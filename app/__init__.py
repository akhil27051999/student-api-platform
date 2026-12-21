import os

from flask import Flask, jsonify
from flask_migrate import Migrate
from flask_sqlalchemy import SQLAlchemy
from prometheus_flask_exporter import PrometheusMetrics
from prometheus_flask_exporter.multiprocess import GunicornInternalPrometheusMetrics

from .logger import setup_logger

db = SQLAlchemy()
migrate = Migrate()

# Requests are labelled by route (/api/v1/students/<int:student_id>), not by
# raw path, so one label value per route instead of one per student id.
METRICS_OPTIONS = {"group_by": "url_rule"}


def init_metrics(app, **kwargs):
    """Expose /metrics.

    Under gunicorn every worker is a separate process. Plain PrometheusMetrics
    gives each worker its own counters, and a scrape sees whichever worker
    answered, so rate() is meaningless. With PROMETHEUS_MULTIPROC_DIR set (the
    image sets it; gunicorn.conf.py cleans it), workers write to shared files
    and /metrics sums them. Tests and `flask` CLI runs without the variable get
    the single-process exporter.
    """
    multiproc_dir = os.environ.get("PROMETHEUS_MULTIPROC_DIR")
    if not multiproc_dir:
        return PrometheusMetrics(app, **METRICS_OPTIONS, **kwargs)
    os.makedirs(multiproc_dir, exist_ok=True)   # `flask db upgrade` runs without gunicorn
    return GunicornInternalPrometheusMetrics(app, **METRICS_OPTIONS, **kwargs)


def create_app(config_class=None):
    app = Flask(__name__)
    
    if config_class: 
        app.config.from_object(config_class)
    else: 
        app.config.from_object('app.config.Config')
    
    # Set up the dedicated student logger
    student_logger = setup_logger() 
    
    # Use the stdout handler and level for Flask's own logger
    app.logger.handlers = student_logger.handlers[:] 
    app.logger.setLevel(student_logger.level)  
    app.logger.propagate = False  

    init_metrics(app)

    # init db & migrations
    db.init_app(app) 
    migrate.init_app(app, db) 

    with app.app_context(): 
        from . import models  # noqa: F401  registers models with SQLAlchemy
    
    from .routes import student_bp
    app.register_blueprint(student_bp, url_prefix='/api/v1/students') 
    
    @app.route('/') 
    def home():
        app.logger.debug("Home page accessed") 
        return "Welcome to the Student Management API!"
    
    @app.route('/healthcheck') 
    def health():
        app.logger.debug("Health check accessed") 
        return jsonify({"status": "ok"}), 200

    @app.errorhandler(404)
    def not_found(error):
        return jsonify({"error": "Not found"}), 404

    @app.errorhandler(405)
    def method_not_allowed(error):
        return jsonify({"error": "Method not allowed"}), 405
    
    app.logger.info("Student Management API started")
    
    return app