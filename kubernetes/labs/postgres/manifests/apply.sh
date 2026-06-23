#!/bin/sh
set -eu

NAMESPACE=labs-postgres
SCRIPTS="$(dirname "$0")/../scripts/init"

echo "=== Criando ConfigMap com scripts de init ==="
kubectl create configmap marketplace-init-scripts \
  -n "$NAMESPACE" \
  --from-file="$SCRIPTS" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "=== Aplicando Job ==="
kubectl delete job marketplace-init -n "$NAMESPACE" --ignore-not-found
kubectl apply -f "$(dirname "$0")/init-job.yaml"

echo "=== Logs (Ctrl+C para sair, job continua rodando) ==="
kubectl logs -f -l app=marketplace-init -n "$NAMESPACE"
