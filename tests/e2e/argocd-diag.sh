#!/usr/bin/env bash
# CI only, read-only: what Argo CD and its Redis look like after a failed install. On 2026-12-30 two installs failed; in
# the one whose log reaches that far, argocd-repo-server got no answer from the argocd-redis Service (`i/o timeout`),
# although Argo CD's NetworkPolicy allows it. This separates the possible causes: Redis not running, no endpoint, the
# Service address not translated, or the pod missing from the address sets of k3s's network policy controller.
# Prints no Secret. Run as root. Usage: argocd-diag.sh
set -u
command -v k3s >/dev/null 2>&1 || { echo "k3s is not installed: nothing to show"; exit 0; }
kc() { k3s kubectl --request-timeout=20s -n argocd "$@"; }
title() { printf '\n## %s\n' "$*"; }
# k3s brings its own iptables and ipset
PATH="$PATH:/var/lib/rancher/k3s/data/current/bin:/var/lib/rancher/k3s/data/current/bin/aux"

title "pods"; kc get pods -o wide
title "applications"
kc get applications -o jsonpath='{range .items[*]}{.metadata.name}: {.status.conditions[*].message}{"\n"}{end}'
title "Service and endpoints of Redis"
kc get service argocd-redis -o wide
kc get endpointslices -l kubernetes.io/service-name=argocd-redis
title "Redis"
kc describe pods -l app.kubernetes.io/name=argocd-redis
kc logs deploy/argocd-redis --tail=30
title "repo-server"; kc logs deploy/argocd-repo-server --tail=60
title "network policy of Redis"; kc describe networkpolicy argocd-redis-network-policy

title "connections to Redis, now"
service=$(kc get service argocd-redis -o jsonpath='{.spec.clusterIP}')
pod=$(kc get pods -l app.kubernetes.io/name=argocd-redis -o jsonpath='{.items[0].status.podIP}')
for to in "$service" "$pod"; do
  [ -n "$to" ] || { echo "no address"; continue; }
  # shellcheck disable=SC2016  # $1 belongs to the inner shell
  probe='timeout 5 bash -c "exec 3<>/dev/tcp/$1/6379" 2>&1 && echo open || echo "no connection"'
  echo "from repo-server to $to: $(kc exec deploy/argocd-repo-server -c argocd-repo-server -- bash -c "$probe" _ "$to" 2>&1)"
  echo "from the machine to $to: $(bash -c "$probe" _ "$to" 2>&1)"
done

title "k3s about network policies"
journalctl -u k3s --no-pager 2>/dev/null | grep -iE 'network.?polic|netpol|kube-router|ipset|iptables' | tail -40
title "policy rules with packet counters, and the address sets"
for save in iptables-nft-save iptables-legacy-save iptables-save; do
  command -v "$save" >/dev/null 2>&1 || continue
  echo "# $save"
  "$save" -c 2>/dev/null | grep -E 'KUBE-(POD-FW|NWPLCY|ROUTER)|argocd-redis' | head -200
done
if command -v ipset >/dev/null 2>&1; then ipset list 2>/dev/null | head -300; else echo "no ipset command"; fi
exit 0
