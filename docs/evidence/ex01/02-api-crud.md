# Ex 1 / 02: CRUD over HTTP with correct status codes

**Proves:** every CRUD operation on `/api/v1/students` returns the right status code against real Postgres, and every error is JSON: 201, 200, 200 (update visible on re-read), 409 duplicate email, 400 bad type, 400 non-JSON body, 200 delete, 404 after delete.

Captured 2026-12-06 17:43 IST by Claude (run on Akhil's machine at his request), against `main` @ `0c2d686`. API via `make run` on `localhost:5001`, Postgres 18 in Docker.
`Date`, `Server` and `Connection` headers removed.

```text
$ curl -X POST localhost:5001/api/v1/students -H 'Content-Type: application/json' -d '{"name":"Evidence User","domain":"CS","gpa":8.5,"email":"evidence1796559190@example.com"}'
HTTP/1.1 201 CREATED
Content-Type: application/json
Content-Length: 49

{"id":7,"message":"Student added successfully!"}


$ curl localhost:5001/api/v1/students/7
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 97

{"domain":"CS","email":"evidence1796559190@example.com","gpa":8.5,"id":7,"name":"Evidence User"}


$ curl -X PUT localhost:5001/api/v1/students/7 -H 'Content-Type: application/json' -d '{"gpa":9.1}'
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 44

{"message":"Student updated successfully!"}


$ curl localhost:5001/api/v1/students/7
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 97

{"domain":"CS","email":"evidence1796559190@example.com","gpa":9.1,"id":7,"name":"Evidence User"}


$ curl -X POST localhost:5001/api/v1/students -H 'Content-Type: application/json' -d '{"name":"Evidence User","domain":"CS","gpa":8.5,"email":"evidence1796559190@example.com"}'
HTTP/1.1 409 CONFLICT
Content-Type: application/json
Content-Length: 33

{"error":"email already exists"}


$ curl -X POST localhost:5001/api/v1/students -H 'Content-Type: application/json' -d '{"name":"Bad","domain":"CS","gpa":"abc","email":"bad@example.com"}'
HTTP/1.1 400 BAD REQUEST
Content-Type: application/json
Content-Length: 82

{"details":["gpa must be a number between 0 and 10"],"error":"validation failed"}


$ curl -X POST localhost:5001/api/v1/students -d 'x'
HTTP/1.1 400 BAD REQUEST
Content-Type: application/json
Content-Length: 25

{"error":"Missing data"}


$ curl -X DELETE localhost:5001/api/v1/students/7
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 44

{"message":"Student deleted successfully!"}


$ curl localhost:5001/api/v1/students/7
HTTP/1.1 404 NOT FOUND
Content-Type: application/json
Content-Length: 22

{"error":"Not found"}
```
