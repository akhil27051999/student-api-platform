# v1 baseline 01: image size and HIGH/CRITICAL CVEs

**Proves:** the v1 production image `akhilthyadi/flask-app:d592f0d` is 49.6 MB compressed and has 171 HIGH findings (0 CRITICAL). Its filesystem also contains a stray Python 3.14 virtualenv.

Captured 2026-12-06 03:58 IST, from session log `2026-12-06.log.`.

## Identity (pin by digest; tags can be re-pushed)
```text
$ docker image ls akhilthyadi/flask-app:d592f0d
IMAGE                           ID             DISK USAGE   CONTENT SIZE
akhilthyadi/flask-app:d592f0d   b1980c91083e        223MB         49.6MB

$ docker image inspect akhilthyadi/flask-app:d592f0d --format '{{index .RepoDigests 0}} {{.Size}}'
akhilthyadi/flask-app@sha256:b1980c91083e9637afe1eef4a768bfbd14c254b47b89bf12de1325700e2c6174 49647617
```
Base OS detected by Trivy: Alpine 3.23.4 (43 OS packages).

## Scanner version (CVE counts change as the DB updates)
```text
$ trivy --version
Version: 0.77.0
Vulnerability DB:
  Version: 2
  UpdatedAt: 2026-12-05 19:07:50.970129189 +0000 UTC
```

## Scan
`trivy image --severity HIGH,CRITICAL akhilthyadi/flask-app:d592f0d`. Only the targets with findings are shown; all other targets reported 0.
```text
Target                                                                    Type        Vulns
akhilthyadi/flask-app:d592f0d (alpine 3.23.4)                             alpine      164
api/app/venv/lib/python3.14/site-packages/mako-1.3.10.dist-info/METADATA  python-pkg  2
root/.local/lib/python3.10/site-packages/mako-1.3.10.dist-info/METADATA   python-pkg  2
usr/local/lib/python3.10/site-packages/setuptools/_vendor/jaraco.context-5.3.0...  python-pkg  1
usr/local/lib/python3.10/site-packages/setuptools/_vendor/wheel-0.45.1...          python-pkg  1
usr/local/lib/python3.10/site-packages/wheel-0.45.1.dist-info/METADATA    python-pkg  1

akhilthyadi/flask-app:d592f0d (alpine 3.23.4)
Total: 164 (HIGH: 164, CRITICAL: 0)

Python (python-pkg)
Total: 7 (HIGH: 7, CRITICAL: 0)
```
Python findings: Mako 1.3.10 CVE-2026-41205 and CVE-2026-44307 (one copy in the venv, one in `/root/.local`); jaraco.context 5.3.0 CVE-2026-23949; wheel 0.45.1 CVE-2026-24049 (two copies).

## Observations
- Most of the OS findings are in `postgresql18-client` and `libpq` (about 63 rows each in the table), then `krb5-libs`. Every OS row has status `fixed`, meaning a patched package version exists.
- The image holds **two Python dependency trees**: `/root/.local/lib/python3.10` (the `pip --user` install the runtime uses) and `api/app/venv/lib/python3.14`, a local virtualenv. Python 3.14 doesn't match the image's 3.10, so the runtime can't use it. *Hypothesis, to confirm against v1's Dockerfile and `.dockerignore`:* `COPY .` copied a developer venv into the image.
