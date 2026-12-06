# Ex 1 / 04: Postman collection run (newman)

**Proves:** the committed collection `postman/student-api.postman_collection.json` runs green end to end: 9 requests, 12 assertions, 0 failures. It creates its own student and deletes it, so it can be re-run (it was run 3 times on 2026-12-06, all green).

Captured 2026-12-06 17:43 IST by Claude (run on Akhil's machine at his request), against `main` @ `0c2d686`. API via `make run` on `localhost:5001`, Postgres 18 in Docker.

```text
$ npx newman run postman/student-api.postman_collection.json --color off
newman
Student API
→ getHealth
  GET http://localhost:5001/healthcheck [200 OK, 181B, 28ms]
  ✓  status 200
→ createStudent
  POST http://localhost:5001/api/v1/students [201 CREATED, 219B, 10ms]
  ✓  status 201
→ createStudent duplicate email -> 409
  POST http://localhost:5001/api/v1/students [409 CONFLICT, 204B, 5ms]
  ✓  status 409
  ✓  JSON body
→ createStudent bad gpa -> 400
  POST http://localhost:5001/api/v1/students [400 BAD REQUEST, 256B, 2ms]
  ✓  status 400
  ✓  JSON body
→ listStudents
  GET http://localhost:5001/api/v1/students [200 OK, 262B, 4ms]
  ✓  status 200
→ getStudent
  GET http://localhost:5001/api/v1/students/9 [200 OK, 260B, 5ms]
  ✓  status 200
→ updateStudent
  PUT http://localhost:5001/api/v1/students/9 [200 OK, 209B, 7ms]
  ✓  status 200
→ deleteStudent
  DELETE http://localhost:5001/api/v1/students/9 [200 OK, 209B, 6ms]
  ✓  status 200
→ getStudent after delete -> 404
  GET http://localhost:5001/api/v1/students/9 [404 NOT FOUND, 194B, 5ms]
  ✓  status 404
  ✓  JSON body
┌─────────────────────────┬─────────────────┬─────────────────┐
│                         │        executed │          failed │
├─────────────────────────┼─────────────────┼─────────────────┤
│              iterations │               1 │               0 │
├─────────────────────────┼─────────────────┼─────────────────┤
│                requests │               9 │               0 │
├─────────────────────────┼─────────────────┼─────────────────┤
│            test-scripts │               9 │               0 │
├─────────────────────────┼─────────────────┼─────────────────┤
│      prerequest-scripts │               1 │               0 │
├─────────────────────────┼─────────────────┼─────────────────┤
│              assertions │              12 │               0 │
├─────────────────────────┴─────────────────┴─────────────────┤
│ total run duration: 183ms                                   │
├─────────────────────────────────────────────────────────────┤
│ total data received: 482B (approx)                          │
├─────────────────────────────────────────────────────────────┤
│ average response time: 8ms [min: 2ms, max: 28ms, s.d.: 7ms] │
└─────────────────────────────────────────────────────────────┘
```
