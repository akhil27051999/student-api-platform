VENV    := venv
PY      := $(VENV)/bin/python
PIP     := $(VENV)/bin/pip
VERSION := 1.0.0
GIT_SHA := $(shell git rev-parse --short=7 HEAD 2>/dev/null || echo unknown)
COMPOSE := VERSION=$(VERSION) GIT_SHA=$(GIT_SHA) docker compose
REGISTRY   ?= ghcr.io
IMAGE      := student-api:$(VERSION)
IMAGE_REPO := $(REGISTRY)/akhil27051999/student-api
HADOLINT   := hadolint/hadolint:v2.15.1

.PHONY: help install test lint clean build db-start db-migrate run stop down logs ps docker-login push docker-logout \
        vm-up vm-provision vm-ssh vm-halt vm-destroy deploy prod-up prod-ps prod-logs prod-stop prod-down postman-prod \
        cluster-up cluster-status cluster-stop cluster-delete kubectl \
        helm-verify helm-deploy helm-status helm-lint vault-unseal k8s-port-forward postman-k8s

help: ## List targets
	@grep -E '^[a-z0-9.-]+:.*## ' Makefile | awk -F':.*## ' '{printf "%-14s %s\n", $$1, $$2}'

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

# ---------- production box (one2n Ex 5) ----------
# vm-* and deploy run on the Mac; prod-* run on the box (from /srv/student-api).
PROD_ENV     ?= /etc/student-api/prod.env
PROD_COMPOSE := ENV_FILE=$(PROD_ENV) docker compose -f deploy/docker-compose.prod.yaml --env-file $(PROD_ENV)
VAGRANT      := cd vagrant && vagrant

vm-up: ## [Mac] Create/boot the box (provisions on first run)
	$(VAGRANT) up --provider=utm

vm-provision: ## [Mac] Re-run vagrant/provision.sh on the box
	$(VAGRANT) provision

vm-ssh: ## [Mac] Shell on the box
	$(VAGRANT) ssh

vm-halt: ## [Mac] Shut the box down, keep it
	$(VAGRANT) halt

vm-destroy: ## [Mac] Delete the box and its disk
	$(VAGRANT) destroy -f

deploy: ## [Mac] Deploy/update the prod stack on the box
	$(VAGRANT) ssh -c 'cd /srv/student-api && make prod-up'

prod-up: ## [box] Pull images, migrate, start 2 APIs + Nginx on :8080
	@test -r $(PROD_ENV) || { echo "missing $(PROD_ENV): create it from deploy/.env.prod.example (root:docker 0640)"; exit 1; }
	$(PROD_COMPOSE) pull --quiet
	$(PROD_COMPOSE) up -d --wait --remove-orphans
	@curl -sf localhost:8080/healthcheck >/dev/null && echo "prod ready: http://localhost:8080"

prod-ps: ## [box] Show prod stack status
	$(PROD_COMPOSE) ps -a

prod-logs: ## [box] Follow Nginx logs (shows which API served each request)
	$(PROD_COMPOSE) logs -f nginx

prod-stop: ## [box] Stop the prod stack, keep the data
	$(PROD_COMPOSE) stop

prod-down: ## [box] Remove the prod stack AND the DB volume
	$(PROD_COMPOSE) down -v

postman-prod: ## [Mac] Run the Postman collection against the box on :8080
	npx newman run postman/student-api.postman_collection.json --env-var baseUrl=http://127.0.0.1:8080 --color off

# ---------- Kubernetes cluster (one2n Ex 6) ----------
# Project-local kubeconfig: never touches ~/.kube/config or its current context.
export KUBECONFIG := $(CURDIR)/.kube/config
KUBE_CONTEXT := student-api

cluster-up: ## 3-node Minikube (Docker driver, Calico), nodes labelled type=...
	scripts/cluster.sh up

cluster-status: ## Nodes with their type= labels
	scripts/cluster.sh status

cluster-stop: ## Stop the cluster, keep state
	scripts/cluster.sh stop

cluster-delete: ## Delete the cluster
	scripts/cluster.sh delete

kubectl: ## kubectl against this project's cluster only: make kubectl ARGS="get pods -A"
	kubectl --context $(KUBE_CONTEXT) $(ARGS)

# ---------- Helm releases (one2n Ex 8) ----------
# Charts are vendored in helm/vendor (checksums in SHA256SUMS): no helm repo
# add, no network fetch at deploy time. Release order matters; see ADR-0006.
K := kubectl --context $(KUBE_CONTEXT)
H := helm --kube-context $(KUBE_CONTEXT)
K8S_LOCAL_PORT ?= 8081

