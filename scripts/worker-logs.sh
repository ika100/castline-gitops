#!/usr/bin/env bash
# Print the castline-worker logs of the local dev cluster, read-only (kubectl get and logs, nothing else). A worker's
# container ends after each unit, so the previous container of each pod comes first: a failed unit's build_log_tail and
# session_log_tail are there. Usage: devbox run worker-logs [--all]   (default: without health probes and idle polls)
set -euo pipefail
CTX=k3d-castline-local   # fixed on purpose: this never reads another cluster
NS=castline-dev
case "${1:-}" in
  "") all="" ;;
  --all) all=1 ;;
  *) echo "usage: devbox run worker-logs [--all]" >&2; exit 2 ;;
esac
kc() { kubectl --context "$CTX" -n "$NS" --request-timeout=30s "$@"; }
pods=$(kc get pods -l app=castline-worker -o name)
[ -n "$pods" ] || { echo "no castline-worker pod in $NS on $CTX" >&2; exit 1; }
quiet() { if [ -n "$all" ]; then cat; else grep -vE '"GET /|"event": "no_claim"|"call": "(claim|checks)", "status": 204' || true; fi; }
for pod in $pods; do
  echo "== $pod $(kc get "$pod" -o jsonpath='{.spec.containers[0].image} ready={.status.containerStatuses[0].ready} restarts={.status.containerStatuses[0].restartCount}')"
  echo "-- previous container"
  { kc logs "$pod" -c app --previous --tail=-1 2>/dev/null || true; } | quiet
  echo "-- current container"
  kc logs "$pod" -c app --tail=-1 | quiet
done
