#!/usr/bin/env bash
# Claim calls from a worker pod for a claim it does not hold get 403 claim_not_held (AC-001.7). Run as root.
set -euo pipefail
NS=castline-dev
kc() { k3s kubectl "$@"; }
pod=$(kc -n "$NS" get pod -l app=castline-worker --field-selector=status.phase=Running \
  -o go-template='{{range .items}}{{if not .metadata.deletionTimestamp}}{{.metadata.name}}{{"\n"}}{{end}}{{end}}' | head -n 1)
[ -n "$pod" ] || { echo "FAIL  no running worker pod"; exit 1; }
kc -n "$NS" exec -i "$pod" -c app -- python3 - < tests/e2e/claim_not_held.py
echo "OK: claim calls for a claim the slot does not hold are refused"
