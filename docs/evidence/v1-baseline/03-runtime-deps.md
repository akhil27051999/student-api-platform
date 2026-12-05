# v1 baseline 03: test dependencies in the runtime image

**Proves:** the v1 production image ships pytest and its plugins.

Captured 2026-12-06 03:58 IST, from session log `2026-12-06.log.`.

```text
$ docker run --rm --entrypoint pip akhilthyadi/flask-app:d592f0d list
Package                   Version
------------------------- -------
alembic                   1.16.4
blinker                   1.9.0
click                     8.2.1
exceptiongroup            1.3.1
Flask                     3.1.1
Flask-Migrate             4.1.0
Flask-SQLAlchemy          3.1.1
greenlet                  3.2.4
gunicorn                  23.0.0
iniconfig                 2.1.0
itsdangerous              2.2.0
Jinja2                    3.1.6
Mako                      1.3.10
MarkupSafe                3.0.2
packaging                 25.0
pip                       23.0.1
pluggy                    1.6.0
prometheus_client         0.25.0
prometheus_flask_exporter 0.23.1
psycopg2-binary           2.9.10
Pygments                  2.19.2
pytest                    8.4.1
pytest-dotenv             0.5.2
pytest-flask              1.3.0
python-dotenv             1.1.1
setuptools                79.0.1
SQLAlchemy                2.0.43
tomli                     2.4.1
typing_extensions         4.14.1
Werkzeug                  3.1.3
wheel                     0.45.1
```

- Test-only packages in the runtime: `pytest`, `pytest-dotenv`, `pytest-flask`, plus their dependencies `iniconfig`, `pluggy` and `Pygments`. Pygments is a pytest 8.4 dependency; check whether anything else needs it before calling it test-only.
- `pip list` (run as root) shows the `/root/.local` packages: Trivy found the same pytest 8.4.1 under `root/.local/lib/python3.10/site-packages/`. A second copy of pytest also exists in the stray venv (`api/app/venv/.../pytest-8.4.1.dist-info`); see 01-image.md.
