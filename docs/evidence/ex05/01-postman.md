# Ex 5 / 01: Postman collection green against the production box on :8080

**Proves:** the committed Postman collection runs end to end against the Vagrant box through Nginx on port 8080: 9 requests, 12 assertions, 0 failures. Every endpoint returns its expected status (200/201 on the happy path; the collection's negative tests expect 400/404/409 and get them).

Captured 2026-12-15 22:15 IST by Claude (run on Akhil's machine at his request). Branch `feat/ex05-vagrant` @ `76c8968`. Box: UTM VM `student-api-prod` (Ubuntu 24.04.5, arm64, 3 GiB, 2 vCPU) from `vagrant/Vagrantfile`, provisioned by `vagrant/provision.sh`. Stack: `deploy/docker-compose.prod.yaml`, deployed with `make deploy`. Requests go Mac `127.0.0.1:8080` → Vagrant port forward → Nginx → `api-1`/`api-2`.

## Stack on the box
```text
$ make prod-ps   # on the box, via make vm-ssh
ENV_FILE=/etc/student-api/prod.env docker compose -f deploy/docker-compose.prod.yaml --env-file /etc/student-api/prod.env ps -a
NAME                         IMAGE                                     COMMAND                  SERVICE   CREATED              STATUS                        PORTS
student-api-prod-api-1-1     ghcr.io/akhil27051999/student-api:1.0.0   "gunicorn --bind 0.0…"   api-1     About a minute ago   Up About a minute (healthy)   5000/tcp
student-api-prod-api-2-1     ghcr.io/akhil27051999/student-api:1.0.0   "gunicorn --bind 0.0…"   api-2     About a minute ago   Up About a minute (healthy)   5000/tcp
student-api-prod-db-1        postgres:18-alpine                        "docker-entrypoint.s…"   db        About a minute ago   Up About a minute (healthy)   5432/tcp
student-api-prod-migrate-1   ghcr.io/akhil27051999/student-api:1.0.0   "flask --app app db …"   migrate   About a minute ago   Exited (0) 26 seconds ago     
student-api-prod-nginx-1     nginx:1.30-alpine                         "/docker-entrypoint.…"   nginx     About a minute ago   Up About a minute (healthy)   80/tcp, 0.0.0.0:8080->8080/tcp, [::]:8080->8080/tcp

$ docker --version; docker compose version; grep PRETTY /etc/os-release; ls -l /etc/student-api/prod.env
Docker version 29.1.3, build 29.1.3-0ubuntu3~24.04.2
Docker Compose version 2.40.3+ds1-0ubuntu1~24.04.1
PRETTY_NAME="Ubuntu 24.04.5 LTS"
-rw-r----- 1 root docker 346 Dec 15 16:43 /etc/student-api/prod.env
```
The secrets file is only on the box (`/etc/student-api/prod.env`, `root:docker 0640`), never in the repo or the synced folder ([ADR-0003](../../adr/0003-production-box-deploy.md)).

## Postman run from the Mac
```text
$ make postman-prod
npx newman run postman/student-api.postman_collection.json --env-var baseUrl=http://127.0.0.1:8080 --color off
newman

Student API

→ getHealth
  GET http://127.0.0.1:8080/healthcheck [200 OK, 163B, 31ms]
  ✓  status 200

→ createStudent
  POST http://127.0.0.1:8080/api/v1/students [201 CREATED, 201B, 27ms]
  ✓  status 201

→ createStudent duplicate email -> 409
  POST http://127.0.0.1:8080/api/v1/students [409 CONFLICT, 186B, 18ms]
  ✓  status 409
  ✓  JSON body

→ createStudent bad gpa -> 400
  POST http://127.0.0.1:8080/api/v1/students [400 BAD REQUEST, 238B, 5ms]
  ✓  status 400
  ✓  JSON body

→ listStudents
  GET http://127.0.0.1:8080/api/v1/students [200 OK, 324B, 20ms]
  ✓  status 200

→ getStudent
  GET http://127.0.0.1:8080/api/v1/students/4 [200 OK, 242B, 15ms]
  ✓  status 200

→ updateStudent
  PUT http://127.0.0.1:8080/api/v1/students/4 [200 OK, 191B, 49ms]
  ✓  status 200

→ deleteStudent
  DELETE http://127.0.0.1:8080/api/v1/students/4 [200 OK, 191B, 14ms]
  ✓  status 200

→ getStudent after delete -> 404
  GET http://127.0.0.1:8080/api/v1/students/4 [404 NOT FOUND, 176B, 12ms]
  ✓  status 404
  ✓  JSON body

┌─────────────────────────┬──────────────────┬──────────────────┐
│                         │         executed │           failed │
├─────────────────────────┼──────────────────┼──────────────────┤
│              iterations │                1 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│                requests │                9 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│            test-scripts │                9 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│      prerequest-scripts │                1 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│              assertions │               12 │                0 │
├─────────────────────────┴──────────────────┴──────────────────┤
│ total run duration: 311ms                                     │
├───────────────────────────────────────────────────────────────┤
│ total data received: 561B (approx)                            │
├───────────────────────────────────────────────────────────────┤
│ average response time: 21ms [min: 5ms, max: 49ms, s.d.: 12ms] │
└───────────────────────────────────────────────────────────────┘
```
