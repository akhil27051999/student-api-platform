#!/usr/bin/env bash
# one2n Ex 7: initialise, unseal and configure the in-cluster Vault.
#
#   scripts/vault.sh init        # first time only: 1 key share, saved to .vault/init.json
#   scripts/vault.sh unseal      # after every Vault pod restart
#   scripts/vault.sh configure   # KV v2, read policy, Kubernetes auth + role for ESO
#   scripts/vault.sh seed        # DB credentials, Grafana admin login, Slack placeholder (once each)
#   scripts/vault.sh slack       # store the real Slack webhook URL, read from stdin (Ex 11)
#   scripts/vault.sh setup       # all of the above, each step skipped if already done
#   scripts/vault.sh status
#
# .vault/init.json holds the unseal key and root token. It is git-ignored and
# local to this machine: fine for a laptop cluster, not for real production
# (use auto-unseal with a cloud KMS there; ADR-0005).
# Secrets reach Vault over stdin, never as command-line arguments.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export KUBECONFIG="$REPO_ROOT/.kube/config"
CONTEXT="${CONTEXT:-student-api}"
INIT_FILE="$REPO_ROOT/.vault/init.json"

APP_NS=student-api
ESO_SA=student-api-secrets          # service account ESO authenticates as
VAULT_ROLE=student-api
VAULT_POLICY=student-api-read
# ESO must request service-account tokens with this audience (SecretStore in helm/student-api/templates/secrets.yaml).
DB_SECRET_PATH=secret/student-api/db
# Ex 10: Grafana's admin login, read by ESO in the observability namespace with
# its own role and policy (nothing there can read the DB credentials).
OBS_NS=observability
OBS_SA=observability-secrets
OBS_ROLE=observability
OBS_POLICY=observability-read
GRAFANA_SECRET_PATH=secret/observability/grafana
# Ex 11: Alertmanager's Slack incoming-webhook URL (same role/policy).
SLACK_SECRET_PATH=secret/observability/alertmanager
SLACK_PLACEHOLDER=https://hooks.slack.com/services/PLACEHOLDER/RUN/make-slack-webhook

log() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
kc()  { kubectl --context "$CONTEXT" -n vault "$@"; }

# vault <args>: run the vault CLI in the pod without a token.
vault_cli() { kc exec -i vault-0 -c vault -- vault "$@"; }

# vault_auth <args>: run with the root token, passed on stdin's first line.
# Anything after the first line is still available to the command as stdin.
vault_auth() {
  local token
  token=$(jq -r .root_token "$INIT_FILE")
  { printf '%s\n' "$token"; cat; } |
    kc exec -i vault-0 -c vault -- sh -c 'read -r VAULT_TOKEN; export VAULT_TOKEN; exec vault "$@"' vault "$@"
}

status_json() { vault_cli status -format=json 2>/dev/null || true; }
is_initialized() { [ "$(status_json | jq -r .initialized)" = true ]; }
is_sealed()      { [ "$(status_json | jq -r .sealed)" != false ]; }

require() {
  local t
  for t in kubectl jq; do command -v "$t" >/dev/null 2>&1 || die "$t not found"; done
  kc get pod vault-0 >/dev/null 2>&1 || die "vault-0 not found: bootstrap Argo CD first (make argocd-bootstrap)"
  kc wait --for=jsonpath='{.status.phase}'=Running pod/vault-0 --timeout=120s >/dev/null
}

init() {
  if is_initialized; then log "init: already initialised"; return; fi
  [ ! -s "$INIT_FILE" ] || die "$INIT_FILE exists but Vault is not initialised: move it aside first"
  log "init: 1 key share / threshold 1 -> $INIT_FILE"
  mkdir -p "$(dirname "$INIT_FILE")"
  # Write to a temp file and move it into place only on success, so a failed
  # init never leaves an empty or partial key file behind.
  ( umask 077
    vault_cli operator init -key-shares=1 -key-threshold=1 -format=json > "$INIT_FILE.tmp"
    jq -e '.root_token and .unseal_keys_b64[0]' "$INIT_FILE.tmp" >/dev/null
    mv "$INIT_FILE.tmp" "$INIT_FILE" ) || { rm -f "$INIT_FILE.tmp"; die "init failed"; }
}

unseal() {
  [ -s "$INIT_FILE" ] || die "no $INIT_FILE: run init first (or restore it)"
  if ! is_sealed; then log "unseal: already unsealed"; return; fi
  log "unseal"
  jq -r '.unseal_keys_b64[0]' "$INIT_FILE" | vault_cli write -format=json sys/unseal key=- | jq -c '.data | {sealed, progress}'
  kc wait --for=condition=Ready pod/vault-0 --timeout=60s >/dev/null
}

