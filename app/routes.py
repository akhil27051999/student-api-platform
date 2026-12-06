from flask import Blueprint, current_app, jsonify, request
from sqlalchemy.exc import IntegrityError

from app.models import Student, db

student_bp = Blueprint('student', __name__)
    
@student_bp.route('', methods=['POST'])
def add_student():
    data = request.get_json(silent=True)
    if not data or not all(key in data for key in ('name', 'domain', 'gpa', 'email')):
        current_app.logger.warning("create rejected: missing fields")
        return jsonify({"error": "Missing data"}), 400
    errors = validate_student(data)
    if errors:
        current_app.logger.warning("create rejected: %s", errors)
        return jsonify({"error": "validation failed", "details": errors}), 400


    new_student = Student(
        name=data['name'],
        domain=data['domain'],
        gpa=data['gpa'],
        email=data['email']
    )
    
    db.session.add(new_student)
    try:
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        current_app.logger.warning("create rejected: duplicate email")
        return jsonify({"error": "email already exists"}), 409
    
    current_app.logger.info("student created id=%s", new_student.id)
    return jsonify({"message": "Student added successfully!", "id": new_student.id}), 201

@student_bp.route('', methods=['GET'])
def get_students():
    students = Student.query.all()
    student_list = [
        {
            "id": student.id,
            "name": student.name,
            "domain": student.domain,
            "gpa": student.gpa,
            "email": student.email
        } for student in students
    ]    
    return jsonify(student_list), 200

@student_bp.route('<int:student_id>', methods=['GET'])    
def get_student(student_id):
    student = db.get_or_404(Student, student_id)
    
    return jsonify({
        "id": student.id,
        "name": student.name,
        "domain": student.domain,
        "gpa": student.gpa,
        "email": student.email
    }), 200

@student_bp.route('<int:student_id>', methods=['PUT'])
def update_student(student_id):
    student = db.get_or_404(Student, student_id)
    data = request.get_json(silent=True)
    
    if not data or not any(key in data for key in ('name', 'domain', 'gpa', 'email')):
        current_app.logger.warning("update rejected id=%s: no fields", student_id)
        return jsonify({"error": "No valid fields provided"}), 400
    errors = validate_student(data, partial=True)
    if errors:
        current_app.logger.warning("update rejected id=%s: %s", student_id, errors)
        return jsonify({"error": "validation failed", "details": errors}), 400

    if 'name' in data:
        student.name = data['name']
    if 'domain' in data:
        student.domain = data['domain']
    if 'gpa' in data:
        student.gpa = data['gpa']
    if 'email' in data:
        student.email = data['email']
    
    try:
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        current_app.logger.warning("update rejected id=%s: duplicate email", student_id)
        return jsonify({"error": "email already exists"}), 409

    current_app.logger.info("student updated id=%s", student_id)
    return jsonify({"message": "Student updated successfully!"}), 200

@student_bp.route('<int:student_id>', methods=['DELETE'])
def delete_student(student_id):
    student = db.get_or_404(Student, student_id)
    
    db.session.delete(student)
    db.session.commit()
    
    current_app.logger.info("student deleted id=%s", student_id)
    return jsonify({"message": "Student deleted successfully!"}), 200   

def validate_student(data, partial=False):
    errors = []
    for field in ("name", "domain", "email"):
        if field in data or not partial:
            value = data.get(field)
            if not isinstance(value, str) or not value.strip():
                errors.append(f"{field} must be a non-empty string")
    if "gpa" in data or not partial:
        gpa = data.get("gpa")
        if isinstance(gpa, bool) or not isinstance(gpa, (int, float)) or not 0 <= gpa <= 10:
            errors.append("gpa must be a number between 0 and 10")
    return errors
