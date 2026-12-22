{{/*
One child Application. Sync waves order the stack; the root app waits for
each wave to be Healthy (health check for Applications in helm/values/argocd.yaml):
  0 vault -> (manual: make vault-setup) -> 1 external-secrets, cnpg, prometheus-crds
  -> 2 student-api, postgres (its PodMonitor needs the CRDs from wave 1)
  -> 3 kube-prometheus-stack, loki, alloy, blackbox-exporter
  -> 4 observability-config (Ex 11 alert rules + dashboards)
*/}}
{{- define "apps.application" -}}
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: {{ .name }}
  namespace: argocd
  annotations:
    argocd.argoproj.io/sync-wave: {{ .wave | quote }}
    # Compare against what the API server would store, so defaults added by
    # admission/CRD schemas don't show as drift.
    argocd.argoproj.io/compare-options: ServerSideDiff=true
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: {{ .root.Values.project }}
  source:
    repoURL: {{ .root.Values.repoURL }}
    targetRevision: {{ .root.Values.revision }}
    path: {{ .path }}
    helm:
      releaseName: {{ .name }}
      {{- with .valueFiles }}
      valueFiles:
        {{- toYaml . | nindent 8 }}
      {{- end }}
  destination:
    server: https://kubernetes.default.svc
    namespace: {{ .namespace }}
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
      - ServerSideApply=true
      {{- if .ignoreDifferences }}
      - RespectIgnoreDifferences=true
      {{- end }}
    retry:
      limit: 10
      backoff: {duration: 15s, factor: 2, maxDuration: 5m}
  {{- with .ignoreDifferences }}
  ignoreDifferences:
    {{- toYaml . | nindent 4 }}
  {{- end }}
{{- end -}}
