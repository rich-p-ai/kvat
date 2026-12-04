#!/usr/bin/env bash
# Render every package Argo CD applies. A non-zero kustomize build fails the pipeline.
set -euo pipefail

packages=(
  argocd
  overlays/dev
  overlays/test
  overlays/prod
  overlays/dev/ingress
  overlays/test/ingress
  overlays/prod/ingress
  bases/identity
  bases/secrets
  bases/day2/cohesity
  bases/day2/catalog
  apps/hello
)

for package in "${packages[@]}"; do
  echo "== ${package} =="
  kustomize build "${package}" >/dev/null
done
