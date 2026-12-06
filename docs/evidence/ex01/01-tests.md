# Ex 1 / 01: unit tests, including negative tests

**Proves:** 13 pytest tests pass: 6 happy-path CRUD/health tests and 7 negative tests (missing field, wrong type, out-of-range GPA, non-JSON body, duplicate email → 409, unknown ID → JSON 404 on GET and PUT).

Captured 2026-12-06 17:43 IST by Claude (run on Akhil's machine at his request), against `main` @ `0c2d686`. API via `make run` on `localhost:5001`, Postgres 18 in Docker.

**Limit:** tests run on SQLite in-memory (`tests/config.py`). The Postgres behaviour is proven by 02 and 04; tests against Postgres are B1.

```text
$ venv/bin/python -m pytest tests/unit -v
collecting ... collected 13 items
tests/unit/test_students.py::test_healthcheck PASSED                     [  7%]
tests/unit/test_students.py::test_add_student PASSED                     [ 15%]
tests/unit/test_students.py::test_get_students PASSED                    [ 23%]
tests/unit/test_students.py::test_get_student_by_id PASSED               [ 30%]
tests/unit/test_students.py::test_update_student PASSED                  [ 38%]
tests/unit/test_students.py::test_delete_student PASSED                  [ 46%]
tests/unit/test_students.py::test_add_student_duplicate_email_returns_409 PASSED [ 53%]
tests/unit/test_students.py::test_add_student_missing_field_returns_400 PASSED [ 61%]
tests/unit/test_students.py::test_add_student_gpa_wrong_type_returns_400 PASSED [ 69%]
tests/unit/test_students.py::test_add_student_gpa_out_of_range_returns_400 PASSED [ 76%]
tests/unit/test_students.py::test_add_student_non_json_body_returns_400 PASSED [ 84%]
tests/unit/test_students.py::test_get_unknown_student_returns_json_404 PASSED [ 92%]
tests/unit/test_students.py::test_update_unknown_student_returns_404 PASSED [100%]
============================== 13 passed in 0.10s ==============================
```
