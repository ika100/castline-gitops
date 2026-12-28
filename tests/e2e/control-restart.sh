#!/usr/bin/env bash
# A replaced control pod keeps the dispatcher's state (AC-001.5, AC-001.17; owner's decision 2026-12-27): the line is
# paused, control's pod is replaced (rollout restart: a new pod, not a container restart), and the line is still paused
# afterwards, because /var/lib/castline sits on control's PersistentVolumeClaim. Run as root with
# CASTLINE_E2E_OWNER_TOKEN (an admin's token, metadata read on the system repo).
set -euo pipefail
NS=castline-dev
kc() { k3s kubectl "$@"; }
[ -n "${CASTLINE_E2E_OWNER_TOKEN:-}" ] || { echo "FAIL  needs the secret CASTLINE_E2E_OWNER_TOKEN"; exit 1; }
export GH_TOKEN="$CASTLINE_E2E_OWNER_TOKEN"
state() { castline status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["line_state"])'; }
failures=0
check() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "FAIL  $2"; failures=$((failures + 1)); fi; }

castline pause >/dev/null
before=$(state)
case "$before" in paused*) check 0 "the line is paused before the restart ($before)" ;; *) check 1 "the line is paused before the restart (got $before)" ;; esac
old=$(kc -n "$NS" get pod -l app=castline-control -o jsonpath='{.items[0].metadata.uid}')
kc -n "$NS" rollout restart deploy/castline-control >/dev/null
kc -n "$NS" rollout status deploy/castline-control --timeout=300s >/dev/null
for _ in $(seq 60); do
  new=$(kc -n "$NS" get pod -l app=castline-control --field-selector=status.phase=Running -o jsonpath='{.items[0].metadata.uid}' 2>/dev/null || true)
  [ -n "$new" ] && [ "$new" != "$old" ] && break
  sleep 2
done
check "$([ -n "$new" ] && [ "$new" != "$old" ] && echo 0 || echo 1)" "control runs in a new pod"
after=""
for _ in $(seq 30); do after=$(state 2>/dev/null || true); [ -n "$after" ] && break; sleep 2; done
case "$after" in paused*) check 0 "the line is still paused in the new pod ($after)" ;; *) check 1 "the line is still paused in the new pod (got ${after:-no answer})" ;; esac
castline resume >/dev/null
case "$(state)" in running) check 0 "resume runs the line again" ;; *) check 1 "resume runs the line again" ;; esac
if [ "$failures" -gt 0 ]; then exit 1; fi
echo "OK: a replaced control pod keeps the dispatcher's state"