helm-verify: ## Check vendored chart archives against helm/vendor/SHA256SUMS
	cd helm/vendor && shasum -a 256 -c SHA256SUMS

helm-deploy: helm-verify ## Install/upgrade all releases in order: Vault (+setup), ESO, CNPG, app, Postgres
	$(H) upgrade --install vault helm/vendor/vault-0.35.0.tgz -n vault --create-namespace -f helm/values/vault.yaml
	$(K) -n vault wait pod/vault-0 --for=jsonpath='{.status.containerStatuses[0].started}'=true --timeout=180s
	scripts/vault.sh setup
	$(H) upgrade --install external-secrets helm/vendor/external-secrets-2.15.0.tgz -n external-secrets --create-namespace \
	  -f helm/values/external-secrets.yaml --wait --timeout 5m
	$(H) upgrade --install cnpg helm/vendor/cloudnative-pg-0.30.0.tgz -n cnpg-system --create-namespace \
	  -f helm/values/cnpg-operator.yaml --wait --timeout 5m
	# App before Postgres: its ExternalSecret creates the Secret CNPG's initdb needs.
	# No --wait: the pods sit in wait-for-db until Postgres is up.
	$(H) upgrade --install student-api helm/student-api -n student-api --create-namespace
	$(K) -n student-api wait externalsecret/student-api-db --for=condition=Ready --timeout=120s
	$(H) upgrade --install postgres helm/vendor/cluster-0.9.0.tgz -n student-api -f helm/values/postgres.yaml
	$(K) -n student-api wait cluster.postgresql.cnpg.io/postgres-cluster --for=condition=Ready --timeout=300s
	$(K) -n student-api rollout status deploy/student-api --timeout=300s

helm-status: ## Releases, pods with their node, ESO sync and Postgres cluster state
	$(H) list -A
	$(K) get pods -n student-api -o wide
	$(K) get pods -n vault -o wide
	$(K) get pods -n external-secrets -o wide
	$(K) get pods -n cnpg-system -o wide
	$(K) -n student-api get secretstore,externalsecret,cluster

helm-lint: ## Lint the student-api chart
	helm lint helm/student-api

vault-unseal: ## Unseal Vault after its pod restarts (keys in .vault/init.json)
	scripts/vault.sh unseal

k8s-port-forward: ## Forward localhost:8081 to the student-api Service (Ctrl+C to stop)
	$(K) -n student-api port-forward svc/student-api $(K8S_LOCAL_PORT):80

postman-k8s: ## Run the Postman collection against the cluster (port-forward in the background)
	@$(K) -n student-api port-forward svc/student-api $(K8S_LOCAL_PORT):80 >/dev/null 2>&1 & pf=$$!; \
	  trap "kill $$pf" EXIT; \
	  until curl -sf localhost:$(K8S_LOCAL_PORT)/healthcheck >/dev/null; do sleep 1; done; \
	  npx newman run postman/student-api.postman_collection.json --env-var baseUrl=http://127.0.0.1:$(K8S_LOCAL_PORT) --color off

# ---------- CI ----------
lint: install ## Lint Python (ruff) and Dockerfile (hadolint)
	$(VENV)/bin/ruff check app tests migrations
	docker run --rm -i $(HADOLINT) < Dockerfile

docker-login: ## Log in to the registry (needs REGISTRY_USER, REGISTRY_TOKEN)
	@test -n "$$REGISTRY_USER" && test -n "$$REGISTRY_TOKEN" || { echo "set REGISTRY_USER and REGISTRY_TOKEN"; exit 1; }
	@echo "$$REGISTRY_TOKEN" | docker login $(REGISTRY) -u "$$REGISTRY_USER" --password-stdin

# Two tags per push: VERSION (moves with every main build) and sha-<commit>
# (never moves; pin this one in deployments). Refuses a dirty tree, because
# the sha tag would then name a commit the image wasn't built from.
push: build ## Push student-api as :VERSION and :sha-<commit> to the registry
	@git diff --quiet HEAD -- || { echo "refusing to push: uncommitted changes to tracked files"; exit 1; }
	docker tag $(IMAGE) $(IMAGE_REPO):$(VERSION)
	docker tag $(IMAGE) $(IMAGE_REPO):sha-$(GIT_SHA)
	docker push $(IMAGE_REPO):$(VERSION)
	docker push $(IMAGE_REPO):sha-$(GIT_SHA)
	@echo "pushed $(IMAGE_REPO):$(VERSION) and $(IMAGE_REPO):sha-$(GIT_SHA)"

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