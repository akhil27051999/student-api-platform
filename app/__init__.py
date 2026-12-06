from flask import Flask, jsonify # flask is a web framework for Python
from flask_sqlalchemy import SQLAlchemy # SQLAlchemy is a SQL toolkit and Object Relational Mapper for Python
from flask_migrate import Migrate # Migrate is a database migration tool for Flask
from prometheus_flask_exporter import PrometheusMetrics
from .logger import setup_logger # logger is a module that sets up the logger for the app

db = SQLAlchemy() # db is the database object
migrate = Migrate() # migrate is the migration object

def create_app(config_class=None): # create_app is the function that creates the app
    app = Flask(__name__)
    
    if config_class: 
        app.config.from_object(config_class)
    else: 
        app.config.from_object('app.config.Config')
    
    # Set up the dedicated student logger
    student_logger = setup_logger() # student_logger is the logger for the student app
    
    # Attach handlers and level to Flask's native logger to ensure all logs write to the same file
    app.logger.handlers = student_logger.handlers[:] 
    app.logger.setLevel(student_logger.level)  
    app.logger.propagate = False  

    # Prometheus metrics — exposes /metrics endpoint
    PrometheusMetrics(app) # PrometheusMetrics is the Prometheus metrics object

    app.logger.info("Student Management API started successfully.") # app.logger.info is the info for the app

    # init db & migrations
    db.init_app(app) # db.init_app is the function that initializes the database
    migrate.init_app(app, db) # migrate.init_app is the function that initializes the migration

    with app.app_context(): # with app.app_context(): is the context for the app
        from . import models
    
    from .routes import student_bp # student_bp is the blueprint for the student app
    app.register_blueprint(student_bp, url_prefix='/students') # app.register_blueprint is the function that registers the blueprint for the student app
    
    @app.route('/') # @app.route('/') is the route for the home page
    def home():
        app.logger.info("Home page accessed") 
        return "Welcome to the Student Management API!"
    
    @app.route('/health') # @app.route('/health') is the route for the health check
    def health():
        app.logger.info("Health check accessed") 
        return jsonify({"status": "ok"}), 200
    
    return app