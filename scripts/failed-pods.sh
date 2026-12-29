#!/usr/bin/env bash
# The pods of the cluster of KUBE_CONTEXT that ended in failure or cannot run, grouped by what owns them. Read-only,
# unless --delete is given: it removes the entries of failed pods whose ReplicaSet has all its pods ready again. Those
# pods have ended for good; Kubernetes keeps up to 12500 of them. Nothing that runs is touched.
# Usage: KUBE_CONTEXT=<context> devbox run failed-pods [-- --delete|--delete-ended]
# --delete-ended also removes the entries of pods that ended without an error ("Completed"), under the same condition.
set -euo pipefail
case "${1:-}" in ""|--delete) phases=Failed ;; --delete-ended) phases="Failed Succeeded" ;; *) echo "failed-pods: unknown argument '$1' (--delete or --delete-ended)" >&2; exit 2 ;; esac
[ -n "${KUBE_CONTEXT:-}" ] || { echo "failed-pods: name the cluster: KUBE_CONTEXT=<context> devbox run failed-pods" >&2; exit 2; }
kc() { kubectl --context "$KUBE_CONTEXT" --request-timeout=60s "$@"; }
kc get pods -A -o json | python3 -I -c '
import collections, json, sys
pods = json.load(sys.stdin)["items"]
print(f"{len(pods)} pods: " + ", ".join(f"{n} {p}" for p, n in collections.Counter(p["status"].get("phase") for p in pods).most_common()))
ended, stuck = collections.defaultdict(list), []
for p in pods:
    m, s = p["metadata"], p["status"]
    o = next((o for o in m.get("ownerReferences", []) if o.get("controller")), None)
    states = [c for c in s.get("initContainerStatuses", []) + s.get("containerStatuses", [])]
    if s.get("phase") == "Failed":
        why = s.get("reason") or next((c["state"]["terminated"].get("reason", "?") for c in states if c["state"].get("terminated", {}).get("exitCode")), "?")
        ended[(m["namespace"], o["kind"] + "/" + o["name"] if o else "no owner: " + m["name"], why)].append((s.get("startTime") or m["creationTimestamp"], s.get("message", "")))
    elif s.get("phase") != "Succeeded":
        bad = [(c["name"], c["state"].get("waiting", {}).get("reason") or "not ready", c.get("restartCount", 0)) for c in states if not c.get("ready") and not c["state"].get("terminated", {}).get("reason") == "Completed"]
        if bad or s.get("phase") == "Pending":
            stuck.append((m["namespace"], m["name"], s.get("phase"), bad))
done = collections.Counter((p["metadata"]["namespace"], next((o["kind"] + "/" + o["name"] for o in p["metadata"].get("ownerReferences", [])), "no owner")) for p in pods if p["status"].get("phase") == "Succeeded")
print("\nfinished without an error:")
for (ns, own), n in done.most_common(): print(f"{n:5}  {ns}  {own}")
print("\nended in failure (they run nothing and use no memory):")
for (ns, own, why), times in sorted(ended.items(), key=lambda kv: -len(kv[1])):
    times.sort()
    print(f"{len(times):5}  {ns}  {own}  {why}  {times[0][0]} to {times[-1][0]}")
    if times[-1][1]: print("         last: " + times[-1][1][:220])
print("\nstill meant to run, but not ready:")
for row in stuck: print("  ", *row)
'
echo; echo "warnings in the last hour:"
kc get events -A --field-selector type=Warning --sort-by=.lastTimestamp 2>/dev/null | tail -n 15

[ -n "${1:-}" ] || exit 0
echo; echo "deleting the entries of ended pods ($phases):"
kc get pods,replicasets -A -o json | python3 -I -c '
import json, sys
phases = sys.argv[1].split()
items = json.load(sys.stdin)["items"]
healthy = {i["metadata"]["uid"] for i in items if i["kind"] == "ReplicaSet"
           and i["status"].get("readyReplicas", 0) >= i["spec"].get("replicas", 1)}
for i in items:
    if i["kind"] == "Pod" and i["status"].get("phase") in phases:
        if any(o.get("controller") and o["uid"] in healthy for o in i["metadata"].get("ownerReferences", [])):
            print(i["metadata"]["namespace"], i["metadata"]["name"])
        else:
            print("kept, its owner is not healthy or not a ReplicaSet:", i["metadata"]["namespace"], i["metadata"]["name"], file=sys.stderr)
' "$phases" | while read -r ns pod; do
  # again right before the deletion: only an entry of a pod that has ended
  phase=$(kc -n "$ns" get pod "$pod" -o jsonpath='{.status.phase}' </dev/null)
  case " $phases " in *" ${phase:-gone} "*) ;; *) continue ;; esac
  kc -n "$ns" delete pod "$pod" --wait=false </dev/null
done
