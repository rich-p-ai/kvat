#!/bin/sh
# reset-lab.sh <namespace>
# Deletes lab artifacts by label kvat-lab=true. Dry run first.
# Never uses --all, never deletes a namespace, never deletes the baseline
# (quota, LimitRange, NetworkPolicy, RBAC).
#
# Night before: set RESET_LAB_ALLOWED_CONTEXT to the output of
# kubectl config current-context on the training cluster.
set -eu

NS="${1:?usage: reset-lab.sh <namespace>}"
CTX="$(kubectl config current-context)"
echo "context: $CTX  namespace: $NS"

ALLOWED_CONTEXT="${RESET_LAB_ALLOWED_CONTEXT:-}"
ALLOWED_NAMESPACE="training-a"

if [ -z "$ALLOWED_CONTEXT" ]; then
  echo "Set RESET_LAB_ALLOWED_CONTEXT to the training cluster context. Stop."
  exit 1
fi

case "$CTX/$NS" in
  "$ALLOWED_CONTEXT/$ALLOWED_NAMESPACE") ;;
  *)
    echo "Not on the allow-list. Stop."
    exit 1
    ;;
esac

# PodDisruptionBudgets are lab artifacts for the drain pre-check. The
# teacher's guide list is all,pvc,cm,ingress; pdb is added so the drain
# blocker is removed with the other lab objects.
kubectl delete all,pvc,cm,ingress,pdb -l kvat-lab=true -n "$NS" --dry-run=server
printf 'Delete the objects listed above? Type yes: '
read ANSWER
[ "$ANSWER" = "yes" ] || { echo "Stopped."; exit 1; }

kubectl delete all,pvc,cm,ingress,pdb -l kvat-lab=true -n "$NS"
kubectl get all,pvc,cm,ingress,netpol,resourcequota,limitrange,pdb -n "$NS"