configure() {
  log "configure: KV v2 at secret/"
  if vault_auth secrets list -format=json </dev/null | jq -e 'has("secret/")' >/dev/null; then
    log "  already enabled"
  else
    vault_auth secrets enable -path=secret kv-v2 </dev/null
  fi

  log "configure: policy $VAULT_POLICY (read secret/student-api/*)"
  vault_auth policy write "$VAULT_POLICY" - <<'EOF'
path "secret/data/student-api/*" {
  capabilities = ["read"]
}
EOF

  log "configure: Kubernetes auth"
  if vault_auth auth list -format=json </dev/null | jq -e 'has("kubernetes/")' >/dev/null; then
    log "  already enabled"
  else
    vault_auth auth enable kubernetes </dev/null
  fi
  # In-cluster: Vault reviews tokens with its own service account (vault-tokenreview binding).
  vault_auth write auth/kubernetes/config kubernetes_host=https://kubernetes.default.svc:443 </dev/null

  log "configure: role $VAULT_ROLE -> SA $APP_NS/$ESO_SA, policy $VAULT_POLICY"
  vault_auth write "auth/kubernetes/role/$VAULT_ROLE" \
    bound_service_account_names="$ESO_SA" \
    bound_service_account_namespaces="$APP_NS" \
    policies="$VAULT_POLICY" \
    audience=vault \
    ttl=1h </dev/null

  log "configure: policy $OBS_POLICY (read secret/observability/*)"
  vault_auth policy write "$OBS_POLICY" - <<'EOF'
path "secret/data/observability/*" {
  capabilities = ["read"]
}
EOF
  log "configure: role $OBS_ROLE -> SA $OBS_NS/$OBS_SA, policy $OBS_POLICY"
  vault_auth write "auth/kubernetes/role/$OBS_ROLE" \
    bound_service_account_names="$OBS_SA" \
    bound_service_account_namespaces="$OBS_NS" \
    policies="$OBS_POLICY" \
    audience=vault \
    ttl=1h </dev/null
}

seed() {
  if vault_auth kv get -format=json "$DB_SECRET_PATH" </dev/null >/dev/null 2>&1; then
    log "seed: $DB_SECRET_PATH exists, leaving it (no rotation)"
    return
  fi
  log "seed: generating DB credentials at $DB_SECRET_PATH"
  openssl rand -base64 24 | tr -d '/+=\n' |
    vault_auth kv put "$DB_SECRET_PATH" \
      POSTGRES_USER=student_user \
      POSTGRES_DB=student_postgres_db \
      POSTGRES_PASSWORD=- >/dev/null
}

seed_grafana() {
  if vault_auth kv get -format=json "$GRAFANA_SECRET_PATH" </dev/null >/dev/null 2>&1; then
    log "seed: $GRAFANA_SECRET_PATH exists, leaving it (no rotation)"
    return
  fi
  log "seed: generating Grafana admin login at $GRAFANA_SECRET_PATH"
  openssl rand -base64 24 | tr -d '/+=\n' |
    vault_auth kv put "$GRAFANA_SECRET_PATH" admin-user=admin admin-password=- >/dev/null
}

# A placeholder, so Alertmanager starts on a fresh cluster (its pod mounts the
# Secret). Notifications fail until `make slack-webhook` stores the real URL.
seed_slack() {
  if vault_auth kv get -format=json "$SLACK_SECRET_PATH" </dev/null >/dev/null 2>&1; then
    log "seed: $SLACK_SECRET_PATH exists, leaving it"
    return
  fi
  log "seed: placeholder Slack webhook at $SLACK_SECRET_PATH (run: make slack-webhook)"
  printf '%s' "$SLACK_PLACEHOLDER" | vault_auth kv put "$SLACK_SECRET_PATH" webhook-url=- >/dev/null
}

# The URL is read from stdin and passed to Vault on stdin: it never appears in
# argv, shell history or this script's output.
store_slack() {
  local url
  IFS= read -r url || true
  case "$url" in
    https://hooks.slack.com/services/*) ;;
    *) die "expected an https://hooks.slack.com/services/... URL on stdin" ;;
  esac
  printf '%s' "$url" | vault_auth kv put "$SLACK_SECRET_PATH" webhook-url=- >/dev/null
  log "stored Slack webhook at $SLACK_SECRET_PATH; ESO syncs it within 1 minute"
}

status() {
  status_json | jq '{initialized, sealed, version, storage_type}'
}

main() {
  case "${1:-}" in
    init)      require; init ;;
    unseal)    require; unseal ;;
    configure) require; configure ;;
    seed)      require; seed; seed_grafana; seed_slack ;;
    setup)     require; init; unseal; configure; seed; seed_grafana; seed_slack; status ;;
    slack)     require; store_slack ;;
    status)    require; status ;;
    *)         echo "usage: $0 init|unseal|configure|seed|setup|slack|status" >&2; exit 2 ;;
  esac
}

main "$@"
