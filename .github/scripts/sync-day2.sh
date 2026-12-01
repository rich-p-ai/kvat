#!/usr/bin/env bash
# Sync the day-2 catalog Applications on dev, test, and prod.
# The Argo CD password stays in the GitHub Actions secret ARGOCD_PASSWORD.
set -euo pipefail

if [[ -z "${ARGOCD_USERNAME:-}" || -z "${ARGOCD_PASSWORD:-}" ]]; then
  echo "ARGOCD_USERNAME and ARGOCD_PASSWORD must be set on the repository." >&2
  exit 1
fi

argo="https://10.150.120.11/argocd"
body=$(jq -n --arg u "$ARGOCD_USERNAME" --arg p "$ARGOCD_PASSWORD" '{username:$u,password:$p}')
token=$(curl -fsS -k -X POST "${argo}/api/v1/session" \
  -H 'Content-Type: application/json' \
  -d "$body" | jq -er '.token')

sync_one() {
  local name="$1"
  echo "sync ${name}"
  curl -fsS -k -X POST "${argo}/api/v1/applications/${name}/sync" \
    -H "Authorization: Bearer ${token}" \
    -H 'Content-Type: application/json' \
    -d '{"prune":false,"revision":"main","syncOptions":{"items":["ServerSideApply=true","ApplyOutOfSyncOnly=true","CreateNamespace=false"]}}' \
    >/dev/null
  local phase=""
  local i
  for i in $(seq 1 60); do
    phase=$(curl -fsS -k "${argo}/api/v1/applications/${name}" \
      -H "Authorization: Bearer ${token}" | jq -r '.status.operationState.phase // ""')
    if [[ "$phase" != "Running" && "$phase" != "Terminating" && -n "$phase" ]]; then
      break
    fi
    sleep 2
  done
  local sync health
  sync=$(curl -fsS -k "${argo}/api/v1/applications/${name}" \
    -H "Authorization: Bearer ${token}" | jq -r '.status.sync.status')
  health=$(curl -fsS -k "${argo}/api/v1/applications/${name}" \
    -H "Authorization: Bearer ${token}" | jq -r '.status.health.status')
  echo "${name} phase=${phase} sync=${sync} health=${health}"
  if [[ "$phase" != "Succeeded" || "$sync" != "Synced" ]]; then
    exit 1
  fi
}

sync_one kvat-nkp-app-of-apps
# The ApplicationSet appears after the root sync. Give the controller a moment.
sleep 5
sync_one sup-k8s-dkc01-day2-catalog
sync_one sup-k8s-tkc01-day2-catalog
sync_one sup-k8s-pkc01-day2-catalog
