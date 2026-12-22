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
        helm-verify helm-lint argocd-bootstrap vault-setup argocd-status argocd-ui grafana-ui prometheus-ui alertmanager-ui slack-webhook rules-check dashboards vault-unseal k8s-port-forward postman-k8s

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

# ---------- GitOps: Argo CD (one2n Ex 9) ----------
# Argo CD is the only thing installed with Helm by hand; it then deploys the
# stack from Git (argocd/ -> helm/). Charts are vendored in helm/vendor:
# .tgz + SHA256SUMS, unpacked next to them for Argo CD. ADR-0006, ADR-0007.
K := kubectl --context $(KUBE_CONTEXT)
H := helm --kube-context $(KUBE_CONTEXT)
K8S_LOCAL_PORT ?= 8081
ARGOCD_LOCAL_PORT ?= 8443
ARGOCD_REVISION ?= main

helm-verify: ## Check vendored charts: archives vs SHA256SUMS, unpacked dirs vs archives
	scripts/verify-vendor.sh

helm-lint: ## Lint the student-api chart and the app-of-apps chart
	helm lint helm/student-api
	helm lint argocd/apps

argocd-bootstrap: helm-verify ## Install Argo CD, apply project/repo/root app, set up Vault, wait for the stack
	$(H) upgrade --install argocd helm/vendor/argo-cd-10.20.12.tgz -n argocd --create-namespace \
	  -f helm/values/argocd.yaml --wait --timeout 5m
	$(K) apply -f argocd/bootstrap/project.yaml -f argocd/bootstrap/repository.yaml
	sed 's|main  # REVISION|$(ARGOCD_REVISION)  # REVISION|' argocd/bootstrap/root.yaml | $(K) apply -f -
	$(MAKE) vault-setup
	@# root is briefly Healthy before it has created its children: wait for every
	@# child app in argocd/apps (+ root) to exist, then for all to be Healthy.
	n=$$(( $$(helm template root argocd/apps | grep -c '^kind: Application') + 1 )); \
	  until [ "$$($(K) -n argocd get applications --no-headers 2>/dev/null | wc -l | tr -d ' ')" -ge $$n ]; do sleep 5; done
	$(K) -n argocd wait applications --all --for=jsonpath='{.status.health.status}'=Healthy --timeout=15m
	$(K) -n student-api rollout status deploy/student-api --timeout=300s

# Vault comes up sealed and empty; Argo CD can't unseal it, so sync wave 0
# stays Progressing until this runs. Idempotent.
vault-setup: ## Wait for vault-0, then init (first time) / unseal / configure / seed
	until $(K) -n vault get pod vault-0 >/dev/null 2>&1; do sleep 5; done
	$(K) -n vault wait pod/vault-0 --for=jsonpath='{.status.containerStatuses[0].started}'=true --timeout=300s
	scripts/vault.sh setup

argocd-status: ## Argo CD applications (sync + health), pods with their node
	$(K) -n argocd get applications -o custom-columns='APP:.metadata.name,WAVE:.metadata.annotations.argocd\.argoproj\.io/sync-wave,SYNC:.status.sync.status,HEALTH:.status.health.status,REVISION:.status.sync.revision'
	$(K) get pods -A -o wide | grep -E '^(NAMESPACE|argocd|vault|external-secrets|cnpg-system|student-api|observability) '

grafana-ui: ## Grafana on http://localhost:3000 (admin login from Vault via ESO)
	@printf 'user: '; $(K) -n observability get secret grafana-admin -o jsonpath='{.data.admin-user}' | base64 -d; echo
	@printf 'password: '; $(K) -n observability get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
	$(K) -n observability port-forward svc/kube-prometheus-stack-grafana 3000:80

prometheus-ui: ## Prometheus on http://localhost:9090 (targets: /targets)
	$(K) -n observability port-forward svc/kube-prometheus-stack-prometheus 9090:9090

argocd-ui: ## Argo CD UI on http://localhost:8443 (user admin; prints the initial password)
	@$(K) -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo "  <- admin password"
	$(K) -n argocd port-forward svc/argocd-server $(ARGOCD_LOCAL_PORT):80

rules-check: ## promtool: check the Ex 11 alert rules and run their unit tests
	scripts/check-rules.sh

dashboards: ## Regenerate helm/observability-config/dashboards/*.json from scripts/dashboards.py
	python3 scripts/dashboards.py

slack-webhook: ## Store the Slack webhook for Alertmanager in Vault (prompted, not echoed)
	@printf 'Slack incoming-webhook URL: '; stty -echo; IFS= read -r url; stty echo; echo; \
	  printf '%s\n' "$$url" | scripts/vault.sh slack
	$(K) -n observability annotate externalsecret alertmanager-slack force-sync=$$(date +%s) --overwrite >/dev/null

alertmanager-ui: ## Alertmanager on http://localhost:9093
	$(K) -n observability port-forward svc/kube-prometheus-stack-alertmanager 9093:9093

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