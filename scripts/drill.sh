#!/usr/bin/env bash
# The two failure drills of docs/journey/m1.md that stop something, and nothing else. Only with the owner's OK for prod.
#   worker-lost      D4: deletes the one worker pod that is building, named by `castline status`; refuses when none or both build
#   control-restart  D9: replaces control's pod and compares the line, units, needs and budget before and after
# Usage: KUBE_CONTEXT=<context> devbox run drill -- <dev|staging|prod> <worker-lost|control-restart>
set -euo pipefail
cd "$(dirname "$0")/.."
usage() { echo "usage: KUBE_CONTEXT=<context> devbox run drill -- <dev|staging|prod> <worker-lost|control-restart>" >&2; exit 2; }
[ $# = 2 ] || usage
case "$1" in dev|staging|prod) NS=castline-$1 ;; *) usage ;; esac
[ -n "${KUBE_CONTEXT:-}" ] || usage
export KUBE_CONTEXT CASTLINE_NAMESPACE="$NS"
kc() { kubectl --context "$KUBE_CONTEXT" -n "$NS" --request-timeout=60s "$@"; }
now() { date -u +%FT%TZ; }
# what must survive a restart: the line, each unit with its claim and lease, the needs, the budget used
facts() {
  bin/castline status --json | python3 -I -c '
import json, sys
s = json.load(sys.stdin)
units = sorted([x["item_id"], x["claim_id"], x["lease_expires_at"]] for x in s["slots"] if x["item_id"])
print(json.dumps({"line": s["line_state"], "units": units, "needs": s["needs"], "used_usd": s["budget"]["used_usd"]}, sort_keys=True))'
}

case "$2" in
  worker-lost)
    pod=$(bin/castline status --json | python3 -I -c '
import json, sys
busy = [s for s in json.load(sys.stdin)["slots"] if s["item_id"]]
if len(busy) != 1: sys.exit(f"drill: {len(busy)} units are building, the drill needs exactly one; nothing was stopped")
print(busy[0]["worker_id"], busy[0]["item_id"], busy[0]["lease_expires_at"])')
    read -r pod item lease <<<"$pod"
    case "$pod" in castline-worker-*) ;; *) echo "drill: '$pod' is no worker pod; nothing was stopped" >&2; exit 1 ;; esac
    echo "$(now) deleting $pod, which builds $item (lease until $lease)"
    kc delete pod "$pod" --wait=false
    # the Deployment counts the pod as ready until it is gone, so wait for that before asking for the new one
    for _ in $(seq 60); do [ -n "$(kc get pod "$pod" --ignore-not-found -o name)" ] || break; sleep 5; done
    [ -z "$(kc get pod "$pod" --ignore-not-found -o name)" ] || { echo "drill: $pod is still there after 5 minutes" >&2; exit 1; }
    echo "$(now) $pod is gone"
    kc rollout status deploy/castline-worker --timeout=1200s
    echo "$(now) the workers are complete again"
    ;;
  control-restart)
    before=$(facts); echo "$(now) before: $before"
    kc rollout restart deploy/castline-control
    kc rollout status deploy/castline-control --timeout=600s
    after=""
    for _ in $(seq 10); do after=$(facts 2>/dev/null) && [ -n "$after" ] && break; sleep 30; done
    echo "$(now) after:  ${after:-no answer}"
    [ "$before" = "$after" ] || { echo "DIFFERENT: compare the two lines"; exit 1; }
    echo "OK: same line, units, needs and budget"
    ;;
  *) usage ;;
esac
