VENV    := venv
PY      := $(VENV)/bin/python
PIP     := $(VENV)/bin/pip
VERSION := 1.0.0
COMPOSE := VERSION=$(VERSION) docker compose

.PHONY: help install test clean build db-start db-migrate run stop down logs ps

help: ## List targets
	@grep -E '^[a-z.-]+:.*## ' Makefile | awk -F':.*## ' '{printf "%-12s %s\n", $$1, $$2}'

# ---------- one-click stack (docker compose) ----------
.env:
	cp .env.example .env
	@echo ".env created from .env.example"

build: .env ## Build the API image student-api:VERSION
	$(COMPOSE) build api

db-start: .env ## Start Postgres and wait until healthy
	$(COMPOSE) up -d --wait db

db-migrate: db-start build ## Apply DB migrations in a one-shot container
	$(COMPOSE) run --rm migrate

run: db-migrate ## DB -> migrations -> API on http://localhost:5001
	$(COMPOSE) up -d api
	@until curl -sf localhost:5001/healthcheck >/dev/null; do sleep 1; done
	@echo "API ready: http://localhost:5001"

ps: ## Show stack status
	$(COMPOSE) ps -a

logs: ## Follow API logs
	$(COMPOSE) logs -f api

stop: ## Stop the stack, keep the data
	$(COMPOSE) stop

down: ## Remove the stack AND the DB volume
	$(COMPOSE) down -v

# ---------- local dev (venv) ----------
$(VENV)/bin/activate: requirements.txt requirements-dev.txt
	python3 -m venv $(VENV)
	$(PIP) install -r requirements-dev.txt
	touch $@

install: $(VENV)/bin/activate ## Create venv and install dev deps

test: install ## Run unit tests
	$(PY) -m pytest tests/unit -q

clean: ## Remove venv and caches
	rm -rf $(VENV) .pytest_cache
	find . -name __pycache__ -type d -prune -exec rm -rf {} +