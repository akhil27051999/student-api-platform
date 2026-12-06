from . import db  # db is the database object


class Student(db.Model): # Student is the model for the student
    __tablename__ = 'students' # __tablename__ is the name of the table for the student
    id = db.Column(db.Integer, primary_key=True) # id is the primary key for the student
    name = db.Column(db.String(80), nullable=False) # name is the name for the student
    domain = db.Column(db.String(120), nullable=False) # domain is the domain for the student
    gpa = db.Column(db.Float, nullable=False) # gpa is the gpa for the student
    email = db.Column(db.String(120), unique=True, nullable=False) # email is the email for the student
