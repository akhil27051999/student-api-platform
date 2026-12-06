def test_healthcheck(client):
    res = client.get("/healthcheck")
    assert res.status_code == 200
    assert res.get_json() == {"status": "ok"}


def test_add_student(client):
    student_data = {
        "name": "Ramesh Kumar",
        "domain": "ECE",
        "gpa": 8.7,
        "email": "160101130001@cutm.ac.in"
    }
    res = client.post("/api/v1/students", json=student_data)
    assert res.status_code == 201
    assert res.get_json()["message"] == "Student added successfully!"


def test_get_students(client):
    res = client.get("/api/v1/students")
    assert res.status_code == 200
    assert isinstance(res.get_json(), list)


def test_get_student_by_id(client):
    # Add a student first
    student_data = {
        "name": "Sita Devi",
        "domain": "ECE",
        "gpa": 9.1,
        "email": "160101130002@cutm.ac.in"
    }
    add_res = client.post("/api/v1/students", json=student_data)
    assert add_res.status_code == 201

    # Now fetch by ID
    res = client.get("/api/v1/students/1")
    assert res.status_code == 200
    data = res.get_json()
    assert data["name"] == "Sita Devi"
    assert data["domain"] == "ECE"


def test_update_student(client):
    # Add a student first
    student_data = {
        "name": "Amit Sharma",
        "domain": "ECE",
        "gpa": 7.9,
        "email": "160101130003@cutm.ac.in"
    }
    client.post("/api/v1/students", json=student_data)

    # Update student
    update_data = {"gpa": 9.0}
    res = client.put("/api/v1/students/1", json=update_data)
    assert res.status_code == 200
    assert res.get_json()["message"] == "Student updated successfully!"


def test_delete_student(client):
    # Add a student first
    student_data = {
        "name": "Priya Singh",
        "domain": "ECE",
        "gpa": 8.5,
        "email": "160101130004@cutm.ac.in"
    }
    client.post("/api/v1/students", json=student_data)

    # Delete student
    res = client.delete("/api/v1/students/1")
    assert res.status_code == 200
    assert res.get_json()["message"] == "Student deleted successfully!"


def test_add_student_duplicate_email_returns_409(client):
    payload = {"name": "A", "domain": "CS", "gpa": 8.0, "email": "dup@example.com"}
    assert client.post("/api/v1/students", json=payload).status_code == 201
    res = client.post("/api/v1/students", json=payload)
    assert res.status_code == 409
    assert res.get_json()["error"] == "email already exists"

URL = "/api/v1/students"
VALID = {"name": "A", "domain": "CS", "gpa": 8.0, "email": "a@example.com"}


def test_add_student_missing_field_returns_400(client):
    payload = {k: v for k, v in VALID.items() if k != "email"}
    res = client.post(URL, json=payload)
    assert res.status_code == 400


def test_add_student_gpa_wrong_type_returns_400(client):
    res = client.post(URL, json={**VALID, "gpa": "abc"})
    assert res.status_code == 400
    assert any("gpa" in d for d in res.get_json()["details"])


def test_add_student_gpa_out_of_range_returns_400(client):
    res = client.post(URL, json={**VALID, "gpa": 11})
    assert res.status_code == 400


def test_add_student_non_json_body_returns_400(client):
    res = client.post(URL, data="x")
    assert res.status_code == 400


def test_get_unknown_student_returns_json_404(client):
    res = client.get(f"{URL}/999")
    assert res.status_code == 404
    assert res.is_json


def test_update_unknown_student_returns_404(client):
    res = client.put(f"{URL}/999", json={"gpa": 9})
    assert res.status_code == 404    