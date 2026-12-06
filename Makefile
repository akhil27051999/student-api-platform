VENV    := venv
PY      := $(VENV)/bin/python
PIP     := $(VENV)/bin/pip
VERSION := 1.0.0
COMPOSE := VERSION=$(VERSION) docker compose
REGISTRY   ?= ghcr.io
IMAGE      := student-api:$(VERSION)
IMAGE_REPO := $(REGISTRY)/akhil27051999/student-api
HADOLINT   := hadolint/hadolint:v2.15.1

.PHONY: help install test lint clean build db-start db-migrate run stop down logs ps docker-login push docker-logout

help: ## List targets
	@grep -E '^[a-z.-]+:.*## ' Makefile | awk -F':.*## ' '{printf "%-14s %s\n", $$1, $$2}'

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

# ---------- CI ----------
lint: install ## Lint Python (ruff) and Dockerfile (hadolint)
	$(VENV)/bin/ruff check app tests migrations
	docker run --rm -i $(HADOLINT) < Dockerfile

docker-login: ## Log in to the registry (needs REGISTRY_USER, REGISTRY_TOKEN)
	@test -n "$$REGISTRY_USER" && test -n "$$REGISTRY_TOKEN" || { echo "set REGISTRY_USER and REGISTRY_TOKEN"; exit 1; }
	@echo "$$REGISTRY_TOKEN" | docker login $(REGISTRY) -u "$$REGISTRY_USER" --password-stdin

push: build ## Tag and push student-api:VERSION to the registry
	docker tag $(IMAGE) $(IMAGE_REPO):$(VERSION)
	docker push $(IMAGE_REPO):$(VERSION)

docker-logout: ## Remove registry credentials from this machine
	docker logout $(REGISTRY)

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