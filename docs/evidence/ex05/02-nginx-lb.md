# Ex 5 / 02: Nginx load-balances both API containers, and fails over

**Proves:** Nginx on the box sends requests to both API containers in turn (round-robin), and keeps answering 200 when one of them is stopped.

Captured 2026-12-15 22:15 IST by Claude, same box and commit as [01-postman.md](01-postman.md). The access log format includes `upstream=$upstream_addr` (`deploy/nginx/nginx.conf`). Container IPs:

```text
/student-api-prod-api-1-1 172.18.0.3
/student-api-prod-api-2-1 172.18.0.4
```

## Both upstreams serve the Postman run
Nginx access log for the 9 requests of the Postman run in 01, alternating between `api-1` (`.3`) and `api-2` (`.4`):
```text
$ docker compose -f deploy/docker-compose.prod.yaml ... logs --no-log-prefix --since <run start> nginx | grep upstream=
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "GET /healthcheck HTTP/1.1" 200 upstream=172.18.0.3:5000 upstream_status=200 rt=0.004 urt=0.004
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "POST /api/v1/students HTTP/1.1" 201 upstream=172.18.0.4:5000 upstream_status=201 rt=0.024 urt=0.024
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "POST /api/v1/students HTTP/1.1" 409 upstream=172.18.0.3:5000 upstream_status=409 rt=0.015 urt=0.015
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "POST /api/v1/students HTTP/1.1" 400 upstream=172.18.0.4:5000 upstream_status=400 rt=0.004 urt=0.003
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.3:5000 upstream_status=200 rt=0.017 urt=0.017
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "GET /api/v1/students/4 HTTP/1.1" 200 upstream=172.18.0.4:5000 upstream_status=200 rt=0.013 urt=0.013
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "PUT /api/v1/students/4 HTTP/1.1" 200 upstream=172.18.0.3:5000 upstream_status=200 rt=0.047 urt=0.048
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "DELETE /api/v1/students/4 HTTP/1.1" 200 upstream=172.18.0.4:5000 upstream_status=200 rt=0.012 urt=0.012
10.0.2.2 [15/Dec/2026:16:46:04 +0000] "GET /api/v1/students/4 HTTP/1.1" 404 upstream=172.18.0.3:5000 upstream_status=404 rt=0.010 urt=0.009

$ ... | grep -o "upstream=[0-9.:]*" | sort | uniq -c
      5 upstream=172.18.0.3:5000
      4 upstream=172.18.0.4:5000
```

## Failover: stop api-1, the API keeps answering
```text
$ docker stop student-api-prod-api-1-1
student-api-prod-api-1-1
$ for i in $(seq 1 6); do curl -s -o /dev/null -w "%{http_code} " http://127.0.0.1:8080/api/v1/students; done
200 200 200 200 200 200 
$ docker compose ... logs --since 30s nginx | grep upstream=   # only the lines after the stop
10.0.2.2 [15/Dec/2026:16:46:20 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.4:5000 upstream_status=200 rt=0.007 urt=0.007
10.0.2.2 [15/Dec/2026:16:46:22 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.3:5000, 172.18.0.4:5000 upstream_status=504, 200 rt=2.009 urt=2.004, 0.005
10.0.2.2 [15/Dec/2026:16:46:22 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.4:5000 upstream_status=200 rt=0.005 urt=0.006
10.0.2.2 [15/Dec/2026:16:46:24 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.3:5000, 172.18.0.4:5000 upstream_status=504, 200 rt=2.019 urt=2.011, 0.008
10.0.2.2 [15/Dec/2026:16:46:24 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.4:5000 upstream_status=200 rt=0.009 urt=0.010
10.0.2.2 [15/Dec/2026:16:46:26 +0000] "GET /api/v1/students HTTP/1.1" 200 upstream=172.18.0.3:5000, 172.18.0.4:5000 upstream_status=504, 200 rt=2.020 urt=2.001, 0.019
$ docker start student-api-prod-api-1-1
student-api-prod-api-1-1
student-api-prod-api-1-1 Up 15 seconds (healthy)
```

**Observation:** failover works but isn't free. A stopped container's IP stops answering instead of refusing, so each request Nginx still sends to `api-1` waits the full `proxy_connect_timeout` (2 s), gets a 504 from that attempt, and is retried on `api-2` (`upstream_status=504, 200`, `rt≈2.0`). Clients saw 200 every time, but 3 of 6 requests took ~2 s. `max_fails=3 fail_timeout=10s` then takes `api-1` out of rotation for 10 s. Shorter connect timeouts or active health checks would cut that; not tuned for Ex 5.
