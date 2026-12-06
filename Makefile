VENV := venv
PY   := $(VENV)/bin/python
PIP  := $(VENV)/bin/pip
PORT ?= 5001
DB_CONTAINER := student_postgres_container

.PHONY: help install db-up db-down migrate run test clean

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' Makefile | awk -F':.*## ' '{printf "%-10s %s\n", $$1, $$2}'

$(VENV)/bin/activate: requirements.txt requirements-dev.txt
	python3 -m venv $(VENV)
	$(PIP) install -r requirements-dev.txt
	touch $@

install: $(VENV)/bin/activate ## Create venv and install deps

db-up: ## Start local Postgres and wait until it accepts TCP
	docker start $(DB_CONTAINER) 2>/dev/null || docker run -d --name $(DB_CONTAINER) --env-file .env -p 5432:5432 postgres:18-alpine
	until docker exec $(DB_CONTAINER) pg_isready -h 127.0.0.1 -q; do sleep 1; done

migrate: install db-up ## Apply DB migrations
	$(VENV)/bin/flask --app app db upgrade

run: migrate ## Run the API on localhost:5001
	$(VENV)/bin/flask --app app run -p $(PORT)

test: install ## Run unit tests
	$(PY) -m pytest tests/unit -q

db-down: ## Remove local Postgres AND its data
	docker rm -f -v $(DB_CONTAINER)

clean: ## Remove venv and caches
	rm -rf $(VENV) .pytest_cache
	find . -name __pycache__ -type d -prune -exec rm -rf {} +