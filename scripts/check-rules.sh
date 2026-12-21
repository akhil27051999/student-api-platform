#!/usr/bin/env bash
# Ex 11: render the PrometheusRule from helm/observability-config, then run
# promtool on it: syntax (check rules) and behaviour (test rules: each alert
# fires on a fault and stays quiet without one, helm/observability-config/tests/).
# promtool runs in the same Prometheus image version as the cluster.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${PROMTOOL_IMAGE:-quay.io/prometheus/prometheus:v3.17.0}"
# Scratch dir inside the repo (git-ignored): Colima only shares $HOME with
# containers, not $TMPDIR. Overwritten each run.
OUT="$REPO_ROOT/.tmp/rules"
mkdir -p "$OUT"

# PrometheusRule -> plain rules file: keep what is under `spec:`, one indent less.
helm template oc "$REPO_ROOT/helm/observability-config" --show-only templates/rules.yaml |
  sed -n '/^spec:/,$p' | sed '1d; s/^  //' > "$OUT/rules.yaml"
cp "$REPO_ROOT"/helm/observability-config/tests/*.yaml "$OUT/"

run() { docker run --rm -v "$OUT:/w:ro" -w /w --entrypoint promtool "$IMAGE" "$@"; }
run check rules rules.yaml
run test rules $(cd "$OUT" && ls *_test.yaml)
