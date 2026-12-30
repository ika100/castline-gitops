#!/usr/bin/env bash
# Read-only: is each node of the cluster of KUBE_CONTEXT ready, how busy is it, and what restarted lately.
# Usage: KUBE_CONTEXT=<context> devbox run node-health
set -euo pipefail
[ -n "${KUBE_CONTEXT:-}" ] || { echo "node-health: name the cluster: KUBE_CONTEXT=<context> devbox run node-health" >&2; exit 2; }
kc() { kubectl --context "$KUBE_CONTEXT" --request-timeout=30s "$@"; }
date -u +"now %FT%TZ"
kc get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{range .status.conditions[*]}{"  "}{.type}{"="}{.status}{" since "}{.lastTransitionTime}{"  "}{.message}{"\n"}{end}{end}'
for node in $(kc get nodes -o jsonpath='{.items[*].metadata.name}'); do
  # pressure: the share of the last 10, 60 and 300 seconds in which work waited for the disk, the CPU or memory
  kc get --raw "/api/v1/nodes/$node/proxy/stats/summary" | python3 -I -c '
import json, sys
n = json.load(sys.stdin)["node"]
print("  cpu in use:", round(n["cpu"].get("usageNanoCores", 0) / 1e9, 2), "cores")
for k, part in (("io", "io"), ("cpu", "cpu"), ("memory", "memory")):
    psi = (n.get(part) or {}).get("psi")
    if psi: print("  pressure", k, psi)
'
done
echo "containers that restarted, latest first:"
kc get pods -A -o json | python3 -I -c '
import json, sys
rows = []
for p in json.load(sys.stdin)["items"]:
    for c in p["status"].get("containerStatuses", []):
        t = c.get("lastState", {}).get("terminated")
        if t: rows.append((t.get("finishedAt") or "", p["metadata"]["namespace"] + "/" + p["metadata"]["name"], "restarts", c["restartCount"], t.get("reason"), "exit", t.get("exitCode"), "ready" if c["ready"] else "NOT READY"))
for r in sorted(rows, reverse=True)[:12]: print("  ", *r)
'
echo "node and Castline events:"
{ kc get events -n default --sort-by=.lastTimestamp; kc get events -n castline-prod --sort-by=.lastTimestamp; } | tail -n 45 | cut -c1-260
echo "pods that are not ready:"
kc get pods -A -o json | python3 -I -c '
import json, sys
for p in json.load(sys.stdin)["items"]:
    if p["status"].get("phase") not in ("Running", "Pending"): continue
    for c in p["status"].get("containerStatuses", []):
        if not c["ready"]: print(p["metadata"]["namespace"], p["metadata"]["name"], c["name"], json.dumps({"state": c["state"], "last": c.get("lastState"), "restarts": c["restartCount"]}))
' | while read -r ns pod container state; do
  echo "== $ns/$pod $container"; echo "   $state" | cut -c1-900
  kc -n "$ns" get events --field-selector "involvedObject.name=$pod" --sort-by=.lastTimestamp </dev/null | tail -n 6 | cut -c1-300
  echo "   -- last log lines"; kc -n "$ns" logs "$pod" -c "$container" --tail=12 </dev/null 2>&1 | cut -c1-300 || true
  echo "   -- log of the container before it"; kc -n "$ns" logs "$pod" -c "$container" --previous --tail=8 </dev/null 2>&1 | cut -c1-300 || true
done
