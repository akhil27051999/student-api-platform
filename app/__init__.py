from flask import Flask, jsonify # flask is a web framework for Python
from flask_sqlalchemy import SQLAlchemy # SQLAlchemy is a SQL toolkit and Object Relational Mapper for Python
from flask_migrate import Migrate # Migrate is a database migration tool for Flask
from prometheus_flask_exporter import PrometheusMetrics
from .logger import setup_logger # logger is a module that sets up the logger for the app

db = SQLAlchemy() 
migrate = Migrate() 

def create_app(config_class=None):
    app = Flask(__name__)
    
    if config_class: 
        app.config.from_object(config_class)
    else: 
        app.config.from_object('app.config.Config')
    
    # Set up the dedicated student logger
    student_logger = setup_logger() 
    
    # Attach handlers and level to Flask's native logger to ensure all logs write to the same file
    app.logger.handlers = student_logger.handlers[:] 
    app.logger.setLevel(student_logger.level)  
    app.logger.propagate = False  

    # Prometheus metrics — exposes /metrics endpoint
    PrometheusMetrics(app) 

    app.logger.info("Student Management API started successfully.") 

    # init db & migrations
    db.init_app(app) 
    migrate.init_app(app, db) 

    with app.app_context(): 
        from . import models
    
    from .routes import student_bp 
    app.register_blueprint(student_bp, url_prefix='/api/v1/students') 
    
    @app.route('/') 
    def home():
        app.logger.info("Home page accessed") 
        return "Welcome to the Student Management API!"
    
    @app.route('/healthcheck') 
    def health():
        app.logger.info("Health check accessed") 
        return jsonify({"status": "ok"}), 200

    @app.errorhandler(404)
    def not_found(error):
        return jsonify({"error": "Not found"}), 404

    @app.errorhandler(405)
    def method_not_allowed(error):
        return jsonify({"error": "Method not allowed"}), 405
    
    return app