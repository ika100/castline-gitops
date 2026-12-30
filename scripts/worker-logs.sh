#!/usr/bin/env bash
# Print the logs of castline-worker (or castline-control) on the local cluster or in prod, read-only (kubectl get and logs, nothing
# else). A worker's container ends after each unit, so the previous container of each pod comes first: a failed unit's
# build_log_tail and session_log_tail are there.
# Usage: devbox run worker-logs [-- [dev|staging] [--control] [--all]]   (default: dev, the workers, without health
# probes and idle polls). Prod only by name: KUBE_CONTEXT=<ctx> devbox run worker-logs -- prod [--control] [--all]
set -euo pipefail
CTX=k3d-castline-local   # fixed for dev and staging: only the word prod reads another cluster
NS=castline-dev APP=castline-worker all=""
for arg in "$@"; do
  case "$arg" in
    dev|staging) NS=castline-$arg ;;
    prod) NS=castline-prod CTX=${KUBE_CONTEXT:?name the cluster of prod: KUBE_CONTEXT=<ctx>} ;;
    --control) APP=castline-control ;;
    --all) all=1 ;;
    *) echo "usage: devbox run worker-logs [-- [dev|staging|prod] [--control] [--all]]" >&2; exit 2 ;;
  esac
done
kc() { kubectl --context "$CTX" -n "$NS" --request-timeout=30s "$@"; }
kc get pods -o wide
kc get events --field-selector type=Warning --sort-by=.lastTimestamp | tail -n 15
pods=$(kc get pods -l "app=$APP" -o name)
[ -n "$pods" ] || { echo "no $APP pod in $NS on $CTX" >&2; exit 1; }
quiet() { if [ -n "$all" ]; then cat; else grep -vE '"GET /|"event": "no_claim"|"call": "(claim|checks)", "status": 204' || true; fi; }
for pod in $pods; do
  echo "== $pod $(kc get "$pod" -o jsonpath='{.spec.containers[0].image} ready={.status.containerStatuses[0].ready} restarts={.status.containerStatuses[0].restartCount}')"
  echo "-- previous container"
  { kc logs "$pod" -c app --previous --tail=-1 2>/dev/null || true; } | quiet
  echo "-- current container"
  { kc logs "$pod" -c app --tail=-1 || true; } | quiet
done
