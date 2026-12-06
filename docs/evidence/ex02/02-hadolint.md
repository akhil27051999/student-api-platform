# Ex 2 / 02: hadolint clean

**Proves:** the Dockerfile passes hadolint's default rules with no findings.

Captured 2026-12-06 18:41 IST by Claude (run on Akhil's machine at his request), from branch `feat/ex02-container` @ `4fa6bfe`. Image `student-api:1.0.0`, id `sha256:8ba0941c4102…`. Docker via Colima. v1 numbers from [v1-baseline/](../v1-baseline/).

```text
$ docker run --rm -i hadolint/hadolint < Dockerfile
(exit code: 0, no output = no findings)
```
