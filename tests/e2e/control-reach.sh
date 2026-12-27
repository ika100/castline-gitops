#!/usr/bin/env bash
# Control's API cannot be reached from outside the cluster (AC-001.14). Run as root on the install VM.
set -euo pipefail
NS=castline-dev
kc() { k3s kubectl "$@"; }
failures=0
check() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "FAIL  $2"; failures=$((failures + 1)); fi; }
holds() { if "$@"; then echo 0; else echo 1; fi; }

type=$(kc -n "$NS" get svc castline-control -o jsonpath='{.spec.type}')
check "$(holds [ "$type" = ClusterIP ])" "control's Service is ClusterIP (got $type)"
exposed=$(kc get svc -A -o jsonpath='{range .items[?(@.spec.type!="ClusterIP")]}{.metadata.namespace}/{.metadata.name}={.spec.selector.app}{"\n"}{end}' | grep -c '=castline-control$' || true)
check "$(holds [ "$exposed" = 0 ])" "no NodePort or LoadBalancer Service selects control"
routes=$(kc get httproutes.gateway.networking.k8s.io,ingresses -A -o json 2>/dev/null | grep -c '"castline-control"' || true)
check "$(holds [ "$routes" = 0 ])" "no HTTPRoute or Ingress sends traffic to control"
NODE_IP=$(kc get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
for port in 80 443 8080; do
  code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 -H 'Host: castline-control' "http://$NODE_IP:$port/v1/status" || true)
  case "$code" in 401|403|200) check 1 "node $NODE_IP:$port answers control's /v1/status ($code)" ;;
                  *) check 0 "node $NODE_IP:$port does not reach control (${code:-no answer})" ;; esac
done
if [ "$failures" -gt 0 ]; then exit 1; fi
echo "OK: control is not reachable from outside the cluster"
