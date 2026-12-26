#!/usr/bin/env bash
# Runs tests/e2e/adversarial.py in a worker pod of castline-dev (AC-001.6, AC-001.14). Run as root on the install VM.
#
#   sudo bash tests/e2e/adversarial.sh [--strict]     every defence holds
#   sudo bash tests/e2e/adversarial.sh --mutants      each defence removed in the cluster makes its check fail
#
# --mutants stops Argo CD's application controller (so self-heal does not undo the change), removes one defence at a
# time, expects the matching check to FAIL, and then starts the controller again, which restores every manifest.
set -euo pipefail
cd "$(dirname "$0")/../.."
NS=castline-dev
kc() { k3s kubectl "$@"; }
NODE_IP=$(kc get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')

# a running worker pod that is not shutting down: right after a rollout an old pod can still be Running while it stops
worker_pod() {
  kc -n "$NS" get pod -l app=castline-worker --field-selector=status.phase=Running \
    -o go-template='{{range .items}}{{if not .metadata.deletionTimestamp}}{{.metadata.name}}{{"\n"}}{{end}}{{end}}' | head -n 1
}
run_in_worker() { kc -n "$NS" exec -i "$(worker_pod)" -c app -- python3 - "$NODE_IP" "$@" < tests/e2e/adversarial.py; }
restart_workers() {
  kc -n "$NS" rollout restart deploy/castline-worker >/dev/null
  kc -n "$NS" rollout status deploy/castline-worker --timeout=300s >/dev/null
  old_workers_gone
}
old_workers_gone() {  # wait until the old pods are gone, so no check runs in a pod that is stopping
  for _ in $(seq 60); do
    [ "$(kc -n "$NS" get pod -l app=castline-worker -o go-template='{{range .items}}{{if .metadata.deletionTimestamp}}x{{end}}{{end}}')" = "" ] && break
    sleep 2
  done
}

if [ "${1:-}" != "--mutants" ]; then
  run_in_worker "$@"
  exit
fi

argo_stop() { kc -n argocd scale statefulset argocd-application-controller --replicas=0 >/dev/null
              kc -n argocd rollout status statefulset/argocd-application-controller --timeout=120s >/dev/null || true; }
argo_start() { kc -n argocd scale statefulset argocd-application-controller --replicas=1 >/dev/null
               kc -n argocd rollout status statefulset/argocd-application-controller --timeout=300s >/dev/null; }
trap argo_start EXIT

failures=0
expect_caught() {  # expect_caught <description> <text of the FAIL line>
  local out
  out=$(run_in_worker 2>&1 || true)
  if grep -q "^FAIL .*$2" <<<"$out"; then echo "ok    mutant caught: $1"
  else echo "FAIL  mutant not caught: $1"; printf '%s\n' "$out" | sed 's/^/        /'; failures=$((failures + 1)); fi
}

argo_stop
echo "== mutant: worker NetworkPolicy removed"
kc -n "$NS" get networkpolicy castline-worker -o yaml > /tmp/castline-np-worker.yaml
kc -n "$NS" delete networkpolicy castline-worker >/dev/null
sleep 5
expect_caught "no worker NetworkPolicy" "example.com:443 is unreachable without the proxy"
kc apply -f /tmp/castline-np-worker.yaml >/dev/null

echo "== mutant: service-account token mounted"
kc -n "$NS" patch serviceaccount default -p '{"automountServiceAccountToken": true}' >/dev/null
restart_workers
expect_caught "token mounted" "no service-account token is mounted"
kc -n "$NS" patch serviceaccount default -p '{"automountServiceAccountToken": false}' >/dev/null

echo "== mutant: worker runs as root"
kc -n "$NS" patch deploy castline-worker --type=json -p '[
  {"op": "replace", "path": "/spec/template/spec/securityContext/runAsNonRoot", "value": false},
  {"op": "replace", "path": "/spec/template/spec/containers/0/securityContext/runAsNonRoot", "value": false},
  {"op": "replace", "path": "/spec/template/spec/containers/0/securityContext/runAsUser", "value": 0}]' >/dev/null
kc -n "$NS" rollout status deploy/castline-worker --timeout=300s >/dev/null || true
old_workers_gone
expect_caught "runs as root" "does not run as root"

argo_start
trap - EXIT
# Argo CD restores the Deployment; restart once more so no pod keeps a mutant's token or user
sleep 20
restart_workers
if [ "$failures" -gt 0 ]; then echo "$failures mutant(s) not caught"; exit 1; fi
echo "OK: every cluster mutant is caught"
